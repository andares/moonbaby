// Math value types ported from `@babylonjs/lite@1.48.0` (Apache-2.0):
// src/math/types.ts, src/math/spherical.ts, src/math/polar.ts,
// src/picking/ray.ts, src/math/mat4.ts.

///|
/// 3-component vector as a fixed-length `(x, y, z)` tuple.
pub type Vec3Tuple = (Double, Double, Double)

///|
/// A 3-component color/vector expressed as a readonly tuple.
pub type GridVec3 = (Double, Double, Double)

///|
/// RGBA color as a readonly `(r, g, b, a)` tuple.
pub type CompatColor4 = (Double, Double, Double, Double)

///|
/// Axis-aligned bounding box: `(min_xyz, max_xyz)`.
pub type Aabb = (Vec3Tuple, Vec3Tuple)

///|
/// A column-major 4x4 matrix (`m[col * 4 + row]`, 16 values).
pub type Mat4 = FixedArray[Double]

///|
#derive(Eq, Debug)
pub(all) struct Vec2 {
  mut x : Double
  mut y : Double
}

///|
#derive(Eq, Debug)
pub(all) struct Vec3 {
  mut x : Double
  mut y : Double
  mut z : Double
}

///|
#derive(Eq, Debug)
pub(all) struct Vec4 {
  mut x : Double
  mut y : Double
  mut z : Double
  mut w : Double
}

///|
#derive(Eq, Debug)
pub(all) struct Quat {
  mut x : Double
  mut y : Double
  mut z : Double
  mut w : Double
}

///|
#derive(Eq, Debug)
pub(all) struct Color3 {
  mut r : Double
  mut g : Double
  mut b : Double
}

///|
#derive(Eq, Debug)
pub(all) struct Color4 {
  mut r : Double
  mut g : Double
  mut b : Double
  mut a : Double
}

///|
/// A ray defined by origin, direction, and length.
#derive(Eq, Debug)
pub(all) struct Ray {
  origin : Vec3Tuple
  direction : Vec3Tuple
  length : Double
}

///|
#derive(Eq, Debug)
pub(all) struct SphericalCoordinates {
  mut radius : Double
  mut theta : Double
  mut phi : Double
}

///|
#derive(Eq, Debug)
pub(all) struct PolarCoordinates {
  mut radius : Double
  mut theta : Double
}

///|
/// Translation, rotation (unit quaternion), and per-axis scale.
#derive(Eq, Debug)
pub(all) struct DecomposedTransform {
  translation : Vec3
  rotation : Quat
  scale : Vec3
}
