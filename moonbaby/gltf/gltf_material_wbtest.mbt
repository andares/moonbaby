// White-box coverage for glTF image requests, sampler descriptors, channel
// wrapping and PBR material assembly branches.

///|
fn wbm_engine(mock : @mock.MockBackend) -> @core.EngineContext {
  let res : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { res.val = Some(e) },
    on_error=fn(_) { abort("wbm engine failed") },
  )
  res.val.unwrap()
}

///|
fn wbm_tex(engine : @core.EngineContext) -> @texture.Texture2D {
  try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(b"\xff\xff\xff\xff"),
    1,
    1,
  )
}

///|
fn wbm_texmap(engine : @core.EngineContext) -> Map[String, @texture.Texture2D] {
  let t = wbm_tex(engine)
  Map([
    ("0:1:0", t),
    ("0:0:0", t),
    ("1:1:0", t),
    ("1:0:0", t),
    ("2:0:0", t),
    ("3:1:0", t),
    ("4:0:0", t),
    ("5:1:0", t),
    ("6:0:0", t),
    ("7:1:0", t),
    ("8:0:0", t),
    ("9:1:0", t),
    ("10:0:0", t),
    ("0:0:1", t),
    ("1:0:1", t),
  ])
}

///|
test "gltf color helpers, image requests and sampler descriptors" {
  // Color/byte helpers.
  assert_eq(linear_to_srgb_byte(-1.0), 0)
  assert_eq(linear_to_srgb_byte(2.0), 255)
  assert_eq(linear_to_srgb_byte(0.001), 3)
  assert_eq(linear_to_srgb_byte(0.5), 188)
  assert_eq(clamp_byte(-1.0), 0)
  assert_eq(clamp_byte(2.0), 255)
  assert_eq(clamp_byte(0.5), 128)
  assert_eq(
    field_num_opt_local(Map([("a", Json::string("x"))]), "a") catch {
      _ => Some(-1.0)
    },
    Some(-1.0),
  )
  assert_eq(
    field_num_opt_local(Map([("a", Json::number(2.0))]), "a") catch {
      _ => None
    },
    Some(2.0),
  )
  let fnum_missing = field_num_opt_local(Map([]), "a") catch {
    _ => abort("expected none")
  }
  assert_true(fnum_missing is None)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = color3_of_value(Json::array([Json::number(1.0)]), "c3")
      },
      "3 components",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = color4_of_value(Json::array([Json::number(1.0)]), "c4")
      },
      "4 components",
    ),
  )
  let _ = color3_of_value(
    Json::array([Json::number(0.1), Json::number(0.2), Json::number(0.3)]),
    "c3",
  )
  let _ = color4_of_value(
    Json::array([
      Json::number(0.1),
      Json::number(0.2),
      Json::number(0.3),
      Json::number(0.4),
    ]),
    "c4",
  )

  // image_request_for branches.
  let mock = @mock.MockBackend::new()
  let engine = wbm_engine(mock)
  let doc = wb_glb(
    "{\"images\":[{\"bufferView\":0},{\"uri\":\"data:;base64,AQID\"},{\"uri\":\"ext.png\"},{\"mimeType\":\"image/webp\",\"uri\":\"a.webp\"},{\"bufferView\":0}],\"bufferViews\":[{\"byteLength\":2}],\"textures\":[{\"source\":0},{\"extensions\":{\"KHR_texture_basisu\":{\"source\":1}}},{\"extensions\":{\"EXT_texture_webp\":{\"source\":2}}},{\"source\":3},{\"extensions\":{\"KHR_texture_basisu\":{}}},{\"extensions\":{}}]}",
    wb_b([1, 2]),
  )
  let req0 = image_request_for(doc, 0, true, false)
  assert_eq(req0.mime_type, "image/png")
  assert_true(req0.bytes is Some(_))
  let req_ktx_default = image_request_for(doc, 0, false, true)
  assert_eq(req_ktx_default.mime_type, "image/ktx2")
  let req_data = image_request_for(doc, 1, false, false)
  assert_eq(req_data.bytes.unwrap().length(), 3)
  let req_ext = image_request_for(doc, 2, true, false)
  assert_eq(req_ext.uri, Some("ext.png"))
  assert_eq(image_request_for(doc, 3, false, false).mime_type, "image/webp")
  let doc_bad_img = wb_doc("{\"images\":[{}]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = image_request_for(doc_bad_img, 0, false, false)
      },
      "neither bufferView nor uri",
    ),
  )
  assert_eq(texture_source_info(doc, 0), (0, false))
  assert_eq(texture_source_info(doc, 1), (1, true))
  assert_eq(texture_source_info(doc, 2), (2, false))
  assert_eq(texture_source_info(doc, 3), (3, false))
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = texture_source_info(doc, 4) },
      "missing integer source",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = texture_source_info(doc, 5) },
      "no source image",
    ),
  )

  // Sampler descriptor branches: defaults, wraps, filters, errors.
  let sd = wb_doc(
    "{\"textures\":[{},{\"sampler\":0},{\"sampler\":1},{\"sampler\":2}],\"samplers\":[" +
    "{\"wrapS\":33071,\"wrapT\":33648,\"magFilter\":9728,\"minFilter\":9728}," +
    "{\"wrapS\":33648,\"wrapT\":33071,\"magFilter\":9729,\"minFilter\":9984}," +
    "{\"wrapS\":10497,\"wrapT\":10497,\"magFilter\":9729,\"minFilter\":9985}," +
    "{\"magFilter\":9729,\"minFilter\":9729}]}",
  )
  let d0 = gltf_sampler_descriptor(sd, 0)
  assert_eq(d0.mag_filter, @gpu.FilterMode::Linear)
  assert_eq(d0.max_anisotropy, 4)
  let d1 = gltf_sampler_descriptor(sd, 1)
  assert_eq(d1.address_mode_u, @gpu.AddressMode::ClampToEdge)
  assert_eq(d1.address_mode_v, @gpu.AddressMode::MirrorRepeat)
  assert_eq(d1.mag_filter, @gpu.FilterMode::Nearest)
  assert_eq(d1.min_filter, @gpu.FilterMode::Nearest)
  assert_eq(d1.lod_max_clamp, 0.0)
  assert_eq(d1.max_anisotropy, 1)
  let d2 = gltf_sampler_descriptor(sd, 2)
  assert_eq(d2.mipmap_filter, @gpu.MipmapFilterMode::Nearest)
  assert_eq(d2.max_anisotropy, 1)
  let d3 = gltf_sampler_descriptor(sd, 3)
  assert_eq(d3.lod_max_clamp, 32.0)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = gltf_sampler_descriptor(
          wb_doc("{\"textures\":[{\"sampler\":0}]}"),
          0,
        )
      },
      "missing samplers",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = gltf_sampler_descriptor(
          wb_doc("{\"textures\":[{\"sampler\":3}],\"samplers\":[{}]}"),
          0,
        )
      },
      "out of range",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = gltf_sampler_descriptor(
          wb_doc("{\"textures\":[{\"sampler\":0}],\"samplers\":[5]}"),
          0,
        )
      },
      "expected object",
    ),
  )
  let _ = gltf_sampler_for_texture(engine, sd, 1)
  let _ = default_gltf_sampler(engine)
}

///|
test "channel_from_info transform branches and texture wrapping" {
  let mock = @mock.MockBackend::new()
  let engine = wbm_engine(mock)
  let textures = wbm_texmap(engine)
  let doc = wb_glb(
    "{\"textures\":[{\"source\":0},{\"source\":1,\"extensions\":{\"KHR_texture_basisu\":{\"source\":0}}}],\"images\":[{\"bufferView\":0},{\"uri\":\"x\"}],\"bufferViews\":[{\"byteLength\":1}]}",
    wb_b([1]),
  )
  assert_true(channel_from_info(engine, doc, None, true, textures) is None)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = channel_from_info(
          engine,
          doc,
          Some(Json::number(1.0)),
          true,
          textures,
        )
      },
      "must be an object",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = channel_from_info(
          engine,
          doc,
          Some(Json::object(Map([]))),
          true,
          textures,
        )
      },
      "missing integer index",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = channel_from_info(
          engine,
          doc,
          Some(Json::object(Map([("index", Json::number(9.0))]))),
          true,
          textures,
        )
      },
      "out of range",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = channel_from_info(
          engine,
          doc,
          Some(Json::object(Map([("index", Json::number(0.0))]))),
          true,
          Map([]),
        )
      },
      "missing uploaded texture",
    ),
  )
  let info = fn() {
    Some(
      Json::object(
        Map([
          ("index", Json::number(1.0)),
          ("texCoord", Json::number(1.0)),
          (
            "extensions",
            Json::object(
              Map([
                (
                  "KHR_texture_transform",
                  Json::object(
                    Map([
                      (
                        "scale",
                        Json::array([Json::number(2.0), Json::number(3.0)]),
                      ),
                      (
                        "offset",
                        Json::array([Json::number(0.25), Json::number(0.5)]),
                      ),
                      ("rotation", Json::number(0.5)),
                      ("texCoord", Json::number(0.0)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    )
  }
  let ch = channel_from_info(engine, doc, info(), false, textures).unwrap()
  assert_eq(ch.tex_index, 1)
  assert_eq(ch.tex_coord, 0)
  assert_true(ch.has_tx)
  assert_eq(ch.texture.u_scale, Some(2.0))
  let info_bad_scale = Some(
    Json::object(
      Map([
        ("index", Json::number(0.0)),
        (
          "extensions",
          Json::object(
            Map([
              (
                "KHR_texture_transform",
                Json::object(Map([("scale", Json::array([Json::number(1.0)]))])),
              ),
            ]),
          ),
        ),
      ]),
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = channel_from_info(engine, doc, info_bad_scale, true, textures)
      },
      "2 components",
    ),
  )
  let info_bad_offset = Some(
    Json::object(
      Map([
        ("index", Json::number(0.0)),
        (
          "extensions",
          Json::object(
            Map([
              (
                "KHR_texture_transform",
                Json::object(
                  Map([("offset", Json::array([Json::number(1.0)]))]),
                ),
              ),
            ]),
          ),
        ),
      ]),
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = channel_from_info(engine, doc, info_bad_offset, true, textures)
      },
      "offset must have 2",
    ),
  )
  let info_missing_idx = Some(
    Json::object(
      Map([
        ("index", Json::number(0.0)),
        (
          "extensions",
          Json::object(
            Map([
              (
                "KHR_texture_transform",
                Json::object(Map([("rotation", Json::string("x"))])),
              ),
            ]),
          ),
        ),
      ]),
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = channel_from_info(engine, doc, info_missing_idx, true, textures)
      },
      "expected number for rotation",
    ),
  )
  // No rotation/scale/offset: inherits base and has_tx=false.
  let info_plain = Some(Json::object(Map([("index", Json::number(0.0))])))
  let plain = channel_from_info(engine, doc, info_plain, true, textures).unwrap()
  assert_false(plain.has_tx)
  assert_eq(plain.texture.u_scale, Some(1.0))
  // Extensions present without KHR_texture_transform.
  let ext_other = Json::object(Map([("OTHER", Json::empty_object())]))
  let info_other_ext = Some(
    Json::object(Map([("index", Json::number(0.0)), ("extensions", ext_other)])),
  )
  assert_false(
    channel_from_info(engine, doc, info_other_ext, true, textures).unwrap().has_tx,
  )
  // Zero rotation does not count as transform.
  let info_rot0 = Some(
    Json::object(
      Map([
        ("index", Json::number(0.0)),
        (
          "extensions",
          Json::object(
            Map([
              (
                "KHR_texture_transform",
                Json::object(Map([("rotation", Json::number(0.0))])),
              ),
            ]),
          ),
        ),
      ]),
    ),
  )
  assert_false(
    channel_from_info(engine, doc, info_rot0, true, textures).unwrap().has_tx,
  )
}

///|
fn wbm_mat_doc(raw : String) -> GltfDocument {
  wb_glb(
    "{\"materials\":[" +
    raw +
    "],\"textures\":[" +
    "{\"source\":0},{\"source\":1},{\"source\":2},{\"source\":3},{\"source\":4}," +
    "{\"source\":5},{\"source\":6},{\"source\":7},{\"source\":8},{\"source\":9}]," +
    "\"images\":[" +
    "{\"bufferView\":0},{\"bufferView\":0},{\"bufferView\":0},{\"bufferView\":0},{\"bufferView\":0}," +
    "{\"bufferView\":0},{\"bufferView\":0},{\"bufferView\":0},{\"bufferView\":0},{\"bufferView\":0}]," +
    "\"bufferViews\":[{\"byteLength\":4}]}",
    wb_b([1, 2, 3, 4]),
  )
}

///|
test "build_gltf_material full PBR assembly branches" {
  let mock = @mock.MockBackend::new()
  let engine = wbm_engine(mock)
  let textures = wbm_texmap(engine)
  let comps : Map[Int32, @texture.Texture2D] = Map([(0, wbm_tex(engine))])
  let mat = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"name\":\"M\",\"doubleSided\":true,\"alphaMode\":\"BLEND\"," +
      "\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0,\"texCoord\":1,\"extensions\":{\"KHR_texture_transform\":{\"scale\":[2,1]}}}," +
      "\"baseColorFactor\":[0.5,0.25,0.125,0.75],\"metallicRoughnessTexture\":{\"index\":1,\"texCoord\":1,\"extensions\":{\"KHR_texture_transform\":{\"scale\":[3,1],\"offset\":[0.25,0.5],\"rotation\":0.1}}}," +
      "\"metallicFactor\":0.3,\"roughnessFactor\":0.7}," +
      "\"normalTexture\":{\"index\":2,\"scale\":0.5,\"texCoord\":1}," +
      "\"emissiveTexture\":{\"index\":3,\"texCoord\":1},\"emissiveFactor\":[0.2,0.4,0.6]," +
      "\"occlusionTexture\":{\"index\":4,\"texCoord\":1}," +
      "\"extensions\":{\"KHR_materials_unlit\":{}}}",
    ),
    0,
    textures,
    comps,
  )
  match mat {
    @material.Material::Pbr(p) => {
      assert_eq(p.name, Some("M"))
      assert_true(p.double_sided)
      assert_true(p.alpha_blend)
      assert_eq(p.alpha, 0.75)
      assert_true(p._unlit)
      assert_true(p.base_color_texture is Some(_))
      assert_true(p.base_color_factor is Some(_))
      assert_true(p.normal_texture is Some(_))
      assert_eq(p.normal_texture_scale, 0.5)
      assert_true(p.emissive_texture is Some(_))
      assert_true(p.orm_texture is Some(_))
      assert_eq(p._uv2_mask, Some(1 | 2 | 4 | 8 | 32))
      assert_true(p._has_uv_tx)
      assert_true(p._emissive_color is Some(_))
      assert_true(p.occlusion_texture is Some(_))
      let orm = p.orm_texture.unwrap()
      assert_eq(orm.u_scale, Some(3.0))
      assert_eq(orm.v_scale, Some(1.0))
      assert_eq(orm.u_offset, Some(0.25))
      assert_eq(orm.v_offset, Some(0.5))
      assert_eq(orm.u_ang, Some(0.1))
      assert_eq(orm._has_tx, Some(true))
      assert_eq(orm._tex_coord, Some(1))
      assert_true(
        physical_equal(
          orm.sampler,
          gltf_sampler_for_texture(engine, wbm_mat_doc("{}"), 0),
        ),
      )
    }
    _ => assert_true(false)
  }
  // No base texture, no mr, no occlusion: factor textures.
  let mat2 = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"pbrMetallicRoughness\":{\"baseColorFactor\":[1,1,1,1],\"metallicFactor\":0.2,\"roughnessFactor\":0.4},\"alphaMode\":\"MASK\",\"alphaCutoff\":0.25}",
    ),
    0,
    textures,
    Map([]),
  )
  match mat2 {
    @material.Material::Pbr(p) => {
      assert_true(p.base_color_texture is Some(_))
      assert_eq(p.occlusion_strength, 0.0)
      assert_eq(p.occlusion_tex_coord, 0)
      assert_true(p._alpha_cut_off == Some(0.25))
      assert_true(p.normal_texture_scale == 1.0)
    }
    _ => assert_true(false)
  }
  // Occlusion on UV2 with no MR: factor ORM + occlusion texture.
  let mat3 = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"occlusionTexture\":{\"index\":2,\"texCoord\":1},\"emissiveFactor\":[1,1,1]}",
    ),
    0,
    textures,
    Map([]),
  )
  match mat3 {
    @material.Material::Pbr(p) => {
      assert_eq(p._uv2_mask, Some(32))
      assert_true(p.occlusion_texture is Some(_))
      assert_true(p.emissive_texture is None)
      assert_true(p._emissive_color is Some(_))
    }
    _ => assert_true(false)
  }
  // Occlusion with MR same texture index / different index; composite suppressing occlusion texture.
  let mat4 = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":0}}",
    ),
    0,
    textures,
    Map([]),
  )
  match mat4 {
    @material.Material::Pbr(p) => {
      assert_true(p.orm_texture is Some(_))
      assert_true(p.occlusion_texture is None)
    }
    _ => assert_true(false)
  }
  let mat5 = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1}}",
    ),
    0,
    textures,
    Map([]),
  )
  match mat5 {
    @material.Material::Pbr(p) => assert_true(p.occlusion_texture is Some(_))
    _ => assert_true(false)
  }
  let mat6 = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1}}",
    ),
    0,
    textures,
    comps,
  )
  match mat6 {
    @material.Material::Pbr(p) => assert_true(p.occlusion_texture is None)
    _ => assert_true(false)
  }
  // Emissive strength extension and defaults; unlit present with no textures; emissive all-one + texture skips.
  let mat7 = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"emissiveFactor\":[0.5,0.5,0.5],\"extensions\":{\"KHR_materials_emissive_strength\":{\"emissiveStrength\":2.0}}}",
    ),
    0,
    textures,
    Map([]),
  )
  match mat7 {
    @material.Material::Pbr(p) =>
      assert_true(
        p._emissive_color == Some(@math.Color3::{ r: 1.0, g: 1.0, b: 1.0, }),
      )
    _ => assert_true(false)
  }
  let mat8 = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"emissiveTexture\":{\"index\":0},\"emissiveFactor\":[1,1,1],\"extensions\":{\"KHR_materials_emissive_strength\":{}}}",
    ),
    0,
    textures,
    Map([]),
  )
  match mat8 {
    @material.Material::Pbr(p) =>
      assert_true(
        p._emissive_color == Some(@math.Color3::{ r: 1.0, g: 1.0, b: 1.0, }),
      )
    _ => assert_true(false)
  }
  let mat9 = build_gltf_material(
    engine,
    wbm_mat_doc("{}"),
    0,
    textures,
    Map([]),
  )
  match mat9 {
    @material.Material::Pbr(p) =>
      assert_true(p.emissive_texture is None && p._emissive_color is None)
    _ => assert_true(false)
  }
  let mat10 = build_gltf_material(
    engine,
    wbm_mat_doc("{\"occlusionTexture\":{\"index\":2}}"),
    0,
    textures,
    Map([]),
  )
  match mat10 {
    @material.Material::Pbr(p) =>
      assert_true(p.orm_texture is Some(_) && p.occlusion_texture is None)
    _ => assert_true(false)
  }
  // Occlusion-only transform must enable the UV-transform path even when MR
  // itself has no transform.
  let mat11 = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":0,\"extensions\":{\"KHR_texture_transform\":{\"scale\":[2,2]}}}}",
    ),
    0,
    textures,
    Map([]),
  )
  match mat11 {
    @material.Material::Pbr(p) => {
      assert_true(p._has_uv_tx)
      assert_true(p.occlusion_texture is Some(_))
    }
    _ => assert_true(false)
  }
  let mat12 = build_gltf_material(
    engine,
    wbm_mat_doc(
      "{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1,\"extensions\":{\"KHR_texture_transform\":{\"scale\":[4,1]}}}}",
    ),
    0,
    textures,
    comps,
  )
  match mat12 {
    @material.Material::Pbr(p) => {
      let occ = p.occlusion_texture.unwrap()
      assert_eq(occ.u_scale, Some(4.0))
      assert_true(physical_equal(occ.texture, comps.get(0).unwrap().texture))
    }
    _ => assert_true(false)
  }
  let _ = default_material(engine, Map([]))

  // Material definition error branches.
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_material(
          engine,
          wbm_mat_doc("{\"pbrMetallicRoughness\":{\"baseColorTexture\":5}}"),
          0,
          textures,
          Map([]),
        )
      },
      "textureInfo must be an object",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_material(
          engine,
          wbm_mat_doc("{\"pbrMetallicRoughness\":{\"baseColorFactor\":[1,2]}}"),
          0,
          textures,
          Map([]),
        )
      },
      "4 components",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_material(
          engine,
          wbm_mat_doc("{\"emissiveFactor\":[1,2]}"),
          0,
          textures,
          Map([]),
        )
      },
      "3 components",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_material(
          engine,
          wbm_mat_doc("{\"pbrMetallicRoughness\":{\"metallicFactor\":\"x\"}}"),
          0,
          textures,
          Map([]),
        )
      },
      "expected number",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_material(
          engine,
          wbm_mat_doc("{\"normalTexture\":{\"index\":0,\"scale\":\"x\"}}"),
          0,
          textures,
          Map([]),
        )
      },
      "expected number",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_material(
          engine,
          wbm_mat_doc(
            "{\"extensions\":{\"KHR_materials_emissive_strength\":{\"emissiveStrength\":\"x\"}}}",
          ),
          0,
          textures,
          Map([]),
        )
      },
      "expected number",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_material(
          engine,
          wbm_mat_doc("{\"extensions\":\"x\"}"),
          0,
          textures,
          Map([]),
        )
      },
      "expected object",
    ),
  )
}

///|
test "collect image/ORM requests and material slot branches" {
  // Active materials, dedup and ORM composite requests.
  let doc2 = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0},\"metallicRoughnessTexture\":{\"index\":1}},\"normalTexture\":{\"index\":2},\"occlusionTexture\":{\"index\":3},\"emissiveTexture\":{\"index\":0}}]," +
    "\"textures\":[{\"source\":0},{\"source\":1},{\"extensions\":{\"EXT_texture_webp\":{\"source\":2}}},{\"source\":3}]," +
    "\"images\":[{\"uri\":\"a.png\"},{\"uri\":\"b.png\"},{\"uri\":\"c.webp\"},{\"uri\":\"d.png\"}]}",
    Bytes::make(36, b'\x00'),
  )
  let reqs2 = collect_image_requests(doc2)
  // Distinct MR/occ images come from the ORM composite, not direct uploads.
  assert_eq(reqs2.length(), 2)
  assert_true(reqs2[0].key == "0:1:0" && reqs2[1].key == "2:0:0")
  let comps = collect_orm_composite_requests(doc2)
  assert_eq(comps.length(), 1)
  // Same MR/occ image => no composite.
  let doc3 = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1}}]," +
    "\"textures\":[{\"source\":0},{\"source\":0}],\"images\":[{\"uri\":\"a.png\"}]}",
    Bytes::make(36, b'\x00'),
  )
  assert_eq(collect_orm_composite_requests(doc3).length(), 0)
  let bad_doc = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":5}}],\"textures\":[],\"images\":[]}",
    Bytes::make(36, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = collect_image_requests(bad_doc) },
      "textureInfo must be an object",
    ),
  )
  let bad_orm = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":5}}]}",
    Bytes::make(36, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = collect_orm_composite_requests(bad_orm)
      },
      "textureInfo must be an object",
    ),
  )
  let bad_occ = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"materials\":[{\"occlusionTexture\":5}]}",
    Bytes::make(36, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = collect_orm_composite_requests(bad_occ)
      },
      "textureInfo must be an object",
    ),
  )
}

///|
test "collect image/ORM request skip and error branches" {
  // Two primitives reference the same material (dedup) and an inactive material follows.
  let doc = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":1},{\"attributes\":{\"POSITION\":0},\"material\":1},{\"attributes\":{\"POSITION\":0}}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":0}},{\"occlusionTexture\":{\"index\":1}}]," +
    "\"textures\":[{\"source\":0},{\"source\":1}],\"images\":[{\"uri\":\"a.png\"},{\"uri\":\"b.png\"}]}",
    Bytes::make(36, b'\x00'),
  )
  assert_eq(active_material_indices(doc).length(), 1)
  assert_eq(collect_image_requests(doc).length(), 1)
  let no_tex = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"materials\":[{}],\"textures\":[],\"images\":[]}",
    Bytes::make(36, b'\x00'),
  )
  assert_eq(collect_image_requests(no_tex).length(), 0)
  // ORM: inactive material skipped; one-sided pairs hit the fallback arm; non-object occ errors.
  let orm_doc = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":1}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1}},{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}}}]," +
    "\"textures\":[{\"source\":0},{\"source\":1}],\"images\":[{\"uri\":\"a.png\"},{\"uri\":\"b.png\"}]}",
    Bytes::make(36, b'\x00'),
  )
  assert_eq(collect_orm_composite_requests(orm_doc).length(), 0)
  let occ_bad = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]," +
    "\"materials\":[{\"occlusionTexture\":5}]}",
    Bytes::make(36, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = collect_orm_composite_requests(occ_bad)
      },
      "textureInfo must be an object",
    ),
  )
}
