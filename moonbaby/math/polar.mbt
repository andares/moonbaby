// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/math/polar.ts.

///|
/// Writes the polar representation of `vector` into `result`.
pub fn polar_from_vec2_to_ref(
  vector : Vec2,
  result : PolarCoordinates,
) -> PolarCoordinates {
  result.radius = @cmath.hypot(vector.x, vector.y)
  result.theta = @cmath.atan2(vector.y, vector.x)
  result
}

///|
/// Writes the rectangular representation of `polar` into `result`.
pub fn polar_to_vec2_to_ref(polar : PolarCoordinates, result : Vec2) -> Vec2 {
  result.x = polar.radius * @cmath.cos(polar.theta)
  result.y = polar.radius * @cmath.sin(polar.theta)
  result
}

///|
/// Adds two polar-coordinate values component-wise.
pub fn add_polar_to_ref(
  left : PolarCoordinates,
  right : PolarCoordinates,
  result : PolarCoordinates,
) -> PolarCoordinates {
  result.radius = left.radius + right.radius
  result.theta = left.theta + right.theta
  result
}

///|
/// Subtracts two polar-coordinate values component-wise.
pub fn subtract_polar_to_ref(
  left : PolarCoordinates,
  right : PolarCoordinates,
  result : PolarCoordinates,
) -> PolarCoordinates {
  result.radius = left.radius - right.radius
  result.theta = left.theta - right.theta
  result
}

///|
/// Multiplies two polar-coordinate values component-wise.
pub fn multiply_polar_to_ref(
  left : PolarCoordinates,
  right : PolarCoordinates,
  result : PolarCoordinates,
) -> PolarCoordinates {
  result.radius = left.radius * right.radius
  result.theta = left.theta * right.theta
  result
}

///|
/// Divides two polar-coordinate values component-wise.
pub fn divide_polar_to_ref(
  left : PolarCoordinates,
  right : PolarCoordinates,
  result : PolarCoordinates,
) -> PolarCoordinates {
  result.radius = left.radius / right.radius
  result.theta = left.theta / right.theta
  result
}

///|
/// Scales both components of a polar-coordinate value.
pub fn scale_polar_to_ref(
  polar : PolarCoordinates,
  scale : Double,
  result : PolarCoordinates,
) -> PolarCoordinates {
  result.radius = polar.radius * scale
  result.theta = polar.theta * scale
  result
}
