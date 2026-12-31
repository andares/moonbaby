// S8 glTF skin/animation branch coverage.

///|
fn s8g_engine() -> @core.EngineContext {
  let mock = @mock.MockBackend::new()
  let res : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { res.val = Some(e) },
    on_error=fn(_) { abort("engine failed") },
  )
  res.val.unwrap()
}

///|
fn s8g_doc(json_text : String) -> GltfDocument {
  wb_glb(json_text, b"")
}

///|
fn s8g_raises_gltf(f : () -> Unit raise GltfError) -> Bool {
  try {
    f()
    false
  } catch {
    _ => true
  }
}

///|
test "coverage: gltf accessor normalization branches for skin and animation" {
  // u8 normalized -> 1/255.
  let d_u8 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5121,\"count\":2,\"type\":\"SCALAR\",\"normalized\":true}",
    "{\"byteLength\":2}",
    wb_b([255, 51]),
  )
  let v = gltf_accessor_values_f32(d_u8, 0)
  assert_true((v[0] - 1.0).abs() < 1.0e-6)
  assert_true((gltf_sampler_accessor(d_u8, 0)[1] - 0.2).abs() < 1.0e-5)
  // u16 normalized -> 1/65535.
  let d_u16 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5123,\"count\":1,\"type\":\"SCALAR\",\"normalized\":true}",
    "{\"byteLength\":2}",
    wb_b([255, 255]),
  )
  assert_true((gltf_accessor_values_f32(d_u16, 0)[0] - 1.0).abs() < 1.0e-6)
  assert_true((gltf_sampler_accessor(d_u16, 0)[0] - 1.0).abs() < 1.0e-6)
  // i8 normalized: clamp below -1 and normal scale.
  let d_i8 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5120,\"count\":2,\"type\":\"SCALAR\",\"normalized\":true}",
    "{\"byteLength\":2}",
    wb_b([128, 5]),
  )
  let iv = gltf_accessor_values_f32(d_i8, 0)
  assert_eq(iv[0], -1.0)
  assert_true(iv[1] > 0.0)
  assert_eq(gltf_sampler_accessor(d_i8, 0)[0], -1.0)
  // i16 normalized clamp.
  let d_i16 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5122,\"count\":1,\"type\":\"SCALAR\",\"normalized\":true}",
    "{\"byteLength\":2}",
    wb_b([0, 128]),
  )
  assert_eq(gltf_accessor_values_f32(d_i16, 0)[0], -1.0)
  assert_eq(gltf_sampler_accessor(d_i16, 0)[0], -1.0)
  // u32 normalized hits the identity scale fallback.
  let d_u32 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5125,\"count\":1,\"type\":\"SCALAR\",\"normalized\":true}",
    "{\"byteLength\":4}",
    wb_b([7, 0, 0, 0]),
  )
  assert_eq(gltf_accessor_values_f32(d_u32, 0)[0], 7.0)
  assert_eq(gltf_sampler_accessor(d_u32, 0)[0], 7.0)
  // float and non-normalized path.
  let d_f32 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"SCALAR\",\"normalized\":true}",
    "{\"byteLength\":4}",
    wb_f32b([0.5]),
  )
  assert_eq(gltf_accessor_values_f32(d_f32, 0)[0], 0.5)
  assert_eq(gltf_sampler_accessor(d_f32, 0)[0], 0.5)
  let d_plain = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5121,\"count\":1,\"type\":\"SCALAR\"}",
    "{\"byteLength\":1}",
    wb_b([9]),
  )
  assert_eq(gltf_accessor_values_f32(d_plain, 0)[0], 9.0)
  assert_eq(gltf_sampler_accessor(d_plain, 0)[0], 9.0)
}

///|
test "coverage: gltf skin attribute and morph helper branches" {
  // Joint/weight attribute missing and wrong component count.
  let empty_attrs : Map[String, Json] = Map([])
  let d3 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5121,\"count\":1,\"type\":\"VEC3\"}",
    "{\"byteLength\":3}",
    wb_b([1, 2, 3]),
  )
  assert_true(gltf_joint_attribute(d3, empty_attrs, "JOINTS_0") is None)
  assert_true(gltf_weight_attribute(d3, empty_attrs, "WEIGHTS_0") is None)
  let bad_attrs : Map[String, Json] = match
    @json.parse("{\"JOINTS_0\":0,\"WEIGHTS_0\":0}") {
    Json::Object(m) => m
    _ => abort("json")
  }
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_joint_attribute(d3, bad_attrs, "JOINTS_0")
    }),
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_weight_attribute(d3, bad_attrs, "WEIGHTS_0")
    }),
  )
  // Skin IBM component mismatch error, absent IBM identity and invalid joint index.
  let id4 = @math.create_identity_mat4()
  let d_bad_ibm = wb_glb(
    "{\"skins\":[{\"joints\":[0],\"inverseBindMatrices\":0}],\"nodes\":[{\"name\":\"n\"}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":12}]}",
    wb_b([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_skin_joints_and_ibm(d_bad_ibm, 0, id4, [id4])
    }),
  )
  let d_no_ibm = s8g_doc(
    "{\"skins\":[{\"joints\":[0]}],\"nodes\":[{\"name\":\"n\"}]}",
  )
  let (_, ibm, _) = try! gltf_skin_joints_and_ibm(d_no_ibm, 0, id4, [id4])
  assert_eq(ibm[0], 1.0)
  let d_bad_joint = s8g_doc(
    "{\"skins\":[{\"joints\":[9]}],\"nodes\":[{\"name\":\"n\"}]}",
  )
  let (_, _, _) = try! gltf_skin_joints_and_ibm(d_bad_joint, 0, id4, [id4])
  // Skeleton primitive missing JOINTS_0 / WEIGHTS_0.
  let engine = s8g_engine()
  let d_skin = wb_glb(
    "{\"skins\":[{\"joints\":[0]}],\"nodes\":[{\"name\":\"n\"}],\"accessors\":[{\"bufferView\":0,\"componentType\":5121,\"count\":1,\"type\":\"VEC4\"}],\"bufferViews\":[{\"byteLength\":4}]}",
    wb_b([0, 1, 2, 3]),
  )
  let json_doc = @json.parse("{\"attributes\":{}}")
  let prim_empty = match json_doc {
    Json::Object(m) => m
    _ => abort("json")
  }
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_create_skeleton_for_primitive(
        engine,
        d_skin,
        prim_empty,
        0,
        id4,
        [id4],
      )
    }),
  )
  let prim_joints = match @json.parse("{\"attributes\":{\"JOINTS_0\":0}}") {
    Json::Object(m) => m
    _ => abort("json")
  }
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_create_skeleton_for_primitive(
        engine,
        d_skin,
        prim_joints,
        0,
        id4,
        [id4],
      )
    }),
  )
  // Morph metadata helper branches.
  let d_mesh_empty = s8g_doc("{\"meshes\":[{}]}")
  assert_true(gltf_morph_initial_weights(d_mesh_empty, 0, 2) is None)
  assert_true(gltf_morph_target_names(d_mesh_empty, 0, 2) is None)
  let d_mesh_extras = s8g_doc("{\"meshes\":[{\"extras\":{}}]}")
  assert_true(gltf_morph_target_names(d_mesh_extras, 0, 2) is None)
  let d_mesh_mismatch = s8g_doc(
    "{\"meshes\":[{\"extras\":{\"targetNames\":[\"a\"]}}]}",
  )
  assert_true(gltf_morph_target_names(d_mesh_mismatch, 0, 2) is None)
  let d_mesh_badname = s8g_doc(
    "{\"meshes\":[{\"extras\":{\"targetNames\":[1,2]}}]}",
  )
  assert_true(gltf_morph_target_names(d_mesh_badname, 0, 2) is None)
  let d_mesh_names = s8g_doc(
    "{\"meshes\":[{\"weights\":[0.5,0.25],\"extras\":{\"targetNames\":[\"a\",\"b\"]}}]}",
  )
  let w = gltf_morph_initial_weights(d_mesh_names, 0, 2).unwrap()
  assert_eq(w[1], 0.25)
  assert_eq(gltf_morph_target_names(d_mesh_names, 0, 2).unwrap()[0], "a")
  // Morph creation: empty targets, missing POSITION/NORMAL, no names.
  let prim_targets_empty = match @json.parse("{\"targets\":[]}") {
    Json::Object(m) => m
    _ => abort("json")
  }
  assert_true(
    gltf_create_morph_for_primitive(
      engine, d_mesh_empty, 0, prim_targets_empty, 3,
    )
    is None,
  )
  let prim_no_position = match @json.parse("{\"targets\":[{}]}") {
    Json::Object(m) => m
    _ => abort("json")
  }
  let morph = gltf_create_morph_for_primitive(
    engine, d_mesh_empty, 0, prim_no_position, 3,
  ).unwrap()
  assert_eq(morph.count, 1)
  assert_true(morph.names is None)
}

///|
test "coverage: gltf animation parsing branches" {
  assert_true(gltf_interpolation_from_name("STEP") is Step)
  assert_true(gltf_interpolation_from_name("CUBICSPLINE") is CubicSpline)
  assert_true(gltf_interpolation_from_name("LINEAR") is Linear)
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_interpolation_from_name("BAD")
    }),
  )
  assert_true(gltf_path_from_name("scale") is Some(Scale))
  assert_true(gltf_path_from_name("weights") is Some(Weights))
  assert_true(gltf_path_from_name("bad") is None)
  // Node helpers.
  let d_none = s8g_doc("{}")
  assert_eq(gltf_node_names(d_none).length(), 0)
  assert_eq(gltf_rest_nodes(d_none).length(), 0)
  assert_eq(gltf_excluded_node_indices(d_none).length(), 0)
  let d_nodes_bad = s8g_doc("{\"nodes\":{}}")
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_node_names(d_nodes_bad)
    }),
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_rest_nodes(d_nodes_bad)
    }),
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_excluded_node_indices(d_nodes_bad)
    }),
  )
  let d_skins_bad = s8g_doc("{\"skins\":{}}")
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = gltf_excluded_node_indices(d_skins_bad)
    }),
  )
  let d_matrix = s8g_doc(
    "{\"nodes\":[{\"name\":\"m\",\"matrix\":[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]}]}",
  )
  let rests = gltf_rest_nodes(d_matrix)
  assert_true(rests[0].matrix is Some(_))
  // Build minimal animation documents through AssetBuildState.
  let engine = s8g_engine()
  let state_for = fn(doc : GltfDocument) -> AssetBuildState {
    AssetBuildState::{
      doc,
      engine,
      textures: Map([]),
      orm_composites: Map([]),
      worlds: [],
      materials: Map([]),
      geometries: Map([]),
      node_map: Map([]),
      node_meshes: Map([]),
      created_meshes: [],
      interleave_pool: Map([]),
    }
  }
  let d_anim_bad = s8g_doc("{\"animations\":{}}")
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = parse_gltf_animation_data(state_for(d_anim_bad))
    }),
  )
  assert_true(
    parse_gltf_animation_data(state_for(s8g_doc("{\"animations\":[]}"))) is None,
  )
  // Sampler errors.
  for
    bad in [
      "{\"animations\":[{}]}", "{\"animations\":[{\"samplers\":{}}]}", "{\"animations\":[{\"samplers\":[{}],\"channels\":[]}]}",
    ] {
    assert_true(
      s8g_raises_gltf(fn() raise GltfError {
        let _ = parse_gltf_animation_data(state_for(s8g_doc(bad)))
      }),
    )
  }
  let bin = wb_f32b([1.0, 2.0, 3.0, 4.0])
  let header = "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"SCALAR\"},{\"bufferView\":1,\"componentType\":5126,\"count\":1,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":4},{\"byteLength\":12}]"
  let missing_output_doc = wb_glb(
    "{" +
    header +
    ",\"animations\":[{\"samplers\":[{\"input\":0}],\"channels\":[]}]}",
    bin,
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = parse_gltf_animation_data(state_for(missing_output_doc))
    }),
  )
  let anim_doc = fn(channels_json : String) -> GltfDocument {
    wb_glb(
      "{" +
      header +
      ",\"nodes\":[{\"name\":\"n\"}],\"animations\":[{\"samplers\":[{\"input\":0,\"output\":1}],\"channels\":" +
      channels_json +
      "}]}",
      bin,
    )
  }
  // channels non-array / omitted, missing sampler, out of range, target errors,
  // pointer skip, missing node/path, unknown path.
  for
    bad_channels in [
      "{}", "[{\"target\":{\"node\":0,\"path\":\"translation\"}}]", "[{\"sampler\":9,\"target\":{\"node\":0,\"path\":\"translation\"}}]",
      "[{\"sampler\":0,\"target\":3}]", "[{\"sampler\":0}]",
    ] {
    assert_true(
      s8g_raises_gltf(fn() raise GltfError {
        let _ = parse_gltf_animation_data(state_for(anim_doc(bad_channels)))
      }),
    )
  }
  let skipped = try! parse_gltf_animation_data(
    state_for(
      anim_doc(
        "[{\"sampler\":0,\"target\":{\"node\":0,\"path\":\"translation\",\"extensions\":{\"KHR_animation_pointer\":{\"pointer\":\"/a\"}}}},{\"sampler\":0,\"target\":{\"path\":\"translation\"}},{\"sampler\":0,\"target\":{}},{\"sampler\":0,\"target\":{\"node\":0}},{\"sampler\":0,\"target\":{\"node\":0,\"path\":\"bogus\"}}]",
      ),
    ),
  ).unwrap()
  assert_eq(skipped.clips[0].channels.length(), 0)
  let _ = gltf_path_from_name("translation")
  // Metadata extras branch.
  let meta_doc = wb_glb(
    "{" +
    header +
    ",\"nodes\":[{\"name\":\"n\"}],\"animations\":[{\"samplers\":[{\"input\":0,\"output\":1}],\"channels\":[],\"extras\":{\"tag\":1}}]}",
    bin,
  )
  let meta = try! parse_gltf_animation_data(state_for(meta_doc)).unwrap()
  assert_true(meta.clips[0].metadata is Some(_))
  // Animation without channels defaults to an empty channel list.
  let no_channels_doc = wb_glb(
    "{" +
    header +
    ",\"animations\":[{\"samplers\":[{\"input\":0,\"output\":1}]}]}",
    bin,
  )
  let no_channels = try! parse_gltf_animation_data(state_for(no_channels_doc)).unwrap()
  assert_eq(no_channels.clips[0].channels.length(), 0)
  // Node target missing when node_map lacks the node.
  assert_true(meta.node_targets[0] is None)
  // Skins parsing branches: absent skins, non-array skins, skin node > worlds,
  // missing node_meshes and mesh without skeleton.
  let anim_empty_channels = "\"animations\":[{\"samplers\":[{\"input\":0,\"output\":1}],\"channels\":[]}]"
  let skin_doc = wb_glb(
    "{" +
    header +
    "," +
    anim_empty_channels +
    ",\"nodes\":[{\"name\":\"n\",\"skin\":0}],\"skins\":[{\"joints\":[0]}]}",
    bin,
  )
  let _ = try! parse_gltf_animation_data(state_for(skin_doc))
  let mesh_plain = @core.create_box(engine)
  let skin_state = state_for(skin_doc)
  skin_state.node_meshes.set(0, [mesh_plain])
  let sk = try! parse_gltf_animation_data(skin_state).unwrap()
  assert_eq(sk.skeletons.length(), 0)
  let skin_no_nodes = wb_glb(
    "{" + header + "," + anim_empty_channels + ",\"skins\":[]}",
    bin,
  )
  let _ = try! parse_gltf_animation_data(state_for(skin_no_nodes))
  let skin_bad_skins = wb_glb(
    "{" +
    header +
    "," +
    anim_empty_channels +
    ",\"nodes\":[{\"name\":\"n\"}],\"skins\":{}}",
    bin,
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = parse_gltf_animation_data(state_for(skin_bad_skins))
    }),
  )
}
