// Upstream-generated S8 deformed picking goldens consumption (WGSL, BGL, vertex
// layouts, pipeline descriptors, bind sequences, CPU/snapshot/detailed math).

///|
fn pg_jfield(j : Json, k : String) -> Json {
  match j {
    Json::Object(m) => m.get(k).unwrap()
    _ => abort("expected JSON object for key " + k)
  }
}

///|
let s8pg_consumed : Array[String] = []

///|
fn s8pg_text(id : String) -> String {
  s8pg_consumed.push(id)
  pkg_find(id).text
}

///|
fn s8pg_nums(id : String) -> FixedArray[Double] {
  s8pg_consumed.push(id)
  pkg_find(id).numbers
}

///|
fn s8pg_fmt_vbl(layouts : Array[@gpu.VertexBufferLayout?]) -> String {
  let parts : Array[String] = []
  for l in layouts {
    match l {
      Some(vb) => {
        let attrs : Array[String] = []
        for a in vb.attributes {
          attrs.push(
            a.shader_location.to_string() +
            ":" +
            a.offset.to_string() +
            ":" +
            a.format.to_string(),
          )
        }
        parts.push(
          "stride=" +
          vb.array_stride.to_string() +
          "|step=vertex|attrs=" +
          attrs.join(","),
        )
      }
      None => ()
    }
  }
  parts.join(";")
}

///|
fn s8pg_fmt_bgl(entries : Array[@gpu.BindGroupLayoutEntry]) -> String {
  let parts : Array[String] = []
  for e in entries {
    let kind = match e.resource {
      Buffer(layout) =>
        match layout.type_ {
          Uniform => "buffer:uniform"
          Storage => "buffer:storage"
          ReadOnlyStorage => "buffer:read-only-storage"
        }
      Texture(t) => {
        let sample = match t.sample_type {
          UnfilterableFloat => "unfilterable-float"
          _ => t.sample_type.to_string()
        }
        "texture:" + sample
      }
      _ => abort("unexpected deform pick BGL entry kind")
    }
    parts.push(
      "binding=" +
      e.binding.to_string() +
      "|visibility=" +
      e.visibility.to_string() +
      "|" +
      kind,
    )
  }
  parts.join(";")
}

///|
fn s8pg_str_index_of(s : String, sub : String, from_pos : Int32) -> Int32 {
  if from_pos < 0 || from_pos >= s.length() {
    return -1
  }
  match s.exact_view(start=from_pos, end=s.length()).to_owned().find(sub) {
    Some(rel) => from_pos + rel
    None => -1
  }
}

///|
test "S8 deformed picking WGSL/BGL/layouts/bind sequences and CPU/detailed goldens all consumed" {
  s8pg_consumed.clear()
  let tags : Array[(String, Bool, Bool, Bool)] = [
    ("skin0_morph", true, false, false),
    ("skin4_nomorph", false, true, false),
    ("skin4_morph", true, true, false),
    ("skin8_nomorph", false, true, true),
    ("skin8_morph", true, true, true),
  ]
  for entry in tags {
    let tag = entry.0
    let morph = entry.1
    let sk = entry.2
    let has8 = entry.3
    assert_eq(
      s8pg_text("s8_pick_bgl_" + tag),
      s8pg_fmt_bgl(deform_bgl_entries(morph, sk)),
    )
    assert_eq(
      s8pg_text("s8_pick_vbl_" + tag),
      s8pg_fmt_vbl(picking_vertex_layouts(12L, 0L, sk, has8)),
    )
    let lc = s8pg_nums("s8_pick_layout_counts_" + tag)
    assert_eq(lc[0], 4.0) // group 0 scene, group 1 mesh/ti, group 2 empty, group 3 deform
    assert_eq(lc[1], deform_bgl_entries(morph, sk).length().to_double())
    for thin in [false, true] {
      for detailed in [false, true] {
        let sfx = tag +
          (if thin { "_ti" } else { "_reg" }) +
          (if detailed { "_d" } else { "_b" })
        let wgsl = picking_deform_shader_source(thin, detailed, morph, sk, has8)
        assert_eq(
          wgsl,
          s8pg_text("s8_pick_wgsl_" + sfx),
          msg="wgsl byte mismatch " + sfx,
        )
        let target_str = if detailed {
          "rgba8unorm,r32float,rgba32uint"
        } else {
          "rgba8unorm,r32float"
        }
        let pipe_str = "targets=" +
          target_str +
          "\ndepth=depth24plus:greater:true\nprimitive=triangle-list,cull=none\nmultisample=1\nvertex=" +
          s8pg_fmt_vbl(picking_vertex_layouts(12L, 0L, sk, has8))
        assert_eq(
          pipe_str,
          s8pg_text("s8_pick_pipe_" + sfx),
          msg="pipe mismatch " + sfx,
        )
      }
    }
    for d in [false, true] {
      let sfx = tag + (if d { "_d1" } else { "_d0" })
      let seq = s8pg_text("s8_pick_bindseq_" + sfx)
      let bgmeta = s8pg_nums("s8_pick_bg_entries_" + sfx)
      let expected_entries = (if sk { 1.0 } else { 0.0 }) +
        (if morph { 2.0 } else { 0.0 })
      assert_eq(bgmeta[0], expected_entries)
      let expected_calls : Array[String] = []
      if !d {
        expected_calls.push("bg:2")
      }
      expected_calls.push("bg:3")
      if sk {
        expected_calls.push("vb:1:joints")
        expected_calls.push("vb:2:weights")
        if has8 {
          expected_calls.push("vb:3:joints1")
          expected_calls.push("vb:4:weights1")
        }
      }
      assert_eq(seq, expected_calls.join(";"), msg="full bind sequence " + sfx)
      assert_eq(bgmeta[1], expected_calls.length().to_double())
    }
  }

  // Real GPU mock draw verification: group 2 empty + group 3 deform + skin vertex slots.
  for
    mode in [
      "skin0_morph", "skin4_nomorph", "skin4_morph", "skin8_nomorph", "skin8_morph",
    ] {
    let f = pw_fixture()
    let mesh = pw_mesh(f, "deform-golden-" + mode)
    let has_sk_draw = mode != "skin0_morph"
    let has_morph_draw = mode.has_suffix("_morph")
    let has8_draw = mode.has_prefix("skin8")
    if has_sk_draw {
      try! @core.adopt_mesh_skeleton(
        mesh,
        s8p_skeleton(f.engine, 24, has8_draw),
      )
    }
    if has_morph_draw {
      @core.adopt_mesh_morph_targets(mesh, s8p_morph(f.engine, 24))
    }
    let picker = create_gpu_picker(f.scene)
    f.mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
    let hits : Array[Bool] = []
    pick_async_pixels(
      picker,
      4.0,
      4.0,
      viewport_width=8,
      viewport_height=8,
      on_done=fn(i) { hits.push(i.hit) },
      on_error=fn(e) { abort(@core.decode_error(e)) },
    )
    assert_eq(hits, [true])
    let log = f.mock.log()
    assert_true(log.contains("create_pipeline_layout(layouts=4)"))
    let deform_entry_count = (if has_sk_draw { 1 } else { 0 }) +
      (if has_morph_draw { 2 } else { 0 })
    assert_true(
      log.contains(
        "create_bind_group(label=picking-deform-bg,entries=" +
        deform_entry_count.to_string() +
        ")",
      ),
      msg="deform bind group entry count for " + mode,
    )
    let p2 = s8pg_str_index_of(log, "render_pass_set_bind_group(index=2,", 0)
    let p3 = s8pg_str_index_of(
      log,
      "render_pass_set_bind_group(index=3,",
      p2 + 1,
    )
    assert_true(p2 >= 0 && p3 > p2, msg="group 2 then group 3 bound in order")
    let vb1 = s8pg_str_index_of(
      log, "render_pass_set_vertex_buffer(slot=1,", p3,
    )
    if has_sk_draw {
      assert_true(
        vb1 > p3,
        msg="joints bound at slot 1 after deform bind groups",
      )
      let vb2 = s8pg_str_index_of(
        log,
        "render_pass_set_vertex_buffer(slot=2,",
        vb1 + 1,
      )
      assert_true(vb2 > vb1, msg="weights bound at slot 2 after joints")
      if has8_draw {
        let vb3 = s8pg_str_index_of(
          log,
          "render_pass_set_vertex_buffer(slot=3,",
          vb2 + 1,
        )
        let vb4 = s8pg_str_index_of(
          log,
          "render_pass_set_vertex_buffer(slot=4,",
          vb3 + 1,
        )
        assert_true(
          vb3 > vb2 && vb4 > vb3,
          msg="joints1/weights1 at slots 3,4 in order",
        )
      }
    }
    dispose_picker(picker)
  }

  // CPU deformed position, pose-N snapshot isolation, and detailed picking math.
  let variants = ["skin4morph", "skin8morph", "morphonly", "skin8only"]
  for variant in variants {
    let input_id = "s8_deform_inputs_" + variant
    s8pg_consumed.push(input_id)
    let inp = try! @json.parse(pkg_find(input_id).text)
    let f32s = fn(j : Json) -> FixedArray[Double] {
      match j {
        Json::Array(items) => {
          let out = FixedArray::make(items.length(), 0.0)
          for i, item in items {
            match item {
              Json::Number(n, ..) => out[i] = @core.animation_f32(n)
              _ => abort("expected number in f32 array")
            }
          }
          out
        }
        _ => abort("expected array in f32 array")
      }
    }
    let positions = f32s(pg_jfield(inp, "positions"))
    let normals = f32s(pg_jfield(inp, "normals"))
    let indices_j = pg_jfield(inp, "indices")
    let indices : Array[Int32] = []
    match indices_j {
      Json::Array(items) =>
        for item in items {
          match item {
            Json::Number(n, ..) => indices.push(n.to_int())
            _ => ()
          }
        }
      _ => ()
    }
    let indices_f = FixedArray::make(indices.length(), 0)
    for i, v in indices {
      indices_f[i] = v
    }
    let t0 = f32s(pg_jfield(inp, "t0pos"))
    let t1 = f32s(pg_jfield(inp, "t1pos"))
    let bone_a = f32s(pg_jfield(inp, "boneMatA"))
    let bone_b = f32s(pg_jfield(inp, "boneMatB"))
    let mj = pg_jfield(inp, "mWeightsA")
    let mw_a = f32s(mj)
    let mw_b = f32s(pg_jfield(inp, "mWeightsB"))
    let has_sk = match pg_jfield(inp, "hasSk") {
      Json::True => true
      _ => false
    }
    let has_m = match pg_jfield(inp, "hasM") {
      Json::True => true
      _ => false
    }
    let has8 = match pg_jfield(inp, "has8") {
      Json::True => true
      _ => false
    }
    let jints_j = pg_jfield(inp, "joints")
    let joints = FixedArray::make(16, 0)
    let weights = f32s(pg_jfield(inp, "weights"))
    match jints_j {
      Json::Array(items) =>
        for i, item in items {
          match item {
            Json::Number(n, ..) => joints[i] = n.to_int()
            _ => ()
          }
        }
      _ => ()
    }
    let j1 : FixedArray[Int32]? = if has8 {
      let out = FixedArray::make(16, 0)
      match pg_jfield(inp, "joints1") {
        Json::Array(items) =>
          for i, item in items {
            match item {
              Json::Number(n, ..) => out[i] = n.to_int()
              _ => ()
            }
          }
        _ => ()
      }
      Some(out)
    } else {
      None
    }
    let w1 : FixedArray[Double]? = if has8 {
      Some(f32s(pg_jfield(inp, "weights1")))
    } else {
      None
    }

    let f = pw_fixture()
    let mesh = @core.create_mesh_from_data(
      f.engine,
      "pg-cpu-" + variant,
      positions,
      normals,
      indices_f,
    )
    let sk : @core.SkeletonData? = if has_sk {
      let s = @core.create_skeleton_data(
        f.engine,
        joints,
        weights,
        8,
        bone_a,
        j1,
        w1,
      )
      try! @core.adopt_mesh_skeleton(mesh, s)
      Some(s)
    } else {
      None
    }
    let mt : @core.MorphTargetData? = if has_m {
      let m = @core.create_morph_targets(
        f.engine,
        [
          @core.MorphTargetGeometry::{ positions: t0, normals: None, },
          @core.MorphTargetGeometry::{ positions: t1, normals: None, },
        ],
        4,
        Some(mw_a),
      )
      @core.adopt_mesh_morph_targets(mesh, m)
      Some(m)
    } else {
      None
    }

    let q_idx_j = pg_jfield(inp, "queryIndices")
    let q_ids : Array[Int32] = []
    match q_idx_j {
      Json::Array(items) =>
        for item in items {
          match item {
            Json::Number(n, ..) => q_ids.push(n.to_int())
            _ => ()
          }
        }
      _ => ()
    }
    let cpu_exp = s8pg_nums("s8_deform_cpu_" + variant)
    assert_eq(q_ids.length() * 4, cpu_exp.length())
    for qi in 0..<q_ids.length() {
      let out = FixedArray::make(3, 0.0)
      out[0] = 9.0
      out[1] = 8.0
      out[2] = 7.0
      let ok = @core.compute_deformed_position_to_ref(mesh, q_ids[qi], out)
      let row_exp = FixedArray::make(4, 0.0)
      row_exp[0] = cpu_exp[qi * 4]
      for c in 0..<3 {
        row_exp[c + 1] = cpu_exp[qi * 4 + c + 1]
      }
      let got = FixedArray::make(4, 0.0)
      got[0] = if ok { 1.0 } else { 0.0 }
      for c in 0..<3 {
        got[c + 1] = out[c]
      }
      pkg_check_nums(got, row_exp, 0.0, "computeDeformedPositionToRef exact")
    }

    // Capture N pose arrays, then advance live mesh to N+1 pose B.
    let bones_n = FixedArray::make(bone_a.length(), 0.0)
    for i in 0..<bone_a.length() {
      bones_n[i] = bone_a[i]
    }
    let mw_n = FixedArray::make(mw_a.length(), 0.0)
    for i in 0..<mw_a.length() {
      mw_n[i] = mw_a[i]
    }
    match sk {
      Some(s) =>
        for i in 0..<s.bone_matrices.length() {
          s.bone_matrices[i] = bone_b[i]
        }
      None => ()
    }
    match mt {
      Some(m) => try! @core.set_morph_target_weights(f.engine, m, mw_b)
      None => ()
    }

    let world = @math.create_identity_mat4()
    world[12] = 2.0
    let range = PickRange::{
      base: 0,
      count: 1,
      mesh,
      thin: false,
      thin_version: 0,
      world,
      cpu_positions: Some(positions),
      cpu_normals: Some(normals),
      cpu_indices: Some(indices_f),
      bone_snapshot: if has_sk {
        Some(bones_n)
      } else {
        None
      },
      morph_weights_snapshot: if has_m {
        Some(mw_n)
      } else {
        None
      },
      skeleton_snapshot: sk,
      morph_snapshot: mt,
    }
    // The live helper must see pose B, not the captured pose A.
    let exp_live_b = s8pg_nums("s8_deform_tri_liveB_" + variant)
    let live_b = FixedArray::make(9, 0.0)
    for vi in 0..<3 {
      let o = FixedArray::make(3, 0.0)
      assert_true(@core.compute_deformed_position_to_ref(mesh, vi, o))
      for c in 0..<3 {
        live_b[vi * 3 + c] = o[c]
      }
    }
    pkg_check_nums(live_b, exp_live_b, 0.0, "live pose B exact")

    let snap_tri = FixedArray::make(9, 0.0)
    for vi in 0..<3 {
      let o = FixedArray::make(3, 0.0)
      assert_true(pick_snapshot_deformed_position(range, vi, o))
      for c in 0..<3 {
        snap_tri[vi * 3 + c] = o[c]
      }
    }
    let exp_n = s8pg_nums("s8_deform_tri_n_" + variant)
    let exp_snap_on_b = s8pg_nums("s8_deform_tri_snap_on_liveB_" + variant)
    pkg_check_nums(snap_tri, exp_n, 0.0, "tri N exact")
    pkg_check_nums(snap_tri, exp_snap_on_b, 0.0, "tri snapshot on live B")
    pkg_check_nums(exp_n, exp_snap_on_b, 0.0, "golden snapshot invariant")

    // Detailed info via snapshot deformation triangle: rest bu/bv, deformed face normal.
    let lp_j = pg_jfield(inp, "localPoint")
    let lp = f32s(lp_j)
    let dbytes = @buffer.Buffer::Buffer(capacity=16)
    dbytes.write_uint_le(0U)
    for c in 0..<3 {
      dbytes.write_float_le(@float.Float::from_double(lp[c]))
    }
    let info = empty_picking_info()
    info.hit = true
    info.picked_mesh = Some(mesh)
    resolve_detailed_from_bytes(range, dbytes.to_bytes(), info)
    let pn = info.picked_normal.unwrap()
    let pwn = info.picked_normal_world.unwrap()
    let pfn = info.picked_face_normal.unwrap()
    let pfwn = info.picked_face_normal_world.unwrap()
    let got_detail = FixedArray::make(14, 0.0)
    got_detail[0] = info.bu
    got_detail[1] = info.bv
    let vecs = [
      (pn.x, pn.y, pn.z),
      (pwn.x, pwn.y, pwn.z),
      (pfn.x, pfn.y, pfn.z),
      (pfwn.x, pfwn.y, pfwn.z),
    ]
    for vi in 0..<4 {
      got_detail[2 + vi * 3] = vecs[vi].0
      got_detail[3 + vi * 3] = vecs[vi].1
      got_detail[4 + vi * 3] = vecs[vi].2
    }
    pkg_check_nums(
      got_detail,
      s8pg_nums("s8_deform_detail_" + variant),
      1.0e-5,
      "detailed snapshot math",
    )
    dispose_mesh_gpu(f.engine, mesh)
  }

  // Fail-closed consumption check across all s8_ golden ids.
  let mut s8_total = 0
  for entry in picking_goldens {
    if entry.id.has_prefix("s8_") {
      s8_total += 1
      assert_eq(
        s8pg_consumed.filter(fn(c) { c == entry.id }).length(),
        1,
        msg="s8 id once: " + entry.id,
      )
    }
  }
  assert_eq(s8pg_consumed.length(), s8_total)
}

///|
fn dispose_mesh_gpu(_engine : @core.EngineContext, mesh : @core.Mesh) -> Unit {
  @core.dispose_mesh_gpu(mesh)
}
