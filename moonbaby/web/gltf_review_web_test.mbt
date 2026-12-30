// Black-box web loader tests for cleanup after partial direct texture uploads
// and after ORM composites complete.

///|
fn gwr_doc(material_json : String) -> Bytes {
  gltf_doc(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}],\"materials\":[" +
    material_json +
    "],\"textures\":[{\"source\":0},{\"source\":1},{\"source\":2}]," +
    "\"images\":[" +
    "{\"uri\":\"data:image/png;base64,AAAA\",\"mimeType\":\"image/png\"}," +
    "{\"uri\":\"data:image/png;base64,AAAA\",\"mimeType\":\"image/png\"}," +
    "{\"uri\":\"data:image/png;base64,AAAA\",\"mimeType\":\"image/png\"}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}]," +
    "\"bufferViews\":[{\"byteLength\":36}]," +
    "\"buffers\":[{\"byteLength\":36,\"uri\":\"data:application/octet-stream;base64," +
    gltf_data_uri_buf() +
    "\"}]}",
  )
}

///|
test "web loader releases partially uploaded direct textures and composites on failure" {
  // 1. Second direct image fails after the first image was uploaded into `textures`.
  ld_setup()
  let (e1, m1) = ld_new_engine(0L)
  gltf_install_2d("")
  ld_set_bmp_size(2, 2)
  let bstart = ld_bitmap_count()
  ld_fail_bitmap_call(bstart + 1)
  let errs1 : Array[String] = []
  @web.load_gltf(
    e1,
    @web.GltfSource::Bytes(
      gwr_doc(
        "{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0}},\"normalTexture\":{\"index\":1}}",
      ),
    ),
    on_done=fn(_) { abort("case 1 unexpectedly succeeded") },
    on_error=fn(e) { errs1.push(@core.decode_error(e)) },
  )
  assert_eq(errs1.length(), 1)
  assert_true(errs1[0].contains("bitmap decode failed"))
  assert_true(m1.log().contains("texture_destroy"))

  // 2. BaseColor image + separate MR/occlusion composite complete, then material
  // factor validation fails -> both the composite map and `textures` map are non-empty.
  ld_setup()
  gltf_install_2d("")
  ld_set_bmp_size(2, 2)
  let (e2, m2) = ld_new_engine(0L)
  let errs2 : Array[String] = []
  @web.load_gltf(
    e2,
    @web.GltfSource::Bytes(
      gwr_doc(
        "{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":2},\"baseColorFactor\":[1,2],\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1}}",
      ),
    ),
    on_done=fn(_) { abort("case 2 unexpectedly succeeded") },
    on_error=fn(e) { errs2.push(@core.decode_error(e)) },
  )
  assert_eq(errs2.length(), 1)
  assert_true(errs2[0].contains("4 components"))
  @core.drain_gpu_retirements(e2)
  assert_true(m2.log().contains("texture_destroy"))
  assert_true(m2.log().contains("buffer_destroy"))

  // 3. BaseColor image uploads first; ORM composite draw fails -> `textures` map
  // (containing the uploaded baseColor image) is released by the ORM error path.
  ld_setup()
  gltf_install_2d("draw-fail")
  ld_set_bmp_size(2, 2)
  let (e3, m3) = ld_new_engine(0L)
  let errs3 : Array[String] = []
  @web.load_gltf(
    e3,
    @web.GltfSource::Bytes(
      gwr_doc(
        "{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":2},\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1}}",
      ),
    ),
    on_done=fn(_) { abort("case 3 unexpectedly succeeded") },
    on_error=fn(e) { errs3.push(@core.decode_error(e)) },
  )
  assert_eq(errs3.length(), 1)
  assert_true(errs3[0].contains("draw boom"))
  assert_true(m3.log().contains("texture_destroy"))

  // 4. Composite image request lookup fails inside load_gltf_orm_list (KTX2 MR
  // whose source image has no uri/bufferView) while baseColor `textures` non-empty.
  ld_setup()
  gltf_install_2d("")
  ld_set_bmp_size(2, 2)
  let (e4, m4) = ld_new_engine(0L)
  let errs4 : Array[String] = []
  let bad_comp_doc = gltf_doc(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":2},\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1}}]," +
    "\"textures\":[{\"extensions\":{\"KHR_texture_basisu\":{\"source\":0}}},{\"source\":1},{\"source\":2}]," +
    "\"images\":[{\"mimeType\":\"image/ktx2\"},{\"uri\":\"data:image/png;base64,AAAA\"},{\"uri\":\"data:image/png;base64,AAAA\"}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}]," +
    "\"bufferViews\":[{\"byteLength\":36}]," +
    "\"buffers\":[{\"byteLength\":36,\"uri\":\"data:application/octet-stream;base64," +
    gltf_data_uri_buf() +
    "\"}]}",
  )
  // texture_source_info(image_request_for) resolves image 0 from bufferView/uri;
  // image 0 has neither so load_gltf_orm_list image_request_for returns Err.
  @web.load_gltf(
    e4,
    @web.GltfSource::Bytes(bad_comp_doc),
    on_done=fn(_) { abort("case 4 unexpectedly succeeded") },
    on_error=fn(e) { errs4.push(@core.decode_error(e)) },
  )
  assert_eq(errs4.length(), 1)
  assert_true(errs4[0].contains("neither bufferView nor uri"))
  assert_true(m4.log().contains("texture_destroy"))

  // 5. The actual bad-light fixture now contains a real baseColor texture:
  // geometry + texture + material exist before light validation fails.
  ld_setup()
  gltf_install_2d("")
  ld_set_bmp_size(2, 2)
  let (e5, m5) = ld_new_engine(0L)
  let errs5 : Array[String] = []
  gltf_load_bytes(e5, @gltf.fixture_bad_light, [], errs5)
  assert_true(errs5[errs5.length() - 1].contains("invalid light type area"))
  @core.drain_gpu_retirements(e5)
  assert_true(m5.log().contains("texture_destroy"))
  assert_true(m5.log().contains("buffer_destroy"))

  defer ld_restore()
}
