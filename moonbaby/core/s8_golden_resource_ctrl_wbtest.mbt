// Upstream S8 animation goldens — JSON helpers, resource and controller runners.

///|
fn ag_obj(j : Json) -> Map[String, Json] {
  match j {
    Json::Object(m) => m
    _ => abort("expected JSON object")
  }
}

///|
fn ag_arr(j : Json) -> Array[Json] {
  match j {
    Json::Array(a) => a
    _ => abort("expected JSON array")
  }
}

///|
fn ag_arr_list(j : Json) -> Array[Json] {
  match j {
    Json::Null => []
    _ => ag_arr(j)
  }
}

///|
fn ag_int(j : Json) -> Int32 {
  match j {
    Json::Number(n, ..) => n.to_int()
    _ => abort("expected JSON int")
  }
}

///|
fn ag_num(j : Json) -> Double {
  match j {
    Json::Number(n, ..) => n
    _ => abort("expected JSON number")
  }
}

///|
fn ag_bool(j : Json) -> Bool {
  match j {
    Json::True => true
    Json::False => false
    _ => abort("expected JSON bool")
  }
}

///|
fn ag_str(j : Json) -> String {
  match j {
    Json::String(s) => s
    _ => abort("expected JSON string")
  }
}

///|
fn ag_opt_num(j : Json) -> Double? {
  match j {
    Json::Number(n, ..) => Some(n)
    _ => None
  }
}

///|
fn ag_opt_int(j : Json) -> Int32? {
  match j {
    Json::Number(n, ..) => Some(n.to_int())
    _ => None
  }
}

///|
fn ag_opt_bool(j : Json) -> Bool? {
  match j {
    Json::True => Some(true)
    Json::False => Some(false)
    _ => None
  }
}

///|
fn ag_field(m : Map[String, Json], key : String) -> Json {
  m.get(key).unwrap_or(@json.null)
}

///|
fn ag_nums(j : Json) -> FixedArray[Double] {
  let items = ag_arr(j)
  let out = FixedArray::make(items.length(), 0.0)
  for i, item in items {
    out[i] = ag_num(item)
  }
  out
}

///|
fn ag_ints(j : Json) -> Array[Int32] {
  let items = ag_arr(j)
  let out : Array[Int32] = []
  for item in items {
    out.push(ag_int(item))
  }
  out
}

///|
fn ag_strings(j : Json) -> Array[String] {
  let items = ag_arr(j)
  let out : Array[String] = []
  for item in items {
    out.push(ag_str(item))
  }
  out
}

///|
fn ag_json(id : String, text : String) -> Json {
  @json.parse(text) catch {
    _ => abort("bad golden JSON in " + id)
  }
}

///|
fn ag_find_case(id : String) -> AnimationGoldenCase {
  for c in animation_golden_cases {
    if c.id == id {
      return c
    }
  }
  abort("missing animation golden case: " + id)
}

///|
fn ag_engine_mock() -> (EngineContext, @mock.MockBackend) {
  let mock = @mock.MockBackend::new()
  let res : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { res.val = Some(e) },
    on_error=fn(_) { abort("engine failed") },
  )
  (res.val.unwrap(), mock)
}

///|
fn ag_exact_list(
  actual : FixedArray[Double],
  expected : FixedArray[Double],
  label : String,
) -> Unit {
  if actual.length() != expected.length() {
    abort(
      label +
      " length mismatch: " +
      actual.length().to_string() +
      " vs " +
      expected.length().to_string(),
    )
  }
  for i in 0..<actual.length() {
    if actual[i] != expected[i] {
      abort(
        label +
        "[" +
        i.to_string() +
        "]: actual=" +
        actual[i].to_string() +
        " expected=" +
        expected[i].to_string(),
      )
    }
  }
}

///|
fn ag_near(
  actual : Double,
  expected : Double,
  tol : Double,
  label : String,
) -> Unit raise {
  assert_true(
    (actual - expected).abs() <= tol,
    msg=label + ": " + actual.to_string() + " vs " + expected.to_string(),
  )
}

///|
fn ag_count_substr(s : String, needle : String) -> Int32 {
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
fn ag_interp(code : Int32) -> AnimationInterpolation {
  match code {
    0 => AnimationInterpolation::Linear
    1 => AnimationInterpolation::Step
    _ => AnimationInterpolation::CubicSpline
  }
}

///|
fn ag_path(code : Int32) -> AnimationPath {
  match code {
    0 => AnimationPath::Translation
    1 => AnimationPath::Rotation
    2 => AnimationPath::Scale
    _ => AnimationPath::Weights
  }
}

///|
fn ag_clip_from_json(j : Json) -> AnimationClip {
  let m = ag_obj(j)
  let samplers : Array[AnimationSampler] = []
  for s in ag_arr(ag_field(m, "samplers")) {
    let sm = ag_obj(s)
    samplers.push(
      AnimationSampler::new(
        ag_nums(ag_field(sm, "input")),
        ag_nums(ag_field(sm, "output")),
        ag_interp(ag_int(ag_field(sm, "interpolation"))),
      ),
    )
  }
  let channels : Array[AnimationChannel] = []
  for c in ag_arr(ag_field(m, "channels")) {
    let cm = ag_obj(c)
    channels.push({
      sampler_idx: ag_int(ag_field(cm, "samplerIdx")),
      node_idx: ag_int(ag_field(cm, "nodeIdx")),
      path: ag_path(ag_int(ag_field(cm, "path"))),
    })
  }
  AnimationClip::{
    name: match ag_field(m, "name") {
      Json::String(s) => s
      _ => ""
    },
    channels,
    samplers,
    duration: ag_num(ag_field(m, "duration")),
    start_time: ag_opt_num(ag_field(m, "startTime")),
    frame_rate: ag_opt_num(ag_field(m, "frameRate")),
    metadata: None,
  }
}

///|
fn ag_nodes_from_json(j : Json) -> Array[NodeRest] {
  let out : Array[NodeRest] = []
  for nj in ag_arr(j) {
    let n = ag_obj(nj)
    let f = fn(k : String, def : Double) -> Double {
      match ag_field(n, k) {
        Json::Number(v, ..) => v
        _ => def
      }
    }
    out.push({
      parent_idx: ag_int(ag_field(n, "parentIdx")),
      matrix: match ag_field(n, "matrix") {
        Json::Array(_) => Some(ag_nums(ag_field(n, "matrix")))
        _ => None
      },
      tx: f("tx", 0.0),
      ty: f("ty", 0.0),
      tz: f("tz", 0.0),
      rx: f("rx", 0.0),
      ry: f("ry", 0.0),
      rz: f("rz", 0.0),
      rw: f("rw", 1.0),
      sx: f("sx", 1.0),
      sy: f("sy", 1.0),
      sz: f("sz", 1.0),
    })
  }
  out
}

///|

///|
fn ag_run_resource_case(case : AnimationGoldenCase) -> Unit raise {
  let input = ag_obj(ag_json(case.id, case.input_json))
  let exp = ag_obj(ag_json(case.id, case.expected_json))
  let kind = ag_str(ag_field(input, "kind"))
  let pair = ag_engine_mock()
  let engine = pair.0
  let mock = pair.1
  if kind == "skeleton" {
    let joints_arr = ag_ints(ag_field(input, "joints"))
    let joints = FixedArray::make(joints_arr.length(), 0)
    for i, v in joints_arr {
      joints[i] = v
    }
    let weights = ag_nums(ag_field(input, "weights"))
    let bone_count = ag_int(ag_field(input, "boneCount"))
    let bone_data = ag_nums(ag_field(input, "boneData"))
    let j1j = ag_field(input, "joints1")
    let w1j = ag_field(input, "weights1")
    let j1 : FixedArray[Int32]? = match j1j {
      Json::Array(_) => {
        let ia = ag_ints(j1j)
        let fa = FixedArray::make(ia.length(), 0)
        for i, v in ia {
          fa[i] = v
        }
        Some(fa)
      }
      _ => None
    }
    let w1 : FixedArray[Double]? = match w1j {
      Json::Array(_) => Some(ag_nums(w1j))
      _ => None
    }
    let before_payloads = mock.buffer_write_payloads().length()
    let sk = create_skeleton_data(
      engine, joints, weights, bone_count, bone_data, j1, w1,
    )
    assert_eq(sk.bone_count, ag_int(ag_field(exp, "boneCount")))
    let tex = ag_obj(ag_field(exp, "tex"))
    assert_eq(ag_int(ag_field(tex, "width")), sk.bone_count * 4)
    assert_eq(ag_int(ag_field(tex, "height")), 1)
    assert_eq(ag_str(ag_field(tex, "format")), "rgba32float")
    assert_eq(
      ag_int(ag_field(tex, "usage")),
      (@gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST).to_int(),
    )
    let btw = ag_obj(ag_field(exp, "boneTexWrite"))
    assert_eq(ag_int(ag_field(btw, "a")), sk.bone_count * 4)
    assert_eq(ag_int(ag_field(btw, "b")), sk.bone_count * 4 * 16)
    assert_eq(ag_int(ag_field(btw, "c")), 1)
    ag_exact_list(
      sk.bone_matrices,
      ag_nums(ag_field(btw, "floats")),
      "bone upload",
    )
    ag_exact_list(
      sk.bone_matrices,
      ag_nums(ag_field(exp, "boneMatrices")),
      "bone matrices",
    )
    ag_exact_list(sk.weights, ag_nums(ag_field(exp, "weights")), "sk weights")
    let j_d = FixedArray::make(sk.joints.length(), 0.0)
    for i, v in sk.joints {
      j_d[i] = v.to_double()
    }
    ag_exact_list(j_d, ag_nums(ag_field(exp, "joints")), "sk joints")
    assert_eq(sk.joints1 is Some(_), ag_bool(ag_field(exp, "hasJoints1")))
    assert_eq(sk.weights1 is Some(_), ag_bool(ag_field(exp, "hasWeights1")))
    if sk.joints1 is Some(j1v) {
      let j1d = FixedArray::make(j1v.length(), 0.0)
      for i, v in j1v {
        j1d[i] = v.to_double()
      }
      ag_exact_list(j1d, ag_nums(ag_field(exp, "joints1")), "sk joints1")
      ag_exact_list(
        sk.weights1.unwrap(),
        ag_nums(ag_field(exp, "weights1")),
        "sk weights1",
      )
    }
    // Buffer allocation sizes (weights are f32 = 4 bytes/elem) appear in mock log.
    let log = mock.log()
    for sizej in ag_arr(ag_field(exp, "bufferSizes")) {
      assert_true(
        log.contains(
          "create_buffer(size=" + ag_num(sizej).to_int().to_string() + ",",
        ),
        msg="missing buffer size " + ag_num(sizej).to_int().to_string(),
      )
    }
    // Initial vertex buffer write payloads: exact u32 joint and f32 weight bytes.
    let new_payloads = mock.buffer_write_payloads()
    assert_eq(
      new_payloads.length() - before_payloads,
      4 - (if sk.joints1 is None { 2 } else { 0 }),
    )
    ag_payload_u32(
      new_payloads[before_payloads],
      ag_nums(ag_field(exp, "joints")),
      "joint bytes",
    )
    ag_payload_f32(
      new_payloads[before_payloads + 1],
      ag_nums(ag_field(exp, "weights")),
      "weight bytes",
    )
    if sk.joints1 is Some(_) {
      ag_payload_u32(
        new_payloads[before_payloads + 2],
        ag_nums(ag_field(exp, "joints1")),
        "joint1 bytes",
      )
      ag_payload_f32(
        new_payloads[before_payloads + 3],
        ag_nums(ag_field(exp, "weights1")),
        "weight1 bytes",
      )
    }
    release_skeleton_data(sk)
    flush_gpu_retirements(engine)
  } else {
    // Morph target GPU bytes, 16-byte header and setMorphTargetWeights offset/bytes.
    let targets_json = ag_arr(ag_field(input, "targets"))
    let targets : Array[MorphTargetGeometry] = []
    for tj in targets_json {
      let tm = ag_obj(tj)
      targets.push({
        positions: ag_nums(ag_field(tm, "positions")),
        normals: match ag_field(tm, "normals") {
          Json::Array(_) => Some(ag_nums(ag_field(tm, "normals")))
          _ => None
        },
      })
    }
    let vc = ag_int(ag_field(input, "vertexCount"))
    let iw = ag_nums(ag_field(input, "initialWeights"))
    let names_j = ag_field(input, "names")
    let mt = match names_j {
      Json::Array(_) =>
        create_morph_targets(
          engine,
          targets,
          vc,
          Some(iw),
          names=ag_strings(names_j),
        )
      _ => create_morph_targets(engine, targets, vc, Some(iw))
    }
    assert_eq(mt.count, ag_int(ag_field(exp, "count")))
    ag_exact_list(
      mt.weights,
      ag_nums(ag_field(exp, "initialWeightsNormalized")),
      "morph init weights",
    )
    let delta_expected = ag_nums(ag_field(exp, "deltasFloats"))
    let mut delta_idx = 0
    for target in mt.targets {
      for v in 0..<mt.vertex_count() {
        let src = v * 3
        let expected_v = [
          target.positions[src],
          target.positions[src + 1],
          target.positions[src + 2],
        ]
        for c in 0..<3 {
          assert_eq(expected_v[c], delta_expected[delta_idx])
          delta_idx += 1
        }
        for c in 0..<3 {
          let nv = match target.normals {
            Some(n) => n[src + c]
            None => 0.0
          }
          assert_eq(nv, delta_expected[delta_idx])
          delta_idx += 1
        }
      }
    }
    assert_eq(delta_idx, delta_expected.length())
    // Verify exact initial weights buffer bytes from mock write_buffer payloads.
    let payloads = mock.buffer_write_payloads()
    let expected_bytes = ag_nums(ag_field(exp, "weightsInitBytes"))
    let mut found_weights_bytes = false
    for p in payloads {
      if p.length() == expected_bytes.length() &&
        p.length() == 16 + mt.count * 4 {
        let mut all_match = true
        for bi in 0..<p.length() {
          if p[bi].to_int().to_double() != expected_bytes[bi] {
            all_match = false
          }
        }
        if all_match {
          found_weights_bytes = true
        }
      }
    }
    assert_true(
      found_weights_bytes,
      msg="initial morph weights buffer bytes must match upstream",
    )
    assert_true(
      mock
      .log()
      .contains(
        "create_buffer(size=" +
        ag_int(ag_field(exp, "weightsBufferSize")).to_string() +
        ",usage=136",
      ),
    )
    assert_eq(ag_int(ag_field(exp, "deltasUsage")), 136)
    assert_eq(ag_int(ag_field(exp, "weightsUsage")), 136)

    let updates_in = ag_arr(ag_field(input, "updates"))
    let updates_exp = ag_arr(ag_field(exp, "updates"))
    assert_eq(updates_in.length(), updates_exp.length())
    for ui in 0..<updates_in.length() {
      let before_p = mock.buffer_write_payloads().length()
      try! set_morph_target_weights(engine, mt, ag_nums(updates_in[ui]))
      let after_p = mock.buffer_write_payloads()
      let new_count = after_p.length() - before_p
      let exp_u = ag_obj(updates_exp[ui])
      let exp_uploads = ag_arr(ag_field(exp_u, "uploads"))
      assert_eq(new_count, exp_uploads.length())
      for k in 0..<new_count {
        let p = after_p[before_p + k]
        let upj = ag_obj(exp_uploads[k])
        assert_eq(ag_int(ag_field(upj, "kind")), 1)
        assert_eq(ag_int(ag_field(upj, "a")), 16) // upstream offset 16
        assert_eq(p.length(), ag_int(ag_field(upj, "b")))
        let exp_floats = ag_nums(ag_field(upj, "floats"))
        assert_eq(p.length(), exp_floats.length() * 4)
        for fi in 0..<exp_floats.length() {
          let word = read_u32_le_core(p, fi * 4)
          let fval = @float.Float::reinterpret_from_uint(word).to_double()
          assert_eq(fval, exp_floats[fi])
        }
      }
      ag_exact_list(
        mt.weights,
        ag_nums(ag_field(exp_u, "weights")),
        "morph update weights",
      )
    }
    release_morph_targets(mt)
    flush_gpu_retirements(engine)
  }
}

///|
fn read_u32_le_core(data : Bytes, offset : Int32) -> UInt32 {
  data[offset].to_int().reinterpret_as_uint() |
  (data[offset + 1].to_int().reinterpret_as_uint() << 8) |
  (data[offset + 2].to_int().reinterpret_as_uint() << 16) |
  (data[offset + 3].to_int().reinterpret_as_uint() << 24)
}

///|
fn ag_run_controller_case(case : AnimationGoldenCase) -> Unit raise {
  let input = ag_obj(ag_json(case.id, case.input_json))
  let exp = ag_obj(ag_json(case.id, case.expected_json))
  let clip = ag_clip_from_json(ag_field(input, "clip"))
  let nodes = ag_nodes_from_json(ag_field(input, "nodes"))
  let pair = ag_engine_mock()
  let engine = pair.0
  let mock = pair.1

  let target_idx_arr = ag_ints(ag_field(input, "targetNodes"))
  let live_nodes : Array[&SceneNode] = []
  let node_targets : Array[AnimationNodeTarget?] = []
  for i, n in nodes {
    let tn = create_transform_node("gnode-" + i.to_string())
    tn.position().set(n.tx, n.ty, n.tz)
    tn.rotation_quaternion().set(n.rx, n.ry, n.rz, n.rw)
    tn.scaling().set(n.sx, n.sy, n.sz)
    let nr : &SceneNode = tn
    live_nodes.push(nr)
    if target_idx_arr.contains(i) {
      node_targets.push(Some(AnimationNodeTarget::new(nr)))
    } else {
      node_targets.push(None)
    }
  }
  let excluded = ag_ints(ag_field(input, "excluded"))
  let names : Array[String?] = []
  for nj in ag_arr(ag_field(input, "nodeNames")) {
    match nj {
      Json::String(s) => names.push(Some(s))
      _ => names.push(None)
    }
  }

  let sk_bindings : Array[SkeletonBinding] = []
  let sk_data_list : Array[SkeletonData] = []
  for sj in ag_arr(ag_field(input, "skeletons")) {
    let sm = ag_obj(sj)
    let bc = ag_int(ag_field(sm, "boneCount"))
    let sk = create_skeleton_data(
      engine,
      FixedArray::make(bc * 4, 0),
      FixedArray::make(bc * 4, 0.25),
      bc,
      ag_nums(ag_field(sm, "initialBoneMatrices")),
      None,
      None,
    )
    if ag_opt_bool(ag_field(sm, "disposed")).unwrap_or(false) {
      release_skeleton_data(sk)
    }
    sk_data_list.push(sk)
    sk_bindings.push(
      SkeletonBinding::with_runtime(
        ag_ints(ag_field(sm, "jointNodes")),
        ag_nums(ag_field(sm, "ibm")),
        ag_nums(ag_field(sm, "invMeshWorld")),
        bc,
        sk,
      ),
    )
  }
  let mb_bindings : Array[MorphBinding] = []
  let mb_data_list : Array[MorphTargetData] = []
  for mj in ag_arr(ag_field(input, "morphs")) {
    let mm = ag_obj(mj)
    let tc = ag_int(ag_field(mm, "targetCount"))
    let geoms : Array[MorphTargetGeometry] = []
    for _ in 0..<tc {
      geoms.push({ positions: FixedArray::make(3, 0.0), normals: None, })
    }
    let mt = create_morph_targets(
      engine,
      geoms,
      1,
      Some(ag_nums(ag_field(mm, "initialWeights"))),
    )
    if ag_opt_bool(ag_field(mm, "disposed")).unwrap_or(false) {
      release_morph_targets(mt)
    }
    mb_data_list.push(mt)
    mb_bindings.push(
      MorphBinding::with_runtime(ag_int(ag_field(mm, "nodeIdx")), tc, mt),
    )
  }

  let ctrl = create_animation_controller(
    clip,
    nodes,
    sk_bindings,
    mb_bindings,
    node_targets~,
    excluded_node_indices=excluded,
    node_names=names,
  )
  let steps_in = ag_arr(ag_field(input, "steps"))
  let steps_exp = ag_arr(ag_field(exp, "steps"))
  assert_eq(steps_in.length(), steps_exp.length())
  for si in 0..<steps_in.length() {
    let sm = ag_obj(steps_in[si])
    ctrl.playing = ag_bool(ag_field(sm, "playing"))
    ctrl.looping = ag_bool(ag_field(sm, "loop"))
    ctrl.speed_ratio = ag_num(ag_field(sm, "speedRatio"))
    if ag_opt_num(ag_field(sm, "time")) is Some(t) {
      ctrl.time = t
    }
    match ag_field(sm, "mask") {
      Json::Object(mm) => {
        let m = create_animation_group_mask(
          names=ag_strings(ag_field(mm, "names")),
          mode=if ag_int(ag_field(mm, "mode")) == 0 { Include } else { Exclude },
        )
        m.disabled = ag_bool(ag_field(mm, "disabled"))
        ctrl.set_mask(Some(m))
      }
      _ => ctrl.set_mask(None)
    }
    let tex_before = ag_count_substr(mock.log(), "queue_write_texture(")
    let buf_before = mock.buffer_write_payloads().length()
    ctrl.tick(ag_num(ag_field(sm, "deltaMs")))
    let tex_after = ag_count_substr(mock.log(), "queue_write_texture(")
    let buf_after = mock.buffer_write_payloads().length()

    let em = ag_obj(steps_exp[si])
    ag_near(ctrl.time, ag_num(ag_field(em, "time")), 1.0e-12, "ctrl.time")
    let exp_targets = ag_arr(ag_field(em, "targets"))
    assert_eq(exp_targets.length(), live_nodes.length())
    for ni in 0..<live_nodes.length() {
      let row = ag_nums(exp_targets[ni])
      let act = ag_live_trs(live_nodes[ni])
      ag_exact_list(act, row, "target node " + ni.to_string())
    }
    let exp_bones = ag_arr(ag_field(em, "bones"))
    assert_eq(exp_bones.length(), sk_data_list.length())
    for bi in 0..<sk_data_list.length() {
      ag_exact_list(
        sk_data_list[bi].bone_matrices,
        ag_nums(exp_bones[bi]),
        "boneMatrices[" + bi.to_string() + "]",
      )
    }
    // If all skeletons disposed, no new bone texture upload occurred.
    let mut any_alive_skel = false
    for sk in sk_data_list {
      if !sk.is_disposed() {
        any_alive_skel = true
      }
    }
    if !any_alive_skel {
      assert_eq(tex_after, tex_before)
    }
    let exp_morphs = ag_arr(ag_field(em, "morphs"))
    assert_eq(exp_morphs.length(), mb_data_list.length())
    for mi in 0..<mb_data_list.length() {
      ag_exact_list(
        mb_data_list[mi].weights,
        ag_nums(exp_morphs[mi]),
        "morph weights[" + mi.to_string() + "]",
      )
    }
    // Verify expected bone texture upload layout, payload floats and count.
    let exp_tex_uploads = ag_arr(ag_field(em, "texUploads"))
    assert_eq(tex_after - tex_before, exp_tex_uploads.length())
    for i, tu in exp_tex_uploads {
      let tm = ag_obj(tu)
      let w = ag_int(ag_field(tm, "a"))
      let h = ag_int(ag_field(tm, "c"))
      assert_eq(w, sk_data_list[i].bone_count * 4)
      assert_eq(h, 1)
      assert_eq(ag_int(ag_field(tm, "b")), w * 16)
      ag_exact_list(
        sk_data_list[i].bone_matrices,
        ag_nums(ag_field(tm, "floats")),
        "bone texture upload floats[" + i.to_string() + "]",
      )
    }
    let exp_buf_uploads = ag_arr(ag_field(em, "bufUploads"))
    assert_eq(buf_after - buf_before, exp_buf_uploads.length())
    for i, bu in exp_buf_uploads {
      let bm = ag_obj(bu)
      assert_eq(ag_int(ag_field(bm, "a")), 16)
      ag_exact_list(
        mb_data_list[i].weights,
        ag_nums(ag_field(bm, "floats")),
        "morph weight upload floats[" + i.to_string() + "]",
      )
      assert_eq(ag_int(ag_field(bm, "b")), mb_data_list[i].weights.length() * 4)
    }
  }
}

///|
fn ag_live_trs(n : &SceneNode) -> FixedArray[Double] {
  let p = n.position()
  let q = n.rotation_quaternion()
  let s = n.scaling()
  [p.x(), p.y(), p.z(), q.x(), q.y(), q.z(), q.w(), s.x(), s.y(), s.z()]
}

///|
fn ag_payload_u32(
  data : Bytes,
  expected : FixedArray[Double],
  label : String,
) -> Unit raise {
  assert_eq(data.length(), expected.length() * 4, msg=label + " length")
  for i in 0..<expected.length() {
    assert_eq(
      read_u32_le_core(data, i * 4).to_double(),
      expected[i],
      msg=label + "[" + i.to_string() + "]",
    )
  }
}

///|
fn ag_payload_f32(
  data : Bytes,
  expected : FixedArray[Double],
  label : String,
) -> Unit raise {
  assert_eq(data.length(), expected.length() * 4, msg=label + " length")
  for i in 0..<expected.length() {
    let actual = @float.Float::reinterpret_from_uint(
      read_u32_le_core(data, i * 4),
    ).to_double()
    assert_eq(actual, expected[i], msg=label + "[" + i.to_string() + "]")
  }
}
