// Targeted branch coverage for defensive/fallback paths in S8 runtime modules.

///|
test "branch coverage: deform parts short override and short skin arrays" {
  let pair = ag_engine_mock()
  let engine = pair.0
  let positions = FixedArray::make(12, 0.0)
  for i in 0..<12 {
    positions[i] = i.to_double() * 0.25
  }
  let normals = FixedArray::make(12, 0.0)
  let indices : FixedArray[Int32] = [0, 1, 2]
  let mesh = create_mesh_from_data(
    engine, "shortskin", positions, normals, indices,
  )
  let m_targets : Array[MorphTargetGeometry] = [
    { positions: FixedArray::make(12, 0.1), normals: None, },
    { positions: FixedArray::make(12, 0.2), normals: None, },
  ]
  let mt = create_morph_targets(engine, m_targets, 4, Some([0.5, 0.5]))
  let out = FixedArray::make(3, 0.0)
  // Override weights shorter than count=2 -> `else 0.0` weight fallback.
  assert_true(
    compute_deformed_parts_to_ref(
      positions,
      3,
      Some(mt),
      Some(FixedArray::make(1, 0.5)),
      None,
      None,
      out,
    ),
  )
  // Short weights array (len 4) for vertex 3 -> weights `else 0.0` fallback.
  let sk_w = create_skeleton_data(
    engine,
    FixedArray::make(16, 0),
    FixedArray::make(4, 0.5),
    2,
    FixedArray::make(32, 1.0),
    None,
    None,
  )
  assert_true(
    compute_deformed_parts_to_ref(
      positions,
      3,
      None,
      None,
      Some(sk_w),
      None,
      out,
    ),
  )
  // Short joints array (len 4) with positive weights at vertex 3 -> joints `else 0`.
  let sk_j = create_skeleton_data(
    engine,
    FixedArray::make(4, 0),
    FixedArray::make(16, 0.5),
    2,
    FixedArray::make(32, 1.0),
    None,
    None,
  )
  assert_true(
    compute_deformed_parts_to_ref(
      positions,
      3,
      None,
      None,
      Some(sk_j),
      None,
      out,
    ),
  )
  // Small out buffer rejected (out.length() < 3 branch).
  assert_false(
    compute_deformed_parts_to_ref(
      positions,
      0,
      None,
      None,
      None,
      None,
      FixedArray::make(2, 0.0),
    ),
  )
  let _ = mesh
  dispose_mesh_gpu(mesh)
  flush_gpu_retirements(engine)
}

///|
test "branch coverage: zero-count morph weights equality loop and short joints in bounds" {
  let pair = ag_engine_mock()
  let engine = pair.0
  let empty_m = create_morph_targets(engine, [], 0, Some([]))
  try! set_morph_target_weights(engine, empty_m, [])
  assert_true(morph_weights_equal([], []))
  assert_true(morph_weights_equal([1.0, 2.0], [1.0, 2.0]))
  assert_false(morph_weights_equal([1.0], [2.0]))
  assert_false(morph_weights_equal([1.0], [1.0, 2.0]))
  release_morph_targets(empty_m)
  flush_gpu_retirements(engine)
}

///|
test "branch coverage: morph/skeleton provider bounds fallback chains" {
  let pair = ag_engine_mock()
  let engine = pair.0
  let positions = FixedArray::make(18, 0.0)
  for i in 0..<positions.length() {
    positions[i] = (i.to_double() - 9.0) * 0.3
  }
  let normals = FixedArray::make(18, 0.0)
  let indices : FixedArray[Int32] = [0, 1, 2]
  let base_bmin = (-1.0, -1.0, -1.0)
  let base_bmax = (1.0, 1.0, 1.0)

  let mesh = create_mesh_from_data(
    engine, "mfallback", positions, normals, indices,
  )
  mesh.bound_min = Some(base_bmin)
  mesh.bound_max = Some(base_bmax)
  let one_target : Array[MorphTargetGeometry] = [
    { positions: FixedArray::make(18, 0.1), normals: None, },
  ]
  let mt = create_morph_targets(engine, one_target, 6, Some([0.5]))
  adopt_mesh_morph_targets(mesh, mt)
  let prev_t : (@math.Vec3Tuple, @math.Vec3Tuple) = (base_bmin, base_bmax)

  // Empty positions Some(p) with p.length() == 0.
  mesh.cpu_geometry.positions = Some(FixedArray::make(0, 0.0))
  assert_true(mesh.cpu_positions().unwrap().length() == 0)
  let _ = shadow_morph_provider_bounds(mesh, Some(prev_t))
  let b1 = shadow_morph_provider_bounds(mesh, None)
  assert_true(b1 is Some(_))
  mesh.bound_min = None
  mesh.bound_max = None
  assert_true(shadow_morph_provider_bounds(mesh, None) is None)

  // cpu_positions() is None (tight position_source is None).
  mesh.cpu_geometry.positions = None
  assert_true(mesh.cpu_positions() is None)
  mesh.bound_min = Some(base_bmin)
  mesh.bound_max = Some(base_bmax)
  let _ = shadow_morph_provider_bounds(mesh, Some(prev_t))
  let b2 = shadow_morph_provider_bounds(mesh, None)
  assert_true(b2 is Some(_))
  mesh.bound_min = None
  mesh.bound_max = None
  assert_true(shadow_morph_provider_bounds(mesh, None) is None)

  // Morph count exceeds targets.length() -> continue branch.
  mesh.cpu_geometry.positions = Some(positions)
  mesh.bound_min = Some(base_bmin)
  mesh.bound_max = Some(base_bmax)
  let big_m = MorphTargetData::{
    deltas_buffer: mt.deltas_buffer,
    count: 4,
    weights_buffer: mt.weights_buffer,
    targets: mt.targets,
    weights: FixedArray::make(4, 0.5),
    names: mt.names,
    weight_upload_data: mt.weight_upload_data,
    weight_upload_bytes: mt.weight_upload_bytes,
    single_weight_upload_data: mt.single_weight_upload_data,
    single_weight_upload_bytes: mt.single_weight_upload_bytes,
    vertex_count: 6,
    engine: mt.engine,
    ref_count: 1,
    disposed: false,
    version: 1,
  }
  let mesh2 = create_mesh_from_data(engine, "mbig", positions, normals, indices)
  mesh2.bound_min = Some(base_bmin)
  mesh2.bound_max = Some(base_bmax)
  mesh2.morph_targets = Some(big_m)
  let _ = shadow_morph_provider_bounds(mesh2, Some(prev_t))

  // Skeleton provider with empty/missing CPU positions and short joints array.
  let ident = FixedArray::make(32, 0.0)
  for j in 0..<2 {
    for c in 0..<4 {
      ident[j * 16 + c * 4] = 1.0
    }
  }
  let sk_j = create_skeleton_data(
    engine,
    FixedArray::make(4, 0),
    FixedArray::make(24, 0.5),
    2,
    ident,
    None,
    None,
  )
  let mesh3 = create_mesh_from_data(engine, "skb", positions, normals, indices)
  try! adopt_mesh_skeleton(mesh3, sk_j)
  mesh3.cpu_geometry.positions = Some(FixedArray::make(0, 0.0))
  assert_eq(shadow_skeleton_provider_bounds(mesh3, Some(prev_t)), Some(prev_t))
  mesh3.cpu_geometry.positions = None
  assert_true(mesh3.cpu_positions() is None)
  assert_eq(shadow_skeleton_provider_bounds(mesh3, Some(prev_t)), Some(prev_t))
  assert_true(shadow_skeleton_provider_bounds(mesh3, None) is None)
  // Restore positions: short joints + positive weights hits `else 0` joint index.
  mesh3.cpu_geometry.positions = Some(positions)
  let _ = shadow_skeleton_provider_bounds(mesh3, None)
  let _ = shadow_local_bounds_expanded(mesh3, false, true)

  dispose_mesh_gpu(mesh)
  dispose_mesh_gpu(mesh2)
  dispose_mesh_gpu(mesh3)
  flush_gpu_retirements(engine)
}

///|
test "branch coverage: controller mask names fallback and morph loop guards" {
  let pair = ag_engine_mock()
  let engine = pair.0
  let clip = AnimationClip::{
    name: "cm",
    channels: [
      { sampler_idx: 0, node_idx: 1, path: Weights, },
      { sampler_idx: 1, node_idx: 2, path: Weights, },
    ],
    samplers: [
      AnimationSampler::new([0.0, 1.0], [0.0, 1.0, 2.0, 3.0], Linear),
      // 2 keys * 20 targets = 40 floats for node 2 morph weights.
      AnimationSampler::new(
        [0.0, 1.0],
        FixedArray::from_array(Array::make(40, 0.25)),
        Linear,
      ),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let nodes = [
    NodeRest::identity(),
    { ..NodeRest::identity(), tx: 1.0, },
    { ..NodeRest::identity(), tx: 2.0, },
  ]
  let dummy_targets : Array[MorphTargetGeometry] = [
    { positions: FixedArray::make(3, 0.1), normals: None, },
  ]
  let mt = create_morph_targets(engine, dummy_targets, 1, Some([0.0]))
  let mt20_geoms : Array[MorphTargetGeometry] = []
  for _ in 0..<20 {
    mt20_geoms.push({ positions: FixedArray::make(3, 0.1), normals: None, })
  }
  let mt20 = create_morph_targets(engine, mt20_geoms, 1, None)
  // Node 1 group: first binding target_count=0 -> tc<=0 skip; also masked skip.
  let mb0 = MorphBinding::with_runtime(1, 0, mt)
  // Node 2 group: runtime binding tc=20 first, then non-runtime binding with None runtime_morph.
  let mb20 = MorphBinding::with_runtime(2, 20, mt20)
  let mb_none = MorphBinding::new(2, 20)
  // node_names shorter than nodes and containing None -> sync_mask "" fallback.
  let ctrl = create_animation_controller(
    clip,
    nodes,
    [],
    [mb0, mb20, mb_none],
    node_names=[None],
  )
  // Mask node 1 (named "" since names[1] missing -> name "") using Include mask that excludes "".
  let mask = create_animation_group_mask(names=["keeponly"], mode=Include)
  ctrl.set_mask(Some(mask))
  assert_true(ctrl.node_is_masked(1))
  assert_true(ctrl.node_is_masked(2))
  // Unmask node 2 by using a mask retaining "" so node 1 also unmasked; test node_is_masked false branch.
  ctrl.tick(500.0) // masked nodes skip morph evaluation (line 389 continue)
  let mask2 = create_animation_group_mask(names=[""], mode=Include)
  ctrl.set_mask(Some(mask2))
  ctrl.tick(500.0) // node 1 tc<=0 continue; node 2 grows scratch to 20 and hits mb_none None arm
  assert_eq(ctrl.scratch_morph.length(), 20)
  assert_eq(mt20.weights[0], 0.25)
  release_morph_targets(mt)
  release_morph_targets(mt20)
  flush_gpu_retirements(engine)
}

///|
test "branch coverage: property_mixer_advance_time range and wrap edges" {
  let g = cvg_property_group(PropertyDriver([], 0.0, 1.0, 2.0), [])
  // to_time <= from_t -> `else { clip_end }` and duration <= 0 return from_t.
  let t0 = property_mixer_advance_time(g, 0.0, 5.0, 1.0, 2.0)
  assert_eq(t0, 2.0)
  // duration <= 0 via to_t == from_t (`to_time > from_t` true branch with min to clip_end).
  let t1 = property_mixer_advance_time(g, 0.0, 5.0, 6.0, 2.0)
  assert_eq(t1, 2.0)
  // Negative speed loop wrap below from_t -> `group.current_time + duration`.
  g.is_playing = true
  g.loop_animation = true
  g.speed_ratio = -10.0
  g.current_time = 1.2
  let t2 = property_mixer_advance_time(g, 100.0, 1.0, 3.0, 4.0)
  assert_true(t2 >= 1.0 && t2 <= 3.0)
  // Non-loop positive speed reaching to_t -> sets is_playing=false and stopped=true.
  g.loop_animation = false
  g.is_playing = true
  g.speed_ratio = 1.0
  g.current_time = 2.5
  let t3 = property_mixer_advance_time(g, 2000.0, 1.0, 3.0, 4.0)
  assert_eq(t3, 3.0)
  assert_false(g.is_playing)
  assert_true(g.stopped)
}

///|
test "go_to_frame optional engine argument evaluates and pauses" {
  let e = s8_engine()
  let node = create_transform_node("gt-node")
  let nr : &SceneNode = node
  let group = create_animation_groups(GltfAnimationData::{
      clips: [
        review_clip([
          AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
        ]),
      ],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(nr))],
      excluded_node_indices: [],
      node_names: [Some("gt")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  go_to_frame(group, 30.0, engine=e)
  assert_false(group.is_playing)
  assert_eq(group.current_time, 0.5)
  assert_eq(node.position().x(), 1.0)
  go_to_frame(group, 0.0)
  assert_eq(group.current_time, 0.0)
}
