// Black-box tests for the orbit camera and its matrices.

///|
test "create_arc_rotate_camera uses the upstream defaults" {
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  assert_eq(camera.alpha, 0.0)
  assert_eq(camera.beta, 1.0)
  assert_eq(camera.radius, 5.0)
  assert_eq(camera.fov, 0.8)
  assert_eq(camera.near_plane, 0.1)
  assert_eq(camera.far_plane, 1000.0)
  assert_eq(camera.inertia, 0.9)
  assert_eq(camera.panning_inertia, 0.9)
  assert_eq(camera.angular_sensibility, 1000.0)
  assert_eq(camera.panning_sensibility, 50.0)
  assert_eq(camera.wheel_precision, 3.0)
  assert_eq(camera.inertial_alpha_offset, 0.0)
  assert_eq(camera.inertial_beta_offset, 0.0)
  assert_eq(camera.inertial_radius_offset, 0.0)
  assert_eq(camera.inertial_panning_x, 0.0)
  assert_eq(camera.inertial_panning_y, 0.0)
  assert_true(camera.name is None)
  assert_eq(camera.target.x(), 0.0)
}

///|
test "camera world matrix places the eye on the orbit" {
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let eye = @core.get_camera_position(camera)
  assert_true(close(eye.x, 5.0 * @cmath.sin(1.0)))
  assert_true(close(eye.y, 5.0 * @cmath.cos(1.0)))
  assert_true(close(eye.z, 0.0))
  let world = camera.world_matrix()
  // z axis points from the eye to the target, normalised.
  let zx = world[8]
  let zy = world[9]
  let zz = world[10]
  assert_true(close(zx * zx + zy * zy + zz * zz, 1.0))
  assert_true(close(eye.x * zx + eye.y * zy + eye.z * zz, -5.0))
}

///|
test "view matrix is the inverse of the camera world matrix" {
  let camera = @core.create_arc_rotate_camera(0.7, 1.2, 4.0, {
    x: 1.0,
    y: -2.0,
    z: 0.5,
  })
  let world = camera.world_matrix()
  let view = @core.get_view_matrix(camera)
  let product = @math.multiply_mat4(view, world)
  for i in 0..<16 {
    let expected = if i % 5 == 0 { 1.0 } else { 0.0 }
    assert_true(close(product[i], expected))
  }
}

///|
test "projection matrix is reverse-Z perspective" {
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let projection = @core.get_projection_matrix(camera, 2.0)
  let tan = 1.0 / @cmath.tan(camera.fov * 0.5)
  assert_true(close(projection[0], tan / 2.0))
  assert_true(close(projection[5], tan))
  let range = camera.far_plane - camera.near_plane
  assert_true(close(projection[10], -camera.near_plane / range))
  assert_eq(projection[11], 1.0)
  assert_true(
    close(projection[14], camera.far_plane * camera.near_plane / range),
  )
  let view_projection = @core.get_view_projection_matrix(camera, 2.0)
  let expected = @math.multiply_mat4(
    @core.get_projection_matrix(camera, 2.0),
    @core.get_view_matrix(camera),
  )
  for i in 0..<16 {
    assert_true(close(view_projection[i], expected[i]))
  }
}

///|
test "pose setters invalidate the world matrix, other setters do not" {
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let v0 = camera.world_matrix_version()
  camera.set_fov(1.0)
  camera.set_near_plane(0.2)
  camera.set_far_plane(2000.0)
  camera.set_inertia(0.5)
  camera.set_panning_inertia(0.4)
  camera.set_angular_sensibility(900.0)
  camera.set_panning_sensibility(40.0)
  camera.set_wheel_precision(4.0)
  camera.set_inertial_alpha_offset(0.1)
  camera.set_inertial_beta_offset(0.2)
  camera.set_inertial_radius_offset(0.3)
  camera.set_inertial_panning_x(0.4)
  camera.set_inertial_panning_y(0.5)
  camera.set_name(Some("cam"))
  assert_eq(camera.world_matrix_version(), v0)
  assert_eq(camera.fov, 1.0)
  assert_eq(camera.near_plane, 0.2)
  assert_eq(camera.far_plane, 2000.0)
  assert_eq(camera.inertia, 0.5)
  assert_eq(camera.panning_inertia, 0.4)
  assert_eq(camera.angular_sensibility, 900.0)
  assert_eq(camera.panning_sensibility, 40.0)
  assert_eq(camera.wheel_precision, 4.0)
  assert_eq(camera.inertial_alpha_offset, 0.1)
  assert_eq(camera.inertial_beta_offset, 0.2)
  assert_eq(camera.inertial_radius_offset, 0.3)
  assert_eq(camera.inertial_panning_x, 0.4)
  assert_eq(camera.inertial_panning_y, 0.5)
  assert_eq(camera.name, Some("cam"))
  camera.set_alpha(1.0)
  assert_true(camera.world_matrix_version() > v0)
  let v1 = camera.world_matrix_version()
  camera.set_beta(0.5)
  assert_true(camera.world_matrix_version() > v1)
  let v2 = camera.world_matrix_version()
  camera.set_radius(6.0)
  assert_true(camera.world_matrix_version() > v2)
  let v3 = camera.world_matrix_version()
  camera.target.set(1.0, 0.0, 0.0)
  assert_true(camera.world_matrix_version() > v3)
}

///|
test "degenerate poses fall back to an identity rotation" {
  // beta = 0 would put the eye exactly on the up axis; upstream nudges sinB.
  let on_axis = @core.create_arc_rotate_camera(0.0, 0.0, 2.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let eye = @core.get_camera_position(on_axis)
  assert_true(close(eye.x, 2.0 * 1.0e-4))
  // radius = 0 puts the eye on the target: identity rotation, zero eye.
  let collapsed = @core.create_arc_rotate_camera(0.0, 1.0, 0.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let world = collapsed.world_matrix()
  assert_eq(world[0], 1.0)
  assert_eq(world[5], 1.0)
  assert_eq(world[10], 1.0)
  assert_eq(world[12], 0.0)
}
