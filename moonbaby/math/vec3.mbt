// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/math/vec3*.ts,
// src/math/add-vec3.ts, src/math/subtract-vec3.ts, src/math/scale-vec3.ts,
// src/math/cross-vec3.ts, src/math/dot-vec3.ts, src/math/length-vec3.ts,
// src/math/normalize-vec3*.ts, src/math/negate-vec3.ts, src/math/lerp-vec3.ts,
// src/math/slerp-vec3-to-ref.ts, src/math/write-vec3.ts.

///|
fn hypot3(x : Double, y : Double, z : Double) -> Double {
  @cmath.hypot(@cmath.hypot(x, y), z)
}

///|
fn hypot4(x : Double, y : Double, z : Double, w : Double) -> Double {
  @cmath.hypot(@cmath.hypot(x, y), @cmath.hypot(z, w))
}

///|
/// Create a plain `{ x, y, z }` vector object.
pub fn vec3(x : Double, y : Double, z : Double) -> Vec3 {
  { x, y, z, }
}

///|
/// Unit vector pointing up on the positive Y axis.
pub let vec3_up : Vec3 = { x: 0.0, y: 1.0, z: 0.0, }

///|
/// Write Vec3 into a `FixedArray[Double]` at the given offset (for uniform buffers).
pub fn write_vec3(out : FixedArray[Double], offset : Int32, v : Vec3) -> Unit {
  out[offset] = v.x
  out[offset + 1] = v.y
  out[offset + 2] = v.z
}

///|
/// Add two vectors component-wise.
pub fn add_vec3(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z, }
}

///|
/// Add two vectors into `out`.
pub fn add_vec3_to_ref(a : Vec3, b : Vec3, out : Vec3) -> Vec3 {
  out.x = a.x + b.x
  out.y = a.y + b.y
  out.z = a.z + b.z
  out
}

///|
/// Add `b` into `target`.
pub fn add_vec3_in_place(target : Vec3, b : Vec3) -> Vec3 {
  add_vec3_to_ref(target, b, target)
}

///|
/// Subtract vector `b` from vector `a` component-wise.
pub fn subtract_vec3(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z, }
}

///|
/// Subtract vector `b` from vector `a` into `out`.
pub fn subtract_vec3_to_ref(a : Vec3, b : Vec3, out : Vec3) -> Vec3 {
  out.x = a.x - b.x
  out.y = a.y - b.y
  out.z = a.z - b.z
  out
}

///|
/// Subtract `b` from `target`.
pub fn subtract_vec3_in_place(target : Vec3, b : Vec3) -> Vec3 {
  subtract_vec3_to_ref(target, b, target)
}

///|
/// Multiply every component of `v` by scalar `s`.
pub fn scale_vec3(v : Vec3, s : Double) -> Vec3 {
  { x: v.x * s, y: v.y * s, z: v.z * s, }
}

///|
/// Multiply every component of `v` by scalar `s` into `out`.
pub fn scale_vec3_to_ref(v : Vec3, s : Double, out : Vec3) -> Vec3 {
  out.x = v.x * s
  out.y = v.y * s
  out.z = v.z * s
  out
}

///|
/// Multiply every component of `target` by scalar `s`.
pub fn scale_vec3_in_place(target : Vec3, s : Double) -> Vec3 {
  scale_vec3_to_ref(target, s, target)
}

///|
/// Compute the right-handed cross product `a x b`.
pub fn cross_vec3(a : Vec3, b : Vec3) -> Vec3 {
  {
    x: a.y * b.z - a.z * b.y,
    y: a.z * b.x - a.x * b.z,
    z: a.x * b.y - a.y * b.x,
  }
}

///|
/// Compute the right-handed cross product `a x b` into `out`.
pub fn cross_vec3_to_ref(a : Vec3, b : Vec3, out : Vec3) -> Vec3 {
  let x = a.y * b.z - a.z * b.y
  let y = a.z * b.x - a.x * b.z
  let z = a.x * b.y - a.y * b.x
  out.x = x
  out.y = y
  out.z = z
  out
}

///|
/// Replace `target` with `target x b`.
pub fn cross_vec3_in_place(target : Vec3, b : Vec3) -> Vec3 {
  cross_vec3_to_ref(target, b, target)
}

///|
/// Compute the dot product of two vectors.
pub fn dot_vec3(a : Vec3, b : Vec3) -> Double {
  a.x * b.x + a.y * b.y + a.z * b.z
}

///|
/// Compute the Euclidean length of a vector.
pub fn length_vec3(v : Vec3) -> Double {
  (v.x * v.x + v.y * v.y + v.z * v.z).sqrt()
}

///|
/// Linearly interpolate from vector `a` to vector `b` by factor `t`.
pub fn lerp_vec3(a : Vec3, b : Vec3, t : Double) -> Vec3 {
  {
    x: a.x + (b.x - a.x) * t,
    y: a.y + (b.y - a.y) * t,
    z: a.z + (b.z - a.z) * t,
  }
}

///|
/// Linearly interpolate from vector `a` to vector `b` by factor `t` into `out`.
pub fn lerp_vec3_to_ref(a : Vec3, b : Vec3, t : Double, out : Vec3) -> Vec3 {
  out.x = a.x + (b.x - a.x) * t
  out.y = a.y + (b.y - a.y) * t
  out.z = a.z + (b.z - a.z) * t
  out
}

///|
/// Linearly interpolate `target` toward `b` by factor `t`.
pub fn lerp_vec3_in_place(target : Vec3, b : Vec3, t : Double) -> Vec3 {
  lerp_vec3_to_ref(target, b, t, target)
}

///|
/// Negate every vector component.
pub fn negate_vec3(v : Vec3) -> Vec3 {
  { x: -v.x, y: -v.y, z: -v.z, }
}

///|
/// Negate every vector component into `out`.
pub fn negate_vec3_to_ref(v : Vec3, out : Vec3) -> Vec3 {
  out.x = -v.x
  out.y = -v.y
  out.z = -v.z
  out
}

///|
/// Negate `target` in place.
pub fn negate_vec3_in_place(target : Vec3) -> Vec3 {
  negate_vec3_to_ref(target, target)
}

///|
/// Normalize a `Vec3` object, returning `{ x: 0, y: 0, z: 0 }` for degenerate input.
pub fn normalize_vec3(v : Vec3) -> Vec3 {
  let len = length_vec3(v)
  if len <= 1.0e-10 {
    { x: 0.0, y: 0.0, z: 0.0, }
  } else {
    let inv = 1.0 / len
    { x: v.x * inv, y: v.y * inv, z: v.z * inv, }
  }
}

///|
/// Normalize `v` into `out`, writing zero for degenerate input.
pub fn normalize_vec3_to_ref(
  v : Vec3,
  out : Vec3,
  epsilon~ : Double = 1.0e-10,
) -> Vec3 {
  let len = hypot3(v.x, v.y, v.z)
  if len <= epsilon {
    out.x = 0.0
    out.y = 0.0
    out.z = 0.0
    out
  } else {
    let inv = 1.0 / len
    out.x = v.x * inv
    out.y = v.y * inv
    out.z = v.z * inv
    out
  }
}

///|
/// Normalize `target` in place, writing zero for degenerate input.
pub fn normalize_vec3_in_place(
  target : Vec3,
  epsilon~ : Double = 1.0e-10,
) -> Vec3 {
  normalize_vec3_to_ref(target, target, epsilon~)
}

///|
/// Normalizes `(x, y, z)` to unit length, or `(0, 1, 0)` when degenerate.
pub fn normalize_vec3_tuple_or_up(
  x : Double,
  y : Double,
  z : Double,
  epsilon~ : Double = 1.0e-10,
) -> Vec3Tuple {
  let len = hypot3(x, y, z)
  if len <= epsilon {
    (0.0, 1.0, 0.0)
  } else {
    (x / len, y / len, z / len)
  }
}

///|
/// Spherically interpolates vector direction and linearly interpolates magnitude.
pub fn slerp_vec3_to_ref(
  start : Vec3,
  end : Vec3,
  amount : Double,
  result : Vec3,
) -> Vec3 {
  let t = 0.0.max(amount).min(1.0)
  let start_length = (start.x * start.x + start.y * start.y + start.z * start.z).sqrt()
  let end_length = (end.x * end.x + end.y * end.y + end.z * end.z).sqrt()
  let start_x = if start_length == 0.0 {
    start.x
  } else {
    start.x / start_length
  }
  let start_y = if start_length == 0.0 {
    start.y
  } else {
    start.y / start_length
  }
  let start_z = if start_length == 0.0 {
    start.z
  } else {
    start.z / start_length
  }
  let mut end_x = if end_length == 0.0 { end.x } else { end.x / end_length }
  let mut end_y = if end_length == 0.0 { end.y } else { end.y / end_length }
  let mut end_z = if end_length == 0.0 { end.z } else { end.z / end_length }
  let dot = start_x * end_x + start_y * end_y + start_z * end_z
  let mut start_scale = 0.0
  let mut end_scale = 0.0
  if dot <= -0.999 {
    if t >= 1.0 {
      result.x = end.x
      result.y = end.y
      result.z = end.z
      return result
    }
    let mut axis_x = start_y * end_z - start_z * end_y
    let mut axis_y = start_z * end_x - start_x * end_z
    let mut axis_z = start_x * end_y - start_y * end_x
    let sin_omega = (axis_x * axis_x + axis_y * axis_y + axis_z * axis_z).sqrt()
    let omega = @cmath.atan2(sin_omega, dot)
    if sin_omega > 2.220446049250313e-16 {
      axis_x /= sin_omega
      axis_y /= sin_omega
      axis_z /= sin_omega
    } else if start_x.abs() < 0.9 {
      axis_x = 0.0
      axis_y = start_z
      axis_z = -start_y
      let axis_length = (axis_x * axis_x + axis_y * axis_y + axis_z * axis_z).sqrt()
      axis_x /= axis_length
      axis_y /= axis_length
      axis_z /= axis_length
    } else {
      axis_x = -start_z
      axis_y = 0.0
      axis_z = start_x
      let axis_length = (axis_x * axis_x + axis_y * axis_y + axis_z * axis_z).sqrt()
      axis_x /= axis_length
      axis_y /= axis_length
      axis_z /= axis_length
    }
    end_x = axis_y * start_z - axis_z * start_y
    end_y = axis_z * start_x - axis_x * start_z
    end_z = axis_x * start_y - axis_y * start_x
    let perpendicular_length = (end_x * end_x + end_y * end_y + end_z * end_z).sqrt()
    // `perpendicular_length` is always > 0 here (axis is perpendicular to the
    // unit start vector), so only the != 1 guard affects the result.
    if perpendicular_length != 1.0 {
      end_x /= perpendicular_length
      end_y /= perpendicular_length
      end_z /= perpendicular_length
    }
    start_scale = @cmath.cos(t * omega)
    end_scale = @cmath.sin(t * omega)
  } else if dot < 0.999 {
    let omega = @cmath.acos(dot)
    let inverse_sin = 1.0 / @cmath.sin(omega)
    start_scale = @cmath.sin((1.0 - t) * omega) * inverse_sin
    end_scale = @cmath.sin(t * omega) * inverse_sin
  } else {
    start_scale = 1.0 - t
    end_scale = t
  }
  let length = start_length + (end_length - start_length) * t
  result.x = (start_x * start_scale + end_x * end_scale) * length
  result.y = (start_y * start_scale + end_y * end_scale) * length
  result.z = (start_z * start_scale + end_z * end_scale) * length
  result
}
