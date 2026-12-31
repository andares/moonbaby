// Third-party S8 review regression tests for confirmed correctness gaps.

///|
fn review_identity_bone() -> FixedArray[Double] {
  let bone = FixedArray::make(16, 0.0)
  bone[0] = 1.0
  bone[5] = 1.0
  bone[10] = 1.0
  bone[15] = 1.0
  bone
}

///|
fn review_skeleton(engine : EngineContext) -> SkeletonData {
  create_skeleton_data(
    engine,
    FixedArray::make(4, 0),
    FixedArray::make(4, 1.0),
    1,
    review_identity_bone(),
    None,
    None,
  )
}

///|
fn review_clip(channels : Array[AnimationChannel]) -> AnimationClip {
  {
    name: "review",
    channels,
    samplers: [
      AnimationSampler::new([0.0, 1.0], [1.0, 2.0, 3.0, 1.0, 2.0, 3.0], Linear),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
}

///|
test "review: each controller updates only skeletons used by its clip" {
  let engine = s8_engine()
  let used = review_skeleton(engine)
  let unrelated = review_skeleton(engine)
  unrelated.bone_matrices[0] = 77.0
  let used_binding = SkeletonBinding::with_runtime(
    [0],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
    used,
  )
  let unrelated_binding = SkeletonBinding::with_runtime(
    [1],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
    unrelated,
  )
  let ctrl = create_animation_controller(
    review_clip([
      AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
    ]),
    [NodeRest::identity(), NodeRest::identity()],
    [used_binding, unrelated_binding],
    [],
  )
  assert_eq(ctrl.skeleton_bindings.length(), 1)
  ctrl.tick(0.0)
  assert_eq(unrelated.bone_matrices[0], 77.0)
  // A channel on a joint's descendant also activates the joint skeleton.
  let child = NodeRest::{ ..NodeRest::identity(), parent_idx: 0, }
  let descendant_ctrl = create_animation_controller(
    review_clip([
      AnimationChannel::{ sampler_idx: 0, node_idx: 1, path: Translation, },
    ]),
    [NodeRest::identity(), child],
    [used_binding, unrelated_binding],
    [],
  )
  assert_eq(descendant_ctrl.skeleton_bindings.length(), 1)
  release_skeleton_data(used)
  release_skeleton_data(unrelated)
  flush_gpu_retirements(engine)
}

///|
test "review: morph and skeleton CPU mirrors use uploaded Float32 values" {
  let engine = s8_engine()
  let precise = 0.1 + 1.0e-12
  let rounded = animation_f32(precise)
  assert_true(precise != rounded)
  let morph = create_morph_targets(
    engine,
    [
      MorphTargetGeometry::{
        positions: [precise, precise, precise],
        normals: Some([precise, precise, precise]),
      },
    ],
    1,
    Some([precise]),
  )
  assert_eq(morph.targets[0].positions[0], rounded)
  assert_eq(morph.targets[0].normals.unwrap()[2], rounded)
  assert_eq(morph.weights[0], rounded)
  let skeleton = create_skeleton_data(
    engine,
    FixedArray::make(4, 0),
    [precise, precise, precise, precise],
    1,
    FixedArray::from_array([precise] + Array::make(15, 0.0)),
    Some(FixedArray::make(4, 0)),
    Some([precise, precise, precise, precise]),
  )
  assert_eq(skeleton.weights[0], rounded)
  assert_eq(skeleton.weights1.unwrap()[0], rounded)
  assert_eq(skeleton.bone_matrices[0], rounded)
  release_morph_targets(morph)
  release_skeleton_data(skeleton)
  flush_gpu_retirements(engine)
}

///|
test "review: blend slerp normalizes near-parallel quaternions" {
  let trs = FixedArray::make(4, 0.0)
  gltf_blend_slerp(trs, 0, 0.0, 0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 2.0, 0.5)
  assert_true((trs[3] - 1.0).abs() < 1.0e-6)
}

///|
test "review: matrix nodes compose blended TRS instead of freezing raw matrix" {
  let matrix = FixedArray::from_array([
    2.0, 0.0, 0.0, 0.0, 0.0, 3.0, 0.0, 0.0, 0.0, 0.0, 4.0, 0.0, 1.0, 2.0, 3.0, 1.0,
  ])
  let rest = NodeRest::{
    parent_idx: -1,
    matrix: Some(matrix),
    tx: 1.0,
    ty: 2.0,
    tz: 3.0,
    rx: 0.0,
    ry: 0.0,
    rz: 0.0,
    rw: 1.0,
    sx: 2.0,
    sy: 3.0,
    sz: 4.0,
  }
  let group = create_animation_groups(GltfAnimationData::{
      clips: [
        review_clip([
          AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
        ]),
      ],
      nodes: [rest],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("matrix")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  group.weight = 0.5
  let ctrl = match group.driver {
    GltfDriver(c) => c
    _ => abort("expected gltf driver")
  }
  let targets : Array[GltfBlendTarget] = []
  let idx = gltf_blend_get_target(targets, ctrl)
  gltf_blend_accumulate_group(group, ctrl, targets[idx], 0.0)
  gltf_blend_upload_target(create_animation_manager(), targets[idx])
  assert_eq(targets[idx].local_matrices[12], 0.5)
  assert_eq(targets[idx].local_matrices[0], 2.0)
  assert_eq(targets[idx].local_matrices[5], 3.0)
  assert_eq(targets[idx].local_matrices[10], 4.0)
}

///|
test "review: targeted animations expose typed node and property targets" {
  let node = create_transform_node("target")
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
      node_names: [Some("target")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  match group.targeted_animations[0].target {
    Some(AnimationTarget::Node(actual)) =>
      assert_true(physical_equal(actual, nr))
    _ => assert_true(false)
  }
  let manager = create_animation_manager()
  let target = create_node_property_animation_target(nr)
  let clip = try! create_property_animation_clip("p", [
    PropertyAnimationTrackOptions::{
      path: "position.x",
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
  let property_group = create_property_animation_group(manager, target, clip) catch {
    err => abort(decode_error(err))
  }
  match property_group.targeted_animations[0].target {
    Some(AnimationTarget::Property(_)) => ()
    _ => assert_true(false)
  }
}

///|
test "review: zero-duration sampler segments retain upstream fallback" {
  let dst = FixedArray::make(3, 9.0)
  let sampler = AnimationSampler::new([0.0, 0.0], [1.0, 2.0, 3.0], Linear)
  evaluate_sampler(sampler, 0.0 / 0.0, 1, false, dst, 0)
  assert_eq(dst[0], 1.0)
  let cubic = AnimationSampler::new(
    [0.0, 0.0],
    FixedArray::make(6, 1.0),
    CubicSpline,
  )
  evaluate_sampler(cubic, 0.0 / 0.0, 1, false, dst, 0)
  assert_eq(dst[0], 1.0)
  evaluate_property_sampler(sampler, 0.0 / 0.0, 1, false, None, dst, 0)
  assert_eq(dst[0], 1.0)
}

///|
fn review_scalar_property_clip(
  name : String,
  value : Double,
  stride : Int32,
) -> PropertyAnimationClip raise MoonbabyError {
  let key_value = if stride == 1 {
    AnimationKeyframeValue::Scalar(value)
  } else {
    AnimationKeyframeValue::Tuple(FixedArray::make(stride, value))
  }
  create_property_animation_clip(name, [
    PropertyAnimationTrackOptions::{
      path: "value",
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: key_value, },
        AnimationKeyframe::{ time: Some(1.0), frame: None, value: key_value, },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
}

///|
fn review_value_target(state : Ref[Double]) -> PropertyAnimationTarget {
  PropertyAnimationTarget::from_resolver((_path, _stride) => {
    PropertyAnimationBinding::new(Some("value"), fn() { 4242 }, "value", fn(
      values,
      offset,
    ) {
      state.val = values[offset]
    })
  })
}

///|
test "review: property play range keeps its own clock and completes" {
  let node = create_transform_node("range")
  let nr : &SceneNode = node
  let clip = try! create_property_animation_clip("range", [
    PropertyAnimationTrackOptions::{
      path: "position.x",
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
  let group = try! create_property_animation_group(
    manager,
    create_node_property_animation_target(nr),
    clip,
    options=CreatePropertyAnimationGroupOptions::{
      loop_: Some(false),
      speed_ratio: None,
      from_frame: None,
      to_frame: None,
      from_time: Some(2.0),
      to_time: Some(3.0),
    },
  )
  try! update_animation_manager(manager, 500.0)
  assert_eq(group.current_time, 2.5)
  assert_true(group.is_playing)
  try! update_animation_manager(manager, 1000.0)
  assert_eq(group.current_time, 3.0)
  assert_false(group.is_playing)
  assert_true(group.stopped)
}

///|
test "review: property mixer zero/direct/contested and incompatible shapes" {
  let state = Ref::{ val: 7.0, }
  let target = review_value_target(state)
  let manager = create_animation_manager()
  enable_property_animation_blending(manager)
  let zero = try! create_property_animation_group(
    manager,
    target,
    try! review_scalar_property_clip("zero", 0.0, 1),
  )
  try! set_animation_weight(zero, 0.0)
  try! update_animation_manager(manager, 0.0)
  assert_eq(state.val, 7.0)
  clear_animation_manager(manager)

  let a = try! create_property_animation_group(
    manager,
    target,
    try! review_scalar_property_clip("a", 2.0, 1),
  )
  let b = try! create_property_animation_group(
    manager,
    target,
    try! review_scalar_property_clip("b", 3.0, 1),
  )
  try! update_animation_manager(manager, 0.0)
  assert_eq(state.val, 3.0) // uncontested tracks use direct last-writer semantics
  try! set_animation_weight(a, 0.25)
  try! set_animation_weight(b, 0.75)
  try! update_animation_manager(manager, 0.0)
  assert_eq(state.val, 2.75)
  clear_animation_manager(manager)

  let s1 = try! create_property_animation_group(
    manager,
    target,
    try! review_scalar_property_clip("s1", 1.0, 1),
  )
  let s2 = try! create_property_animation_group(
    manager,
    target,
    try! review_scalar_property_clip("s2", 2.0, 2),
  )
  try! set_animation_weight(s1, 0.5)
  try! set_animation_weight(s2, 0.5)
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      update_animation_manager(manager, 0.0)
    }),
  )
}

///|
test "review: property blending still advances manager-owned glTF groups" {
  let node = create_transform_node("mixed")
  let nr : &SceneNode = node
  let manager = create_animation_manager()
  let gltf = create_animation_groups(GltfAnimationData::{
      clips: [
        review_clip([
          AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
        ]),
      ],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(nr))],
      excluded_node_indices: [],
      node_names: [Some("mixed")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  try! add_animation_group(manager, gltf)
  enable_property_animation_blending(manager)
  try! update_animation_manager(manager, 500.0)
  assert_eq(gltf.current_time, 0.5)
}

///|
test "review: weighted writeback touches only unmasked animated channels" {
  let node = create_transform_node("channels")
  node.rotation_quaternion().set(0.1, 0.2, 0.3, 0.9)
  node.scaling().set(4.0, 5.0, 6.0)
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
      node_names: [Some("channels")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  group.weight = 0.5
  let ctrl = match group.driver {
    GltfDriver(c) => c
    _ => abort("expected gltf driver")
  }
  let targets : Array[GltfBlendTarget] = []
  let idx = gltf_blend_get_target(targets, ctrl)
  gltf_blend_accumulate_group(group, ctrl, targets[idx], 0.0)
  gltf_blend_upload_target(create_animation_manager(), targets[idx])
  assert_eq(targets[idx].trs[0], 0.5)
  assert_eq(targets[idx].trs[3], 0.0)
  // SceneNode TRS is not written by upstream weighted uploadTarget.
  assert_eq(node.position().x(), 0.0)
  assert_eq(node.rotation_quaternion().x(), 0.1)
  assert_eq(node.rotation_quaternion().y(), 0.2)
  assert_eq(node.scaling().x(), 4.0)
  assert_eq(node.scaling().y(), 5.0)
  assert_eq(node.scaling().z(), 6.0)
}

///|
test "review: frame interpolation reentrant cancel settles once and compacts" {
  let engine = s8_engine()
  let scene = create_scene_context(engine.surfaces[0])
  let cancel_ref : Ref[(() -> Unit)?] = { val: None, }
  let errors = Ref::{ val: 0, }
  let done = Ref::{ val: 0, }
  let cancel = run_frame_interpolation(
    scene,
    _dt => {
      cancel_ref.val.unwrap()()
      false
    },
    on_done=fn() { done.val += 1 },
    on_error=fn(_err) { errors.val += 1 },
  )
  cancel_ref.val = Some(cancel)
  scene.update(16.0)
  assert_eq(errors.val, 1)
  assert_eq(done.val, 0)
  scene.update(16.0)
  assert_eq(errors.val, 1)

  let long_calls = Ref::{ val: 0, }
  let natural = run_frame_interpolation(
    scene,
    _dt => false,
    on_done=fn() { done.val += 1 },
    on_error=fn(_err) { errors.val += 1 },
  )
  let _ = natural
  scene.before_render.push(fn(_delta) { long_calls.val += 1 })
  scene.update(16.0)
  assert_eq(done.val, 1)
  assert_eq(long_calls.val, 1)
  assert_eq(scene.before_render.length(), 1)
}

///|
test "review: morph setters invalidate shadows only on actual changes" {
  let engine = s8_engine()
  let mesh = create_box(engine)
  let morph = create_morph_targets(
    engine,
    [MorphTargetGeometry::{ positions: [1.0, 0.0, 0.0], normals: None, }],
    1,
    Some([0.0]),
  )
  adopt_mesh_morph_targets(mesh, morph)
  let v0 = shadow_caster_version_with_deform([mesh], true, false)
  try! set_morph_target_weight(engine, morph, 0, 0.5)
  let v1 = shadow_caster_version_with_deform([mesh], true, false)
  assert_true(v1 > v0)
  try! set_morph_target_weight(engine, morph, 0, 0.5)
  assert_eq(shadow_caster_version_with_deform([mesh], true, false), v1)
  try! set_morph_target_weights(engine, morph, [0.75])
  assert_true(shadow_caster_version_with_deform([mesh], true, false) > v1)
  release_morph_targets(morph)
  dispose_mesh_gpu(mesh)
  flush_gpu_retirements(engine)
}

///|
test "review: unchanged controller pose does not dirty skeleton shadow versions" {
  let engine = s8_engine()
  let skeleton = review_skeleton(engine)
  let mesh = create_box(engine)
  adopt_mesh_skeleton(mesh, skeleton)
  let binding = SkeletonBinding::with_runtime(
    [0],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
    skeleton,
    mesh~,
  )
  let ctrl = create_animation_controller(
    review_clip([
      AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
    ]),
    [NodeRest::identity()],
    [binding],
    [],
  )
  ctrl.tick(0.0)
  let mesh_v = mesh.deformation_version()
  let skeleton_v = skeleton.deformation_version()
  ctrl.tick(0.0)
  assert_eq(mesh.deformation_version(), mesh_v)
  assert_eq(skeleton.deformation_version(), skeleton_v)
  dispose_mesh_gpu(mesh)
  flush_gpu_retirements(engine)
}

///|
test "review: skeleton bone views follow effective opt-in and morph weights length mismatch" {
  let engine = s8_engine()
  let skeleton = review_skeleton(engine)
  assert_true(
    skeleton_bone_view_if_enabled(skeleton, @material.MSH_HAS_SKELETON, true)
    is Some(_),
  )
  assert_true(
    skeleton_bone_view_if_enabled(skeleton, @material.MSH_HAS_SKELETON, false)
    is None,
  )
  assert_true(skeleton_bone_view_if_enabled(skeleton, 0, true) is None)
  assert_false(morph_weights_equal([1.0], [1.0, 2.0]))
  release_skeleton_data(skeleton)
  flush_gpu_retirements(engine)
}

///|
test "review: controller handles missing skeleton metadata and deduplicates uploads" {
  let engine = s8_engine()
  let shared = review_skeleton(engine)
  let no_runtime = SkeletonBinding::new(
    [0],
    review_identity_bone(),
    @math.create_identity_mat4(),
    1,
  )
  let short = SkeletonBinding::with_runtime(
    [0, 99],
    FixedArray::make(0, 0.0),
    @math.create_identity_mat4(),
    3,
    shared,
  )
  let moved = SkeletonBinding::with_runtime(
    [0],
    FixedArray::make(0, 0.0),
    review_moved_matrix(),
    3,
    shared,
  )
  let ctrl = create_animation_controller(
    review_clip([
      AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
    ]),
    [NodeRest::identity()],
    [no_runtime, short, moved],
    [],
  )
  ctrl.tick(0.0)
  assert_true(shared.deformation_version() > 1)
  // A changed morph binding with no mesh also exercises the optional owner path.
  let morph = create_morph_targets(
    engine,
    [MorphTargetGeometry::{ positions: [0.0, 0.0, 0.0], normals: None, }],
    1,
    Some([0.0]),
  )
  let mb = MorphBinding::with_runtime(0, 1, morph)
  let weight_clip = AnimationClip::{
    name: "weights",
    channels: [
      AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Weights, },
    ],
    samplers: [AnimationSampler::new([0.0, 1.0], [0.0, 1.0], Linear)],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let morph_ctrl = create_animation_controller(
    weight_clip,
    [NodeRest::identity()],
    [],
    [mb],
  )
  morph_ctrl.tick(500.0)
  release_skeleton_data(shared)
  release_morph_targets(morph)
  flush_gpu_retirements(engine)
}

///|
test "review: weighted matrix without channels copies rest and skeleton fallbacks execute" {
  let engine = s8_engine()
  let matrix = FixedArray::from_array([
    2.0, 0.0, 0.0, 0.0, 0.0, 3.0, 0.0, 0.0, 0.0, 0.0, 4.0, 0.0, 1.0, 2.0, 3.0, 1.0,
  ])
  let rest = NodeRest::{
    parent_idx: -1,
    matrix: Some(matrix),
    tx: 1.0,
    ty: 2.0,
    tz: 3.0,
    rx: 0.0,
    ry: 0.0,
    rz: 0.0,
    rw: 1.0,
    sx: 2.0,
    sy: 3.0,
    sz: 4.0,
  }
  let empty_clip = AnimationClip::{
    name: "empty",
    channels: [],
    samplers: [],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let ctrl = create_animation_controller(empty_clip, [rest], [], [])
  let targets : Array[GltfBlendTarget] = []
  let idx = gltf_blend_get_target(targets, ctrl)
  targets[idx].active = true
  gltf_blend_upload_target(create_animation_manager(), targets[idx])
  assert_eq(targets[idx].local_matrices[0], 2.0)
  assert_eq(targets[idx].local_matrices[12], 1.0)

  let shared = review_skeleton(engine)
  let sb1 = SkeletonBinding::with_runtime(
    [0, 99],
    FixedArray::make(0, 0.0),
    @math.create_identity_mat4(),
    2,
    shared,
  )
  let sb2 = SkeletonBinding::with_runtime(
    [0],
    FixedArray::make(0, 0.0),
    review_moved_matrix(),
    2,
    shared,
  )
  let group = create_animation_groups(GltfAnimationData::{
      clips: [
        review_clip([
          AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
        ]),
      ],
      nodes: [rest],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("matrix")],
      skeletons: [
        sb1,
        sb2,
        SkeletonBinding::new(
          [0],
          review_identity_bone(),
          @math.create_identity_mat4(),
          1,
        ),
      ],
      morph_bindings: [],
    })[0]
  group.weight = 0.5
  let active_ctrl = match group.driver {
    GltfDriver(c) => c
    _ => abort("expected gltf driver")
  }
  let list : Array[GltfBlendTarget] = []
  let ti = gltf_blend_get_target(list, active_ctrl)
  gltf_blend_accumulate_group(group, active_ctrl, list[ti], 0.0)
  gltf_blend_upload_target(create_animation_manager(), list[ti])
  release_skeleton_data(shared)
  flush_gpu_retirements(engine)
}

///|
test "review: shadow version tolerates meshes without morph or skeleton" {
  let engine = s8_engine()
  let plain = create_box(engine)
  let _ = shadow_caster_version_with_deform([plain], true, true)
  dispose_mesh_gpu(plain)
  flush_gpu_retirements(engine)
}

///|
fn review_moved_matrix() -> @math.Mat4 {
  let m = @math.create_identity_mat4()
  m[12] = 2.0
  m
}

///|
fn review_path_clip(
  name : String,
  path : String,
  value : Double,
  stride : Int32,
  quaternion : Bool,
) -> PropertyAnimationClip raise MoonbabyError {
  let key_value = if stride == 1 {
    AnimationKeyframeValue::Scalar(value)
  } else if quaternion && stride == 4 {
    AnimationKeyframeValue::Tuple([0.0, 0.0, 0.0, value])
  } else {
    AnimationKeyframeValue::Tuple(FixedArray::make(stride, value))
  }
  create_property_animation_clip(name, [
    PropertyAnimationTrackOptions::{
      path,
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: key_value, },
        AnimationKeyframe::{ time: Some(1.0), frame: None, value: key_value, },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: Some(quaternion),
      easing: None,
    },
  ])
}

///|
fn review_path_target(
  state_q : Ref[Double],
  state_direct : Ref[Double],
  after : () -> Unit,
) -> PropertyAnimationTarget {
  PropertyAnimationTarget::from_resolver((path, _stride) => {
    PropertyAnimationBinding::new(
      Some(path),
      fn() { 4242 },
      path,
      fn(values, offset) {
        if path == "direct" || path == "other" {
          state_direct.val = values[offset]
        } else {
          state_q.val = values[offset]
        }
      },
      after_write=after,
    )
  })
}

///|
test "review: advanced property mixer branches" {
  let state_q = Ref::{ val: 0.0, }
  let state_direct = Ref::{ val: 0.0, }
  let after_count = Ref::{ val: 0, }
  let after = fn() { after_count.val += 1 }
  let target = review_path_target(state_q, state_direct, after)
  let manager = create_animation_manager()
  enable_property_animation_blending(manager)
  // One non-unit group contests qa; a unit group with qa+direct takes the mixed
  // path and writes the uncontested direct track directly.
  let qa = try! create_property_animation_group(
    manager,
    target,
    try! review_path_clip("qa0", "qa", 2.0, 1, false),
  )
  try! set_animation_weight(qa, 0.5)
  let multi = try! create_property_animation_clip("multi", [
    PropertyAnimationTrackOptions::{
      path: "qa",
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: Scalar(4.0), },
        AnimationKeyframe::{ time: Some(1.0), frame: None, value: Scalar(4.0), },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: Some(false),
      easing: None,
    },
    PropertyAnimationTrackOptions::{
      path: "direct",
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: Scalar(8.0), },
        AnimationKeyframe::{ time: Some(1.0), frame: None, value: Scalar(8.0), },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: Some(false),
      easing: None,
    },
  ])
  let unit = try! create_property_animation_group(manager, target, multi)
  try! update_animation_manager(manager, 0.0)
  assert_eq(state_q.val, 5.0)
  assert_eq(state_direct.val, 8.0)
  assert_eq(after_count.val, 1)

  // Quaternion sign alignment and the non-4-component dot fallback.
  let qpos = try! create_property_animation_group(
    manager,
    target,
    try! review_path_clip("qpos", "quat", 1.0, 4, true),
  )
  let qneg = try! create_property_animation_group(
    manager,
    target,
    try! review_path_clip("qneg", "quat", -1.0, 4, true),
  )
  try! set_animation_weight(qpos, 0.5)
  try! set_animation_weight(qneg, 0.5)
  let q2a = try! create_property_animation_group(
    manager,
    target,
    try! review_path_clip("q2a", "quat2", 1.0, 2, true),
  )
  let q2b = try! create_property_animation_group(
    manager,
    target,
    try! review_path_clip("q2b", "quat2", 2.0, 2, true),
  )
  try! set_animation_weight(q2a, 0.25)
  try! set_animation_weight(q2b, 0.75)
  try! update_animation_manager(manager, 0.0)
  // Upstream getTrackBucket overwrites quaternion flag without throwing, and
  // throws upstream code 43 only when bucket arity differs on the same bucket.
  let qflag_mismatch = try! create_property_animation_group(
    manager,
    target,
    try! review_path_clip("mix", "quat", 0.0, 4, false),
  )
  try! set_animation_weight(qflag_mismatch, 0.5)
  update_animation_manager(manager, 0.0)
  stop_animation(qflag_mismatch)
  let stride_mismatch = try! create_property_animation_group(
    manager,
    target,
    try! review_path_clip("mixs", "quat", 0.0, 2, false),
  )
  try! set_animation_weight(stride_mismatch, 0.5)
  let err43 = try {
    update_animation_manager(manager, 0.0)
    0
  } catch {
    MoonbabyError::LiteError(code, _) => code
    _ => -1
  }
  assert_eq(err43, 43)
  stop_animation(stride_mismatch)
  stop_animation(qa)
  stop_animation(qpos)
  stop_animation(qneg)
  stop_animation(q2b)
  // A masked unit-group track is skipped; another unit track with no contested
  // bucket takes the direct tick path. EmptyDriver is harmless as well.
  unit.mask = Some(create_animation_group_mask(names=["qa"], mode=Include))
  let other = try! create_property_animation_group(
    manager,
    target,
    try! review_path_clip("other", "other", 9.0, 1, false),
  )
  let _ = other
  manager.animation_groups.push(cvg_empty_group())
  try! update_animation_manager(manager, 0.0)
  assert_eq(state_direct.val, 9.0)

  // Property tracks have no _targetName: mask lookup uses "" per upstream.
  let mask_group = cvg_property_group(PropertyDriver([], 0.0, 1.0, 1.0), [
    { target: None, target_name: None, node_index: None, path: "x", },
  ])
  mask_group.mask = Some(create_animation_group_mask(names=["x"], mode=Include))
  assert_true(property_track_masked_out(mask_group, 0))
  assert_true(property_track_masked_out(mask_group, 4))
  mask_group.mask = Some(create_animation_group_mask(names=[""], mode=Include))
  assert_false(property_track_masked_out(mask_group, 0))
  mask_group.mask.unwrap().disabled = true
  assert_false(property_track_masked_out(mask_group, 0))
  mask_group.mask = None
  assert_false(property_track_masked_out(mask_group, 0))
}

///|
test "review: gltf driver runs inside an active property category handler" {
  let node = create_transform_node("gltf-category")
  let nr : &SceneNode = node
  let manager = create_animation_manager()
  let gltf = create_animation_groups(GltfAnimationData::{
      clips: [
        review_clip([
          AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
        ]),
      ],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(nr))],
      excluded_node_indices: [],
      node_names: [Some("gltf-category")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  gltf.weight = 0.5
  try! add_animation_group(manager, gltf)
  let state = Ref::{ val: 0.0, }
  let property = try! create_property_animation_group(
    manager,
    review_value_target(state),
    try! review_scalar_property_clip("contest", 2.0, 1),
  )
  try! set_animation_weight(property, 0.5)
  enable_property_animation_blending(manager)
  try! update_animation_manager(manager, 500.0)
  assert_eq(gltf.current_time, 0.5)
}

///|
test "review: weighted glTF blending enforces upstream manager.engine precondition 41/42" {
  let node = create_transform_node("weighted-no-engine")
  let nr : &SceneNode = node
  let mk_group = fn() -> AnimationGroup {
    create_animation_groups(GltfAnimationData::{
      clips: [
        review_clip([
          AnimationChannel::{ sampler_idx: 0, node_idx: 0, path: Translation, },
        ]),
      ],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(nr))],
      excluded_node_indices: [],
      node_names: [Some("weighted-no-engine")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  }
  let m1 = create_animation_manager()
  enable_animation_blending(m1)
  let g1 = mk_group()
  g1.weight = 0.5
  try! add_animation_group(m1, g1)
  let c1 = try {
    update_animation_manager(m1, 16.0)
    0
  } catch {
    MoonbabyError::LiteError(code, _) => code
    _ => -1
  }
  assert_eq(c1, 41)
  // Pure additive group reaches uploadTarget (error 42) instead of accumulate (41).
  let m2 = create_animation_manager()
  let g2 = mk_group()
  try! add_animation_group(m2, g2)
  try! set_animation_additive(g2, options=AnimationAdditiveOptions::{
    reference_time: Some(0.0),
    reference_frame: None,
  })
  enable_animation_blending(m2)
  let c2 = try {
    update_animation_manager(m2, 16.0)
    0
  } catch {
    MoonbabyError::LiteError(code, _) => code
    _ => -1
  }
  assert_eq(c2, 42)
}
