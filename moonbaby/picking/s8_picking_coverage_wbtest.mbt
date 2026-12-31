// S8 deformed picking coverage.

///|
fn s8p_skeleton(
  engine : @core.EngineContext,
  vertex_count : Int32,
  eight : Bool,
) -> @core.SkeletonData {
  let joints = FixedArray::make(vertex_count * 4, 0)
  let weights = FixedArray::make(vertex_count * 4, 0.25)
  let bone = FixedArray::make(16, 0.0)
  bone[0] = 1.0
  bone[5] = 1.0
  bone[10] = 1.0
  bone[15] = 1.0
  @core.create_skeleton_data(
    engine,
    joints,
    weights,
    1,
    bone,
    if eight {
      Some(FixedArray::make(vertex_count * 4, 0))
    } else {
      None
    },
    if eight {
      Some(FixedArray::make(vertex_count * 4, 0.25))
    } else {
      None
    },
  )
}

///|
fn s8p_morph(
  engine : @core.EngineContext,
  vertex_count : Int32,
) -> @core.MorphTargetData {
  let positions = FixedArray::make(vertex_count * 3, 0.1)
  @core.create_morph_targets(
    engine,
    [@core.MorphTargetGeometry::{ positions, normals: None, }],
    vertex_count,
    Some([0.5]),
  )
}

///|
test "coverage: picking shader feature helpers" {
  let inputs = picking_vertex_inputs(true, true, true)
  assert_true(inputs.contains("@builtin(vertex_index) vertexIndex:u32"))
  assert_true(inputs.contains("joints1:vec4<u32>"))
  assert_true(
    picking_vertex_inputs(false, true, false).contains("joints:vec4<u32>"),
  )
  assert_true(picking_morph_helpers(1).contains("@binding(1)"))
  assert_true(picking_morph_helpers(2).contains("@binding(2)"))
  assert_true(picking_morph_code().contains("morph.count"))
  assert_true(picking_skeleton_helpers(3).contains("@binding(3)"))
  assert_true(picking_skeleton_code(true).contains("joints1"))
  assert_eq(picking_skeleton_code(false).contains("joints1"), false)
  let base = picking_shader_source_features(false, false, false, false, false)
  assert_true(base.contains("var vertexPos=position;"))
  let full = picking_shader_source_features(true, true, true, true, true)
  assert_true(full.contains("primitive_index"))
  assert_true(full.contains("morphDeltas"))
  assert_true(full.contains("boneSampler"))
  assert_true(full.contains("joints1"))
  let s4 = picking_shader_source_features(false, false, false, true, false)
  assert_true(s4.contains("boneSampler"))
  assert_false(s4.contains("joints1"))
}

///|
test "coverage: deformed picker pipeline, snapshots and unsupported thin skeleton" {
  let f = pw_fixture(detailed_feature=true)
  let mesh = pw_mesh(f, "deform")
  let vc = mesh.cpu_positions().unwrap().length() / 3
  @core.adopt_mesh_skeleton(mesh, s8p_skeleton(f.engine, vc, true))
  @core.adopt_mesh_morph_targets(mesh, s8p_morph(f.engine, vc))
  let picker = create_gpu_picker(f.scene)
  enable_detailed_picking(picker)
  let infos : Array[PickingInfo] = []
  let errs : Array[String] = []
  pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { infos.push(i) },
    on_error=fn(e) { errs.push(@core.decode_error(e)) },
  )
  assert_eq(errs.length(), 0)
  assert_eq(infos.length(), 1)
  // Detailed resolve uses the snapshot deformation helper directly.
  let range = PickRange::{
    base: 1,
    count: 1,
    mesh,
    thin: false,
    thin_version: 0,
    world: @math.create_identity_mat4(),
    cpu_positions: mesh.cpu_positions(),
    cpu_normals: mesh.cpu_normals(),
    cpu_indices: Some(mesh.cpu_indices()),
    bone_snapshot: Some(mesh.skeleton().unwrap().bone_matrices.copy()),
    morph_weights_snapshot: Some(FixedArray::from_array([0.5])),
    skeleton_snapshot: mesh.skeleton(),
    morph_snapshot: mesh.morph_targets(),
  }
  let out = FixedArray::make(3, 0.0)
  assert_true(pick_snapshot_deformed_position(range, 0, out))
  // Missing cpu positions and out-of-range vertex.
  let range_no_pos : PickRange = { ..range, cpu_positions: None, }
  assert_false(pick_snapshot_deformed_position(range_no_pos, 0, out))
  assert_false(pick_snapshot_deformed_position(range, -1, out))
  assert_false(pick_snapshot_deformed_position(range, 9999, out))
  // 4-influence skeleton skips the joints1 branch.
  let mesh4 = pw_mesh(f, "deform4")
  let vc4 = mesh4.cpu_positions().unwrap().length() / 3
  @core.adopt_mesh_skeleton(mesh4, s8p_skeleton(f.engine, vc4, false))
  let range4 = PickRange::{
    ..range,
    mesh: mesh4,
    bone_snapshot: Some(mesh4.skeleton().unwrap().bone_matrices.copy()),
    morph_weights_snapshot: None,
    skeleton_snapshot: Some(mesh4.skeleton().unwrap()),
    morph_snapshot: None,
  }
  assert_true(pick_snapshot_deformed_position(range4, 0, out))
  let _ = picker_deform_layout(picker, false, false, true)
  dispose_picker(picker)

  // Thin + morph picks use the thin deform layout.
  let f2 = pw_fixture(detailed_feature=true)
  let thin = pw_mesh(f2, "thin-morph")
  let vct = thin.cpu_positions().unwrap().length() / 3
  @core.adopt_mesh_morph_targets(thin, s8p_morph(f2.engine, vct))
  try! @core.set_thin_instances(thin, FixedArray::make(16, 0.0), 1)
  let picker2 = create_gpu_picker(f2.scene)
  let infos2 : Array[PickingInfo] = []
  pick_async_pixels(
    picker2,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(i) { infos2.push(i) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(infos2.length(), 1)
  // Adopting a live skeleton after enabling thin instances is rejected at the
  // core mutation boundary, before a picker could ever record the mesh.
  let mut unsupported = false
  @core.adopt_mesh_skeleton(thin, s8p_skeleton(f2.engine, vct, false)) catch {
    _ => unsupported = true
  }
  assert_true(unsupported)
  dispose_picker(picker2)
  @core.dispose_engine(f.engine)
  @core.dispose_engine(f2.engine)
}

///|
test "review: detailed deformation uses recorded runtime identities after swap" {
  let f = pw_fixture(detailed_feature=true)
  let mesh = pw_mesh(f, "snapshot-swap")
  let vc = mesh.cpu_positions().unwrap().length() / 3
  @core.adopt_mesh_skeleton(mesh, s8p_skeleton(f.engine, vc, false))
  @core.adopt_mesh_morph_targets(mesh, s8p_morph(f.engine, vc))
  let old_skeleton = mesh.skeleton().unwrap()
  let old_morph = mesh.morph_targets().unwrap()
  let range = PickRange::{
    base: 1,
    count: 1,
    mesh,
    thin: false,
    thin_version: 0,
    world: @math.create_identity_mat4(),
    cpu_positions: mesh.cpu_positions(),
    cpu_normals: mesh.cpu_normals(),
    cpu_indices: Some(mesh.cpu_indices()),
    bone_snapshot: Some(old_skeleton.bone_matrices.copy()),
    morph_weights_snapshot: Some(old_morph.weights.copy()),
    skeleton_snapshot: Some(old_skeleton),
    morph_snapshot: Some(old_morph),
  }
  let out = FixedArray::make(3, 0.0)
  assert_true(pick_snapshot_deformed_position(range, 0, out))
  let expected = FixedArray::from_array([out[0], out[1], out[2]])
  // Replace both runtimes before readback. The old objects are disposed but
  // remain valid CPU snapshots; the new objects must not leak into the result.
  let new_bone = FixedArray::make(16, 0.0)
  new_bone[0] = 1.0
  new_bone[5] = 1.0
  new_bone[10] = 1.0
  new_bone[15] = 1.0
  new_bone[12] = 99.0
  let new_skeleton = @core.create_skeleton_data(
    f.engine,
    FixedArray::make(vc * 4, 0),
    FixedArray::make(vc * 4, 1.0),
    1,
    new_bone,
    None,
    None,
  )
  @core.adopt_mesh_skeleton(mesh, new_skeleton)
  @core.adopt_mesh_morph_targets(
    mesh,
    @core.create_morph_targets(
      f.engine,
      [
        @core.MorphTargetGeometry::{
          positions: FixedArray::make(vc * 3, 99.0),
          normals: None,
        },
      ],
      vc,
      Some([1.0]),
    ),
  )
  assert_true(pick_snapshot_deformed_position(range, 0, out))
  assert_eq(out[0], expected[0])
  assert_eq(out[1], expected[1])
  assert_eq(out[2], expected[2])
  dispose_picker(create_gpu_picker(f.scene))
  @core.dispose_engine(f.engine)
}
