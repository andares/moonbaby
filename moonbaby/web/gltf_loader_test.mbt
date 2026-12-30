// S6 glTF/GLB loader boundary tests (URL / Bytes / Blob sources, external
// buffers/images, error propagation and cleanup) against the mock GPU backend.

///|
extern "js" fn gltf_fake_blob(bytes : Bytes) -> @js.JsValue =
  #|(b) => {
  #|  const u8 = b;
  #|  return {
  #|    arrayBuffer() {
  #|      return { then(onF, _onR) { onF(u8.buffer.slice(u8.byteOffset, u8.byteOffset + u8.byteLength)); return { then() {} }; } };
  #|    },
  #|  };
  #|}

///|
extern "js" fn gltf_fail_blob() -> @js.JsValue =
  #|() => ({
  #|  arrayBuffer() {
  #|    return { then(_onF, onR) { onR(new Error('blob read failed')); return { then() {} }; } };
  #|  },
  #|})

///|
fn gltf_load_bytes(
  engine : @core.EngineContext,
  bytes : Bytes,
  oks : Array[@core.AssetContainer],
  errs : Array[String],
) -> Unit {
  @web.load_gltf(
    engine,
    @web.GltfSource::Bytes(bytes),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
}

///|
test "load_gltf Bytes/Blob/Url success and disposed engine" {
  ld_setup()
  defer ld_restore()
  let (engine, _mock) = ld_new_engine(0L)
  let oks : Array[@core.AssetContainer] = []
  let errs : Array[String] = []
  gltf_load_bytes(engine, @gltf.fixture_core_triangle, oks, errs)
  assert_eq(oks.length(), 1)
  assert_eq(errs.length(), 0)
  assert_eq(@core.get_container_meshes(oks[0]).length(), 1)

  oks.clear()
  @web.load_gltf(
    engine,
    @web.GltfSource::Blob(gltf_fake_blob(@gltf.fixture_core_triangle)),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 1)
  assert_eq(errs.length(), 0)

  // URL source fetches the model relative to its directory.
  ld_set_route(
    "https://local/models/tri.glb", 200, @gltf.fixture_core_triangle, "model/gltf-binary",
    "", -1, -1,
  )
  oks.clear()
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/models/tri.glb"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 1)
  assert_eq(errs.length(), 0)

  // Blob read failure.
  @web.load_gltf(
    engine,
    @web.GltfSource::Blob(gltf_fail_blob()),
    on_done=fn(_) { abort("unexpected blob ok") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 1)
  assert_true(errs[0].contains("blob read failed"))

  // Disposed engine before and during load.
  let (dead, _) = ld_new_engine(0L)
  @core.dispose_engine(dead)
  @web.load_gltf(
    dead,
    @web.GltfSource::Bytes(@gltf.fixture_core_triangle),
    on_done=fn(_) { abort("unexpected disposed ok") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 2)
  assert_true(errs[1].contains("disposed"))
}

///|
test "load_gltf external buffers and images, baseless and HTTP failures" {
  ld_setup()
  defer ld_restore()
  let (engine, _mock) = ld_new_engine(0L)
  let oks : Array[@core.AssetContainer] = []
  let errs : Array[String] = []

  // Bytes source with relative buffer URIs must fail as baseless.
  gltf_load_bytes(engine, @gltf.fixture_external_gltf, oks, errs)
  assert_eq(oks.length(), 0)
  assert_eq(errs.length(), 1)
  assert_true(errs[0].contains("baseless"))

  // URL source resolves both .bin buffers and the PNG image.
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
    "https://local/ext/external.png", 200, @gltf.fixture_external_png, "image/png",
    "", -1, -1,
  )
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/ext/model.gltf"),
    on_done=fn(c) { oks.push(c) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(oks.length(), 1)
  assert_eq(errs.length(), 1)
  assert_eq(@core.get_container_meshes(oks[0]).length(), 1)

  // Missing external buffer (HTTP 404).
  ld_set_route(
    "https://local/ext/external1.bin", 404, b"", "text/plain", "", -1, -1,
  )
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/ext/model.gltf"),
    on_done=fn(_) { abort("unexpected missing buffer ok") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[errs.length() - 1].contains("404"))

  // Missing external buffer network error.
  ld_set_route(
    "https://local/ext/external1.bin", 200, b"", "", "net down", -1, -1,
  )
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/ext/model.gltf"),
    on_done=fn(_) { abort("unexpected net error ok") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[errs.length() - 1].contains("net down"))
}

///|
test "load_gltf invalid input, HTTP, extension and image failure paths" {
  ld_setup()
  defer ld_restore()
  let (engine, _mock) = ld_new_engine(0L)
  let oks : Array[@core.AssetContainer] = []
  let errs : Array[String] = []

  // Invalid bytes / JSON / validation.
  gltf_load_bytes(engine, b"not a glb", oks, errs)
  assert_true(errs[errs.length() - 1].contains("glTF"))
  let bad_json : Bytes = b"{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"KHR_draco_mesh_compression\"]}"
  gltf_load_bytes(engine, bad_json, oks, errs)
  assert_true(errs[errs.length() - 1].contains("KHR_draco_mesh_compression"))
  let req_ext : Bytes = b"{\"asset\":{\"version\":\"2.0\"},\"extensionsRequired\":[\"KHR_materials_clearcoat\"]}"
  gltf_load_bytes(engine, req_ext, oks, errs)
  assert_true(errs[errs.length() - 1].contains("required extension"))
  let opt_ext : Bytes = b"{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"KHR_materials_clearcoat\"],\"scenes\":[{\"nodes\":[]}]}"
  gltf_load_bytes(engine, opt_ext, oks, errs)
  assert_eq(oks.length(), 1)

  // URL model HTTP 404 and network error.
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/missing.glb"),
    on_done=fn(_) { abort("unexpected 404 ok") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[errs.length() - 1].contains("404"))
  ld_set_route("https://local/net.glb", 200, b"", "", "fetch failed", -1, -1)
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/net.glb"),
    on_done=fn(_) { abort("unexpected network ok") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[errs.length() - 1].contains("fetch failed"))

  // Image failure and late cleanup.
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
  ld_set_route("https://local/ext/external.png", 404, b"", "", "", -1, -1)
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/ext/model.gltf"),
    on_done=fn(_) { abort("unexpected image 404 ok") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[errs.length() - 1].contains("404"))

  // Bitmap decode failure via Bytes+synthetic data URI-less GLB with embedded PNG:
  // use the external model and successful image route but fail createImageBitmap.
  ld_route_png("https://local/ext/external.png")
  ld_fail_bitmap_call(100)
  ld_set_route(
    "https://local/ext/external.png", 200, @gltf.fixture_external_png, "image/png",
    "", -1, -1,
  )
  // createImageBitmap call index varies; fail all by setting failure for 0..n
  for i in 0..<8 {
    ld_fail_bitmap_call(i)
  }
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("https://local/ext/model.gltf"),
    on_done=fn(_) { abort("unexpected bitmap fail ok") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[errs.length() - 1].contains("bitmap decode failed"))
}
