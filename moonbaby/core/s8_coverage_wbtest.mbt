// S8 branch-coverage tests for animation numerics, groups, properties,
// managers, controllers and deformation edges.

///|
fn cvg_empty_group() -> AnimationGroup {
  {
    name: "empty",
    duration: 1.0,
    frame_rate: 60.0,
    is_playing: false,
    current_time: 0.0,
    targeted_animations: [],
    metadata: None,
    speed_ratio: 1.0,
    loop_animation: true,
    weight: 1.0,
    mask: None,
    stopped: false,
    start_time: 0.0,
    driver: EmptyDriver,
    manager_id: None,
    owner_manager: None,
    owner_task: None,
    order: 0,
    has_order: false,
    additive_reference_time: None,
  }
}

///|
fn cvg_scalar_binding() -> PropertyAnimationBinding {
  PropertyAnimationBinding::new(Some("cvg"), fn() { 77 }, "value", fn(
    _values,
    _offset,
  ) {

  })
}

///|
fn cvg_track(sampler : AnimationSampler) -> PropertyRuntimeTrack {
  {
    sampler_cell: Ref::{ val: sampler, },
    stride: 1,
    quaternion: false,
    easing: None,
    binding: cvg_scalar_binding(),
  }
}

///|
fn cvg_property_group(
  driver : AnimationGroupDriver,
  targeted : Array[TargetedAnimation],
) -> AnimationGroup {
  {
    name: "cvg",
    duration: 2.0,
    frame_rate: 60.0,
    is_playing: false,
    current_time: 0.0,
    targeted_animations: targeted,
    metadata: None,
    speed_ratio: 1.0,
    loop_animation: true,
    weight: 1.0,
    mask: None,
    stopped: false,
    start_time: 0.0,
    driver,
    manager_id: None,
    owner_manager: None,
    owner_task: None,
    order: 0,
    has_order: false,
    additive_reference_time: None,
  }
}

///|
fn cvg_targeted(path : String) -> TargetedAnimation {
  { target: None, target_name: Some("cvg"), node_index: Some(0), path, }
}

///|
test "coverage: numeric codes, mask names and fade from" {
  assert_eq(animation_interp_code(Linear), 0)
  assert_eq(animation_interp_code(Step), 1)
  assert_eq(animation_interp_code(CubicSpline), 2)
  assert_eq(animation_path_code(Translation), 0)
  assert_eq(animation_path_code(Rotation), 1)
  assert_eq(animation_path_code(Scale), 2)
  assert_eq(animation_path_code(Weights), 3)
  let mask = create_animation_group_mask(names=["a", "b"], mode=Exclude)
  assert_eq(mask.names()[1], "b")
  let manager = create_animation_manager()
  let node = create_transform_node("fade")
  let target = create_node_property_animation_target(node)
  let clip = try! create_property_animation_clip("f", [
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
  let group = try! create_property_animation_group(manager, target, clip)
  try! fade_animation_weight(manager, group, FadeAnimationWeightOptions::{
    to: 1.0,
    from: Some(0.2),
    duration_ms: 100.0,
  })
  try! update_animation_manager(manager, 50.0)
  assert_true((group.weight - 0.6).abs() < 1.0e-6)
  try! fade_animation_weight(manager, group, FadeAnimationWeightOptions::{
    to: 0.0,
    from: None,
    duration_ms: 50.0,
  })
  enable_standard_skeleton()
}

///|
test "coverage: quaternion slerp branches and sampler edge cases" {
  let out = FixedArray::make(4, 0.0)
  // dot < 0 takes shortest path by negating the second quaternion.
  animation_quat_slerp(out, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, -1.0, 0.5)
  assert_true((out[3] - 1.0).abs() < 1.0e-6)
  // dot > 0.9995 uses the linear branch.
  animation_quat_slerp(out, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.25)
  assert_true((out[3] - 1.0).abs() < 1.0e-6)
  // General spherical branch.
  animation_quat_slerp(out, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.5)
  assert_true(out[0] > 0.5)

  let dst = FixedArray::make(4, 0.0)
  evaluate_sampler(AnimationSampler::new([], [], Linear), 0.5, 1, false, dst, 0)
  // Cubic spline with t at the right key uses f=1.
  let cubic = AnimationSampler::new(
    [0.0, 1.0],
    [
      0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0,
      0.0, 0.0, 0.0,
    ],
    CubicSpline,
  )
  evaluate_sampler(cubic, 1.0, 3, false, dst, 0)
  assert_eq(dst[0], 1.0)
}

///|
test "coverage: curve errors and malformed samplers" {
  let ok_sampler = AnimationSampler::new([0.0, 1.0], [0.0, 1.0], Linear)
  let ok_group = cvg_property_group(
    PropertyDriver([cvg_track(ok_sampler)], 0.0, 1.0, 1.0),
    [cvg_targeted("value")],
  )
  // Step interpolation name and gltf sharing.
  let gltf_clip = AnimationClip::{
    name: "step",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 0,
        path: AnimationPath::Translation,
      },
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 0,
        path: AnimationPath::Scale,
      },
    ],
    samplers: [
      AnimationSampler::new([0.0, 1.0], [0.0, 0.0, 0.0, 1.0, 1.0, 1.0], Step),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let gltf_group = create_animation_groups(GltfAnimationData::{
      clips: [gltf_clip],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(create_transform_node("n")))],
      excluded_node_indices: [],
      node_names: [Some("n")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  let tracks = try! get_animation_group_tracks(gltf_group)
  assert_eq(tracks[0].interpolation, "step")
  assert_true(tracks[0].shared_sampler)
  // Track errors on property and gltf groups.
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = evaluate_animation_track(ok_group, -1, 0.0)
    }),
  )
  let short_prop = cvg_property_group(PropertyDriver([], 0.0, 1.0, 1.0), [
    cvg_targeted("value"),
  ])
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = get_animation_group_tracks(short_prop)
    }),
  )
  let short_gltf = cvg_property_group(
    GltfDriver(
      create_animation_controller(
        AnimationClip::{
          name: "c",
          channels: [],
          samplers: [],
          duration: 1.0,
          start_time: None,
          frame_rate: None,
          metadata: None,
        },
        [NodeRest::identity()],
        [],
        [],
        node_targets=[
          Some(AnimationNodeTarget::new(create_transform_node("n"))),
        ],
        excluded_node_indices=[],
        node_names=[Some("n")],
      ),
    ),
    [cvg_targeted("translation"), cvg_targeted("scale")],
  )
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = get_animation_group_tracks(short_gltf)
    }),
  )
  let bad_channel_group = cvg_property_group(
    GltfDriver(
      create_animation_controller(
        AnimationClip::{
          name: "bad",
          channels: [
            AnimationChannel::{
              sampler_idx: 3,
              node_idx: 0,
              path: AnimationPath::Translation,
            },
          ],
          samplers: [ok_sampler],
          duration: 1.0,
          start_time: None,
          frame_rate: None,
          metadata: None,
        },
        [NodeRest::identity()],
        [],
        [],
        node_targets=[
          Some(AnimationNodeTarget::new(create_transform_node("n"))),
        ],
        excluded_node_indices=[],
        node_names=[Some("n")],
      ),
    ),
    [cvg_targeted("translation")],
  )
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = get_animation_group_tracks(bad_channel_group)
    }),
  )
  // Malformed samplers: empty input, non-divisible output, zero components.
  let empty_input = cvg_property_group(
    PropertyDriver(
      [cvg_track(AnimationSampler::new([], [], Linear))],
      0.0,
      1.0,
      1.0,
    ),
    [cvg_targeted("value")],
  )
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = get_animation_group_tracks(empty_input)
    }),
  )
  let nondiv = cvg_property_group(
    PropertyDriver(
      [cvg_track(AnimationSampler::new([0.0, 1.0], [0.0, 1.0, 2.0], Linear))],
      0.0,
      1.0,
      1.0,
    ),
    [cvg_targeted("value")],
  )
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = get_animation_group_tracks(nondiv)
    }),
  )
  let zero_comp = cvg_property_group(
    PropertyDriver(
      [cvg_track(AnimationSampler::new([0.0], [], Linear))],
      0.0,
      1.0,
      1.0,
    ),
    [cvg_targeted("value")],
  )
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = get_animation_group_tracks(zero_comp)
    }),
  )
  // Invalid key values and times.
  let bad_key_cases : Array[Array[AnimationCurveKey]] = [
    [
      AnimationCurveKey::{
        time: 0.0,
        value: [1.0e40],
        in_tangent: None,
        out_tangent: None,
      },
    ],
    [
      AnimationCurveKey::{
        time: 0.0,
        value: [1.0],
        in_tangent: None,
        out_tangent: Some([0.0]),
      },
    ],
    [
      AnimationCurveKey::{
        time: 0.0,
        value: [1.0],
        in_tangent: None,
        out_tangent: None,
      },
      AnimationCurveKey::{
        time: 0.0,
        value: [1.0],
        in_tangent: None,
        out_tangent: None,
      },
    ],
  ]
  for keys in bad_key_cases {
    assert_true(
      s8_raises_animation(fn() raise MoonbabyError {
        set_animation_track_keys(ok_group, 0, keys)
      }),
    )
  }
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      set_animation_track_keys(ok_group, 0, [])
    }),
  )
  // Cubic key with missing in tangent exercises the None branch.
  let cubic_clip = AnimationClip::{
    name: "cubic",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 0,
        path: AnimationPath::Translation,
      },
    ],
    samplers: [
      AnimationSampler::new(
        [0.0, 1.0],
        [
          0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0,
          0.0, 0.0, 0.0,
        ],
        CubicSpline,
      ),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let cubic_group = create_animation_groups(GltfAnimationData::{
      clips: [cubic_clip],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(create_transform_node("n")))],
      excluded_node_indices: [],
      node_names: [Some("n")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      set_animation_track_keys(cubic_group, 0, [
        AnimationCurveKey::{
          time: 0.0,
          value: [0.0, 0.0, 0.0],
          in_tangent: None,
          out_tangent: Some([0.0, 0.0, 0.0]),
        },
        AnimationCurveKey::{
          time: 1.0,
          value: [1.0, 0.0, 0.0],
          in_tangent: Some([0.0, 0.0, 0.0]),
          out_tangent: Some([0.0, 0.0, 0.0]),
        },
      ])
    }),
  )
}

///|
test "coverage: group empty driver, attach/detach, negative node indices" {
  animation_tick_core(cvg_empty_group(), 10.0)
  go_to_frame(cvg_empty_group(), 3.0)
  let fake_empty = cvg_empty_group()
  fake_empty.targeted_animations.push(cvg_targeted("x"))
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = evaluate_animation_track(fake_empty, 0, 0.0)
    }),
  )
  let managed = cvg_empty_group()
  managed.manager_id = Some(1)
  animation_scene_tick(managed, 10.0)
  let engine = s8_engine()
  let scene = create_scene_context(engine.surfaces[0])
  let group = cvg_empty_group()
  animation_attach_scene_group(scene, group)
  animation_attach_scene_group(scene, group)
  assert_eq(scene.animation_groups.length(), 1)
  animation_detach_scene_group(scene, group)
  assert_eq(scene.animation_groups.length(), 0)
  animation_detach_scene_group(scene, group)
  // Channels with negative/out-of-range node references.
  let clip = AnimationClip::{
    name: "idx",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: -1,
        path: AnimationPath::Translation,
      },
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 4,
        path: AnimationPath::Translation,
      },
    ],
    samplers: [
      AnimationSampler::new([0.0, 1.0], [0.0, 0.0, 0.0, 1.0, 1.0, 1.0], Linear),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let groups = create_animation_groups(GltfAnimationData::{
    clips: [clip],
    nodes: [NodeRest::identity()],
    node_targets: [Some(AnimationNodeTarget::new(create_transform_node("n")))],
    excluded_node_indices: [],
    node_names: [Some("n")],
    skeletons: [],
    morph_bindings: [],
  })
  assert_true(groups[0].targeted_animations[0].node_index is None)
  assert_true(groups[0].targeted_animations[0].target_name is None)
  assert_true(groups[0].targeted_animations[1].target_name is None)
}

///|
test "coverage: property clip options and apply/advance branches" {
  let clip = try! create_property_animation_clip(
    "opts",
    [
      PropertyAnimationTrackOptions::{
        path: "value",
        keys: [
          AnimationKeyframe::{
            time: Some(0.0),
            frame: None,
            value: Scalar(0.0),
          },
          AnimationKeyframe::{
            time: Some(2.0),
            frame: None,
            value: Scalar(2.0),
          },
        ],
        frame_rate: Some(30.0),
        interpolation: None,
        quaternion: None,
        easing: None,
      },
    ],
    options=PropertyAnimationClipOptions::{ frame_rate: None, },
  )
  assert_eq(clip.frame_rate, 30.0)
  // after_write Some on the non-blended apply path.
  let after = Ref::{ val: 0, }
  let target = PropertyAnimationTarget::from_resolver(fn(
    path,
    stride,
  ) raise MoonbabyError {
    animation_expect_stride(path, stride, 1)
    PropertyAnimationBinding::new(
      Some("aw"),
      fn() { 99 },
      "value",
      fn(_values, _offset) {  },
      after_write=fn() { after.val += 1 },
    )
  })
  let manager = create_animation_manager()
  let g = try! create_property_animation_group(manager, target, clip)
  animation_apply_property_group(g, 0.0)
  assert_eq(after.val, 1)
  // Gltf and empty driver branches for apply/advance/tick.
  let gltf = create_animation_groups(GltfAnimationData::{
      clips: [
        AnimationClip::{
          name: "e",
          channels: [
            AnimationChannel::{
              sampler_idx: 0,
              node_idx: 0,
              path: AnimationPath::Translation,
            },
          ],
          samplers: [
            AnimationSampler::new(
              [0.0, 1.0],
              [0.0, 0.0, 0.0, 1.0, 1.0, 1.0],
              Linear,
            ),
          ],
          duration: 1.0,
          start_time: None,
          frame_rate: None,
          metadata: None,
        },
      ],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(create_transform_node("n")))],
      excluded_node_indices: [],
      node_names: [Some("n")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  animation_apply_property_group(gltf, 0.0)
  assert_false(animation_advance_property_group(gltf, 16.0))
  animation_apply_property_group(cvg_empty_group(), 0.0)
  assert_false(animation_advance_property_group(cvg_empty_group(), 16.0))
  // Constructed zero-range and looping negative-speed groups.
  let zero_range = cvg_property_group(
    PropertyDriver(
      [cvg_track(AnimationSampler::new([0.0, 1.0], [0.0, 1.0], Linear))],
      1.0,
      1.0,
      2.0,
    ),
    [cvg_targeted("value")],
  )
  zero_range.is_playing = true
  zero_range.current_time = 1.0
  assert_true(animation_advance_property_group(zero_range, 0.0))
  assert_true(animation_advance_property_group(zero_range, 100.0))
  let neg_loop = cvg_property_group(
    PropertyDriver(
      [cvg_track(AnimationSampler::new([0.0, 2.0], [0.0, 2.0], Linear))],
      1.0,
      2.0,
      2.0,
    ),
    [cvg_targeted("value")],
  )
  neg_loop.is_playing = true
  neg_loop.current_time = 1.0
  neg_loop.speed_ratio = -1.0
  assert_true(animation_advance_property_group(neg_loop, 500.0))
  assert_true(neg_loop.current_time > 1.0 && neg_loop.current_time < 2.0)
  // Zero clip frame rate falls back to 60 in group creation.
  let zero_rate_clip : PropertyAnimationClip = {
    name: "zero",
    tracks: clip.tracks,
    duration: 2.0,
    frame_rate: 0.0,
  }
  let zero_rate_group = try! create_property_animation_group(
    manager, target, zero_rate_clip,
  )
  assert_eq(zero_rate_group.frame_rate, 60.0)
}

///|
test "coverage: weighted property mixer optional targets, stride and drivers" {
  let manager = create_animation_manager()
  enable_property_animation_blending(manager)
  let make_track = fn(
    name : String,
    path : String,
    stride : Int32,
    quat : Bool,
    value : FixedArray[Double],
  ) {
    let sampler = AnimationSampler::new([0.0, 1.0], value, Linear)
    let track : PropertyRuntimeTrack = {
      sampler_cell: Ref::{ val: sampler, },
      stride,
      quaternion: quat,
      easing: None,
      binding: PropertyAnimationBinding::new(Some(name), fn() { 88 }, path, fn(
        _v,
        _o,
      ) {

      }),
    }
    track
  }
  let t1 = make_track("m", "p", 1, false, [1.0, 1.0])
  let t2 : PropertyRuntimeTrack = {
    sampler_cell: Ref::{
      val: AnimationSampler::new([0.0], [1.0, 0.0], Linear),
    },
    stride: 2,
    quaternion: true,
    easing: None,
    binding: PropertyAnimationBinding::new(Some("m"), fn() { 88 }, "q", fn(
      _v,
      _o,
    ) {

    }),
  }
  let t3 = make_track("m", "r", 4, true, [
    0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0,
  ])
  // First group: one track but two targets (second track lacks target).
  let g1 = cvg_property_group(PropertyDriver([t1, t2], 0.0, 1.0, 1.0), [
    cvg_targeted("p"),
  ])
  g1.is_playing = true
  g1.manager_id = Some(manager.id)
  manager.animation_groups.push(g1)
  // Second group: masked target with target_name None and quaternion stride 2.
  let g2 = cvg_property_group(PropertyDriver([t3], 0.0, 1.0, 1.0), [
    { target: None, target_name: None, node_index: Some(0), path: "r", },
  ])
  g2.is_playing = true
  g2.manager_id = Some(manager.id)
  g2.mask = Some(create_animation_group_mask(names=["x"], mode=Include))
  manager.animation_groups.push(g2)
  // Add gltf and empty groups so driver dispatch fallbacks execute too.
  let gltf = create_animation_groups(GltfAnimationData::{
      clips: [
        AnimationClip::{
          name: "e",
          channels: [],
          samplers: [],
          duration: 1.0,
          start_time: None,
          frame_rate: None,
          metadata: None,
        },
      ],
      nodes: [],
      node_targets: [],
      excluded_node_indices: [],
      node_names: [],
      skeletons: [],
      morph_bindings: [],
    })[0]
  let empty = cvg_empty_group()
  manager.animation_groups.push(gltf)
  manager.animation_groups.push(empty)
  try! update_animation_manager(manager, 100.0)
  // Quaternion stride-2 bucket hits the dot=1.0 fallback; second bucket has dot < 0.
  let g3 = cvg_property_group(PropertyDriver([t3], 0.0, 1.0, 1.0), [
    cvg_targeted("r"),
  ])
  g3.is_playing = true
  g3.manager_id = Some(manager.id)
  manager.animation_groups.push(g3)
  try! update_animation_manager(manager, 100.0)
}

///|
test "coverage: manager task/group ordering and dispose branches" {
  let manager = create_animation_manager()
  // Remove task whose owner isn't this manager directly.
  let task_none = create_animation_task(fn(_m, _d, _t) {  })
  manager.animations.push(task_none)
  animation_remove_task_at(manager, 0)
  // remove_animation_task fallback with owner manager but not in list.
  let task_owner = create_animation_task(fn(_m, _d, _t) {  })
  task_owner.owner = Some(manager)
  remove_animation_task(manager, task_owner)
  // pre_update hook.
  let pre_called = Ref::{ val: 0, }
  manager.pre_update = Some(fn(_m, _d) { pre_called.val += 1 })
  try! update_animation_manager(manager, 16.0)
  assert_eq(pre_called.val, 1)
  // Group ordering insertion and task reordering.
  let g1 = cvg_empty_group()
  let g2 = cvg_empty_group()
  let g3 = cvg_empty_group()
  try! add_animation_group(manager, g1)
  try! add_animation_group(manager, g2)
  g3.order = -1
  g3.has_order = true
  try! add_animation_group(manager, g3)
  // Insert before a group whose owner_task is None.
  let g4 = cvg_empty_group()
  let g5 = cvg_empty_group()
  try! add_animation_group(manager, g4)
  g5.order = g4.order - 1
  g5.has_order = true
  manager.animation_groups.push(cvg_empty_group()) // tail with no task
  try! add_animation_group(manager, g5)
  // group_dispose with mismatched manager id.
  let detached = cvg_empty_group()
  animation_group_dispose(manager, detached)
  // remove_animation_group fallback for group never attached.
  remove_animation_group(manager, cvg_empty_group())
  // Group with owner_task None but listed and manager id matching.
  let listed = cvg_empty_group()
  listed.manager_id = Some(manager.id)
  listed.owner_manager = Some(manager)
  manager.animation_groups.push(listed)
  remove_animation_group(manager, listed)
  assert_true(listed.manager_id is None)
  // Insert before a pre-existing group whose owner_task is None.
  let m2 = create_animation_manager()
  let untasked = cvg_empty_group()
  untasked.order = 10
  untasked.has_order = true
  m2.animation_groups.push(untasked)
  let inserted = cvg_empty_group()
  inserted.order = 5
  inserted.has_order = true
  try! add_animation_group(m2, inserted)
}

///|
fn cvg_rest_with_matrix() -> NodeRest {
  let m = FixedArray::make(16, 0.0)
  m[0] = 1.0
  m[5] = 1.0
  m[10] = 1.0
  m[15] = 1.0
  {
    parent_idx: -1,
    matrix: Some(m),
    tx: 0.0,
    ty: 0.0,
    tz: 0.0,
    rx: 0.0,
    ry: 0.0,
    rz: 0.0,
    rw: 1.0,
    sx: 1.0,
    sy: 1.0,
    sz: 1.0,
  }
}

///|
test "coverage: controller masks, missing targets, matrix nodes, skeletons, morph, evaluate" {
  let engine = s8_engine()
  let node = create_transform_node("ctl")
  let nr : &SceneNode = node
  let base_clip = AnimationClip::{
    name: "c",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 0,
        path: AnimationPath::Translation,
      },
      AnimationChannel::{
        sampler_idx: 1,
        node_idx: 0,
        path: AnimationPath::Rotation,
      },
      AnimationChannel::{
        sampler_idx: 2,
        node_idx: 0,
        path: AnimationPath::Scale,
      },
    ],
    samplers: [
      AnimationSampler::new([0.0, 1.0], [0.0, 0.0, 0.0, 1.0, 2.0, 3.0], Linear),
      AnimationSampler::new(
        [0.0, 1.0],
        [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
        Linear,
      ),
      AnimationSampler::new([0.0, 1.0], [1.0, 1.0, 1.0, 1.0, 1.0, 1.0], Linear),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  // Mask with node_names None covers the name-less mask sync branch.
  let mask_group = create_animation_groups(GltfAnimationData::{
      clips: [base_clip],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(nr))],
      excluded_node_indices: [],
      node_names: [None],
      skeletons: [],
      morph_bindings: [],
    })[0]
  mask_group.mask = Some(create_animation_group_mask(names=["x"], mode=Include))
  go_to_frame(mask_group, 0.0)
  // Missing targets for all three TRS paths.
  let none_targets = create_animation_groups(GltfAnimationData::{
      clips: [base_clip],
      nodes: [NodeRest::identity()],
      node_targets: [None],
      excluded_node_indices: [999],
      node_names: [Some("ctl")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  go_to_frame(none_targets, 0.0)
  // Negative node index channel skipped.
  let neg_clip = AnimationClip::{
    name: "neg",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: -1,
        path: AnimationPath::Translation,
      },
    ],
    samplers: [AnimationSampler::new([0.0, 1.0], [0.0, 0.0, 0.0], Linear)],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let neg_group = create_animation_groups(GltfAnimationData::{
      clips: [neg_clip],
      nodes: [NodeRest::identity()],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("ctl")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  go_to_frame(neg_group, 0.0)
  // Node with matrix and no TRS channel copies matrix local.
  let matrix_group = create_animation_groups(GltfAnimationData::{
      clips: [
        AnimationClip::{
          name: "mat",
          channels: [],
          samplers: [],
          duration: 1.0,
          start_time: None,
          frame_rate: None,
          metadata: None,
        },
      ],
      nodes: [cvg_rest_with_matrix()],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("ctl")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  go_to_frame(matrix_group, 0.0)
  // Non-looping clamp branch.
  let clamped = create_animation_groups(GltfAnimationData::{
      clips: [base_clip],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(nr))],
      excluded_node_indices: [],
      node_names: [Some("ctl")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  clamped.loop_animation = false
  go_to_frame(clamped, 1000.0)
  // evaluate() entrypoint.
  match clamped.driver {
    GltfDriver(ctrl) => ctrl.evaluate()
    _ => ()
  }
  // Skeleton binding fallbacks: short joint_nodes/IBM, identity fallback, duplicate runtime.
  let joints = FixedArray::make(4, 0)
  let weights = FixedArray::make(4, 1.0)
  let bone = FixedArray::make(16, 0.0)
  bone[0] = 1.0
  bone[5] = 1.0
  bone[10] = 1.0
  bone[15] = 1.0
  let skel = create_skeleton_data(engine, joints, weights, 1, bone, None, None)
  let identity = @math.create_identity_mat4()
  let binding1 = SkeletonBinding::with_runtime([], [], identity, 1, skel)
  let morph = create_morph_targets(
    engine,
    [MorphTargetGeometry::{ positions: [0.0, 0.0, 0.0], normals: None, }],
    1,
    Some([0.0]),
  )
  let mb : MorphBinding = {
    node_idx: 0,
    target_count: 1,
    runtime_morph: Some(morph),
    mesh: None,
  }
  let skeleton_clip = AnimationClip::{
    name: "skel",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 0,
        path: AnimationPath::Weights,
      },
    ],
    samplers: [AnimationSampler::new([0.0, 1.0], [0.0, 1.0], Linear)],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let skel_group = create_animation_groups(GltfAnimationData::{
      clips: [skeleton_clip],
      nodes: [NodeRest::identity()],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("s")],
      skeletons: [
        binding1,
        SkeletonBinding::with_runtime(
          [0],
          FixedArray::make(16, 0.0),
          identity,
          1,
          skel,
        ),
      ],
      morph_bindings: [mb],
    })[0]
  go_to_frame(skel_group, 0.0)
  release_morph_targets(morph)
}

///|
test "coverage: frame interpolation callbacks and builtin light colors/mix ids" {
  // Directly cover the retired no-op and finish(None) branch.
  animation_frame_retired(0.0)
  let engine = s8_engine()
  let scene = create_scene_context(engine.surfaces[0])
  let dummy_state : FrameInterpolationState = {
    scene,
    step: fn(_d) raise MoonbabyError {
      if _d < 0.0 {
        raise animation_error("x")
      }
      true
    },
    on_done: fn() {  },
    on_error: fn(_e) {  },
    settled: true,
    callback: None,
    cancel_error: animation_error("c"),
  }
  assert_false(animation_frame_finish(dummy_state))
  let none_state : FrameInterpolationState = {
    scene: create_scene_context(engine.surfaces[0]),
    step: fn(_d) raise MoonbabyError {
      if _d < 0.0 {
        raise animation_error("x")
      }
      true
    },
    on_done: fn() {  },
    on_error: fn(_e) {  },
    settled: false,
    callback: None,
    cancel_error: animation_error("c"),
  }
  assert_true(animation_frame_finish(none_state))
  // Driver invoked after settled returns at the guard.
  let done_count = Ref::{ val: 0, }
  let cancel = run_frame_interpolation(
    scene,
    fn(_d) raise MoonbabyError {
      if _d < 0.0 {
        raise animation_error("x")
      }
      false
    },
    on_done=fn() { done_count.val += 1 },
    on_error=fn(_e) {  },
  )
  assert_eq(done_count.val, 0)
  let driver = scene.before_render[scene.before_render.length() - 1]
  driver(16.0)
  assert_eq(done_count.val, 1)
  driver(16.0) // settled guard
  cancel()
  // Light color component suffixes x/y/z and all light types diffuse/specular getters.
  let lights : Array[Light] = [
    Light::Hemispheric(create_hemispheric_light()),
    Light::Directional(create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })),
    Light::Point(create_point_light({ x: 0.0, y: 0.0, z: 0.0, })),
    Light::Spot(
      create_spot_light(
        { x: 0.0, y: 0.0, z: 0.0, },
        { x: 0.0, y: -1.0, z: 0.0, },
        1.0,
        2.0,
      ),
    ),
  ]
  for light in lights {
    let target = create_light_property_animation_target(light)
    let b = resolve_property_binding(target, "diffuse", 3)
    let _ = (b.mix_target_id)()
    (b.write)([0.25, 0.35, 0.45], 0)
    let br = resolve_property_binding(target, "diffuse.r", 1)
    (br.write)([0.26], 0)
    let sb = resolve_property_binding(target, "specular", 3)
    let _ = (sb.mix_target_id)()
    (sb.write)([0.1, 0.55, 0.3], 0)
    let sr = resolve_property_binding(target, "specular.r", 1)
    (sr.write)([0.11], 0)
  }
  let clip = try! create_property_animation_clip(
    "rate",
    [
      PropertyAnimationTrackOptions::{
        path: "value",
        keys: [
          AnimationKeyframe::{
            time: Some(0.0),
            frame: None,
            value: Scalar(0.0),
          },
        ],
        frame_rate: None,
        interpolation: None,
        quaternion: None,
        easing: None,
      },
    ],
    options=PropertyAnimationClipOptions::{ frame_rate: None, },
  )
  assert_eq(clip.frame_rate, 60.0)
  // Weighted mixer second occurrence with a stride-2 quaternion track.
  let manager = create_animation_manager()
  enable_property_animation_blending(manager)
  let bind = PropertyAnimationBinding::new(Some("q"), fn() { 123 }, "q", fn(
    _v,
    _o,
  ) {

  })
  let t : PropertyRuntimeTrack = {
    sampler_cell: Ref::{
      val: AnimationSampler::new([0.0], [1.0, 0.0], Linear),
    },
    stride: 2,
    quaternion: true,
    easing: None,
    binding: bind,
  }
  for _i in 0..<2 {
    let g = cvg_property_group(PropertyDriver([t], 0.0, 1.0, 1.0), [
      cvg_targeted("q"),
    ])
    g.is_playing = true
    g.manager_id = Some(manager.id)
    manager.animation_groups.push(g)
  }
  try! update_animation_manager(manager, 100.0)
}

///|
fn cvg_skeleton(
  engine : EngineContext,
  bone_count : Int32,
  bone_data : FixedArray[Double],
  eight : Bool,
) -> SkeletonData {
  let joints = FixedArray::make(8, 0)
  let weights = FixedArray::make(8, 0.25)
  create_skeleton_data(
    engine,
    joints,
    weights,
    bone_count,
    bone_data,
    if eight {
      Some(FixedArray::make(8, 1))
    } else {
      None
    },
    if eight {
      Some(FixedArray::make(8, 0.25))
    } else {
      None
    },
  )
}

///|
test "coverage: scene animation update, containers, skeleton-thin guard" {
  let engine = s8_engine()
  let scene = create_scene_context(engine.surfaces[0])
  let group = cvg_empty_group()
  scene.animation_groups.push(group)
  scene.update(16.0)
  let container : AssetContainer = {
    entities: [],
    animation_groups: [cvg_empty_group()],
  }
  try! add_to_scene(scene, SceneEntity::Container(container))
  assert_eq(scene.animation_groups.length(), 2)
  remove_from_scene(scene, SceneEntity::Container(container))
  assert_eq(scene.animation_groups.length(), 1)
  // Every mutation ordering rejects skeleton × thin, not only add_to_scene.
  let bone = FixedArray::make(16, 0.0)
  bone[0] = 1.0
  bone[5] = 1.0
  bone[10] = 1.0
  bone[15] = 1.0
  let mesh = create_box(engine)
  adopt_mesh_skeleton(mesh, cvg_skeleton(engine, 1, bone, false))
  assert_true(mesh.skeleton is Some(_))
  let mut set_thin_guarded = false
  set_thin_instances(mesh, FixedArray::make(16, 0.0), 1) catch {
    _ => set_thin_guarded = true
  }
  assert_true(set_thin_guarded)
  let mut add_thin_guarded = false
  try {
    let _ = add_thin_instance(mesh, @math.create_identity_mat4())
  } catch {
    _ => add_thin_guarded = true
  }
  assert_true(add_thin_guarded)
  let thin_first = create_box(engine)
  try! set_thin_instances(thin_first, FixedArray::make(16, 0.0), 1)
  let mut adopt_guarded = false
  adopt_mesh_skeleton(thin_first, cvg_skeleton(engine, 1, bone, false)) catch {
    _ => adopt_guarded = true
  }
  assert_true(adopt_guarded)
  // Internal construction still has a defensive scene guard for malformed
  // states assembled outside the public mutation functions.
  let invalid = create_box(engine)
  invalid.skeleton = Some(cvg_skeleton(engine, 1, bone, false))
  invalid.thin_instances = Some(
    new_thin_instance_data(FixedArray::make(16, 0.0), 1, 1),
  )
  let mut scene_guarded = false
  add_to_scene(scene, SceneEntity::Mesh(invalid)) catch {
    _ => scene_guarded = true
  }
  assert_true(scene_guarded)
  dispose_mesh_gpu(mesh)
  dispose_mesh_gpu(thin_first)
  dispose_mesh_gpu(invalid)
  flush_gpu_retirements(engine)
}

///|
test "coverage: renderable features with skeleton/morph and deformation edges" {
  let engine = s8_engine()
  let bone = FixedArray::make(16, 0.0)
  bone[0] = 1.0
  bone[5] = 1.0
  bone[10] = 1.0
  bone[15] = 1.0
  let morph = create_morph_targets(
    engine,
    [
      MorphTargetGeometry::{
        positions: [0.2, 0.0, 0.0, 0.0, 0.2, 0.0, 0.0, 0.0, 0.2],
        normals: None,
      },
    ],
    3,
    None,
  )
  assert_eq(morph.target_count(), 1)
  let mesh4 = create_box(engine)
  adopt_mesh_skeleton(mesh4, cvg_skeleton(engine, 1, bone, false))
  adopt_mesh_morph_targets(mesh4, morph)
  let f4 = mesh_features_of(mesh4)
  assert_true((f4 & @material.MSH_HAS_SKELETON) != 0)
  assert_true((f4 & @material.MSH_HAS_MORPH_TARGETS) != 0)
  let mesh8 = create_box(engine)
  adopt_mesh_skeleton(mesh8, cvg_skeleton(engine, 1, bone, true))
  let f8 = mesh_features_of(mesh8)
  assert_true((f8 & @material.MSH_HAS_SKELETON_8) != 0)
  // deformation: no CPU positions returns false; 4-influence skeleton branch.
  let plain = create_box(engine)
  plain.cpu_geometry.positions = None
  assert_false(
    compute_deformed_position_to_ref(plain, 0, FixedArray::make(3, 0.0)),
  )
  let out = FixedArray::make(3, 0.0)
  assert_true(compute_deformed_position_to_ref(mesh4, 0, out))
  // Skinning 8 influence branch in deformation helper.
  assert_true(compute_deformed_position_to_ref(mesh8, 0, out))
  // Morph sharing branch coverage.
  let fresh = create_box(engine)
  share_mesh_morph_targets(fresh, None)
  share_mesh_morph_targets(fresh, Some(morph))
  assert_true(fresh.morph_targets is Some(_))
  let other = create_morph_targets(
    engine,
    [MorphTargetGeometry::{ positions: [0.0, 0.0, 0.0], normals: None, }],
    1,
    Some([0.0]),
  )
  share_mesh_morph_targets(fresh, Some(other))
  adopt_mesh_morph_targets(mesh4, morph)
  let oldm = create_morph_targets(
    engine,
    [MorphTargetGeometry::{ positions: [0.0, 0.0, 0.0], normals: None, }],
    1,
    None,
  )
  let newm = create_morph_targets(
    engine,
    [MorphTargetGeometry::{ positions: [0.1, 0.0, 0.0], normals: None, }],
    1,
    None,
  )
  let swap_m = create_box(engine)
  adopt_mesh_morph_targets(swap_m, oldm)
  adopt_mesh_morph_targets(swap_m, newm)
  assert_true(oldm.is_disposed())
  release_morph_targets(newm)
  dispose_mesh_gpu(swap_m)
  // morph_apply_animation_weights count shorter than target count.
  let short = create_morph_targets(
    engine,
    [
      MorphTargetGeometry::{ positions: [0.0, 0.0, 0.0], normals: None, },
      MorphTargetGeometry::{ positions: [0.0, 0.0, 0.0], normals: None, },
    ],
    1,
    None,
  )
  let _ = morph_apply_animation_weights(short, [1.0], 1)
  assert_eq(short.weights[1], 0.0)
  // Skeleton getters and retain/release branches.
  let skel = cvg_skeleton(engine, 1, bone.copy(), true)
  assert_eq(skel.bone_matrices().length(), 16)
  retain_skeleton_data(skel)
  release_skeleton_data(skel)
  assert_false(skel.is_disposed())
  release_skeleton_data(skel)
  assert_true(skel.is_disposed())
  // Adopt replacing an existing skeleton releases the old one.
  let swap_mesh = create_box(engine)
  let old_skel = cvg_skeleton(engine, 1, bone.copy(), false)
  let new_skel = cvg_skeleton(engine, 1, bone.copy(), false)
  adopt_mesh_skeleton(swap_mesh, old_skel)
  adopt_mesh_skeleton(swap_mesh, new_skel)
  assert_true(old_skel.is_disposed())
  release_morph_targets(morph)
  release_morph_targets(other)
  release_morph_targets(short)
  dispose_mesh_gpu(mesh4)
  dispose_mesh_gpu(mesh8)
  dispose_mesh_gpu(plain)
  dispose_mesh_gpu(fresh)
  dispose_mesh_gpu(swap_mesh)
  flush_gpu_retirements(engine)
}

///|
test "coverage: shadow bounds expanded negative weights, empty geometry and skeleton fallback" {
  let engine = s8_engine()
  let plain = create_box(engine)
  let (bmin, bmax) = ((-1.0, -1.0, -1.0), (1.0, 1.0, 1.0))
  let (nmin, nmax) = shadow_morph_provider_bounds(plain, Some((bmin, bmax))).unwrap_or(
    (bmin, bmax),
  )
  assert_eq(nmin.0, bmin.0)
  assert_eq(nmax.2, bmax.2)
  let empty_morph = create_morph_targets(
    engine,
    [MorphTargetGeometry::{ positions: [], normals: None, }],
    0,
    None,
  )
  adopt_mesh_morph_targets(plain, empty_morph)
  let _ = shadow_morph_provider_bounds(plain, Some((bmin, bmax)))
  let neg_morph = create_morph_targets(
    engine,
    [
      MorphTargetGeometry::{
        positions: [1.0, 2.0, 3.0, -4.0, 5.0, -6.0],
        normals: None,
      },
    ],
    2,
    Some([-1.0]),
  )
  let neg_mesh = create_box(engine)
  adopt_mesh_morph_targets(neg_mesh, neg_morph)
  let (lo, hi) = shadow_morph_provider_bounds(neg_mesh, Some((bmin, bmax))).unwrap_or(
    (bmin, bmax),
  )
  assert_true(lo.0 < bmin.0 || hi.0 > bmax.0)
  // No skeleton and skeleton loop branches.
  let _ = shadow_skeleton_provider_bounds(plain, Some((bmin, bmax)))
  let bone = FixedArray::make(16, 0.0)
  for i in 0..<4 {
    bone[i * 4 + i] = 1.0
  }
  let sk_mesh = create_box(engine)
  adopt_mesh_skeleton(sk_mesh, cvg_skeleton(engine, 2, bone, false))
  let _ = shadow_skeleton_provider_bounds(sk_mesh, Some((bmin, bmax)))
  let empty_sk = create_box(engine)
  adopt_mesh_skeleton(
    empty_sk,
    cvg_skeleton(engine, 0, FixedArray::make(0, 0.0), false),
  )
  let (fmin, fmax) = shadow_local_bounds_expanded(empty_sk, false, true)
  assert_eq(fmin.0, empty_sk.bound_min.unwrap().0)
  assert_eq(fmax.0, empty_sk.bound_max.unwrap().0)
  let (pmin, _) = shadow_local_bounds_expanded(plain, false, true)
  assert_eq(pmin.0, plain.bound_min.unwrap().0)
  release_morph_targets(empty_morph)
  release_morph_targets(neg_morph)
  dispose_mesh_gpu(plain)
  dispose_mesh_gpu(neg_mesh)
  dispose_mesh_gpu(sk_mesh)
  dispose_mesh_gpu(empty_sk)
  flush_gpu_retirements(engine)
}

///|
test "coverage: gltf blending helper branches" {
  let engine = s8_engine()
  let node = create_transform_node("blend")
  let nr : &SceneNode = node
  let target = AnimationNodeTarget::new(nr)
  let rest_parent = NodeRest::{ ..NodeRest::identity(), parent_idx: -1, }
  let rest_child = NodeRest::{ ..NodeRest::identity(), parent_idx: 0, }
  let rest_bad_parent = NodeRest::{ ..NodeRest::identity(), parent_idx: 99, }
  // Rotation slerp negative dot and near-identical quats.
  let trs = FixedArray::make(12, 0.0)
  trs[6] = 1.0
  gltf_blend_slerp(trs, 0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, -1.0, 0.5)
  assert_true((trs[3] - 1.0).abs() < 1.0e-6)
  gltf_blend_slerp(trs, 0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.5)
  assert_true((trs[6] - 1.0).abs() < 1.0e-6)

  let clip_rot = AnimationClip::{
    name: "rot",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 0,
        path: AnimationPath::Rotation,
      },
      AnimationChannel::{
        sampler_idx: 1,
        node_idx: 1,
        path: AnimationPath::Translation,
      },
      AnimationChannel::{
        sampler_idx: 1,
        node_idx: 2,
        path: AnimationPath::Scale,
      },
      AnimationChannel::{
        sampler_idx: 2,
        node_idx: 0,
        path: AnimationPath::Weights,
      },
    ],
    samplers: [
      AnimationSampler::new(
        [0.0, 1.0],
        [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
        Linear,
      ),
      AnimationSampler::new([0.0, 1.0], [1.0, 2.0, 3.0, 1.0, 2.0, 3.0], Linear),
      AnimationSampler::new([0.0, 1.0], [0.0, 1.0], Linear),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let mk_group = fn(
    w : Double,
    targets : Array[AnimationNodeTarget?],
    skeletons : Array[SkeletonBinding],
  ) -> AnimationGroup {
    let g = create_animation_groups(GltfAnimationData::{
        clips: [clip_rot],
        nodes: [rest_parent, rest_child, rest_bad_parent],
        node_targets: targets,
        excluded_node_indices: [],
        node_names: [Some("p"), Some("c"), Some("o")],
        skeletons,
        morph_bindings: [],
      })[0]
    g.weight = w
    g
  }
  let manager = s8_blend_manager()
  enable_animation_blending(manager)
  // Two weighted rotation groups sum to weight 1 (normalize branch).
  let ga = mk_group(0.5, [Some(target), Some(target), Some(target)], [])
  let gb = mk_group(0.5, [Some(target), Some(target), Some(target)], [])
  try! add_animation_group(manager, ga)
  try! add_animation_group(manager, gb)
  try! update_animation_manager(manager, 100.0)
  assert_true(
    (manager.gltf_blend_scratch.targets[0].trs[6] - 1.0).abs() < 1.0e-5,
  )
  // Two clips sharing one node array accumulate rotation and sum to 1.
  let shared_groups = create_animation_groups(GltfAnimationData::{
    clips: [clip_rot, clip_rot],
    nodes: [rest_parent, rest_child, rest_bad_parent],
    node_targets: [Some(target), Some(target), Some(target)],
    excluded_node_indices: [],
    node_names: [Some("p"), Some("c"), Some("o")],
    skeletons: [],
    morph_bindings: [],
  })
  match (shared_groups[0].driver, shared_groups[1].driver) {
    (GltfDriver(a), GltfDriver(b)) =>
      assert_true(physical_equal(a.nodes, b.nodes))
    _ => assert_true(false)
  }
  let ms = s8_blend_manager()
  enable_animation_blending(ms)
  for g in shared_groups {
    g.weight = 0.5
    try! add_animation_group(ms, g)
  }
  try! update_animation_manager(ms, 100.0)
  assert_true((ms.gltf_blend_scratch.targets[0].trs[6] - 1.0).abs() < 1.0e-4)
  // Additive defaults and owner-manager auto enable.
  let m2 = create_animation_manager()
  let additive = mk_group(1.0, [None, None, None], [])
  try! add_animation_group(m2, additive)
  set_animation_additive(additive)
  assert_true(additive.additive_reference_time is Some(_))
  // Direct helper: inactive upload, channel mask fallback, advance-time branches.
  let ctrl = match ga.driver {
    GltfDriver(c) => c
    _ => abort("")
  }
  let tm = create_animation_manager()
  let target_idx = gltf_blend_get_target([], ctrl)
  assert_eq(target_idx, 0)
  let blend_target = gltf_blend_get_target([], ctrl)
  let existing = {
    let list : Array[GltfBlendTarget] = []
    let idx = gltf_blend_get_target(list, ctrl)
    let second = gltf_blend_get_target(list, ctrl)
    assert_eq(idx, second)
    list[0]
  }
  existing.active = false
  gltf_blend_upload_target(m2, existing)
  let _ = tm
  let _ = blend_target
  // advance time branches
  let zero_clip = AnimationClip::{
    name: "z",
    channels: [],
    samplers: [],
    duration: 0.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let zctrl = create_animation_controller(zero_clip, [rest_parent], [], [])
  let zg = cvg_empty_group()
  zg.is_playing = true
  assert_eq(gltf_blend_advance_time(zg, zctrl, 100.0), 0.0)
  let nzctrl = create_animation_controller(
    AnimationClip::{ ..clip_rot, start_time: Some(1.0), },
    [rest_parent, rest_child],
    [],
    [],
  )
  let ng = cvg_empty_group()
  ng.loop_animation = false
  assert_eq(gltf_blend_advance_time(ng, nzctrl, 100.0), 1.0)
  ng.loop_animation = true
  ng.is_playing = true
  ng.speed_ratio = -1.0
  ng.current_time = 0.5
  let wrapped = gltf_blend_advance_time(ng, nzctrl, 1000.0)
  assert_true(wrapped > 1.0)
  // Mask disabled and out-of-range targeted name fallback.
  let mask_group = cvg_empty_group()
  mask_group.mask = Some(create_animation_group_mask(names=["x"], mode=Include))
  mask_group.mask.unwrap().disabled = true
  assert_false(gltf_blend_channel_masked(mask_group, 0, 0))
  mask_group.mask.unwrap().disabled = false
  assert_true(gltf_blend_channel_masked(mask_group, 99, 0))
  assert_false(gltf_blend_channel_masked(mask_group, 0, -1))
  // Additive direct helper skip/weights/no-reference/zero-weight branches.
  let add_clip = AnimationClip::{
    name: "add",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 0,
        path: AnimationPath::Rotation,
      },
      AnimationChannel::{
        sampler_idx: 1,
        node_idx: 0,
        path: AnimationPath::Weights,
      },
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: -1,
        path: AnimationPath::Translation,
      },
    ],
    samplers: clip_rot.samplers,
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let add_group = create_animation_groups(GltfAnimationData::{
      clips: [add_clip],
      nodes: [rest_parent],
      node_targets: [None],
      excluded_node_indices: [],
      node_names: [Some("p")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  let add_ctrl = match add_group.driver {
    GltfDriver(c) => c
    _ => abort("")
  }
  let helper_target = gltf_blend_get_target([], add_ctrl)
  let list2 : Array[GltfBlendTarget] = []
  let ti2 = gltf_blend_get_target(list2, add_ctrl)
  let t2 = list2[ti2]
  gltf_blend_accumulate_additive(add_group, add_ctrl, t2)
  add_group.additive_reference_time = Some(0.0)
  add_group.weight = 0.0
  gltf_blend_accumulate_additive(add_group, add_ctrl, t2)
  add_group.weight = 0.5
  add_group.mask = Some(create_animation_group_mask(names=["x"], mode=Exclude))
  gltf_blend_accumulate_additive(add_group, add_ctrl, t2)
  add_group.mask = None
  add_group.additive_reference_time = Some(0.0)
  // Accumulate direct with weights channel + parent nodes + skeleton fallback.
  let skel = cvg_skeleton(engine, 1, s8_cov_bone_identity(), false)
  let sb = SkeletonBinding::with_runtime(
    [],
    [],
    @math.create_identity_mat4(),
    1,
    skel,
  )
  let sb_none = SkeletonBinding::new(
    [],
    FixedArray::make(0, 0.0),
    @math.create_identity_mat4(),
    1,
  )
  let skel_group = create_animation_groups(GltfAnimationData::{
      clips: [clip_rot],
      nodes: [rest_parent, rest_child, rest_bad_parent],
      node_targets: [None, None, None],
      excluded_node_indices: [],
      node_names: [Some("p"), Some("c"), Some("o")],
      skeletons: [sb, sb_none],
      morph_bindings: [],
    })[0]
  skel_group.weight = 0.5
  let skel_ctrl = match skel_group.driver {
    GltfDriver(c) => c
    _ => abort("")
  }
  let list3 : Array[GltfBlendTarget] = []
  let ti3 = gltf_blend_get_target(list3, skel_ctrl)
  gltf_blend_accumulate_group(skel_group, skel_ctrl, list3[ti3], 100.0)
  gltf_blend_upload_target(manager, list3[ti3])
  release_skeleton_data(skel)
  let _ = helper_target
  // Non-gltf drivers inside weighted update: property + empty groups.
  let m3 = create_animation_manager()
  enable_animation_blending(m3)
  let prop_clip = try! create_property_animation_clip("p", [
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
  let prop_group = try! create_property_animation_group(
    m3,
    create_node_property_animation_target(nr),
    prop_clip,
  )
  play_animation(prop_group)
  let empty = cvg_empty_group()
  empty.manager_id = Some(m3.id)
  m3.animation_groups.push(empty)
  try! update_animation_manager(m3, 16.0)
  flush_gpu_retirements(engine)
}

///|
test "coverage: remaining branch points in evaluate, builtins, group, mixer, blending" {
  // evaluate: single-key find fallback, quaternion non-smooth negate, step/cubic branches.
  assert_eq(animation_find_keyframe([5.0], 6.0), 0)
  let qout = FixedArray::make(4, 0.0)
  animation_property_quat_slerp(
    qout, 0.0, 0.0, 0.0, 1.0, -0.70710678, 0.0, 0.0, -0.70710678, 0.5,
  )
  let step_dst = FixedArray::make(2, 0.0)
  evaluate_sampler(
    AnimationSampler::new([0.0, 1.0], [1.0, 2.0], Step),
    1.0,
    1,
    false,
    step_dst,
    0,
  )
  // Builtin camera/material mix-id and after_write closures.
  let camera = create_arc_rotate_camera(0.0, 1.0, 4.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let cam_target = create_camera_property_animation_target(camera)
  let cam_binding = resolve_property_binding(cam_target, "alpha", 1)
  let _ = (cam_binding.mix_target_id)()
  let std_material = @material.Material::Standard(
    @material.create_standard_material(),
  )
  let mat_target = create_material_property_animation_target(std_material)
  let mat_binding = resolve_property_binding(mat_target, "alpha", 1)
  let _ = (mat_binding.mix_target_id)()
  mat_binding.after_write.unwrap()()
  // go_to_frame on a zero-frame-rate group uses 60.
  let rate0 : AnimationGroup = { ..cvg_empty_group(), frame_rate: 0.0, }
  go_to_frame(rate0, 60.0)
  // set_animation_additive frame option with zero frame rate uses 60.
  let add0 : AnimationGroup = { ..cvg_empty_group(), frame_rate: 0.0, }
  try! set_animation_additive(add0, options=AnimationAdditiveOptions::{
    reference_time: None,
    reference_frame: Some(30.0),
  })
  assert_true((add0.additive_reference_time.unwrap() - 0.5).abs() < 1.0e-6)
  // Shadow bounds morph target without weights entry falls back to 0.0.
  let engine = s8_engine()
  let m = create_morph_targets(
    engine,
    [
      MorphTargetGeometry::{ positions: [1.0, 0.0, 0.0], normals: None, },
      MorphTargetGeometry::{ positions: [2.0, 0.0, 0.0], normals: None, },
    ],
    1,
    None,
  )
  let short = MorphTargetData::{
    deltas_buffer: m.deltas_buffer,
    count: 2,
    weights_buffer: m.weights_buffer,
    targets: m.targets,
    weights: FixedArray::from_array([0.5]),
    names: None,
    weight_upload_data: m.weight_upload_data,
    weight_upload_bytes: m.weight_upload_bytes,
    single_weight_upload_data: m.single_weight_upload_data,
    single_weight_upload_bytes: m.single_weight_upload_bytes,
    vertex_count: 1,
    engine: m.engine,
    ref_count: 1,
    disposed: false,
    version: 1,
  }
  let sb_mesh = create_box(engine)
  adopt_mesh_morph_targets(sb_mesh, short)
  let _ = shadow_morph_provider_bounds(
    sb_mesh,
    Some(((-1.0, -1.0, -1.0), (1.0, 1.0, 1.0))),
  )
  // Property mixer quaternion sign flipping.
  let pm = create_animation_manager()
  enable_property_animation_blending(pm)
  let mk_q = fn(val : Double) -> PropertyRuntimeTrack {
    {
      sampler_cell: Ref::{
        val: AnimationSampler::new([0.0], [0.0, 0.0, 0.0, val], Linear),
      },
      stride: 4,
      quaternion: true,
      easing: None,
      binding: PropertyAnimationBinding::new(
        Some("qflip"),
        fn() { 321 },
        "qflip",
        fn(_v, _o) {  },
      ),
    }
  }
  for val in [1.0, -1.0] {
    let g = cvg_property_group(PropertyDriver([mk_q(val)], 0.0, 1.0, 1.0), [
      cvg_targeted("qflip"),
    ])
    g.is_playing = true
    g.manager_id = Some(pm.id)
    pm.animation_groups.push(g)
  }
  try! update_animation_manager(pm, 100.0)
  // Direct accumulation of two rotation groups hits slerp accumulation and normalize.
  let clip_rot2 = AnimationClip::{
    name: "rot2",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 0,
        path: AnimationPath::Rotation,
      },
    ],
    samplers: [
      AnimationSampler::new(
        [0.0, 1.0],
        [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
        Linear,
      ),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let rotate_groups = create_animation_groups(GltfAnimationData::{
    clips: [clip_rot2, clip_rot2],
    nodes: [NodeRest::identity()],
    node_targets: [None],
    excluded_node_indices: [],
    node_names: [Some("n")],
    skeletons: [],
    morph_bindings: [],
  })
  let manager_b = create_animation_manager()
  enable_animation_blending(manager_b)
  rotate_groups[0].weight = 0.5
  rotate_groups[1].weight = 0.5
  let g0_ctrl = match rotate_groups[0].driver {
    GltfDriver(c) => c
    _ => abort("")
  }
  let g1_ctrl = match rotate_groups[1].driver {
    GltfDriver(c) => c
    _ => abort("")
  }
  let targets : Array[GltfBlendTarget] = []
  let ti = gltf_blend_get_target(targets, g0_ctrl)
  let target0 = targets[ti]
  gltf_blend_accumulate_group(rotate_groups[0], g0_ctrl, target0, 100.0)
  gltf_blend_accumulate_group(rotate_groups[1], g1_ctrl, target0, 100.0)
  gltf_blend_upload_target(manager_b, target0)
  flush_gpu_retirements(engine)
}
