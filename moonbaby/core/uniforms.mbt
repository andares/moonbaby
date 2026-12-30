// Shared UBO writers (368-byte SceneUniforms, mesh world/light-index UBO and
// lights UBO). Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/frame-graph/scene-uniforms-pack.ts, src/render/lights-ubo.ts,
// src/render/mesh-light-layout.ts.

///|
fn push_f32(buffer : @buffer.Buffer, value : Double) -> Unit {
  buffer.write_float_le(@float.Float::from_double(value))
}

///|
fn push_u32(buffer : @buffer.Buffer, value : Int32) -> Unit {
  buffer.write_uint_le(value.reinterpret_as_uint())
}

///|
/// `SceneUniforms`: viewProjection (mat4x4), view (mat4x4), vEyePosition.
/// Total size 368 bytes, matching upstream `SCENE_UBO_BYTES`; spherical
/// harmonics / fog / clip-plane slices stay zero and image processing uses the
/// upstream defaults (exposure 1, contrast 1, lodGenerationScale 0.8, no tone
/// mapping).
fn write_scene_ubo(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  view_projection : @math.Mat4,
  view : @math.Mat4,
  eye : @math.Vec3,
  width : Int32,
  height : Int32,
  scene : SceneContext,
) -> Unit {
  let out = @buffer.Buffer::Buffer(capacity=368)
  for i in 0..<16 {
    push_f32(out, view_projection[i])
  }
  for i in 0..<16 {
    push_f32(out, view[i])
  }
  push_f32(out, eye.x)
  push_f32(out, eye.y)
  push_f32(out, eye.z)
  push_f32(out, 0.0)
  // envRotationY, _envPad0 (canvas height), _envPad1 (blur), _envPad2 (lod offset)
  push_f32(
    out,
    if scene.env_ubo_enabled {
      scene.environment_rotation
    } else {
      0.0
    },
  )
  push_f32(out, height.to_double())
  push_f32(
    out,
    if scene.env_blur_ubo_enabled {
      scene.environment_blur
    } else {
      0.0
    },
  )
  let lod_offset = match (scene.env_blur_ubo_enabled, scene.environment) {
    (true, Some(env)) => env.lod_generation_offset.unwrap_or(0.0)
    _ => 0.0
  }
  push_f32(out, lod_offset)
  // vSphericalL00 .. vSphericalL22 (36 floats)
  match scene.environment {
    Some(env) =>
      if scene.env_ubo_enabled {
        for v in env.spherical_harmonics {
          push_f32(out, v)
        }
      } else {
        for _ in 0..<36 {
          push_f32(out, 0.0)
        }
      }
    None =>
      for _ in 0..<36 {
        push_f32(out, 0.0)
      }
  }
  // vImageInfos: exposure, contrast, lodGenerationScale, toneMappingEnabled
  push_f32(out, scene.image_processing.exposure)
  push_f32(out, scene.image_processing.contrast)
  push_f32(
    out,
    match scene.environment {
      Some(env) => env.lod_generation_scale
      None => 0.8
    },
  )
  push_f32(
    out,
    if scene.image_processing.tone_mapping_enabled {
      1.0
    } else {
      0.0
    },
  )
  // vFogInfos
  for _ in 0..<4 {
    push_f32(out, 0.0)
  }
  // vFogColor (w carries canvas width upstream)
  push_f32(out, 0.0)
  push_f32(out, 0.0)
  push_f32(out, 0.0)
  push_f32(out, width.to_double())
  // clipPlane
  for _ in 0..<4 {
    push_f32(out, 0.0)
  }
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
  light_indices : Array[Int32],
) -> Unit {
  let max = max_lights()
  let light_slots = (max + 3) / 4
  let out = @buffer.Buffer::Buffer(capacity=80 + light_slots * 16)
  for i in 0..<16 {
    push_f32(out, world[i])
  }
  let count = if light_indices.length() > max {
    max
  } else {
    light_indices.length()
  }
  push_u32(out, count)
  push_u32(out, 0)
  push_u32(out, 0)
  push_u32(out, 0)
  for i in 0..<max {
    if i < count {
      push_u32(out, light_indices[i])
    } else {
      push_u32(out, 0)
    }
  }
  queue.write_buffer(buffer, 0L, out.to_bytes())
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
