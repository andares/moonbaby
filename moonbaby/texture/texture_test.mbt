// Black-box tests for the pure texture package (pixels, external image,
// sampler pool, mip generation, ref-counted release and clones).

///|
fn mock_device(mock : @mock.MockBackend) -> @gpu.Device {
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  device.val.unwrap()
}

///|
fn count_of(log : String, needle : String) -> Int32 {
  log.split(needle).count() - 1
}

///|
test "create_texture_2d_from_pixels uploads RGBA8 bytes and defaults" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let data = Bytes::makei(2 * 2 * 4, fn(i) { (i * 10 % 255).to_byte() })
  let texture = @texture.create_texture_2d_from_pixels(device, Some(data), 2, 2)
  assert_eq(texture.width, 2)
  assert_eq(texture.height, 2)
  assert_true(texture.u_scale is None)
  assert_true(texture.v_scale is None)
  assert_true(texture.u_offset is None)
  assert_true(texture.v_offset is None)
  assert_true(texture.u_ang is None)
  assert_true(texture.invert_y is None)
  let log = mock.log()
  assert_true(log.contains("create_texture(2x2,rgba8unorm,usage=6)|"))
  assert_true(log.contains("queue_write_texture(2x2,data=16,aspect=all)|"))
  assert_true(
    log.contains("create_sampler(address=clamp-to-edge,anisotropy=1)|"),
  )
  assert_true(log.contains("texture_create_view"))
}

///|
test "pixels options select sRGB format, filters and pool samplers" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let opts = @texture.PixelsTexture2DOptions::new(
    address_mode_u=@gpu.AddressMode::Repeat,
    address_mode_v=@gpu.AddressMode::MirrorRepeat,
    min_filter=@gpu.FilterMode::Linear,
    mag_filter=@gpu.FilterMode::Linear,
    srgb=true,
  )
  let first = @texture.create_texture_2d_from_pixels(
    device,
    None,
    1,
    1,
    options=opts,
  )
  let second = @texture.create_texture_2d_from_pixels(
    device,
    None,
    1,
    1,
    options=opts,
  )
  let log = mock.log()
  assert_true(log.contains("create_texture(1x1,rgba8unorm-srgb,usage=6)|"))
  // `None` data uploads nothing.
  assert_eq(count_of(log, "queue_write_texture("), 0)
  // Identical descriptors share one pooled sampler.
  assert_eq(count_of(log, "create_sampler("), 1)
  assert_true(log.contains("create_sampler(address=repeat,anisotropy=1)|"))
  let _ = first
  let _ = second
}

///|
fn invalid_size_message(
  device : @gpu.Device,
  width : Int32,
  height : Int32,
) -> String {
  let mut out = ""
  ignore(@texture.create_texture_2d_from_pixels(device, None, width, height)) catch {
    @texture.TextureError::InvalidSize(message) => out = message
    @texture.TextureError::DataTooShort(message) => out = message
    @texture.TextureError::InvalidData(message) => out = message
    @texture.TextureError::UnsupportedFormat(message) => out = message
  }
  out
}

///|
test "create_texture_2d_from_pixels validates dimensions and data length" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  assert_true(
    invalid_size_message(device, 0, 1).contains("width/height must be >= 1"),
  )
  assert_true(invalid_size_message(device, 2, 0).contains("2x0"))
  let mut data_error = ""
  ignore(
    @texture.create_texture_2d_from_pixels(device, Some(b"\x00\x00\x00"), 2, 2),
  ) catch {
    @texture.TextureError::InvalidSize(message) => data_error = message
    @texture.TextureError::DataTooShort(message) => data_error = message
    @texture.TextureError::InvalidData(message) => data_error = message
    @texture.TextureError::UnsupportedFormat(message) => data_error = message
  }
  assert_true(data_error.contains("data too short"))
}

///|
test "acquire/release reference-count the underlying texture" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let texture = @texture.create_texture_2d_from_pixels(device, None, 1, 1)
  assert_eq(count_of(mock.log(), "texture_destroy"), 0)
  @texture.acquire_texture(texture)
  assert_eq(@texture.release_texture(texture), false)
  assert_eq(count_of(mock.log(), "texture_destroy"), 0)
  assert_eq(@texture.release_texture(texture), true)
  assert_eq(count_of(mock.log(), "texture_destroy"), 1)
}

///|
test "clone_texture_2d inherits or overrides the build-time transform" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let base = @texture.create_texture_2d_from_pixels(device, None, 2, 1)
  let inherited = @texture.clone_texture_2d(base)
  assert_eq(inherited.width, 2)
  assert_eq(inherited.height, 1)
  assert_true(inherited.u_scale is None)
  let transformed = @texture.clone_texture_2d(
    base,
    u_scale=2.0,
    v_scale=3.0,
    u_offset=0.25,
    v_offset=0.5,
    u_ang=1.5,
  )
  assert_eq(transformed.u_scale, Some(2.0))
  assert_eq(transformed.v_scale, Some(3.0))
  assert_eq(transformed.u_offset, Some(0.25))
  assert_eq(transformed.v_offset, Some(0.5))
  assert_eq(transformed.u_ang, Some(1.5))
}

///|
test "external image source copies into a mipmapped texture" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let source = mock.external_image_source()
  let texture = @texture.create_texture_2d_from_external_source(
    device, source, 4, 4,
  )
  assert_eq(texture.width, 4)
  assert_eq(texture.height, 4)
  assert_true(texture.invert_y is None)
  let log = mock.log()
  assert_true(log.contains("create_texture(4x4,rgba8unorm,usage=22)|"))
  assert_true(log.contains("queue_copy_external_image_to_texture("))
  assert_true(log.contains("create_render_pipeline("))
  assert_eq(count_of(log, "begin_render_pass(label=mipmap-blit"), 2)
  assert_true(log.contains("render_pass_draw(vertices=3"))
  assert_true(log.contains("create_sampler(address=repeat,anisotropy=4)|"))
}

///|
test "external image options disable mipmaps and tune sampler/filter" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let opts = @texture.ExternalImageTexture2DOptions::new(
    mip_maps=false,
    address_mode_u=@gpu.AddressMode::ClampToEdge,
    address_mode_v=@gpu.AddressMode::ClampToEdge,
    min_filter=@gpu.FilterMode::Nearest,
    mag_filter=@gpu.FilterMode::Linear,
    invert_y=false,
    srgb=true,
    premultiply_alpha=true,
  )
  let texture = @texture.create_texture_2d_from_external_source(
    device,
    mock.external_image_source(),
    2,
    2,
    options=opts,
  )
  assert_true(texture.invert_y is None)
  let log = mock.log()
  assert_true(log.contains("create_texture(2x2,rgba8unorm-srgb,usage=22)|"))
  assert_eq(count_of(log, "create_render_pipeline("), 0)
  assert_true(
    log.contains("create_sampler(address=clamp-to-edge,anisotropy=1)|"),
  )
  let mut raised = false
  ignore(
    @texture.create_texture_2d_from_external_source(
      device,
      mock.external_image_source(),
      0,
      2,
    ),
  ) catch {
    @texture.TextureError::InvalidSize(_) => raised = true
    @texture.TextureError::DataTooShort(_) => ()
    @texture.TextureError::InvalidData(_) => ()
    @texture.TextureError::UnsupportedFormat(_) => ()
  }
  assert_true(raised)
}

///|
test "mip_level_count matches the upstream log2 formula" {
  assert_eq(@texture.mip_level_count(1, 1), 1)
  assert_eq(@texture.mip_level_count(4, 4), 3)
  assert_eq(@texture.mip_level_count(4, 2), 3)
  assert_eq(@texture.mip_level_count(1, 8), 4)
}

///|
test "generate_mipmaps no-ops on a single-level texture" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(1, 1),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
    ),
  )
  @texture.generate_mipmaps(device, texture, @gpu.TextureFormat::Rgba8Unorm)
  assert_eq(count_of(mock.log(), "create_render_pipeline("), 0)
}

///|
test "get_or_create_sampler reuses pooled samplers per descriptor" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let default_sampler = @texture.get_or_create_sampler(device)
  let again = @texture.get_or_create_sampler(device)
  assert_eq(count_of(mock.log(), "create_sampler("), 1)
  let other = @texture.get_or_create_sampler(device, descriptor=@gpu.SamplerDescriptor::{
    label: "",
    address_mode_u: @gpu.AddressMode::Repeat,
    address_mode_v: @gpu.AddressMode::Repeat,
    address_mode_w: @gpu.AddressMode::Repeat,
    mag_filter: @gpu.FilterMode::Linear,
    min_filter: @gpu.FilterMode::Linear,
    mipmap_filter: @gpu.MipmapFilterMode::Nearest,
    lod_min_clamp: 0.0,
    lod_max_clamp: 32.0,
    max_anisotropy: 1,
    compare: None,
  })
  assert_eq(count_of(mock.log(), "create_sampler("), 2)
  let _ = default_sampler
  let _ = again
  let _ = other
}

///|
test "Texture2DOptions::new leaves every field unset by default" {
  let opts = @texture.Texture2DOptions::new(mip_maps=false, srgb=true)
  assert_eq(opts.mip_maps, Some(false))
  assert_true(opts.address_mode_u is None)
  assert_true(opts.address_mode_v is None)
  assert_true(opts.min_filter is None)
  assert_true(opts.mag_filter is None)
  assert_true(opts.invert_y is None)
  assert_eq(opts.srgb, Some(true))
  assert_true(opts.premultiply_alpha is None)
}

///|
test "TextureError::message renders both variants" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let mut size_error : @texture.TextureError? = None
  ignore(@texture.create_texture_2d_from_pixels(device, None, 0, 1)) catch {
    err => size_error = Some(err)
  }
  assert_true(
    size_error.unwrap().message().contains("width/height must be >= 1"),
  )
  let mut short_error : @texture.TextureError? = None
  ignore(@texture.create_texture_2d_from_pixels(device, Some(b"\x00"), 2, 2)) catch {
    err => short_error = Some(err)
  }
  assert_true(short_error.unwrap().message().contains("data too short"))
}

///|
test "disown_texture decrements multi-owner and handles unknown entries" {
  let mock = @mock.MockBackend::new()
  let device = mock_device(mock)
  let texture = @texture.create_texture_2d_from_pixels(device, None, 1, 1)
  @texture.acquire_texture(texture)
  assert_false(@texture.disown_texture(texture))
  assert_true(@texture.disown_texture(texture))
  assert_true(@texture.disown_texture(texture))
  // Release after disown destroys the GPU resource immediately.
  assert_true(@texture.release_texture(texture))
  assert_true(mock.log().contains("texture_destroy|"))
}
