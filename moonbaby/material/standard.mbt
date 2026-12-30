// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/material/standard/create-standard-material.ts

///|
/// Standard material properties. Every public field is mutable, matching
/// upstream's plain-data material. Fields prefixed with `_` hold the internal
/// version / feature / UV-transform state upstream keeps on the material.
pub(all) struct StandardMaterialProps {
  mut diffuse_color : @math.Color3
  mut emissive_color : @math.Color3
  mut alpha : Double
  mut disable_lighting : Bool
  mut back_face_culling : Bool
  mut specular_color : @math.Color3
  mut specular_power : Double
  mut ambient_color : @math.Color3
  mut diffuse_texture : @texture.Texture2D?
  mut diffuse_coord_index : Int32
  mut uv_scale : (Double, Double)
  mut uv_offset : (Double, Double)
  mut alpha_cut_off : Double
  mut reflection_level : Double
  mut _reflection_cube_texture : @texture.CubeTexture?
  mut _has_uv_tx : Bool
  mut _soft_transparent_shadow : Bool
  mut _shadow_caster_material : Material?
  mut _ubo_version : Int32
  mut _render_features : MaterialRenderFeatures?
}

///|
/// Create a StandardMaterial with Babylon defaults: white diffuse and specular,
/// black emissive/ambient, opaque, lighting enabled, back-face culling on,
/// specular power 64, identity UV transform and no diffuse texture.
pub fn create_standard_material() -> StandardMaterialProps {
  {
    diffuse_color: { r: 1.0, g: 1.0, b: 1.0, },
    emissive_color: { r: 0.0, g: 0.0, b: 0.0, },
    alpha: 1.0,
    disable_lighting: false,
    back_face_culling: true,
    specular_color: { r: 1.0, g: 1.0, b: 1.0, },
    specular_power: 64.0,
    ambient_color: { r: 0.0, g: 0.0, b: 0.0, },
    diffuse_texture: None,
    diffuse_coord_index: 0,
    uv_scale: (1.0, 1.0),
    uv_offset: (0.0, 0.0),
    alpha_cut_off: 0.0,
    reflection_level: 1.0,
    _reflection_cube_texture: None,
    _has_uv_tx: false,
    _soft_transparent_shadow: false,
    _shadow_caster_material: None,
    _ubo_version: 0,
    _render_features: None,
  }
}

///|
/// Computes (and caches) the Standard feature bits for a material.
pub fn standard_material_features(
  props : StandardMaterialProps,
) -> MaterialRenderFeatures {
  match props._render_features {
    Some(cached) => cached
    None => {
      let mut features = 0
      match props.diffuse_texture {
        Some(_) => features = features | STD_HAS_DIFFUSE_TEXTURE
        None => ()
      }
      if !props.back_face_culling {
        features = features | STD_DOUBLE_SIDED
      }
      if props.disable_lighting {
        features = features | STD_DISABLE_LIGHTING
      }
      if props.alpha < 1.0 {
        features = features | STD_MATERIAL_ALPHA_BLEND
      }
      if props._has_uv_tx {
        features = features | STD_HAS_UV_TRANSFORM
      }
      match props._reflection_cube_texture {
        Some(_) => features = features | STD_HAS_CUBE_REFLECTION
        None => ()
      }
      let result = MaterialRenderFeatures::{ features, features2: 0, }
      props._render_features = Some(result)
      result
    }
  }
}

///|
/// Sets (or clears with `None` / omitted) the cube reflection texture on a
/// Standard material (upstream `setStandardReflectionCubeTexture`). Enabling
/// or clearing changes the material feature bits and therefore requires
/// `rebuild_material`; changing `reflection_level` afterwards uses
/// `mark_material_ubo_dirty`.
pub fn set_standard_reflection_cube_texture(
  mat : StandardMaterialProps,
  cube? : @texture.CubeTexture,
) -> Unit {
  mat._reflection_cube_texture = cube
}

///|
/// Returns the current cube reflection texture (upstream
/// `getStandardReflectionCubeTexture`).
pub fn get_standard_reflection_cube_texture(
  mat : StandardMaterialProps,
) -> @texture.CubeTexture? {
  mat._reflection_cube_texture
}
