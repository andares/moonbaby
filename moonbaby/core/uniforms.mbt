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
/// `MeshUniforms`: world (mat4x4), lc (u32), 12 bytes of padding so the
/// `array<vec4<u32>, 4>` starts 16-byte aligned, then the 16 identity light
/// indices = 144 bytes.
fn write_mesh_ubo(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  world : @math.Mat4,
  light_count : Int32,
) -> Unit {
  let out = @buffer.Buffer::Buffer(capacity=144)
  for i in 0..<16 {
    push_f32(out, world[i])
  }
  push_u32(out, light_count)
  push_u32(out, 0)
  push_u32(out, 0)
  push_u32(out, 0)
  for i in 0..<16 {
    push_u32(out, i)
  }
  queue.write_buffer(buffer, 0L, out.to_bytes())
}

///|
/// `MatUniforms`: dc (diffuse rgb + alpha), sc (specular rgb + power),
/// ec (emissive rgb + pad), ac (ambient rgb + alpha cutoff),
/// uv (scaleX, scaleY, offsetX, offsetY) = 80 bytes.
fn write_material_ubo(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  props : @material.StandardMaterialProps,
) -> Unit {
  let out = @buffer.Buffer::Buffer(capacity=80)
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
  let (scale_x, scale_y, offset_x, offset_y) = uv_transform(props)
  push_f32(out, scale_x)
  push_f32(out, scale_y)
  push_f32(out, offset_x)
  push_f32(out, offset_y)
  queue.write_buffer(buffer, 0L, out.to_bytes())
}

///|
/// Combined UV transform `(scaleX, scaleY, offsetX, offsetY)` from the
/// material's `uv_scale` / `uv_offset` and the diffuse texture's `invert_y`
/// flag (upstream `writeStandardUvTransformData`).
fn uv_transform(
  props : @material.StandardMaterialProps,
) -> (Double, Double, Double, Double) {
  let uv_scale = props.uv_scale
  let uv_offset = props.uv_offset
  let scale_x = uv_scale.0
  let mut scale_y = uv_scale.1
  let offset_x = uv_offset.0
  let mut offset_y = uv_offset.1
  let invert_y = match props.diffuse_texture {
    Some(texture) => texture.invert_y.unwrap_or(false)
    None => false
  }
  if invert_y {
    offset_y = offset_y + scale_y
    scale_y = -scale_y
  }
  (scale_x, scale_y, offset_x, offset_y)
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
