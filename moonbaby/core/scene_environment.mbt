// Scene environment, image processing and environment uniform helpers.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/scene/scene-image-processing.ts, src/scene/set-environment-rotation.ts,
// src/scene/set-environment-blur.ts, src/scene/scene-ubo-extras.ts.

///|
/// Scene image processing settings (upstream `ImageProcessingConfig` subset:
/// `exposure`, `contrast`, `toneMappingEnabled`; algorithm override omitted).
pub(all) struct ImageProcessingConfig {
  mut exposure : Double
  mut contrast : Double
  mut tone_mapping_enabled : Bool
}

///|
pub fn ImageProcessingConfig::new(
  exposure~ : Double = 1.0,
  contrast~ : Double = 1.0,
  tone_mapping_enabled~ : Bool = false,
) -> ImageProcessingConfig {
  { exposure, contrast, tone_mapping_enabled, }
}

///|
/// Partial update for `set_scene_image_processing` (`ImageProcessingUpdate`
/// subset; `None` leaves the field unchanged).
pub(all) struct ImageProcessingUpdate {
  exposure : Double?
  contrast : Double?
  tone_mapping_enabled : Bool?
}

///|
pub fn ImageProcessingUpdate::new(
  exposure? : Double,
  contrast? : Double,
  tone_mapping_enabled? : Bool,
) -> ImageProcessingUpdate {
  { exposure, contrast, tone_mapping_enabled, }
}

///|
fn SceneContext::run_deferred_builders(self : SceneContext) -> Unit {
  let pending = self.deferred_builders.copy()
  self.deferred_builders.clear()
  for build in pending {
    build()
  }
}

///|
/// Internal cross-package seam for environment loaders (`web`) to defer
/// background creation until `register_scene` (after meshes/imageProcessing
/// have been configured by the caller).
pub fn SceneContext::add_deferred_builder(
  self : SceneContext,
  builder : () -> Unit,
) -> Unit {
  self.deferred_builders.push(builder)
}

///|
/// Registers the environment scene-UBO contributor (deduplicated).
fn SceneContext::enable_env_ubo_contributor(self : SceneContext) -> Unit {
  self.env_ubo_enabled = true
}

///|
/// Installs an environment on the scene (used by HDR and `.env` loaders),
/// sets exposure/contrast/toneMapping defaults like upstream, owns GPU
/// texture references for the scene lifetime and updates SH uniforms.
/// `tone_mapping_enabled` is `false` for HDR and `true` for `.env`.
pub fn install_scene_environment(
  scene : SceneContext,
  env : @texture.EnvironmentTextures,
  tone_mapping_enabled : Bool,
) -> Unit {
  // Release previously installed environment allocations if replacing.
  for f in scene.env_disposables {
    f()
  }
  scene.env_disposables.clear()
  scene.environment = Some(env)
  @texture.acquire_gpu_texture(env.specular_cube)
  @texture.acquire_gpu_texture(env.brdf_lut)
  let spec = env.specular_cube
  let brdf = env.brdf_lut
  scene.env_disposables.push(fn() {
    let _ = @texture.release_gpu_texture(spec)
    let _ = @texture.release_gpu_texture(brdf)
  })
  scene.enable_env_ubo_contributor()
  scene.image_processing.tone_mapping_enabled = tone_mapping_enabled
  scene.image_processing.exposure = 0.8
  scene.image_processing.contrast = 1.2
}

///|
/// Sets scene environment around Y axis in radians (lighting + skybox patch).
pub fn set_environment_rotation(
  scene : SceneContext,
  rotation : Double,
) -> Unit {
  scene.enable_env_ubo_contributor()
  scene.environment_rotation = rotation
  scene.skybox_rotation_patch = 1
}

///|
/// Rotates only IBL lighting around Y, leaving visible skybox orientation
/// unchanged.
pub fn set_environment_lighting_rotation(
  scene : SceneContext,
  rotation : Double,
) -> Unit {
  scene.enable_env_ubo_contributor()
  scene.environment_rotation = rotation
}

///|
/// Fixes the visible environment skybox rotation at build time, independent
/// of lighting rotation. Call before the skybox is built.
pub fn set_environment_skybox_rotation(
  scene : SceneContext,
  rotation : Double,
) -> Unit {
  scene.skybox_rotation_patch = 2
  scene.skybox_fixed_rotation = rotation
}

///|
/// Sets continuous visible-environment blur (`0..1` fractional LOD) and
/// registers its UBO contributor.
pub fn set_environment_blur(scene : SceneContext, blur : Double) -> Unit {
  scene.environment_blur = blur
  scene.skybox_blur_patch = true
  scene.env_blur_ubo_enabled = true
}

///|
/// Updates scene image processing; `exposure` / `contrast` take effect via
/// scene UBO on the next frame, `tone_mapping_enabled` changes the PBR scene
/// feature bits and rebuilds matching PBR variants through task sync.
pub fn set_scene_image_processing(
  scene : SceneContext,
  update : ImageProcessingUpdate,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  let _ = on_error
  match update.exposure {
    Some(v) => scene.image_processing.exposure = v
    None => ()
  }
  match update.contrast {
    Some(v) => scene.image_processing.contrast = v
    None => ()
  }
  match update.tone_mapping_enabled {
    Some(v) => scene.image_processing.tone_mapping_enabled = v
    None => ()
  }
  on_done()
}

///|
fn SceneContext::pbr_scene_features(self : SceneContext) -> Int32 {
  (match self.environment {
    Some(_) => @material.PBR_HAS_ENV
    None => 0
  }) |
  (if self.image_processing.tone_mapping_enabled {
    @material.PBR_HAS_TONEMAP
  } else {
    0
  })
}

///|
/// Sets or clears the environment skybox primary colour override (upstream
/// `scene.environmentPrimaryColor`; `None` uses the default cubemap tint).
pub fn SceneContext::set_environment_primary_color(
  self : SceneContext,
  color : @math.Color3?,
) -> Unit {
  self.environment_primary_color = color
}
