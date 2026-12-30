// White-box coverage for extension validation and asset-builder branches
// (node hierarchy/cache, instancing combinations, visibility and lights).

///|
fn wba_engine_with_mock(mock : @mock.MockBackend) -> @core.EngineContext {
  let res : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { res.val = Some(e) },
    on_error=fn(_) { abort("wba engine failed") },
  )
  res.val.unwrap()
}

///|
fn wba_engine() -> @core.EngineContext {
  wba_engine_with_mock(@mock.MockBackend::new())
}

///|

///|
fn wba_resolved(text : String) -> GltfDocument {
  wb_glb(text, Bytes::make(0, b'\x00'))
}

///|
test "extension validation and optional warning branches" {
  let untyped = wb_doc("{\"extensionsUsed\":[1]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = validate_gltf_extensions(untyped) },
      "must be a string",
    ),
  )
  let notarr = wb_doc("{\"extensionsUsed\":5}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = validate_gltf_extensions(notarr) },
      "expected array",
    ),
  )
  let binary = wb_doc("{\"extensionsUsed\":[\"KHR_draco_mesh_compression\"]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = validate_gltf_extensions(binary) },
      "not supported in this stage",
    ),
  )
  let required_bad = wb_doc(
    "{\"extensionsRequired\":[\"KHR_materials_clearcoat\"]}",
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = validate_gltf_extensions(required_bad)
      },
      "required extension",
    ),
  )
  let required_ok = wb_doc(
    "{\"extensionsRequired\":[\"KHR_texture_transform\"]}",
  )
  validate_gltf_extensions(required_ok)
  let optional = wb_doc(
    "{\"extensionsUsed\":[\"KHR_texture_transform\",\"KHR_materials_clearcoat\"]}",
  )
  let warns = unsupported_optional_extensions(optional)
  assert_eq(warns.length(), 1)
  assert_eq(warns[0], "KHR_materials_clearcoat")
  assert_eq(unsupported_optional_extensions(required_ok).length(), 0)
  // Supported optional extension list branch (no warning).
  let _ = unsupported_optional_extensions(
    wb_doc("{\"extensionsUsed\":[\"KHR_materials_unlit\"]}"),
  )
}

///|
test "build_gltf_asset hierarchy, cache, visibility and default material" {
  let engine = wba_engine()
  let unresolved = wb_doc("{\"scenes\":[]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_asset(engine, unresolved, Map([]), Map([]))
      },
      "not been resolved",
    ),
  )

  // Two nodes share one mesh (geometry cache hit) and one material (material cache hit),
  // plus a matrix node, child hierarchy, default material and visibility variants.
  let doc = wb_glb(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0,2,4]}],\"nodes\":[" +
    "{\"name\":\"matrix-node\",\"matrix\":[2,0,0,0,0,2,0,0,0,0,2,0,1,2,3,1],\"mesh\":0,\"children\":[1]}," +
    "{\"name\":\"child\",\"extensions\":{\"KHR_node_visibility\":{}}}," +
    "{\"mesh\":0,\"extensions\":{\"KHR_node_visibility\":{\"visible\":true},\"OTHER\":{}}}," +
    "{\"extensions\":{\"OTHER\":{}}}," +
    "{\"mesh\":1,\"extensions\":{\"KHR_node_visibility\":{\"visible\":false}}}]," +
    "\"meshes\":[" +
    "{\"name\":\"m0\",\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0},{\"attributes\":{\"POSITION\":0}}]}," +
    "{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.5,0.5,0.5,1]}}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}]," +
    "\"bufferViews\":[{\"byteLength\":36}]}",
    Bytes::make(36, b'\x00'),
  )
  let container = try! build_gltf_asset(engine, doc, Map([]), Map([]))
  let meshes = @core.get_container_meshes(container)
  assert_eq(meshes.length(), 5)
  assert_eq(container.entities.length(), 1)
  // Matrix node child parent and root transform.
  match container.entities[0] {
    @core.SceneEntity::Transform(root) => assert_eq(root.children().length(), 3)
    _ => assert_true(false)
  }
  // Hidden node is not visible; visible true node is visible.
  assert_false(meshes[4].visible())
  assert_true(meshes[2].visible())
  // Second build with same doc reuses geometry/material caches; no new textures needed.
  let _ = try! build_gltf_asset(engine, doc, Map([]), Map([]))
}

///|
fn wba_inst_doc(
  attrs : String,
  tc : Int32,
  rc : Int32,
  sc : Int32,
) -> GltfDocument {
  wb_glb(
    "{\"asset\":{\"version\":\"2.0\"},\"extensionsUsed\":[\"EXT_mesh_gpu_instancing\"]," +
    "\"scenes\":[{\"nodes\":[0,1,2,3,4,5,6,7,8]}],\"nodes\":[" +
    "{\"mesh\":0,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{" +
    attrs +
    "}}}}," +
    "{\"mesh\":1,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{}}}}," +
    "{\"mesh\":2,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{\"TRANSLATION\":0}}}}," +
    "{\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{\"TRANSLATION\":0}}}}," +
    "{}," +
    "{\"mesh\":3,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{\"ROTATION\":1,\"SCALE\":2}}}}," +
    "{\"mesh\":4,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{\"TRANSLATION\":0,\"ROTATION\":1,\"SCALE\":2}}}}," +
    "{\"extensions\":{\"EXT_mesh_gpu_instancing\":{},\"OTHER\":{}}}," +
    "{\"mesh\":0,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{}}}}]," +
    "\"meshes\":[" +
    "{\"primitives\":[{\"attributes\":{\"POSITION\":3}}]}," +
    "{\"primitives\":[]}," +
    "{\"primitives\":[{\"attributes\":{\"POSITION\":3}}]}," +
    "{\"primitives\":[{\"attributes\":{\"POSITION\":3}}]}," +
    "{\"primitives\":[{\"attributes\":{\"POSITION\":3}}]}]," +
    "\"accessors\":[" +
    "{\"bufferView\":0,\"componentType\":5126,\"count\":" +
    tc.to_string() +
    ",\"type\":\"VEC3\"}," +
    "{\"bufferView\":1,\"componentType\":5126,\"count\":" +
    rc.to_string() +
    ",\"type\":\"VEC4\"}," +
    "{\"bufferView\":2,\"componentType\":5126,\"count\":" +
    sc.to_string() +
    ",\"type\":\"VEC3\"}," +
    "{\"bufferView\":3,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}]," +
    "\"bufferViews\":[" +
    "{\"byteLength\":48},{\"byteOffset\":48,\"byteLength\":64},{\"byteOffset\":112,\"byteLength\":48},{\"byteOffset\":160,\"byteLength\":36}]}",
    Bytes::make(196, b'\x00'),
  )
}

///|
test "build_gltf_asset instancing combinations and errors" {
  let engine = wba_engine()
  // All TRS Some, None combos, missing attrs, empty primitives, meshless node, extension absent.
  let container = try! build_gltf_asset(
    engine,
    wba_inst_doc("\"TRANSLATION\":0,\"ROTATION\":1,\"SCALE\":2", 1, 1, 1),
    Map([]),
    Map([]),
  )
  assert_eq(@core.get_container_meshes(container).length(), 5)
  // Count mismatch across attributes.
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_asset(
          engine,
          wba_inst_doc("\"TRANSLATION\":0,\"ROTATION\":1", 1, 2, 1),
          Map([]),
          Map([]),
        )
      },
      "count mismatch",
    ),
  )
  // Count zero -> no thin instances.
  let container0 = try! build_gltf_asset(
    engine,
    wba_inst_doc("\"TRANSLATION\":0,\"ROTATION\":1,\"SCALE\":2", 0, 0, 0),
    Map([]),
    Map([]),
  )
  assert_eq(@core.get_container_meshes(container0).length(), 5)
  // attributes non-object error.
  let bad_attrs = wb_glb(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":5}}}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]}",
    Bytes::make(36, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_asset(engine, bad_attrs, Map([]), Map([]))
      },
      "expected object for attributes",
    ),
  )
  // attributes missing entirely on instancing extension.
  let no_attrs = wb_glb(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0,\"extensions\":{\"EXT_mesh_gpu_instancing\":{}}}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]}",
    Bytes::make(36, b'\x00'),
  )
  let _ = try! build_gltf_asset(engine, no_attrs, Map([]), Map([]))
}

///|
test "build_gltf_asset punctual lights branches and errors" {
  let engine = wba_engine()
  // Point (with color/intensity/range), directional (defaults), spot with/without cone.
  // Replace nodes array with light-carrying nodes while preserving valid JSON.
  let doc = wba_resolved(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0,1,2,3,4,5,6]}]," +
    "\"extensions\":{\"KHR_lights_punctual\":{\"lights\":[" +
    "{\"type\":\"point\",\"color\":[1,0.5,0.25],\"intensity\":2,\"range\":10}," +
    "{\"type\":\"directional\"}," +
    "{\"type\":\"spot\",\"spot\":{\"outerConeAngle\":0.5},\"intensity\":1.5}," +
    "{\"type\":\"spot\"}," +
    "{\"type\":\"point\"}]}}," +
    "\"nodes\":[" +
    "{\"extensions\":{\"KHR_lights_punctual\":{\"light\":0}}}," +
    "{\"extensions\":{\"KHR_lights_punctual\":{\"light\":1}}}," +
    "{\"extensions\":{\"KHR_lights_punctual\":{\"light\":2}}}," +
    "{\"extensions\":{\"KHR_lights_punctual\":{\"light\":3}}}," +
    "{\"extensions\":{\"OTHER\":{}}}," +
    "{}," +
    "{\"extensions\":{\"KHR_lights_punctual\":{}}}]}",
  )
  let container = try! build_gltf_asset(engine, doc, Map([]), Map([]))
  assert_eq(container.entities.length(), 5)
  let spot_empty = build_gltf_asset(
    engine,
    wba_resolved(
      "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"extensions\":{\"KHR_lights_punctual\":{\"lights\":[{\"type\":\"spot\",\"spot\":{}}]}},\"nodes\":[{\"extensions\":{\"KHR_lights_punctual\":{\"light\":0}}}]}",
    ),
    Map([]),
    Map([]),
  )
  assert_eq(spot_empty.entities.length(), 2)
  // Interleaved fixture and Uint32 indices exercise geometry_spec branches.
  let il_doc = parse_gltf_bytes(fixture_interleaved_quad)
  let _ = try! build_gltf_asset(engine, il_doc, Map([]), Map([]))
  let u32_doc = wb_glb(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5125,\"count\":3,\"type\":\"SCALAR\"}]," +
    "\"bufferViews\":[{\"byteLength\":36},{\"byteOffset\":36,\"byteLength\":12}]}",
    Bytes::make(48, b'\x00'),
  )
  let _ = try! build_gltf_asset(engine, u32_doc, Map([]), Map([]))
  // Defaults: no lights returns [] (extensions absent / KHR absent).
  let _ = build_gltf_asset(
    engine,
    wba_resolved("{\"scenes\":[{\"nodes\":[]}]}"),
    Map([]),
    Map([]),
  )
  let _ = build_gltf_asset(
    engine,
    wba_resolved("{\"scenes\":[{\"nodes\":[]}],\"extensions\":{\"OTHER\":{}}}"),
    Map([]),
    Map([]),
  )
  let _ = build_gltf_asset(
    engine,
    wba_resolved(
      "{\"scenes\":[{\"nodes\":[]}],\"extensions\":{\"KHR_lights_punctual\":{\"lights\":[]}}}",
    ),
    Map([]),
    Map([]),
  )
  let _ = build_gltf_asset(
    engine,
    wba_resolved(
      "{\"scenes\":[{\"nodes\":[]}],\"extensions\":{\"KHR_lights_punctual\":{}}}",
    ),
    Map([]),
    Map([]),
  )
  // Errors.
  let mk = fn(
    lights_json : String,
    nodes_json : String,
  ) -> Unit raise GltfError {
    // Error helper with one node referencing light 0.
    let doc = wba_resolved(
      "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}]," +
      "\"extensions\":{\"KHR_lights_punctual\":{\"lights\":[" +
      lights_json +
      "]}}," +
      "\"nodes\":[{\"extensions\":{\"KHR_lights_punctual\":{\"light\":" +
      nodes_json +
      "}}}]}",
    )
    let _ = build_gltf_asset(engine, doc, Map([]), Map([]))
  }
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_asset(
          engine,
          wba_resolved(
            "{\"scenes\":[{\"nodes\":[]}],\"extensions\":{\"KHR_lights_punctual\":{\"lights\":5}}}",
          ),
          Map([]),
          Map([]),
        )
      },
      "must be an array",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_asset(
          engine,
          wba_resolved(
            "{\"scenes\":[{\"nodes\":[0]}],\"extensions\":{\"KHR_lights_punctual\":5},\"nodes\":[{\"extensions\":{\"KHR_lights_punctual\":{\"light\":0}}}]}",
          ),
          Map([]),
          Map([]),
        )
      },
      "must be an object",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { mk("5", "0") },
      "expected object",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { mk("{}", "0") },
      "light missing type",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        mk("{\"type\":\"point\",\"intensity\":\"x\"}", "0")
      },
      "intensity must be numeric",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        mk("{\"type\":\"point\",\"range\":\"x\"}", "0")
      },
      "range must be numeric",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        mk("{\"type\":\"point\",\"color\":[1,2]}", "0")
      },
      "3 components",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        mk("{\"type\":\"spot\",\"spot\":{\"outerConeAngle\":\"x\"}}", "0")
      },
      "outerConeAngle must be numeric",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { mk("{\"type\":\"area\"}", "0") },
      "invalid light type",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { mk("{\"type\":\"point\"}", "5") },
      "light index out of range",
    ),
  )
  // Node extension object without light index is ignored; multiple light nodes exceed max_lights.
  // Construct 17 node JSON manually.
  let mut nodes_list = ""
  let mut index_list = ""
  for i in 0..<17 {
    if i > 0 {
      nodes_list += ","
      index_list += ","
    }
    nodes_list += "{\"extensions\":{\"KHR_lights_punctual\":{\"light\":0}}}"
    index_list += i.to_string()
  }
  let big = wba_resolved(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[" +
    index_list +
    "]}],\"extensions\":{\"KHR_lights_punctual\":{\"lights\":[{\"type\":\"point\"}]}},\"nodes\":[" +
    nodes_list +
    "]}",
  )
  let big_container = try! build_gltf_asset(engine, big, Map([]), Map([]))
  assert_eq(big_container.entities.length(), 18)
  let _ = @core.set_max_lights(16) catch { _ => () }
}

///|
test "asset build prunes unreachable ORM inputs and rolls back partial GPU resources" {
  let mock = @mock.MockBackend::new()
  let engine = wba_engine_with_mock(mock)
  for occ_coord in [0, 1] {
    let textures : Map[String, @texture.Texture2D] = Map([
      ("0:0:0", wbm_tex(engine)),
      ("1:0:0", wbm_tex(engine)),
    ])
    let composites : Map[Int32, @texture.Texture2D] = Map([
      (0, wbm_tex(engine)),
      (99, wbm_tex(engine)), // no material references this composite
    ])
    let doc = wb_glb(
      "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}]," +
      "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"material\":0}]}]," +
      "\"materials\":[{\"pbrMetallicRoughness\":{\"metallicRoughnessTexture\":{\"index\":0}},\"occlusionTexture\":{\"index\":1,\"texCoord\":" +
      occ_coord.to_string() +
      "}}],\"textures\":[{\"source\":0},{\"source\":1}],\"images\":[{\"bufferView\":0},{\"bufferView\":0}]," +
      "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]}",
      Bytes::make(36, b'\x00'),
    )
    let container = try! build_gltf_asset(engine, doc, textures, composites)
    assert_eq(@core.get_container_meshes(container).length(), 1)
    assert_eq(composites.length(), 1)
    // The factor baseColor texture remains; only unused source images are pruned.
    // Both MR and occlusion wrappers sample the composite texture; original
    // source images are pruned even when occlusion uses UV2.
    assert_eq(textures.length(), 1)
    assert_true(textures.get("1:0:0") is None)
  }

  // The light error happens after geometry and factor textures were created.
  let failure_textures : Map[String, @texture.Texture2D] = Map([])
  let bad = wb_glb(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}]," +
    "\"extensions\":{\"KHR_lights_punctual\":{\"lights\":[{\"type\":\"area\"}]}}," +
    "\"nodes\":[{\"mesh\":0,\"extensions\":{\"KHR_lights_punctual\":{\"light\":0}}}]," +
    "\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0}}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]}",
    Bytes::make(36, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = build_gltf_asset(engine, bad, failure_textures, Map([]))
      },
      "invalid light type",
    ),
  )
  // Factor textures join the input ownership map so the web failure path can
  // release them together with ordinary image uploads.
  assert_true(failure_textures.length() >= 2)
  for _, tex in failure_textures {
    let _ = @texture.release_texture(tex)
  }
  failure_textures.clear()
  @core.drain_gpu_retirements(engine)
  let log = mock.log()
  assert_true(log.contains("buffer_destroy|"))
  assert_true(log.contains("texture_destroy|"))
}
