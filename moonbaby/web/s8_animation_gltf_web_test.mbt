// Web loader S8 animation fixture acceptance: Url / Bytes / Blob and error rollback.

///|
fn s8w_count_substr(s : String, needle : String) -> Int32 {
  let mut count = 0
  let mut pos = 0
  while pos <= s.length() - needle.length() {
    match s.exact_view(start=pos, end=s.length()).to_owned().find(needle) {
      Some(rel) => {
        count += 1
        pos = pos + rel + needle.length()
      }
      None => break
    }
  }
  count
}

///|
test "web load_gltf loads skin4/skin8 fixtures from Url, Bytes and Blob with working pose" {
  ld_setup()
  let url = "https://local.test/skin4-normalized.glb"
  ld_set_route(
    url, 200, @gltf.fixture_skin4_normalized, "model/gltf-binary", "", -1, -1,
  )
  ld_set_route(
    "https://local.test/skin8-interleaved.glb", 200, @gltf.fixture_skin8_interleaved,
    "model/gltf-binary", "", -1, -1,
  )
  let cases : Array[(@web.GltfSource, Int32, Int32)] = [
    (@web.GltfSource::Url(url), 2, 2),
    (@web.GltfSource::Bytes(@gltf.fixture_skin4_normalized), 2, 2),
    (
      @web.GltfSource::Blob(gltf_fake_blob(@gltf.fixture_skin8_interleaved)),
      1,
      2,
    ),
    (@web.GltfSource::Bytes(@gltf.fixture_skin8_interleaved), 1, 2),
  ]
  for pair in cases {
    let (engine, _) = ld_new_engine(0L)
    let done : Array[@core.AssetContainer] = []
    let errs : Array[String] = []
    @web.load_gltf(engine, pair.0, on_done=fn(c) { done.push(c) }, on_error=fn(
      e,
    ) {
      errs.push(@core.decode_error(e))
    })
    assert_eq(errs, [])
    assert_eq(done.length(), 1)
    let container = done[0]
    assert_eq(container.animation_groups.length(), pair.1)
    let scene = ld_scene_on(engine)
    try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
    assert_eq(scene.meshes.length(), pair.2)
    // First clip autoplays, others start stopped (upstream createAnimationGroups).
    assert_true(container.animation_groups[0].is_playing)
    for i in 1..<container.animation_groups.length() {
      assert_false(container.animation_groups[i].is_playing)
    }
    // Seek clip 0 to half and verify pose evaluation runs without error.
    @core.go_to_frame(container.animation_groups[0], 30.0)
    assert_true(container.animation_groups[0].current_time > 0.0)
  }
  assert_true(ld_fetch_url(0) == url)
}

///|
test "web load_gltf animation validation failures call on_error once and roll back" {
  let bads = [
    (
      @gltf.fixture_anim_error_rotation_arity, "glTF: animation output has the wrong component count for its target path",
    ),
    (
      @gltf.fixture_anim_error_cubic_layout, "glTF: animation output length does not match its sampler input and interpolation",
    ),
    (
      @gltf.fixture_anim_error_nonmonotonic_input, "glTF: animation input times must be finite and monotonically increasing",
    ),
    (
      @gltf.fixture_anim_error_weights_arity, "glTF: morph weight animation output must be SCALAR",
    ),
  ]
  for pair in bads {
    ld_setup()
    let url = "https://local.test/bad-anim.glb"
    ld_set_route(url, 200, pair.0, "model/gltf-binary", "", -1, -1)
    let (engine, mock) = ld_new_engine(0L)
    mock.set_on_submitted_work_done(@mock.MockOutcome::Ok)
    let done = Ref::{ val: 0, }
    let errs : Array[String] = []
    @web.load_gltf(
      engine,
      @web.GltfSource::Url(url),
      on_done=fn(_) { done.val = done.val + 1 },
      on_error=fn(e) { errs.push(@core.decode_error(e)) },
    )
    assert_eq(done.val, 0)
    assert_eq(errs, ["validation: " + pair.1])
    let before_destroy = s8w_count_substr(mock.log(), "buffer_destroy")
    @core.flush_gpu_retirements(engine)
    let after_destroy = s8w_count_substr(mock.log(), "buffer_destroy")
    assert_true(after_destroy - before_destroy >= 5)
  }
}
