// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/math/normalize-vec2-to-ref.ts.

///|
/// Writes the unit-length form of `source` into `result`. Zero-length and
/// already-normalized vectors are copied unchanged.
pub fn normalize_vec2_to_ref(source : Vec2, result : Vec2) -> Vec2 {
  let length = @cmath.hypot(source.x, source.y)
  if length == 0.0 || length == 1.0 {
    result.x = source.x
    result.y = source.y
    result
  } else {
    result.x = source.x / length
    result.y = source.y / length
    result
  }
}
