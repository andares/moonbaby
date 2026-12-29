// White-box tests for the Standard per-texture UV channel writer's legacy
// lightmap rotation/flip path.

///|
fn wb_texture() -> @texture.Texture2D {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  try! @texture.create_texture_2d_from_pixels(device.val.unwrap(), None, 1, 1)
}

///|
test "an absent lightmap keeps its identity UV channel" {
  let props = create_standard_material()
  props.uv_scale = (4.0, 5.0)
  props.uv_offset = (0.1, 0.2)
  let data = write_standard_uv_transform_channels(props)
  assert_eq(data[40], 4.0)
  assert_eq(data[41], 0.0)
  assert_eq(data[42], 0.0)
  assert_eq(data[43], 5.0)
  assert_eq(data[44], 0.1)
  assert_eq(data[45], 0.2)
}

///|
test "legacy lightmap flip suppresses texture rotation before flipping" {
  let props = create_standard_material()
  props.uv_scale = (2.0, 3.0)
  props.uv_offset = (0.25, 0.5)
  let texture = wb_texture()
  texture.u_scale = Some(2.0)
  texture.v_scale = Some(3.0)
  texture.u_ang = Some(@cmath.PI)
  texture.u_offset = Some(0.1)
  texture.v_offset = Some(0.2)
  let data = FixedArray::make(56, 0.0)
  write_uv_channel(data, 5, Some(texture), props, true)
  assert_eq(data[40], 4.0)
  assert_eq(data[41], 0.0)
  assert_eq(data[42], 0.0)
  assert_eq(data[43], -9.0)
  assert_eq(data[44], 0.6)
  assert_true((data[45] - -0.7).abs() < 1.0e-9)
}
