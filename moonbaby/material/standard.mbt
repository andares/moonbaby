// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/material/standard/create-standard-material.ts

///|
/// Standard material properties. S2 implements the solid-colour subset:
/// diffuse + emissive colour, alpha, lighting switch and back-face culling.
/// Every field is mutable, matching upstream's plain-data material.
pub(all) struct StandardMaterialProps {
  mut diffuse_color : @math.Color3
  mut emissive_color : @math.Color3
  mut alpha : Double
  mut disable_lighting : Bool
  mut back_face_culling : Bool
}

///|
/// Create a StandardMaterial with Babylon defaults: white diffuse, no
/// emissive, opaque, lighting enabled and back-face culling on.
pub fn create_standard_material() -> StandardMaterialProps {
  {
    diffuse_color: { r: 1.0, g: 1.0, b: 1.0, },
    emissive_color: { r: 0.0, g: 0.0, b: 0.0, },
    alpha: 1.0,
    disable_lighting: false,
    back_face_culling: true,
  }
}
