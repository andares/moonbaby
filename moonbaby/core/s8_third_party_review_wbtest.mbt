// Third-party review regressions for the S8 upstream-golden closure round.

///|
test "review: unchanged weighted pose does not bump deformation versions or reupload" {
  let engine = s8_engine()
  let skeleton = review_skeleton(engine)
  let mesh = create_box(engine)
  let binding = SkeletonBinding::with_runtime(
    [0],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
    skeleton,
    mesh~,
  )
  let group = create_animation_groups(GltfAnimationData::{
      clips: [
        review_clip([
          AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
        ]),
      ],
      nodes: [NodeRest::identity()],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("unchanged")],
      skeletons: [binding],
      morph_bindings: [],
    })[0]
  group.weight = 0.5
  let ctrl = match group.driver {
    GltfDriver(c) => c
    _ => abort("expected glTF driver")
  }
  let targets : Array[GltfBlendTarget] = []
  let ti = gltf_blend_get_target(targets, ctrl)
  gltf_blend_accumulate_group(group, ctrl, targets[ti], 0.0)
  let manager = create_animation_manager()
  gltf_blend_upload_target(manager, targets[ti])
  let sk_version = skeleton.deformation_version()
  let mesh_version = mesh.deformation_version()
  // Same target is uploaded again without any new pose contribution.
  gltf_blend_upload_target(manager, targets[ti])
  assert_eq(skeleton.deformation_version(), sk_version)
  assert_eq(mesh.deformation_version(), mesh_version)
  dispose_mesh_gpu(mesh)
  flush_gpu_retirements(engine)
}

///|
test "review: stopped unrelated clip skeleton is not reset by weighted target" {
  let engine = s8_engine()
  let sk_a = review_skeleton(engine)
  let sk_b = review_skeleton(engine)
  sk_b.bone_matrices[12] = 7.5
  let bind_a = SkeletonBinding::with_runtime(
    [1],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
    sk_a,
  )
  let bind_b = SkeletonBinding::with_runtime(
    [2],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
    sk_b,
  )
  let nodes = [
    NodeRest::identity(),
    { ..NodeRest::identity(), parent_idx: 0, },
    { ..NodeRest::identity(), parent_idx: 0, },
  ]
  let clip_a = review_clip([
    AnimationChannel::{ sampler_idx: 0, node_idx: 1, path: Translation, },
  ])
  let clip_b = review_clip([
    AnimationChannel::{ sampler_idx: 0, node_idx: 2, path: Translation, },
  ])
  let groups = create_animation_groups(GltfAnimationData::{
    clips: [clip_a, clip_b],
    nodes,
    node_targets: [None, None, None],
    excluded_node_indices: [],
    node_names: [Some("root"), Some("jointA"), Some("jointB")],
    skeletons: [bind_a, bind_b],
    morph_bindings: [],
  })
  groups[0].weight = 0.5
  groups[1].weight = 0.5 // group B starts stopped and must remain untouched.
  let manager = create_animation_manager(options=AnimationManagerOptions::{
    engine: Some(engine),
    fixed_delta_ms: None,
    on_update: None,
  })
  enable_animation_blending(manager)
  try! add_animation_groups(manager, groups)
  try! update_animation_manager(manager, 16.0)
  assert_eq(sk_b.bone_matrices[12], 7.5)
  release_skeleton_data(sk_a)
  release_skeleton_data(sk_b)
  flush_gpu_retirements(engine)
}

///|
test "review: disposed weighted skeleton keeps CPU mirror but suppresses texture upload" {
  let pair = ag_engine_mock()
  let engine = pair.0
  let mock = pair.1
  let skeleton = review_skeleton(engine)
  let binding = SkeletonBinding::with_runtime(
    [0],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
    skeleton,
  )
  let clip = AnimationClip::{
    name: "disposed-weighted",
    channels: [
      AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
    ],
    samplers: [
      AnimationSampler::new([0.0, 1.0], [0.0, 0.0, 0.0, 4.0, 0.0, 0.0], Linear),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let group = create_animation_groups(GltfAnimationData::{
      clips: [clip],
      nodes: [NodeRest::identity()],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("joint")],
      skeletons: [binding],
      morph_bindings: [],
    })[0]
  group.weight = 0.5
  let manager = create_animation_manager(options=AnimationManagerOptions::{
    engine: Some(engine),
    fixed_delta_ms: None,
    on_update: None,
  })
  enable_animation_blending(manager)
  try! add_animation_group(manager, group)
  release_skeleton_data(skeleton)
  let tex_before = ag_count_substr(mock.log(), "queue_write_texture(")
  try! update_animation_manager(manager, 500.0)
  // translation 2 * weight 0.5 = 1; ROOT_TRANSFORM mirrors X to -1.
  assert_eq(skeleton.bone_matrices[12], -1.0)
  assert_eq(ag_count_substr(mock.log(), "queue_write_texture("), tex_before)
  flush_gpu_retirements(engine)
}

///|
test "review: property group disposal releases mixer scratch and custom owners" {
  let state = Ref::{ val: 0.0, }
  let target = PropertyAnimationTarget::from_resolver(fn(path, _stride) {
    PropertyAnimationBinding::new(None, fn() { 991 }, path, fn(v, off) {
      state.val = v[off]
    })
  })
  let clip = try! create_property_animation_clip("scratch-release", [
    PropertyAnimationTrackOptions::{
      path: "x",
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: Scalar(0.0), },
        AnimationKeyframe::{ time: Some(1.0), frame: None, value: Scalar(1.0), },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
  let manager = create_animation_manager()
  enable_property_animation_blending(manager)
  let group = try! create_property_animation_group(manager, target, clip)
  try! set_animation_weight(group, 0.5)
  try! update_animation_manager(manager, 0.0)
  assert_true(manager.property_mix_scratch.buckets.length() > 0)
  remove_animation_group(manager, group)
  assert_eq(manager.property_mix_scratch.bucket_count, 0)
  assert_eq(manager.property_mix_scratch.buckets.length(), 0)
}

///|
test "review: weighted IBM scratch is cached across ticks" {
  let engine = s8_engine()
  let skeleton = review_skeleton(engine)
  let binding = SkeletonBinding::with_runtime(
    [0],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
    skeleton,
  )
  let group = create_animation_groups(GltfAnimationData::{
      clips: [
        review_clip([
          AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
        ]),
      ],
      nodes: [NodeRest::identity()],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("ibm-cache")],
      skeletons: [binding],
      morph_bindings: [],
    })[0]
  group.weight = 0.5
  let manager = create_animation_manager(options=AnimationManagerOptions::{
    engine: Some(engine),
    fixed_delta_ms: None,
    on_update: None,
  })
  enable_animation_blending(manager)
  try! add_animation_group(manager, group)
  try! update_animation_manager(manager, 16.0)
  let target = manager.gltf_blend_scratch.targets[0]
  let ibm0 = target.skeleton_ibms[0]
  try! update_animation_manager(manager, 16.0)
  assert_true(physical_equal(ibm0, target.skeleton_ibms[0]))
  release_skeleton_data(skeleton)
  flush_gpu_retirements(engine)
}

///|
test "review: bone and morph upload scratch keeps Bytes identity across frames" {
  let pair = ag_engine_mock()
  let engine = pair.0
  let mock = pair.1
  let skeleton = review_skeleton(engine)
  let morph = create_morph_targets(
    engine,
    [MorphTargetGeometry::{ positions: [0.1, 0.0, 0.0], normals: None, }],
    1,
    Some([0.0]),
  )
  skeleton.bone_matrices[12] = 1.0
  skeleton.mark_dirty()
  assert_true(skeleton.upload_bone_texture())
  try! set_morph_target_weights(engine, morph, [0.5])
  let first_bone = mock.texture_write_payloads()[0]
  // Payload 0/1 = skeleton joints+weights, 2 = morph deltas, 3 = morph weights.
  let first_weights = mock.buffer_write_payloads()[4]
  skeleton.bone_matrices[12] = 2.0
  skeleton.mark_dirty()
  assert_true(skeleton.upload_bone_texture())
  try! set_morph_target_weights(engine, morph, [0.75])
  // If upload scratch is reused, the first recorded payload is a live view and
  // now contains the second pose too. A fresh copy would keep the first pose.
  assert_eq(read_f32_review(first_bone, 12 * 4), 2.0)
  assert_eq(read_f32_review(first_weights, 0), 0.75)
  try! set_morph_target_weight(engine, morph, 0, 0.25)
  let first_single = mock.buffer_write_payloads()[6]
  try! set_morph_target_weight(engine, morph, 0, 0.125)
  assert_eq(read_f32_review(first_single, 0), 0.125)
  release_skeleton_data(skeleton)
  release_morph_targets(morph)
  flush_gpu_retirements(engine)
}

///|
fn read_f32_review(data : Bytes, offset : Int32) -> Double {
  @float.Float::reinterpret_from_uint(read_u32_le_core(data, offset)).to_double()
}

///|
test "review: gltf group disposal releases weighted target scratch" {
  let engine = s8_engine()
  let skeleton = review_skeleton(engine)
  let binding = SkeletonBinding::with_runtime(
    [0],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
    skeleton,
  )
  let group = create_animation_groups(GltfAnimationData::{
      clips: [
        review_clip([
          AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
        ]),
      ],
      nodes: [NodeRest::identity()],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("dispose-target")],
      skeletons: [binding],
      morph_bindings: [],
    })[0]
  group.weight = 0.5
  let manager = create_animation_manager(options=AnimationManagerOptions::{
    engine: Some(engine),
    fixed_delta_ms: None,
    on_update: None,
  })
  enable_animation_blending(manager)
  try! add_animation_group(manager, group)
  try! update_animation_manager(manager, 0.0)
  assert_true(manager.gltf_blend_scratch.targets.length() > 0)
  remove_animation_group(manager, group)
  assert_eq(manager.gltf_blend_scratch.targets.length(), 0)
  assert_eq(manager.gltf_blend_scratch.weighted_nodes.length(), 0)
  release_skeleton_data(skeleton)
  flush_gpu_retirements(engine)
}
