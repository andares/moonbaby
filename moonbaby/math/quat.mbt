// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/math/create-quat-from-rotation-mat4.ts,
// src/math/write-quat-from-rotation-mat4-into-ref.ts,
// src/math/create-quat-from-look-direction-rh.ts,
// src/math/quat-euler.ts, src/math/quat-babylon-euler.ts.

///|
/// Build a quaternion from a 3x3 rotation basis (column-major element names:
/// m11/m21/m31 = column 0, m12/m22/m32 = column 1, m13/m23/m33 = column 2).
/// Uses Shepperd's trace method, matching Babylon.js
/// `Quaternion.FromRotationMatrix`.
fn quat_from_rotation_basis(
  m11 : Double,
  m12 : Double,
  m13 : Double,
  m21 : Double,
  m22 : Double,
  m23 : Double,
  m31 : Double,
  m32 : Double,
  m33 : Double,
) -> Quat {
  let out = Quat::{ x: 0.0, y: 0.0, z: 0.0, w: 1.0, }
  let trace = m11 + m22 + m33
  if trace > 0.0 {
    let s = 0.5 / (trace + 1.0).sqrt()
    out.x = (m32 - m23) * s
    out.y = (m13 - m31) * s
    out.z = (m21 - m12) * s
    out.w = 0.25 / s
  } else if m11 > m22 && m11 > m33 {
    let s = 2.0 * (1.0 + m11 - m22 - m33).sqrt()
    out.x = 0.25 * s
    out.y = (m12 + m21) / s
    out.z = (m13 + m31) / s
    out.w = (m32 - m23) / s
  } else if m22 > m33 {
    let s = 2.0 * (1.0 + m22 - m11 - m33).sqrt()
    out.x = (m12 + m21) / s
    out.y = 0.25 * s
    out.z = (m23 + m32) / s
    out.w = (m13 - m31) / s
  } else {
    let s = 2.0 * (1.0 + m33 - m11 - m22).sqrt()
    out.x = (m13 + m31) / s
    out.y = (m23 + m32) / s
    out.z = 0.25 * s
    out.w = (m21 - m12) / s
  }
  out
}

///|
/// Build a unit quaternion from the rotation part of a column-major 4x4
/// matrix, matching Babylon.js `Quaternion.FromRotationMatrix`.
pub fn create_quat_from_rotation_mat4(matrix : Mat4) -> Quat {
  quat_from_rotation_basis(
    matrix[0],
    matrix[4],
    matrix[8],
    matrix[1],
    matrix[5],
    matrix[9],
    matrix[2],
    matrix[6],
    matrix[10],
  )
}

///|
/// Write a unit quaternion from the rotation part of a column-major 4x4
/// matrix into caller-owned storage.
pub fn write_quat_from_rotation_mat4_into_ref(
  matrix : Mat4,
  out : Quat,
) -> Quat {
  let q = create_quat_from_rotation_mat4(matrix)
  out.x = q.x
  out.y = q.y
  out.z = q.z
  out.w = q.w
  out
}

///|
/// Build a unit quaternion that orients local +Z onto `forward` and local +Y
/// onto `up`, using a right-handed basis (`right = up x forward`).
pub fn create_quat_from_look_direction_rh(forward : Vec3, up : Vec3) -> Quat {
  let mut fx = forward.x
  let mut fy = forward.y
  let mut fz = forward.z
  let fl_raw = (fx * fx + fy * fy + fz * fz).sqrt()
  let fl = if fl_raw == 0.0 { 1.0 } else { fl_raw }
  fx /= fl
  fy /= fl
  fz /= fl
  let mut rx = up.y * fz - up.z * fy
  let mut ry = up.z * fx - up.x * fz
  let mut rz = up.x * fy - up.y * fx
  let rl_raw = (rx * rx + ry * ry + rz * rz).sqrt()
  let rl = if rl_raw == 0.0 { 1.0 } else { rl_raw }
  rx /= rl
  ry /= rl
  rz /= rl
  let ux = fy * rz - fz * ry
  let uy = fz * rx - fx * rz
  let uz = fx * ry - fy * rx
  quat_from_rotation_basis(rx, ux, fx, ry, uy, fy, rz, uz, fz)
}

///|
/// Euler XYZ → quaternion (intrinsic XYZ order).
pub fn euler_xyz_to_quat_tuple(
  rx : Double,
  ry : Double,
  rz : Double,
) -> (Double, Double, Double, Double) {
  let cx = @cmath.cos(rx * 0.5)
  let sx = @cmath.sin(rx * 0.5)
  let cy = @cmath.cos(ry * 0.5)
  let sy = @cmath.sin(ry * 0.5)
  let cz = @cmath.cos(rz * 0.5)
  let sz = @cmath.sin(rz * 0.5)
  (
    sx * cy * cz + cx * sy * sz,
    cx * sy * cz - sx * cy * sz,
    cx * cy * sz + sx * sy * cz,
    cx * cy * cz - sx * sy * sz,
  )
}

///|
/// Quaternion → Euler XYZ (inverse of `euler_xyz_to_quat_tuple`).
pub fn quat_to_euler_xyz_tuple(
  qx : Double,
  qy : Double,
  qz : Double,
  qw : Double,
) -> (Double, Double, Double) {
  let sin_y = 2.0 * (qx * qz + qw * qy)
  let ry = @cmath.asin((-1.0).max(1.0.min(sin_y)))
  (
    @cmath.atan2(-(2.0 * (qy * qz - qw * qx)), 1.0 - 2.0 * (qx * qx + qy * qy)),
    ry,
    @cmath.atan2(-(2.0 * (qx * qy - qw * qz)), 1.0 - 2.0 * (qy * qy + qz * qz)),
  )
}

///|
/// Write Babylon.js pitch/yaw/roll Euler angles from a quaternion.
pub fn quat_to_babylon_euler_to_ref(
  qx : Double,
  qy : Double,
  qz : Double,
  qw : Double,
  out : Vec3,
) -> Vec3 {
  let z_axis_y = qy * qz - qx * qw
  let sqw = qw * qw
  let sqz = qz * qz
  let sqx = qx * qx
  let sqy = qy * qy
  let z_sin = 2.0 * (qx * qy + qz * qw)
  let z_cos = -sqz - sqx + sqy + sqw
  let cos_x = (z_sin * z_sin + z_cos * z_cos).sqrt()
  if cos_x < 1.0e-8 * (sqx + sqy + sqz + sqw) {
    out.x = if z_axis_y < 0.0 { @cmath.PI / 2.0 } else { -@cmath.PI / 2.0 }
    out.y = 2.0 * @cmath.atan2(qy, qw)
    out.z = 0.0
    out
  } else {
    out.x = @cmath.atan2(-2.0 * z_axis_y, cos_x)
    out.y = @cmath.atan2(2.0 * (qz * qx + qy * qw), sqz - sqx - sqy + sqw)
    out.z = @cmath.atan2(z_sin, z_cos)
    out
  }
}

///|
/// Write Babylon.js alpha/beta/gamma Euler angles from a quaternion.
pub fn quat_to_babylon_alpha_beta_gamma_to_ref(
  qx : Double,
  qy : Double,
  qz : Double,
  qw : Double,
  out : Vec3,
) -> Vec3 {
  let beta = 2.0 *
    @cmath.atan2((qx * qx + qy * qy).sqrt(), (qz * qz + qw * qw).sqrt())
  let gamma_plus_alpha = 2.0 * @cmath.atan2(qz, qw)
  let gamma_minus_alpha = 2.0 * @cmath.atan2(qy, qx)
  out.x = (gamma_plus_alpha - gamma_minus_alpha) / 2.0
  out.y = beta
  out.z = (gamma_plus_alpha + gamma_minus_alpha) / 2.0
  out
}
