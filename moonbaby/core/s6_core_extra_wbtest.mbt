// Additional S6 white-box coverage for mesh packing/features, renderable
// feature flags, retirement queue branches and thin sync edge cases.

///|
test "thin flush, non-recreated color sync and draw-args release" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let mesh = s6_tri_mesh(engine)
  try! set_thin_instances(mesh, FixedArray::make(2 * 16, 0.0), 2)
  let ti = mesh.thin_instances.unwrap()
  flush_thin_instances(mesh)
  assert_eq(ti.dirty_min, 0)
  assert_eq(ti.dirty_max, 2)
  set_thin_instance_colors(mesh, FixedArray::make(2 * 4, 1.0))
  sync_thin_instance_gpu_data(engine, ti, true)
  set_thin_instance_color(mesh, 1, 0.0, 1.0, 0.0, 1.0)
  sync_thin_instance_gpu_data(engine, ti, true)
  assert_eq(ti.dirty_color_min, ti.count)
  assert_eq(ti.dirty_color_max, 0)
  assert_true(sync_thin_instance_for_draw(engine, ti, true, mesh) is None)
  set_thin_instance_count(mesh, 1)
  assert_true(sync_thin_instance_for_draw(engine, ti, true, mesh) is Some(_))
  assert_true(ti.draw_args_buffer is Some(_))
  ti.release_gpu(engine)
  flush_gpu_retirements(engine)
  assert_true(mock.log().contains("buffer_destroy|"))
}

///|
test "retirement queue batches, out-of-order ids, callback error and drain" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let events : Ref[Int32] = { val: 0, }
  engine.retiring.push((77, [fn() { events.val = events.val + 1 }]))
  engine.retirements.push(fn() { events.val = events.val + 10 })
  flush_gpu_retirements(engine)
  assert_eq(events.val, 10)
  drain_gpu_retirements(engine)
  assert_eq(events.val, 11)

  let mock2 = @mock.MockBackend::new()
  mock2.set_on_submitted_work_done(@mock.MockOutcome::Error("work boom"))
  let engine2 = s6_engine(mock2)
  let events2 : Ref[Int32] = { val: 0, }
  engine2.retirements.push(fn() { events2.val = events2.val + 5 })
  flush_gpu_retirements(engine2)
  assert_eq(events2.val, 0)
  drain_gpu_retirements(engine2)
  assert_eq(events2.val, 5)
  // Empty flush/drain paths.
  flush_gpu_retirements(engine2)
  drain_gpu_retirements(engine2)
}

///|
test "mesh features cover every flag and variant keys" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let ident = @math.create_identity_mat4()
  let mats = FixedArray::make(16, 0.0)
  for i in 0..<16 {
    mats[i] = ident[i]
  }
  let spec = MeshGeometrySpec::{
    positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: Some([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 2.0]),
    uvs: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    uvs2: Some([0.0, 0.0, 1.0, 0.0, 0.0, 1.0]),
    colors: Some([1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]),
    indices: [0, 1, 2],
    index_format: @gpu.IndexFormat::Uint32,
    interleave_position: None,
    interleave_normal: None,
    interleave_uv: None,
  }
  let geom = create_mesh_geometry(engine, "feat", spec)
  let mesh = create_mesh_with_geometry(
    "feat-mesh",
    geom,
    flat_normal=true,
    topology=4,
    mirrored=true,
  )
  assert_eq(
    mesh_features_of(mesh) & @material.MSH_HAS_TANGENTS,
    @material.MSH_HAS_TANGENTS,
  )
  try! set_thin_instances(mesh, mats, 1)
  assert_eq(
    mesh_features_of(mesh) & @material.MSH_HAS_THIN_INSTANCES,
    @material.MSH_HAS_THIN_INSTANCES,
  )
  assert_eq(mesh_features_of(mesh) & @material.MSH_HAS_INSTANCE_COLOR, 0)
  set_thin_instance_colors(mesh, [1.0, 1.0, 1.0, 1.0])
  let f = mesh_features_of(mesh)
  assert_true((f & @material.MSH_HAS_INSTANCE_COLOR) != 0)
  assert_true((f & @material.MSH_HAS_VERTEX_COLOR) != 0)
  assert_true((f & @material.MSH_HAS_UV2) != 0)
  assert_true((f & @material.MSH_FLAT_NORMAL) != 0)
  assert_true((f & @material.MSH_REVERSE_WINDING) != 0)
  assert_true((f & @material.MSH_INDEX_U32) != 0)
  assert_eq((f >> @material.MSH_TOPOLOGY_SHIFT) & 7, 4)

  // Mesh accessors.
  mesh.set_has_vertex_alpha(true)
  assert_true(mesh.has_vertex_alpha())
  mesh.set_mirrored(false)
  assert_false(mesh.is_mirrored())
  assert_eq(mesh.topology_mode(), 4)

  // Variant key includes mesh feature branch and both kinds.
  let k1 = variant_key(RENDERABLE_PBR, 1, 2, 0, 0, "-/-/-", 0, "", 4, 0, "")
  let k2 = variant_key(
    RENDERABLE_STANDARD,
    1,
    2,
    f,
    8,
    "32,0/-/-",
    0,
    "",
    4,
    0,
    "",
  )
  assert_true(k1.has_prefix("pbr:1:2:0:"))
  assert_true(k2.has_prefix("standard:1:2:mf"))
  assert_true(k2.contains(":8:32,0/-/-"))
}

///|
test "sync_renderable_list skips disposed and duplicate meshes" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let disposed = s6_tri_mesh(engine)
  disposed.disposed = true
  let no_mat = s6_tri_mesh(engine)
  let live = s6_tri_mesh(engine)
  live.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  let seq : Ref[Int32] = { val: 0, }
  let out = sync_renderable_list([], [disposed, no_mat, live, live], seq)
  assert_eq(out.length(), 1)
  assert_eq(seq.val, 1)
  let out2 = sync_renderable_list(out, [live], seq)
  assert_eq(out2.length(), 1)
  assert_eq(seq.val, 1)

  // Late thin/color/alpha changes must invalidate mesh features and the
  // Standard transparency decision even when the material is unchanged.
  let matrices = FixedArray::make(16, 0.0)
  let identity = @math.create_identity_mat4()
  for i in 0..<16 {
    matrices[i] = identity[i]
  }
  try! set_thin_instances(live, matrices, 1)
  let out3 = sync_renderable_list(out2, [live], seq)
  assert_true((out3[0].mesh_features & @material.MSH_HAS_THIN_INSTANCES) != 0)
  set_thin_instance_colors(live, [1.0, 1.0, 1.0, 0.5])
  live.set_has_vertex_alpha(true)
  let out4 = sync_renderable_list(out3, [live], seq)
  assert_true((out4[0].mesh_features & @material.MSH_HAS_INSTANCE_COLOR) != 0)
  assert_true(out4[0].transparent)
  live.set_has_vertex_alpha(false)
  let out5 = sync_renderable_list(out4, [live], seq)
  assert_false(out5[0].transparent)
  live.set_mirrored(true)
  let out6 = sync_renderable_list(out5, [live], seq)
  assert_true((out6[0].mesh_features & @material.MSH_REVERSE_WINDING) != 0)
  assert_eq(seq.val, 1)
}

///|
test "line strip and other non-triangle-line topologies disable culling" {
  assert_eq(topology_cull_mode(1, false), @gpu.CullMode::None)
  assert_eq(topology_cull_mode(2, false), @gpu.CullMode::None)
  assert_eq(topology_cull_mode(3, false), @gpu.CullMode::None)
  assert_eq(topology_cull_mode(3, true), @gpu.CullMode::None)
  assert_eq(topology_cull_mode(4, false), @gpu.CullMode::Back)
  assert_eq(topology_cull_mode(4, true), @gpu.CullMode::None)
}

///|
test "interleaved geometry shares buffers, optional attributes and dedup destroy" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let raw = Bytes::make(128, b'\x00')
  let src_pos = InterleavedAttributeSource::{
    buffer_view_id: 7,
    data: raw,
    stride: 32L,
    offset: 0L,
    vertex_count: 4,
  }
  let src_norm = InterleavedAttributeSource::{
    buffer_view_id: 7,
    data: raw,
    stride: 32L,
    offset: 12L,
    vertex_count: 4,
  }
  let src_uv = InterleavedAttributeSource::{
    buffer_view_id: 7,
    data: raw,
    stride: 32L,
    offset: 24L,
    vertex_count: 4,
  }
  let inter = FixedArray::from_array([
    0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0,
  ])
  let spec = MeshGeometrySpec::{
    positions: inter,
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: Some([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 2.0]),
    uvs: [],
    uvs2: Some([0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 1.0]),
    colors: Some([
      1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
      1.0,
    ]),
    indices: [0, 1, 2],
    index_format: @gpu.IndexFormat::Uint32,
    interleave_position: Some(src_pos),
    interleave_normal: Some(src_norm),
    interleave_uv: Some(src_uv),
  }
  let geom = create_mesh_geometry(engine, "inter", spec)
  assert_true(geom.gpu.has_uvs)
  assert_true(geom.gpu.position_packing is Some(_))
  assert_true(geom.gpu.normal_packing is Some(_))
  assert_true(geom.gpu.uv_packing is Some(_))
  assert_true(geom.gpu.tangents is Some(_))
  assert_true(geom.gpu.uvs2 is Some(_))
  assert_true(geom.gpu.colors is Some(_))
  assert_eq(geom.gpu.index_format, @gpu.IndexFormat::Uint32)
  let m = create_mesh_with_geometry(
    "inter-mesh",
    geom,
    flat_normal=true,
    topology=4,
    mirrored=true,
  )
  assert_true(m.is_mirrored())
  assert_eq(m.topology_mode(), 4)
  assert_eq(packing_key(m), "32,0/32,12/32,24")
  // Empty optional arrays produce None and zeroed UV buffer.
  let spec2 = MeshGeometrySpec::{
    positions: inter,
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: Some([]),
    uvs: [],
    uvs2: Some([]),
    colors: Some([]),
    indices: [0, 1, 2],
    index_format: @gpu.IndexFormat::Uint16,
    interleave_position: None,
    interleave_normal: None,
    interleave_uv: None,
  }
  let geom2 = create_mesh_geometry(engine, "plain", spec2)
  assert_false(geom2.gpu.has_uvs)
  assert_true(geom2.gpu.tangents is None)
  assert_true(geom2.gpu.uvs2 is None)
  assert_true(geom2.gpu.colors is None)
  // Release both meshes; shared interleaved buffer appears in position/normal/uv
  // and must be destroyed only once by the dedup loop.
  let scene = create_scene_context(engine.surfaces[0])
  try! add_to_scene(scene, SceneEntity::Mesh(m))
  remove_from_scene(scene, SceneEntity::Mesh(m))
  remove_from_scene(scene, SceneEntity::Mesh(m))
  let m2 = create_mesh_with_geometry("plain-mesh", geom2)
  remove_from_scene(scene, SceneEntity::Mesh(m2))
  flush_gpu_retirements(engine)
  let log = mock.log()
  assert_true(log.contains("buffer_destroy|"))
}
