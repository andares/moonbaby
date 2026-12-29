// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/material/material.ts,
// src/material/material-guards.ts, src/material/material-family.ts,
// src/material/material-dirty.ts, src/material/enable-material-uv-transform.ts,
// src/material/material-uv-transform.ts.

///|
/// A material attached to a mesh. Upstream models this as an open interface
/// that every concrete material extends; moonbaby uses a closed enum so the
/// render path can read concrete data without dynamic casts. S4 has Standard
/// and Pbr variants.
pub(all) enum Material {
  Standard(StandardMaterialProps)
  Pbr(PbrMaterialProps)
}

///|
/// Upstream type guard equivalent: true when the material is a PBR material.
pub fn is_pbr_material(material : Material) -> Bool {
  match material {
    Pbr(_) => true
    Standard(_) => false
  }
}

///|
/// Upstream type guard equivalent: true when the material is a Standard material.
pub fn is_standard_material(material : Material) -> Bool {
  match material {
    Standard(_) => true
    Pbr(_) => false
  }
}

///|
/// Public, read-only material-family discriminator ("standard" / "pbr").
pub fn get_material_family(material : Material) -> String? {
  match material {
    Standard(_) => Some("standard")
    Pbr(_) => Some("pbr")
  }
}

///|
/// Marks a material as needing its UBO re-uploaded. Increments a monotonic
/// version shared by every renderable referencing the material.
pub fn mark_material_ubo_dirty(material : Material) -> Unit {
  match material {
    Standard(props) => props._ubo_version = props._ubo_version + 1
    Pbr(props) => props._ubo_version = props._ubo_version + 1
  }
}

///|
/// Current material UBO version (read by the render layer).
pub fn material_ubo_version(material : Material) -> Int32 {
  match material {
    Standard(props) => props._ubo_version
    Pbr(props) => props._ubo_version
  }
}

///|
/// Computes (and caches) the feature bits for any material.
pub fn material_features(material : Material) -> MaterialRenderFeatures {
  match material {
    Standard(props) => standard_material_features(props)
    Pbr(props) => pbr_material_features(props)
  }
}

///|
/// Invalidates the cached feature bits (part of `rebuild_material`).
pub fn invalidate_material_features(material : Material) -> Unit {
  match material {
    Standard(props) => props._render_features = None
    Pbr(props) => props._render_features = None
  }
}

///|
/// Opts a Standard or PBR material into the per-texture UV transform path.
/// Returns `true` before the material's first build (the flag rides the first
/// build) and `false` once features were compiled (needs `rebuild_material`).
pub fn enable_material_uv_transform(material : Material) -> Bool {
  match material {
    Standard(props) => {
      props._has_uv_tx = true
      props._render_features is None
    }
    Pbr(props) => {
      props._has_uv_tx = true
      props._render_features is None
    }
  }
}

///|
/// Returns whether a material source has opted into per-texture UV transforms.
pub fn has_material_uv_transform(material : Material) -> Bool {
  match material {
    Standard(props) => props._has_uv_tx
    Pbr(props) => props._has_uv_tx
  }
}

///|
let standard_uv_offset_enabled : Ref[Bool] = Ref::{ val: false, }

///|
/// Enables `StandardMaterialProps.uv_offset` reads (process-wide opt-in).
pub fn enable_standard_uv_offset() -> Unit {
  standard_uv_offset_enabled.val = true
}

///|
fn standard_uv_offset_is_enabled() -> Bool {
  standard_uv_offset_enabled.val
}

///|
/// Reference equality of two materials (compares the underlying props identity).
pub fn materials_equal(a : Material, b : Material) -> Bool {
  match (a, b) {
    (Standard(x), Standard(y)) => physical_equal(x, y)
    (Pbr(x), Pbr(y)) => physical_equal(x, y)
    _ => false
  }
}

///|
/// Returns the Standard props when the material is Standard.
pub fn as_standard_material(material : Material) -> StandardMaterialProps? {
  match material {
    Standard(props) => Some(props)
    Pbr(_) => None
  }
}

///|
/// Returns the PBR props when the material is PBR.
pub fn as_pbr_material(material : Material) -> PbrMaterialProps? {
  match material {
    Pbr(props) => Some(props)
    Standard(_) => None
  }
}
