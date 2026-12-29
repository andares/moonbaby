// Black-box tests for the pure math package. Values follow the upstream
// @babylonjs/lite@1.48.0 implementations.

///|
fn close(a : Double, b : Double) -> Bool {
  (a - b).abs() < 1.0e-9
}

///|
fn assert_close(a : Double, b : Double) -> Unit raise {
  assert_true(close(a, b))
}

///|
fn vec_close(a : @math.Vec3, b : @math.Vec3) -> Bool {
  close(a.x, b.x) && close(a.y, b.y) && close(a.z, b.z)
}

///|
test "vec3 constructors, write and add/subtract/scale variants" {
  let a = @math.vec3(1.0, 2.0, 3.0)
  let b = @math.vec3(4.0, -5.0, 6.0)
  assert_eq(@math.vec3_up.x, 0.0)
  assert_eq(@math.vec3_up.y, 1.0)
  assert_eq(@math.vec3_up.z, 0.0)
  let out = FixedArray::make(5, 0.0)
  let _ = @math.write_vec3(out, 2, a)
  assert_eq(out[2], 1.0)
  assert_eq(out[3], 2.0)
  assert_eq(out[4], 3.0)
  assert_true(vec_close(@math.add_vec3(a, b), @math.vec3(5.0, -3.0, 9.0)))
  let t = @math.vec3(1.0, 2.0, 3.0)
  assert_true(
    vec_close(@math.add_vec3_in_place(t, b), @math.vec3(5.0, -3.0, 9.0)),
  )
  let r = @math.vec3(0.0, 0.0, 0.0)
  assert_true(
    vec_close(@math.add_vec3_to_ref(a, b, r), @math.vec3(5.0, -3.0, 9.0)),
  )
  assert_true(vec_close(@math.subtract_vec3(a, b), @math.vec3(-3.0, 7.0, -3.0)))
  let s = @math.vec3(1.0, 2.0, 3.0)
  assert_true(
    vec_close(@math.subtract_vec3_in_place(s, b), @math.vec3(-3.0, 7.0, -3.0)),
  )
  assert_true(
    vec_close(@math.subtract_vec3_to_ref(a, b, r), @math.vec3(-3.0, 7.0, -3.0)),
  )
  assert_true(vec_close(@math.scale_vec3(a, 2.0), @math.vec3(2.0, 4.0, 6.0)))
  let sc = @math.vec3(1.0, 2.0, 3.0)
  assert_true(
    vec_close(@math.scale_vec3_in_place(sc, 2.0), @math.vec3(2.0, 4.0, 6.0)),
  )
  assert_true(
    vec_close(@math.scale_vec3_to_ref(a, 2.0, r), @math.vec3(2.0, 4.0, 6.0)),
  )
}

///|
test "vec3 cross dot length lerp negate" {
  let a = @math.vec3(1.0, 0.0, 0.0)
  let b = @math.vec3(0.0, 1.0, 0.0)
  assert_true(vec_close(@math.cross_vec3(a, b), @math.vec3(0.0, 0.0, 1.0)))
  let t = @math.vec3(1.0, 0.0, 0.0)
  assert_true(
    vec_close(@math.cross_vec3_in_place(t, b), @math.vec3(0.0, 0.0, 1.0)),
  )
  let r = @math.vec3(0.0, 0.0, 0.0)
  assert_true(
    vec_close(@math.cross_vec3_to_ref(a, b, r), @math.vec3(0.0, 0.0, 1.0)),
  )
  assert_close(
    @math.dot_vec3(@math.vec3(1.0, 2.0, 3.0), @math.vec3(4.0, 5.0, 6.0)),
    32.0,
  )
  assert_close(@math.length_vec3(@math.vec3(3.0, 4.0, 0.0)), 5.0)
  assert_true(vec_close(@math.lerp_vec3(a, b, 0.5), @math.vec3(0.5, 0.5, 0.0)))
  let lt = @math.vec3(1.0, 0.0, 0.0)
  assert_true(
    vec_close(@math.lerp_vec3_in_place(lt, b, 0.5), @math.vec3(0.5, 0.5, 0.0)),
  )
  assert_true(
    vec_close(@math.lerp_vec3_to_ref(a, b, 0.5, r), @math.vec3(0.5, 0.5, 0.0)),
  )
  assert_true(vec_close(@math.negate_vec3(a), @math.vec3(-1.0, 0.0, 0.0)))
  let nt = @math.vec3(1.0, 2.0, 3.0)
  assert_true(
    vec_close(@math.negate_vec3_in_place(nt), @math.vec3(-1.0, -2.0, -3.0)),
  )
  assert_true(
    vec_close(@math.negate_vec3_to_ref(a, r), @math.vec3(-1.0, 0.0, 0.0)),
  )
}

///|
test "vec3 normalize variants" {
  assert_true(
    vec_close(
      @math.normalize_vec3(@math.vec3(3.0, 4.0, 0.0)),
      @math.vec3(0.6, 0.8, 0.0),
    ),
  )
  assert_true(
    vec_close(
      @math.normalize_vec3(@math.vec3(0.0, 0.0, 0.0)),
      @math.vec3(0.0, 0.0, 0.0),
    ),
  )
  let out = @math.vec3(0.0, 0.0, 0.0)
  assert_true(
    vec_close(
      @math.normalize_vec3_to_ref(@math.vec3(3.0, 4.0, 0.0), out),
      @math.vec3(0.6, 0.8, 0.0),
    ),
  )
  assert_true(
    vec_close(
      @math.normalize_vec3_to_ref(@math.vec3(0.0, 0.0, 0.0), out),
      @math.vec3(0.0, 0.0, 0.0),
    ),
  )
  let t = @math.vec3(0.0, 2.0, 0.0)
  assert_true(
    vec_close(@math.normalize_vec3_in_place(t), @math.vec3(0.0, 1.0, 0.0)),
  )
  let tuple = @math.normalize_vec3_tuple_or_up(0.0, 5.0, 0.0)
  assert_close(tuple.0, 0.0)
  assert_close(tuple.1, 1.0)
  assert_close(tuple.2, 0.0)
  let up = @math.normalize_vec3_tuple_or_up(0.0, 0.0, 0.0)
  assert_close(up.0, 0.0)
  assert_close(up.1, 1.0)
  assert_close(up.2, 0.0)
  // Explicit epsilon controls both sides of the degeneracy threshold.
  let tiny = @math.vec3(1.0e-8, 0.0, 0.0)
  let _ = @math.normalize_vec3_to_ref(tiny, out, epsilon=1.0e-7)
  assert_true(vec_close(out, @math.vec3(0.0, 0.0, 0.0)))
  let _ = @math.normalize_vec3_to_ref(tiny, out, epsilon=1.0e-9)
  assert_true(vec_close(out, @math.vec3(1.0, 0.0, 0.0)))
  let tiny_in_place = @math.vec3(1.0e-8, 0.0, 0.0)
  let _ = @math.normalize_vec3_in_place(tiny_in_place, epsilon=1.0e-7)
  assert_true(vec_close(tiny_in_place, @math.vec3(0.0, 0.0, 0.0)))
  let tiny_up = @math.normalize_vec3_tuple_or_up(
    1.0e-8,
    0.0,
    0.0,
    epsilon=1.0e-7,
  )
  assert_close(tiny_up.1, 1.0)
  let tiny_normalized = @math.normalize_vec3_tuple_or_up(
    1.0e-8,
    0.0,
    0.0,
    epsilon=1.0e-9,
  )
  assert_close(tiny_normalized.0, 1.0)
}

///|
test "vec3 slerp paths" {
  let result = @math.vec3(0.0, 0.0, 0.0)
  // normal branch (dot between -0.999 and 0.999)
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(1.0, 0.0, 0.0),
    @math.vec3(0.0, 1.0, 0.0),
    0.5,
    result,
  )
  assert_true(
    vec_close(result, @math.vec3(0.7071067811865476, 0.7071067811865476, 0.0)),
  )
  // parallel branch (dot >= 0.999)
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(1.0, 0.0, 0.0),
    @math.vec3(1.0, 0.0, 0.0),
    0.25,
    result,
  )
  assert_close(result.x, 1.0)
  // zero-length start/end
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(0.0, 0.0, 0.0),
    @math.vec3(0.0, 2.0, 0.0),
    0.5,
    result,
  )
  assert_close(result.y, 0.7071067811865476)
  // zero-length end
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(0.0, 2.0, 0.0),
    @math.vec3(0.0, 0.0, 0.0),
    0.5,
    result,
  )
  assert_close(result.y, 0.7071067811865476)
  // antiparallel, t >= 1 short-circuit
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(1.0, 0.0, 0.0),
    @math.vec3(-2.0, 0.0, 0.0),
    1.0,
    result,
  )
  assert_close(result.x, -2.0)
  // antiparallel, sin_omega > eps (nearly opposite, non-collinear)
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(1.0, 0.0, 0.0),
    @math.vec3(-1.0, 0.000001, 0.0),
    0.5,
    result,
  )
  assert_true(result.x.abs() < 1.0e-5)
  // antiparallel where the recomputed perpendicular length is not exactly 1
  // (floating-point noise triggers the normalization guard)
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(-0.564469325950774, -0.7267331794859362, 0.524080194686823),
    @math.vec3(0.5340644335626509, 0.6850088488153737, -0.49325311228022206),
    0.5,
    result,
  )
  assert_true(
    result.x.is_finite() && result.y.is_finite() && result.z.is_finite(),
  )
  // antiparallel, sin_omega ~ 0, |start_x| < 0.9
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(0.0, 1.0, 0.0),
    @math.vec3(0.0, -1.0, 0.0),
    0.5,
    result,
  )
  assert_close(result.x.abs(), 1.0)
  // antiparallel, sin_omega ~ 0, |start_x| >= 0.9
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(1.0, 0.0, 0.0),
    @math.vec3(-1.0, 0.0, 0.0),
    0.5,
    result,
  )
  assert_close(result.y.abs(), 1.0)
  // amount clamping
  let _ = @math.slerp_vec3_to_ref(
    @math.vec3(1.0, 0.0, 0.0),
    @math.vec3(0.0, 1.0, 0.0),
    2.0,
    result,
  )
  assert_true(vec_close(result, @math.vec3(0.0, 1.0, 0.0)))
}

///|
test "vec2 and polar functions" {
  let src = @math.Vec2::{ x: 3.0, y: 4.0, }
  let out = @math.Vec2::{ x: 0.0, y: 0.0, }
  let _ = @math.normalize_vec2_to_ref(src, out)
  assert_close(out.x, 0.6)
  assert_close(out.y, 0.8)
  // zero-length copied unchanged
  let zero = @math.Vec2::{ x: 0.0, y: 0.0, }
  let _ = @math.normalize_vec2_to_ref(zero, out)
  assert_close(out.x, 0.0)
  assert_close(out.y, 0.0)
  // already-normalized copied unchanged
  let unit = @math.Vec2::{ x: 1.0, y: 0.0, }
  let _ = @math.normalize_vec2_to_ref(unit, out)
  assert_close(out.x, 1.0)
  let polar = @math.PolarCoordinates::{ radius: 0.0, theta: 0.0, }
  let _ = @math.polar_from_vec2_to_ref(src, polar)
  assert_close(polar.radius, 5.0)
  assert_close(polar.theta, @cmath.atan2(4.0, 3.0))
  let _ = @math.polar_to_vec2_to_ref(polar, out)
  assert_close(out.x, 3.0)
  assert_close(out.y, 4.0)
  let left = @math.PolarCoordinates::{ radius: 2.0, theta: 1.0, }
  let right = @math.PolarCoordinates::{ radius: 4.0, theta: 0.5, }
  let res = @math.PolarCoordinates::{ radius: 0.0, theta: 0.0, }
  let _ = @math.add_polar_to_ref(left, right, res)
  assert_close(res.radius, 6.0)
  let _ = @math.subtract_polar_to_ref(left, right, res)
  assert_close(res.radius, -2.0)
  let _ = @math.multiply_polar_to_ref(left, right, res)
  assert_close(res.radius, 8.0)
  let _ = @math.divide_polar_to_ref(left, right, res)
  assert_close(res.radius, 0.5)
  let _ = @math.scale_polar_to_ref(left, 3.0, res)
  assert_close(res.radius, 6.0)
  assert_close(res.theta, 3.0)
}

///|
test "spherical functions" {
  let vector = @math.vec3(0.0, 1.0, 0.0)
  let s = @math.SphericalCoordinates::{ radius: 0.0, theta: 0.0, phi: 0.0, }
  let _ = @math.spherical_from_vec3_to_ref(vector, s)
  assert_close(s.radius, 1.0)
  assert_close(s.theta, 0.0)
  assert_close(s.phi, 0.0)
  let out = @math.vec3(0.0, 0.0, 0.0)
  let _ = @math.spherical_to_vec3_to_ref(s, out)
  assert_close(out.y, 1.0)
  let left = @math.SphericalCoordinates::{ radius: 2.0, theta: 0.5, phi: 1.0, }
  let right = @math.SphericalCoordinates::{
    radius: 4.0,
    theta: 0.25,
    phi: 0.5,
  }
  let res = @math.SphericalCoordinates::{ radius: 0.0, theta: 0.0, phi: 0.0, }
  let _ = @math.add_spherical_to_ref(left, right, res)
  assert_close(res.radius, 6.0)
  let _ = @math.subtract_spherical_to_ref(left, right, res)
  assert_close(res.radius, -2.0)
  let _ = @math.multiply_spherical_to_ref(left, right, res)
  assert_close(res.radius, 8.0)
  let _ = @math.divide_spherical_to_ref(left, right, res)
  assert_close(res.radius, 0.5)
  let _ = @math.scale_spherical_to_ref(left, 3.0, res)
  assert_close(res.radius, 6.0)
  assert_close(res.theta, 1.5)
}

///|
test "mat4 identity scaling translation look-at" {
  let identity = @math.create_identity_mat4()
  for i in 0..<16 {
    assert_close(identity[i], if i % 5 == 0 { 1.0 } else { 0.0 })
  }
  let scaling = @math.create_scaling_mat4(2.0, 3.0, 4.0)
  assert_close(scaling[0], 2.0)
  assert_close(scaling[5], 3.0)
  assert_close(scaling[10], 4.0)
  assert_close(scaling[15], 1.0)
  let translation = @math.create_translation_mat4(5.0, 6.0, 7.0)
  assert_close(translation[12], 5.0)
  assert_close(translation[13], 6.0)
  assert_close(translation[14], 7.0)
  let eye = @math.vec3(0.0, 0.0, -5.0)
  let target = @math.vec3(0.0, 0.0, 0.0)
  let up = @math.vec3(0.0, 1.0, 0.0)
  let look = @math.create_look_at_mat4_lh(eye, target, up)
  assert_close(look[12], 0.0)
  assert_close(look[13], 0.0)
  assert_close(look[14], 5.0)
  assert_close(look[15], 1.0)
  // degenerate: eye == target → identity
  let same = @math.create_look_at_mat4_lh(eye, eye, up)
  assert_close(same[0], 1.0)
  assert_close(same[5], 1.0)
  assert_close(same[10], 1.0)
  // degenerate: up parallel to view direction → identity
  let parallel = @math.create_look_at_mat4_lh(
    @math.vec3(0.0, 0.0, 0.0),
    @math.vec3(0.0, 0.0, 1.0),
    @math.vec3(0.0, 0.0, 1.0),
  )
  assert_close(parallel[0], 1.0)
  assert_close(parallel[10], 1.0)
}

///|
test "mat4 look direction basis" {
  let out = FixedArray::make(16, 0.0)
  let _ = @math.write_mat4_from_look_direction_lh_into_buffer(
    out,
    @math.vec3(0.0, 0.0, 1.0),
    @math.vec3(0.0, 1.0, 0.0),
  )
  assert_close(out[0], 1.0)
  assert_close(out[5], 1.0)
  assert_close(out[10], 1.0)
  assert_close(out[15], 1.0)
  let rh = FixedArray::make(16, 0.0)
  let _ = @math.write_mat4_from_look_direction_rh_into_buffer(
    rh,
    @math.vec3(0.0, 0.0, 1.0),
    @math.vec3(0.0, 1.0, 0.0),
  )
  assert_close(rh[10], -1.0)
}

///|
test "mat4 compose multiply perspective and translation setters" {
  let composed = @math.compose_mat4(
    1.0, 2.0, 3.0, 0.0, 0.0, 0.0, 1.0, 2.0, 3.0, 4.0,
  )
  assert_close(composed[0], 2.0)
  assert_close(composed[5], 3.0)
  assert_close(composed[10], 4.0)
  assert_close(composed[12], 1.0)
  assert_close(composed[13], 2.0)
  assert_close(composed[14], 3.0)
  assert_close(composed[15], 1.0)
  let buffer = FixedArray::make(32, 0.0)
  let _ = @math.compose_mat4_into_buffer(
    buffer, 16, 1.0, 2.0, 3.0, 0.0, 0.0, 0.0, 1.0, 2.0, 3.0, 4.0,
  )
  assert_close(buffer[16], 2.0)
  assert_close(buffer[31], 1.0)
  let from_quat = @math.create_mat4_from_quat(0.0, 0.0, 0.0, 1.0)
  assert_close(from_quat[0], 1.0)
  let written = FixedArray::make(16, 0.0)
  let _ = @math.write_mat4_from_quat_into_buffer(written, 0.0, 0.0, 0.0, 1.0)
  assert_close(written[5], 1.0)
  let a = @math.create_translation_mat4(1.0, 0.0, 0.0)
  let b = @math.create_scaling_mat4(2.0, 2.0, 2.0)
  let product = @math.multiply_mat4(a, b)
  assert_close(product[0], 2.0)
  assert_close(product[12], 1.0)
  let dst = FixedArray::make(32, 0.0)
  let _ = @math.multiply_mat4_into_buffer(dst, 16, a, 0, b, 0)
  assert_close(dst[16], 2.0)
  // in-place alias (dst == a at offset 0)
  let alias_mat = @math.create_translation_mat4(1.0, 0.0, 0.0)
  let _ = @math.multiply_mat4_into_buffer(alias_mat, 0, alias_mat, 0, b, 0)
  assert_close(alias_mat[0], 2.0)
  let perspective = @math.create_perspective_mat4_lh(
    1.5707963267948966, 1.0, 0.1, 100.0,
  )
  assert_close(perspective[11], 1.0)
  assert_true(perspective[0] > 0.9 && perspective[0] < 1.1)
  let m = @math.create_identity_mat4()
  let _ = @math.set_mat4_translation(m, 9.0, 8.0, 7.0)
  assert_close(m[12], 9.0)
  assert_close(m[13], 8.0)
  assert_close(m[14], 7.0)
  let other = FixedArray::make(16, 0.0)
  other[0] = 5.0
  let _ = @math.maximize_mat4_in_place(m, other)
  assert_close(m[0], 5.0)
}

///|
test "mat4 invert and try_invert" {
  let identity = @math.create_identity_mat4()
  let inv = @math.invert_mat4(identity).unwrap()
  assert_close(inv[0], 1.0)
  let singular = FixedArray::make(16, 0.0)
  assert_true(@math.invert_mat4(singular) is None)
  let result = FixedArray::make(16, 0.0)
  assert_true(@math.try_invert_mat4_to_ref(identity, result))
  assert_close(result[0], 1.0)
  assert_false(@math.try_invert_mat4_to_ref(singular, result))
  // non-finite input matrix (NaN) → determinant is not finite
  let nan_matrix = @math.create_identity_mat4()
  nan_matrix[0] = @double.not_a_number
  assert_false(@math.try_invert_mat4_to_ref(nan_matrix, result))
  // finite determinant but non-finite inverse entries (overflow to infinity)
  let extreme = FixedArray::make(16, 0.0)
  extreme[0] = 1.0e-315
  extreme[5] = 1.0e10
  extreme[10] = 1.0e10
  extreme[15] = 1.0e10
  assert_false(@math.try_invert_mat4_to_ref(extreme, result))
}

///|
test "mat4 decompose normal, mirrored and degenerate" {
  let trs = @math.compose_mat4(1.0, 2.0, 3.0, 0.0, 0.0, 0.0, 1.0, 2.0, 3.0, 4.0)
  let d = @math.decompose_mat4(trs)
  assert_close(d.translation.x, 1.0)
  assert_close(d.translation.y, 2.0)
  assert_close(d.translation.z, 3.0)
  assert_close(d.scale.x, 2.0)
  assert_close(d.scale.y, 3.0)
  assert_close(d.scale.z, 4.0)
  assert_close(d.rotation.w, 1.0)
  // mirrored matrix → negative Y scale
  let mirrored = @math.create_scaling_mat4(1.0, -1.0, 1.0)
  let dm = @math.decompose_mat4(mirrored)
  assert_close(dm.scale.y, -1.0)
  // degenerate axes (zero columns) tolerated
  let zero = FixedArray::make(16, 0.0)
  let dz = @math.decompose_mat4(zero)
  assert_close(dz.scale.x, 0.0)
  assert_close(dz.scale.y, 0.0)
  assert_close(dz.scale.z, 0.0)
}

///|
test "quat from rotation matrix covers all trace branches" {
  // trace > 0 (identity)
  let q0 = @math.create_quat_from_rotation_mat4(@math.create_identity_mat4())
  assert_close(q0.w, 1.0)
  // 180° rotations around X, Y, Z hit the other three branches
  let rx = @math.compose_mat4(0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0)
  let qx = @math.create_quat_from_rotation_mat4(rx)
  assert_close(qx.x.abs(), 1.0)
  let ry = @math.compose_mat4(0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 1.0)
  let qy = @math.create_quat_from_rotation_mat4(ry)
  assert_close(qy.y.abs(), 1.0)
  let rz = @math.compose_mat4(0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 1.0)
  let qz = @math.create_quat_from_rotation_mat4(rz)
  assert_close(qz.z.abs(), 1.0)
  let out = @math.Quat::{ x: 0.0, y: 0.0, z: 0.0, w: 0.0, }
  let _ = @math.write_quat_from_rotation_mat4_into_ref(
    @math.create_identity_mat4(),
    out,
  )
  assert_close(out.w, 1.0)
}

///|
test "quat look direction and euler helpers" {
  let forward = @math.vec3(0.0, 0.0, 1.0)
  let up = @math.vec3(0.0, 1.0, 0.0)
  let q = @math.create_quat_from_look_direction_rh(forward, up)
  assert_close(q.w, 1.0)
  // zero forward → length treated as 1
  let q_zero = @math.create_quat_from_look_direction_rh(
    @math.vec3(0.0, 0.0, 0.0),
    up,
  )
  assert_true(q_zero.w.is_finite())
  // up parallel to forward → cross is zero, length treated as 1
  let q_parallel = @math.create_quat_from_look_direction_rh(
    @math.vec3(0.0, 1.0, 0.0),
    @math.vec3(0.0, 1.0, 0.0),
  )
  assert_true(q_parallel.w.is_finite())
  let euler = @math.euler_xyz_to_quat_tuple(0.3, 0.4, 0.5)
  let back = @math.quat_to_euler_xyz_tuple(euler.0, euler.1, euler.2, euler.3)
  assert_close(back.0, 0.3)
  assert_close(back.1, 0.4)
  assert_close(back.2, 0.5)
  // clamp branches for asin (non-normalized quaternions)
  let clamped_hi = @math.quat_to_euler_xyz_tuple(2.0, 0.0, 2.0, 0.0)
  assert_close(clamped_hi.1, @cmath.PI / 2.0)
  let clamped_lo = @math.quat_to_euler_xyz_tuple(2.0, 0.0, -2.0, 0.0)
  assert_close(clamped_lo.1, -@cmath.PI / 2.0)
  let out = @math.vec3(0.0, 0.0, 0.0)
  // normal quaternion → non-degenerate path
  let normal = @math.euler_xyz_to_quat_tuple(0.5, 0.6, 0.7)
  let _ = @math.quat_to_babylon_euler_to_ref(
    normal.0,
    normal.1,
    normal.2,
    normal.3,
    out,
  )
  let _ = @math.quat_to_babylon_alpha_beta_gamma_to_ref(
    normal.0,
    normal.1,
    normal.2,
    normal.3,
    out,
  )
  // degenerate gimbal lock (cos_x ~ 0) with both signs of z_axis_y
  let lock_neg = @math.euler_xyz_to_quat_tuple(@cmath.PI / 2.0, 0.0, 0.0)
  let out_neg = @math.vec3(0.0, 0.0, 0.0)
  let _ = @math.quat_to_babylon_euler_to_ref(
    lock_neg.0,
    lock_neg.1,
    lock_neg.2,
    lock_neg.3,
    out_neg,
  )
  assert_close(out_neg.x, @cmath.PI / 2.0)
  let lock_pos = @math.euler_xyz_to_quat_tuple(-@cmath.PI / 2.0, 0.0, 0.0)
  let out_pos = @math.vec3(0.0, 0.0, 0.0)
  let _ = @math.quat_to_babylon_euler_to_ref(
    lock_pos.0,
    lock_pos.1,
    lock_pos.2,
    lock_pos.3,
    out_pos,
  )
  assert_close(out_pos.x, -@cmath.PI / 2.0)
}

///|
test "compute aabb without and with world" {
  let empty : FixedArray[Double] = []
  let (empty_min, empty_max) = @math.compute_aabb(empty)
  assert_true(empty_min.0.is_pos_inf())
  assert_true(empty_max.0.is_neg_inf())
  let positions : FixedArray[Double] = [
    -1.0, 2.0, 3.0, 4.0, -5.0, 6.0, 0.0, 0.0, -7.0, 2.0, 1.0, 0.0,
  ]
  let aabb = @math.compute_aabb(positions)
  assert_close(aabb.0.0, -1.0)
  assert_close(aabb.0.1, -5.0)
  assert_close(aabb.0.2, -7.0)
  assert_close(aabb.1.0, 4.0)
  assert_close(aabb.1.1, 2.0)
  assert_close(aabb.1.2, 6.0)
  let world = @math.create_translation_mat4(1.0, 2.0, 3.0)
  let w = @math.compute_aabb(positions, world~)
  assert_close(w.0.0, 0.0)
  assert_close(w.1.0, 5.0)
  assert_close(w.0.1, -3.0)
  assert_close(w.1.1, 4.0)
}

///|
test "create picking ray" {
  let vp = @math.create_identity_mat4()
  let ray = @math.create_picking_ray(50.0, 50.0, vp, 100.0, 100.0).unwrap()
  assert_close(ray.origin.0, 0.0)
  assert_close(ray.origin.1, 0.0)
  assert_close(ray.origin.2, 1.0)
  assert_close(ray.direction.2, -1.0)
  assert_close(ray.length, 1.0)
  // singular matrix → None
  assert_true(
    @math.create_picking_ray(
      50.0,
      50.0,
      FixedArray::make(16, 0.0),
      100.0,
      100.0,
    )
    is None,
  )
  // invertible but degenerate unprojection → ray length below threshold → None
  let tiny = @math.create_scaling_mat4(1.0e12, 1.0e12, 1.0e12)
  assert_true(@math.create_picking_ray(50.0, 50.0, tiny, 100.0, 100.0) is None)
}

///|
test "color transfer functions" {
  assert_eq(@math.linear_to_srgb_byte(-1.0), 0)
  assert_eq(@math.linear_to_srgb_byte(2.0), 255)
  assert_eq(@math.linear_to_srgb_byte(0.001), 3)
  assert_eq(@math.linear_to_srgb_byte(0.5), 188)
  assert_close(@math.srgb_byte_to_linear(-5.0), 0.0)
  assert_close(@math.srgb_byte_to_linear(300.0), 1.0)
  assert_close(@math.srgb_byte_to_linear(10.0), 10.0 / 255.0 / 12.92)
  assert_close(
    @math.srgb_byte_to_linear(200.0),
    @cmath.pow((200.0 / 255.0 + 0.055) / 1.055, 2.4),
  )
  // Upstream accepts any `number`, not only integer byte values.
  assert_close(@math.srgb_byte_to_linear(127.5), 0.21404114048223255)
  let rgba = @math.packed_srgb_to_linear_rgba(0xff8000)
  assert_close(rgba.0, 1.0)
  assert_close(rgba.3, 1.0)
  let rgba_half = @math.packed_srgb_to_linear_rgba(0x00ff00, alpha=0.5)
  assert_close(rgba_half.3, 0.5)
  assert_close(rgba_half.1, 1.0)
}

///|
test "stable hypot matches upstream at extreme finite magnitudes" {
  for magnitude in [1.0e200, 1.0e-200] {
    let q = @math.create_quat_from_look_direction_rh(
      @math.vec3(magnitude, 0.0, 0.0),
      @math.vec3(0.0, 1.0, 0.0),
    )
    assert_close(q.x, 0.0)
    assert_close(q.y, 0.7071067811865475)
    assert_close(q.z, 0.0)
    assert_close(q.w, 0.7071067811865476)
    let m = @math.create_scaling_mat4(magnitude, 1.0, 1.0)
    let decomposed = @math.decompose_mat4(m)
    assert_eq(decomposed.scale.x, magnitude)
    let spherical = @math.SphericalCoordinates::{
      radius: 0.0,
      theta: 0.0,
      phi: 0.0,
    }
    let _ = @math.spherical_from_vec3_to_ref(
      @math.vec3(magnitude, 0.0, 0.0),
      spherical,
    )
    assert_eq(spherical.radius, magnitude)
  }
}

///|
test "observable vec3 dirty tracking" {
  let dirty : Ref[Int32] = { val: 0, }
  let v = @math.ObservableVec3::new(1.0, 2.0, 3.0, fn() { dirty.val += 1 })
  assert_close(v.x(), 1.0)
  assert_close(v.y(), 2.0)
  assert_close(v.z(), 3.0)
  v.set_x(1.0) // unchanged → no callback
  assert_eq(dirty.val, 0)
  v.set_x(4.0)
  v.set_y(5.0)
  v.set_z(6.0)
  assert_eq(dirty.val, 3)
  assert_close(v.x(), 4.0)
  assert_close(v.y(), 5.0)
  assert_close(v.z(), 6.0)
  v.set(7.0, 8.0, 9.0)
  assert_eq(dirty.val, 4)
  v.copy_from(@math.vec3(1.0, 2.0, 3.0))
  assert_eq(dirty.val, 5)
  let out = FixedArray::make(6, 0.0)
  v.to_array(out)
  assert_close(out[0], 1.0)
  assert_close(out[2], 3.0)
  v.to_array(out, offset=3)
  assert_close(out[4], 2.0)
  let snapshot = v.to_vec3()
  assert_close(snapshot.y, 2.0)
}

///|
test "observable quat dirty tracking and version" {
  let dirty : Ref[Int32] = { val: 0, }
  let q = @math.ObservableQuat::new(0.0, 0.0, 0.0, 1.0, fn() { dirty.val += 1 })
  assert_eq(q.version(), 0)
  assert_close(q.x(), 0.0)
  assert_close(q.y(), 0.0)
  assert_close(q.z(), 0.0)
  assert_close(q.w(), 1.0)
  q.set_x(0.0) // unchanged → no bump
  assert_eq(q.version(), 0)
  q.set_x(0.1)
  q.set_y(0.2)
  q.set_z(0.3)
  q.set_w(0.4)
  assert_eq(q.version(), 4)
  assert_eq(dirty.val, 4)
  assert_close(q.x(), 0.1)
  assert_close(q.y(), 0.2)
  assert_close(q.z(), 0.3)
  assert_close(q.w(), 0.4)
  q.set(0.5, 0.6, 0.7, 0.8)
  assert_eq(q.version(), 5)
  assert_eq(dirty.val, 5)
  q.copy_from(@math.Quat::{ x: 1.0, y: 2.0, z: 3.0, w: 4.0, })
  assert_eq(q.version(), 6)
  let out = FixedArray::make(8, 0.0)
  q.to_array(out)
  assert_close(out[0], 1.0)
  assert_close(out[3], 4.0)
  q.to_array(out, offset=4)
  assert_close(out[5], 2.0)
  let snapshot = q.to_quat()
  assert_close(snapshot.w, 4.0)
}
