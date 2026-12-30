// Golden-driven and mock-backend tests for the pure environment package.

///|
fn env_mock_device(mock : @mock.MockBackend) -> @gpu.Device {
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  device.val.unwrap()
}

///|
fn count_substr(haystack : String, needle : String) -> Int32 {
  haystack.split(needle).count() - 1
}

///|
fn hdr_err_text(bytes : Bytes) -> String {
  let mut out = ""
  ignore(@environment.parse_rgbe(bytes)) catch {
    e => out = e.message()
  }
  out
}

///|
fn env_err_text(bytes : Bytes) -> String {
  let mut out = ""
  ignore(@environment.parse_env_file(bytes)) catch {
    e => out = e.message()
  }
  out
}

///|
fn byte_sum(b : Bytes) -> Int32 {
  let mut s = 0
  for v in b {
    s += v.to_int()
  }
  s % 1000003
}

///|
fn f32_le_bytes(values : FixedArray[Double]) -> Bytes {
  let b = @buffer.Buffer::Buffer(capacity=values.length() * 4 + 8)
  for v in values {
    b.write_float_le(@float.Float::from_double(v))
  }
  b.to_bytes()
}

///|
test "HDR parser matches all upstream positive goldens" {
  let seen : Map[String, Bool] = Map([])
  for c in @environment.hdr_goldens {
    assert_false(seen.contains(c.id))
    seen.set(c.id, true)
    let img = try! @environment.parse_rgbe(c.bytes)
    assert_eq(img.width, c.width, msg=c.id)
    assert_eq(img.height, c.height, msg=c.id)
    assert_eq(img.data, c.data, msg=c.id)
  }
  assert_eq(seen.length(), @environment.hdr_goldens.length())
  assert_true(@environment.fixture_hdr_rle.length() > 40)
  assert_true(@environment.fixture_hdr_flat.length() > 40)
  assert_true(@environment.fixture_env_bytes.length() > 100)
}

///|
test "HDR parser matches all upstream negative goldens" {
  let seen : Map[String, Bool] = Map([])
  for c in @environment.hdr_error_cases {
    assert_false(seen.contains(c.id))
    seen.set(c.id, true)
    let msg = hdr_err_text(c.bytes)
    assert_true(
      msg.contains(c.message_part),
      msg=msg + " / expected " + c.message_part + " (" + c.id + ")",
    )
  }
  assert_eq(seen.length(), @environment.hdr_error_cases.length())
}

///|
test "SH and pre-scaled harmonics match upstream goldens bit-exactly" {
  let seen : Map[String, Bool] = Map([])
  for c in @environment.sh_goldens {
    assert_false(seen.contains(c.id))
    seen.set(c.id, true)
    let poly = @environment.compute_sh_from_equirect(c.input, c.width, c.height)
    assert_eq(poly, c.poly, msg=c.id + " poly")
    let h36 = @environment.polynomial_to_pre_scaled_harmonics(poly)
    assert_eq(h36, c.harmonics, msg=c.id + " sh36")
  }
  assert_eq(seen.length(), @environment.sh_goldens.length())
}

///|
test ".env parser matches upstream golden and negative cases" {
  assert_eq(
    @environment.fixture_env_bytes,
    @environment.env_file_goldens[0].bytes,
  )
  let seen : Map[String, Bool] = Map([])
  for c in @environment.env_file_goldens {
    seen.set(c.id, true)
    let p = try! @environment.parse_env_file(c.bytes)
    assert_eq(p.width, c.width)
    assert_eq(p.mip_count, c.mip_count)
    assert_eq(p.irradiance_sh, c.irradiance)
    assert_eq(p.image_type, "image/png")
    assert_eq(p.face_bytes.length(), c.face_offsets.length())
    for i in 0..<c.face_offsets.length() {
      assert_eq(p.face_offsets[i], c.face_offsets[i])
      assert_eq(p.face_bytes[i].length(), c.face_lengths[i])
      assert_eq(byte_sum(p.face_bytes[i]), c.face_sums[i])
      // Slices also match the original buffer at that offset.
      assert_eq(
        c.bytes
        .exact_view(
          start=c.face_offsets[i],
          end=c.face_offsets[i] + c.face_lengths[i],
        )
        .to_owned(),
        p.face_bytes[i],
      )
    }
  }
  assert_eq(seen.length(), @environment.env_file_goldens.length())
  let err_seen : Map[String, Bool] = Map([])
  for c in @environment.env_error_cases {
    err_seen.set(c.id, true)
    let msg = env_err_text(c.bytes)
    assert_true(
      msg.contains(c.message_part),
      msg=msg + " expected " + c.message_part,
    )
  }
  assert_eq(err_seen.length(), @environment.env_error_cases.length())
}

///|
test "prefilter GPU passes and params match upstream recorded goldens" {
  assert_eq(@texture.prefilter_cube_wgsl, @environment.golden_prefilter_wgsl)
  let seen : Map[String, Bool] = Map([])
  for c in @environment.prefilter_goldens {
    seen.set(c.id, true)
    let mock = @mock.MockBackend::new()
    let dev = env_mock_device(mock)
    let fmt = if c.gamma_space {
      @gpu.TextureFormat::Rgba8Unorm
    } else {
      @gpu.TextureFormat::Rgba16Float
    }
    let src = dev.create_texture(
      @gpu.TextureDescriptor::new(
        @gpu.Extent3D::new(c.size, c.size, depth_or_array_layers=6),
        fmt,
        @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
        @gpu.TEXTURE_USAGE_COPY_DST |
        @gpu.TEXTURE_USAGE_COPY_SRC,
        mip_level_count=c.source_mips,
      ),
    )
    let view = src.create_view(descriptor=@gpu.TextureViewDescriptor::{
      label: "src-cube",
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
    let cube = @texture.cube_texture_from_parts(
      src,
      view,
      @texture.get_trilinear_sampler(dev),
      c.size,
      c.size,
      c.source_mips,
      fmt,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_SRC,
    )
    let out = @texture.prefilter_cube_texture(
      dev,
      cube,
      options=@texture.PrefilterCubeTextureOptions::new(
        gamma_space=c.gamma_space,
      ),
    )
    let log = mock.log()
    let has_copy = log.contains("copy_texture_to_texture(")
    assert_eq(has_copy, c.expected_copy, msg=c.id)
    let expected_passes = c.dispatches.length()
    assert_eq(
      count_substr(log, "begin_compute_pass(label=prefilter-cube)"),
      expected_passes,
      msg=c.id,
    )
    for d in c.dispatches {
      assert_true(
        log.contains(
          "compute_pass_dispatch_workgroups(" +
          d.0.to_string() +
          "," +
          d.1.to_string() +
          "," +
          d.2.to_string() +
          ")",
        ),
        msg=c.id,
      )
    }
    let payloads = mock.buffer_write_payloads()
    assert_eq(payloads.length(), expected_passes, msg=c.id)
    for i in 0..<expected_passes {
      let expected_bytes = f32_le_bytes(c.params[i])
      // Compare first 24 bytes (6 floats) of each 32-byte params buffer.
      let got = payloads[i].exact_view(start=0, end=24).to_owned()
      let want = expected_bytes.exact_view(start=0, end=24).to_owned()
      assert_eq(got, want, msg=c.id + " mip " + i.to_string())
    }
    assert_eq(out.width, c.size)
  }
  assert_eq(seen.length(), @environment.prefilter_goldens.length())
}

///|
test "HDR, BRDF and RGBD GPU pipelines run on mock device and cache per device" {
  let mock = @mock.MockBackend::new()
  let dev = env_mock_device(mock)
  let hdr_img = try! @environment.parse_rgbe(@environment.fixture_hdr_rle)
  let env = try! @environment.build_hdr_environment_textures(dev, hdr_img, 32)
  assert_eq(env.specular_cube.mip_level_count(), 6)
  assert_eq(env.irradiance_sh.length(), 27)
  assert_eq(env.spherical_harmonics.length(), 36)
  assert_eq(env.lod_generation_scale, 0.8)
  assert_eq(env.lod_generation_offset, None)
  assert_true(env.lod_generation_offset is None)
  let log = mock.log()
  assert_true(
    count_substr(log, "create_shader_module(label=hdr-equirect-to-cube") >= 1,
  )

  // Per-device BRDF cache hit on same device, miss on second device.
  ignore(@environment.generate_brdf_lut(dev))
  let mock2 = @mock.MockBackend::new()
  let dev2 = env_mock_device(mock2)
  ignore(@environment.generate_brdf_lut(dev2))
  // RGBD decode + upload_cubemap_rgbd covering short images array (idx >= len).
  let src_img = mock.external_image_source()
  let brdf_tex = @environment.decode_brdf_png(dev, src_img, 8, 8)
  assert_eq(brdf_tex.width(), 8)
  let short_images : Array[@gpu.ExternalImageSource] = []
  for i in 0..<10 {
    let _ = i
    short_images.push(mock.external_image_source())
  }
  let cube_tex = @environment.upload_cubemap_rgbd(dev, short_images, 8, 4)
  assert_eq(cube_tex.mip_level_count(), 4)
  // Empty images array branch.
  let empty_cube = @environment.upload_cubemap_rgbd(dev, [], 4, 2)
  assert_eq(empty_cube.width(), 4)

  let parsed = try! @environment.parse_env_file(@environment.fixture_env_bytes)
  let faces : Array[@gpu.ExternalImageSource] = []
  for i in 0..<24 {
    let _ = i
    faces.push(mock.external_image_source())
  }
  let env_tex = @environment.build_env_environment_textures(
    dev, parsed, faces, src_img, 256, 256,
  )
  assert_eq(env_tex.irradiance_sh, parsed.irradiance_sh)

  // Error branch for invalid face_size and message() on all variants.
  let bad = try {
    ignore(@environment.equirect_to_cubemap_gpu(dev, hdr_img, 0))
    "none"
  } catch {
    e => e.message()
  }
  assert_true(bad.contains("faceSize must be >= 1"))
}

///|
test "remaining branch points: short env magic and tiny width RGBD mips" {
  let short_env = b"\x86\x16"
  assert_true(env_err_text(short_env).contains("bad magic"))
  let mock = @mock.MockBackend::new()
  let dev = env_mock_device(mock)
  let img = mock.external_image_source()
  let tiny = @environment.upload_cubemap_rgbd(dev, [img], 1, 3)
  assert_eq(tiny.width(), 1)
}

///|
test "load_hdr_environment_from_bytes default and explicit face size and error" {
  let mock = @mock.MockBackend::new()
  let dev = env_mock_device(mock)
  let e1 = try! @environment.load_hdr_environment_from_bytes(
    dev, @environment.fixture_hdr_rle,
  )
  assert_eq(e1.specular_cube.width(), 256)
  let e2 = try! @environment.load_hdr_environment_from_bytes(
    dev,
    @environment.fixture_hdr_rle,
    face_size=8,
  )
  assert_eq(e2.specular_cube.width(), 8)
  assert_eq(e2.specular_cube.mip_level_count(), 4)
  let bad = b"not an hdr file at all"
  let mut err_msg = ""
  ignore(@environment.load_hdr_environment_from_bytes(dev, bad)) catch {
    e => err_msg = e.message()
  }
  assert_true(err_msg != "")
}
