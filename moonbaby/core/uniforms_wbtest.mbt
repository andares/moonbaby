// White-box tests for the S3 UBO layout helpers.

///|
fn wb_device(mock : @mock.MockBackend) -> @gpu.Device {
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  device.val.unwrap()
}

///|
fn near(a : Double, b : Double) -> Bool {
  (a - b).abs() < 1.0e-9
}

///|
test "uv_transform composes material and per-texture transforms" {
  let mock = @mock.MockBackend::new()
  let device = wb_device(mock)
  let base = try! @texture.create_texture_2d_from_pixels(device, None, 1, 1)
  let texture = @texture.clone_texture_2d(
    base,
    u_scale=2.0,
    v_scale=3.0,
    u_offset=0.25,
    v_offset=0.5,
    u_ang=0.0,
  )
  let props = @material.create_standard_material()
  props.uv_scale = (4.0, 5.0)
  props.uv_offset = (0.1, 0.2)
  props.diffuse_texture = Some(texture)
  let t = uv_transform(props)
  assert_true(near(t.m00, 8.0))
  assert_true(near(t.m01, 0.0))
  assert_true(near(t.m10, 0.0))
  assert_true(near(t.m11, 15.0))
  assert_true(near(t.tx, 8.0 * 0.1 + 0.25))
  assert_true(near(t.ty, 15.0 * 0.2 + 0.5))

  // Rotation composes both basis vectors and the material offset.
  texture.u_ang = Some(@cmath.PI / 2.0)
  let rotated = uv_transform(props)
  assert_true(rotated.m00.abs() < 1.0e-9)
  assert_true(near(rotated.m01, 15.0))
  assert_true(near(rotated.m10, -8.0))
  assert_true(rotated.m11.abs() < 1.0e-9)
  assert_true(near(rotated.tx, 15.0 * 0.2 + 0.25))
  assert_true(near(rotated.ty, -8.0 * 0.1 + 0.5))

  // invertY flips the second basis vector and mirrors translation.
  texture.invert_y = Some(true)
  let inverted = uv_transform(props)
  assert_true(near(inverted.m10, 8.0))
  assert_true(inverted.m11.abs() < 1.0e-9)
  assert_true(near(inverted.ty, 1.0 - (-8.0 * 0.1 + 0.5)))

  // No texture keeps the material-only transform.
  props.diffuse_texture = None
  let plain = uv_transform(props)
  assert_true(near(plain.m00, 4.0))
  assert_true(near(plain.m11, 5.0))
  assert_true(near(plain.tx, 0.1))
  assert_true(near(plain.ty, 0.2))

  // Legacy invertY with no other per-texture transform preserves the base
  // standard-template offset rule.
  base.invert_y = Some(true)
  props.diffuse_texture = Some(base)
  let legacy = uv_transform(props)
  assert_true(near(legacy.m00, 4.0))
  assert_true(near(legacy.m11, -5.0))
  assert_true(near(legacy.tx, 0.1))
  assert_true(near(legacy.ty, 5.2))
}

///|
test "write_material_ubo emits the 96-byte material layout" {
  let mock = @mock.MockBackend::new()
  let device = wb_device(mock)
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(96L, @gpu.BUFFER_USAGE_UNIFORM),
  )
  let props = @material.create_standard_material()
  write_material_ubo(device.queue(), buffer, props)
  assert_true(mock.log().contains("queue_write_buffer(offset=0,data=96"))
}

///|
test "standard_wgsl sizes both light-index arrays from max_lights" {
  let source = standard_wgsl(false, false, 20)
  assert_true(source.contains("array<LightEntry, 20>"))
  assert_true(source.contains("li: array<vec4<u32>, 5>"))
}
