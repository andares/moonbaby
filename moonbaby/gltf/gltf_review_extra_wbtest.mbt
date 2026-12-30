// White-box regression tests for S6 review completion (composite ownership,
// occlusion strength, UV2 occlusion bindings and upstream emissive semantics).

///|
fn wgre_mat_doc(material_json : String) -> GltfDocument {
  wb_glb(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}],\"materials\":[" +
    material_json +
    "],\"textures\":[{\"source\":0},{\"source\":1},{\"source\":2}]," +
    "\"images\":[{\"bufferView\":0},{\"bufferView\":0},{\"bufferView\":0}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]}",
    Bytes::make(36, b'\x00'),
  )
}

///|
test "distinct MR and occlusion images skip direct upload and bind only the composite" {
  let mock = @mock.MockBackend::new()
  let engine = wbm_engine(mock)
  let comp_tex = wbm_tex(engine)
  let doc = wgre_mat_doc(
    "{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":2},\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1}}",
  )
  // No composite request when material index differs, and normal/baseColor are unaffected.
  let all_reqs = collect_image_requests(doc)
  let mut has_base = false
  for r in all_reqs {
    assert_false(r.key.has_prefix("0:"))
    assert_false(r.key.has_prefix("1:"))
    if r.key.has_prefix("2:") {
      has_base = true
    }
  }
  assert_true(has_base)

  let comps : Map[Int32, @texture.Texture2D] = Map([(0, comp_tex)])
  let base_only : Map[String, @texture.Texture2D] = Map([
    ("2:1:0", wbm_tex(engine)),
  ])
  let mat = build_gltf_material(engine, doc, 0, base_only, comps)
  match mat {
    @material.Material::Pbr(p) => {
      let orm = p.orm_texture.unwrap()
      assert_true(physical_equal(orm.texture, comp_tex.texture))
      assert_true(p.occlusion_texture is None)
      assert_eq(p.occlusion_strength, 1.0)
      assert_eq(p.metallic_factor, 1.0)
      assert_true(p.base_color_texture is Some(_))
    }
    _ => assert_true(false)
  }

  // UV2 occlusion on composite + fractional strength + independent transform.
  let uv2_doc = wgre_mat_doc(
    "{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1,\"texCoord\":1,\"strength\":0.35,\"extensions\":{\"KHR_texture_transform\":{\"scale\":[2,3],\"texCoord\":1}}}}",
  )
  let uv2_mat = build_gltf_material(engine, uv2_doc, 0, Map([]), comps)
  match uv2_mat {
    @material.Material::Pbr(p) => {
      assert_eq(p.occlusion_strength, 0.35)
      assert_eq(p.occlusion_tex_coord, 1)
      let occ = p.occlusion_texture.unwrap()
      assert_true(physical_equal(occ.texture, comp_tex.texture))
      assert_eq(occ.u_scale, Some(2.0))
      assert_eq(occ.v_scale, Some(3.0))
      assert_true((p._uv2_mask.unwrap() & 32) != 0)
      assert_true(p._has_uv_tx)
      let feats = @material.pbr_material_features(p)
      assert_true((feats.features & @material.PBR_HAS_OCCLUSION) != 0)
      assert_true(
        (feats.features2 & @material.PBR2_HAS_REFLECTANCE_FACTORS) != 0,
      )
      assert_true((feats.features2 & @material.PBR2_HAS_UV_TRANSFORM) != 0)
      let shader = @material.compose_pbr_shader(
        feats.features,
        feats.features2,
        2,
        "",
        mesh_features=@material.MSH_HAS_UV2,
        uv2_mask=32,
      )
      assert_true(
        shader.fragment_wgsl.contains(
          "textureSample(occlusionTexture, occlusionSampler_, occlUV)",
        ),
      )
      assert_true(shader.fragment_wgsl.contains("material.occlusionStrength"))
    }
    _ => assert_true(false)
  }

  // Zero occlusion strength disables AO sampling entirely.
  let zero_doc = wgre_mat_doc(
    "{\"occlusionTexture\":{\"index\":1,\"texCoord\":1,\"strength\":0.0}}",
  )
  let zero_mat = build_gltf_material(engine, zero_doc, 0, Map([]), comps)
  match zero_mat {
    @material.Material::Pbr(p) => {
      assert_eq(p.occlusion_strength, 0.0)
      assert_true(p.occlusion_texture is None)
      let feats = @material.pbr_material_features(p)
      assert_eq(feats.features & @material.PBR_HAS_OCCLUSION, 0)
      assert_eq(feats.features2 & @material.PBR2_HAS_REFLECTANCE_FACTORS, 0)
    }
    _ => assert_true(false)
  }
}

///|
test "normal scale without other extensions activates normal scale feature" {
  let mock = @mock.MockBackend::new()
  let engine = wbm_engine(mock)
  let base = wbm_tex(engine)
  let key = image_texture_key(2, true, false)
  let normal_key = image_texture_key(2, false, false)
  let textures : Map[String, @texture.Texture2D] = Map([
    (key, base),
    (normal_key, base),
  ])
  let doc = wgre_mat_doc(
    "{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":2}},\"normalTexture\":{\"index\":2,\"scale\":0.4}}",
  )
  // Key for normal slot is image 2 linear (0); base slot is sRGB (1).
  let normal_tex = wbm_tex(engine)
  textures.set(normal_key, normal_tex)
  let mat = build_gltf_material(engine, doc, 0, textures, Map([]))
  match mat {
    @material.Material::Pbr(p) => {
      assert_eq(p.normal_texture_scale, 0.4)
      assert_false(p._has_uv_tx)
      let feats = @material.pbr_material_features(p)
      assert_true((feats.features2 & @material.PBR2_HAS_NORMAL_SCALE) != 0)
    }
    _ => assert_true(false)
  }
}

///|
test "MR-only UV and sampler differences keep occlusion on UV0 with its own sampler" {
  let mock = @mock.MockBackend::new()
  let engine = wbm_engine(mock)
  let base = wbm_tex(engine)
  let textures : Map[String, @texture.Texture2D] = Map([("0:0:0", base)])

  // Same image: MR samples UV2, occlusion explicitly remains on UV0.
  let mr_uv2_doc = wgre_mat_doc(
    "{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0,\"texCoord\":1}},\"occlusionTexture\":{\"index\":0,\"texCoord\":0}}",
  )
  let mat = build_gltf_material(engine, mr_uv2_doc, 0, textures, Map([]))
  match mat {
    @material.Material::Pbr(p) => {
      assert_true(p.occlusion_texture is Some(_))
      assert_eq(p._uv2_mask, Some(2))
      let feats = @material.pbr_material_features(p)
      assert_true((feats.features2 & @material.PBR2_OCCL_UV_SPLIT) != 0)
      let shader = @material.compose_pbr_shader(
        feats.features,
        feats.features2,
        2,
        "",
        mesh_features=@material.MSH_HAS_UV2,
        uv2_mask=2,
      )
      assert_true(
        shader.fragment_wgsl.contains(
          "textureSample(ormTexture,ormSampler,input.uv2)",
        ),
      )
      assert_true(
        shader.fragment_wgsl.contains(
          "textureSample(occlusionTexture, occlusionSampler_, input.uv).r",
        ),
      )
    }
    _ => assert_true(false)
  }

  // Composite: only MR has a transform; occlusion's identity UV0 transform is
  // still emitted independently (occlUV), not silently replaced by MR's transform.
  let comp = wbm_tex(engine)
  let comps : Map[Int32, @texture.Texture2D] = Map([(0, comp)])
  let mr_tx_doc = wgre_mat_doc(
    "{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0,\"extensions\":{\"KHR_texture_transform\":{\"scale\":[2,1]}}}},\"occlusionTexture\":{\"index\":1}}",
  )
  let mat2 = build_gltf_material(engine, mr_tx_doc, 0, Map([]), comps)
  match mat2 {
    @material.Material::Pbr(p) => {
      let occ = p.occlusion_texture.unwrap()
      assert_eq(occ.u_scale, Some(1.0))
      assert_eq(p.orm_texture.unwrap().u_scale, Some(2.0))
      let feats = @material.pbr_material_features(p)
      assert_true((feats.features2 & @material.PBR2_HAS_UV_TRANSFORM) != 0)
      assert_true((feats.features2 & @material.PBR2_OCCL_UV_SPLIT) != 0)
      let shader = @material.compose_pbr_shader(
        feats.features,
        feats.features2,
        2,
        "",
      )
      assert_true(shader.fragment_wgsl.contains("occlUV=txfUV(input.uv"))
      assert_true(
        shader.fragment_wgsl.contains(
          "textureSample(occlusionTexture, occlusionSampler_, occlUV).r",
        ),
      )
    }
    _ => assert_true(false)
  }

  // Same image, two glTF texture objects with different samplers: AO binds the
  // occlusion wrapper's sampler rather than the MR sampler.
  let sampler_doc = wb_glb(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1}}]," +
    "\"textures\":[{\"source\":0,\"sampler\":0},{\"source\":0,\"sampler\":1}]," +
    "\"samplers\":[{\"magFilter\":9729},{\"magFilter\":9728}]," +
    "\"images\":[{\"bufferView\":0}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]}",
    Bytes::make(36, b'\x00'),
  )
  let mat3 = build_gltf_material(engine, sampler_doc, 0, textures, Map([]))
  match mat3 {
    @material.Material::Pbr(p) => {
      assert_false(
        physical_equal(
          p.orm_texture.unwrap().sampler,
          p.occlusion_texture.unwrap().sampler,
        ),
      )
      assert_eq(
        gltf_sampler_descriptor(sampler_doc, 1).mag_filter,
        @gpu.FilterMode::Nearest,
      )
      let feats = @material.pbr_material_features(p)
      let shader = @material.compose_pbr_shader(
        feats.features,
        feats.features2,
        2,
        "",
      )
      assert_true(shader.fragment_wgsl.contains("occlusionSampler_"))
    }
    _ => assert_true(false)
  }
}
