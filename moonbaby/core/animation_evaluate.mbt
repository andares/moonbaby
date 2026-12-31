// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/animation/evaluate.ts.

///|
/// Binary search: index i such that `input[i] <= t < input[i+1]`.
pub fn animation_find_keyframe(input : FixedArray[Double], t : Double) -> Int32 {
  let last = input.length() - 1
  if last < 0 {
    return 0
  }
  if t <= input[0] {
    return 0
  }
  if t >= input[last] {
    return if last > 0 { last - 1 } else { 0 }
  }
  let mut lo = 0
  let mut hi = last
  while lo < hi - 1 {
    let mid = (lo + hi) >> 1
    if input[mid] <= t {
      lo = mid
    } else {
      hi = mid
    }
  }
  lo
}

///|
fn animation_write_f32(
  dst : FixedArray[Double],
  index : Int32,
  value : Double,
) -> Unit {
  dst[index] = animation_f32(value)
}

///|
fn animation_normalize_quat4(dst : FixedArray[Double], offset : Int32) -> Unit {
  let x = dst[offset]
  let y = dst[offset + 1]
  let z = dst[offset + 2]
  let w = dst[offset + 3]
  let len_sq = x * x + y * y + z * z + w * w
  if len_sq > 0.0 {
    let inv = 1.0 / len_sq.sqrt()
    animation_write_f32(dst, offset, x * inv)
    animation_write_f32(dst, offset + 1, y * inv)
    animation_write_f32(dst, offset + 2, z * inv)
    animation_write_f32(dst, offset + 3, w * inv)
  }
}

///|
fn animation_quat_slerp(
  out : FixedArray[Double],
  ax : Double,
  ay : Double,
  az : Double,
  aw : Double,
  bx : Double,
  by : Double,
  bz : Double,
  bw : Double,
  t : Double,
) -> Unit {
  let mut bx2 = bx
  let mut by2 = by
  let mut bz2 = bz
  let mut bw2 = bw
  let mut dot = ax * bx2 + ay * by2 + az * bz2 + aw * bw2
  if dot < 0.0 {
    bx2 = -bx2
    by2 = -by2
    bz2 = -bz2
    bw2 = -bw2
    dot = -dot
  }
  if dot > 0.9995 {
    animation_write_f32(out, 0, ax + t * (bx2 - ax))
    animation_write_f32(out, 1, ay + t * (by2 - ay))
    animation_write_f32(out, 2, az + t * (bz2 - az))
    animation_write_f32(out, 3, aw + t * (bw2 - aw))
    animation_normalize_quat4(out, 0)
    return
  }
  let theta = @cmath.acos(dot)
  let sin_theta = @cmath.sin(theta)
  let wa = @cmath.sin((1.0 - t) * theta) / sin_theta
  let wb = @cmath.sin(t * theta) / sin_theta
  animation_write_f32(out, 0, wa * ax + wb * bx2)
  animation_write_f32(out, 1, wa * ay + wb * by2)
  animation_write_f32(out, 2, wa * az + wb * bz2)
  animation_write_f32(out, 3, wa * aw + wb * bw2)
}

///|
/// Babylon.js-compatible quaternion interpolation for property animation.
fn animation_property_quat_slerp(
  out : FixedArray[Double],
  ax : Double,
  ay : Double,
  az : Double,
  aw : Double,
  bx : Double,
  by : Double,
  bz : Double,
  bw : Double,
  t : Double,
) -> Unit {
  let mut dot = ax * bx + ay * by + az * bz + aw * bw
  let negate_end = dot < 0.0
  if negate_end {
    dot = -dot
  }
  let mut start_weight = 0.0
  let mut end_weight = 0.0
  if dot > 0.999999 {
    start_weight = 1.0 - t
    end_weight = if negate_end { -t } else { t }
  } else {
    let angle = @cmath.acos(dot)
    let inverse_sine = 1.0 / @cmath.sin(angle)
    start_weight = @cmath.sin((1.0 - t) * angle) * inverse_sine
    end_weight = (if negate_end { -1.0 } else { 1.0 }) *
      @cmath.sin(t * angle) *
      inverse_sine
  }
  animation_write_f32(out, 0, start_weight * ax + end_weight * bx)
  animation_write_f32(out, 1, start_weight * ay + end_weight * by)
  animation_write_f32(out, 2, start_weight * az + end_weight * bz)
  animation_write_f32(out, 3, start_weight * aw + end_weight * bw)
}

///|
fn animation_copy_sample(
  output : FixedArray[Double],
  src_offset : Int32,
  stride : Int32,
  dst : FixedArray[Double],
  dst_offset : Int32,
) -> Unit {
  for c = 0; c < stride; c = c + 1 {
    animation_write_f32(dst, dst_offset + c, output[src_offset + c])
  }
}

///|
let animation_slerp_scratch : FixedArray[Double] = FixedArray::make(4, 0.0)

///|
fn animation_interpolate_linear_sample(
  output : FixedArray[Double],
  key_index : Int32,
  stride : Int32,
  is_quat : Bool,
  gradient : Double,
  dst : FixedArray[Double],
  dst_offset : Int32,
) -> Unit {
  let s0 = key_index * stride
  let s1 = (key_index + 1) * stride
  if is_quat {
    let q = animation_slerp_scratch
    animation_property_quat_slerp(
      q,
      output[s0],
      output[s0 + 1],
      output[s0 + 2],
      output[s0 + 3],
      output[s1],
      output[s1 + 1],
      output[s1 + 2],
      output[s1 + 3],
      gradient,
    )
    for c = 0; c < 4; c = c + 1 {
      animation_write_f32(dst, dst_offset + c, q[c])
    }
    return
  }
  for c = 0; c < stride; c = c + 1 {
    animation_write_f32(
      dst,
      dst_offset + c,
      output[s0 + c] + gradient * (output[s1 + c] - output[s0 + c]),
    )
  }
}

///|
/// Evaluate a glTF sampler at time `t` into `dst[dst_offset..]`.
pub fn evaluate_sampler(
  sampler : AnimationSampler,
  t : Double,
  stride : Int32,
  is_quat : Bool,
  dst : FixedArray[Double],
  dst_offset : Int32,
) -> Unit {
  let input = sampler.input
  let output = sampler.output
  let key_count = input.length()
  if key_count == 0 {
    return
  }
  if key_count == 1 || t <= input[0] {
    let src_off = match sampler.interpolation {
      CubicSpline => stride
      _ => 0
    }
    animation_copy_sample(output, src_off, stride, dst, dst_offset)
    return
  }
  let idx = animation_find_keyframe(input, t)
  let t0 = input[idx]
  let t1 = input[idx + 1]
  match sampler.interpolation {
    Step => {
      let src_off = (if t >= t1 { idx + 1 } else { idx }) * stride
      animation_copy_sample(output, src_off, stride, dst, dst_offset)
      return
    }
    CubicSpline => {
      let dt = t1 - t0
      let f = if t >= t1 { 1.0 } else if dt > 0.0 { (t - t0) / dt } else { 0.0 }
      let f2 = f * f
      let f3 = f2 * f
      let h00 = 2.0 * f3 - 3.0 * f2 + 1.0
      let h10 = f3 - 2.0 * f2 + f
      let h01 = -2.0 * f3 + 3.0 * f2
      let h11 = f3 - f2
      let k0 = idx * stride * 3
      let k1 = (idx + 1) * stride * 3
      for c = 0; c < stride; c = c + 1 {
        let p0 = output[k0 + stride + c]
        let m0 = output[k0 + 2 * stride + c] * dt
        let p1 = output[k1 + stride + c]
        let m1 = output[k1 + c] * dt
        animation_write_f32(
          dst,
          dst_offset + c,
          h00 * p0 + h10 * m0 + h01 * p1 + h11 * m1,
        )
      }
      if is_quat {
        animation_normalize_quat4(dst, dst_offset)
      }
      return
    }
    Linear => ()
  }
  let s0 = idx * stride
  let s1 = (idx + 1) * stride
  let dt = t1 - t0
  let f = if t >= t1 { 1.0 } else if dt > 0.0 { (t - t0) / dt } else { 0.0 }
  if is_quat {
    let q = animation_slerp_scratch
    animation_quat_slerp(
      q,
      output[s0],
      output[s0 + 1],
      output[s0 + 2],
      output[s0 + 3],
      output[s1],
      output[s1 + 1],
      output[s1 + 2],
      output[s1 + 3],
      f,
    )
    for c = 0; c < 4; c = c + 1 {
      animation_write_f32(dst, dst_offset + c, q[c])
    }
  } else {
    for c = 0; c < stride; c = c + 1 {
      animation_write_f32(
        dst,
        dst_offset + c,
        output[s0 + c] + f * (output[s1 + c] - output[s0 + c]),
      )
    }
  }
}

///|
/// Evaluate a caller-authored property sampler with optional segment easing.
/// Property key times are canonicalised to Float32 before segment selection.
pub fn evaluate_property_sampler(
  sampler : AnimationSampler,
  t : Double,
  stride : Int32,
  is_quat : Bool,
  easing : ((Double) -> Double)?,
  dst : FixedArray[Double],
  dst_offset : Int32,
) -> Unit {
  let input = sampler.input
  let output = sampler.output
  let sample_time = animation_f32(t)
  let key_count = input.length()
  if key_count == 0 {
    return
  }
  if key_count == 1 || sample_time <= input[0] {
    animation_copy_sample(output, 0, stride, dst, dst_offset)
    return
  }
  if sample_time >= input[key_count - 1] {
    animation_copy_sample(
      output,
      (key_count - 1) * stride,
      stride,
      dst,
      dst_offset,
    )
    return
  }
  let idx = animation_find_keyframe(input, sample_time)
  if (match sampler.interpolation {
      Step => true
      _ => false
    }) {
    animation_copy_sample(output, idx * stride, stride, dst, dst_offset)
    return
  }
  let t0 = input[idx]
  let t1 = input[idx + 1]
  let dt = t1 - t0
  let linear_gradient = if dt > 0.0 { (sample_time - t0) / dt } else { 0.0 }
  let gradient = match easing {
    Some(ease) => ease(linear_gradient)
    None => linear_gradient
  }
  animation_interpolate_linear_sample(
    output, idx, stride, is_quat, gradient, dst, dst_offset,
  )
}
