// White-box tests for texture internals that need package-private access.

///|
fn wb_mock_device(mock : @mock.MockBackend) -> @gpu.Device {
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  device.val.unwrap()
}

///|
test "releasing an untracked texture destroys it immediately" {
  let mock = @mock.MockBackend::new()
  let device = wb_mock_device(mock)
  let orphan_texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(1, 1),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
    ),
  )
  let orphan = Texture2D::{
    texture: orphan_texture,
    view: orphan_texture.create_view(),
    sampler: get_or_create_sampler(device),
    width: 1,
    height: 1,
    u_scale: None,
    v_scale: None,
    u_offset: None,
    v_offset: None,
    u_ang: None,
    invert_y: None,
    _has_tx: None,
    _tex_coord: None,
  }
  let before = mock.log().split("texture_destroy").count() - 1
  assert_eq(release_texture(orphan), true)
  assert_eq(mock.log().split("texture_destroy").count() - 1, before + 1)
}
