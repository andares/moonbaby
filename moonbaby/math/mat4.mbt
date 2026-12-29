// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/math/mat4.ts,
// src/math/create-*-mat4.ts, src/math/compose-mat4*.ts, src/math/multiply-mat4*.ts,
// src/math/invert-mat4*.ts, src/math/maximize-mat4-in-place.ts,
// src/math/set-mat4-translation.ts, src/math/write-look-at-mat4-lh-into-buffer.ts,
// src/math/write-mat4-from-look-direction-into-buffer.ts,
// src/math/write-mat4-from-quat-into-buffer.ts, src/math/decompose-mat4.ts.

///|
fn allocate_mat4() -> Mat4 {
  FixedArray::make(16, 0.0)
}

///|
fn write_identity_into(out : Mat4) -> Unit {
  out[0] = 1.0
  out[1] = 0.0
  out[2] = 0.0
  out[3] = 0.0
  out[4] = 0.0
  out[5] = 1.0
  out[6] = 0.0
  out[7] = 0.0
  out[8] = 0.0
  out[9] = 0.0
  out[10] = 1.0
  out[11] = 0.0
  out[12] = 0.0
  out[13] = 0.0
  out[14] = 0.0
  out[15] = 1.0
}

///|
/// Create a new identity Mat4.
pub fn create_identity_mat4() -> Mat4 {
  let m = allocate_mat4()
  write_identity_into(m)
  m
}

///|
/// Create a scaling matrix.
pub fn create_scaling_mat4(x : Double, y : Double, z : Double) -> Mat4 {
  let out = allocate_mat4()
  out[0] = x
  out[5] = y
  out[10] = z
  out[15] = 1.0
  out
}

///|
/// Create a translation matrix.
pub fn create_translation_mat4(x : Double, y : Double, z : Double) -> Mat4 {
  let out = create_identity_mat4()
  out[12] = x
  out[13] = y
  out[14] = z
  out
}

///|
/// Write an LH look-at view matrix into `out` without allocating (matches
/// Babylon.js `Matrix.LookAtLHToRef`). Degenerate input writes identity.
pub fn write_look_at_mat4_lh_into_buffer(
  out : Mat4,
  eye : Vec3,
  target : Vec3,
  up : Vec3,
) -> Unit {
  let mut zx = target.x - eye.x
  let mut zy = target.y - eye.y
  let mut zz = target.z - eye.z
  let z_len = (zx * zx + zy * zy + zz * zz).sqrt()
  if z_len < 1.0e-10 {
    write_identity_into(out)
    return
  }
  let inv_z = 1.0 / z_len
  zx *= inv_z
  zy *= inv_z
  zz *= inv_z
  let mut xx = up.y * zz - up.z * zy
  let mut xy = up.z * zx - up.x * zz
  let mut xz = up.x * zy - up.y * zx
  let x_len = (xx * xx + xy * xy + xz * xz).sqrt()
  if x_len < 1.0e-10 {
    write_identity_into(out)
    return
  }
  let inv_x = 1.0 / x_len
  xx *= inv_x
  xy *= inv_x
  xz *= inv_x
  let yx = zy * xz - zz * xy
  let yy = zz * xx - zx * xz
  let yz = zx * xy - zy * xx
  out[0] = xx
  out[1] = yx
  out[2] = zx
  out[3] = 0.0
  out[4] = xy
  out[5] = yy
  out[6] = zy
  out[7] = 0.0
  out[8] = xz
  out[9] = yz
  out[10] = zz
  out[11] = 0.0
  out[12] = -(xx * eye.x + xy * eye.y + xz * eye.z)
  out[13] = -(yx * eye.x + yy * eye.y + yz * eye.z)
  out[14] = -(zx * eye.x + zy * eye.y + zz * eye.z)
  out[15] = 1.0
}

///|
/// Left-handed look-at matrix matching Babylon.js `Matrix.LookAtLH`.
pub fn create_look_at_mat4_lh(eye : Vec3, target : Vec3, up : Vec3) -> Mat4 {
  let out = allocate_mat4()
  write_look_at_mat4_lh_into_buffer(out, eye, target, up)
  out
}

///|
fn write_basis(
  out : Mat4,
  x0 : Double,
  x1 : Double,
  x2 : Double,
  y0 : Double,
  y1 : Double,
  y2 : Double,
  z0 : Double,
  z1 : Double,
  z2 : Double,
) -> Mat4 {
  out[0] = x0
  out[1] = x1
  out[2] = x2
  out[3] = 0.0
  out[4] = y0
  out[5] = y1
  out[6] = y2
  out[7] = 0.0
  out[8] = z0
  out[9] = z1
  out[10] = z2
  out[11] = 0.0
  out[12] = 0.0
  out[13] = 0.0
  out[14] = 0.0
  out[15] = 1.0
  out
}

///|
/// Write an orientation matrix that maps local +Z to `forward` and local +Y to
/// `up`. Inputs must be normalized and orthogonal.
pub fn write_mat4_from_look_direction_lh_into_buffer(
  out : Mat4,
  forward : Vec3,
  up : Vec3,
) -> Mat4 {
  write_basis(
    out,
    up.y * forward.z - up.z * forward.y,
    up.z * forward.x - up.x * forward.z,
    up.x * forward.y - up.y * forward.x,
    up.x,
    up.y,
    up.z,
    forward.x,
    forward.y,
    forward.z,
  )
}

///|
/// Write an orientation matrix that maps local -Z to `forward` and local +Y to
/// `up`. Inputs must be normalized and orthogonal.
pub fn write_mat4_from_look_direction_rh_into_buffer(
  out : Mat4,
  forward : Vec3,
  up : Vec3,
) -> Mat4 {
  let back_x = -forward.x
  let back_y = -forward.y
  let back_z = -forward.z
  write_basis(
    out,
    up.y * back_z - up.z * back_y,
    up.z * back_x - up.x * back_z,
    up.x * back_y - up.y * back_x,
    up.x,
    up.y,
    up.z,
    back_x,
    back_y,
    back_z,
  )
}

///|
/// Compose translation * rotation (unit quaternion) * scale into
/// `dst[off..off+16]` without allocating. Writes all 16 values.
pub fn compose_mat4_into_buffer(
  dst : Mat4,
  off : Int32,
  tx : Double,
  ty : Double,
  tz : Double,
  qx : Double,
  qy : Double,
  qz : Double,
  qw : Double,
  sx : Double,
  sy : Double,
  sz : Double,
) -> Unit {
  let xx = qx * qx
  let yy = qy * qy
  let zz = qz * qz
  let xy = qx * qy
  let xz = qx * qz
  let yz = qy * qz
  let wx = qw * qx
  let wy = qw * qy
  let wz = qw * qz
  dst[off] = (1.0 - 2.0 * (yy + zz)) * sx
  dst[off + 1] = 2.0 * (xy + wz) * sx
  dst[off + 2] = 2.0 * (xz - wy) * sx
  dst[off + 3] = 0.0
  dst[off + 4] = 2.0 * (xy - wz) * sy
  dst[off + 5] = (1.0 - 2.0 * (xx + zz)) * sy
  dst[off + 6] = 2.0 * (yz + wx) * sy
  dst[off + 7] = 0.0
  dst[off + 8] = 2.0 * (xz + wy) * sz
  dst[off + 9] = 2.0 * (yz - wx) * sz
  dst[off + 10] = (1.0 - 2.0 * (xx + yy)) * sz
  dst[off + 11] = 0.0
  dst[off + 12] = tx
  dst[off + 13] = ty
  dst[off + 14] = tz
  dst[off + 15] = 1.0
}

///|
/// Compose TRS (translation * rotation * scale) into a single Mat4.
pub fn compose_mat4(
  tx : Double,
  ty : Double,
  tz : Double,
  qx : Double,
  qy : Double,
  qz : Double,
  qw : Double,
  sx : Double,
  sy : Double,
  sz : Double,
) -> Mat4 {
  let out = allocate_mat4()
  compose_mat4_into_buffer(out, 0, tx, ty, tz, qx, qy, qz, qw, sx, sy, sz)
  out
}

///|
/// Write a rotation matrix from a quaternion into an existing matrix buffer.
pub fn write_mat4_from_quat_into_buffer(
  out : Mat4,
  qx : Double,
  qy : Double,
  qz : Double,
  qw : Double,
) -> Mat4 {
  compose_mat4_into_buffer(out, 0, 0.0, 0.0, 0.0, qx, qy, qz, qw, 1.0, 1.0, 1.0)
  out
}

///|
/// Create a rotation matrix from a quaternion.
pub fn create_mat4_from_quat(
  qx : Double,
  qy : Double,
  qz : Double,
  qw : Double,
) -> Mat4 {
  let out = allocate_mat4()
  compose_mat4_into_buffer(out, 0, 0.0, 0.0, 0.0, qx, qy, qz, qw, 1.0, 1.0, 1.0)
  out
}

///|
fn write_perspective_mat4_lh_into_buffer(
  out : Mat4,
  fov : Double,
  aspect : Double,
  near : Double,
  far : Double,
) -> Unit {
  let tan = 1.0 / @cmath.tan(fov * 0.5)
  let range = far - near
  out[0] = tan / aspect
  out[5] = tan
  out[10] = -near / range
  out[11] = 1.0
  out[14] = far * near / range
}

///|
/// Reverse-Z perspective projection (left-handed, zero-to-one depth).
pub fn create_perspective_mat4_lh(
  fov : Double,
  aspect : Double,
  near : Double,
  far : Double,
) -> Mat4 {
  let out = allocate_mat4()
  write_perspective_mat4_lh_into_buffer(out, fov, aspect, near, far)
  out
}

///|
/// Multiply `a[i..i+16] * b[j..j+16]` (column-major) into `dst[d..d+16]`
/// without allocating. `dst` may alias `a` or `b` at matching offsets.
pub fn multiply_mat4_into_buffer(
  dst : Mat4,
  d : Int32,
  a : Mat4,
  i : Int32,
  b : Mat4,
  j : Int32,
) -> Unit {
  let a0 = a[i]
  let a1 = a[i + 1]
  let a2 = a[i + 2]
  let a3 = a[i + 3]
  let a4 = a[i + 4]
  let a5 = a[i + 5]
  let a6 = a[i + 6]
  let a7 = a[i + 7]
  let a8 = a[i + 8]
  let a9 = a[i + 9]
  let a10 = a[i + 10]
  let a11 = a[i + 11]
  let a12 = a[i + 12]
  let a13 = a[i + 13]
  let a14 = a[i + 14]
  let a15 = a[i + 15]
  let mut b0 = b[j]
  let mut b1 = b[j + 1]
  let mut b2 = b[j + 2]
  let mut b3 = b[j + 3]
  dst[d] = a0 * b0 + a4 * b1 + a8 * b2 + a12 * b3
  dst[d + 1] = a1 * b0 + a5 * b1 + a9 * b2 + a13 * b3
  dst[d + 2] = a2 * b0 + a6 * b1 + a10 * b2 + a14 * b3
  dst[d + 3] = a3 * b0 + a7 * b1 + a11 * b2 + a15 * b3
  b0 = b[j + 4]
  b1 = b[j + 5]
  b2 = b[j + 6]
  b3 = b[j + 7]
  dst[d + 4] = a0 * b0 + a4 * b1 + a8 * b2 + a12 * b3
  dst[d + 5] = a1 * b0 + a5 * b1 + a9 * b2 + a13 * b3
  dst[d + 6] = a2 * b0 + a6 * b1 + a10 * b2 + a14 * b3
  dst[d + 7] = a3 * b0 + a7 * b1 + a11 * b2 + a15 * b3
  b0 = b[j + 8]
  b1 = b[j + 9]
  b2 = b[j + 10]
  b3 = b[j + 11]
  dst[d + 8] = a0 * b0 + a4 * b1 + a8 * b2 + a12 * b3
  dst[d + 9] = a1 * b0 + a5 * b1 + a9 * b2 + a13 * b3
  dst[d + 10] = a2 * b0 + a6 * b1 + a10 * b2 + a14 * b3
  dst[d + 11] = a3 * b0 + a7 * b1 + a11 * b2 + a15 * b3
  b0 = b[j + 12]
  b1 = b[j + 13]
  b2 = b[j + 14]
  b3 = b[j + 15]
  dst[d + 12] = a0 * b0 + a4 * b1 + a8 * b2 + a12 * b3
  dst[d + 13] = a1 * b0 + a5 * b1 + a9 * b2 + a13 * b3
  dst[d + 14] = a2 * b0 + a6 * b1 + a10 * b2 + a14 * b3
  dst[d + 15] = a3 * b0 + a7 * b1 + a11 * b2 + a15 * b3
}

///|
/// Multiply two Mat4: `out = a * b` (column-major).
pub fn multiply_mat4(a : Mat4, b : Mat4) -> Mat4 {
  let out = allocate_mat4()
  multiply_mat4_into_buffer(out, 0, a, 0, b, 0)
  out
}

///|
/// Compute inverse of a Mat4. Returns `None` if singular.
pub fn invert_mat4(input : Mat4) -> Mat4? {
  let m = input
  let a00 = m[0]
  let a01 = m[1]
  let a02 = m[2]
  let a03 = m[3]
  let a10 = m[4]
  let a11 = m[5]
  let a12 = m[6]
  let a13 = m[7]
  let a20 = m[8]
  let a21 = m[9]
  let a22 = m[10]
  let a23 = m[11]
  let a30 = m[12]
  let a31 = m[13]
  let a32 = m[14]
  let a33 = m[15]
  let b00 = a00 * a11 - a01 * a10
  let b01 = a00 * a12 - a02 * a10
  let b02 = a00 * a13 - a03 * a10
  let b03 = a01 * a12 - a02 * a11
  let b04 = a01 * a13 - a03 * a11
  let b05 = a02 * a13 - a03 * a12
  let b06 = a20 * a31 - a21 * a30
  let b07 = a20 * a32 - a22 * a30
  let b08 = a20 * a33 - a23 * a30
  let b09 = a21 * a32 - a22 * a31
  let b10 = a21 * a33 - a23 * a31
  let b11 = a22 * a33 - a23 * a32
  let mut det = b00 * b11 -
    b01 * b10 +
    b02 * b09 +
    b03 * b08 -
    b04 * b07 +
    b05 * b06
  if det.abs() < 1.0e-10 {
    return None
  }
  det = 1.0 / det
  let out = allocate_mat4()
  out[0] = (a11 * b11 - a12 * b10 + a13 * b09) * det
  out[1] = (a02 * b10 - a01 * b11 - a03 * b09) * det
  out[2] = (a31 * b05 - a32 * b04 + a33 * b03) * det
  out[3] = (a22 * b04 - a21 * b05 - a23 * b03) * det
  out[4] = (a12 * b08 - a10 * b11 - a13 * b07) * det
  out[5] = (a00 * b11 - a02 * b08 + a03 * b07) * det
  out[6] = (a32 * b02 - a30 * b05 - a33 * b01) * det
  out[7] = (a20 * b05 - a22 * b02 + a23 * b01) * det
  out[8] = (a10 * b10 - a11 * b08 + a13 * b06) * det
  out[9] = (a01 * b08 - a00 * b10 - a03 * b06) * det
  out[10] = (a30 * b04 - a31 * b02 + a33 * b00) * det
  out[11] = (a21 * b02 - a20 * b04 - a23 * b00) * det
  out[12] = (a11 * b07 - a10 * b09 - a12 * b06) * det
  out[13] = (a00 * b09 - a01 * b07 + a02 * b06) * det
  out[14] = (a31 * b01 - a30 * b03 - a32 * b00) * det
  out[15] = (a20 * b03 - a21 * b01 + a22 * b00) * det
  Some(out)
}

///|
/// Write the inverse of `input` into `result`; returns `false` when singular
/// relative to its own magnitude or when the inverse is not finite.
pub fn try_invert_mat4_to_ref(input : Mat4, result : Mat4) -> Bool {
  let a00 = input[0]
  let a01 = input[1]
  let a02 = input[2]
  let a03 = input[3]
  let a10 = input[4]
  let a11 = input[5]
  let a12 = input[6]
  let a13 = input[7]
  let a20 = input[8]
  let a21 = input[9]
  let a22 = input[10]
  let a23 = input[11]
  let a30 = input[12]
  let a31 = input[13]
  let a32 = input[14]
  let a33 = input[15]
  let b00 = a00 * a11 - a01 * a10
  let b01 = a00 * a12 - a02 * a10
  let b02 = a00 * a13 - a03 * a10
  let b03 = a01 * a12 - a02 * a11
  let b04 = a01 * a13 - a03 * a11
  let b05 = a02 * a13 - a03 * a12
  let b06 = a20 * a31 - a21 * a30
  let b07 = a20 * a32 - a22 * a30
  let b08 = a20 * a33 - a23 * a30
  let b09 = a21 * a32 - a22 * a31
  let b10 = a21 * a33 - a23 * a31
  let b11 = a22 * a33 - a23 * a32
  let mut det = b00 * b11 -
    b01 * b10 +
    b02 * b09 +
    b03 * b08 -
    b04 * b07 +
    b05 * b06
  let magnitude = ((a00 * a11).abs() + (a01 * a10).abs()) *
    ((a22 * a33).abs() + (a23 * a32).abs()) +
    ((a00 * a12).abs() + (a02 * a10).abs()) *
    ((a21 * a33).abs() + (a23 * a31).abs()) +
    ((a00 * a13).abs() + (a03 * a10).abs()) *
    ((a21 * a32).abs() + (a22 * a31).abs()) +
    ((a01 * a12).abs() + (a02 * a11).abs()) *
    ((a20 * a33).abs() + (a23 * a30).abs()) +
    ((a01 * a13).abs() + (a03 * a11).abs()) *
    ((a20 * a32).abs() + (a22 * a30).abs()) +
    ((a02 * a13).abs() + (a03 * a12).abs()) *
    ((a20 * a31).abs() + (a21 * a30).abs())
  if !det.is_finite() || det.abs() <= 1.0e-10 * magnitude {
    return false
  }
  det = 1.0 / det
  result[0] = (a11 * b11 - a12 * b10 + a13 * b09) * det
  result[1] = (a02 * b10 - a01 * b11 - a03 * b09) * det
  result[2] = (a31 * b05 - a32 * b04 + a33 * b03) * det
  result[3] = (a22 * b04 - a21 * b05 - a23 * b03) * det
  result[4] = (a12 * b08 - a10 * b11 - a13 * b07) * det
  result[5] = (a00 * b11 - a02 * b08 + a03 * b07) * det
  result[6] = (a32 * b02 - a30 * b05 - a33 * b01) * det
  result[7] = (a20 * b05 - a22 * b02 + a23 * b01) * det
  result[8] = (a10 * b10 - a11 * b08 + a13 * b06) * det
  result[9] = (a01 * b08 - a00 * b10 - a03 * b06) * det
  result[10] = (a30 * b04 - a31 * b02 + a33 * b00) * det
  result[11] = (a21 * b02 - a20 * b04 - a23 * b00) * det
  result[12] = (a11 * b07 - a10 * b09 - a12 * b06) * det
  result[13] = (a00 * b09 - a01 * b07 + a02 * b06) * det
  result[14] = (a31 * b01 - a30 * b03 - a32 * b00) * det
  result[15] = (a20 * b03 - a21 * b01 + a22 * b00) * det
  for index in 0..<16 {
    if !result[index].is_finite() {
      return false
    }
  }
  true
}

///|
/// Replaces every element of `target` with the larger value from `target` and
/// `other`.
pub fn maximize_mat4_in_place(
  target : Mat4,
  other : FixedArray[Double],
) -> Mat4 {
  for index in 0..<16 {
    target[index] = target[index].max(other[index])
  }
  target
}

///|
/// Set the translation components of a 4x4 matrix in place.
pub fn set_mat4_translation(
  matrix : Mat4,
  x : Double,
  y : Double,
  z : Double,
) -> Mat4 {
  matrix[12] = x
  matrix[13] = y
  matrix[14] = z
  matrix
}

///|
fn mat4_determinant3(m : Mat4) -> Double {
  m[0] * (m[5] * m[10] - m[6] * m[9]) -
  m[4] * (m[1] * m[10] - m[2] * m[9]) +
  m[8] * (m[1] * m[6] - m[2] * m[5])
}

///|
/// Decompose a column-major 4x4 affine matrix into translation, rotation (unit
/// quaternion), and scale. A mirrored matrix folds its reflection into a
/// negative Y scale; a degenerate axis (< 1e-8) is tolerated.
pub fn decompose_mat4(m : Mat4) -> DecomposedTransform {
  let sx = (m[0] * m[0] + m[1] * m[1] + m[2] * m[2]).sqrt()
  let sy_abs = (m[4] * m[4] + m[5] * m[5] + m[6] * m[6]).sqrt()
  let sz = (m[8] * m[8] + m[9] * m[9] + m[10] * m[10]).sqrt()
  let sy = if mat4_determinant3(m) < 0.0 { -sy_abs } else { sy_abs }
  let inv_sx = if sx > 1.0e-8 { 1.0 / sx } else { 0.0 }
  let inv_sy = if sy_abs > 1.0e-8 { 1.0 / sy } else { 0.0 }
  let inv_sz = if sz > 1.0e-8 { 1.0 / sz } else { 0.0 }
  let q = quat_from_rotation_basis(
    m[0] * inv_sx,
    m[4] * inv_sy,
    m[8] * inv_sz,
    m[1] * inv_sx,
    m[5] * inv_sy,
    m[9] * inv_sz,
    m[2] * inv_sx,
    m[6] * inv_sy,
    m[10] * inv_sz,
  )
  let inv_len = 1.0 / (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w).sqrt()
  {
    translation: { x: m[12], y: m[13], z: m[14], },
    rotation: {
      x: q.x * inv_len,
      y: q.y * inv_len,
      z: q.z * inv_len,
      w: q.w * inv_len,
    },
    scale: { x: sx, y: sy, z: sz, },
  }
}
