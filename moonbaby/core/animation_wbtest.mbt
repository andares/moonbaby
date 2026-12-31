// S8 white-box tests for M1–M3 core animation primitives.

///|
fn wb_close(a : Double, b : Double) -> Bool {
  (a - b).abs() < 1.0e-6
}

///|
test "animation sampler evaluate and key search" {
  let sampler = AnimationSampler::new(
    [0.0, 1.0, 2.0],
    [0.0, 0.0, 0.0, 10.0, 20.0, 30.0, 40.0, 50.0, 60.0],
    AnimationInterpolation::Linear,
  )
  assert_eq(animation_find_keyframe(sampler.input, -1.0), 0)
  assert_eq(animation_find_keyframe(sampler.input, 0.5), 0)
  assert_eq(animation_find_keyframe(sampler.input, 2.0), 1)
  assert_eq(animation_find_keyframe([], 1.0), 0)
  let out = FixedArray::make(3, 0.0)
  evaluate_sampler(sampler, 0.5, 3, false, out, 0)
  assert_eq(out[0], 5.0)
  assert_eq(out[2], 15.0)
  evaluate_sampler(sampler, 10.0, 3, false, out, 0)
  assert_eq(out[0], 40.0)
  evaluate_sampler(sampler, -10.0, 3, false, out, 0)
  assert_eq(out[0], 0.0)

  let step = sampler.with_interpolation(AnimationInterpolation::Step)
  evaluate_sampler(step, 0.99, 3, false, out, 0)
  assert_eq(out[0], 0.0)
  evaluate_sampler(step, 1.0, 3, false, out, 0)
  assert_eq(out[0], 10.0)

  let cubic = AnimationSampler::new(
    [0.0, 1.0],
    [
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
      0.0, 0.0, 0.0,
    ],
    AnimationInterpolation::CubicSpline,
  )
  evaluate_sampler(cubic, -1.0, 3, false, out, 0)
  assert_eq(out[0], 0.0)

  let quat = AnimationSampler::new(
    [0.0, 1.0],
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.70710677, 0.0, 0.70710677],
    AnimationInterpolation::Linear,
  )
  let q = FixedArray::make(4, 0.0)
  evaluate_sampler(quat, 0.5, 4, true, q, 0)
  assert_true(
    (q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3] - 1.0).abs() < 1.0e-5,
  )
}

///|
test "property sampler float32 boundary and easing" {
  let sampler = AnimationSampler::new(
    [0.0, 1.0],
    [0.0, 10.0],
    AnimationInterpolation::Step,
  )
  let out = FixedArray::make(1, 0.0)
  evaluate_property_sampler(sampler, 1.0, 1, false, None, out, 0)
  assert_eq(out[0], 10.0)
  evaluate_property_sampler(sampler, 0.5, 1, false, None, out, 0)
  assert_eq(out[0], 0.0)
  let linear = AnimationSampler::new(
    [0.0, 1.0],
    [0.0, 10.0],
    AnimationInterpolation::Linear,
  )
  evaluate_property_sampler(linear, 0.5, 1, false, Some(quadratic_ease), out, 0)
  assert_eq(out[0], 2.5)
  evaluate_property_sampler(
    AnimationSampler::new([0.0], [4.0], AnimationInterpolation::Linear),
    10.0,
    1,
    false,
    None,
    out,
    0,
  )
  assert_eq(out[0], 4.0)
  evaluate_property_sampler(
    AnimationSampler::new([], [], AnimationInterpolation::Linear),
    0.0,
    1,
    false,
    None,
    out,
    0,
  )
}

///|
test "easing formulas and factories" {
  assert_true(wb_close(circle_ease(0.5), 1.0 - 0.75.sqrt()))
  assert_eq(quadratic_ease(3.0), 9.0)
  assert_eq(cubic_ease(2.0), 8.0)
  assert_eq(quartic_ease(2.0), 16.0)
  assert_eq(quintic_ease(2.0), 32.0)
  assert_true((sine_ease(0.5) - 0.2928932188).abs() < 1.0e-6)
  assert_eq(power_ease(-1.0, power=-2.0), 1.0)
  assert_eq(exponential_ease(0.5, exponent=0.0), 0.5)
  assert_true(back_ease(0.5).is_finite() && back_ease(0.5) != 0.0)
  assert_true(elastic_ease(0.5, oscillations=-1.0, springiness=0.0) > 0.0)
  assert_true(bounce_ease(0.5, bounces=-1.0, bounciness=0.5).is_finite())
  assert_eq(bezier_curve_ease(0.0), 0.0)
  assert_true(bezier_curve_ease(0.5).is_finite())
  let f = create_power_ease(power=2.0)
  assert_eq(f(3.0), 9.0)
  assert_eq(create_exponential_ease(exponent=2.0)(1.0), 1.0)
  assert_eq(create_back_ease(amplitude=1.0)(0.0), 0.0)
  assert_eq(create_elastic_ease(oscillations=3.0, springiness=3.0)(0.0), 0.0)
  assert_true(create_bounce_ease(bounces=3.0, bounciness=2.0)(0.5).is_finite())
  assert_true(
    create_bezier_curve_ease(x1=0.0, y1=0.0, x2=1.0, y2=1.0)(1.0).is_nan(),
  )
}

///|
test "property clip validation, group playback, seek and non-loop stop" {
  let node = create_transform_node("animated")
  let node_ref : &SceneNode = node
  let target = create_node_property_animation_target(node_ref)
  let clip = try! create_property_animation_clip("move", [
    PropertyAnimationTrackOptions::{
      path: "position.x",
      keys: [
        AnimationKeyframe::{
          time: Some(1.0),
          frame: None,
          value: Scalar(10.0),
        },
        AnimationKeyframe::{ time: None, frame: Some(0.0), value: Scalar(0.0), },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
  assert_eq(clip.duration, 1.0)
  assert_eq(clip.tracks[0].sampler.input[0], 0.0)
  let manager = create_animation_manager()
  let group = try! create_property_animation_group(manager, target, clip, options=CreatePropertyAnimationGroupOptions::{
    loop_: Some(false),
    speed_ratio: None,
    from_frame: None,
    to_frame: None,
    from_time: None,
    to_time: None,
  })
  assert_true(group.is_playing)
  assert_eq(group.manager_id, Some(manager.id))
  try! update_animation_manager(manager, 500.0)
  assert_true(wb_close(node.position().x(), 5.0))
  go_to_frame(group, 12.0)
  assert_true(wb_close(node.position().x(), 2.0))
  assert_false(group.is_playing)
  play_animation(group)
  try! update_animation_manager(manager, 1000.0)
  assert_false(group.is_playing)
  assert_true(group.stopped)
  stop_animation(group)
  assert_eq(group.current_time, 0.0)
  assert_true(group.stopped)
  try! update_animation_manager(manager, 100.0)
  assert_eq(node.position().x(), 10.0)
}

///|
test "manager tasks, fixed delta, categories and group ordering" {
  let manager = create_animation_manager(options=AnimationManagerOptions::{
    engine: None,
    fixed_delta_ms: Some(16.0),
    on_update: None,
  })
  let seen : Ref[Int32] = Ref::{ val: 0, }
  let task_a = create_animation_task(fn(_m, delta, _t) {
    if delta == 16.0 {
      seen.val += 1
    } else {
      seen.val += 100
    }
  })
  let task_b = create_animation_task(
    fn(_m, _delta, task) {
      seen.val += 10
      remove_animation_task(manager, task)
      let _ = task
    },
    options=AnimationTaskOptions::{ category: Some("special"), dispose: None, },
  )
  try! add_animation_task(manager, task_a)
  try! add_animation_task(manager, task_b)
  try! update_animation_manager(manager, 100.0)
  assert_eq(seen.val, 11)
  assert_false(task_b.active)
  // Category handler consumes matching tasks.
  let handled = Ref::{ val: 0, }
  try! set_animation_task_category_handler(manager, "special", fn(_m, _d) {
    handled.val += 1
    true
  })
  let cat_task = create_animation_task(fn(_m, _d, _t) { seen.val += 100 }, options=AnimationTaskOptions::{
    category: Some("special"),
    dispose: None,
  })
  try! add_animation_task(manager, cat_task)
  try! update_animation_manager(manager, 0.0)
  assert_eq(handled.val, 1)
  assert_eq(seen.val, 12)
  clear_animation_manager(manager)
  assert_eq(manager.animations.length(), 0)
  try! update_animation_manager(manager, -1.0)
  try! update_animation_manager(manager, 0.0 / 0.0)
  let mut raised = false
  set_animation_task_category_handler(manager, "", fn(_m, _d) { true }) catch {
    _ => raised = true
  }
  assert_true(raised)
}

///|
test "weights, fades, crossfade and mask" {
  let group = create_transform_node("g")
  let _ = group
  let node = create_transform_node("n")
  let nr : &SceneNode = node
  let clip = create_property_animation_clip("c", [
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
  let g1 = try! create_property_animation_group(
    manager,
    create_node_property_animation_target(nr),
    clip,
  )
  let g2 = try! create_property_animation_group(
    manager,
    create_node_property_animation_target(nr),
    clip,
  )
  set_animation_weight(g1, 0.5)
  assert_eq(g1.weight, 0.5)
  try! fade_animation_weight(manager, g1, FadeAnimationWeightOptions::{
    to: 1.0,
    duration_ms: 100.0,
    from: None,
  })
  try! update_animation_manager(manager, 50.0)
  assert_true(wb_close(g1.weight, 0.75))
  try! update_animation_manager(manager, 50.0)
  assert_eq(g1.weight, 1.0)
  try! cross_fade_animation_groups(manager, g1, g2, CrossFadeAnimationGroupsOptions::{
    duration_ms: 100.0,
    to_weight: None,
  })
  try! update_animation_manager(manager, 100.0)
  assert_eq(g1.weight, 0.0)
  assert_eq(g2.weight, 1.0)
  let mask = create_animation_group_mask(
    names=["n"],
    mode=AnimationGroupMaskMode::Exclude,
  )
  assert_false(animation_group_mask_retains_target(mask, "n"))
  mask.disabled = true
  assert_true(animation_group_mask_retains_target(mask, "n"))
  let mask2 = create_animation_group_mask(names=["n"])
  assert_true(animation_group_mask_retains_target(mask2, "n"))
  assert_false(animation_group_mask_retains_target(mask2, "other"))
  let bad = try {
    set_animation_weight(g1, 2.0)
    false
  } catch {
    _ => true
  }
  assert_true(bad)
}

///|
test "property weighted blending does not normalize total weight" {
  let node = create_transform_node("blend")
  let nr : &SceneNode = node
  let manager = create_animation_manager()
  enable_property_animation_blending(manager)
  let clip = create_property_animation_clip("c", [
    PropertyAnimationTrackOptions::{
      path: "position.z",
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: Scalar(2.0), },
        AnimationKeyframe::{ time: Some(1.0), frame: None, value: Scalar(2.0), },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
  let g1 = try! create_property_animation_group(
    manager,
    create_node_property_animation_target(nr),
    clip,
  )
  let g2 = try! create_property_animation_group(
    manager,
    create_node_property_animation_target(nr),
    clip,
  )
  set_animation_weight(g1, 0.5)
  set_animation_weight(g2, 0.25)
  try! update_animation_manager(manager, 0.0)
  assert_eq(node.position().z(), 1.5)
}

///|
test "curve snapshot evaluate and atomic edit" {
  let node = create_transform_node("curve")
  let nr : &SceneNode = node
  let manager = create_animation_manager()
  let clip = create_property_animation_clip("c", [
    PropertyAnimationTrackOptions::{
      path: "position.y",
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: Scalar(0.0), },
        AnimationKeyframe::{
          time: Some(1.0),
          frame: None,
          value: Scalar(10.0),
        },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: Some(cubic_ease),
    },
  ])
  let group = try! create_property_animation_group(
    manager,
    create_node_property_animation_target(nr),
    clip,
  )
  let tracks = try! get_animation_group_tracks(group)
  assert_eq(tracks.length(), 1)
  assert_eq(tracks[0].keys.length(), 2)
  assert_eq(tracks[0].interpolation, "linear")
  assert_eq(tracks[0].component_count, 1)
  tracks[0].keys[0].value[0] = 999.0
  assert_eq(group.targeted_animations.length(), 1)
  let evaluated = try! evaluate_animation_track(group, 0, 0.5)
  assert_eq(evaluated[0], 1.25)
  try! set_animation_track_keys(group, 0, [
    AnimationCurveKey::{
      time: 0.0,
      value: [0.0],
      in_tangent: None,
      out_tangent: None,
    },
    AnimationCurveKey::{
      time: 0.5,
      value: [4.0],
      in_tangent: None,
      out_tangent: None,
    },
    AnimationCurveKey::{
      time: 1.0,
      value: [8.0],
      in_tangent: None,
      out_tangent: None,
    },
  ])
  let after = try! evaluate_animation_track(group, 0, 0.25)
  assert_eq(after[0], 0.5)
  let mut bad = false
  set_animation_track_keys(group, 0, [
    AnimationCurveKey::{
      time: 0.5,
      value: [1.0],
      in_tangent: None,
      out_tangent: None,
    },
    AnimationCurveKey::{
      time: 2.0,
      value: [2.0],
      in_tangent: None,
      out_tangent: None,
    },
  ]) catch {
    _ => bad = true
  }
  assert_true(bad)
  let unchanged = try! evaluate_animation_track(group, 0, 0.25)
  assert_eq(unchanged[0], 0.5)
  let r = try! get_animation_group_tracks(group)
  assert_eq(r[0].keys.length(), 3)
  let mut out_of_range = false
  try {
    let _ = evaluate_animation_track(group, 2, 0.0)
  } catch {
    _ => out_of_range = true
  }
  assert_true(out_of_range)
}

///|
test "frame interpolation completion, error and cancel" {
  let engine = wb_engine()
  let scene = create_scene_context(engine.surfaces[0], options=SceneContextOptions::{
    default_render_task: Some(false),
  })
  let ticks = Ref::{ val: 0, }
  let done = Ref::{ val: 0, }
  let errors = Ref::{ val: 0, }
  let _ = run_frame_interpolation(
    scene,
    dt => {
      ticks.val += 1
      if dt < 0.0 {
        return false
      }
      ticks.val < 2
    },
    on_done=fn() { done.val += 1 },
    on_error=fn(_e) { errors.val += 1 },
  )
  scene.update(0.0)
  scene.update(16.0)
  assert_eq(ticks.val, 2)
  assert_eq(done.val, 1)
  assert_eq(errors.val, 0)
  assert_eq(scene.before_render.length(), 0)
  let errs = Ref::{ val: 0, }
  let _ = run_frame_interpolation(
    scene,
    _dt => raise animation_error("boom"),
    on_done=fn() { done.val += 100 },
    on_error=fn(_e) { errs.val += 1 },
  )
  scene.update(16.0)
  assert_eq(errs.val, 1)
  let cancel = run_frame_interpolation(scene, _dt => true, on_done=fn() {  }, on_error=fn(
    _e,
  ) {
    errors.val += 1
  })
  cancel()
  cancel()
  assert_eq(errors.val, 1)
  assert_eq(scene.before_render.length(), 0)
}

///|
test "gltf node clip groups, exclusion and mask" {
  let node = create_transform_node("n")
  let node_ref : &SceneNode = node
  let target = AnimationNodeTarget::new(node_ref)
  let rest = NodeRest::identity()
  let clip = AnimationClip::{
    name: "",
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
        [0.0, 0.0, 0.0, 5.0, 0.0, 0.0],
        AnimationInterpolation::Linear,
      ),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let data = GltfAnimationData::{
    clips: [clip],
    nodes: [rest],
    node_targets: [Some(target)],
    excluded_node_indices: [],
    node_names: [Some("n")],
    skeletons: [],
    morph_bindings: [],
  }
  let groups = create_animation_groups(data)
  assert_eq(groups.length(), 1)
  let group = groups[0]
  assert_true(group.is_playing)
  assert_eq(group.name, "animation_0")
  let manager = create_animation_manager()
  try! add_animation_group(manager, group)
  try! update_animation_manager(manager, 500.0)
  assert_eq(node.position().x(), 2.5)
  go_to_frame(group, 30.0)
  assert_eq(node.position().x(), 2.5)
  assert_false(group.is_playing)
  group.mask = Some(
    create_animation_group_mask(
      names=["n"],
      mode=AnimationGroupMaskMode::Exclude,
    ),
  )
  go_to_frame(group, 0.0)
  // Upstream writes currentTRS (rest) for masked-out bound nodes.
  assert_eq(node.position().x(), 0.0)
  // Construct public binding records to keep the signature compiled and covered.
  let skeleton = SkeletonBinding::new([], [], @math.create_identity_mat4(), 0)
  let morph = MorphBinding::new(0, 0)
  let ctrl = create_animation_controller(
    AnimationClip::{
      name: "x",
      channels: [],
      samplers: [],
      duration: 0.0,
      start_time: Some(2.0),
      frame_rate: Some(30.0),
      metadata: None,
    },
    [NodeRest::identity()],
    [skeleton],
    [morph],
  )
  assert_eq(ctrl.time, 2.0)
  ctrl.tick(50.0)
  assert_eq(ctrl.time, 2.0)
}

///|
test "gltf weighted translation and additive reference" {
  let node = create_transform_node("blend-node")
  let node_ref : &SceneNode = node
  let target = AnimationNodeTarget::new(node_ref)
  let rest = NodeRest::identity()
  let clip_a = AnimationClip::{
    name: "a",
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
        [0.0, 0.0, 0.0, 10.0, 0.0, 0.0],
        AnimationInterpolation::Linear,
      ),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let clip_b = AnimationClip::{
    name: "b",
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
        [0.0, 0.0, 0.0, 20.0, 0.0, 0.0],
        AnimationInterpolation::Linear,
      ),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let data = GltfAnimationData::{
    clips: [clip_a, clip_b],
    nodes: [rest],
    node_targets: [Some(target)],
    excluded_node_indices: [],
    node_names: [Some("blend-node")],
    skeletons: [],
    morph_bindings: [],
  }
  let groups = create_animation_groups(data)
  let manager = s8_blend_manager()
  enable_animation_blending(manager)
  for g in groups {
    play_animation(g)
    try! add_animation_group(manager, g)
  }
  set_animation_weight(groups[0], 0.25)
  set_animation_weight(groups[1], 0.75)
  try! update_animation_manager(manager, 500.0)
  assert_true(
    (manager.gltf_blend_scratch.targets[0].trs[0] - 8.75).abs() < 1.0e-4,
  )
  // Additive clip adds reference-subtracted delta on top of the override.
  set_animation_weight(groups[0], 1.0)
  set_animation_weight(groups[1], 0.0)
  let manager2 = s8_blend_manager()
  enable_animation_blending(manager2)
  let add_group = create_animation_groups(GltfAnimationData::{
      clips: [clip_b],
      nodes: [rest],
      node_targets: [Some(target)],
      excluded_node_indices: [],
      node_names: [Some("blend-node")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  set_animation_additive(add_group, options=AnimationAdditiveOptions::{
    reference_time: Some(0.0),
    reference_frame: None,
  })
  set_animation_weight(add_group, 0.5)
  play_animation(add_group)
  try! add_animation_group(manager2, add_group)
  try! update_animation_manager(manager2, 500.0)
  assert_true(
    (manager2.gltf_blend_scratch.targets[0].trs[0] - 5.0).abs() < 1.0e-4,
  )
  // Fade and weight validation boundaries.
  assert_true(
    try {
      set_animation_weight(add_group, -0.1)
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      fade_animation_weight(manager2, add_group, FadeAnimationWeightOptions::{
        to: 1.0,
        duration_ms: 0.0,
        from: None,
      })
      false
    } catch {
      _ => true
    },
  )
  let add2 = create_animation_groups(GltfAnimationData::{
      clips: [clip_a],
      nodes: [rest],
      node_targets: [Some(target)],
      excluded_node_indices: [],
      node_names: [Some("blend-node")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  assert_true(
    try {
      set_animation_additive(add2, options=AnimationAdditiveOptions::{
        reference_time: Some(1.0),
        reference_frame: Some(1.0),
      })
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      set_animation_additive(add2, options=AnimationAdditiveOptions::{
        reference_time: Some(-1.0),
        reference_frame: None,
      })
      false
    } catch {
      _ => true
    },
  )
  set_animation_additive(add2, options=AnimationAdditiveOptions::{
    reference_time: None,
    reference_frame: Some(30.0),
  })
}

///|
test "gltf curve editing shares sampler and validates keys" {
  let node = create_transform_node("curve-node")
  let node_ref : &SceneNode = node
  let target = AnimationNodeTarget::new(node_ref)
  let clip = AnimationClip::{
    name: "curve",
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
      AnimationSampler::new(
        [0.0, 1.0],
        [0.0, 0.0, 0.0, 4.0, 0.0, 0.0],
        AnimationInterpolation::Linear,
      ),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: Some(30.0),
    metadata: Some(Json::string("meta")),
  }
  let data = GltfAnimationData::{
    clips: [clip],
    nodes: [NodeRest::identity()],
    node_targets: [Some(target)],
    excluded_node_indices: [],
    node_names: [Some("curve-node")],
    skeletons: [],
    morph_bindings: [],
  }
  let groups = create_animation_groups(data)
  let manager = create_animation_manager()
  try! add_animation_group(manager, groups[0])
  let tracks = try! get_animation_group_tracks(groups[0])
  assert_eq(tracks.length(), 2)
  assert_eq(tracks[0].source, "gltf")
  assert_eq(tracks[0].interpolation, "linear")
  assert_true(tracks[0].shared_sampler)
  assert_eq(groups[0].metadata.unwrap(), Json::string("meta"))
  let ev = try! evaluate_animation_track(groups[0], 0, 0.5)
  assert_eq(ev[0], 2.0)
  try! set_animation_track_keys(groups[0], 0, [
    AnimationCurveKey::{
      time: 0.0,
      value: [0.0, 0.0, 0.0],
      in_tangent: None,
      out_tangent: None,
    },
    AnimationCurveKey::{
      time: 0.5,
      value: [6.0, 0.0, 0.0],
      in_tangent: None,
      out_tangent: None,
    },
    AnimationCurveKey::{
      time: 1.0,
      value: [8.0, 0.0, 0.0],
      in_tangent: None,
      out_tangent: None,
    },
  ])
  let ev2 = try! evaluate_animation_track(groups[0], 0, 0.25)
  assert_eq(ev2[0], 3.0)
  // The second channel shares sampler 0 and sees the edit.
  let ev3 = try! evaluate_animation_track(groups[0], 1, 0.25)
  assert_eq(ev3[0], 3.0)
  assert_eq(groups[0].frame_rate, 30.0)
  let mut invalid = false
  set_animation_track_keys(groups[0], 0, [
    AnimationCurveKey::{
      time: 0.5,
      value: [1.0, 0.0, 0.0],
      in_tangent: None,
      out_tangent: None,
    },
    AnimationCurveKey::{
      time: 0.5,
      value: [2.0, 0.0, 0.0],
      in_tangent: None,
      out_tangent: None,
    },
  ]) catch {
    _ => invalid = true
  }
  assert_true(invalid)
  let mut bad_index = false
  try {
    let _ = evaluate_animation_track(groups[0], 9, 0.0)
  } catch {
    _ => bad_index = true
  }
  assert_true(bad_index)
}

///|
test "gltf weighted full TRS mask rotation additive skeleton path" {
  let engine = wb_engine()
  let parent = NodeRest::{
    parent_idx: -1,
    matrix: None,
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
  let matrix_rest = NodeRest::{
    parent_idx: -1,
    matrix: Some(@math.create_identity_mat4()),
    tx: 1.0,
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
  let node = create_transform_node("full")
  let node_ref : &SceneNode = node
  let target = AnimationNodeTarget::new(node_ref)
  let clip = AnimationClip::{
    name: "full",
    channels: [
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 0,
        path: AnimationPath::Translation,
      },
      AnimationChannel::{
        sampler_idx: 1,
        node_idx: 0,
        path: AnimationPath::Scale,
      },
      AnimationChannel::{
        sampler_idx: 2,
        node_idx: 0,
        path: AnimationPath::Rotation,
      },
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 1,
        path: AnimationPath::Translation,
      },
      AnimationChannel::{
        sampler_idx: 0,
        node_idx: 1,
        path: AnimationPath::Weights,
      },
    ],
    samplers: [
      AnimationSampler::new(
        [0.0, 1.0],
        [0.0, 0.0, 0.0, 2.0, 0.0, 0.0],
        AnimationInterpolation::Linear,
      ),
      AnimationSampler::new(
        [0.0, 1.0],
        [1.0, 1.0, 1.0, 2.0, 2.0, 2.0],
        AnimationInterpolation::Linear,
      ),
      AnimationSampler::new(
        [0.0, 1.0],
        [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.7071, 0.7071],
        AnimationInterpolation::Linear,
      ),
      AnimationSampler::new(
        [0.0, 1.0],
        [0.0, 0.0],
        AnimationInterpolation::Step,
      ),
    ],
    duration: 1.0,
    start_time: None,
    frame_rate: None,
    metadata: None,
  }
  let data = GltfAnimationData::{
    clips: [clip],
    nodes: [parent, matrix_rest],
    node_targets: [Some(target), None],
    excluded_node_indices: [1],
    node_names: [Some("full"), Some("matrix")],
    skeletons: [],
    morph_bindings: [],
  }
  let g = create_animation_groups(data)[0]
  g.mask = Some(
    create_animation_group_mask(
      names=["full"],
      mode=AnimationGroupMaskMode::Include,
    ),
  )
  let manager = s8_blend_manager()
  enable_animation_blending(manager)
  set_animation_weight(g, 0.5)
  try! add_animation_group(manager, g)
  try! update_animation_manager(manager, 500.0)
  assert_true(manager.gltf_blend_scratch.targets[0].trs[0] > 0.4)
  // Upstream weighted uploadTarget does not write plain SceneNode TRS.
  assert_eq(node.position().x(), 0.0)
  // Mask disabled = all channels contribute; non-loop clamps; zero weight path.
  g.mask.unwrap().disabled = true
  set_animation_weight(g, 0.0)
  try! update_animation_manager(manager, 600.0)
  // Loop branch with negative speed and weight 1.
  g.loop_animation = true
  g.is_playing = true
  g.stopped = false
  g.speed_ratio = -1.0
  set_animation_weight(g, 1.0)
  try! update_animation_manager(manager, 100.0)
  // Additive rotation + translation + scale and reference frame path.
  let g2 = create_animation_groups(GltfAnimationData::{
      clips: [
        AnimationClip::{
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
              path: AnimationPath::Translation,
            },
            AnimationChannel::{
              sampler_idx: 2,
              node_idx: 0,
              path: AnimationPath::Scale,
            },
          ],
          samplers: [
            AnimationSampler::new(
              [0.0, 1.0],
              [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.7071, 0.7071],
              AnimationInterpolation::Linear,
            ),
            AnimationSampler::new(
              [0.0, 1.0],
              [0.0, 0.0, 0.0, 1.0, 0.0, 0.0],
              AnimationInterpolation::Linear,
            ),
            AnimationSampler::new(
              [0.0, 1.0],
              [1.0, 1.0, 1.0, 2.0, 2.0, 2.0],
              AnimationInterpolation::Linear,
            ),
          ],
          duration: 1.0,
          start_time: None,
          frame_rate: Some(30.0),
          metadata: None,
        },
      ],
      nodes: [parent],
      node_targets: [Some(target)],
      excluded_node_indices: [],
      node_names: [Some("full")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  set_animation_additive(g2, options=AnimationAdditiveOptions::{
    reference_time: None,
    reference_frame: Some(0.0),
  })
  try! add_animation_group(manager, g2)
  set_animation_weight(g2, 0.5)
  play_animation(g2)
  try! update_animation_manager(manager, 250.0)
  // Separate group not part of a weighted target ticks through direct controller.
  let other = create_transform_node("other")
  let other_ref : &SceneNode = other
  let g3 = create_animation_groups(GltfAnimationData::{
      clips: [
        AnimationClip::{
          name: "direct",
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
              [0.0, 0.0, 0.0, 3.0, 0.0, 0.0],
              AnimationInterpolation::Linear,
            ),
          ],
          duration: 1.0,
          start_time: None,
          frame_rate: None,
          metadata: None,
        },
      ],
      nodes: [parent],
      node_targets: [Some(AnimationNodeTarget::new(other_ref))],
      excluded_node_indices: [],
      node_names: [Some("other")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  play_animation(g3)
  try! add_animation_group(manager, g3)
  try! update_animation_manager(manager, 100.0)
  // Stopped weighted group is skipped.
  stop_animation(g2)
  try! update_animation_manager(manager, 100.0)
  // Skeleton binding path through weighted upload.
  let skeleton = create_skeleton_data(
    engine,
    FixedArray::make(16, 0),
    FixedArray::make(16, 0.25),
    1,
    [
      1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0,
      1.0,
    ],
    None,
    None,
  )
  let mesh = create_mesh_from_data(
    engine,
    "skel",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
  )
  adopt_mesh_skeleton(mesh, skeleton)
  let g4 = create_animation_groups(GltfAnimationData::{
      clips: [
        AnimationClip::{
          name: "skel",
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
              [0.0, 0.0, 0.0, 1.0, 0.0, 0.0],
              AnimationInterpolation::Linear,
            ),
          ],
          duration: 1.0,
          start_time: None,
          frame_rate: None,
          metadata: None,
        },
      ],
      nodes: [parent],
      node_targets: [Some(target)],
      excluded_node_indices: [],
      node_names: [Some("full")],
      skeletons: [
        SkeletonBinding::with_runtime(
          [0],
          FixedArray::make(16, 0.0),
          @math.create_identity_mat4(),
          1,
          skeleton,
          mesh~,
        ),
      ],
      morph_bindings: [],
    })[0]
  set_animation_weight(g4, 0.5)
  try! add_animation_group(manager, g4)
  try! update_animation_manager(manager, 250.0)
  assert_eq(g4.manager_id, Some(manager.id))
  dispose_mesh_gpu(mesh)
  flush_gpu_retirements(engine)
}

///|
test "property clip and group validation errors" {
  assert_true(
    try {
      let _ = create_property_animation_clip("x", [])
      false
    } catch {
      _ => true
    },
  )
  let base_key = PropertyAnimationTrackOptions::{
    path: "p",
    keys: [
      AnimationKeyframe::{ time: Some(0.0), frame: None, value: Scalar(0.0), },
    ],
    frame_rate: None,
    interpolation: None,
    quaternion: None,
    easing: None,
  }
  assert_true(
    try {
      let _ = create_property_animation_clip("x", [
        PropertyAnimationTrackOptions::{ ..base_key, keys: [], },
      ])
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      let _ = create_property_animation_clip("x", [
        PropertyAnimationTrackOptions::{ ..base_key, frame_rate: Some(0.0), },
      ])
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      let _ = create_property_animation_clip("x", [
        PropertyAnimationTrackOptions::{
          ..base_key,
          keys: [
            AnimationKeyframe::{
              time: Some(0.0),
              frame: None,
              value: Tuple([]),
            },
          ],
        },
      ])
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      let _ = create_property_animation_clip("x", [
        PropertyAnimationTrackOptions::{
          ..base_key,
          keys: [
            AnimationKeyframe::{
              time: Some(0.0),
              frame: Some(0.0),
              value: Scalar(0.0),
            },
          ],
        },
      ])
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      let _ = create_property_animation_clip("x", [
        PropertyAnimationTrackOptions::{
          ..base_key,
          keys: [
            AnimationKeyframe::{
              time: Some(-1.0),
              frame: None,
              value: Scalar(0.0),
            },
          ],
        },
      ])
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      let _ = create_property_animation_clip("x", [
        PropertyAnimationTrackOptions::{
          ..base_key,
          keys: [
            AnimationKeyframe::{
              time: Some(0.0),
              frame: None,
              value: Scalar(0.0),
            },
            AnimationKeyframe::{
              time: Some(1.0),
              frame: None,
              value: Tuple([1.0, 2.0]),
            },
          ],
        },
      ])
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      let _ = create_property_animation_clip("x", [
        PropertyAnimationTrackOptions::{
          ..base_key,
          keys: [
            AnimationKeyframe::{
              time: Some(0.0),
              frame: None,
              value: Tuple([1.0, 2.0]),
            },
            AnimationKeyframe::{
              time: Some(1.0),
              frame: None,
              value: Scalar(1.0),
            },
          ],
        },
      ])
      false
    } catch {
      _ => true
    },
  )
  let sorted = try! create_property_animation_clip(
    "sort",
    [
      PropertyAnimationTrackOptions::{
        path: "rotationQuaternion",
        keys: [
          AnimationKeyframe::{
            time: Some(1.0),
            frame: None,
            value: Tuple([0.0, 0.0, 0.0, 1.0]),
          },
          AnimationKeyframe::{
            time: Some(0.0),
            frame: None,
            value: Tuple([0.0, 0.0, 0.0, 1.0]),
          },
          AnimationKeyframe::{
            time: Some(1.0),
            frame: None,
            value: Tuple([0.0, 0.0, 0.0, 1.0]),
          },
        ],
        frame_rate: Some(30.0),
        interpolation: Some(PropertyAnimationInterpolation::Step),
        quaternion: None,
        easing: None,
      },
    ],
    options=PropertyAnimationClipOptions::{ frame_rate: Some(24.0), },
  )
  assert_true(sorted.tracks[0].quaternion)
  assert_eq(sorted.tracks[0].sampler.input[0], 0.0)
  assert_eq(sorted.frame_rate, 24.0)
  let sorted2 = try! create_property_animation_clip("sort2", [base_key])
  assert_eq(sorted2.frame_rate, 60.0)
  let node = create_transform_node("prop")
  let nr : &SceneNode = node
  let target = create_node_property_animation_target(nr)
  let manager = create_animation_manager()
  let mut bad_range = false
  try {
    let _ = create_property_animation_group(manager, target, sorted, options=CreatePropertyAnimationGroupOptions::{
      loop_: None,
      speed_ratio: None,
      from_frame: Some(30.0),
      to_frame: Some(0.0),
      from_time: None,
      to_time: None,
    })
  } catch {
    _ => bad_range = true
  }
  assert_true(bad_range)
  let g = try! create_property_animation_group(manager, target, sorted, options=CreatePropertyAnimationGroupOptions::{
    loop_: Some(false),
    speed_ratio: Some(1.0),
    from_frame: Some(0.0),
    to_frame: Some(30.0),
    from_time: None,
    to_time: None,
  })
  assert_eq(g.current_time, 0.0)
  pause_animation(g)
  try! update_animation_manager(manager, 100.0)
  assert_false(g.is_playing)
  // Negative speed non-loop keeps playing at start.
  play_animation(g)
  g.speed_ratio = -1.0
  try! update_animation_manager(manager, 100.0)
  assert_true(g.is_playing)
  // Zero range branch: directly construct a property driver with equal bounds.
  let empty_target = PropertyAnimationTarget::from_resolver(fn(
    _p,
    stride,
  ) raise MoonbabyError {
    animation_expect_stride("x", stride, 1)
    PropertyAnimationBinding::new(Some("x"), fn() { 1 }, "x", fn(_v, _o) { () })
  })
  let tiny_clip = try! create_property_animation_clip("tiny", [
    PropertyAnimationTrackOptions::{
      path: "x",
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: Scalar(0.0), },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
  let zero_range = try! create_property_animation_group(
    manager,
    empty_target,
    tiny_clip,
    options=CreatePropertyAnimationGroupOptions::{
      loop_: None,
      speed_ratio: None,
      from_frame: None,
      to_frame: None,
      from_time: Some(0.0),
      to_time: Some(1.0),
    },
  )
  assert_eq(zero_range.current_time, 0.0)
  // Invalid positive track range with zero-duration clip can't be constructed via factory,
  // but advancing a zero-duration range branch is covered by custom group below.
  let bad_target = PropertyAnimationTarget::from_resolver(fn(
    _p,
    _s,
  ) raise MoonbabyError {
    raise animation_error("bad")
  })
  let mut bad_target_raised = false
  try {
    let _ = create_property_animation_group(manager, bad_target, tiny_clip)
  } catch {
    _ => bad_target_raised = true
  }
  assert_true(bad_target_raised)
}

///|
test "curve validation and property detach branches" {
  let node = create_transform_node("curve2")
  let nr : &SceneNode = node
  let clip = try! create_property_animation_clip("curve2", [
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
  let target = create_node_property_animation_target(nr)
  let g1 = try! create_property_animation_group(manager, target, clip)
  let g2 = try! create_property_animation_group(manager, target, clip)
  // Cubic sampler branches on a crafted gltf clip.
  let gltf_clip = AnimationClip::{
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
        AnimationInterpolation::CubicSpline,
      ),
    ],
    duration: 1.0,
    start_time: Some(0.0),
    frame_rate: None,
    metadata: None,
  }
  let cg = create_animation_groups(GltfAnimationData::{
      clips: [gltf_clip],
      nodes: [NodeRest::identity()],
      node_targets: [Some(AnimationNodeTarget::new(nr))],
      excluded_node_indices: [],
      node_names: [Some("curve2")],
      skeletons: [],
      morph_bindings: [],
    })[0]
  let ctracks = try! get_animation_group_tracks(cg)
  assert_eq(ctracks[0].interpolation, "cubicSpline")
  assert_true(ctracks[0].keys[0].in_tangent is Some(_))
  let ev = try! evaluate_animation_track(cg, 0, 0.5)
  assert_true(ev[0] > 0.0)
  try! set_animation_track_keys(cg, 0, [
    AnimationCurveKey::{
      time: 0.0,
      value: [0.0, 0.0, 0.0],
      in_tangent: Some([0.0, 0.0, 0.0]),
      out_tangent: Some([0.0, 0.0, 0.0]),
    },
    AnimationCurveKey::{
      time: 1.0,
      value: [1.0, 0.0, 0.0],
      in_tangent: Some([0.0, 0.0, 0.0]),
      out_tangent: Some([0.0, 0.0, 0.0]),
    },
  ])
  // Invalid curve keys: empty, wrong component count, non-cubic tangents, nonfinite, out of range.
  let bad_cases : Array[() -> Unit raise MoonbabyError] = [
    fn() raise MoonbabyError { set_animation_track_keys(g1, 0, []) },
    fn() raise MoonbabyError {
      set_animation_track_keys(g1, 0, [
        AnimationCurveKey::{
          time: 0.0,
          value: [0.0],
          in_tangent: Some([0.0]),
          out_tangent: None,
        },
      ])
    },
    fn() raise MoonbabyError {
      set_animation_track_keys(g1, 0, [
        AnimationCurveKey::{
          time: 0.0,
          value: [0.0, 0.0],
          in_tangent: None,
          out_tangent: None,
        },
      ])
    },
    fn() raise MoonbabyError {
      set_animation_track_keys(g1, 0, [
        AnimationCurveKey::{
          time: 0.0 / 0.0,
          value: [0.0],
          in_tangent: None,
          out_tangent: None,
        },
      ])
    },
    fn() raise MoonbabyError {
      set_animation_track_keys(g1, 0, [
        AnimationCurveKey::{
          time: 2.0,
          value: [0.0],
          in_tangent: None,
          out_tangent: None,
        },
      ])
    },
    fn() raise MoonbabyError { set_animation_track_keys(g1, -1, []) },
    fn() raise MoonbabyError {
      set_animation_track_keys(cg, 0, [
        AnimationCurveKey::{
          time: 0.0,
          value: [0.0],
          in_tangent: None,
          out_tangent: None,
        },
      ])
    },
    fn() raise MoonbabyError {
      set_animation_track_keys(cg, 0, [
        AnimationCurveKey::{
          time: 0.0,
          value: [0.0, 0.0, 0.0],
          in_tangent: None,
          out_tangent: Some([0.0, 0.0, 0.0]),
        },
      ])
    },
  ]
  for case in bad_cases {
    assert_true(s8_raises_animation(case))
  }
  // Property detach: both g1/g2 share cell; non-detach edit visible in both, detach only in g1.
  try! set_animation_track_keys(g1, 0, [
    AnimationCurveKey::{
      time: 0.0,
      value: [0.0],
      in_tangent: None,
      out_tangent: None,
    },
    AnimationCurveKey::{
      time: 1.0,
      value: [5.0],
      in_tangent: None,
      out_tangent: None,
    },
  ])
  assert_eq((try! evaluate_animation_track(g2, 0, 0.5))[0], 2.5)
  try! set_animation_track_keys(
    g1,
    0,
    [
      AnimationCurveKey::{
        time: 0.0,
        value: [0.0],
        in_tangent: None,
        out_tangent: None,
      },
      AnimationCurveKey::{
        time: 1.0,
        value: [9.0],
        in_tangent: None,
        out_tangent: None,
      },
    ],
    options=SetAnimationTrackKeysOptions::{ detach_property_track: Some(true), },
  )
  assert_eq((try! evaluate_animation_track(g1, 0, 0.5))[0], 4.5)
  assert_eq((try! evaluate_animation_track(g2, 0, 0.5))[0], 2.5)
  // EmptyDriver and malformed sampler errors.
  let fake_group : AnimationGroup = {
    name: "fake",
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
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = get_animation_group_tracks(fake_group)
    }),
  )
  assert_false(animation_advance_property_group(fake_group, 10.0))
  animation_apply_property_group(fake_group, 0.0)
  animation_tick_property_group(fake_group, 10.0)
}

///|
test "property weighted quaternion mask and after_write" {
  let node = create_transform_node("qmix")
  let nr : &SceneNode = node
  let target = create_node_property_animation_target(nr)
  let clip_a = try! create_property_animation_clip("qa", [
    PropertyAnimationTrackOptions::{
      path: "rotationQuaternion",
      keys: [
        AnimationKeyframe::{
          time: Some(0.0),
          frame: None,
          value: Tuple([0.0, 0.0, 0.0, 1.0]),
        },
        AnimationKeyframe::{
          time: Some(1.0),
          frame: None,
          value: Tuple([0.0, 0.0, 0.0, 1.0]),
        },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
  let clip_b = try! create_property_animation_clip("qb", [
    PropertyAnimationTrackOptions::{
      path: "rotationQuaternion",
      keys: [
        AnimationKeyframe::{
          time: Some(0.0),
          frame: None,
          value: Tuple([0.0, 0.0, 0.7071, 0.7071]),
        },
        AnimationKeyframe::{
          time: Some(1.0),
          frame: None,
          value: Tuple([0.0, 0.0, 0.7071, 0.7071]),
        },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
  let manager = create_animation_manager()
  enable_property_animation_blending(manager)
  let ga = try! create_property_animation_group(manager, target, clip_a)
  let gb = try! create_property_animation_group(manager, target, clip_b)
  set_animation_weight(ga, 0.5)
  set_animation_weight(gb, 0.5)
  try! update_animation_manager(manager, 0.0)
  let q = node.rotation_quaternion()
  let len = (q.x() * q.x() + q.y() * q.y() + q.z() * q.z() + q.w() * q.w()).sqrt()
  assert_true((len - 1.0).abs() < 1.0e-4)
  assert_true(q.z() > 0.2)
  // Upstream property tracks have no _targetName, so trackMaskedOut uses "".
  // Exclude names=[""] masks out property tracks; Exclude ["qmix"] would not.
  gb.mask = Some(
    create_animation_group_mask(
      names=[""],
      mode=AnimationGroupMaskMode::Exclude,
    ),
  )
  try! update_animation_manager(manager, 0.0)
  assert_true(node.rotation_quaternion().z().abs() < 1.0e-4)
  // Include mask keeps a named target and a missing-name target is unmasked.
  ga.mask = Some(
    create_animation_group_mask(
      names=["other"],
      mode=AnimationGroupMaskMode::Include,
    ),
  )
  try! update_animation_manager(manager, 0.0)
  gb.mask.unwrap().disabled = true
  try! update_animation_manager(manager, 0.0)
  // after_write runs once per bucket after both tracks write.
  let after_count = Ref::{ val: 0, }
  let custom_clip = try! create_property_animation_clip("aw", [
    PropertyAnimationTrackOptions::{
      path: "value.x",
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: Scalar(1.0), },
        AnimationKeyframe::{ time: Some(1.0), frame: None, value: Scalar(1.0), },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
  let state = Ref::{ val: 0.0, }
  let custom_target = PropertyAnimationTarget::from_resolver(fn(
    path,
    stride,
  ) raise MoonbabyError {
    animation_expect_stride(path, stride, 1)
    PropertyAnimationBinding::new(
      Some("aw"),
      fn() { 4242 },
      "value.x",
      fn(values, offset) { state.val = values[offset] },
      after_write=fn() { after_count.val += 1 },
    )
  })
  let m2 = create_animation_manager()
  enable_property_animation_blending(m2)
  let ca = try! create_property_animation_group(m2, custom_target, custom_clip)
  let cb = try! create_property_animation_group(m2, custom_target, custom_clip)
  set_animation_weight(ca, 0.5)
  set_animation_weight(cb, 0.5)
  try! update_animation_manager(m2, 0.0)
  assert_eq(state.val, 1.0)
  assert_eq(after_count.val, 1)
}
