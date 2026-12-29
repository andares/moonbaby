// Black-box tests for the light entities.

///|
test "create_hemispheric_light uses the upstream defaults" {
  let light = @core.create_hemispheric_light()
  assert_eq(light.light_type(), "hemispheric")
  assert_eq(light.direction.x(), 0.0)
  assert_eq(light.direction.y(), 1.0)
  assert_eq(light.direction.z(), 0.0)
  assert_eq(light.intensity, 1.0)
  assert_eq(light.diffuse_color.r, 1.0)
  assert_eq(light.specular_color.g, 1.0)
  assert_eq(light.ground_color.b, 0.0)
  assert_eq(light.name(), "")
  let custom = @core.create_hemispheric_light(
    direction={ x: 1.0, y: 0.0, z: 0.0, },
    intensity=0.5,
  )
  assert_eq(custom.direction.x(), 1.0)
  assert_eq(custom.intensity, 0.5)
}

///|
test "create_directional_light uses the upstream defaults" {
  let light = @core.create_directional_light({ x: -1.0, y: -1.0, z: -1.0, })
  assert_eq(light.light_type(), "directional")
  assert_eq(light.direction.x(), -1.0)
  assert_eq(light.intensity, 1.0)
  assert_eq(light.diffuse.r, 1.0)
  assert_eq(light.specular.b, 1.0)
  assert_eq(light.position().x(), 0.0)
  let dim = @core.create_directional_light(
    { x: 0.0, y: -1.0, z: 0.0, },
    intensity=2.0,
  )
  assert_eq(dim.intensity, 2.0)
}

///|
test "light colour setters write plain data" {
  let hemi = @core.create_hemispheric_light()
  hemi.set_intensity(0.25)
  hemi.set_diffuse_color({ r: 0.1, g: 0.2, b: 0.3, })
  hemi.set_specular_color({ r: 0.4, g: 0.5, b: 0.6, })
  hemi.set_ground_color({ r: 0.7, g: 0.8, b: 0.9, })
  assert_eq(hemi.intensity, 0.25)
  assert_eq(hemi.diffuse_color.g, 0.2)
  assert_eq(hemi.specular_color.b, 0.6)
  assert_eq(hemi.ground_color.r, 0.7)
  let dir = @core.create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  dir.set_intensity(3.0)
  dir.set_diffuse({ r: 0.1, g: 0.1, b: 0.1, })
  dir.set_specular({ r: 0.2, g: 0.2, b: 0.2, })
  assert_eq(dir.intensity, 3.0)
  assert_eq(dir.diffuse.r, 0.1)
  assert_eq(dir.specular.g, 0.2)
}

///|
test "Light union exposes the concrete light and its node" {
  let hemi = @core.create_hemispheric_light()
  let dir = @core.create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let hemi_light = @core.Light::Hemispheric(hemi)
  let dir_light = @core.Light::Directional(dir)
  assert_eq(hemi_light.light_type(), "hemispheric")
  assert_eq(dir_light.light_type(), "directional")
  assert_eq(hemi_light.state().name(), "")
  let hemi_node = hemi_light.as_node()
  let dir_node = dir_light.as_node()
  hemi_node.set_name("hemi")
  dir_node.set_name("dir")
  assert_eq(hemi.name(), "hemi")
  assert_eq(dir.name(), "dir")
  match hemi.as_entity() {
    @core.SceneEntity::Light(@core.Light::Hemispheric(seen)) =>
      assert_eq(seen.intensity, 1.0)
    _ => assert_true(false)
  }
  match dir.as_entity() {
    @core.SceneEntity::Light(@core.Light::Directional(seen)) =>
      assert_eq(seen.intensity, 1.0)
    _ => assert_true(false)
  }
}

///|
test "write_world_light_direction normalises through the light matrix" {
  let data = FixedArray::make(4, 0.0)
  let identity = @math.create_identity_mat4()
  @core.write_world_light_direction(data, 0, identity, {
    x: 0.0,
    y: -2.0,
    z: 0.0,
  })
  assert_true(close(data[0], 0.0))
  assert_true(close(data[1], -1.0))
  assert_true(close(data[2], 0.0))
  // A scaled world matrix must not change the direction's length.
  let scaled = @math.create_scaling_mat4(4.0, 4.0, 4.0)
  @core.write_world_light_direction(data, 0, scaled, { x: 1.0, y: 0.0, z: 0.0, })
  assert_true(close(data[0], 1.0))
  // A zero direction stays zero (upstream's `hypot || 1` guard).
  @core.write_world_light_direction(data, 0, identity, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  assert_eq(data[0], 0.0)
  assert_eq(data[1], 0.0)
  assert_eq(data[2], 0.0)
  // Offsets write into the requested slot.
  let slot = FixedArray::make(8, 9.0)
  @core.write_world_light_direction(slot, 4, identity, {
    x: 0.0,
    y: 1.0,
    z: 0.0,
  })
  assert_eq(slot[3], 9.0)
  assert_true(close(slot[5], 1.0))
}

///|
test "point light mirrors upstream defaults and setters" {
  let point = @core.create_point_light({ x: 1.0, y: 2.0, z: 3.0, })
  assert_eq(point.light_type(), "point")
  assert_eq(point.position().x(), 1.0)
  assert_eq(point.position().y(), 2.0)
  assert_eq(point.position().z(), 3.0)
  assert_eq(point.intensity, 1.0)
  assert_eq(point.diffuse.r, 1.0)
  assert_eq(point.specular.b, 1.0)
  assert_eq(point.range, 1.7976931348623157e308)
  point.set_intensity(2.5)
  point.set_diffuse({ r: 0.2, g: 0.4, b: 0.6, })
  point.set_specular({ r: 0.7, g: 0.8, b: 0.9, })
  point.set_range(12.0)
  assert_eq(point.intensity, 2.5)
  assert_eq(point.diffuse.g, 0.4)
  assert_eq(point.specular.b, 0.9)
  assert_eq(point.range, 12.0)
  assert_eq(point.world_matrix()[12], 1.0)
  assert_true(point.world_matrix_version() >= 0)
  assert_true(point.parent() is None)
  let dim = @core.create_point_light(
    { x: 0.0, y: 0.0, z: 0.0, },
    intensity=0.25,
  )
  assert_eq(dim.intensity, 0.25)
  let light = @core.Light::Point(point)
  assert_eq(light.light_type(), "point")
  assert_eq(light.id(), point.id)
  assert_eq(light.state().name(), "")
  let node = light.as_node()
  node.set_name("p")
  assert_eq(point.name(), "p")
  let other = @core.create_transform_node("parent")
  let provider : &@core.IWorldMatrixProvider = other
  point.set_parent(Some(provider))
  assert_true(point.parent() is Some(_))
  point.set_parent(None)
  match point.as_entity() {
    @core.SceneEntity::Light(@core.Light::Point(seen)) =>
      assert_eq(seen.range, 12.0)
    _ => assert_true(false)
  }
}

///|
test "spot light mirrors upstream defaults and setters" {
  let spot = @core.create_spot_light(
    { x: 1.0, y: 2.0, z: 3.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    0.8,
    6.0,
  )
  assert_eq(spot.light_type(), "spot")
  assert_eq(spot.position().x(), 1.0)
  assert_eq(spot.direction.y(), -1.0)
  assert_eq(spot.angle, 0.8)
  assert_eq(spot.exponent, 6.0)
  assert_eq(spot.intensity, 1.0)
  assert_eq(spot.diffuse.g, 1.0)
  assert_eq(spot.specular.r, 1.0)
  assert_eq(spot.range, 1.7976931348623157e308)
  spot.set_intensity(1.5)
  spot.set_diffuse({ r: 0.1, g: 0.2, b: 0.3, })
  spot.set_specular({ r: 0.4, g: 0.5, b: 0.6, })
  spot.set_range(20.0)
  spot.set_angle(1.1)
  spot.set_exponent(9.0)
  assert_eq(spot.intensity, 1.5)
  assert_eq(spot.diffuse.b, 0.3)
  assert_eq(spot.specular.g, 0.5)
  assert_eq(spot.range, 20.0)
  assert_eq(spot.angle, 1.1)
  assert_eq(spot.exponent, 9.0)
  spot.direction.set(0.0, 0.0, -1.0)
  assert_eq(spot.direction.z(), -1.0)
  assert_eq(spot.world_matrix()[12], 1.0)
  assert_true(spot.world_matrix_version() >= 0)
  assert_true(spot.parent() is None)
  let dim = @core.create_spot_light(
    { x: 0.0, y: 0.0, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    0.5,
    2.0,
    intensity=0.75,
  )
  assert_eq(dim.intensity, 0.75)
  let light = @core.Light::Spot(spot)
  assert_eq(light.light_type(), "spot")
  assert_eq(light.id(), spot.id)
  assert_eq(light.state().name(), "")
  let node = light.as_node()
  node.set_name("s")
  assert_eq(spot.name(), "s")
  let other = @core.create_transform_node("parent")
  let provider : &@core.IWorldMatrixProvider = other
  spot.set_parent(Some(provider))
  assert_true(spot.parent() is Some(_))
  spot.set_parent(None)
  match spot.as_entity() {
    @core.SceneEntity::Light(@core.Light::Spot(seen)) =>
      assert_eq(seen.exponent, 9.0)
    _ => assert_true(false)
  }
}

///|
test "set_max_lights updates the cap and rejects non-positive values" {
  assert_eq(@core.max_lights(), 16)
  @core.set_max_lights(8)
  assert_eq(@core.max_lights(), 8)
  let mut raised = false
  @core.set_max_lights(0) catch {
    @core.MoonbabyError::Gpu(_) => raised = true
    @core.MoonbabyError::LiteError(_, _) => ()
  }
  assert_true(raised)
  @core.set_max_lights(16)
  assert_eq(@core.max_lights(), 16)
}
