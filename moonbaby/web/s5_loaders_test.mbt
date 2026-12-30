// Behavioural tests for S5 URL texture / KTX1 / KTX2 / cube / skybox / HDR /
// `.env` loaders in `web`, driven against `MockBackend` with controllable
// synchronous-thenable network and ImageBitmap fakes.

///|
fn ld_setup() -> Unit {
  ld_install()
  ld_clear_routes()
  ld_set_fetch_deferred(false)
  ld_set_bmp_deferred(false)
  ld_set_bmp_size(8, 8)
  ld_set_script_mode("manual")
  ld_set_decode_reject("")
  ld_set_decode_throw(false)
  @web.reset_ktx2_decoder_cache()
}

///|
fn ld_new_engine(features : Int64) -> (@core.EngineContext, @mock.MockBackend) {
  let mock = @mock.MockBackend::new()
  mock.set_features(@gpu.GpuFeatures::from_bits(features))
  mock.set_pop_error_scope(@mock.MockOutcome::Ok)
  let e_ref : Ref[@core.EngineContext?] = { val: None, }
  let err_ref : Ref[String] = { val: "", }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { e_ref.val = Some(e) },
    on_error=fn(err) { err_ref.val = @core.decode_error(err) },
  )
  match e_ref.val {
    Some(e) => (e, mock)
    None => abort("mock engine create failed: " + err_ref.val)
  }
}

///|
fn ld_scene_on(engine : @core.EngineContext) -> @core.SceneContext {
  let scene = @core.create_scene_context(engine.surfaces[0])
  let cam = @core.create_arc_rotate_camera(0.0, 1.0, 4.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(cam))
  scene
}

///|
fn ld_register_ok(scene : @core.SceneContext) -> Unit {
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    abort("register_scene failed: " + @core.decode_error(err))
  })
}

///|
fn ld_route_png(url : String) -> Unit {
  ld_set_route(url, 200, b"png-bytes", "image/png", "", -1, -1)
}

///|
fn ld_cube_routes(base : String, ext : String) -> Unit {
  for s in ["_px", "_nx", "_py", "_ny", "_pz", "_nz"] {
    ld_route_png(base + s + ext)
  }
}

///|
fn ld_cube_route_status(base : String, ext : String, status : Int32) -> Unit {
  for s in ["_px", "_nx", "_py", "_ny", "_pz", "_nz"] {
    ld_set_route(base + s + ext, status, b"png", "image/png", "", -1, -1)
  }
}

///|
fn contains_bytes(hay : Bytes, needle : Array[Int32]) -> Bool {
  if needle.length() == 0 || hay.length() < needle.length() {
    return false
  }
  for i in 0..<(hay.length() - needle.length() + 1) {
    let mut ok = true
    for j in 0..<needle.length() {
      if hay[i + j].to_int() != needle[j] {
        ok = false
      }
    }
    if ok {
      return true
    }
  }
  false
}

// ── loadTexture2D ───────────────────────────────────────────────────────────

///|
test "load_texture_2d caches by URL+options, shares pending, evicts on failure" {
  ld_setup()
  defer ld_restore()
  let (engine, mock) = ld_new_engine(0L)
  ld_route_png("https://local/a.png")
  let oks : Array[@texture.Texture2D] = []
  let errs : Array[String] = []

  let (dead_e, _) = ld_new_engine(0L)
  @core.dispose_engine(dead_e)
  @web.load_texture_2d(
    dead_e,
    "https://local/a.png",
    on_done=fn(_) { abort("unexpected ok on disposed engine") },
    on_error=fn(err) { errs.push(@core.decode_error(err)) },
  )
  assert_eq(errs.length(), 1)
  assert_true(errs[0].contains("disposed"))
  errs.clear()
  assert_eq(ld_fetch_count(), 0)

  ld_set_fetch_deferred(true)
  @web.load_texture_2d(
    engine,
    "https://local/a.png",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  @web.load_texture_2d(
    engine,
    "https://local/a.png",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(ld_fetch_count(), 1)
  assert_eq(ld_pending_fetch_count(), 1)
  ld_flush_all_fetch()
  assert_eq(oks.length(), 2)
  assert_eq(ld_bitmap_close_count(0), 1)
  assert_eq(ld_bmp_pm(0), "none")
  assert_eq(ld_bmp_cs(0), "none")

  ld_set_fetch_deferred(false)
  @web.load_texture_2d(
    engine,
    "https://local/a.png",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(ld_fetch_count(), 1)
  assert_eq(oks.length(), 3)

  let opts = @texture.Texture2DOptions::new(
    mip_maps=false,
    address_mode_u=@gpu.AddressMode::ClampToEdge,
    address_mode_v=@gpu.AddressMode::MirrorRepeat,
    min_filter=@gpu.FilterMode::Nearest,
    mag_filter=@gpu.FilterMode::Nearest,
    invert_y=false,
    srgb=true,
    premultiply_alpha=true,
  )
  @web.load_texture_2d(
    engine,
    "https://local/a.png",
    options=opts,
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(ld_fetch_count(), 2)
  assert_eq(oks.length(), 4)
  assert_eq(ld_bmp_pm(1), "premultiply")

  ld_set_route(
    "https://local/missing.png", 404, b"<html>nf</html>", "text/html", "", -1, -1,
  )
  let before_bitmaps = ld_bitmap_count()
  ld_fail_bitmap_call(before_bitmaps)
  @web.load_texture_2d(
    engine,
    "https://local/missing.png",
    on_done=fn(_) { abort("404 decode should fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 1)
  assert_true(errs[0].contains("bitmap decode failed"))
  assert_eq(ld_bitmap_close_count(before_bitmaps), 0)
  ld_route_png("https://local/missing.png")
  @web.load_texture_2d(
    engine,
    "https://local/missing.png",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 5)
  assert_eq(errs.length(), 1)

  ld_set_route("https://local/neterr.png", 0, b"", "", "socket closed", -1, -1)
  @web.load_texture_2d(
    engine,
    "https://local/neterr.png",
    on_done=fn(_) { abort("neterr should fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 2)
  assert_true(errs[1].contains("socket closed"))

  ld_route_png("https://local/gpufail.png")
  mock.set_pop_error_scope(@mock.MockOutcome::Missing)
  @web.load_texture_2d(
    engine,
    "https://local/gpufail.png",
    on_done=fn(_) { abort("gpu validation should fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 3)
  mock.set_pop_error_scope(@mock.MockOutcome::Ok)

  ld_route_png("https://local/ready-before-dispose.png")
  let mut ready_count = 0
  @web.load_texture_2d(
    engine,
    "https://local/ready-before-dispose.png",
    on_done=fn(_) { ready_count += 1 },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(ready_count, 1)
  ld_set_fetch_deferred(true)
  ld_route_png("https://local/pending-at-dispose.png")
  let mut late_err : String = ""
  @web.load_texture_2d(
    engine,
    "https://local/pending-at-dispose.png",
    on_done=fn(_) { abort("late upload after dispose should error") },
    on_error=fn(e) { late_err = @core.decode_error(e) },
  )
  assert_eq(ld_pending_fetch_count(), 1)
  @core.dispose_engine(engine)
  ld_flush_all_fetch()
  assert_true(late_err.contains("disposed during texture load"))
  ld_set_fetch_deferred(false)

  let (e2, _) = ld_new_engine(0L)
  let mut e2_ok = 0
  @web.load_texture_2d(
    e2,
    "https://local/a.png",
    on_done=fn(_) { e2_ok += 1 },
    on_error=fn(_) { abort("e2 failed") },
  )
  assert_eq(e2_ok, 1)
  @core.dispose_engine(e2)
}

// ── KTX1 ───────────────────────────────────────────────────────────────────

///|
test "load_ktx_texture_2d compressed path, options, suffix failure fallback and feature race" {
  ld_setup()
  defer ld_restore()
  let (engine, mock) = ld_new_engine(@gpu.FEATURE_TEXTURE_COMPRESSION_BC)
  let opts = @texture.Texture2DOptions::new(min_filter=@gpu.FilterMode::Linear)
  let oks : Array[@texture.Texture2D] = []
  let errs : Array[String] = []
  let ktx_bytes = @environment.fixture_ktx1_bc1

  ld_set_route(
    "/tex/t-bc.ktx", 200, ktx_bytes, "application/octet-stream", "", -1, -1,
  )
  @web.load_ktx_texture_2d(
    engine,
    "/tex/t.png",
    ["-astc.ktx", "-plain.png", "-bc.ktx"],
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 1)
  assert_eq(ld_fetch_count(), 1)
  assert_eq(ld_fetch_url(0), "/tex/t-bc.ktx")
  let parsed_ktx = try! @texture.parse_ktx1(ktx_bytes)
  assert_eq(oks[0].width, parsed_ktx.width)

  ld_set_route("/tex/q-bc.ktx", 200, ktx_bytes, "", "", -1, -1)
  @web.load_ktx_texture_2d(
    engine,
    "/tex/q.png",
    ["-bc.ktx"],
    options=opts,
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 2)
  assert_eq(ld_fetch_url(1), "/tex/q-bc.ktx")

  ld_set_route("/tex/b-bc.ktx", 404, b"nf", "", "", -1, -1)
  ld_route_png("/tex/b.png")
  @web.load_ktx_texture_2d(
    engine,
    "/tex/b.png",
    ["-bc.ktx"],
    options=opts,
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 3)

  ld_set_route("/tex/n-bc.ktx", 0, b"", "", "timeout", -1, -1)
  ld_route_png("/tex/n.png")
  @web.load_ktx_texture_2d(
    engine,
    "/tex/n.png",
    ["-bc.ktx"],
    options=opts,
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 4)

  ld_set_route("/tex/p-bc.ktx", 200, b"not ktx", "", "", -1, -1)
  ld_route_png("/tex/p.png")
  @web.load_ktx_texture_2d(
    engine,
    "/tex/p.png",
    ["-bc.ktx"],
    options=opts,
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 5)
  assert_true(ld_warn_count() >= 3)

  ld_set_fetch_deferred(true)
  ld_set_route("/tex/r-bc.ktx", 200, ktx_bytes, "", "", -1, -1)
  ld_route_png("/tex/r.png")
  @web.load_ktx_texture_2d(
    engine,
    "/tex/r.png",
    ["-bc.ktx"],
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  mock.set_features(@gpu.GpuFeatures::empty())
  ld_flush_all_fetch()
  ld_set_fetch_deferred(false)
  assert_eq(oks.length(), 6)
  assert_eq(errs.length(), 0)
  assert_eq(ld_fetch_url(ld_fetch_count() - 1), "/tex/r.png")

  ld_route_png("/tex/none.png")
  @web.load_ktx_texture_2d(
    engine,
    "/tex/none.png",
    ["-etc2.ktx"],
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 7)
  @core.dispose_engine(engine)
}

// ── KTX2 + decoder loader ──────────────────────────────────────────────────

///|
test "KTX2 decoder lazy load, failure cache reset, concurrent waiters and URL overrides" {
  ld_setup()
  defer ld_restore()
  let (engine, _) = ld_new_engine(0L)
  ld_route_png("/ktx2/c.ktx2")

  let wm : Map[String, Map[String, String]] = Map([])
  wm.set(
    "MSCTranscoder",
    Map([
      ("WasmModuleURL", "/assets/ktx2/msc.wasm"),
      ("JSModuleURL", "/assets/ktx2/msc.js"),
    ]),
  )
  wm.set("Transcoder", Map([("WasmBaseUrl", "/assets/ktx2")]))
  wm.set("MissingTranscoder", Map([("Foo", "bar")]))
  @web.set_ktx2_decoder_url("/local/ktx2/babylon.ktx2Decoder.js", wasm_urls=wm)
  ld_set_script_mode("manual")

  ld_set_script_mode("error")
  let errs : Array[String] = []
  @web.load_ktx2_texture_2d(
    engine,
    "/ktx2/c.ktx2",
    on_done=fn(_) { abort("script error must fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 1)
  assert_true(
    errs[0].contains("KTX2: failed to load /local/ktx2/babylon.ktx2Decoder.js"),
  )

  @web.reset_ktx2_decoder_cache()
  ld_set_script_mode("manual")
  @web.load_ktx2_texture_2d(
    engine,
    "/ktx2/c.ktx2",
    on_done=fn(_) { abort("missing global must fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  let scripts_before = ld_script_count()
  assert_true(scripts_before >= 1)
  ld_script_fire(scripts_before - 1, true)
  assert_eq(errs.length(), 2)
  assert_true(errs[1].contains("decoder global KTX2DECODER not found"))

  @web.reset_ktx2_decoder_cache()
  let script_count_before = ld_script_count()
  let oks : Array[@texture.Texture2D] = []
  ld_set_decode_result(
    4, 4, 32856, "UniversalTranscoder_UASTC_RGBA_UNORM", "", false, false, 1, -1,
    -1, 0,
  )
  @web.load_ktx2_texture_2d(
    engine,
    "/ktx2/c.ktx2",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  @web.load_ktx2_texture_2d(
    engine,
    "/ktx2/c.ktx2",
    srgb=true,
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(ld_script_count(), script_count_before + 1)
  assert_eq(
    ld_script_src(script_count_before),
    "/local/ktx2/babylon.ktx2Decoder.js",
  )
  ld_install_fake_ktx2mod(false)
  ld_script_fire(script_count_before, true)
  assert_eq(oks.length(), 2)
  assert_eq(errs.length(), 2)
  assert_eq(ld_script_count(), script_count_before + 1)

  assert_eq(ld_ktx2_mod_prop("MSCTranscoder", "UseFromWorkerThread"), "false")
  assert_eq(
    ld_ktx2_mod_prop("WASMMemoryManager", "LoadBinariesFromCurrentThread"),
    "true",
  )
  assert_eq(
    ld_ktx2_mod_prop("MSCTranscoder", "WasmModuleURL"),
    "/assets/ktx2/msc.wasm",
  )
  assert_eq(ld_ktx2_mod_prop("Transcoder", "WasmBaseUrl"), "/assets/ktx2")
  assert_true(ld_ktx2_load_wasm_retry_flag())

  @web.load_ktx2_texture_2d(
    engine,
    "/ktx2/c.ktx2",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 3)
  assert_eq(ld_script_count(), script_count_before + 1)
  @core.dispose_engine(engine)
}

///|
test "KTX2 decoder ctor throw, decode error paths, RGBA/BC/R8 uploads and caps" {
  ld_setup()
  defer ld_restore()
  let (engine_bc, _) = ld_new_engine(
    @gpu.FEATURE_TEXTURE_COMPRESSION_BC | @gpu.FEATURE_TEXTURE_COMPRESSION_ETC2,
  )
  let (engine_plain, _) = ld_new_engine(0L)
  ld_route_png("/k/a.ktx2")

  ld_install_fake_ktx2mod(true)
  let errs : Array[String] = []
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("ctor throw must fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 1)
  assert_true(errs[0].contains("ctor boom"))

  @web.set_ktx2_decoder_url("/other.js")
  ld_install_fake_ktx2mod(false)
  let oks : Array[@texture.Texture2D] = []

  ld_set_decode_result(
    8, 8, 33776, "UniversalTranscoder_UASTC_BC7", "", true, false, 2, -1, -1, 0,
  )
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 1)
  assert_eq(oks.length(), 1)
  assert_eq(oks[0].texture.format(), @gpu.TextureFormat::Bc1RgbaUnorm)
  assert_eq(
    @web.last_ktx2_transcoder_info(),
    ("UniversalTranscoder_UASTC_BC7", 33776),
  )
  assert_true(ld_decode_call_caps(0, "bptc"))
  assert_true(ld_decode_call_caps(0, "s3tc"))
  assert_true(ld_decode_call_caps(0, "etc2"))
  assert_true(ld_decode_call_caps(0, "etc1"))
  assert_false(ld_decode_call_caps(0, "astc"))
  assert_false(ld_decode_call_caps(0, "pvrtc"))

  ld_set_decode_result(
    4, 4, 32856, "UniversalTranscoder_UASTC_RGBA_UNORM", "", true, false, 2, -1,
    -1, 0,
  )
  @web.load_ktx2_texture_2d(
    engine_plain,
    "/k/a.ktx2",
    srgb=true,
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 2)
  assert_eq(oks[1].texture.format(), @gpu.TextureFormat::Rgba8UnormSrgb)
  assert_eq(oks[1].invert_y, Some(true))
  assert_false(ld_decode_call_caps(1, "bptc"))

  ld_set_decode_result(
    4, 4, 32856, "UniversalTranscoder_UASTC_RGBA_UNORM", "", true, false, 2, -1,
    -1, 0,
  )
  @web.load_ktx2_texture_2d_force_rgba(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 3)
  assert_eq(oks[2].texture.format(), @gpu.TextureFormat::Rgba8Unorm)
  assert_eq(
    @web.last_ktx2_transcoder_info(),
    ("UniversalTranscoder_UASTC_RGBA_UNORM", 32856),
  )
  assert_true(ld_decode_call_force_rgba(2))

  ld_set_decode_result(
    4, 4, 33321, "UniversalTranscoder_UASTC_R8_UNORM", "", true, false, 1, -1, -1,
    0,
  )
  @web.load_ktx2_texture_2d_force_rgba(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  ld_set_decode_result(
    4, 4, 33323, "UniversalTranscoder_UASTC_RG8_UNORM", "", true, false, 1, -1, -1,
    0,
  )
  @web.load_ktx2_texture_2d_force_rgba(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 5)
  assert_eq(oks[3].texture.format(), @gpu.TextureFormat::R8Unorm)
  assert_eq(oks[4].texture.format(), @gpu.TextureFormat::Rg8Unorm)

  // Explicit caps override beats device_ktx2_caps (override astc=false on ASTC-enabled device):
  let (engine_astc, _) = ld_new_engine(
    @gpu.FEATURE_TEXTURE_COMPRESSION_BC | @gpu.FEATURE_TEXTURE_COMPRESSION_ASTC,
  )
  ld_set_decode_result(
    8, 8, 36492, "UniversalTranscoder_UASTC_BC7", "", true, false, 2, -1, -1, 0,
  )
  let cap_call_idx = ld_decode_call_count()
  @web.load_ktx2_texture_2d_with_caps(
    engine_astc,
    "/k/a.ktx2",
    {
      astc: false,
      bptc: true,
      s3tc: true,
      pvrtc: false,
      etc2: false,
      etc1: false,
    },
    on_done=fn(t) { oks.push(t) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 6)
  assert_eq(oks[5].texture.format(), @gpu.TextureFormat::Bc7RgbaUnorm)
  assert_false(ld_decode_call_force_rgba(cap_call_idx))
  assert_false(ld_decode_call_caps(cap_call_idx, "astc"))
  assert_true(ld_decode_call_caps(cap_call_idx, "bptc"))
  @core.dispose_engine(engine_astc)

  ld_set_route("/k/404.ktx2", 404, b"nf", "text/plain", "", -1, -1)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/404.ktx2",
    on_done=fn(_) { abort("404 must fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[1].contains("KTX2 fetch failed: 404 for /k/404.ktx2"))
  ld_set_route("/k/net.ktx2", 0, b"", "", "conn reset", -1, -1)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/net.ktx2",
    on_done=fn(_) { abort("net must fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[2].contains("conn reset"))

  ld_set_decode_result(
    4, 4, 32856, "t", "UASTC transcode error", false, false, 1, -1, -1, 0,
  )
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("e1035") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[3].contains("KTX2: UASTC transcode error"))

  ld_set_decode_result(4, 4, 32856, "t", "", true, true, 0, -1, -1, 0)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("e1036a") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[4].contains("decoder produced no mipmaps"))
  ld_set_decode_result(4, 4, 32856, "t", "", true, false, 0, -1, -1, 0)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("e1036b") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[5].contains("decoder produced no mipmaps"))

  ld_set_decode_result(4, 4, 32856, "t", "", true, false, 2, 0, -1, 0)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("e1037") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[6].contains("decoder produced an empty mip 0"))

  ld_set_decode_result(4, 4, 32856, "t", "", true, false, 1, -1, 3, 0)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("bad bytes") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(
    errs[7].contains("KTX2: uncompressed mip 0 has 3 bytes, expected 64"),
  )

  ld_set_decode_result(4, 4, 424242, "t", "", true, false, 1, -1, -1, 0)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("bad fmt") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[8].contains("unsupported transcoded format 0x"))

  ld_set_decode_result(4, 4, 33776, "t", "", true, false, 1, -1, -1, 0)
  @web.load_ktx2_texture_2d(
    engine_plain,
    "/k/a.ktx2",
    on_done=fn(_) { abort("no bc feature") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(
    errs[9].contains("device does not support texture-compression-bc"),
  )

  // Observable Lite codes must survive upload-error mapping, not collapse
  // into a generic GPU validation error.
  let upload_codes : Array[Int32] = []
  let record_code = fn(e : @core.MoonbabyError) {
    match e {
      @core.MoonbabyError::LiteError(code, _) => upload_codes.push(code)
      _ => upload_codes.push(-1)
    }
  }
  ld_set_decode_result(4, 4, 32856, "t", "", true, false, 2, -1, -1, 0)
  ld_set_decode_mip_bytes(1, 3) // valid level 0, short level 1
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("1039") },
    on_error=record_code,
  )
  ld_set_decode_result(4, 4, 33321, "t", "", true, false, 1, -1, 3, 0)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("1039 R8") },
    on_error=record_code,
  )
  ld_set_decode_result(4, 4, 33323, "t", "", true, false, 1, -1, 3, 0)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("1039 RG8") },
    on_error=record_code,
  )
  ld_set_decode_result(4, 4, 36492, "t", "", true, false, 1, -1, 15, 0)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("compressed short") },
    on_error=record_code,
  )
  ld_set_decode_result(4, 4, 424242, "t", "", true, false, 1, -1, -1, 0)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("1040") },
    on_error=record_code,
  )
  ld_set_decode_result(4, 4, 33776, "t", "", true, false, 1, -1, -1, 0)
  @web.load_ktx2_texture_2d(
    engine_plain,
    "/k/a.ktx2",
    on_done=fn(_) { abort("1038") },
    on_error=record_code,
  )
  assert_eq(upload_codes, [1039, 1039, 1039, -1, 1040, 1038])

  ld_set_decode_reject("transcode rejected")
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("rej") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[10].contains("transcode rejected"))
  ld_set_decode_reject("")
  ld_set_decode_throw(true)
  @web.load_ktx2_texture_2d(
    engine_bc,
    "/k/a.ktx2",
    on_done=fn(_) { abort("throw") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[11].contains("decode sync boom"))
  ld_set_decode_throw(false)

  @core.dispose_engine(engine_bc)
  @core.dispose_engine(engine_plain)
}

///|
test "KTX disposal guards and scoped GPU failures release late results" {
  ld_setup()
  defer ld_restore()
  let ktx_url = "/dispose/base-bc.ktx"
  ld_set_route(
    ktx_url,
    200,
    @texture.ktx1_goldens[0].bytes,
    "application/octet-stream",
    "",
    -1,
    -1,
  )
  ld_route_png("/dispose/base.png")
  let errors : Array[String] = []
  let successes : Array[Int32] = [0]

  let (dead_ktx, _) = ld_new_engine(@gpu.FEATURE_TEXTURE_COMPRESSION_BC)
  @core.dispose_engine(dead_ktx)
  @web.load_ktx_texture_2d(
    dead_ktx,
    "/dispose/base.png",
    ["-bc.ktx"],
    on_done=fn(_) { successes[0] += 1 },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  assert_eq(successes[0], 0)
  assert_true(errors[0].contains("engine is disposed"))

  let (mid_ktx, _) = ld_new_engine(@gpu.FEATURE_TEXTURE_COMPRESSION_BC)
  ld_set_fetch_deferred(true)
  @web.load_ktx_texture_2d(
    mid_ktx,
    "/dispose/base.png",
    ["-bc.ktx"],
    on_done=fn(_) { successes[0] += 1 },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  @core.dispose_engine(mid_ktx)
  ld_flush_all_fetch()
  ld_set_fetch_deferred(false)
  assert_eq(successes[0], 0)
  assert_true(errors[1].contains("engine disposed during load"))

  ld_install_fake_ktx2mod(false)
  ld_set_decode_result(
    4, 4, 33776, "UniversalTranscoder_UASTC_BC1", "", true, false, 1, -1, -1, 0,
  )
  ld_route_png("/dispose/tex.ktx2")
  let (dead_ktx2, _) = ld_new_engine(@gpu.FEATURE_TEXTURE_COMPRESSION_BC)
  @core.dispose_engine(dead_ktx2)
  @web.load_ktx2_texture_2d(
    dead_ktx2,
    "/dispose/tex.ktx2",
    on_done=fn(_) { successes[0] += 1 },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  assert_true(errors[2].contains("engine is disposed"))
  let (mid_ktx2, _) = ld_new_engine(@gpu.FEATURE_TEXTURE_COMPRESSION_BC)
  ld_set_fetch_deferred(true)
  @web.load_ktx2_texture_2d(
    mid_ktx2,
    "/dispose/tex.ktx2",
    on_done=fn(_) { successes[0] += 1 },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  @core.dispose_engine(mid_ktx2)
  ld_flush_all_fetch()
  ld_set_fetch_deferred(false)
  assert_eq(successes[0], 0)
  assert_true(errors[3].contains("engine disposed during load"))

  let (gpu_engine, gpu_mock) = ld_new_engine(
    @gpu.FEATURE_TEXTURE_COMPRESSION_BC,
  )
  gpu_mock.set_pop_error_scope(@mock.MockOutcome::Missing)
  let before_missing = gpu_mock.released_count()
  @web.load_ktx2_texture_2d(
    gpu_engine,
    "/dispose/tex.ktx2",
    on_done=fn(_) { successes[0] += 1 },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  assert_eq(successes[0], 0)
  assert_true(errors[4].contains("injected error scope error"))
  assert_true(gpu_mock.released_count() > before_missing)

  gpu_mock.set_pop_error_scope(@mock.MockOutcome::Error("scope reject"))
  let before_reject = gpu_mock.released_count()
  let before_pops = gpu_mock.log().split("device_pop_error_scope").count()
  @web.load_ktx2_texture_2d(
    gpu_engine,
    "/dispose/tex.ktx2",
    on_done=fn(_) { successes[0] += 1 },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  assert_eq(successes[0], 0)
  assert_true(errors[5].contains("scope reject"))
  assert_true(gpu_mock.released_count() > before_reject)
  assert_eq(
    gpu_mock.log().split("device_pop_error_scope").count(),
    before_pops + 2,
  )
  gpu_mock.set_pop_error_scope(@mock.MockOutcome::Ok)

  // KTX1 GPU failure must fall through to the ordinary-image fallback rather
  // than report the compressed upload as successful; both paths stay scoped.
  gpu_mock.set_pop_error_scope(@mock.MockOutcome::Missing)
  @web.load_ktx_texture_2d(
    gpu_engine,
    "/dispose/base.png",
    ["-bc.ktx"],
    on_done=fn(_) { successes[0] += 1 },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  assert_eq(successes[0], 0)
  assert_true(errors[6].contains("injected error scope error"))
  gpu_mock.set_pop_error_scope(@mock.MockOutcome::Ok)
  @core.dispose_engine(gpu_engine)
}

///|
// ── loadCubeTexture & loadSkybox ────────────────────────────────────────────

///|
test "load_cube_texture cache, shared pending, failure evict, late-face close and dispose" {
  ld_setup()
  defer ld_restore()
  let (engine, mock) = ld_new_engine(0L)
  let (engine2, _) = ld_new_engine(0L)
  ld_cube_routes("/cube/c", ".png")
  ld_cube_routes("/cube/c", ".jpg")

  let cubes : Array[@texture.CubeTexture] = []
  let errs : Array[String] = []

  let (dead_e, _) = ld_new_engine(0L)
  @core.dispose_engine(dead_e)
  @web.load_cube_texture(
    dead_e,
    "/cube/c",
    on_done=fn(_) { abort("dead engine") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 1)
  assert_true(errs[0].contains("disposed"))
  errs.clear()

  ld_set_fetch_deferred(true)
  @web.load_cube_texture(engine, "/cube/c", on_done=fn(c) { cubes.push(c) }, on_error=fn(
    e,
  ) {
    errs.push(@core.decode_error(e))
  })
  @web.load_cube_texture(engine, "/cube/c", on_done=fn(c) { cubes.push(c) }, on_error=fn(
    e,
  ) {
    errs.push(@core.decode_error(e))
  })
  assert_eq(ld_fetch_count(), 6)
  ld_flush_all_fetch()
  ld_set_fetch_deferred(false)
  assert_eq(cubes.length(), 2)
  assert_eq(cubes[0].width, 8)
  assert_eq(cubes[0].mip_level_count, 4)
  assert_eq(ld_max_bitmap_close_count(), 1)

  let fetches_before = ld_fetch_count()
  @web.load_cube_texture(engine, "/cube/c", on_done=fn(c) { cubes.push(c) }, on_error=fn(
    e,
  ) {
    errs.push(@core.decode_error(e))
  })
  assert_eq(ld_fetch_count(), fetches_before)
  @web.load_cube_texture(
    engine,
    "/cube/c",
    ext=".png",
    on_done=fn(c) { cubes.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(ld_fetch_count(), fetches_before + 6)

  @web.load_cube_texture(engine2, "/cube/c", on_done=fn(c) { cubes.push(c) }, on_error=fn(
    e,
  ) {
    errs.push(@core.decode_error(e))
  })
  assert_eq(cubes.length(), 5)

  ld_set_fetch_deferred(true)
  ld_cube_routes("/cube/p", ".png")
  @web.load_cube_texture(
    engine,
    "/cube/p",
    ext=".png",
    on_done=fn(_) { abort("pending disposed cube should fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(ld_pending_fetch_count(), 6)
  let destroy_before = mock.released_count()
  @core.dispose_engine(engine)
  assert_true(mock.released_count() >= destroy_before)
  ld_flush_all_fetch()
  assert_true(errs[0].contains("engine disposed during load"))
  @core.dispose_engine(engine2)
}

///|
test "load_cube_texture failure modes: HTTP 1016, decode failure with late faces, upload error, double failure" {
  ld_setup()
  defer ld_restore()
  let (engine, _) = ld_new_engine(0L)
  let errs : Array[String] = []
  let oks : Array[@texture.CubeTexture] = []

  ld_cube_route_status("/cube/h", ".png", 200)
  ld_set_route("/cube/h_py.png", 404, b"nf", "text/plain", "", -1, -1)
  @web.load_cube_texture(
    engine,
    "/cube/h",
    ext=".png",
    on_done=fn(_) { abort("cube 404 should fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 1)
  assert_true(errs[0].contains("Cube face load failed: /cube/h_py.png"))
  assert_eq(ld_body_read_count("blob:/cube/h_py.png"), 0)

  ld_route_png("/cube/h_py.png")
  @web.load_cube_texture(
    engine,
    "/cube/h",
    ext=".png",
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 1)
  assert_eq(errs.length(), 1)

  ld_cube_routes("/cube/late", ".png")
  ld_set_bmp_deferred(true)
  let base_bm = ld_bitmap_count()
  let mut err_calls = 0
  @web.load_cube_texture(
    engine,
    "/cube/late",
    ext=".png",
    on_done=fn(_) { abort("late cube must fail") },
    on_error=fn(_) { err_calls += 1 },
  )
  assert_eq(ld_pending_bitmap_count(), 6)
  ld_resolve_bitmap(0)
  ld_reject_bitmap(0)
  assert_eq(err_calls, 1)
  assert_eq(ld_bitmap_close_count(base_bm), 1)
  ld_reject_bitmap(0)
  assert_eq(err_calls, 1)
  while ld_pending_bitmap_count() > 0 {
    ld_resolve_bitmap(0)
  }
  assert_eq(err_calls, 1)
  assert_eq(ld_max_bitmap_close_count(), 1)

  ld_set_bmp_deferred(false)
  ld_cube_routes("/cube/n", ".png")
  ld_set_route("/cube/n_px.png", 0, b"", "", "face network error", -1, -1)
  @web.load_cube_texture(
    engine,
    "/cube/n",
    ext=".png",
    on_done=fn(_) { abort("net cube must fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[1].contains("face network error"))

  ld_cube_routes("/cube/bad", ".png")
  ld_set_route("/cube/bad_px.png", 200, b"png", "image/png", "", 0, 4)
  @web.load_cube_texture(
    engine,
    "/cube/bad",
    ext=".png",
    on_done=fn(_) { abort("zero-width cube must fail") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[2].contains("face dimensions must be >= 1"))
  assert_eq(ld_max_bitmap_close_count(), 1)

  ld_cube_routes("/cube/d", ".png")
  ld_set_bmp_deferred(true)
  let (engine_d, _) = ld_new_engine(0L)
  let mut d_err = ""
  @web.load_cube_texture(
    engine_d,
    "/cube/d",
    ext=".png",
    on_done=fn(_) { abort("disposed mid cube") },
    on_error=fn(e) { d_err = @core.decode_error(e) },
  )
  for _ in 0..<5 {
    ld_resolve_bitmap(0)
  }
  @core.dispose_engine(engine_d)
  ld_resolve_bitmap(0)
  assert_true(d_err.contains("engine disposed during load"))
  assert_eq(ld_max_bitmap_close_count(), 1)
  ld_set_bmp_deferred(false)
  @core.dispose_engine(engine)
}

///|
test "load_cube_texture scoped GPU failure and disposal completion release cube" {
  ld_setup()
  defer ld_restore()
  let (engine, mock) = ld_new_engine(0L)
  ld_cube_routes("/cube/gpu", ".png")
  let errors : Array[String] = []
  let mut succeeded = 0
  mock.set_pop_error_scope(@mock.MockOutcome::Missing)
  let before = mock.released_count()
  @web.load_cube_texture(
    engine,
    "/cube/gpu",
    ext=".png",
    on_done=fn(_) { succeeded += 1 },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  assert_eq(succeeded, 0)
  assert_true(errors[0].contains("injected error scope error"))
  assert_true(mock.released_count() > before)
  mock.set_pop_error_scope(@mock.MockOutcome::Ok)
  // GPU failures evict the pending cache entry, so the same URL can retry.
  @web.load_cube_texture(
    engine,
    "/cube/gpu",
    ext=".png",
    on_done=fn(_) { succeeded += 1 },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  assert_eq(succeeded, 1)
  @core.dispose_engine(engine)

  let (late_engine, late_mock) = ld_new_engine(0L)
  ld_cube_routes("/cube/gpu-late", ".png")
  late_mock.set_pop_error_hook(Some(fn() { @core.dispose_engine(late_engine) }))
  @web.load_cube_texture(
    late_engine,
    "/cube/gpu-late",
    ext=".png",
    on_done=fn(_) { abort("late-disposed cube must fail") },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  late_mock.set_pop_error_hook(None)
  assert_true(errors[1].contains("disposed during GPU upload"))
}

///|
test "load_skybox registers Standard cube skybox and respects scene disposal" {
  ld_setup()
  defer ld_restore()
  let (engine, _) = ld_new_engine(0L)
  ld_cube_routes("/sky/a", ".png")
  let scene = ld_scene_on(engine)
  let mut done_calls = 0
  @web.load_skybox(
    scene,
    "/sky/a",
    ".png",
    size=40.0,
    on_done=fn() { done_calls += 1 },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(done_calls, 1)
  ld_register_ok(scene)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)

  ld_cube_routes("/sky/b", ".png")
  let scene2 = ld_scene_on(engine)
  let mut done2 = 0
  ld_set_fetch_deferred(true)
  @web.load_skybox(scene2, "/sky/b", ".png", on_done=fn() { done2 += 1 }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  @core.dispose_scene(scene2)
  ld_flush_all_fetch()
  assert_eq(done2, 1)
  assert_true(scene2.disposed)
  @core.dispose_scene(scene)
  @core.dispose_engine(engine)
}

// ── loadHdrEnvironment ─────────────────────────────────────────────────────

///|
test "load_hdr_environment HTTP/error branches, image processing side effects and skybox modes" {
  ld_setup()
  defer ld_restore()
  let (engine, mock) = ld_new_engine(0L)

  let scene_dead = ld_scene_on(engine)
  @core.dispose_scene(scene_dead)
  let mut e_dead = ""
  @web.load_hdr_environment(
    scene_dead,
    "/hdr/x.hdr",
    on_done=fn(_) { abort("dead scene") },
    on_error=fn(e) { e_dead = @core.decode_error(e) },
  )
  assert_true(e_dead.contains("disposed"))

  let (engine_d, _) = ld_new_engine(0L)
  let scene_on_dead_e = ld_scene_on(engine_d)
  @core.dispose_engine(engine_d)
  @web.load_hdr_environment(
    scene_on_dead_e,
    "/hdr/x.hdr",
    on_done=fn(_) { abort("dead engine") },
    on_error=fn(e) { e_dead = @core.decode_error(e) },
  )
  assert_true(e_dead.contains("disposed"))
  assert_eq(ld_fetch_count(), 0)

  ld_set_route("/hdr/missing.hdr", 404, b"nf", "text/plain", "", -1, -1)
  let scene = ld_scene_on(engine)
  let mut http_err = ""
  @web.load_hdr_environment(
    scene,
    "/hdr/missing.hdr",
    on_done=fn(_) { abort("404") },
    on_error=fn(e) { http_err = @core.decode_error(e) },
  )
  assert_eq(http_err, "HDR 404: /hdr/missing.hdr")
  assert_eq(ld_body_read_count("arrayBuffer:/hdr/missing.hdr"), 0)

  ld_set_route("/hdr/bodyerr.hdr", 200, b"abc", "", "", -1, -1)
  ld_set_body_error("/hdr/bodyerr.hdr", "body stream broken")
  @web.load_hdr_environment(
    scene,
    "/hdr/bodyerr.hdr",
    on_done=fn(_) { abort("body err") },
    on_error=fn(e) { http_err = @core.decode_error(e) },
  )
  assert_true(http_err.contains("body stream broken"))

  ld_set_route("/hdr/bad.hdr", 200, b"garbage not hdr", "", "", -1, -1)
  @web.load_hdr_environment(
    scene,
    "/hdr/bad.hdr",
    on_done=fn(_) { abort("bad hdr") },
    on_error=fn(e) { http_err = @core.decode_error(e) },
  )
  assert_true(http_err != "")

  ld_set_route(
    "/hdr/ok.hdr", 200, @environment.fixture_hdr_rle, "image/vnd.radiance", "", -1,
    -1,
  )
  let fs0 = @web.HdrLoadOptions::new(face_size=0)
  @web.load_hdr_environment(
    scene,
    "/hdr/ok.hdr",
    options=fs0,
    on_done=fn(_) { abort("faceSize 0 must fail") },
    on_error=fn(e) { http_err = @core.decode_error(e) },
  )
  assert_true(http_err.contains("faceSize must be >= 1"))

  let mut loaded : @texture.EnvironmentTextures? = None
  @web.load_hdr_environment(
    scene,
    "/hdr/ok.hdr",
    on_done=fn(env) { loaded = Some(env) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_true(loaded is Some(_))
  assert_true(scene.environment is Some(_))
  assert_false(scene.image_processing.tone_mapping_enabled)
  assert_eq(scene.image_processing.exposure, 0.8)
  assert_eq(scene.image_processing.contrast, 1.2)
  ld_register_ok(scene)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  @core.dispose_scene(scene)

  // HDR skybox with explicit size + position (both Some) and custom primaryColor:
  // root (1,2,3) -> f32 LE bytes (00 00 80 3f, 00 00 00 40, 00 00 40 40);
  // primaryColor (0.25,0.5,0.75) -> (00 00 80 3e, 00 00 00 3f, 00 00 40 3f).
  let scene2 = ld_scene_on(engine)
  scene2.set_environment_primary_color(Some({ r: 0.25, g: 0.5, b: 0.75, }))
  let pos : @math.Vec3 = { x: 1.0, y: 2.0, z: 3.0, }
  let opts_explicit = @web.HdrLoadOptions::new(
    use_cubemap_skybox=true,
    skybox_size=40.0,
    skybox_position=pos,
    skip_ground=true,
  )
  @web.load_hdr_environment(
    scene2,
    "/hdr/ok.hdr",
    options=opts_explicit,
    on_done=fn(_) { () },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  ld_register_ok(scene2)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  let mut found_root = false
  for p in mock.buffer_write_payloads() {
    if p.length() == 112 &&
      contains_bytes(p, [0, 0, 128, 63, 0, 0, 0, 64, 0, 0, 64, 64]) {
      found_root = true
      assert_true(contains_bytes(p, [0, 0, 128, 62, 0, 0, 0, 63, 0, 0, 64, 63]))
    }
  }
  assert_true(found_root)
  @core.dispose_scene(scene2)

  // HDR cubemap skybox with partial auto size (size Some only -> `_` match arm).
  let scene3 = ld_scene_on(engine)
  let sizing_mesh = @core.create_box(engine)
  @core.add_to_scene(scene3, @core.SceneEntity::Mesh(sizing_mesh))
  let opts_partial = @web.HdrLoadOptions::new(
    use_cubemap_skybox=true,
    skybox_size=50.0,
  )
  @web.load_hdr_environment(
    scene3,
    "/hdr/ok.hdr",
    options=opts_partial,
    on_done=fn(_) { () },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  ld_register_ok(scene3)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  // Upstream computes BOTH values when either member is missing; the lone
  // skyboxSize=50 goes through auto sizing and the final ×1.5 (half 37.5).
  let mut auto_half_size = false
  for p in mock.buffer_write_payloads() {
    if p.length() == 96 {
      assert_false(contains_bytes(p, [0, 0, 200, 193])) // -25.0
      if contains_bytes(p, [0, 0, 22, 194]) { // -37.5
        auto_half_size = true
      }
    }
  }
  assert_true(auto_half_size)
  @core.dispose_scene(scene3)

  // use_cubemap_skybox + skip_skybox -> no skybox; plus position-only `_` arm:
  let scene4 = ld_scene_on(engine)
  let opts_skip = @web.HdrLoadOptions::new(
    use_cubemap_skybox=true,
    skip_skybox=true,
  )
  @web.load_hdr_environment(
    scene4,
    "/hdr/ok.hdr",
    options=opts_skip,
    on_done=fn(_) { () },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  ld_register_ok(scene4)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 0)
  @core.dispose_scene(scene4)

  let pos_payload_start = mock.buffer_write_payloads().length()
  let scene_pos_only = ld_scene_on(engine)
  let opts_pos_only = @web.HdrLoadOptions::new(
    use_cubemap_skybox=true,
    skybox_position=pos,
  )
  @web.load_hdr_environment(
    scene_pos_only,
    "/hdr/ok.hdr",
    options=opts_pos_only,
    on_done=fn(_) { () },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  ld_register_ok(scene_pos_only)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  let pos_payloads = mock.buffer_write_payloads()
  for i in pos_payload_start..<pos_payloads.length() {
    let p = pos_payloads[i]
    if p.length() == 112 {
      assert_false(
        contains_bytes(p, [0, 0, 128, 63, 0, 0, 0, 64, 0, 0, 64, 64]),
      )
    }
  }
  @core.dispose_scene(scene_pos_only)

  // Multiple pre-registration installs keep only the latest deferred
  // background builder (and never rebuild a released environment's skybox).
  let scene_twice = ld_scene_on(engine)
  for _ in 0..<2 {
    @web.load_hdr_environment(
      scene_twice,
      "/hdr/ok.hdr",
      options=@web.HdrLoadOptions::new(use_cubemap_skybox=true),
      on_done=fn(_) { () },
      on_error=fn(e) { abort(@core.decode_error(e)) },
    )
  }
  ld_register_ok(scene_twice)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  @core.dispose_scene(scene_twice)
  ld_set_route(
    "/hdr/ok2.hdr", 200, @environment.fixture_hdr_rle, "image/vnd.radiance", "",
    -1, -1,
  )
  let scene_replace = ld_scene_on(engine)
  for url in ["/hdr/ok.hdr", "/hdr/ok2.hdr"] {
    @web.load_hdr_environment(
      scene_replace,
      url,
      options=@web.HdrLoadOptions::new(use_cubemap_skybox=true),
      on_done=fn(_) { () },
      on_error=fn(e) { abort(@core.decode_error(e)) },
    )
  }
  ld_register_ok(scene_replace)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  @core.dispose_scene(scene_replace)

  let scene_gpu = ld_scene_on(engine)
  let mut gpu_err = ""
  mock.set_pop_error_scope(@mock.MockOutcome::Missing)
  @web.load_hdr_environment(
    scene_gpu,
    "/hdr/ok.hdr",
    on_done=fn(_) { abort("HDR GPU error must fail") },
    on_error=fn(e) { gpu_err = @core.decode_error(e) },
  )
  assert_true(gpu_err.contains("injected error scope error"))
  assert_true(scene_gpu.environment is None)
  mock.set_pop_error_scope(@mock.MockOutcome::Ok)
  @core.dispose_scene(scene_gpu)

  // Dispose scene during HDR fetch -> GPU build runs, then `scene.disposed` true branch releases env and errors.
  ld_set_fetch_deferred(true)
  let scene5 = ld_scene_on(engine)
  let mut d_err = ""
  @web.load_hdr_environment(
    scene5,
    "/hdr/ok.hdr",
    on_done=fn(_) { abort("disposed mid HDR") },
    on_error=fn(e) { d_err = @core.decode_error(e) },
  )
  @core.dispose_scene(scene5)
  ld_flush_all_fetch()
  assert_true(d_err.contains("scene disposed during load"))

  // Engine-only disposal does not mark the SceneContext disposed; it must
  // still prevent installation/on_done and release the completed environment.
  ld_set_fetch_deferred(true)
  let scene6 = ld_scene_on(engine)
  let mut engine_err = ""
  @web.load_hdr_environment(
    scene6,
    "/hdr/ok.hdr",
    on_done=fn(_) { abort("engine-disposed HDR must fail") },
    on_error=fn(e) { engine_err = @core.decode_error(e) },
  )
  @core.dispose_engine(engine)
  ld_flush_all_fetch()
  ld_set_fetch_deferred(false)
  assert_true(engine_err.contains("engine disposed during load"))
}

// ── loadEnvironment (`.env`) ───────────────────────────────────────────────

///|
test "load_environment defaults, skybox URL modes, BRDF override errors and Unsupported guards" {
  ld_setup()
  defer ld_restore()
  let (engine, mock) = ld_new_engine(0L)
  let env_url = "/env/studio.env"
  ld_set_route(
    env_url, 200, @environment.fixture_env_bytes, "application/octet-stream", "",
    -1, -1,
  )

  let gpu_scene = ld_scene_on(engine)
  let mut gpu_err = ""
  mock.set_pop_error_scope(@mock.MockOutcome::Missing)
  @web.load_environment(
    gpu_scene,
    env_url,
    on_done=fn(_) { abort(".env GPU error must fail") },
    on_error=fn(e) { gpu_err = @core.decode_error(e) },
  )
  assert_true(gpu_err.contains("injected error scope error"))
  assert_true(gpu_scene.environment is None)
  mock.set_pop_error_scope(@mock.MockOutcome::Ok)
  @core.dispose_scene(gpu_scene)

  // Disposal after GPU recording but before scope completion must release the
  // completed bundle instead of installing it on the dead scene.
  let late_scene = ld_scene_on(engine)
  let mut late_err = ""
  mock.set_pop_error_hook(Some(fn() { @core.dispose_scene(late_scene) }))
  @web.load_environment(
    late_scene,
    env_url,
    on_done=fn(_) { abort("late-disposed .env must fail") },
    on_error=fn(e) { late_err = @core.decode_error(e) },
  )
  mock.set_pop_error_hook(None)
  assert_true(late_err.contains("disposed during GPU upload"))
  assert_true(late_scene.environment is None)
  let fetch_after_gpu_error = ld_fetch_count()

  // Disposed scene / engine guards:
  let dead_s = ld_scene_on(engine)
  @core.dispose_scene(dead_s)
  let mut d_err = ""
  @web.load_environment(dead_s, env_url, on_done=fn(_) { abort("dead") }, on_error=fn(
    e,
  ) {
    d_err = @core.decode_error(e)
  })
  assert_true(d_err.contains("disposed"))
  let (dead_e, _) = ld_new_engine(0L)
  let live_s_on_dead_e = ld_scene_on(dead_e)
  @core.dispose_engine(dead_e)
  @web.load_environment(
    live_s_on_dead_e,
    env_url,
    on_done=fn(_) { abort("dead e") },
    on_error=fn(e) { d_err = @core.decode_error(e) },
  )
  assert_true(d_err.contains("disposed"))
  assert_eq(ld_fetch_count(), fetch_after_gpu_error)

  // Unsupported groundTextureUrl and `.DDS` skyboxUrl fail explicitly without fetch:
  let scene_u = ld_scene_on(engine)
  let mut u_err = ""
  let opt_ground = @web.EnvironmentLoadOptions::new(ground_texture_url="g.png")
  @web.load_environment(
    scene_u,
    env_url,
    options=opt_ground,
    on_done=fn(_) { abort("ground must fail") },
    on_error=fn(e) { u_err = @core.decode_error(e) },
  )
  assert_true(
    u_err.contains("Unsupported") && u_err.contains("groundTextureUrl"),
  )
  let opt_dds = @web.EnvironmentLoadOptions::new(skybox_url="/sky/cube.DDS")
  @web.load_environment(
    scene_u,
    env_url,
    options=opt_dds,
    on_done=fn(_) { abort("dds must fail") },
    on_error=fn(e) { u_err = @core.decode_error(e) },
  )
  assert_true(u_err.contains("Unsupported") && u_err.contains("DDS"))
  assert_eq(ld_fetch_count(), fetch_after_gpu_error)

  // Default `.env` success: toneMapping true, exposure 0.8, contrast 1.2, solid skybox, default BRDF, all bitmaps closed once.
  let s1 = ld_scene_on(engine)
  @web.load_environment(s1, env_url, on_done=fn(_) { () }, on_error=fn(e) {
    abort(@core.decode_error(e))
  })
  assert_true(s1.environment is Some(_))
  assert_true(s1.image_processing.tone_mapping_enabled)
  assert_eq(s1.image_processing.exposure, 0.8)
  assert_eq(s1.image_processing.contrast, 1.2)
  ld_register_ok(s1)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  assert_eq(ld_max_bitmap_close_count(), 1)
  @core.dispose_scene(s1)

  // skybox_url == url -> HDR skybox (`skybox_is_env` true via equality branch).
  let s2 = ld_scene_on(engine)
  let opt_same = @web.EnvironmentLoadOptions::new(skybox_url=env_url)
  @web.load_environment(s2, env_url, options=opt_same, on_done=fn(_) { () }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  ld_register_ok(s2)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  @core.dispose_scene(s2)

  // skybox_url ending `.env` (different URL) + skybox_size Some -> HDR skybox (`ends_with` true branch).
  let s3 = ld_scene_on(engine)
  let opt_envurl = @web.EnvironmentLoadOptions::new(
    skybox_url="/env/other.env",
    skybox_size=30.0,
  )
  @web.load_environment(s3, env_url, options=opt_envurl, on_done=fn(_) { () }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  ld_register_ok(s3)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  @core.dispose_scene(s3)

  // Non-env non-dds skybox_url with skip_skybox=false -> solid skybox; `.png` non-env path.
  let s4 = ld_scene_on(engine)
  let opt_png_sky = @web.EnvironmentLoadOptions::new(
    skybox_url="/sky/other.png",
    skybox_size=25.0,
  )
  @web.load_environment(
    s4,
    env_url,
    options=opt_png_sky,
    on_done=fn(_) { () },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  ld_register_ok(s4)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 1)
  @core.dispose_scene(s4)

  // skip_skybox=true with non-env skybox_url -> no background at all.
  let s5 = ld_scene_on(engine)
  let opt_skip = @web.EnvironmentLoadOptions::new(
    skip_skybox=true,
    skybox_url="/sky/other.png",
  )
  @web.load_environment(s5, env_url, options=opt_skip, on_done=fn(_) { () }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  ld_register_ok(s5)
  @core.render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 0)
  @core.dispose_scene(s5)

  // Empty `mipmaps` list in manifest -> `decode_blobs_owned` n == 0 branch.
  ld_set_route("/env/empty.env", 200, ld_make_empty_mip_env(), "", "", -1, -1)
  let s_empty = ld_scene_on(engine)
  let mut empty_ok = false
  @web.load_environment(
    s_empty,
    "/env/empty.env",
    on_done=fn(_) { empty_ok = true },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_true(empty_ok)
  @core.dispose_scene(s_empty)

  // BRDF override 404 (`on_http` -> 260 message with content-type) and 200-non-image (`on_err` -> 260 with status 200).
  ld_set_route("/brdf/missing.png", 404, b"nf", "text/html", "", -1, -1)
  let s_b1 = ld_scene_on(engine)
  let mut b_err = ""
  let opt_b1 = @web.EnvironmentLoadOptions::new(brdf_url="/brdf/missing.png")
  @web.load_environment(
    s_b1,
    env_url,
    options=opt_b1,
    on_done=fn(_) { abort("brdf 404") },
    on_error=fn(e) { b_err = @core.decode_error(e) },
  )
  assert_true(
    b_err.contains(
      "BRDF LUT '/brdf/missing.png' is not an image (404 text/html).",
    ),
  )
  assert_eq(ld_body_read_count("blob:/brdf/missing.png"), 0) // 404 BRDF body never read

  // 200 but non-image: 24 face createImageBitmap calls succeed, then BRDF override fails decode.
  ld_set_route("/brdf/html.png", 200, b"<html/>", "text/html", "", -1, -1)
  let call_before = ld_bitmap_count()
  ld_fail_bitmap_call(call_before + 24)
  let opt_html = @web.EnvironmentLoadOptions::new(brdf_url="/brdf/html.png")
  @web.load_environment(
    s_b1,
    env_url,
    options=opt_html,
    on_done=fn(_) { abort("brdf html") },
    on_error=fn(e) { b_err = @core.decode_error(e) },
  )
  assert_true(b_err.contains("(200 text/html)."))
  ld_set_route("/brdf/network.png", 0, b"", "", "connection reset", -1, -1)
  let opt_net = @web.EnvironmentLoadOptions::new(brdf_url="/brdf/network.png")
  @web.load_environment(
    s_b1,
    env_url,
    options=opt_net,
    on_done=fn(_) { abort("brdf network failure") },
    on_error=fn(e) { b_err = @core.decode_error(e) },
  )
  assert_true(b_err.contains("connection reset"))
  assert_false(b_err.contains("is not an image"))
  // `join_two_owned` released the completed `a` branch (`a_val` Some in fail_once):
  for k in 0..<24 {
    assert_eq(ld_bitmap_close_count(call_before + k), 1)
  }

  // Default BRDF decode failure (`brdf_url` None `on_err` branch):
  ld_fail_bitmap_call(ld_bitmap_count() + 24)
  let s_bdef = ld_scene_on(engine)
  @web.load_environment(
    s_bdef,
    env_url,
    on_done=fn(_) { abort("default brdf decode should fail") },
    on_error=fn(e) { b_err = @core.decode_error(e) },
  )
  assert_true(b_err.contains("bitmap decode failed"))

  // `.env` parse failure branch (`Err(pe)` in start_env_branch):
  ld_set_route(
    "/env/bad.env", 200, b"bad magic bytes", "application/octet-stream", "", -1,
    -1,
  )
  let s_badenv = ld_scene_on(engine)
  @web.load_environment(
    s_badenv,
    "/env/bad.env",
    on_done=fn(_) { abort("bad env") },
    on_error=fn(e) { b_err = @core.decode_error(e) },
  )
  assert_true(b_err != "" && b_err != "Unsupported: ")

  // Network failure on env fetch -> `on_error` (`err_a` via fetch `on_err`).
  ld_set_route("/env/neterr.env", 0, b"", "", "env socket closed", -1, -1)
  let s_net = ld_scene_on(engine)
  @web.load_environment(
    s_net,
    "/env/neterr.env",
    on_done=fn(_) { abort("net env") },
    on_error=fn(e) { b_err = @core.decode_error(e) },
  )
  assert_true(b_err.contains("env socket closed"))

  // `.env` fetch on 404 still reads body like upstream:
  ld_set_route(
    "/env/404body.env", 404, @environment.fixture_env_bytes, "application/octet-stream",
    "", -1, -1,
  )
  let s_404 = ld_scene_on(engine)
  let mut ok404 = false
  @web.load_environment(
    s_404,
    "/env/404body.env",
    on_done=fn(_) { ok404 = true },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_true(ok404)
  assert_eq(ld_body_read_count("arrayBuffer:/env/404body.env"), 1)
  @core.dispose_scene(s_404)
  @core.dispose_scene(s_badenv)
  @core.dispose_scene(s_net)
  @core.dispose_scene(s_bdef)
  @core.dispose_scene(s_b1)
  @core.dispose_engine(engine)
}

///|
test "load_environment join_two_owned ordering, late arrivals and face decode cleanup" {
  ld_setup()
  defer ld_restore()
  let (engine, _) = ld_new_engine(0L)
  let env_url = "/env/studio.env"
  ld_set_route(
    env_url, 200, @environment.fixture_env_bytes, "application/octet-stream", "",
    -1, -1,
  )
  ld_set_route("/brdf/ok.png", 200, b"brdf-png", "image/png", "", -1, -1)

  // Order A: env fetch first, then BRDF fetch -> `on_a_ok` b None, `on_b_ok` a Some -> done.
  ld_set_fetch_deferred(true)
  let sA = ld_scene_on(engine)
  let mut okA = 0
  let optBrdf = @web.EnvironmentLoadOptions::new(brdf_url="/brdf/ok.png")
  @web.load_environment(
    sA,
    env_url,
    options=optBrdf,
    on_done=fn(_) { okA += 1 },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(ld_pending_fetch_count(), 2)
  ld_flush_fetch_index(0) // env first
  assert_eq(okA, 0)
  ld_flush_fetch_index(0) // brdf next
  assert_eq(okA, 1)
  assert_eq(ld_max_bitmap_close_count(), 1)

  // Order B: BRDF fetch first, then env fetch -> `on_b_ok` a None, `on_a_ok` b Some -> done.
  let sB = ld_scene_on(engine)
  let mut okB = 0
  @web.load_environment(
    sB,
    env_url,
    options=optBrdf,
    on_done=fn(_) { okB += 1 },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(ld_pending_fetch_count(), 2)
  assert_eq(ld_pending_fetch_url(1), "/brdf/ok.png")
  ld_flush_fetch_index(1) // brdf first
  assert_eq(okB, 0)
  ld_flush_fetch_index(0) // env next
  assert_eq(okB, 1)
  assert_eq(ld_max_bitmap_close_count(), 1)

  // `fail_once` b_val Some (`release_b` closes finished BRDF when env fails later):
  let sC = ld_scene_on(engine)
  let mut errC = 0
  let bmBeforeC = ld_bitmap_count()
  @web.load_environment(
    sC,
    env_url,
    options=optBrdf,
    on_done=fn(_) { abort("C must fail") },
    on_error=fn(_) { errC += 1 },
  )
  ld_flush_fetch_index(1) // complete BRDF first (pending[1] = BRDF)
  // Find BRDF bitmap index: it is the last created bitmap (`bmBeforeC` was before both fetches, no face decoded yet -> BRDF is index bmBeforeC).
  ld_reject_fetch_index(0, "env failed after brdf") // env fetch is now pending[0]
  assert_eq(errC, 1)
  assert_eq(ld_bitmap_close_count(bmBeforeC), 1)

  // `fail_once` settled twice (env fails, then BRDF bitmap decode also fails -> second failure ignored):
  ld_set_fetch_deferred(true)
  ld_set_bmp_deferred(true)
  let sD = ld_scene_on(engine)
  let mut errD = 0
  @web.load_environment(
    sD,
    env_url,
    options=optBrdf,
    on_done=fn(_) { abort("D must fail") },
    on_error=fn(_) { errD += 1 },
  )
  ld_reject_fetch_index(0, "env fetch fail first") // pending 0 = env, 1 = brdf
  assert_eq(errD, 1)
  ld_flush_fetch_index(0) // now flush BRDF fetch -> queues BRDF createImageBitmap
  assert_eq(ld_pending_bitmap_count(), 1)
  ld_reject_bitmap(0) // BRDF decode rejects after join already failed -> `fail_once` settled true branch
  assert_eq(errD, 1)

  // `on_a_ok` settled true (`release_a` closes late-arriving finished env faces after BRDF failed):
  ld_set_bmp_deferred(false)
  ld_set_fetch_deferred(true)
  let sE = ld_scene_on(engine)
  let mut okE = 0
  let mut errE = 0
  @web.load_environment(
    sE,
    env_url,
    options=optBrdf,
    on_done=fn(_) { okE += 1 },
    on_error=fn(_) { errE += 1 },
  )
  ld_reject_fetch_index(1, "brdf failed first")
  assert_eq(errE, 1)
  let bmBeforeE = ld_bitmap_count()
  ld_flush_fetch_index(0) // env arrives late and decodes 24 faces
  assert_eq(okE, 0)
  assert_eq(errE, 1)
  for k in 0..<24 {
    assert_eq(ld_bitmap_close_count(bmBeforeE + k), 1)
  }

  // `on_b_ok` settled true (`release_b` closes late BRDF after env failed):
  let sF = ld_scene_on(engine)
  let mut okF = 0
  let mut errF = 0
  @web.load_environment(
    sF,
    env_url,
    options=optBrdf,
    on_done=fn(_) { okF += 1 },
    on_error=fn(_) { errF += 1 },
  )
  ld_reject_fetch_index(0, "env failed first")
  assert_eq(errF, 1)
  let bmBeforeF = ld_bitmap_count()
  ld_flush_fetch_index(0) // BRDF arrives late
  assert_eq(okF, 0)
  assert_eq(errF, 1)
  assert_eq(ld_bitmap_close_count(bmBeforeF), 1)

  // `decode_blobs_owned` failure + double face failure + late face resolution + late BRDF arrival:
  ld_set_fetch_deferred(false)
  ld_set_bmp_deferred(true)
  let sG = ld_scene_on(engine)
  let mut errG = 0
  let mut okG = 0
  @web.load_environment(sG, env_url, on_done=fn(_) { okG += 1 }, on_error=fn(
    _,
  ) {
    errG += 1
  })
  // Queue holds 24 face bitmap slots + 1 default BRDF slot (index 24).
  assert_eq(ld_pending_bitmap_count(), 25)
  ld_reject_bitmap(0) // face 0 decode fails -> first failure
  assert_eq(errG, 1)
  ld_reject_bitmap(0) // face 1 decode fails -> `on_face_err` sees failed==true and returns
  assert_eq(errG, 1)
  ld_resolve_bitmap(0) // face 2 arrives late -> closed immediately
  while ld_pending_bitmap_count() > 0 {
    ld_resolve_bitmap(0) // drain remaining faces + late BRDF (`release_b` via join late branch)
  }
  assert_eq(okG, 0)
  assert_eq(errG, 1)
  assert_eq(ld_max_bitmap_close_count(), 1)
  ld_set_bmp_deferred(false)
  ld_set_fetch_deferred(false)

  // Completion when scene disposed (both `||` operands in final `on_done` of join):
  // `scene.disposed` true (engine still alive): `env` finishes first via deferred fetch, then BRDF finishes after dispose.
  ld_set_fetch_deferred(true)
  let sH = ld_scene_on(engine)
  let mut errH = 0
  @web.load_environment(
    sH,
    env_url,
    options=optBrdf,
    on_done=fn(_) { abort("H disposed") },
    on_error=fn(e) {
      if @core.decode_error(e).contains("disposed") {
        errH += 1
      }
    },
  )
  ld_flush_fetch_index(0) // env done, BRDF pending
  @core.dispose_scene(sH)
  ld_flush_fetch_index(0) // BRDF completes now
  assert_eq(errH, 1)
  ld_set_fetch_deferred(false)

  // `engine.disposed` true while `scene.disposed` false:
  let (engine2, _) = ld_new_engine(0L)
  ld_set_fetch_deferred(true)
  let sI = ld_scene_on(engine2)
  let mut errI = 0
  @web.load_environment(
    sI,
    env_url,
    options=optBrdf,
    on_done=fn(_) { abort("I engine disposed") },
    on_error=fn(e) {
      if @core.decode_error(e).contains("disposed") {
        errI += 1
      }
    },
  )
  ld_flush_fetch_index(0) // env done, BRDF pending
  @core.dispose_engine(engine2)
  ld_flush_fetch_index(0) // BRDF completes now
  assert_eq(errI, 1)
  ld_set_fetch_deferred(false)
  assert_false(sI.disposed)

  for s in [sA, sB, sC, sD, sE, sF, sG] {
    @core.dispose_scene(s)
  }
  @core.dispose_engine(engine)
}
