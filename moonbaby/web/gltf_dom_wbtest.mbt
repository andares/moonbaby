// White-box coverage for defensive glTF loader error branches.

///|
fn wbw_engine(mock : @mock.MockBackend) -> @core.EngineContext {
  let res : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { res.val = Some(e) },
    on_error=fn(_) { abort("wbw engine failed") },
  )
  res.val.unwrap()
}

///|
fn wbw_req(
  bytes : Bytes?,
  uri : String?,
  ktx2 : Bool,
) -> @gltf.GltfImageRequest {
  {
    key: "0:0:0",
    image_index: 0,
    srgb: false,
    ktx2,
    uri,
    bytes,
    mime_type: if ktx2 {
      "image/ktx2"
    } else {
      "image/png"
    },
  }
}

///|
test "direct loader defensive branches" {
  let mock = @mock.MockBackend::new()
  let engine = wbw_engine(mock)
  let errs : Array[String] = []
  let fail = fn(e : @core.MoonbabyError) { errs.push(@core.decode_error(e)) }
  // Bitmap request with neither bytes nor uri.
  load_gltf_bitmap_source(
    wbw_req(None, None, false),
    "",
    fn(_) { abort("unexpected") },
    fail,
  )
  assert_true(errs[errs.length() - 1].contains("neither bufferView nor uri"))
  // KTX2 one-image request with neither bytes nor URI.
  load_gltf_one_image(
    engine,
    wbw_req(None, None, true),
    "",
    fn(_) { abort("unexpected") },
    fail,
  )
  assert_true(errs[errs.length() - 1].contains("KTX2 image has neither"))
  // KTX2 bitmap request with neither bytes nor URI (ORM composite path).
  load_gltf_req_bitmap(
    wbw_req(None, None, true),
    "",
    fn(_) { abort("unexpected") },
    fail,
  )
  assert_true(errs[errs.length() - 1].contains("KTX2 image has neither"))
  // Baseless relative KTX2 URI paths.
  load_gltf_one_image(
    engine,
    wbw_req(None, Some("k.ktx2"), true),
    "",
    fn(_) { abort("unexpected") },
    fail,
  )
  assert_true(errs[errs.length() - 1].contains("baseless"))
  load_gltf_req_bitmap(
    wbw_req(None, Some("k.ktx2"), true),
    "",
    fn(_) { abort("unexpected") },
    fail,
  )
  assert_true(errs[errs.length() - 1].contains("baseless"))

  // Disposed engine branches.
  let mock2 = @mock.MockBackend::new()
  let dead = wbw_engine(mock2)
  @core.dispose_engine(dead)
  load_gltf_after_bytes(
    dead,
    @gltf.fixture_core_triangle,
    "",
    fn(_) { abort("unexpected ok") },
    fail,
  )
  assert_true(errs[errs.length() - 1].contains("disposed"))
  let doc = @gltf.parse_gltf_bytes(@gltf.fixture_core_triangle)
  gltf_build_after_resources(
    dead,
    doc,
    Map([]),
    Map([]),
    fn(_) { abort("unexpected ok") },
    fail,
  )
  assert_true(errs[errs.length() - 1].contains("disposed"))

  // ORM list image_request_for error branches.
  let unresolved = @gltf.parse_gltf_bytes(@gltf.fixture_external_gltf)
  let bad_comp : @gltf.GltfOrmCompositeRequest = {
    material_index: 0,
    metallic_roughness_image: 99,
    occlusion_image: 100,
    metallic_roughness_ktx2: false,
    occlusion_ktx2: false,
  }
  load_gltf_orm_list(
    engine,
    unresolved,
    [bad_comp],
    "",
    0,
    Map([]),
    Map([]),
    fn() { abort("unexpected done") },
    fail,
  )
  assert_true(errs[errs.length() - 1].contains("out of range"))
  let bad_occ : @gltf.GltfOrmCompositeRequest = {
    material_index: 0,
    metallic_roughness_image: 0,
    occlusion_image: 99,
    metallic_roughness_ktx2: false,
    occlusion_ktx2: false,
  }
  load_gltf_orm_list(
    engine,
    unresolved,
    [bad_occ],
    "",
    0,
    Map([]),
    Map([]),
    fn() { abort("unexpected done") },
    fail,
  )
  assert_true(errs[errs.length() - 1].contains("out of range"))
}

///|
extern "js" fn wbw_ktx_install(mode : String) -> Unit =
  #|(mode) => {
  #|  globalThis.KTX2DECODER = {
  #|    MSCTranscoder: { UseFromWorkerThread: true },
  #|    Transcoder: { WasmBaseUrl: '' },
  #|    WASMMemoryManager: { LoadBinariesFromCurrentThread: false, LoadWASM: (p) => Promise.resolve(p) },
  #|    KTX2Decoder: function() {
  #|      this.decode = () => ({
  #|        then(onOk, onErr) {
  #|          if (mode === 'reject') { onErr(new Error('reject')); return { then() {} }; }
  #|          const r = { width: 2, height: 2, transcodedFormat: 32856, isInGammaSpace: false, hasAlpha: true, transcoderName: 'T', errors: null, mipmaps: [{ width: 2, height: 2, data: new Uint8Array(16) }] };
  #|          if (mode === 'errors') r.errors = 'rgba errors';
  #|          if (mode === 'mips') r.mipmaps = [];
  #|          if (mode === 'data') r.mipmaps = [{ width: 2, height: 2, data: null }];
  #|          onOk(r);
  #|          return { then() {} };
  #|        },
  #|      });
  #|    },
  #|  };
  #|}

///|
test "decode_ktx2_rgba_bitmap validation and decode error branches" {
  let errs : Array[String] = []
  let fail = fn(e : @core.MoonbabyError) { errs.push(@core.decode_error(e)) }
  for mode in ["errors", "mips", "data", "reject"] {
    reset_ktx2_decoder_cache()
    wbw_ktx_install(mode)
    let before = errs.length()
    decode_ktx2_rgba_bitmap(
      Bytes::make(4, b'\x00'),
      fn(_) { abort("unexpected bitmap") },
      fail,
    )
    assert_true(errs.length() > before)
  }
  // Cleanup global fake decoder for later tests in this package.
  reset_ktx2_decoder_cache()
}
