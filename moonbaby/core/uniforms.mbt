// UBO writers for the S3 standard pipeline. Layouts match the WGSL structs in
// `standard_wgsl.mbt` (std140-style alignment, padding written explicitly).
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/render/lights-ubo.ts,
// src/material/standard/standard-pipeline.ts (`writeStdMaterialData`,
// `writeStandardUvTransformData`).

///|
fn push_f32(buffer : @buffer.Buffer, value : Double) -> Unit {
  buffer.write_float_le(@float.Float::from_double(value))
}

///|
fn push_u32(buffer : @buffer.Buffer, value : Int32) -> Unit {
  buffer.write_uint_le(value.reinterpret_as_uint())
}

///|
/// `SceneUniforms`: viewProjection (mat4x4) + vEyePosition (vec4) = 80 bytes.
fn write_scene_ubo(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  view_projection : @math.Mat4,
  eye : @math.Vec3,
) -> Unit {
  let out = @buffer.Buffer::Buffer(capacity=80)
  for i in 0..<16 {
    push_f32(out, view_projection[i])
  }
  push_f32(out, eye.x)
  push_f32(out, eye.y)
  push_f32(out, eye.z)
  push_f32(out, 1.0)
  queue.write_buffer(buffer, 0L, out.to_bytes())
}

///|
/// `MeshUniforms`: world (mat4x4), lc (u32), 12 bytes of padding, then
/// `ceil(max_lights / 4)` vec4 identity light indices (144 bytes at the
/// default 16-light cap).
fn write_mesh_ubo(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  world : @math.Mat4,
  light_count : Int32,
) -> Unit {
  let light_slots = (max_lights() + 3) / 4
  let out = @buffer.Buffer::Buffer(capacity=80 + light_slots * 16)
  for i in 0..<16 {
    push_f32(out, world[i])
  }
  push_u32(out, light_count)
  push_u32(out, 0)
  push_u32(out, 0)
  push_u32(out, 0)
  for i in 0..<max_lights() {
    push_u32(out, i)
  }
  queue.write_buffer(buffer, 0L, out.to_bytes())
}

///|
/// `MatUniforms`: dc (diffuse rgb + alpha), sc (specular rgb + power),
/// ec (emissive rgb + pad), ac (ambient rgb + alpha cutoff), then the two
/// vec4s of the UV matrix and translation = 96 bytes.
fn write_material_ubo(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  props : @material.StandardMaterialProps,
) -> Unit {
  let out = @buffer.Buffer::Buffer(capacity=96)
  push_f32(out, props.diffuse_color.r)
  push_f32(out, props.diffuse_color.g)
  push_f32(out, props.diffuse_color.b)
  push_f32(out, props.alpha)
  push_f32(out, props.specular_color.r)
  push_f32(out, props.specular_color.g)
  push_f32(out, props.specular_color.b)
  push_f32(out, props.specular_power)
  push_f32(out, props.emissive_color.r)
  push_f32(out, props.emissive_color.g)
  push_f32(out, props.emissive_color.b)
  push_f32(out, 0.0)
  push_f32(out, props.ambient_color.r)
  push_f32(out, props.ambient_color.g)
  push_f32(out, props.ambient_color.b)
  push_f32(out, props.alpha_cut_off)
  let transform = uv_transform(props)
  push_f32(out, transform.m00)
  push_f32(out, transform.m01)
  push_f32(out, transform.m10)
  push_f32(out, transform.m11)
  push_f32(out, transform.tx)
  push_f32(out, transform.ty)
  push_f32(out, 0.0)
  push_f32(out, 0.0)
  queue.write_buffer(buffer, 0L, out.to_bytes())
}

///|
/// The 2×2 UV matrix and translation consumed by the vertex shader.
priv struct UvTransform {
  m00 : Double
  m01 : Double
  m10 : Double
  m11 : Double
  tx : Double
  ty : Double
}

///|
/// Combined UV transform from the material's `uv_scale` / `uv_offset` and the
/// diffuse texture's scale / offset / rotation / `invert_y`, following
/// upstream `std-uv-transform-fragment.ts` (`writeChannel`).
fn uv_transform(props : @material.StandardMaterialProps) -> UvTransform {
  let (base_scale_x, base_scale_y) = props.uv_scale
  let (base_offset_x, base_offset_y) = props.uv_offset
  let (u_scale, v_scale, u_offset, v_offset, angle, invert_y) = match
    props.diffuse_texture {
    Some(texture) =>
      (
        texture.u_scale.unwrap_or(1.0),
        texture.v_scale.unwrap_or(1.0),
        texture.u_offset.unwrap_or(0.0),
        texture.v_offset.unwrap_or(0.0),
        texture.u_ang.unwrap_or(0.0),
        texture.invert_y.unwrap_or(false),
      )
    None => (1.0, 1.0, 0.0, 0.0, 0.0, false)
  }
  let identity_texture_transform = u_scale == 1.0 &&
    v_scale == 1.0 &&
    u_offset == 0.0 &&
    v_offset == 0.0 &&
    angle == 0.0
  if identity_texture_transform {
    // Preserve the base standard-template behavior: the material offset is
    // not scaled, and legacy invertY flips V about the material's scale.
    if invert_y {
      {
        m00: base_scale_x,
        m01: 0.0,
        m10: 0.0,
        m11: -base_scale_y,
        tx: base_offset_x,
        ty: base_offset_y + base_scale_y,
      }
    } else {
      {
        m00: base_scale_x,
        m01: 0.0,
        m10: 0.0,
        m11: base_scale_y,
        tx: base_offset_x,
        ty: base_offset_y,
      }
    }
  } else {
    let c = @cmath.cos(angle)
    let s = @cmath.sin(angle)
    let m00 = c * u_scale * base_scale_x
    let m01 = s * v_scale * base_scale_y
    let m10 = -s * u_scale * base_scale_x
    let m11 = c * v_scale * base_scale_y
    let tx = m00 * base_offset_x + m01 * base_offset_y + u_offset
    let ty = m10 * base_offset_x + m11 * base_offset_y + v_offset
    if invert_y {
      { m00, m01, m10: -m10, m11: -m11, tx, ty: 1.0 - ty, }
    } else {
      { m00, m01, m10, m11, tx, ty, }
    }
  }
}

///|
/// Writes one light's 16-float UBO entry, matching upstream's
/// `_writeLightUbo` layouts: hemisphere/directional use world direction,
/// point/spot use world position with range in `vLightDiffuse.a`, and spot
/// adds exponent in `vLightSpecular.a` and `cos(angle / 2)` in
/// `vLightDirection.w`.
fn write_light_entry(out : @buffer.Buffer, light : Light) -> Unit {
  let entry = FixedArray::make(16, 0.0)
  match light {
    Light::Hemispheric(light) => {
      write_world_light_direction(
        entry,
        0,
        light.world_matrix(),
        light.direction.to_vec3(),
      )
      entry[3] = 3.0
      entry[4] = light.diffuse_color.r * light.intensity
      entry[5] = light.diffuse_color.g * light.intensity
      entry[6] = light.diffuse_color.b * light.intensity
      entry[8] = light.specular_color.r * light.intensity
      entry[9] = light.specular_color.g * light.intensity
      entry[10] = light.specular_color.b * light.intensity
      entry[12] = light.ground_color.r * light.intensity
      entry[13] = light.ground_color.g * light.intensity
      entry[14] = light.ground_color.b * light.intensity
    }
    Light::Directional(light) => {
      write_world_light_direction(
        entry,
        0,
        light.world_matrix(),
        light.direction.to_vec3(),
      )
      entry[3] = 1.0
      entry[4] = light.diffuse.r * light.intensity
      entry[5] = light.diffuse.g * light.intensity
      entry[6] = light.diffuse.b * light.intensity
      entry[7] = 3.4028234663852886e38
      entry[8] = light.specular.r * light.intensity
      entry[9] = light.specular.g * light.intensity
      entry[10] = light.specular.b * light.intensity
    }
    Light::Point(light) => {
      let world = light.world_matrix()
      entry[0] = world[12]
      entry[1] = world[13]
      entry[2] = world[14]
      entry[3] = 0.0
      entry[4] = light.diffuse.r * light.intensity
      entry[5] = light.diffuse.g * light.intensity
      entry[6] = light.diffuse.b * light.intensity
      entry[7] = light.range
      entry[8] = light.specular.r * light.intensity
      entry[9] = light.specular.g * light.intensity
      entry[10] = light.specular.b * light.intensity
    }
    Light::Spot(light) => {
      let world = light.world_matrix()
      entry[0] = world[12]
      entry[1] = world[13]
      entry[2] = world[14]
      entry[3] = 2.0
      entry[4] = light.diffuse.r * light.intensity
      entry[5] = light.diffuse.g * light.intensity
      entry[6] = light.diffuse.b * light.intensity
      entry[7] = light.range
      entry[8] = light.specular.r * light.intensity
      entry[9] = light.specular.g * light.intensity
      entry[10] = light.specular.b * light.intensity
      entry[11] = light.exponent
      write_world_light_direction(entry, 12, world, light.direction.to_vec3())
      entry[15] = @cmath.cos(light.angle * 0.5)
    }
  }
  for value in entry {
    push_f32(out, value)
  }
}

///|
/// `LightsUniforms`: count + 3 padding u32, then `max_lights` `LightEntry`
/// slots of four vec4 (default 16 → 1040 bytes). Unused slots are zero-filled.
fn write_lights_ubo(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  lights : Array[Light],
) -> Unit {
  let max_count = max_lights()
  let count = if lights.length() > max_count {
    max_count
  } else {
    lights.length()
  }
  let out = @buffer.Buffer::Buffer(capacity=16 + max_count * 64)
  push_u32(out, count)
  push_u32(out, 0)
  push_u32(out, 0)
  push_u32(out, 0)
  for slot in 0..<max_count {
    if slot < count {
      write_light_entry(out, lights[slot])
    } else {
      for _ in 0..<16 {
        push_f32(out, 0.0)
      }
    }
  }
  queue.write_buffer(buffer, 0L, out.to_bytes())
}
