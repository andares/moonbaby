// Extra S6 glTF loader branches: embedded images, ORM compositing, KTX2
// images/ORM bitmaps, disposal, malformed docs and deferred network races.

///|
extern "js" fn gltf_install_2d(mode : String) -> Unit =
  #|(mode) => {
  #|  const g = globalThis;
  #|  if (!g.__gltfOrig2d) {
  #|    g.__gltfOrig2d = { OffscreenCanvas: g.OffscreenCanvas, ImageData: g.ImageData };
  #|  }
  #|  g.ImageData = function(data, w, h) { this.data = data; this.width = w; this.height = h; };
  #|  g.OffscreenCanvas = function(w, h) {
  #|    if (mode === 'ctor-fail') throw new Error('canvas ctor boom');
  #|    this.width = w; this.height = h;
  #|    this.getContext = () => ({
  #|      drawImage() { if (mode === 'draw-fail') throw new Error('draw boom'); },
  #|      getImageData(x, y, ww, hh) { return { data: new Uint8ClampedArray(ww * hh * 4), width: ww, height: hh }; },
  #|      putImageData() { if (mode === 'put-fail') throw new Error('put boom'); },
  #|    });
  #|  };
  #|}

///|
extern "js" fn gltf_ktx_fail_after(n : Int32, mode : String) -> Unit =
  #|(n, mode) => {
  #|  const mod = globalThis.KTX2DECODER;
  #|  const Orig = mod.KTX2Decoder;
  #|  let count = 0;
  #|  mod.KTX2Decoder = function() {
  #|    const inst = new Orig();
  #|    const od = inst.decode.bind(inst);
  #|    inst.decode = (bytes, caps, opts) => {
  #|      count++;
  #|      if (count <= n) return od(bytes, caps, opts);
  #|      if (mode === 'reject') {
  #|        return { then(onOk, onErr) { onErr(new Error('rgba reject')); return { then() {} }; } };
  #|      }
  #|      const r = {
  #|        width: 2, height: 2, transcodedFormat: 32856, isInGammaSpace: false,
  #|        hasAlpha: true, transcoderName: 'T', errors: null,
  #|        mipmaps: [{ width: 2, height: 2, data: new Uint8Array(16) }],
  #|      };
  #|      if (mode === 'errors') r.errors = 'rgba errors';
  #|      if (mode === 'mips') r.mipmaps = [];
  #|      if (mode === 'data') r.mipmaps = [{ width: 2, height: 2, data: null }];
  #|      return { then(onOk, onErr) { onOk(r); return { then() {} }; } };
  #|    };
  #|    return inst;
  #|  };
  #|}

///|
fn gltf_doc(text : String) -> Bytes {
  @utf8.encode(text)
}

///|
fn gltf_data_uri_buf() -> String {
  // 36 zero bytes as 48 base64 A characters.
  "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
}

///|
fn gltf_orm_doc(
  extra_material : String,
  mr_texture : String,
  occ_texture : String,
  images : String,
  textures : String,
) -> Bytes {
  gltf_doc(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":" +
    mr_texture +
    extra_material +
    "},\"occlusionTexture\":" +
    occ_texture +
    "}]," +
    "\"textures\":" +
    textures +
    ",\"images\":" +
    images +
    "," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}]," +
    "\"bufferViews\":[{\"byteLength\":36}]," +
    "\"buffers\":[{\"byteLength\":36,\"uri\":\"data:application/octet-stream;base64," +
    gltf_data_uri_buf() +
    "\"}]}",
  )
}

///|
fn gltf_orm_basic_doc(extra_material : String) -> Bytes {
  gltf_orm_doc(
    extra_material, "{\"index\":0}", "{\"index\":1}", "[{\"uri\":\"data:image/png;base64,AAAA\",\"mimeType\":\"image/png\"},{\"uri\":\"data:image/png;base64,AAAA\",\"mimeType\":\"image/png\"}]",
    "[{\"source\":0},{\"source\":1}]",
  )
}

///|
fn gltf_ktx2_uri_doc(with_base : Bool) -> Bytes {
  let mr = if with_base {
    "\"metallicRoughnessTexture\":{\"index\":1},"
  } else {
    ""
  }
  let occ = if with_base { ",\"occlusionTexture\":{\"index\":2}" } else { "" }
  let textures = if with_base {
    "[{\"extensions\":{\"KHR_texture_basisu\":{\"source\":0}}},{\"extensions\":{\"KHR_texture_basisu\":{\"source\":1}}},{\"extensions\":{\"KHR_texture_basisu\":{\"source\":2}}}]"
  } else {
    "[{\"extensions\":{\"KHR_texture_basisu\":{\"source\":0}}}]"
  }
  let images = if with_base {
    "[{\"uri\":\"k0.ktx2\",\"mimeType\":\"image/ktx2\"},{\"uri\":\"k1.ktx2\",\"mimeType\":\"image/ktx2\"},{\"uri\":\"k2.ktx2\",\"mimeType\":\"image/ktx2\"}]"
  } else {
    "[{\"uri\":\"k0.ktx2\",\"mimeType\":\"image/ktx2\"}]"
  }
  let text = "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"KHR_texture_basisu\"],\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0}," +
    mr +
    "\"metallicFactor\":0,\"roughnessFactor\":0.5}" +
    occ +
    "}]," +
    "\"textures\":" +
    textures +
    ",\"images\":" +
    images +
    "," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}]," +
    "\"bufferViews\":[{\"byteLength\":36}]," +
    "\"buffers\":[{\"byteLength\":36,\"uri\":\"data:application/octet-stream;base64," +
    gltf_data_uri_buf() +
    "\"}]}"
  gltf_doc(text)
}

///|
fn gltf_ktx_setup(ok : Bool) -> Unit {
  @web.reset_ktx2_decoder_cache()
  ld_install_fake_ktx2mod(false)
  ld_set_decode_reject("")
  ld_set_decode_throw(false)
  ld_set_script_mode("immediate-load")
  if ok {
    ld_set_decode_result(
      2, 2, 32856, "UniversalTranscoder_UASTC_RGBA_UNORM", "", false, false, 1, -1,
      -1, 0,
    )
  }
}

///|
test "gltf embedded images, ORM compositing and cleanup paths" {
  ld_setup()
  defer ld_restore()
  let (engine, _mock) = ld_new_engine(0L)
  let oks : Array[@core.AssetContainer] = []
  let errs : Array[String] = []
  // Embedded PNG image (bytes path).
  gltf_load_bytes(engine, @gltf.fixture_texture_transform, oks, errs)
  assert_eq(oks.length(), 1)
  assert_eq(errs.length(), 0)

  // ORM composite success with fake OffscreenCanvas/ImageData.
  gltf_install_2d("")
  oks.clear()
  gltf_load_bytes(engine, @gltf.fixture_orm_composite, oks, errs)
  assert_eq(oks.length(), 1)
  assert_eq(errs.length(), 0)

  // Bitmap failure on the second image leaves the first uploaded texture to be released.
  gltf_install_2d("")
  ld_fail_bitmap_call(1)
  // Bitmap index depends on prior calls; fail all from the current count onward.
  let before_count = ld_bitmap_count()
  for i in before_count..<(before_count + 8) {
    ld_fail_bitmap_call(i)
  }
  gltf_load_bytes(engine, @gltf.fixture_orm_composite, oks, errs)
  assert_true(errs[errs.length() - 1].contains("bitmap decode failed"))

  // Composite draw failure reaches on_error and closes source bitmaps.
  let _ = ld_restore()
  ld_install()
  gltf_install_2d("draw-fail")
  let (e2, _m2) = ld_new_engine(0L)
  gltf_load_bytes(e2, @gltf.fixture_orm_composite, oks, errs)
  assert_true(errs[errs.length() - 1].contains("draw boom"))

  // Composite upload failure (zero-size bitmap from canvas).
  gltf_install_2d("")
  ld_set_bmp_size(0, 0)
  let (e3, _m3) = ld_new_engine(0L)
  gltf_load_bytes(e3, @gltf.fixture_orm_composite, oks, errs)
  assert_true(errs[errs.length() - 1].contains("width/height"))

  // Occ bitmap failure after MR bitmap succeeds closes MR and releases textures.
  // Composite materials skip direct MR/occ uploads, so MR is bitmap 0 and
  // occlusion is bitmap 1 in this fixture.
  let (eocc, _mocc) = ld_new_engine(0L)
  gltf_install_2d("")
  ld_set_bmp_size(2, 2)
  let bstart = ld_bitmap_count()
  ld_fail_bitmap_call(bstart + 1)
  gltf_load_bytes(eocc, @gltf.fixture_orm_composite, oks, errs)
  assert_true(errs[errs.length() - 1].contains("bitmap decode failed"))

  // Build failure after composites/textures loaded releases both maps.
  let (e4, _m4) = ld_new_engine(0L)
  gltf_install_2d("")
  ld_set_bmp_size(2, 2)
  gltf_load_bytes(
    e4,
    gltf_orm_basic_doc(",\"baseColorFactor\":[1,2]"),
    oks,
    errs,
  )
  assert_true(errs[errs.length() - 1].contains("4 components"))

  // collect_orm failure after textures loaded releases them.
  let (e5, _m5) = ld_new_engine(0L)
  gltf_install_2d("")
  let orm_bad_occ = gltf_orm_doc(
    "", "{\"index\":0}", "5", "[{\"uri\":\"data:image/png;base64,AAAA\",\"mimeType\":\"image/png\"},{\"uri\":\"data:image/png;base64,AAAA\",\"mimeType\":\"image/png\"}]",
    "[{\"source\":0},{\"source\":1}]",
  )
  gltf_load_bytes(e5, orm_bad_occ, oks, errs)
  assert_true(errs[errs.length() - 1].contains("textureInfo must be an object"))

  // collect_image_requests failure (bad baseColorTexture object).
  let (e6, _m6) = ld_new_engine(0L)
  let bad_img_slot = gltf_doc(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":5}}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}],\"buffers\":[{\"byteLength\":36,\"uri\":\"data:application/octet-stream;base64," +
    gltf_data_uri_buf() +
    "\"}]}",
  )
  gltf_load_bytes(e6, bad_img_slot, oks, errs)
  assert_true(errs[errs.length() - 1].contains("textureInfo must be an object"))

  // Baseless relative image URI.
  let (e7, _m7) = ld_new_engine(0L)
  let baseless_img = gltf_doc(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0}}}],\"textures\":[{\"source\":0}],\"images\":[{\"uri\":\"pic.png\"}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}],\"buffers\":[{\"byteLength\":36,\"uri\":\"data:application/octet-stream;base64," +
    gltf_data_uri_buf() +
    "\"}]}",
  )
  gltf_load_bytes(e7, baseless_img, oks, errs)
  assert_true(errs[errs.length() - 1].contains("baseless"))

  // Embedded bitmap decode failure (bytes path on_err).
  let (e8, _m8) = ld_new_engine(0L)
  gltf_install_2d("")
  ld_set_bmp_size(8, 8)
  let cnt = ld_bitmap_count()
  ld_fail_bitmap_call(cnt)
  gltf_load_bytes(e8, @gltf.fixture_texture_transform, oks, errs)
  assert_true(errs[errs.length() - 1].contains("bitmap decode failed"))

  // Document/buffer resolution error paths.
  let (e9, _m9) = ld_new_engine(0L)
  let ext_arr_bad = gltf_doc("{\"asset\":{\"version\":\"2.0\"},\"buffers\":5}")
  gltf_load_bytes(e9, ext_arr_bad, oks, errs)
  assert_true(errs[errs.length() - 1].contains("expected array for buffers"))
  let bad_data_uri = gltf_doc(
    "{\"asset\":{\"version\":\"2.0\"},\"buffers\":[{\"uri\":\"data:;base64,@@@\"}]}",
  )
  gltf_load_bytes(e9, bad_data_uri, oks, errs)
  assert_true(errs[errs.length() - 1].contains("invalid base64"))
}

///|
test "gltf KTX2 images and ORM KTX2 bitmaps with fake decoder" {
  ld_setup()
  defer ld_restore()
  let (engine, _mock) = ld_new_engine(0L)
  let oks : Array[@core.AssetContainer] = []
  let errs : Array[String] = []
  gltf_install_2d("")
  ld_set_bmp_size(2, 2)
  ld_set_script_mode("immediate-load")

  // Baseline KTX2 image bytes success (basisu GLB).
  gltf_ktx_setup(true)
  gltf_load_bytes(engine, @gltf.fixture_basisu, oks, errs)
  assert_eq(oks.length(), 1)
  assert_eq(errs.length(), 0)

  // KTX2 image URI success (one image).
  gltf_ktx_setup(true)
  ld_set_route(
    "https://local/dir/model.gltf",
    200,
    gltf_ktx2_uri_doc(false),
    "model/gltf+json",
    "",
    -1,
    -1,
  )
  ld_set_route(
    "https://local/dir/k0.ktx2", 200, b"ktx2", "application/octet-stream", "", -1,
    -1,
  )
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/dir/model.gltf"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 2)
  assert_eq(errs.length(), 0)

  // KTX2 image URI 404 and network error.
  ld_set_route("https://local/dir/k0.ktx2", 404, b"", "", "", -1, -1)
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/dir/model.gltf"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[errs.length() - 1].contains("KTX2 fetch failed"))
  ld_set_route("https://local/dir/k0.ktx2", 0, b"", "", "net fail", -1, -1)
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/dir/model.gltf"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[errs.length() - 1].contains("net fail"))

  // Baseless KTX2 URI image (Bytes source).
  gltf_load_bytes(engine, gltf_ktx2_uri_doc(false), oks, errs)
  assert_true(errs[errs.length() - 1].contains("baseless"))

  // ORM KTX2 fixture success (bytes KTX2 bitmaps -> RGBA bitmap -> composite).
  @web.reset_ktx2_decoder_cache()
  ld_install_fake_ktx2mod(false)
  ld_set_decode_result(
    2, 2, 32856, "UniversalTranscoder_UASTC_RGBA_UNORM", "", false, false, 1, -1,
    -1, 0,
  )
  gltf_load_bytes(engine, @gltf.fixture_orm_composite_ktx2, oks, errs)
  assert_eq(oks.length(), 3)
  assert_eq(errs.length(), 3)

  // ORM KTX2 URI success via URL source.
  ld_set_route(
    "https://local/dir/orm.gltf",
    200,
    gltf_ktx2_uri_doc(true),
    "model/gltf+json",
    "",
    -1,
    -1,
  )
  ld_set_route(
    "https://local/dir/k0.ktx2", 200, b"ktx2", "application/octet-stream", "", -1,
    -1,
  )
  ld_set_route(
    "https://local/dir/k1.ktx2", 200, b"ktx2", "application/octet-stream", "", -1,
    -1,
  )
  ld_set_route(
    "https://local/dir/k2.ktx2", 200, b"ktx2", "application/octet-stream", "", -1,
    -1,
  )
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/dir/orm.gltf"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  if errs.length() > 3 {
    abort("orm uri err: " + errs[errs.length() - 1])
  }
  assert_eq(oks.length(), 4)
  assert_eq(errs.length(), 3)

  // ORM KTX2 decode errors: errors array, empty mips, null mip data, reject, throw, bitmap failure.
  @web.reset_ktx2_decoder_cache()
  ld_install_fake_ktx2mod(false)
  ld_set_decode_result(
    2, 2, 32856, "T", "bad errors", false, false, 1, -1, -1, 0,
  )
  let b1 = errs.length()
  gltf_load_bytes(engine, @gltf.fixture_orm_composite_ktx2, oks, errs)
  assert_true(
    errs.length() > b1 && errs[errs.length() - 1].contains("bad errors"),
  )

  @web.reset_ktx2_decoder_cache()
  ld_install_fake_ktx2mod(false)
  ld_set_decode_result(2, 2, 32856, "T", "", true, true, 1, -1, -1, 0)
  let b2 = errs.length()
  gltf_load_bytes(engine, @gltf.fixture_orm_composite_ktx2, oks, errs)
  assert_true(errs.length() > b2 && errs[errs.length() - 1].contains("mipmaps"))

  // RGBA bitmap decode validation branches happen after the two texture-list
  // decodes, so fail only from the third decode onwards.
  let rgba_modes = ["errors", "mips", "data", "reject"]
  for mode in rgba_modes {
    @web.reset_ktx2_decoder_cache()
    ld_install_fake_ktx2mod(false)
    gltf_ktx_fail_after(2, mode)
    let bm = errs.length()
    gltf_load_bytes(engine, @gltf.fixture_orm_composite_ktx2, oks, errs)
    assert_true(errs.length() > bm)
  }

  @web.reset_ktx2_decoder_cache()
  ld_install_fake_ktx2mod(false)
  ld_set_decode_result(2, 2, 32856, "T", "", false, false, 1, -1, -1, 0)
  ld_set_decode_throw(true)
  let b5 = errs.length()
  gltf_load_bytes(engine, @gltf.fixture_orm_composite_ktx2, oks, errs)
  assert_true(
    errs.length() > b5 && errs[errs.length() - 1].contains("decode sync boom"),
  )

  gltf_install_2d("put-fail")
  @web.reset_ktx2_decoder_cache()
  ld_install_fake_ktx2mod(false)
  ld_set_decode_reject("")
  ld_set_decode_throw(false)
  ld_set_decode_result(2, 2, 32856, "T", "", false, false, 1, -1, -1, 0)
  let b6 = errs.length()
  gltf_load_bytes(engine, @gltf.fixture_orm_composite_ktx2, oks, errs)
  assert_true(
    errs.length() > b6 && errs[errs.length() - 1].contains("put boom"),
  )
}

///|
test "gltf disposal during image loads and external buffer races" {
  ld_setup()
  defer ld_restore()
  let oks : Array[@core.AssetContainer] = []
  let errs : Array[String] = []

  // Disposal while an image bitmap is pending (ordinary texture path).
  let (engine, _mock) = ld_new_engine(0L)
  ld_route_png("https://local/ext/external.png")
  ld_set_route(
    "https://local/ext/model.gltf", 200, @gltf.fixture_external_gltf, "model/gltf+json",
    "", -1, -1,
  )
  ld_set_route(
    "https://local/ext/external0.bin", 200, @gltf.fixture_external0_bin, "application/octet-stream",
    "", -1, -1,
  )
  ld_set_route(
    "https://local/ext/external1.bin", 200, @gltf.fixture_external1_bin, "application/octet-stream",
    "", -1, -1,
  )
  ld_set_bmp_deferred(true)
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/ext/model.gltf"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(ld_pending_bitmap_count(), 1)
  @core.dispose_engine(engine)
  ld_resolve_bitmap(0)
  let _ = errs

  // Disposal while the composited ORM output bitmap is pending. Composite
  // materials decode MR bitmap, occlusion bitmap, then the composite bitmap.
  let (e2, _m2) = ld_new_engine(0L)
  gltf_install_2d("")
  ld_set_bmp_deferred(true)
  ld_set_bmp_size(2, 2)
  gltf_load_bytes(e2, @gltf.fixture_orm_composite, oks, errs)
  assert_eq(ld_pending_bitmap_count(), 1)
  ld_resolve_bitmap(0) // MR bitmap -> occlusion bitmap requested
  assert_eq(ld_pending_bitmap_count(), 1)
  ld_resolve_bitmap(0) // occlusion bitmap -> composited bitmap requested
  assert_eq(ld_pending_bitmap_count(), 1)
  @core.dispose_engine(e2)
  let before_disp = errs.length()
  ld_resolve_bitmap(0) // composited bitmap arrives after engine disposal
  assert_true(errs.length() > before_disp)
  assert_true(errs[errs.length() - 1].contains("disposed"))
  assert_eq(ld_pending_bitmap_count(), 0)

  // External buffer deferred race: one fails, the other arrives late.
  ld_setup()
  ld_set_bmp_deferred(false)
  let (e3, _m3) = ld_new_engine(0L)
  ld_set_fetch_deferred(true)
  ld_set_route(
    "https://local/ext/model.gltf", 200, @gltf.fixture_external_gltf, "model/gltf+json",
    "", -1, -1,
  )
  ld_set_route("https://local/ext/external0.bin", 404, b"", "", "", -1, -1)
  ld_set_route(
    "https://local/ext/external1.bin", 200, @gltf.fixture_external1_bin, "application/octet-stream",
    "", -1, -1,
  )
  @web.load_gltf(
    e3,
    @web.GltfSource::Url("https://local/ext/model.gltf"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  // Flush model fetch, then both deferred buffer fetches.
  ld_flush_fetch_index(0)
  let before_errs = errs.length()
  ld_flush_fetch_index(0)
  ld_flush_fetch_index(0)
  assert_true(errs.length() == before_errs + 1)
  assert_true(errs[errs.length() - 1].contains("404"))

  // Resolve error after external fetch (invalid data URI alongside external).
  let (e4, _m4) = ld_new_engine(0L)
  ld_set_fetch_deferred(false)
  let bad_after_fetch = gltf_doc(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"buffers\":[{\"byteLength\":36,\"uri\":\"data:application/octet-stream;base64," +
    gltf_data_uri_buf() +
    "\"},{\"byteLength\":4,\"uri\":\"data:;base64,@@@\"}]}",
  )
  ld_set_route(
    "https://local/dir/m.gltf", 200, bad_after_fetch, "model/gltf+json", "", -1,
    -1,
  )
  // Only external URI triggers fetch; ensure an external buffer exists too.
  let with_ext = gltf_doc(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"buffers\":[{\"byteLength\":36,\"uri\":\"a.bin\"},{\"byteLength\":4,\"uri\":\"data:;base64,@@@\"}]}",
  )
  ld_set_route(
    "https://local/dir/m.gltf", 200, with_ext, "model/gltf+json", "", -1, -1,
  )
  ld_set_route(
    "https://local/dir/a.bin",
    200,
    Bytes::make(36, b'\x00'),
    "application/octet-stream",
    "",
    -1,
    -1,
  )
  let before2 = errs.length()
  @web.load_gltf(
    e4,
    @web.GltfSource::Url("https://local/dir/m.gltf"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs.length() == before2 + 1)
  assert_true(errs[errs.length() - 1].contains("invalid base64"))

  // Network error on image fetch (bitmap source on_err).
  let (e5, _m5) = ld_new_engine(0L)
  gltf_install_2d("")
  ld_set_bmp_deferred(false)
  ld_set_route(
    "https://local/ext/model.gltf", 200, @gltf.fixture_external_gltf, "model/gltf+json",
    "", -1, -1,
  )
  ld_set_route(
    "https://local/ext/external0.bin", 200, @gltf.fixture_external0_bin, "application/octet-stream",
    "", -1, -1,
  )
  ld_set_route(
    "https://local/ext/external1.bin", 200, @gltf.fixture_external1_bin, "application/octet-stream",
    "", -1, -1,
  )
  ld_set_route(
    "https://local/ext/external.png", 0, b"", "", "img net down", -1, -1,
  )
  @web.load_gltf(
    e5,
    @web.GltfSource::Url("https://local/ext/model.gltf"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[errs.length() - 1].contains("img net down"))
}
