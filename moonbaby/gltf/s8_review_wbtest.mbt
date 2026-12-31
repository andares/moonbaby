// Third-party S8 review regression tests for glTF matrix and morph discovery.

///|
test "review: matrix node animation unlocks live TRS while preserving rest scale" {
  let engine = s8g_engine()
  let header = "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":2,\"type\":\"SCALAR\"},{\"bufferView\":1,\"componentType\":5126,\"count\":2,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":8},{\"byteLength\":24,\"byteOffset\":8}]"
  let matrix = "[2,0,0,0,0,3,0,0,0,0,4,0,1,2,3,1]"
  let doc = wb_glb(
    "{" +
    header +
    ",\"scene\":0,\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"matrix\",\"matrix\":" +
    matrix +
    "}],\"animations\":[{\"samplers\":[{\"input\":0,\"output\":1}],\"channels\":[{\"sampler\":0,\"target\":{\"node\":0,\"path\":\"translation\"}}]}]}",
    wb_f32b([0.0, 1.0, 10.0, 20.0, 30.0, 20.0, 40.0, 60.0]),
  )
  let rest = try! gltf_rest_nodes(doc)
  assert_eq(rest[0].tx, 1.0)
  assert_eq(rest[0].sx, 2.0)
  assert_eq(rest[0].sy, 3.0)
  assert_eq(rest[0].sz, 4.0)
  let container = try! build_gltf_asset(engine, doc, Map([]), Map([]))
  assert_eq(container.animation_groups.length(), 1)
  let scene = @core.create_scene_context(engine.surfaces[0])
  try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
  @core.go_to_frame(container.animation_groups[0], 30.0)
  assert_eq(container.animation_groups[0].current_time, 0.5)
  let parsed = try! parse_gltf_animation_data(AssetBuildState::{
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
  })
  let parsed_sampler = parsed.unwrap().clips[0].samplers[0]
  assert_eq(parsed_sampler.input.length(), 2)
  assert_eq(parsed_sampler.output.length(), 6)
  assert_eq(parsed_sampler.output, [10.0, 20.0, 30.0, 20.0, 40.0, 60.0])
  let sampled = try! @core.evaluate_animation_track(
    container.animation_groups[0],
    0,
    0.5,
  )
  assert_eq(sampled[0], 15.0)
  match container.entities[0] {
    @core.SceneEntity::Transform(root) => {
      let animated = root.children()[0]
      assert_eq(animated.position().x(), 15.0)
      assert_eq(animated.position().y(), 30.0)
      assert_eq(animated.position().z(), 45.0)
      assert_eq(animated.scaling().x(), 2.0)
      assert_eq(animated.scaling().y(), 3.0)
      assert_eq(animated.scaling().z(), 4.0)
      let world = animated.world_matrix()
      assert_true((world[12] + 15.0).abs() < 1.0e-4)
      assert_true((world[13] - 30.0).abs() < 1.0e-4)
      assert_true((world[14] - 45.0).abs() < 1.0e-4)
    }
    _ => assert_true(false)
  }
}

///|
test "review: morph animation discovers a later primitive even when the first has none" {
  let engine = s8g_engine()
  let doc = wb_glb(
    "{\"nodes\":[{\"name\":\"multi\"}],\"animations\":[{\"samplers\":[],\"channels\":[]}]}",
    b"",
  )
  let plain = @core.create_box(engine)
  let morphed = @core.create_box(engine)
  let morph = @core.create_morph_targets(
    engine,
    [@core.MorphTargetGeometry::{ positions: [0.0, 0.0, 0.0], normals: None, }],
    1,
    Some([0.0]),
  )
  @core.adopt_mesh_morph_targets(morphed, morph)
  let state = AssetBuildState::{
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
  state.node_meshes.set(0, [plain, morphed])
  let data = try! parse_gltf_animation_data(state)
  assert_eq(data.unwrap().morph_bindings.length(), 1)
  @core.release_mesh_gpu_for_loader(plain, engine)
  @core.release_mesh_gpu_for_loader(morphed, engine)
}

///|
fn review_animation_state(
  doc : GltfDocument,
  engine : @core.EngineContext,
) -> AssetBuildState {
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

///|
fn review_animation_doc(
  times : Array[Double],
  path : String,
  output_type : String,
  output_values : Array[Double],
  interpolation : String,
) -> GltfDocument {
  let components = match output_type {
    "VEC4" => 4
    "VEC3" => 3
    _ => 1
  }
  let input_bytes = times.length() * 4
  let output_count = output_values.length() / components
  let header = "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":" +
    times.length().to_string() +
    ",\"type\":\"SCALAR\"},{\"bufferView\":1,\"componentType\":5126,\"count\":" +
    output_count.to_string() +
    ",\"type\":\"" +
    output_type +
    "\"}],\"bufferViews\":[{\"byteLength\":" +
    input_bytes.to_string() +
    "},{\"byteLength\":" +
    (output_values.length() * 4).to_string() +
    ",\"byteOffset\":" +
    input_bytes.to_string() +
    "}]"
  let sampler = "{\"input\":0,\"output\":1,\"interpolation\":\"" +
    interpolation +
    "\"}"
  wb_glb(
    "{" +
    header +
    ",\"nodes\":[{\"name\":\"n\"}],\"animations\":[{\"samplers\":[" +
    sampler +
    "],\"channels\":[{\"sampler\":0,\"target\":{\"node\":0,\"path\":\"" +
    path +
    "\"}}]}]}",
    wb_f32b(times + output_values),
  )
}

///|
test "review: malformed animation accessors fail during glTF parsing" {
  let engine = s8g_engine()
  let wrong_rotation = review_animation_doc(
    [0.0, 1.0],
    "rotation",
    "VEC3",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0],
    "LINEAR",
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = parse_gltf_animation_data(
        review_animation_state(wrong_rotation, engine),
      )
    }),
  )
  let wrong_cubic = review_animation_doc(
    [0.0, 1.0],
    "rotation",
    "VEC4",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
    "CUBICSPLINE",
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = parse_gltf_animation_data(
        review_animation_state(wrong_cubic, engine),
      )
    }),
  )
  let non_monotonic = review_animation_doc(
    [1.0, 0.0],
    "translation",
    "VEC3",
    [0.0, 0.0, 0.0, 1.0, 1.0, 1.0],
    "LINEAR",
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = parse_gltf_animation_data(
        review_animation_state(non_monotonic, engine),
      )
    }),
  )
  let empty_input = review_animation_doc(
    [],
    "translation",
    "VEC3",
    [],
    "LINEAR",
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = parse_gltf_animation_data(
        review_animation_state(empty_input, engine),
      )
    }),
  )
}

///|
test "review: animation validation handles weights, missing morphs and nonfinite output" {
  let engine = s8g_engine()
  let weights_bad = review_animation_doc(
    [0.0, 1.0],
    "weights",
    "VEC3",
    [0.0, 0.0, 0.0, 1.0, 1.0, 1.0],
    "LINEAR",
  )
  let state = review_animation_state(weights_bad, engine)
  let morphed = @core.create_box(engine)
  let morph = @core.create_morph_targets(
    engine,
    [@core.MorphTargetGeometry::{ positions: [0.0, 0.0, 0.0], normals: None, }],
    1,
    Some([0.0]),
  )
  @core.adopt_mesh_morph_targets(morphed, morph)
  state.node_meshes.set(0, [morphed])
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = parse_gltf_animation_data(state)
    }),
  )
  // No morph binding means the weights channel is ignored, not evaluated OOB.
  let no_morph_doc = review_animation_doc(
    [0.0, 1.0],
    "weights",
    "VEC3",
    [0.0, 0.0, 0.0, 1.0, 1.0, 1.0],
    "LINEAR",
  )
  let no_morph_state = review_animation_state(no_morph_doc, engine)
  assert_eq(gltf_morph_count_for_animation_node(no_morph_state, 0), None)
  let plain = @core.create_box(engine)
  no_morph_state.node_meshes.set(0, [plain])
  assert_eq(gltf_morph_count_for_animation_node(no_morph_state, 0), None)
  let _ = try! parse_gltf_animation_data(no_morph_state)
  let nonfinite = review_animation_doc(
    [0.0, 1.0],
    "translation",
    "VEC3",
    [0.0 / 0.0, 0.0, 0.0, 1.0, 1.0, 1.0],
    "LINEAR",
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      let _ = parse_gltf_animation_data(
        review_animation_state(nonfinite, engine),
      )
    }),
  )
  @core.release_mesh_gpu_for_loader(plain, engine)
  @core.release_mesh_gpu_for_loader(morphed, engine)
}

///|
test "review: skinned EXT instancing maps the Unsupported guard to GltfError" {
  let engine = s8g_engine()
  let doc = wb_glb(
    "{\"scene\":0,\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"skinned\",\"mesh\":0,\"skin\":0,\"extensions\":{\"EXT_mesh_gpu_instancing\":{\"attributes\":{\"TRANSLATION\":0}}}}],\"skins\":[{\"joints\":[0]}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":12}]}",
    wb_f32b([0.0, 0.0, 0.0]),
  )
  let state = review_animation_state(doc, engine)
  let mesh = @core.create_box(engine)
  let skeleton = @core.create_skeleton_data(
    engine,
    FixedArray::make(4, 0),
    FixedArray::make(4, 1.0),
    1,
    @math.create_identity_mat4(),
    None,
    None,
  )
  try! @core.adopt_mesh_skeleton(mesh, skeleton)
  state.node_meshes.set(0, [mesh])
  assert_true(
    s8g_raises_gltf(fn() raise GltfError { apply_gpu_instancing(state) }),
  )
  @core.release_mesh_gpu_for_loader(mesh, engine)
}

///|
test "review: gltf skeleton adoption error mapping is explicit" {
  let engine = s8g_engine()
  let mesh = @core.create_box(engine)
  try! @core.set_thin_instances(mesh, FixedArray::make(16, 0.0), 1)
  let skeleton = @core.create_skeleton_data(
    engine,
    FixedArray::make(4, 0),
    FixedArray::make(4, 1.0),
    1,
    @math.create_identity_mat4(),
    None,
    None,
  )
  assert_true(
    s8g_raises_gltf(fn() raise GltfError {
      gltf_adopt_mesh_skeleton(mesh, skeleton)
    }),
  )
  @core.release_mesh_gpu_for_loader(mesh, engine)
}
