// UBO writers for the S2 standard pipeline. Layouts match the WGSL structs in
// `standard_wgsl.mbt` (std140-style alignment, padding written explicitly).
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/render/lights-ubo.ts,
// src/material/standard/standard-pipeline.ts (`writeStdMaterialData`).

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
/// `MatUniforms`: dc (diffuse rgb + alpha) and ec (emissive rgb + pad) = 32 bytes.
fn write_material_ubo(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  props : @material.StandardMaterialProps,
) -> Unit {
  let out = @buffer.Buffer::Buffer(capacity=32)
  push_f32(out, props.diffuse_color.r)
  push_f32(out, props.diffuse_color.g)
  push_f32(out, props.diffuse_color.b)
  push_f32(out, props.alpha)
  push_f32(out, props.emissive_color.r)
  push_f32(out, props.emissive_color.g)
  push_f32(out, props.emissive_color.b)
  push_f32(out, 0.0)
  queue.write_buffer(buffer, 0L, out.to_bytes())
}

///|
/// `LightsUniforms`: count + 3 padding u32, then 16 `LightEntry` slots of four
/// vec4 = 1040 bytes. Unused slots are zero-filled.
fn write_lights_ubo(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  lights : Array[Light],
) -> Unit {
  let count = if lights.length() > 16 { 16 } else { lights.length() }
  let out = @buffer.Buffer::Buffer(capacity=1040)
  push_u32(out, count)
  push_u32(out, 0)
  push_u32(out, 0)
  push_u32(out, 0)
  for slot in 0..<16 {
    let entry = FixedArray::make(16, 0.0)
    if slot < count {
      match lights[slot] {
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
      }
    }
    for value in entry {
      push_f32(out, value)
    }
  }
  queue.write_buffer(buffer, 0L, out.to_bytes())
}
