// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/math/spherical.ts.

///|
/// Writes the spherical representation of `vector` into `result`.
pub fn spherical_from_vec3_to_ref(
  vector : Vec3,
  result : SphericalCoordinates,
) -> SphericalCoordinates {
  result.radius = (vector.x * vector.x +
  vector.y * vector.y +
  vector.z * vector.z).sqrt()
  result.theta = @cmath.acos(vector.y / result.radius)
  result.phi = @cmath.atan2(vector.z, vector.x)
  result
}

///|
/// Writes the rectangular representation of `spherical` into `result`.
pub fn spherical_to_vec3_to_ref(
  spherical : SphericalCoordinates,
  result : Vec3,
) -> Vec3 {
  let sin_theta = @cmath.sin(spherical.theta)
  result.x = spherical.radius * sin_theta * @cmath.cos(spherical.phi)
  result.y = spherical.radius * @cmath.cos(spherical.theta)
  result.z = spherical.radius * sin_theta * @cmath.sin(spherical.phi)
  result
}

///|
/// Adds two spherical-coordinate values component-wise.
pub fn add_spherical_to_ref(
  left : SphericalCoordinates,
  right : SphericalCoordinates,
  result : SphericalCoordinates,
) -> SphericalCoordinates {
  result.radius = left.radius + right.radius
  result.theta = left.theta + right.theta
  result.phi = left.phi + right.phi
  result
}

///|
/// Subtracts two spherical-coordinate values component-wise.
pub fn subtract_spherical_to_ref(
  left : SphericalCoordinates,
  right : SphericalCoordinates,
  result : SphericalCoordinates,
) -> SphericalCoordinates {
  result.radius = left.radius - right.radius
  result.theta = left.theta - right.theta
  result.phi = left.phi - right.phi
  result
}

///|
/// Multiplies two spherical-coordinate values component-wise.
pub fn multiply_spherical_to_ref(
  left : SphericalCoordinates,
  right : SphericalCoordinates,
  result : SphericalCoordinates,
) -> SphericalCoordinates {
  result.radius = left.radius * right.radius
  result.theta = left.theta * right.theta
  result.phi = left.phi * right.phi
  result
}

///|
/// Divides two spherical-coordinate values component-wise.
pub fn divide_spherical_to_ref(
  left : SphericalCoordinates,
  right : SphericalCoordinates,
  result : SphericalCoordinates,
) -> SphericalCoordinates {
  result.radius = left.radius / right.radius
  result.theta = left.theta / right.theta
  result.phi = left.phi / right.phi
  result
}

///|
/// Scales every component of a spherical-coordinate value.
pub fn scale_spherical_to_ref(
  spherical : SphericalCoordinates,
  scale : Double,
  result : SphericalCoordinates,
) -> SphericalCoordinates {
  result.radius = spherical.radius * scale
  result.theta = spherical.theta * scale
  result.phi = spherical.phi * scale
  result
}
