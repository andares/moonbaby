// Upstream-generated S8 glTF skin/morph/animation goldens and error rollback.

///|
fn s8gg_num(id : String) -> FixedArray[Double] {
  for entry in gltf_number_goldens {
    if entry.id == id {
      return entry.values
    }
  }
  abort("missing numeric gltf golden: " + id)
}

///|
fn s8gg_text(id : String) -> String {
  for entry in gltf_text_goldens {
    if entry.id == id {
      return entry.text
    }
  }
  abort("missing text gltf golden: " + id)
}

///|
fn s8gg_json(text : String) -> Json {
  try! @json.parse(text)
}

///|
fn s8gg_obj(j : Json) -> Map[String, Json] {
  match j {
    Json::Object(m) => m
    _ => abort("expected JSON object")
  }
}

///|
fn s8gg_arr(j : Json) -> Array[Json] {
  match j {
    Json::Array(a) => a
    _ => abort("expected JSON array")
  }
}

///|
fn s8gg_int(j : Json) -> Int32 {
  match j {
    Json::Number(n, ..) => n.to_int()
    _ => abort("expected JSON number")
  }
}

///|
fn s8gg_num_val(j : Json) -> Double {
  match j {
    Json::Number(n, ..) => n
    _ => abort("expected JSON number")
  }
}

///|
fn s8gg_str(j : Json) -> String {
  match j {
    Json::String(s) => s
    Json::Null => "<null>"
    _ => abort("expected JSON string/null")
  }
}

///|
fn s8gg_jstr(j : Json) -> String? {
  match j {
    Json::String(s) => Some(s)
    Json::Null => None
    _ => abort("expected optional JSON string")
  }
}

///|
fn s8gg_jint(j : Json) -> Int32? {
  match j {
    Json::Number(n, ..) => Some(n.to_int())
    Json::Null => None
    _ => abort("expected optional JSON int")
  }
}

///|
fn s8gg_bool(j : Json) -> Bool {
  match j {
    Json::True => true
    Json::False => false
    _ => abort("expected JSON bool")
  }
}

///|
fn s8gg_engine_mock() -> (@core.EngineContext, @mock.MockBackend) {
  let mock = @mock.MockBackend::new()
  let res : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { res.val = Some(e) },
    on_error=fn(_) { abort("engine failed") },
  )
  (res.val.unwrap(), mock)
}

///|
fn s8gg_count_substr(s : String, needle : String) -> Int32 {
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
fn s8gg_close(actual : Double, expected : Double, label : String) -> Unit raise {
  assert_true(
    (actual - expected).abs() < 1.0e-5,
    msg=label + ": " + actual.to_string() + " != " + expected.to_string(),
  )
}

///|
fn s8gg_exact_f32(
  actual : FixedArray[Double],
  expected : FixedArray[Double],
  label : String,
) -> Unit raise {
  assert_eq(actual.length(), expected.length(), msg=label + " length")
  for i in 0..<actual.length() {
    assert_eq(actual[i], expected[i], msg=label + "[" + i.to_string() + "]")
  }
}

///|
fn s8gg_pack_deltas(morph : @core.MorphTargetData) -> FixedArray[Double] {
  let out = FixedArray::make(morph.count * morph.vertex_count() * 6, 0.0)
  for t, target in morph.targets {
    for v in 0..<morph.vertex_count() {
      let dst = (t * morph.vertex_count() + v) * 6
      let src = v * 3
      out[dst] = target.positions[src]
      out[dst + 1] = target.positions[src + 1]
      out[dst + 2] = target.positions[src + 2]
      match target.normals {
        Some(n) => {
          out[dst + 3] = n[src]
          out[dst + 4] = n[src + 1]
          out[dst + 5] = n[src + 2]
        }
        None => ()
      }
    }
  }
  out
}

///|
fn s8gg_check_fixture(
  prefix : String,
  bytes : Bytes,
  consumed : Array[String],
) -> Unit raise {
  let take_n = fn(suffix : String) -> FixedArray[Double] {
    let id = prefix + "_" + suffix
    consumed.push(id)
    s8gg_num(id)
  }
  let take_t = fn(suffix : String) -> Json {
    let id = prefix + "_" + suffix
    consumed.push(id)
    s8gg_json(s8gg_text(id))
  }
  let structure = s8gg_obj(take_t("structure"))
  let engine_mock = s8gg_engine_mock()
  let engine = engine_mock.0
  let mock = engine_mock.1
  let doc = try! resolve_gltf_buffers(try! parse_gltf_bytes(bytes), Map([]))
  let container = try! build_gltf_asset(engine, doc, Map([]), Map([]))
  let scene = @core.create_scene_context(engine.surfaces[0])
  try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
  let mut skin_mesh : @core.Mesh? = None
  let mut morph_mesh : @core.Mesh? = None
  for m in scene.meshes {
    if skin_mesh is None && m.skeleton() is Some(_) {
      skin_mesh = Some(m)
    }
    if morph_mesh is None && m.morph_targets() is Some(_) {
      morph_mesh = Some(m)
    }
  }
  let sk = skin_mesh.unwrap().skeleton().unwrap()
  let mp = morph_mesh.unwrap().morph_targets().unwrap()

  assert_eq(sk.bone_count, s8gg_int(structure.get("boneCount").unwrap()))
  assert_eq(
    sk.has_eight_influences(),
    s8gg_bool(structure.get("hasJoints1").unwrap()),
  )
  assert_eq(mp.count, s8gg_int(structure.get("morphCount").unwrap()))
  assert_eq(
    s8gg_str(structure.get("boneTextureFormat").unwrap()),
    "rgba32float",
  )
  assert_eq(s8gg_num_val(structure.get("morphDeltasUsage").unwrap()), 136.0)
  assert_eq(s8gg_num_val(structure.get("morphWeightsUsage").unwrap()), 136.0)

  // Exact f32 CPU mirror comparisons against pinned upstream runtime outputs.
  s8gg_exact_f32(sk.weights, take_n("weights"), prefix + "_weights")
  let joints_d = FixedArray::make(sk.joints.length(), 0.0)
  for i, j in sk.joints {
    joints_d[i] = j.to_double()
  }
  s8gg_exact_f32(joints_d, take_n("joints"), prefix + "_joints")
  let has_j1 = s8gg_bool(structure.get("hasJoints1").unwrap())
  if has_j1 {
    let j1 = sk.joints1.unwrap()
    let j1d = FixedArray::make(j1.length(), 0.0)
    for i, j in j1 {
      j1d[i] = j.to_double()
    }
    s8gg_exact_f32(j1d, take_n("joints1"), prefix + "_joints1")
    s8gg_exact_f32(
      sk.weights1.unwrap(),
      take_n("weights1"),
      prefix + "_weights1",
    )
  }
  let bm_exp = take_n("bone_matrices")
  assert_eq(sk.bone_matrices.length(), bm_exp.length())
  for i in 0..<sk.bone_matrices.length() {
    s8gg_close(
      sk.bone_matrices[i],
      bm_exp[i],
      prefix + "_bone_matrices[" + i.to_string() + "]",
    )
  }
  // Missing IBM defaults to identity — verified exactly via `ibm` golden below.
  // Check IBM itself via internal loader helper against upstream extractSkin.
  let worlds = try! compute_world_matrices(doc)
  // ibm from skin index's mesh world: use compute_world_matrices for exact mesh node world.
  let skin_node_world = worlds[skin_node_world_index(doc)]
  let (_, ibm_exact, _) = gltf_skin_joints_and_ibm(
    doc, 0, skin_node_world, worlds,
  )
  s8gg_exact_f32(ibm_exact, take_n("ibm"), prefix + "_ibm")
  s8gg_exact_f32(mp.weights, take_n("morph_weights"), prefix + "_morph_weights")
  s8gg_exact_f32(
    s8gg_pack_deltas(mp),
    take_n("morph_deltas"),
    prefix + "_morph_deltas",
  )

  // GPU layout sizes / bytesPerRow from upstream createSkeleton/createMorphTargets.
  let gpu_layout = take_n("skeleton_gpu_layout")
  assert_eq(gpu_layout.length(), 12)
  assert_eq(gpu_layout[0].to_int(), sk.bone_count)
  assert_eq(gpu_layout[1].to_int(), sk.bone_count * 4)
  assert_eq(gpu_layout[2].to_int(), 1)
  assert_eq(
    gpu_layout[3].to_int(),
    (@gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST).to_int(),
  )
  assert_eq(gpu_layout[4].to_int(), sk.bone_count * 4 * 16)
  let log = mock.log()
  assert_true(
    log.contains(
      "create_buffer(size=" + gpu_layout[7].to_int().to_string() + ",",
    ),
  )
  assert_true(
    log.contains(
      "create_buffer(size=" + gpu_layout[8].to_int().to_string() + ",",
    ),
  )
  if gpu_layout[9] > 0.0 {
    assert_true(
      log.contains(
        "create_buffer(size=" + gpu_layout[9].to_int().to_string() + ",",
      ),
    )
    assert_true(
      log.contains(
        "create_buffer(size=" + gpu_layout[10].to_int().to_string() + ",",
      ),
    )
  }

  // Weights buffer header + every initial weight byte compared byte-for-byte
  // against the actual mock upload, not just the golden array length.
  let w_bytes = take_n("morph_weights_buf_bytes")
  assert_eq(w_bytes.length(), 16 + mp.count * 4)
  let w_u32_0 = w_bytes[0].to_int()
  assert_eq(w_u32_0, mp.count)
  let mut exact_weights_payload = false
  for payload in mock.buffer_write_payloads() {
    if payload.length() == w_bytes.length() {
      let mut same = true
      for i in 0..<payload.length() {
        if payload[i].to_int().to_double() != w_bytes[i] {
          same = false
        }
      }
      if same {
        exact_weights_payload = true
      }
    }
  }
  assert_true(
    exact_weights_payload,
    msg="initial morph weights buffer bytes mismatch",
  )

  // Groups public contract from upstream createAnimationGroups.
  let exp_groups = s8gg_arr(take_t("groups"))
  assert_eq(container.animation_groups.length(), exp_groups.length())
  for gi, egj in exp_groups {
    let eg = s8gg_obj(egj)
    let g = container.animation_groups[gi]
    assert_eq(g.name, s8gg_str(eg.get("name").unwrap()))
    assert_eq(g.is_playing, s8gg_bool(eg.get("isPlaying").unwrap()))
    assert_eq(g.duration, s8gg_num_val(eg.get("duration").unwrap()))
    assert_eq(g.frame_rate, s8gg_num_val(eg.get("frameRate").unwrap()))
    assert_eq(g.current_time, s8gg_num_val(eg.get("currentTime").unwrap()))
    assert_eq(g.weight, s8gg_num_val(eg.get("weight").unwrap()))
    assert_eq(g.loop_animation, s8gg_bool(eg.get("loopAnimation").unwrap()))
    let tlist = s8gg_arr(eg.get("targets").unwrap())
    assert_eq(g.targeted_animations.length(), tlist.length())
    for ti, tj in tlist {
      let t = s8gg_obj(tj)
      assert_eq(
        g.targeted_animations[ti].target_name,
        s8gg_jstr(t.get("targetName").unwrap()),
      )
      assert_eq(
        g.targeted_animations[ti].node_index,
        s8gg_jint(t.get("nodeIndex").unwrap()),
      )
      assert_eq(
        g.targeted_animations[ti].path,
        s8gg_str(t.get("path").unwrap()),
      )
    }
  }
  let durations = take_n("clip_durations")
  assert_eq(durations.length(), container.animation_groups.length())

  // Sampler input/output arrays from internal loader parser vs parseAnimationData.
  let nm : Map[Int32, Array[@core.Mesh]] = Map([])
  let mut mesh_cursor = 0
  match doc.json.get("nodes") {
    Some(Json::Array(node_items)) =>
      for ni, nj in node_items {
        match nj {
          Json::Object(n) =>
            match n.get("mesh") {
              Some(Json::Number(midx, ..)) =>
                match doc.json.get("meshes") {
                  Some(Json::Array(meshes)) => {
                    let m_entry = meshes[midx.to_int()]
                    match m_entry {
                      Json::Object(mm) =>
                        match mm.get("primitives") {
                          Some(Json::Array(prims)) => {
                            let list : Array[@core.Mesh] = []
                            for _ in 0..<prims.length() {
                              if mesh_cursor < scene.meshes.length() {
                                list.push(scene.meshes[mesh_cursor])
                                mesh_cursor += 1
                              }
                            }
                            nm.set(ni, list)
                          }
                          _ => ()
                        }
                      _ => ()
                    }
                  }
                  _ => ()
                }
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }
  let parse_state = AssetBuildState::{
    doc,
    engine,
    textures: Map([]),
    orm_composites: Map([]),
    worlds,
    materials: Map([]),
    geometries: Map([]),
    node_map: Map([]),
    node_meshes: nm,
    created_meshes: [],
    interleave_pool: Map([]),
  }
  let parsed = parse_gltf_animation_data(parse_state).unwrap()
  let mut exp_inputs = take_n("sampler_inputs")
  let mut exp_outputs = take_n("sampler_outputs")
  let act_inputs : Array[Double] = []
  let act_outputs : Array[Double] = []
  for clip in parsed.clips {
    for s in clip.samplers {
      for v in s.input {
        act_inputs.push(v)
      }
      for v in s.output {
        act_outputs.push(v)
      }
    }
  }
  assert_eq(act_inputs.length(), exp_inputs.length())
  assert_eq(act_outputs.length(), exp_outputs.length())
  s8gg_exact_f32(
    FixedArray::from_array(act_inputs),
    exp_inputs,
    prefix + "_sampler_inputs",
  )
  s8gg_exact_f32(
    FixedArray::from_array(act_outputs),
    exp_outputs,
    prefix + "_sampler_outputs",
  )
  exp_inputs = FixedArray::make(0, 0.0)
  exp_outputs = exp_inputs
  let _ = exp_inputs

  // Node rest TRS and excluded indices + morph binding discovery.
  let rest_trs = take_n("node_rest_trs")
  let parsed_rest = try! gltf_rest_nodes(doc)
  assert_eq(rest_trs.length(), parsed_rest.length() * 12)
  for i, r in parsed_rest {
    let off = i * 12
    let vals = [r.tx, r.ty, r.tz, r.rx, r.ry, r.rz, r.rw, r.sx, r.sy, r.sz]
    // parentIdx at off, hasMatrix at off+11, TRS at off+1..off+10.
    assert_eq(r.parent_idx, rest_trs[off].to_int())
    for c in 0..<10 {
      s8gg_close(vals[c], rest_trs[off + 1 + c], "node_rest_trs")
    }
  }
  let excluded_exp = s8gg_arr(structure.get("excludedSorted").unwrap())
  let parsed_excl : Array[Int32] = []
  for e in parsed.excluded_node_indices {
    if !parsed_excl.contains(e) {
      parsed_excl.push(e)
    }
  }
  parsed_excl.sort()
  assert_eq(excluded_exp.length(), parsed_excl.length())
  for i in 0..<excluded_exp.length() {
    assert_eq(s8gg_int(excluded_exp[i]), parsed_excl[i])
  }
  let mb_nodes = take_n("morph_binding_nodes")
  assert_eq(parsed.morph_bindings.length(), mb_nodes.length() / 2)
  for i, mb in parsed.morph_bindings {
    assert_eq(mb.node_idx, mb_nodes[i * 2].to_int())
    assert_eq(mb.target_count, mb_nodes[i * 2 + 1].to_int())
  }

  // Structural text assertions.
  let names_exp = s8gg_arr(structure.get("nodeNames").unwrap())
  assert_eq(names_exp.length(), parsed.node_names.length())
  for i in 0..<names_exp.length() {
    assert_eq(parsed.node_names[i], s8gg_jstr(names_exp[i]))
  }
  let interp_exp = s8gg_arr(structure.get("samplerInterpolations").unwrap())
  assert_eq(interp_exp.length(), parsed.clips.length())
  for ci, rowj in interp_exp {
    let row = s8gg_arr(rowj)
    assert_eq(row.length(), parsed.clips[ci].samplers.length())
    for si in 0..<row.length() {
      assert_eq(
        @core.animation_interp_code(parsed.clips[ci].samplers[si].interpolation),
        s8gg_int(row[si]),
      )
    }
  }
  assert_eq(
    s8gg_int(structure.get("skeletonBindingCount").unwrap()),
    parsed.skeletons.length(),
  )
  let sj_nodes = s8gg_arr(structure.get("skeletonJointNodes").unwrap())
  let sb_counts = s8gg_arr(structure.get("skeletonBoneCounts").unwrap())
  for i, sb in parsed.skeletons {
    let exp_j = s8gg_arr(sj_nodes[i])
    assert_eq(sb.joint_nodes.length(), exp_j.length())
    for j in 0..<exp_j.length() {
      assert_eq(sb.joint_nodes[j], s8gg_int(exp_j[j]))
    }
    assert_eq(sb.bone_count, s8gg_int(sb_counts[i]))
  }
  let _ = structure.get("targetNames")
  assert_true(
    morph_target_names_match(mp.names, structure.get("targetNames").unwrap()),
  )
  for _, m in scene.meshes {
    @core.dispose_mesh_gpu(m)
  }
  @core.flush_gpu_retirements(engine)
}

///|
fn skin_node_world_index(doc : GltfDocument) -> Int32 {
  match doc.json.get("nodes") {
    Some(Json::Array(items)) => {
      for i, item in items {
        match item {
          Json::Object(m) => if m.get("skin") is Some(_) { return i }
          _ => ()
        }
      }
      0
    }
    _ => 0
  }
}

///|
fn morph_target_names_match(actual : Array[String]?, expected : Json) -> Bool {
  match (actual, expected) {
    (None, Json::Null) => true
    (Some(a), Json::Array(b)) => {
      if a.length() != b.length() {
        return false
      }
      for i in 0..<a.length() {
        if !(b[i] is Json::String(s) && s == a[i]) {
          return false
        }
      }
      true
    }
    _ => false
  }
}

///|
test "S8 glTF skin/morph/animation fixtures match pinned upstream goldens" {
  let legacy_ids = [
    "core_position", "core_normal", "core_uv", "core_indices", "sparse_position",
    "interleave_p_stride", "interleave_p_offset", "interleave_n_stride", "interleave_u_offset",
    "interleave_vertex_count", "interleave_index_count", "smooth_normals", "sequential_indices_u16",
    "color_vec3_u8", "color_vec4_u16", "uv_u8", "core_node_world", "instancing_translation",
    "instancing_primitive_count",
  ]
  let consumed : Array[String] = []
  for id in legacy_ids {
    let values = s8gg_num(id)
    assert_true(values.length() > 0, msg="legacy golden non-empty: " + id)
    consumed.push(id)
  }
  s8gg_check_fixture("rig", fixture_animation_rig, consumed)
  s8gg_check_fixture("skin4", fixture_skin4_normalized, consumed)
  s8gg_check_fixture("skin8", fixture_skin8_interleaved, consumed)

  // Fail-closed completeness: every emitted golden id is consumed exactly once.
  let total = gltf_number_goldens.length() + gltf_text_goldens.length()
  assert_eq(consumed.length(), total)
  for entry in gltf_number_goldens {
    assert_eq(
      consumed.filter(fn(c) { c == entry.id }).length(),
      1,
      msg="golden consumed once: " + entry.id,
    )
  }
  for entry in gltf_text_goldens {
    assert_eq(
      consumed.filter(fn(c) { c == entry.id }).length(),
      1,
      msg="text golden consumed once: " + entry.id,
    )
  }
}

///|
test "S8 animation error fixtures raise exact validation errors and roll back GPU resources" {
  let cases = [
    (
      fixture_anim_error_rotation_arity, "glTF: animation output has the wrong component count for its target path",
    ),
    (
      fixture_anim_error_cubic_layout, "glTF: animation output length does not match its sampler input and interpolation",
    ),
    (
      fixture_anim_error_nonmonotonic_input, "glTF: animation input times must be finite and monotonically increasing",
    ),
    (
      fixture_anim_error_weights_arity, "glTF: morph weight animation output must be SCALAR",
    ),
  ]
  for pair in cases {
    let (engine, mock) = s8gg_engine_mock()
    mock.set_on_submitted_work_done(@mock.MockOutcome::Ok)
    let doc = try! resolve_gltf_buffers(try! parse_gltf_bytes(pair.0), Map([]))
    let before_buf_destroy = s8gg_count_substr(mock.log(), "buffer_destroy")
    let before_tex_destroy = s8gg_count_substr(mock.log(), "texture_destroy")
    let err_msg = try {
      let _ = build_gltf_asset(engine, doc, Map([]), Map([]))
      "NO_ERROR"
    } catch {
      e => (e : GltfError).message()
    }
    assert_eq(err_msg, pair.1)
    @core.flush_gpu_retirements(engine)
    // Rollback retired mesh geometry buffers, skin vertex buffers and bone texture.
    let after_buf_destroy = s8gg_count_substr(mock.log(), "buffer_destroy")
    let after_tex_destroy = s8gg_count_substr(mock.log(), "texture_destroy")
    assert_true(
      after_buf_destroy - before_buf_destroy >= 5,
      msg="rollback buffer destroys: " + after_buf_destroy.to_string(),
    )
    assert_true(
      after_tex_destroy - before_tex_destroy >= 1,
      msg="rollback bone texture destroy: " + after_tex_destroy.to_string(),
    )

    // Engine stays usable and clean after failed load rollback.
    let good_doc = try! resolve_gltf_buffers(
      try! parse_gltf_bytes(fixture_skin4_normalized),
      Map([]),
    )
    let good = try! build_gltf_asset(engine, good_doc, Map([]), Map([]))
    assert_eq(good.animation_groups.length(), 2)
    let scene = @core.create_scene_context(engine.surfaces[0])
    try! @core.add_to_scene(scene, @core.SceneEntity::Container(good))
    assert_eq(scene.meshes.length(), 2)
    for m in scene.meshes {
      @core.dispose_mesh_gpu(m)
    }
    @core.flush_gpu_retirements(engine)
  }
}
