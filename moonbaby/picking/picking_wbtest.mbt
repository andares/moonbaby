// White-box S7 coverage for GPU picker helpers, detailed resolution, queue
// disposal and readback error paths.

///|
priv struct PWFixture {
  mock : @mock.MockBackend
  engine : @core.EngineContext
  scene : @core.SceneContext
  camera : @core.ArcRotateCamera
}

///|
fn pw_fixture(detailed_feature? : Bool) -> PWFixture {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(8, 8)
  if detailed_feature.unwrap_or(false) {
    mock.set_features(@gpu.GpuFeatures::from_bits(@gpu.FEATURE_PRIMITIVE_INDEX))
  }
  let engine_ref : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    options=@core.SurfaceOptions::new(msaa_samples=1),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  let engine = engine_ref.val.unwrap()
  let scene = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.5707963267948966, 4.0, @math.Vec3::{
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  { mock, engine, scene, camera, }
}

///|
fn pw_mesh(f : PWFixture, name : String) -> @core.Mesh {
  let mesh = @core.create_box(f.engine)
  mesh.set_name(name)
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  try! @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  mesh
}

///|
fn pw_req(
  on_done : (PickingInfo) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
  options? : PickOptions,
) -> PickRequest {
  {
    x: 4.0,
    y: 4.0,
    options,
    width: Some(8),
    height: Some(8),
    on_done,
    on_error,
  }
}

///|
fn pw_exec(picker : GpuPicker, req : PickRequest) -> PickExecution {
  let camera = @core.get_camera_position(picker.scene.camera.unwrap())
  {
    picker,
    request: req,
    detailed: picker.detailed,
    camera_position: (camera.x, camera.y, camera.z),
    ranges: [],
    vp: @math.create_identity_mat4(),
    width: 8,
    height: 8,
    sample_x: 4.0,
    sample_y: 4.0,
    temp_buffers: [],
    temp_views: [],
    stage: 3,
    color_bytes: None,
    depth_bytes: None,
    detail_bytes: None,
  }
}

///|
test "picking helper functions and ignore lookup branches" {
  let f = pw_fixture()
  let up = normalize3(0.0, 0.0, 0.0)
  assert_eq(up.y, 1.0)
  let v = normalize3(3.0, 0.0, 4.0)
  assert_true((v.x - 0.6).abs() < 1.0e-9)
  assert_eq(clamp_tiny(0.0), 0.0)
  assert_eq(clamp_tiny(0.5), 0.5)
  let mesh = pw_mesh(f, "m")
  assert_true(first_ignore_for_mesh(None, mesh) is None)
  let opts_none = PickOptions::new()
  assert_true(first_ignore_for_mesh(Some(opts_none), mesh) is None)
  let other = pw_mesh(f, "other")
  let opts_other = PickOptions::new(ignore=[PickIgnore::new(other)])
  assert_true(first_ignore_for_mesh(Some(opts_other), mesh) is None)
  let opts_self = PickOptions::new(ignore=[PickIgnore::new(mesh)])
  assert_true(first_ignore_for_mesh(Some(opts_self), mesh) is Some(_))
  // detailed_world_matrix: thin valid index, out-of-range index, absent.
  let ident = @math.create_identity_mat4()
  try! @core.set_thin_instances(mesh, ident, 1)
  let world = detailed_world_matrix(@math.create_identity_mat4(), mesh, 0)
  assert_eq(world[0], 1.0)
  let fallback = detailed_world_matrix(@math.create_identity_mat4(), mesh, 1)
  assert_eq(fallback[0], 1.0)
  let plain = @core.create_box(f.engine)
  let plain_world = detailed_world_matrix(
    @math.create_identity_mat4(),
    plain,
    0,
  )
  assert_eq(plain_world[0], 1.0)
  assert_eq(read_u32_le(b"\x01\x00\x00\x00", 0), 1L)
  assert_eq(read_f32_le(b"\x00\x00\x00\x3f", 0), 0.5)
  @core.dispose_engine(f.engine)
}

///|
test "picker edge paths: no camera, bounds, no candidates, unsupported topology, thin count and pickability" {
  // No camera and out-of-bounds / zero-size viewport / empty scene.
  let f0 = pw_fixture()
  let scene_nocam = @core.create_scene_context(f0.engine.surfaces[0])
  let picker_nocam = create_gpu_picker(scene_nocam)
  let empty_hits : Array[Bool] = []
  pick_async_pixels(
    picker_nocam,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { empty_hits.push(i.hit) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(empty_hits.length(), 1)
  assert_false(empty_hits[0])
  dispose_picker(picker_nocam)
  // Add camera to empty scene: zero size, negative/out-of-range coords, no meshes.
  try! @core.add_to_scene(scene_nocam, @core.SceneEntity::Camera(f0.camera))
  let picker0 = create_gpu_picker(scene_nocam)
  for _ in 0..<4 {
    pick_async_pixels(
      picker0,
      if empty_hits.length() == 1 {
        4.0
      } else {
        4.0
      },
      4.0,
      viewport_width=if empty_hits.length() == 1 { 0 } else { 8 },
      viewport_height=8,
      on_done=fn(i) { empty_hits.push(i.hit) },
      on_error=fn(e) { abort(@core.decode_error(e)) },
    )
    if empty_hits.length() == 2 {
      pick_async_pixels(
        picker0,
        -1.0,
        4.0,
        viewport_width=8,
        viewport_height=8,
        on_done=fn(i) { empty_hits.push(i.hit) },
        on_error=fn(e) { abort(@core.decode_error(e)) },
      )
    }
    if empty_hits.length() == 3 {
      pick_async_pixels(
        picker0,
        9.0,
        4.0,
        viewport_width=8,
        viewport_height=8,
        on_done=fn(i) { empty_hits.push(i.hit) },
        on_error=fn(e) { abort(@core.decode_error(e)) },
      )
    }
  }
  pick_async_pixels(
    picker0,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { empty_hits.push(i.hit) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_true(empty_hits.length() >= 5)
  assert_true(empty_hits.all(fn(h) { !h }))
  dispose_picker(picker0)

  // pickable=false, disposed mesh, filter rejection and no ranges.
  let f = pw_fixture()
  let hidden = pw_mesh(f, "hidden")
  hidden.set_pickable(false)
  let picker = create_gpu_picker(f.scene)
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
  assert_false(hits[0])
  hidden.set_pickable(true)
  let opts = PickOptions::new(filter=fn(_m) { false })
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    options=opts,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { hits.push(i.hit) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_false(hits[1])
  // Mesh-only ignore removes the candidate.
  let opts_ignore = PickOptions::new(ignore=[PickIgnore::new(hidden)])
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    options=opts_ignore,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { hits.push(i.hit) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_false(hits[2])
  // Thin mesh with zero instances skips candidate.
  let thin0 = pw_mesh(f, "thin0")
  try! @core.set_thin_instances(thin0, FixedArray::make(16, 0.0), 0)
  let thin_neg = pw_mesh(f, "thin-neg")
  try! @core.set_thin_instances(thin_neg, FixedArray::make(16, 0.0), -3)
  try! @core.set_thin_instances(thin0, FixedArray::make(16, 0.0), 0)
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { hits.push(i.hit) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_false(hits[3])
  // Non-triangle-list topology -> Unsupported error.
  let topo_spec = @core.MeshGeometrySpec::{
    positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0],
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: None,
    uvs: [],
    uvs2: None,
    colors: None,
    indices: [0],
    index_format: @gpu.IndexFormat::Uint16,
    interleave_position: None,
    interleave_normal: None,
    interleave_uv: None,
  }
  let topo_geom = @core.create_mesh_geometry(f.engine, "line-geom", topo_spec)
  let topo = @core.create_mesh_with_geometry("line-mesh", topo_geom, topology=2)
  topo.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  try! @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(topo))
  @core.remove_from_scene(f.scene, @core.SceneEntity::Mesh(hidden))
  let errs : Array[String] = []
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(_) { abort("expected unsupported error") },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_true(errs[0].contains("Unsupported"))
  dispose_picker(picker)
  @core.dispose_engine(f.engine)
  @core.dispose_engine(f0.engine)
}

///|
test "thin count cap, ignore index branches and interleaved lazy CPU geometry" {
  let f = pw_fixture()
  let mesh = pw_mesh(f, "thin")
  let mats = FixedArray::make(32, 0.0)
  let ident = @math.create_identity_mat4()
  for i in 0..<16 {
    mats[i] = ident[i]
    mats[16 + i] = ident[i]
  }
  try! @core.set_thin_instances(mesh, mats, 2)
  @core.set_thin_instance_colors(mesh, [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
  let picker = create_gpu_picker(f.scene)
  // ignore index 0 -> start 0 count 1
  f.mock.set_map_payloads([b"\x00\x00\x02", b"\x00\x00\x00\x3f"])
  let infos : Array[PickingInfo] = []
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    options=PickOptions::new(ignore=[
      PickIgnore::new(mesh, thin_instance_index=0),
    ]),
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { infos.push(i) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(infos[0].thin_instance_index, 1)
  // negative index clamps both start and count to zero
  f.mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    options=PickOptions::new(ignore=[
      PickIgnore::new(mesh, thin_instance_index=-2),
    ]),
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { infos.push(i) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(infos[1].thin_instance_index, 0)
  // negative range clamps to zero; count>matrix capacity uses matrices.length/16
  f.mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  @core.set_thin_instance_count(mesh, 1)
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    options=PickOptions::new(ignore=[
      PickIgnore::new(mesh, thin_instance_range=ThinInstanceRange::new(-3, -2)),
    ]),
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { infos.push(i) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(infos[2].thin_instance_index, 0)
  @core.set_thin_instance_count(mesh, 2)
  f.mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { infos.push(i) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(infos[3].thin_instance_index, 0)
  dispose_picker(picker)

  // Interleaved mesh: basic pick does not allocate CPU arrays; detailed does.
  let f2 = pw_fixture(detailed_feature=true)
  let raw_buf = @buffer.Buffer::Buffer(capacity=72)
  let pts = [[0.0, 0.0, 0.0], [1.0, 0.0, 0.0], [0.0, 1.0, 0.0]]
  for pt in pts {
    for v in pt {
      raw_buf.write_float_le(@float.Float::from_double(v))
    }
    for _ in 0..<3 {
      raw_buf.write_float_le(@float.Float::from_double(0.0))
    }
  }
  let raw = raw_buf.to_bytes()
  let src_pos = @core.InterleavedAttributeSource::{
    buffer_view_id: 1,
    data: raw,
    stride: 24L,
    offset: 0L,
    vertex_count: 3,
  }
  let spec = @core.MeshGeometrySpec::{
    positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: None,
    uvs: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    uvs2: None,
    colors: None,
    indices: [0, 1, 2],
    index_format: @gpu.IndexFormat::Uint16,
    interleave_position: Some(src_pos),
    interleave_normal: None,
    interleave_uv: None,
  }
  let geom = @core.create_mesh_geometry(f2.engine, "inter", spec)
  let inter = @core.create_mesh_with_geometry("inter", geom)
  inter.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  try! @core.add_to_scene(f2.scene, @core.SceneEntity::Mesh(inter))
  let p2 = create_gpu_picker(f2.scene)
  f2.mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  let base_hits : Array[Bool] = []
  pick_async_pixels(
    p2,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { base_hits.push(i.hit) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_true(base_hits[0])
  enable_detailed_picking(p2)
  let detail = @buffer.Buffer::Buffer(capacity=16)
  detail.write_uint_le(0)
  detail.write_float_le(@float.Float::from_double(0.25))
  detail.write_float_le(@float.Float::from_double(0.25))
  detail.write_float_le(@float.Float::from_double(0.0))
  f2.mock.set_map_payloads([
    b"\x00\x00\x01",
    b"\x00\x00\x00\x3f",
    detail.to_bytes(),
  ])
  let infos2 : Array[PickingInfo] = []
  pick_async_pixels(
    p2,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { infos2.push(i) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_true(infos2[0].hit)
  assert_eq(infos2[0].face_id, 0)
  assert_true(infos2[0].picked_normal is Some(_))
  // Second detailed pick reuses targets/detail target.
  f2.mock.set_map_payloads([
    b"\x00\x00\x01",
    b"\x00\x00\x00\x3f",
    detail.to_bytes(),
  ])
  pick_async_pixels(
    p2,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { infos2.push(i) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_true(infos2[1].hit)
  dispose_picker(p2)
  dispose_picker(p2)
  @core.dispose_engine(f.engine)
  @core.dispose_engine(f2.engine)
}

///|
test "detailed resolution edge conditions and helpers" {
  let f = pw_fixture(detailed_feature=true)
  let mesh = pw_mesh(f, "tri")
  let picker = create_gpu_picker(f.scene)
  enable_detailed_picking(picker)
  let worlds = detailed_world_matrix(@math.create_identity_mat4(), mesh, 0)
  assert_eq(worlds[0], 1.0)
  let info = empty_picking_info()
  info.hit = true
  info.picked_mesh = Some(mesh)
  // getPickedNormal / getPickedUV early return branches.
  assert_true(get_picked_normal(info, use_world_coordinates=true) is None)
  assert_true(get_picked_uv(info) is None)
  let no_face = empty_picking_info()
  no_face.hit = true
  no_face.picked_mesh = Some(mesh)
  no_face.face_id = -1
  assert_true(get_picked_normal(no_face) is None)
  assert_true(get_picked_uv(no_face) is None)
  let bad_face = empty_picking_info()
  bad_face.hit = true
  bad_face.picked_mesh = Some(mesh)
  bad_face.face_id = 99
  assert_true(get_picked_normal(bad_face) is None)
  assert_true(get_picked_uv(bad_face) is None)
  let no_mesh = empty_picking_info()
  assert_true(get_picked_normal(no_mesh) is None)
  assert_true(get_picked_uv(no_mesh) is None)
  // Empty uv mesh -> None UV.
  let no_uv_mesh = @core.create_mesh_from_data(
    f.engine,
    "nouv",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
  )
  let uv_info = empty_picking_info()
  uv_info.hit = true
  uv_info.picked_mesh = Some(no_uv_mesh)
  uv_info.face_id = 0
  assert_true(get_picked_uv(uv_info) is None)
  // Normal interpolation fallback with explicit ray flip and world coords.
  f.mock.set_surface_size(8, 8)
  let tri = @core.create_mesh_from_data(
    f.engine,
    "tri2",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
    uvs=[0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
  )
  tri.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  try! @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(tri))
  let info2 = empty_picking_info()
  info2.hit = true
  info2.picked_mesh = Some(tri)
  info2.face_id = 0
  info2.bu = 0.5
  info2.bv = 0.25
  info2.ray = Some(@math.Ray::{
    origin: (0.0, 0.0, 1.0),
    direction: (0.0, 0.0, -1.0),
    length: 1.0,
  })
  // direction dot +Z = -1 -> no flip; then flipped ray hits +1.
  let n_local = get_picked_normal(info2).unwrap()
  assert_true((n_local.z - 1.0).abs() < 1.0e-9)
  let n_world = get_picked_normal(info2, use_world_coordinates=true).unwrap()
  assert_true((n_world.z - 1.0).abs() < 1.0e-9)
  info2.ray = Some(@math.Ray::{
    origin: (0.0, 0.0, -1.0),
    direction: (0.0, 0.0, 1.0),
    length: 1.0,
  })
  let n_flip_l = get_picked_normal(info2).unwrap()
  assert_true((n_flip_l.z + 1.0).abs() < 1.0e-9)
  let n_flip_w = get_picked_normal(info2, use_world_coordinates=true).unwrap()
  assert_true((n_flip_w.z + 1.0).abs() < 1.0e-9)
  // getPickedNormal uses precomputed world normal when available.
  let info3 = empty_picking_info()
  info3.picked_normal_world = Some(@math.Vec3::{ x: 0.5, y: 0.0, z: 0.0, })
  assert_true(get_picked_normal(info3, use_world_coordinates=true) is Some(_))
  // make resolve_detailed_info reachable: create detailed pick execution with
  // stale thin version, missing positions/indices, bad primitive etc.
  let detailed_picker = create_gpu_picker(f.scene)
  enable_detailed_picking(detailed_picker)
  let req = pw_req(fn(_) { () }, fn(_) { () })
  let base_exec = pw_exec(detailed_picker, req)
  let missing_detail = PickingInfo::{
    hit: true,
    distance: 1.0,
    picked_point: None,
    picked_normal: None,
    picked_normal_world: None,
    picked_face_normal: None,
    picked_face_normal_world: None,
    picked_mesh: Some(tri),
    face_id: -1,
    bu: 0.0,
    bv: 0.0,
    sub_mesh_id: 0,
    thin_instance_index: 0,
    ray: None,
  }
  // range with arbitrary cpu field combinations
  let make_range = fn(
    thin : Bool,
    cpu_pos : FixedArray[Double]?,
    cpu_norm : FixedArray[Double]?,
    cpu_idx : FixedArray[Int32]?,
  ) -> PickRange {
    PickRange::{
      base: 1,
      count: 1,
      mesh: tri,
      thin,
      thin_version: 0,
      world: @math.create_identity_mat4(),
      cpu_positions: cpu_pos,
      cpu_normals: cpu_norm,
      cpu_indices: cpu_idx,
      bone_snapshot: None,
      morph_weights_snapshot: None,
      skeleton_snapshot: None,
      morph_snapshot: None,
    }
  }
  resolve_detailed_info(
    base_exec,
    make_range(false, None, None, None),
    1,
    missing_detail,
  )
  let exec_short = exec_with_detail(base_exec, b"\x00\x00")
  resolve_detailed_info(
    exec_short,
    make_range(false, None, None, None),
    1,
    missing_detail,
  )
  let none_prim = @buffer.Buffer::Buffer(capacity=16)
  none_prim.write_uint_le(4294967295U)
  none_prim.write_float_le(@float.Float::from_double(0.0))
  none_prim.write_float_le(@float.Float::from_double(0.0))
  none_prim.write_float_le(@float.Float::from_double(0.0))
  let exec_none_prim = exec_with_detail(base_exec, none_prim.to_bytes())
  resolve_detailed_info(
    exec_none_prim,
    make_range(false, None, None, None),
    1,
    missing_detail,
  )
  let pos = FixedArray::make(9, 0.0)
  let idx = FixedArray::from_array([0, 1, 2])
  let detail_ok = @buffer.Buffer::Buffer(capacity=16)
  detail_ok.write_uint_le(0)
  detail_ok.write_float_le(@float.Float::from_double(0.25))
  detail_ok.write_float_le(@float.Float::from_double(0.25))
  detail_ok.write_float_le(@float.Float::from_double(0.0))
  let exec_ok = exec_with_detail(base_exec, detail_ok.to_bytes())
  // stale thin version on a mesh that actually has thin instances
  let thin_mesh = @core.create_box(f.engine)
  try! @core.set_thin_instances(thin_mesh, @math.create_identity_mat4(), 1)
  let stale_range = PickRange::{
    base: 1,
    count: 1,
    mesh: thin_mesh,
    thin: true,
    thin_version: 999,
    world: @math.create_identity_mat4(),
    cpu_positions: Some(pos),
    cpu_normals: None,
    cpu_indices: Some(idx),
    bone_snapshot: None,
    morph_weights_snapshot: None,
    skeleton_snapshot: None,
    morph_snapshot: None,
  }
  resolve_detailed_info(exec_ok, stale_range, 1, missing_detail)
  // thin range but mesh now has no thin instances
  resolve_detailed_info(
    exec_ok,
    make_range(true, Some(pos), None, Some(idx)),
    1,
    missing_detail,
  )
  resolve_detailed_info(
    exec_ok,
    make_range(true, Some(pos), Some(pos), Some(idx)),
    1,
    missing_detail,
  )
  // positions missing
  resolve_detailed_info(
    exec_ok,
    make_range(false, None, None, Some(idx)),
    1,
    missing_detail,
  )
  // indices missing
  resolve_detailed_info(
    exec_ok,
    make_range(false, Some(pos), None, None),
    1,
    missing_detail,
  )
  // primitive out of range (with face_id set)
  let detail_big = @buffer.Buffer::Buffer(capacity=16)
  detail_big.write_uint_le(9)
  detail_big.write_float_le(@float.Float::from_double(0.0))
  detail_big.write_float_le(@float.Float::from_double(0.0))
  detail_big.write_float_le(@float.Float::from_double(0.0))
  let exec_big = exec_with_detail(base_exec, detail_big.to_bytes())
  resolve_detailed_info(
    exec_big,
    make_range(false, Some(pos), None, Some(idx)),
    1,
    missing_detail,
  )
  // vertex index out of position bounds
  let idx_bad = FixedArray::from_array([99, 0, 0])
  resolve_detailed_info(
    exec_ok,
    make_range(false, Some(pos), None, Some(idx_bad)),
    1,
    missing_detail,
  )
  // degenerate triangle
  let idx_degen = FixedArray::from_array([0, 0, 0])
  resolve_detailed_info(
    exec_ok,
    make_range(false, Some(pos), None, Some(idx_degen)),
    1,
    missing_detail,
  )
  // normal branch with flip, ray None branch, and face normal flip.
  let pos2 = FixedArray::from_array([
    0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0,
  ])
  let norm = FixedArray::from_array([
    0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0,
  ])
  let uv_ok = FixedArray::from_array([0.0, 0.0, 1.0, 0.0, 0.0, 1.0])
  let info4 = empty_picking_info()
  info4.ray = Some(@math.Ray::{
    origin: (0.0, 0.0, 0.0),
    direction: (0.0, 0.0, 1.0),
    length: 1.0,
  })
  resolve_detailed_info(
    exec_ok,
    make_range(false, Some(pos2), Some(norm), Some(idx)),
    1,
    info4,
  )
  assert_true(info4.picked_normal is Some(_))
  assert_true(info4.picked_face_normal is Some(_))
  let info5 = empty_picking_info()
  let exec_ok5 = exec_with_detail(base_exec, detail_ok.to_bytes())
  resolve_detailed_info(
    exec_ok5,
    make_range(false, Some(pos2), None, Some(idx)),
    1,
    info5,
  )
  assert_true(info5.picked_face_normal is Some(_))
  let info7 = empty_picking_info()
  let exec_ok7 = exec_with_detail(base_exec, detail_ok.to_bytes())
  resolve_detailed_info(
    exec_ok7,
    make_range(false, Some(pos2), Some(norm), Some(idx)),
    1,
    info7,
  )
  assert_true(info7.picked_normal is Some(_))
  // Bad normal length branch (normals shorter than vertex index).
  let short_norm = FixedArray::from_array([0.0, 0.0])
  let info6 = empty_picking_info()
  let exec_ok6 = exec_with_detail(base_exec, detail_ok.to_bytes())
  resolve_detailed_info(
    exec_ok6,
    make_range(false, Some(pos2), Some(short_norm), Some(idx)),
    1,
    info6,
  )
  // UV/normal fallback with bad uv indices and face out of range.
  let uv_info2 = empty_picking_info()
  uv_info2.picked_mesh = Some(tri)
  uv_info2.face_id = 0
  assert_true(get_picked_uv(uv_info2) is Some(_))
  let uv_short = @core.create_mesh_with_geometry(
    "uvshort",
    @core.create_mesh_geometry(f.engine, "uvshort-g", @core.MeshGeometrySpec::{
      positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
      normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
      tangents: None,
      uvs: [0.0, 0.0],
      uvs2: None,
      colors: None,
      indices: [0, 1, 2],
      index_format: @gpu.IndexFormat::Uint16,
      interleave_position: None,
      interleave_normal: None,
      interleave_uv: None,
    }),
  )
  let uv_info3 = empty_picking_info()
  uv_info3.picked_mesh = Some(uv_short)
  uv_info3.face_id = 0
  assert_true(get_picked_uv(uv_info3) is None)
  let norm_none = @core.create_mesh_with_geometry(
    "normnone",
    @core.create_mesh_geometry(f.engine, "normnone-g", @core.MeshGeometrySpec::{
      positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
      normals: [],
      tangents: None,
      uvs: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
      uvs2: None,
      colors: None,
      indices: [0, 1, 2],
      index_format: @gpu.IndexFormat::Uint16,
      interleave_position: None,
      interleave_normal: None,
      interleave_uv: None,
    }),
  )
  let n_none = empty_picking_info()
  n_none.picked_mesh = Some(norm_none)
  n_none.face_id = 0
  assert_true(get_picked_normal(n_none) is None)
  let norm_short = @core.create_mesh_with_geometry(
    "normshort",
    @core.create_mesh_geometry(f.engine, "normshort-g", @core.MeshGeometrySpec::{
      positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
      normals: [0.0, 0.0, 1.0],
      tangents: None,
      uvs: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
      uvs2: None,
      colors: None,
      indices: [0, 1, 2],
      index_format: @gpu.IndexFormat::Uint16,
      interleave_position: None,
      interleave_normal: None,
      interleave_uv: None,
    }),
  )
  let n_info = empty_picking_info()
  n_info.picked_mesh = Some(norm_short)
  n_info.face_id = 0
  assert_true(get_picked_normal(n_info) is None)
  let info8 = empty_picking_info()
  info8.picked_mesh = Some(tri)
  info8.face_id = 0
  info8.bu = 0.25
  info8.bv = 0.25
  assert_true(get_picked_normal(info8) is Some(_))
  assert_true(get_picked_normal(info8, use_world_coordinates=true) is Some(_))
  let _ = uv_ok
  dispose_picker(picker)
  dispose_picker(detailed_picker)
  @core.dispose_engine(f.engine)
}

///|
fn exec_with_detail(base : PickExecution, detail : Bytes) -> PickExecution {
  {
    picker: base.picker,
    request: base.request,
    detailed: base.detailed,
    camera_position: base.camera_position,
    ranges: base.ranges,
    vp: base.vp,
    width: base.width,
    height: base.height,
    sample_x: base.sample_x,
    sample_y: base.sample_y,
    temp_buffers: [],
    temp_views: [],
    stage: 3,
    color_bytes: Some(b"\x00\x00\x01"),
    depth_bytes: Some(b"\x00\x00\x00\x3f"),
    detail_bytes: Some(detail),
  }
}

///|
test "picking read stage engine disposed, map failures, readback too small and finish branches" {
  let f = pw_fixture(detailed_feature=true)
  let picker = create_gpu_picker(f.scene)
  // Fresh dispose covers None resource branches and idempotency.
  dispose_picker(picker)
  dispose_picker(picker)
  let picker2 = create_gpu_picker(f.scene)
  let req = pw_req(fn(_) { () }, fn(_) { () })
  let exec0 = pw_exec(picker2, req)
  // engine disposed before read stage
  @core.dispose_engine(f.engine)
  let errs : Array[String] = []
  let req_err = pw_req(fn(_) { () }, fn(e) { errs.push(@core.decode_error(e)) })
  picking_read_stage({
    picker: picker2,
    request: req_err,
    detailed: false,
    camera_position: (0.0, 0.0, 0.0),
    ranges: [],
    vp: @math.create_identity_mat4(),
    width: 8,
    height: 8,
    sample_x: 4.0,
    sample_y: 4.0,
    temp_buffers: [],
    temp_views: [],
    stage: 0,
    color_bytes: None,
    depth_bytes: None,
    detail_bytes: None,
  })
  assert_true(errs[0].contains("engine is disposed"))
  dispose_picker(picker2)
  let _ = exec0
}

///|
test "picking queue dispose while busy and finish error branches" {
  let f = pw_fixture(detailed_feature=true)
  let picker = create_gpu_picker(f.scene)
  // Finish with no result and no error -> missing result error.
  let missing_errs : Array[String] = []
  let req = pw_req(fn(_) { () }, fn(e) {
    missing_errs.push(@core.decode_error(e))
  })
  let exec = pw_exec(picker, req)
  picker.busy = true
  finish_pick_request(exec, None, None)
  assert_true(missing_errs[0].contains("missing result"))
  // readback too small and unresolved id:
  let small_errs : Array[String] = []
  let req_small = pw_req(fn(_) { () }, fn(e) {
    small_errs.push(@core.decode_error(e))
  })
  let exec_small = pw_exec(picker, req_small)
  picker.targets = Some(picker_ensure_targets(picker))
  exec_small.color_bytes = Some(b"\x00")
  exec_small.depth_bytes = Some(b"\x00\x00\x00\x3f")
  picker.busy = true
  resolve_pick_execution(exec_small)
  assert_true(small_errs[0].contains("readback buffer is too small"))
  let unresolved_hits : Array[Bool] = []
  let req_unres = pw_req(fn(i) { unresolved_hits.push(i.hit) }, fn(e) {
    abort(@core.decode_error(e))
  })
  let exec_unres = pw_exec(picker, req_unres)
  exec_unres.color_bytes = Some(b"\x00\x00\x05")
  exec_unres.depth_bytes = Some(b"\x00\x00\x00\x3f")
  picker.busy = true
  resolve_pick_execution(exec_unres)
  assert_eq(unresolved_hits.length(), 1)
  assert_false(unresolved_hits[0])
  // hit with singular VP -> invert None branch; still hit info no point.
  let mesh = pw_mesh(f, "m")
  let singular_hits : Array[PickingInfo] = []
  let req_sing = pw_req(fn(i) { singular_hits.push(i) }, fn(e) {
    abort(@core.decode_error(e))
  })
  let exec_sing = PickExecution::{
    picker,
    request: req_sing,
    detailed: false,
    camera_position: (0.0, 0.0, 0.0),
    ranges: [
      PickRange::{
        base: 1,
        count: 1,
        mesh,
        thin: false,
        thin_version: 0,
        world: @math.create_identity_mat4(),
        cpu_positions: None,
        cpu_normals: None,
        cpu_indices: None,
        bone_snapshot: None,
        morph_weights_snapshot: None,
        skeleton_snapshot: None,
        morph_snapshot: None,
      },
    ],
    vp: FixedArray::make(16, 0.0),
    width: 8,
    height: 8,
    sample_x: 4.0,
    sample_y: 4.0,
    temp_buffers: [],
    temp_views: [],
    stage: 3,
    color_bytes: Some(b"\x00\x00\x01"),
    depth_bytes: Some(b"\x00\x00\x00\x3f"),
    detail_bytes: None,
  }
  picker.busy = true
  resolve_pick_execution(exec_sing)
  assert_true(singular_hits[0].hit)
  // Invertible VP whose inverse bottom row makes ww == 0 at sample point.
  let ww_hits : Array[PickingInfo] = []
  let req_ww = pw_req(fn(i) { ww_hits.push(i) }, fn(e) {
    abort(@core.decode_error(e))
  })
  let inv_target = @math.create_identity_mat4()
  for i in 0..<16 {
    inv_target[i] = 0.0
  }
  inv_target[3] = 1.0
  inv_target[4] = 1.0
  inv_target[9] = 1.0
  inv_target[14] = 1.0
  let vp_zero_w = @math.invert_mat4(inv_target).unwrap()
  let exec_ww = PickExecution::{
    picker,
    request: req_ww,
    detailed: false,
    camera_position: (0.0, 0.0, 0.0),
    ranges: [
      PickRange::{
        base: 1,
        count: 1,
        mesh,
        thin: false,
        thin_version: 0,
        world: @math.create_identity_mat4(),
        cpu_positions: None,
        cpu_normals: None,
        cpu_indices: None,
        bone_snapshot: None,
        morph_weights_snapshot: None,
        skeleton_snapshot: None,
        morph_snapshot: None,
      },
    ],
    vp: vp_zero_w,
    width: 8,
    height: 8,
    sample_x: 4.0,
    sample_y: 4.0,
    temp_buffers: [],
    temp_views: [],
    stage: 3,
    color_bytes: Some(b"\x00\x00\x01"),
    depth_bytes: Some(b"\x00\x00\x00\x3f"),
    detail_bytes: None,
  }
  picker.busy = true
  resolve_pick_execution(exec_ww)
  assert_true(ww_hits[0].hit)
  assert_true(ww_hits[0].picked_point is Some(_))
  // dispose while busy: pending request errors and active request later errors cleanly.
  let pending_errs : Array[String] = []
  picker.pending.push(
    pw_req(fn(_) { () }, fn(e) { pending_errs.push(@core.decode_error(e)) }),
  )
  picker.busy = true
  dispose_picker(picker)
  assert_true(pending_errs[0].contains("disposed"))
  let active_errs : Array[String] = []
  let req_active = pw_req(fn(_) { () }, fn(e) {
    active_errs.push(@core.decode_error(e))
  })
  picker.busy = true
  finish_pick_request(
    pw_exec(picker, req_active),
    Some(empty_picking_info()),
    None,
  )
  assert_true(active_errs[0].contains("disposed"))
  @core.dispose_engine(f.engine)
}

///|
test "picking map error on depth/detail stages and detailed snapshot/missing branches" {
  let f = pw_fixture(detailed_feature=true)
  let picker = create_gpu_picker(f.scene)
  enable_detailed_picking(picker)
  let targets = picker_ensure_targets(picker)
  ensure_detail_target(picker, targets)
  picker.busy = true
  // depth stage map error
  let errs : Array[String] = []
  let req = pw_req(fn(_) { () }, fn(e) { errs.push(@core.decode_error(e)) })
  f.mock.set_map_async(@mock.MockOutcome::Error("depth map boom"))
  let exec = pw_exec(picker, req)
  exec.stage = 1
  exec.color_bytes = Some(b"\x00\x00\x01")
  picking_read_stage(exec)
  assert_true(errs[0].contains("depth map boom"))
  // detail stage map error
  f.mock.set_map_async(@mock.MockOutcome::Error("detail map boom"))
  picker.busy = true
  let req2 = pw_req(fn(_) { () }, fn(e) { errs.push(@core.decode_error(e)) })
  let exec2 = pw_exec(picker, req2)
  exec2.stage = 2
  exec2.color_bytes = Some(b"\x00\x00\x01")
  exec2.depth_bytes = Some(b"\x00\x00\x00\x3f")
  picking_read_stage(exec2)
  assert_true(errs[1].contains("detail map boom"))
  // Missing error branch in pickup::pick_async_pixels after disposed covered
  // elsewhere; also test scene disposed executing pick.
  f.mock.set_map_async(@mock.MockOutcome::Ok)
  let picker_scene = create_gpu_picker(f.scene)
  @core.dispose_scene(f.scene)
  let scene_errs : Array[String] = []
  pick_async_pixels(
    picker_scene,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(_) { () },
    on_error=fn(e) { scene_errs.push(@core.decode_error(e)) },
  )
  assert_true(scene_errs[0].contains("disposed"))
  dispose_picker(picker)
  dispose_picker(picker_scene)
  @core.dispose_engine(f.engine)
}

///|
test "pick execution snapshots detailed mode and camera origin across readback" {
  let f = pw_fixture(detailed_feature=true)
  let mesh = pw_mesh(f, "snapshot")
  let picker = create_gpu_picker(f.scene)
  let targets = picker_ensure_targets(picker)
  let misses : Array[PickingInfo] = []
  let req = pw_req(fn(info) { misses.push(info) }, fn(e) {
    abort(@core.decode_error(e))
  })
  let exec = pw_exec(picker, req)
  exec.stage = 2
  exec.color_bytes = Some(b"\x00\x00\x00")
  exec.depth_bytes = Some(b"\x00\x00\x00\x3f")
  picker.busy = true
  enable_detailed_picking(picker)
  assert_true(picker.detailed)
  picking_read_stage(exec)
  assert_eq(misses.length(), 1)
  assert_false(misses[0].hit)
  assert_true(targets.detail_staging is None)

  // The old VP and camera origin remain valid even if the live camera leaves
  // the scene before map completion resolves the hit.
  let picker2 = create_gpu_picker(f.scene)
  let hits : Array[PickingInfo] = []
  let req2 = pw_req(fn(info) { hits.push(info) }, fn(e) {
    abort(@core.decode_error(e))
  })
  let exec2 = PickExecution::{
    picker: picker2,
    request: req2,
    detailed: false,
    camera_position: (1.0, 2.0, 3.0),
    ranges: [
      PickRange::{
        base: 1,
        count: 1,
        mesh,
        thin: false,
        thin_version: 0,
        world: @math.create_identity_mat4(),
        cpu_positions: None,
        cpu_normals: None,
        cpu_indices: None,
        bone_snapshot: None,
        morph_weights_snapshot: None,
        skeleton_snapshot: None,
        morph_snapshot: None,
      },
    ],
    vp: @math.create_identity_mat4(),
    width: 8,
    height: 8,
    sample_x: 4.0,
    sample_y: 4.0,
    temp_buffers: [],
    temp_views: [],
    stage: 3,
    color_bytes: Some(b"\x00\x00\x01"),
    depth_bytes: Some(b"\x00\x00\x00\x3f"),
    detail_bytes: None,
  }
  picker2.busy = true
  @core.remove_from_scene(f.scene, @core.SceneEntity::Camera(f.camera))
  resolve_pick_execution(exec2)
  assert_eq(hits.length(), 1)
  assert_true(hits[0].picked_point is Some(_))
  assert_true(hits[0].distance > 0.0)

  // Disposing a scene during readback rejects rather than delivering a late
  // success, while the picker itself remains caller-owned.
  let late_errors : Array[String] = []
  let exec3 = PickExecution::{
    picker: picker2,
    request: pw_req(fn(_) { () }, fn(e) {
      late_errors.push(@core.decode_error(e))
    }),
    detailed: false,
    camera_position: (0.0, 0.0, 0.0),
    ranges: [],
    vp: @math.create_identity_mat4(),
    width: 8,
    height: 8,
    sample_x: 4.0,
    sample_y: 4.0,
    temp_buffers: [],
    temp_views: [],
    stage: 3,
    color_bytes: None,
    depth_bytes: None,
    detail_bytes: None,
  }
  picker2.busy = true
  @core.dispose_scene(f.scene)
  finish_pick_request(exec3, Some(empty_picking_info()), None)
  assert_eq(late_errors.length(), 1)
  assert_true(late_errors[0].contains("disposed"))
  dispose_picker(picker)
  dispose_picker(picker2)
  @core.dispose_engine(f.engine)
}

///|
test "detailed helpers reject missing, negative, out-of-range and degenerate faces" {
  let f = pw_fixture(detailed_feature=true)
  let valid = pw_mesh(f, "valid")
  assert_false(picked_face_has_area(valid, -1))
  let empty = @core.create_mesh_from_data(f.engine, "empty", [], [], [])
  assert_false(picked_face_has_area(empty, 0))
  let make_mesh = fn(name : String, indices : FixedArray[Int32]) {
    @core.create_mesh_from_data(
      f.engine,
      name,
      [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
      [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
      indices,
      uvs=[0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    )
  }
  let negative = make_mesh("negative", [-1, 0, 0])
  let outside = make_mesh("outside", [99, 0, 0])
  let degenerate = make_mesh("degenerate", [0, 0, 0])
  assert_false(picked_face_has_area(negative, 0))
  assert_false(picked_face_has_area(outside, 0))
  assert_false(picked_face_has_area(degenerate, 0))
  let info = empty_picking_info()
  info.hit = true
  info.picked_mesh = Some(negative)
  info.face_id = 0
  assert_true(get_picked_normal(info) is None)
  assert_true(get_picked_uv(info) is None)
  info.picked_mesh = Some(degenerate)
  assert_true(get_picked_normal(info, use_world_coordinates=true) is None)
  assert_true(get_picked_uv(info) is None)
  @core.dispose_mesh_gpu(empty)
  @core.dispose_mesh_gpu(negative)
  @core.dispose_mesh_gpu(outside)
  @core.dispose_mesh_gpu(degenerate)
  @core.dispose_engine(f.engine)
}
