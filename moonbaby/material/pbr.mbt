// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/material/pbr/pbr-material.ts (S4 direct-lighting subset).

///|
/// PBR material properties (metallic-roughness, direct lighting only in S4).
/// Fields prefixed with `_` hold upstream-internal state.
pub(all) struct PbrMaterialProps {
  mut base_color_texture : @texture.Texture2D?
  mut base_color_factor : @math.Color4?
  mut normal_texture : @texture.Texture2D?
  mut normal_texture_scale : Double
  mut orm_texture : @texture.Texture2D?
  mut emissive_texture : @texture.Texture2D?
  mut double_sided : Bool
  mut alpha : Double
  mut alpha_blend : Bool
  mut environment_intensity : Double
  mut direct_intensity : Double
  mut use_physical_light_falloff : Bool
  mut reflectance : Double
  mut metallic_factor : Double
  mut roughness_factor : Double
  mut _emissive_color : @math.Color3?
  mut _alpha_cut_off : Double?
  mut _has_uv_tx : Bool
  mut _ubo_version : Int32
  mut _render_features : MaterialRenderFeatures?
}

///|
/// Creates PBR properties with upstream defaults. All arguments are optional
/// labelled overrides (the equivalent of upstream's `Partial<PbrMaterialProps>`).
pub fn PbrMaterialProps::new(
  base_color_texture? : @texture.Texture2D,
  base_color_factor? : @math.Color4,
  normal_texture? : @texture.Texture2D,
  normal_texture_scale? : Double,
  orm_texture? : @texture.Texture2D,
  emissive_texture? : @texture.Texture2D,
  double_sided? : Bool,
  alpha? : Double,
  alpha_blend? : Bool,
  environment_intensity? : Double,
  direct_intensity? : Double,
  use_physical_light_falloff? : Bool,
  reflectance? : Double,
  metallic_factor? : Double,
  roughness_factor? : Double,
) -> PbrMaterialProps {
  {
    base_color_texture,
    base_color_factor,
    normal_texture,
    normal_texture_scale: normal_texture_scale.unwrap_or(1.0),
    orm_texture,
    emissive_texture,
    double_sided: double_sided.unwrap_or(false),
    alpha: alpha.unwrap_or(1.0),
    alpha_blend: alpha_blend.unwrap_or(false),
    environment_intensity: environment_intensity.unwrap_or(1.0),
    direct_intensity: direct_intensity.unwrap_or(1.0),
    use_physical_light_falloff: use_physical_light_falloff.unwrap_or(true),
    reflectance: reflectance.unwrap_or(0.04),
    metallic_factor: metallic_factor.unwrap_or(1.0),
    roughness_factor: roughness_factor.unwrap_or(1.0),
    _emissive_color: None,
    _alpha_cut_off: None,
    _has_uv_tx: false,
    _ubo_version: 0,
    _render_features: None,
  }
}

///|
/// Creates a PBR material, copying the public overrides into fresh props and
/// initialising the internal version / feature state.
pub fn create_pbr_material(props? : PbrMaterialProps) -> PbrMaterialProps {
  let source = match props {
    Some(p) => p
    None => PbrMaterialProps::new()
  }
  {
    base_color_texture: source.base_color_texture,
    base_color_factor: source.base_color_factor,
    normal_texture: source.normal_texture,
    normal_texture_scale: source.normal_texture_scale,
    orm_texture: source.orm_texture,
    emissive_texture: source.emissive_texture,
    double_sided: source.double_sided,
    alpha: source.alpha,
    alpha_blend: source.alpha_blend,
    environment_intensity: source.environment_intensity,
    direct_intensity: source.direct_intensity,
    use_physical_light_falloff: source.use_physical_light_falloff,
    reflectance: source.reflectance,
    metallic_factor: source.metallic_factor,
    roughness_factor: source.roughness_factor,
    _emissive_color: source._emissive_color,
    _alpha_cut_off: source._alpha_cut_off,
    _has_uv_tx: source._has_uv_tx,
    _ubo_version: 0,
    _render_features: None,
  }
}

///|
/// Sets the linear-RGB emissive color. Registers the emissive fragment by
/// activating the feature bit on the next feature computation.
pub fn set_pbr_emissive(props : PbrMaterialProps, color : @math.Color3) -> Unit {
  props._emissive_color = Some(color)
}

///|
/// Returns the emissive color if one was set through `set_pbr_emissive`.
pub fn get_pbr_emissive_color(props : PbrMaterialProps) -> @math.Color3? {
  props._emissive_color
}

///|
/// Enables alpha testing on the material: fragments whose base-color alpha
/// times material alpha is below `cutoff` are discarded.
pub fn set_pbr_alpha_cutoff(props : PbrMaterialProps, cutoff : Double) -> Unit {
  props._alpha_cut_off = Some(cutoff)
}

///|
/// Returns the alpha cutoff if one was set through `set_pbr_alpha_cutoff`.
pub fn get_pbr_alpha_cutoff(props : PbrMaterialProps) -> Double? {
  props._alpha_cut_off
}

///|
/// Computes (and caches) the PBR feature bits for a material, mirroring
/// upstream `_computePbrMaterialFeatures` plus the registered extension
/// detections (emissive-color, alpha-test, uv-transform).
pub fn pbr_material_features(
  props : PbrMaterialProps,
) -> MaterialRenderFeatures {
  match props._render_features {
    Some(cached) => cached
    None => {
      let mut features = 0
      match props.emissive_texture {
        Some(_) => features = features | PBR_HAS_EMISSIVE
        None => ()
      }
      match props.normal_texture {
        Some(_) => features = features | PBR_HAS_NORMAL_MAP
        None => ()
      }
      let cutoff = props._alpha_cut_off.unwrap_or(0.0)
      if props.alpha_blend || (cutoff <= 0.0 && props.alpha < 1.0) {
        features = features | PBR_HAS_ALPHA_BLEND
      }
      if props.double_sided {
        features = features | PBR_HAS_DOUBLE_SIDED
      }
      // occlusionStrength defaults to 1.0 upstream (> 0 always sets the bit).
      features = features | PBR_HAS_OCCLUSION
      // Extension detections.
      match props._emissive_color {
        Some(_) => features = features | PBR_HAS_EMISSIVE_COLOR
        None => ()
      }
      if cutoff > 0.0 {
        features = features | PBR_HAS_ALPHA_TEST
      }
      let mut features2 = 0
      if props._has_uv_tx {
        features2 = features2 | PBR2_HAS_UV_TRANSFORM
      }
      match props.base_color_factor {
        Some(_) => features2 = features2 | PBR2_HAS_BASE_COLOR_FACTOR
        None => ()
      }
      let result = MaterialRenderFeatures::{ features, features2, }
      props._render_features = Some(result)
      result
    }
  }
}
