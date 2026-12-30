// White-box tests for texture cube/prefilter internal branches.

///|
test "generate_mipmaps face branch sets per-layer views" {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  let dev = device.val.unwrap()
  let tex = dev.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(8, 8, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
      mip_level_count=4,
    ),
  )
  generate_mipmaps(dev, tex, @gpu.TextureFormat::Rgba8Unorm, face=2)
  assert_true(mock.log().contains("begin_render_pass(label=mipmap-blit,"))
}

///|
test "prefilter and cube_texture_from_parts internal branches" {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  let dev = device.val.unwrap()
  // 1x1 single-mip source with no COPY_SRC -> can_copy false even when gamma_space=false.
  let src = dev.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(1, 1, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba16Float,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_STORAGE_BINDING,
      mip_level_count=1,
    ),
  )
  let view = src.create_view(descriptor=@gpu.TextureViewDescriptor::{
    label: "c",
    format: None,
    dimension: Some(@gpu.TextureViewDimension::Cube),
    aspect: @gpu.TextureAspect::All,
    base_mip_level: 0,
    mip_level_count: None,
    base_array_layer: 0,
    array_layer_count: None,
    usage: None,
    swizzle: None,
  })
  let cube = cube_texture_from_parts(
    src,
    view,
    get_trilinear_sampler(dev),
    1,
    1,
    1,
    @gpu.TextureFormat::Rgba16Float,
    @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
  )
  let out = prefilter_cube_texture(
    dev,
    cube,
    options=PrefilterCubeTextureOptions::new(gamma_space=false),
  )
  assert_eq(out.mip_level_count, 1)
  assert_true(physical_equal(out.sampler, get_trilinear_sampler(dev)))
  let out_default = prefilter_cube_texture(dev, cube)
  assert_eq(out_default.width, 1)
  let view_releases = fn() {
    mock.log().split("resource_release(kind=texture_view").count() - 1
  }
  let before_out = view_releases()
  dispose_prefiltered_cube_texture(out)
  assert_eq(view_releases(), before_out + 1)
  let before_default = view_releases()
  dispose_prefiltered_cube_texture(out_default)
  assert_eq(view_releases(), before_default + 1)

  // Bilinear & trilinear pool hits on second call.
  let b1 = get_bilinear_sampler(dev)
  let b2 = get_bilinear_sampler(dev)
  assert_true(physical_equal(b1, b2))
  clear_sampler_cache(dev)
}
