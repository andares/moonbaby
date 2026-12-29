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

///|
test "parented camera composes parent world matrix and refreshes on ancestor motion" {
  let carrier = @core.create_transform_node("carrier", px=10.0, py=1.0, pz=2.0)
  let cam = @core.create_arc_rotate_camera(0.3, 1.1, 6.0, {
    x: 1.0,
    y: 0.5,
    z: -2.0,
  })
  let bare = @core.create_arc_rotate_camera(0.3, 1.1, 6.0, {
    x: 1.0,
    y: 0.5,
    z: -2.0,
  })
  assert_true(cam.parent() is None)
  let no_parent_version = cam.world_matrix_version()
  cam.set_parent(Some(carrier))
  assert_true(cam.parent() is Some(_))
  let expected = @math.multiply_mat4(
    carrier.world_matrix(),
    bare.world_matrix(),
  )
  let actual = cam.world_matrix().copy()
  for i in 0..<16 {
    assert_true(close(actual[i], expected[i]))
  }
  assert_true(cam.world_matrix_version() > no_parent_version)
  // view matrix is inverse of composed world matrix (not local-only inverse).
  let view = @core.get_view_matrix(cam)
  let prod = @math.multiply_mat4(view, cam.world_matrix())
  for i in 0..<16 {
    let want = if i % 5 == 0 { 1.0 } else { 0.0 }
    assert_true(close(prod[i], want))
  }
  let eye = @core.get_camera_position(cam)
  assert_true(close(eye.x, expected[12]))
  assert_true(close(eye.y, expected[13]))
  assert_true(close(eye.z, expected[14]))
  // Move only the parent: camera invalidates lazily via parent version snapshot.
  carrier.position().set(14.0, -2.0, 5.0)
  let v_moved = cam.world_matrix_version()
  let expected_moved = @math.multiply_mat4(
    carrier.world_matrix(),
    bare.world_matrix(),
  )
  let actual_moved = cam.world_matrix()
  for i in 0..<16 {
    assert_true(close(actual_moved[i], expected_moved[i]))
  }
  assert_true(actual_moved[12] != actual[12])
  // Local target mutation while parented also recomputes against parent.
  cam.target.set(0.0, 0.0, 0.0)
  assert_true(cam.world_matrix_version() > v_moved)
  // Reparent to another provider (another camera) and then back to None.
  cam.set_parent(None)
  let local_of_cam = cam.world_matrix().copy()
  let outer_cam = @core.create_arc_rotate_camera(0.2, 0.9, 8.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  cam.set_parent(Some(outer_cam))
  let expected_outer = @math.multiply_mat4(
    outer_cam.world_matrix(),
    local_of_cam,
  )
  for i in 0..<16 {
    assert_true(close(cam.world_matrix()[i], expected_outer[i]))
  }
  cam.set_parent(None)
  assert_true(cam.parent() is None)
  for i in 0..<16 {
    assert_true(close(cam.world_matrix()[i], local_of_cam[i]))
  }
}

///|
test "set_camera_limits clamps the current pose and zeroes inertia" {
  let camera = @core.create_arc_rotate_camera(0.5, 1.0, 10.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  camera.set_inertial_radius_offset(0.5)
  let dispose = @core.set_camera_limits(
    camera,
    @core.ArcRotateCameraLimits::new(
      lower_alpha_limit=0.0,
      upper_alpha_limit=1.0,
      lower_beta_limit=0.2,
      upper_beta_limit=2.0,
      lower_radius_limit=2.0,
      upper_radius_limit=5.0,
    ),
  )
  assert_eq(camera.radius, 5.0)
  assert_eq(camera.inertial_radius_offset, 0.0)
  assert_eq(camera.lower_radius_limit, Some(2.0))
  assert_eq(camera.upper_radius_limit, Some(5.0))
  assert_eq(camera.lower_beta_limit, Some(0.2))
  assert_eq(camera.upper_beta_limit, Some(2.0))
  assert_eq(camera.lower_alpha_limit, Some(0.0))
  assert_eq(camera.upper_alpha_limit, Some(1.0))

  // Lower radius bound.
  camera.set_radius(1.0)
  assert_eq(camera.radius, 2.0)
  // In-range pose is untouched and keeps its inertial offsets.
  camera.set_radius(3.0)
  camera.set_inertial_radius_offset(0.25)
  let in_range = @core.set_camera_limits(
    camera,
    @core.ArcRotateCameraLimits::new(
      lower_alpha_limit=0.0,
      upper_alpha_limit=1.0,
      lower_beta_limit=0.2,
      upper_beta_limit=2.0,
      lower_radius_limit=2.0,
      upper_radius_limit=5.0,
    ),
  )
  assert_eq(camera.radius, 3.0)
  assert_eq(camera.inertial_radius_offset, 0.25)

  // Lower beta bound.
  camera.set_beta(0.1)
  assert_eq(camera.beta, 0.2)
  // Upper beta bound.
  camera.set_beta(2.5)
  assert_eq(camera.beta, 2.0)
  // Lower alpha bound.
  camera.set_alpha(-1.0)
  assert_eq(camera.alpha, 0.0)
  // Upper alpha bound.
  camera.set_alpha(5.0)
  assert_eq(camera.alpha, 1.0)

  // Unbounded sides are skipped when only some limits are set.
  let partial = @core.create_arc_rotate_camera(0.5, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let dispose_partial = @core.set_camera_limits(
    partial,
    @core.ArcRotateCameraLimits::new(),
  )
  partial.set_radius(100.0)
  partial.set_beta(-5.0)
  partial.set_alpha(9.0)
  assert_eq(partial.radius, 100.0)
  assert_eq(partial.beta, -5.0)
  assert_eq(partial.alpha, 9.0)
  dispose_partial()

  // The disposer removes only the self-clamp hook; the stored bounds remain.
  dispose()
  camera.set_radius(50.0)
  assert_eq(camera.radius, 50.0)
  assert_eq(camera.lower_radius_limit, Some(2.0))
  assert_eq(camera.upper_radius_limit, Some(5.0))
  assert_eq(camera.lower_beta_limit, Some(0.2))
  assert_eq(camera.upper_beta_limit, Some(2.0))
  assert_eq(camera.lower_alpha_limit, Some(0.0))
  assert_eq(camera.upper_alpha_limit, Some(1.0))
  in_range()
}
