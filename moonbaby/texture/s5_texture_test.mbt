// Black-box tests for S5 cube/environment, KTX1, KTX2 and prefilter additions.

///|
fn s5_device(mock : @mock.MockBackend) -> @gpu.Device {
  mock.set_features(
    @gpu.GpuFeatures::from_bits(
      @gpu.FEATURE_TEXTURE_COMPRESSION_BC |
      @gpu.FEATURE_TEXTURE_COMPRESSION_ETC2 |
      @gpu.FEATURE_TEXTURE_COMPRESSION_ASTC,
    ),
  )
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  device.val.unwrap()
}

///|
fn count_substr_k(needle : String, haystack : String) -> Int32 {
  haystack.split(needle).count() - 1
}

///|
fn expect_tex_err_message(f : () -> Unit raise @texture.TextureError) -> String {
  let mut out = ""
  ignore(f()) catch {
    e => out = e.message()
  }
  out
}

///|
fn expect_str_tex_err(f : () -> String raise @texture.TextureError) -> String {
  let mut out = ""
  ignore(f()) catch {
    e => out = e.message()
  }
  out
}

///|
test "KTX1 golden positive cases upload block-padded mip extents" {
  let mut consumed = 0
  let seen : Array[String] = []
  for c in @texture.ktx1_goldens {
    seen.push(c.id)
    consumed += 1
    let mock = @mock.MockBackend::new()
    let device = s5_device(mock)
    let parsed = @texture.parse_ktx1(c.bytes)
    assert_eq(parsed.width, c.width)
    assert_eq(parsed.height, c.height)
    assert_eq(parsed.mips.length(), c.mip_count)
    assert_eq(parsed.format.gpu_format.to_string(), c.format)
    let tex = @texture.upload_ktx1(device, parsed)
    assert_eq(tex.width, c.width)
    assert_eq(tex.height, c.height)
    let log = mock.log()
    assert_eq(tex.texture.mip_level_count(), c.mip_count)
    assert_eq(tex.texture.format().to_string(), c.format)
    assert_eq(count_substr_k("queue_write_texture(", log), c.mip_count)
    for i in 0..<c.copy_widths.length() {
      assert_true(
        log.contains(
          "queue_write_texture(" +
          c.copy_widths[i].to_string() +
          "x" +
          c.copy_heights[i].to_string() +
          ",",
        ),
      )
    }
  }
  assert_eq(consumed, @texture.ktx1_goldens.length())
  assert_eq(seen.length(), consumed)
}

///|
test "KTX1 negative cases match upstream error messages" {
  let seen : Map[String, Bool] = Map([])
  for c in @texture.ktx1_error_cases {
    seen.set(c.id, true)
    let msg = expect_str_tex_err(fn() raise @texture.TextureError {
      parse_ktx1_result_text(c.bytes)
    })
    assert_true(msg.contains(c.message_part), msg~)
  }
  assert_eq(seen.length(), @texture.ktx1_error_cases.length())
}

///|
fn parse_ktx1_result_text(bytes : Bytes) -> String raise @texture.TextureError {
  ignore(@texture.parse_ktx1(bytes))
  "ok"
}

///|
fn ktx1_with_u32(offset : Int32, value : Int64) -> Bytes {
  let src = @texture.ktx1_goldens[0].bytes
  Bytes::makei(src.length(), fn(i) {
    if i >= offset && i < offset + 4 {
      ((value >> ((i - offset) * 8)) & 0xffL).to_int().to_byte()
    } else {
      src[i]
    }
  })
}

///|
test "KTX1 unsigned header fields reject overflow instead of aborting" {
  let cases : Array[(Bytes, String)] = [
    (ktx1_with_u32(60, 0x80000000L), "key/value data overflows"),
    (ktx1_with_u32(64, 0x80000000L), "data overflows buffer"),
    (ktx1_with_u32(44, 0x80000000L), "3D textures not supported"),
    (ktx1_with_u32(48, 0x80000000L), "texture arrays not supported"),
    (ktx1_with_u32(56, 0x80000000L), "invalid mip level count"),
    (ktx1_with_u32(28, 0x80000000L), "unknown glInternalFormat"),
    (ktx1_with_u32(36, 0L), "invalid dimensions"),
    (ktx1_with_u32(36, 0x80000000L), "invalid dimensions"),
  ]
  for c in cases {
    let msg = expect_str_tex_err(fn() raise @texture.TextureError {
      parse_ktx1_result_text(c.0)
    })
    assert_true(msg.contains(c.1), msg~)
  }
}

///|
test "KTX1 format table, suffix mapping and URL rewriting branches" {
  // Cover full table including all ASTC linear/sRGB and BC/ETC entries.
  let gls : Array[Int32] = [
    0x83f0, 0x83f1, 0x83f2, 0x83f3, 0x8dbb, 0x8dbc, 0x8dbd, 0x8dbe, 0x8e8f, 0x8e8e,
    0x8e8c, 0x8e8d, 0x9270, 0x9271, 0x9272, 0x9273, 0x9274, 0x9275, 0x9276, 0x9277,
    0x9278, 0x9279,
  ]
  for g in gls {
    assert_true(@texture.get_compressed_format(g) is Some(_))
  }
  for i in 0..<14 {
    assert_true(
      @texture.get_compressed_format((0x93b0 + i).to_int()) is Some(_),
    )
    assert_true(
      @texture.get_compressed_format((0x93d0 + i).to_int()) is Some(_),
    )
  }
  assert_true(@texture.get_compressed_format(0xdead) is None)
  assert_true(@texture.get_compressed_format(0x93be) is None)
  assert_eq(
    @texture.suffix_to_feature("-ASTC.ktx"),
    Some("texture-compression-astc"),
  )
  assert_eq(
    @texture.suffix_to_feature("-DXT.ktx"),
    Some("texture-compression-bc"),
  )
  assert_eq(
    @texture.suffix_to_feature("-s3tc.ktx"),
    Some("texture-compression-bc"),
  )
  assert_eq(
    @texture.suffix_to_feature("-BC5.ktx"),
    Some("texture-compression-bc"),
  )
  assert_eq(
    @texture.suffix_to_feature("-etc2.ktx"),
    Some("texture-compression-etc2"),
  )
  assert_eq(@texture.suffix_to_feature("-pvrtc.ktx"), None)
  assert_eq(
    @texture.rewrite_ktx_url("a/b/UV.png", "-dxt.ktx"),
    "a/b/UV-dxt.ktx",
  )
  assert_eq(
    @texture.rewrite_ktx_url("a/b/UV.png?v=1", "-dxt.ktx"),
    "a/b/UV-dxt.ktx?v=1",
  )
  assert_eq(@texture.rewrite_ktx_url("a/b/UV", "-dxt.ktx"), "a/b/UV-dxt.ktx")

  // Compressed upload options + missing feature branch.
  let mock = @mock.MockBackend::new()
  let device = s5_device(mock)
  let parsed = @texture.parse_ktx1(@texture.ktx1_goldens[0].bytes)
  let opts = @texture.Texture2DOptions::new(
    min_filter=@gpu.FilterMode::Nearest,
    mag_filter=@gpu.FilterMode::Linear,
  )
  let t1 = @texture.upload_ktx1(device, parsed, options=opts)
  assert_true(physical_equal(t1.texture, t1.texture))
  mock.set_features(@gpu.GpuFeatures::empty())
  let err = expect_tex_err_message(fn() raise @texture.TextureError {
    @texture.upload_ktx1(device, parsed) |> ignore
  })
  assert_true(err.contains("device does not support"))

  // Uncompressed KTX1 (glType != 0 / glFormat != 0) rejected.
  let src_b = @texture.ktx1_goldens[0].bytes
  let arr : Array[Byte] = []
  for i in 0..<src_b.length() {
    arr.push(if i == 16 { 1 } else { src_b[i] })
  }
  let b = Bytes::from_array(arr)
  assert_true(
    expect_str_tex_err(fn() raise @texture.TextureError {
      parse_ktx1_result_text(b)
    }).contains("glType"),
  )
}

///|
test "KTX2 srgb format mapping covers every branch" {
  let linear = [
    @gpu.TextureFormat::Rgba8Unorm,
    @gpu.TextureFormat::Bc1RgbaUnorm,
    @gpu.TextureFormat::Bc2RgbaUnorm,
    @gpu.TextureFormat::Bc3RgbaUnorm,
    @gpu.TextureFormat::Bc7RgbaUnorm,
    @gpu.TextureFormat::Etc2Rgb8Unorm,
    @gpu.TextureFormat::Etc2Rgb8A1Unorm,
    @gpu.TextureFormat::Etc2Rgba8Unorm,
    @gpu.TextureFormat::Astc4X4Unorm,
    @gpu.TextureFormat::Astc5X4Unorm,
    @gpu.TextureFormat::Astc5X5Unorm,
    @gpu.TextureFormat::Astc6X5Unorm,
    @gpu.TextureFormat::Astc6X6Unorm,
    @gpu.TextureFormat::Astc8X5Unorm,
    @gpu.TextureFormat::Astc8X6Unorm,
    @gpu.TextureFormat::Astc8X8Unorm,
    @gpu.TextureFormat::Astc10X5Unorm,
    @gpu.TextureFormat::Astc10X6Unorm,
    @gpu.TextureFormat::Astc10X8Unorm,
    @gpu.TextureFormat::Astc10X10Unorm,
    @gpu.TextureFormat::Astc12X10Unorm,
    @gpu.TextureFormat::Astc12X12Unorm,
  ]
  for f in linear {
    assert_true(@texture.srgb_format(f).to_string().has_suffix("-srgb"))
  }
  assert_eq(
    @texture.srgb_format(@gpu.TextureFormat::R8Unorm),
    @gpu.TextureFormat::R8Unorm,
  )
}

///|
fn ktx2_mip(w : Int32, h : Int32, len : Int32) -> @texture.Ktx2DecodedMip {
  { width: w, height: h, data: Bytes::make(len, 0x7f), }
}

///|
fn ktx2_dec_with_base(
  fmt : Int32,
  width : Int32,
  height : Int32,
  mips : Array[@texture.Ktx2DecodedMip],
) -> @texture.Ktx2DecodedData {
  {
    width,
    height,
    transcoded_format: fmt,
    is_in_gamma_space: false,
    has_alpha: true,
    transcoder_name: "test",
    errors: None,
    mipmaps: mips,
  }
}

///|
fn ktx2_dec(
  fmt : Int32,
  mips : Array[@texture.Ktx2DecodedMip],
  errors? : String,
) -> @texture.Ktx2DecodedData {
  let base_w = if mips.length() == 0 { 4 } else { mips[0].width }
  let base_h = if mips.length() == 0 { 4 } else { mips[0].height }
  let data = ktx2_dec_with_base(fmt, base_w, base_h, mips)
  { ..data, errors, }
}

///|
test "KTX2 device caps and decoded upload paths" {
  let mock = @mock.MockBackend::new()
  let device = s5_device(mock)
  let caps = @texture.device_ktx2_caps(device)
  assert_true(caps.s3tc && caps.bptc)
  assert_true(caps.astc)
  assert_true(caps.etc2 && caps.etc1)
  assert_false(caps.pvrtc)
  // Compressed upload (BC7) sRGB and linear, single mip (nearest mip filter).
  let bc7 = ktx2_dec(0x8e8c, [ktx2_mip(4, 4, 16)])
  let t_bc7 = @texture.upload_ktx2_decoded(device, bc7, true)
  assert_eq(t_bc7.width, 4)
  assert_eq(t_bc7.invert_y, Some(true))
  // Compressed non-linear (ASTC 5x4 -> block padded copy extents).
  let astc = ktx2_dec(0x93b1, [ktx2_mip(5, 4, 16)])
  ignore(@texture.upload_ktx2_decoded(device, astc, false))
  // Full chain reaches the 1x1 tail where right-shifting the base dimension
  // yields zero and validation must clamp to one.
  let tail = ktx2_dec(0x8e8c, [
    ktx2_mip(4, 4, 16),
    ktx2_mip(2, 2, 16),
    ktx2_mip(1, 1, 16),
  ])
  let tail_tex = @texture.upload_ktx2_decoded(device, tail, false)
  assert_eq(tail_tex.texture.mip_level_count(), 3)
  // Non-square chains independently reach the width==0 and height==0 clamp.
  let narrow = ktx2_dec(0x8e8c, [
    ktx2_mip(2, 4, 16),
    ktx2_mip(1, 2, 16),
    ktx2_mip(1, 1, 16),
  ])
  ignore(@texture.upload_ktx2_decoded(device, narrow, false))
  let wide = ktx2_dec(0x8e8c, [
    ktx2_mip(4, 2, 16),
    ktx2_mip(2, 1, 16),
    ktx2_mip(1, 1, 16),
  ])
  ignore(@texture.upload_ktx2_decoded(device, wide, false))

  // Uncompressed RGBA8 sRGB and R8/RG8 linear.
  let rgba = ktx2_dec(0x8058, [ktx2_mip(4, 4, 64), ktx2_mip(2, 2, 16)])
  let t_rgba = @texture.upload_ktx2_decoded(device, rgba, true)
  assert_eq(t_rgba.height, 4)
  let r8 = ktx2_dec(0x8229, [ktx2_mip(4, 4, 16)])
  ignore(@texture.upload_ktx2_decoded(device, r8, false))
  let rg8 = ktx2_dec(0x822b, [ktx2_mip(4, 4, 32)])
  ignore(@texture.upload_ktx2_decoded(device, rg8, true))

  mock.set_features(
    @gpu.GpuFeatures::from_bits(@gpu.FEATURE_TEXTURE_COMPRESSION_ETC2),
  )
  let caps2 = @texture.device_ktx2_caps(device)
  assert_false(caps2.astc)
  assert_false(caps2.s3tc)
  assert_true(caps2.etc2)

  // Error branches.
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(
        device,
        ktx2_dec(0x8058, [ktx2_mip(4, 4, 64)], errors="bad stream"),
        false,
      )
      |> ignore
    }).contains("KTX2: bad stream"),
  )
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(device, ktx2_dec(0x8058, []), false)
      |> ignore
    }).contains("no mipmaps"),
  )
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(
        device,
        ktx2_dec(0x8058, [ktx2_mip(4, 4, 0)]),
        false,
      )
      |> ignore
    }).contains("empty mip 0"),
  )
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(
        device,
        ktx2_dec(0x8058, [ktx2_mip(4, 4, 10)]),
        false,
      )
      |> ignore
    }).contains("expected 64"),
  )
  mock.set_features(
    @gpu.GpuFeatures::from_bits(
      @gpu.FEATURE_TEXTURE_COMPRESSION_BC |
      @gpu.FEATURE_TEXTURE_COMPRESSION_ETC2 |
      @gpu.FEATURE_TEXTURE_COMPRESSION_ASTC,
    ),
  )
  let before_invalid = count_substr_k("create_texture(", mock.log())
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(
        device,
        ktx2_dec(0x8e8c, [ktx2_mip(4, 4, 15)]),
        false,
      )
      |> ignore
    }).contains("compressed mip 0 has 15 bytes, expected 16"),
  )
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(
        device,
        ktx2_dec_with_base(0x8e8c, 8, 8, [ktx2_mip(4, 4, 16)]),
        false,
      )
      |> ignore
    }).contains("base dimensions 8x8 do not match mip 0 4x4"),
  )
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(
        device,
        ktx2_dec(0x8e8c, [ktx2_mip(4, 4, 16), ktx2_mip(4, 4, 16)]),
        false,
      )
      |> ignore
    }).contains("mip 1 dimensions 4x4, expected 2x2"),
  )
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(
        device,
        ktx2_dec(0x8e8c, [ktx2_mip(1, 1, 16), ktx2_mip(1, 1, 16)]),
        false,
      )
      |> ignore
    }).contains("too many mip levels 2"),
  )
  assert_eq(count_substr_k("create_texture(", mock.log()), before_invalid)
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(
        device,
        ktx2_dec(0x1234, [ktx2_mip(4, 4, 16)]),
        false,
      )
      |> ignore
    }).contains("0x1234"),
  )
  mock.set_features(@gpu.GpuFeatures::empty())
  assert_true(
    expect_tex_err_message(fn() raise @texture.TextureError {
      @texture.upload_ktx2_decoded(device, bc7, false) |> ignore
    }).contains("device does not support"),
  )
}

///|
test "cube texture creation and raw GPU texture refcount branches" {
  let mock = @mock.MockBackend::new()
  let dev = s5_device(mock)
  let imgs : Array[@gpu.ExternalImageSource] = []
  for i in 0..<6 {
    let _ = i
    imgs.push(mock.external_image_source())
  }
  let cube = try! @texture.create_cube_texture_from_external_sources(
    dev, imgs, 4, 4,
  )
  assert_eq(cube.width, 4)
  assert_eq(cube.mip_level_count, 3)
  assert_eq(cube.format, @gpu.TextureFormat::Rgba8Unorm)

  let too_few : Array[@gpu.ExternalImageSource] = [imgs[0]]
  let e1 = expect_str_tex_err(fn() raise @texture.TextureError {
    @texture.create_cube_texture_from_external_sources(dev, too_few, 4, 4)
    |> ignore
    "x"
  })
  assert_true(e1.contains("expected 6 cube faces"))
  let e2 = expect_str_tex_err(fn() raise @texture.TextureError {
    @texture.create_cube_texture_from_external_sources(dev, imgs, 0, 4)
    |> ignore
    "x"
  })
  assert_true(e2.contains("dimensions must be >= 1"))
  let e3 = expect_str_tex_err(fn() raise @texture.TextureError {
    @texture.create_cube_texture_from_external_sources(dev, imgs, 4, 2)
    |> ignore
    "x"
  })
  assert_true(e3.contains("must be square"))

  // Raw GPU texture refcounts: new -> hit -> release (remaining) -> release (destroy) -> release (never acquired).
  let t = cube.texture
  @texture.acquire_gpu_texture(t)
  @texture.acquire_gpu_texture(t)
  assert_false(@texture.release_gpu_texture(t))
  assert_true(@texture.release_gpu_texture(t))
  assert_true(@texture.release_gpu_texture(t))

  // Upload single-mip KTX1 covers mip_count == 1 branch in sampler selection.
  let src_b = @texture.ktx1_goldens[0].bytes
  let arr : Array[Byte] = []
  for i in 0..<src_b.length() {
    if i == 56 {
      arr.push(1)
    } else if i > 56 && i < 60 {
      arr.push(0)
    } else {
      arr.push(src_b[i])
    }
  }
  let one_mip = @texture.parse_ktx1(Bytes::from_array(arr))
  assert_eq(one_mip.mips.length(), 1)
  mock.set_features(
    @gpu.GpuFeatures::from_bits(@gpu.FEATURE_TEXTURE_COMPRESSION_BC),
  )
  let tex1 = try! @texture.upload_ktx1(dev, one_mip)
  assert_eq(tex1.width, 16)
}
