// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/material/material.ts

///|
/// A material attached to a mesh. Upstream models this as an open interface
/// that every concrete material extends; moonbaby uses a closed enum so the
/// render path can read concrete data without dynamic casts. S2 only has the
/// Standard variant (see `docs/divergences.md`).
pub(all) enum Material {
  Standard(StandardMaterialProps)
}
