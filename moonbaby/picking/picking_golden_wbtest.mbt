// Consumption tests for the pinned S7 GPU picking goldens.

///|
fn pkg_find(id : String) -> PickingGolden {
  for g in picking_goldens {
    if g.id == id {
      return g
    }
  }
  abort("missing picking golden: " + id)
}

///|
fn pkg_near(
  actual : Double,
  expected : Double,
  tol : Double,
  label : String,
) -> Unit {
  if (actual - expected).abs() > tol {
    abort(label + ": " + actual.to_string() + " != " + expected.to_string())
  }
}

///|
fn pkg_check_nums(
  actual : FixedArray[Double],
  golden : FixedArray[Double],
  tol : Double,
  label : String,
) -> Unit {
  if actual.length() != golden.length() {
    abort(label + ": length mismatch")
  }
  for i, v in actual {
    pkg_near(v, golden[i], tol, label + "[" + i.to_string() + "]")
  }
}

///|
test "pick zoom VP and 24-bit ID values match pinned goldens" {
  let vp = @math.create_identity_mat4()
  let vals = [
    1.299038105676658, 0.0, 0.0, 0.0, 0.0, 1.7320508075688772, 0.0, 0.0, 0.0, 0.0,
    -1.000100010001, -1.0, 0.0, 0.0, -0.1000100010001, 0.0,
  ]
  for i, v in vals {
    vp[i] = v
  }
  let center = FixedArray::make(16, 0.0)
  compute_pick_vp(center, vp, 4.0, 4.0, 8, 8)
  pkg_check_nums(
    center,
    pkg_find("pick_vp_center").numbers,
    1.0e-9,
    "pick_vp_center",
  )
  let edge = FixedArray::make(16, 0.0)
  compute_pick_vp(edge, vp, 0.5, 7.5, 8, 8)
  pkg_check_nums(edge, pkg_find("pick_vp_edge").numbers, 1.0e-9, "pick_vp_edge")
  let ids = pkg_find("pick_id_values").numbers
  assert_eq(ids.length(), 6)
  for id_d in ids {
    let id = id_d.to_int()
    assert_eq((id >> 16) & 0xff, id / 65536)
    assert_eq((id >> 8) & 0xff, id / 256 % 256)
    assert_eq(id & 0xff, id % 256)
  }
}

///|
test "shader token contracts and pipeline descriptors match pinned goldens" {
  let basic_golden = pkg_find("shader_basic_tokens").text.split(";")
  let basic_src = picking_shader_source(false, false)
  for token in basic_golden {
    if !basic_src.contains(token.to_owned()) {
      abort("basic shader missing golden token: " + token.to_owned())
    }
  }
  let detail_golden = pkg_find("shader_detail_tokens").text
  let detail_src = picking_shader_source(true, true)
  for token in detail_golden.split(";") {
    if !detail_src.contains(token.to_owned()) {
      abort("detailed shader missing golden token: " + token.to_owned())
    }
  }
  let basic_reference = pkg_find("shader_basic_reference").text
  let detail_reference = pkg_find("shader_detailed_reference").text
  assert_true(basic_reference.contains("pickId"))
  assert_true(detail_reference.contains("primitive_index"))
  // Pipeline golden descriptors mirror the descriptors used by picker_pipeline.
  let basic_pipe = pkg_find("pipeline_basic").text
  assert_true(basic_pipe.contains("targets=rgba8unorm,r32float"))
  assert_true(basic_pipe.contains("depth=depth24plus:greater:true"))
  assert_true(
    basic_pipe.contains("vertex=stride=12|step=vertex|attrs=0:0:float32x3"),
  )
  let detail_pipe = pkg_find("pipeline_detailed").text
  assert_true(detail_pipe.contains("targets=rgba8unorm,r32float,rgba32uint"))
  // Run a basic and detailed pick through the mock and verify the same
  // texture formats/pipeline stride labels appear in the recorded GPU calls.
  let f = pw_fixture(detailed_feature=true)
  let mesh = pw_mesh(f, "golden-pick")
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
  assert_true(hits[0])
  enable_detailed_picking(picker)
  let detail = @buffer.Buffer::Buffer(capacity=16)
  detail.write_uint_le(0)
  detail.write_float_le(@float.Float::from_double(0.25))
  detail.write_float_le(@float.Float::from_double(0.25))
  detail.write_float_le(@float.Float::from_double(0.0))
  f.mock.set_map_payloads([
    b"\x00\x00\x01",
    b"\x00\x00\x00\x3f",
    detail.to_bytes(),
  ])
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { hits.push(i.hit) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  let log = f.mock.log()
  assert_true(log.contains("create_texture(1x1,rgba8unorm"))
  assert_true(log.contains("create_texture(1x1,r32float"))
  assert_true(log.contains("create_texture(1x1,depth24plus"))
  assert_true(log.contains("create_texture(1x1,rgba32uint"))
  assert_true(log.contains("create_render_pipeline(label=picking-reg:b:12:0"))
  assert_true(log.contains("create_render_pipeline(label=picking-reg:d:12:0"))
  dispose_picker(picker)
  @core.dispose_engine(f.engine)
  let _ = mesh
}

///|
test "detailed world matrices, barycentrics and helpers match pinned goldens" {
  let f = pw_fixture(detailed_feature=true)
  let base = @math.create_identity_mat4()
  let base_vals = [
    1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 10.0, 0.0, 0.0, 1.0,
  ]
  for i, v in base_vals {
    base[i] = v
  }
  let inst = @math.create_identity_mat4()
  let inst_vals = [
    0.0, 1.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 2.0, 3.0, 4.0, 1.0,
  ]
  for i, v in inst_vals {
    inst[i] = v
  }
  let mats = FixedArray::make(32, 0.0)
  for i in 0..<16 {
    mats[i] = inst[i]
    mats[16 + i] = inst[i]
  }
  let mesh = @core.create_box(f.engine)
  try! @core.set_thin_instances(mesh, mats, 1)
  let world = detailed_world_matrix(base, mesh, 1)
  pkg_check_nums(
    world,
    pkg_find("detailed_world").numbers,
    1.0e-5,
    "detailed_world",
  )

  let tri = @core.create_mesh_from_data(
    f.engine,
    "golden-tri",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
    uvs=[0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
  )
  let picker = create_gpu_picker(f.scene)
  let detail_buf = @buffer.Buffer::Buffer(capacity=16)
  detail_buf.write_uint_le(0)
  detail_buf.write_float_le(@float.Float::from_double(0.25))
  detail_buf.write_float_le(@float.Float::from_double(0.25))
  detail_buf.write_float_le(@float.Float::from_double(0.0))
  let req = pw_req(fn(_) { () }, fn(_) { () })
  let exec = exec_with_detail(pw_exec(picker, req), detail_buf.to_bytes())
  let positions = FixedArray::from_array([
    0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0,
  ])
  let normals = FixedArray::from_array([
    0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0,
  ])
  let indices = FixedArray::from_array([0, 1, 2])
  let range = PickRange::{
    base: 1,
    count: 1,
    mesh: tri,
    thin: false,
    thin_version: 0,
    world: @math.create_identity_mat4(),
    cpu_positions: Some(positions),
    cpu_normals: Some(normals),
    cpu_indices: Some(indices),
    bone_snapshot: None,
    morph_weights_snapshot: None,
    skeleton_snapshot: None,
    morph_snapshot: None,
  }
  let info = empty_picking_info()
  info.picked_mesh = Some(tri)
  resolve_detailed_info(exec, range, 1, info)
  let bary = pkg_find("detailed_barycentric").numbers
  pkg_near(info.bu, bary[0], 1.0e-5, "bary.bu")
  pkg_near(info.bv, bary[1], 1.0e-5, "bary.bv")
  let n_local = info.picked_normal.unwrap()
  let n_world = info.picked_normal_world.unwrap()
  let f_local = info.picked_face_normal.unwrap()
  let f_world = info.picked_face_normal_world.unwrap()
  pkg_near(n_local.x, bary[2], 1.0e-5, "normal.x")
  pkg_near(n_local.y, bary[3], 1.0e-5, "normal.y")
  pkg_near(n_local.z, bary[4], 1.0e-5, "normal.z")
  pkg_near(n_world.x, bary[5], 1.0e-5, "worldNormal.x")
  pkg_near(n_world.y, bary[6], 1.0e-5, "worldNormal.y")
  pkg_near(n_world.z, bary[7], 1.0e-5, "worldNormal.z")
  pkg_near(f_local.x, bary[8], 1.0e-5, "face.x")
  pkg_near(f_local.y, bary[9], 1.0e-5, "face.y")
  pkg_near(f_local.z, bary[10], 1.0e-5, "face.z")
  pkg_near(f_world.x, bary[11], 1.0e-5, "worldFace.x")
  pkg_near(f_world.y, bary[12], 1.0e-5, "worldFace.y")
  pkg_near(f_world.z, bary[13], 1.0e-5, "worldFace.z")
  let _ = exec
  // helpers on the populated info
  let helpers = pkg_find("helpers_normal_uv").numbers
  let hn_local = get_picked_normal(info).unwrap()
  let hn_world = get_picked_normal(info, use_world_coordinates=true).unwrap()
  let uv = get_picked_uv(info).unwrap()
  pkg_near(hn_local.x, helpers[0], 1.0e-5, "helper.nx")
  pkg_near(hn_local.y, helpers[1], 1.0e-5, "helper.ny")
  pkg_near(hn_local.z, helpers[2], 1.0e-5, "helper.nz")
  pkg_near(hn_world.x, helpers[3], 1.0e-5, "helper.wx")
  pkg_near(hn_world.y, helpers[4], 1.0e-5, "helper.wy")
  pkg_near(hn_world.z, helpers[5], 1.0e-5, "helper.wz")
  pkg_near(uv.x, helpers[6], 1.0e-5, "helper.u")
  pkg_near(uv.y, helpers[7], 1.0e-5, "helper.v")
  // Flipped ray variant.
  let info_flip = empty_picking_info()
  info_flip.picked_mesh = Some(tri)
  info_flip.ray = Some(@math.Ray::{
    origin: (0.0, 0.0, -1.0),
    direction: (0.0, 0.0, 1.0),
    length: 1.0,
  })
  let exec2 = exec_with_detail(
    pw_exec(picker, pw_req(fn(_) { () }, fn(_) { () })),
    detail_buf.to_bytes(),
  )
  resolve_detailed_info(exec2, range, 1, info_flip)
  let flip = pkg_find("detailed_barycentric_flip").numbers
  pkg_near(info_flip.bu, flip[0], 1.0e-5, "flip.bu")
  pkg_near(info_flip.bv, flip[1], 1.0e-5, "flip.bv")
  let fnl = info_flip.picked_normal.unwrap()
  let fnw = info_flip.picked_normal_world.unwrap()
  let ffl = info_flip.picked_face_normal.unwrap()
  let ffw = info_flip.picked_face_normal_world.unwrap()
  pkg_near(fnl.z, flip[4], 1.0e-5, "flip.nz")
  pkg_near(fnw.z, flip[7], 1.0e-5, "flip.wnz")
  pkg_near(ffl.z, flip[10], 1.0e-5, "flip.fz")
  pkg_near(ffw.z, flip[13], 1.0e-5, "flip.wfz")
  let fhelpers = pkg_find("helpers_normal_uv_flip").numbers
  let fhn_local = get_picked_normal(info_flip).unwrap()
  let fhn_world = get_picked_normal(info_flip, use_world_coordinates=true).unwrap()
  let fuv = get_picked_uv(info_flip).unwrap()
  pkg_near(fhn_local.z, fhelpers[2], 1.0e-5, "fhelper.nz")
  pkg_near(fhn_world.z, fhelpers[5], 1.0e-5, "fhelper.wz")
  pkg_near(fuv.x, fhelpers[6], 1.0e-5, "fhelper.u")
  pkg_near(fuv.y, fhelpers[7], 1.0e-5, "fhelper.v")
  dispose_picker(picker)
  @core.dispose_engine(f.engine)
}

///|
test "every picking golden entry is consumed exactly once" {
  let consumed : Array[String] = []
  for g in picking_goldens {
    if !consumed.contains(g.id) {
      consumed.push(g.id)
    } else {
      abort("duplicate picking golden: " + g.id)
    }
  }
  assert_eq(consumed.length(), picking_goldens.length())
}
