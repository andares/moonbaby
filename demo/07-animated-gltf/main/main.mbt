// demo/07-animated-gltf — S8 animation core showcase.

///|
extern "js" fn js_bind_canvas_click(
  canvas : @js.JsValue,
  cb : (Double, Double) -> Unit,
) -> Unit =
  #|(c, cb) => {
  #|  if (!c || typeof c.addEventListener !== 'function') return;
  #|  c.addEventListener('click', (e) => {
  #|    const r = c.getBoundingClientRect();
  #|    cb(e.clientX - r.left, e.clientY - r.top);
  #|  });
  #|}

///|
extern "js" fn js_canvas_css_center_x(canvas : @js.JsValue) -> Double =
  #|(c) => (c ? c.clientWidth * 0.5 : 0);

///|
extern "js" fn js_canvas_css_center_y(canvas : @js.JsValue) -> Double =
  #|(c) => (c ? c.clientHeight * 0.5 : 0);

///|

///|
let stdskel_stage : Ref[String] = Ref::{ val: "init", }

///|
let stdskel_errors : Ref[Int32] = Ref::{ val: 0, }

///|
priv struct DemoCustom {
  mut value : Double
  id : Int32
}

///|
fn custom_property_target(state : DemoCustom) -> @core.PropertyAnimationTarget {
  @core.PropertyAnimationTarget::from_resolver(fn(
    path,
    stride,
  ) raise @core.MoonbabyError {
    if path != "value" {
      raise @core.MoonbabyError::gpu(
        @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, "custom path invalid"),
      )
    }
    if stride != 1 {
      raise @core.MoonbabyError::gpu(
        @gpu.GpuError::new(
          @gpu.GpuErrorKind::Validation,
          "custom stride must be 1",
        ),
      )
    }
    @core.PropertyAnimationBinding::new(
      Some("custom"),
      fn() { state.id },
      path,
      fn(values, offset) { state.value = values[offset] },
    )
  })
}

///|
fn build_scene(
  engine : @core.EngineContext,
  shadow_ref : Ref[@core.ShadowGenerator?],
) -> (@core.SceneContext, @core.ArcRotateCamera) {
  let scene = @core.create_scene_context(engine.surfaces[0])
  scene.set_clear_color(@gpu.Color::new(0.08, 0.10, 0.15, a=1.0))
  let camera = @core.create_arc_rotate_camera(1.35, 1.18, 6.2, @math.Vec3::{
    x: 0.2,
    y: 0.35,
    z: 0.0,
  })
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  let dir = @core.create_directional_light(
    { x: 0.45, y: -1.0, z: 0.35, },
    intensity=1.3,
  )
  dir.position().set(-4.5, 10.0, -3.5)
  let sg = @core.create_pcf_directional_shadow_generator(
    engine,
    dir,
    cfg=@core.PcfDirectionalShadowGeneratorConfig::new(map_size=256),
  )
  dir.set_shadow_generator(Some(sg))
  try! @core.add_to_scene(
    scene,
    @core.SceneEntity::Light(@core.Light::Directional(dir)),
  )
  try! @core.add_to_scene(scene, @core.SceneEntity::Shadow(sg))
  shadow_ref.val = Some(sg)
  let hemi = @core.create_hemispheric_light(
    direction={ x: 0.0, y: 1.0, z: 0.0, },
    intensity=0.35,
  )
  try! @core.add_to_scene(scene, hemi.as_entity())
  let ground = @core.create_ground(
    engine,
    options=@mesh.GroundOptions::new(width=14.0, height=14.0, subdivisions=4),
  )
  ground.position().set(0.0, -1.2, 0.0)
  let ground_mat = @material.create_standard_material()
  ground_mat.diffuse_color = @math.Color3::{ r: 0.32, g: 0.36, b: 0.44, }
  ground_mat.specular_color = @math.Color3::{ r: 0.15, g: 0.15, b: 0.15, }
  ground.set_material(@material.Material::Standard(ground_mat))
  ground.set_receive_shadows(true)
  try! @core.add_to_scene(scene, ground.as_entity())
  (scene, camera)
}

///|
fn rig_pose_summary(
  groups : Array[@core.AnimationGroup],
  skinned : @core.Mesh?,
  morph : @core.Mesh?,
) -> String {
  let mut s = "groups=" + groups.length().to_string()
  match skinned {
    Some(mesh) =>
      match mesh.skeleton() {
        Some(skeleton) =>
          s += ",bones=" +
            skeleton.bone_count().to_string() +
            (if skeleton.has_eight_influences() { "(8)" } else { "(4)" }) +
            ",deformV=" +
            mesh.deformation_version().to_string()
        None => ()
      }
    None => ()
  }
  match morph {
    Some(mesh) =>
      match mesh.morph_targets() {
        Some(m) =>
          s += ",morphs=" +
            m.count.to_string() +
            ",w1=" +
            (if m.weights.length() > 1 {
              m.weights[1].to_string()
            } else {
              "0"
            })
        None => ()
      }
    None => ()
  }
  s
}

///|
fn begin_scene(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  scene : @core.SceneContext,
  camera : @core.ArcRotateCamera,
  hud : @demo.Hud,
  mode : String,
  ok_text : String,
  info : String,
  groups_ref : Ref[Array[@core.AnimationGroup]],
  skinned_ref : Ref[@core.Mesh?],
  morph_ref : Ref[@core.Mesh?],
  shadow_ref : Ref[@core.ShadowGenerator?],
) -> Unit {
  hud.set("info", info)
  @core.set_environment_blur(scene, 0.0)
  @web.load_hdr_environment(
    scene,
    "/assets/environment/studio_small_09_1k.hdr",
    options=@web.HdrLoadOptions::new(
      face_size=64,
      use_cubemap_skybox=true,
      skip_ground=true,
    ),
    on_done=fn(_env) {
      @core.register_scene_with_shadow_support(
        scene,
        on_done=fn() {
          let _ = @web.attach_control(camera, canvas, scene~)
          let _ = shadow_ref
          hud.attach_capture(engine, scene, ok_text, on_shot=fn(shot) {
            let groups = groups_ref.val
            let frame_text = if groups.length() > 0 {
              let g = groups[0]
              "group=" +
              g.name +
              ",t=" +
              g.current_time.to_string() +
              ",playing=" +
              g.is_playing.to_string()
            } else {
              "no-groups"
            }
            hud.set("frame", frame_text)
            hud.set(
              "pose",
              rig_pose_summary(groups, skinned_ref.val, morph_ref.val),
            )
            hud.set("pixel", shot.pixel(shot.width / 2, shot.height / 2))
            hud.set("rest", shot.projected(camera, 0.0, -1.19, 0.0))
            hud.set("corner", shot.pixel(0, 0))
            hud.set("hash", shot.hash())
            if mode == "std-skel" {
              hud.set(
                "control",
                stdskel_stage.val +
                ",enabled=" +
                @material.standard_skeleton_is_enabled().to_string() +
                ",errors=" +
                stdskel_errors.val.to_string() +
                ",hash=" +
                shot.hash(),
              )
            }
            match shadow_ref.val {
              Some(sg) =>
                hud.set(
                  "shadow",
                  "pcf-dir,skeleton=" +
                  sg.skeleton_shadows_enabled.to_string() +
                  ",morph=" +
                  sg.morph_target_shadows_enabled.to_string() +
                  ",needs=" +
                  sg.needs_render.to_string(),
                )
              None => hud.set("shadow", "pcf-dir,disabled")
            }
            hud.set("lifecycle", "ready")
          })
          if mode == "pick" {
            install_pick_controls(scene, canvas, hud, skinned_ref)
          } else if mode == "property" {
            // Controls are bound by the property setup before this point.
          }
          @web.start_engine(engine)
        },
        on_error=fn(e) { hud.fail(@core.decode_error(e)) },
      )
    },
    on_error=fn(e) { hud.fail(@core.decode_error(e)) },
  )
}

///|
fn install_rig_controls(groups : Array[@core.AnimationGroup]) -> Unit {
  @demo.bind_click("demo07-play-move", fn() {
    if groups.length() > 0 {
      @core.play_animation(groups[0])
    }
  })
  @demo.bind_click("demo07-play-bone", fn() {
    if groups.length() > 1 {
      @core.play_animation(groups[1])
    }
  })
  @demo.bind_click("demo07-play-morph", fn() {
    if groups.length() > 2 {
      @core.play_animation(groups[2])
    }
  })
  @demo.bind_click("demo07-freeze", fn() {
    for group in groups {
      @core.go_to_frame(group, 30.0)
    }
  })
}

///|
fn install_pick_controls(
  scene : @core.SceneContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
  skinned_ref : Ref[@core.Mesh?],
) -> Unit {
  let picker = @picking.create_gpu_picker(scene)
  @picking.enable_detailed_picking(picker)
  hud.set(
    "info",
    "mode=pick,deform=skeleton+morph+thin,detailed=" +
    picker.detailed.to_string(),
  )
  let ignore_first = Ref::{ val: false, }
  let do_pick = fn(x : Double, y : Double) {
    let options : @picking.PickOptions? = if ignore_first.val {
      match skinned_ref.val {
        Some(mesh) =>
          Some(
            @picking.PickOptions::new(ignore=[@picking.PickIgnore::new(mesh)]),
          )
        None => None
      }
    } else {
      None
    }
    @web.pick_async(
      picker,
      x,
      y,
      options?,
      on_done=fn(info) {
        match info.picked_mesh {
          Some(mesh) => {
            let point = match info.picked_point {
              Some(p) =>
                p.x.to_string() + "," + p.y.to_string() + "," + p.z.to_string()
              None => "none"
            }
            let normal = match @picking.get_picked_normal(info) {
              Some(n) =>
                n.x.to_string() + "," + n.y.to_string() + "," + n.z.to_string()
              None => "none"
            }
            let uv = match @picking.get_picked_uv(info) {
              Some(v) => v.x.to_string() + "," + v.y.to_string()
              None => "none"
            }
            hud.set(
              "pick",
              "hit=" +
              info.hit.to_string() +
              ",mesh=" +
              mesh.name() +
              ",face=" +
              info.face_id.to_string() +
              ",bu=" +
              info.bu.to_string() +
              ",bv=" +
              info.bv.to_string() +
              ",thin=" +
              info.thin_instance_index.to_string() +
              ",point=" +
              point +
              ",dist=" +
              info.distance.to_string() +
              ",normal=" +
              normal +
              ",uv=" +
              uv,
            )
          }
          None => hud.set("pick", "hit=false")
        }
      },
      on_error=fn(err) {
        hud.set("pick", "error=" + @core.decode_error(err))
        hud.set("control", "late-callback=" + @core.decode_error(err))
      },
    )
  }
  js_bind_canvas_click(canvas, fn(x, y) { do_pick(x, y) })
  @demo.bind_click("demo07-pick-deform", fn() {
    match skinned_ref.val {
      Some(mesh) => {
        let out = FixedArray::make(3, 0.0)
        let ok = @core.compute_deformed_position_to_ref(mesh, 0, out)
        hud.set(
          "control",
          "deformed=" +
          ok.to_string() +
          ",v0=" +
          out[0].to_string() +
          "," +
          out[1].to_string() +
          "," +
          out[2].to_string(),
        )
      }
      None => ()
    }
  })
  @demo.bind_click("demo07-pick-frame", fn() {
    for group in scene.animation_groups {
      @core.go_to_frame(group, 30.0)
    }
  })
  @demo.bind_click("demo07-pick-ignore", fn() {
    ignore_first.val = !ignore_first.val
    hud.set("pick", "ignore=" + ignore_first.val.to_string())
    do_pick(js_canvas_css_center_x(canvas), js_canvas_css_center_y(canvas))
  })
  @demo.bind_click("demo07-pick-dispose", fn() {
    @picking.dispose_picker(picker)
    do_pick(js_canvas_css_center_x(canvas), js_canvas_css_center_y(canvas))
  })
  let fired = Ref::{ val: false, }
  @core.on_before_render(scene, fn(_delta) {
    if !fired.val {
      fired.val = true
      do_pick(js_canvas_css_center_x(canvas), js_canvas_css_center_y(canvas))
    }
  })
}

///|
fn install_blend_controls(
  manager : @core.AnimationManager,
  groups : Array[@core.AnimationGroup],
  hud : @demo.Hud,
) -> Unit {
  let apply = fn(w : Double) {
    if groups.length() >= 2 {
      try! @core.set_animation_weight(groups[0], w)
      try! @core.set_animation_weight(groups[1], 1.0 - w)
      hud.set(
        "control",
        "weights=" + w.to_string() + "/" + (1.0 - w).to_string(),
      )
    }
  }
  @demo.bind_slider("demo07-weight-slider", fn(v) { apply(v) })
  @demo.bind_click("demo07-blend-low", fn() { apply(0.25) })
  @demo.bind_click("demo07-blend-high", fn() {
    if groups.length() >= 2 {
      try! @core.cross_fade_animation_groups(manager, groups[0], groups[1], @core.CrossFadeAnimationGroupsOptions::{
        duration_ms: 250.0,
        to_weight: Some(0.75),
      })
      hud.set("control", "crossfade=0.25->0.75")
    }
  })
  let masked = Ref::{ val: false, }
  @demo.bind_click("demo07-blend-mask", fn() {
    if groups.length() > 1 {
      masked.val = !masked.val
      groups[1].mask = if masked.val {
        Some(
          @core.create_animation_group_mask(
            names=["Bone1"],
            mode=@core.AnimationGroupMaskMode::Exclude,
          ),
        )
      } else {
        None
      }
      hud.set("control", "mask=Bone1:" + masked.val.to_string())
    }
  })
  @demo.bind_click("demo07-blend-additive", fn() {
    if groups.length() > 1 {
      try! @core.set_animation_additive(groups[1], options=@core.AnimationAdditiveOptions::{
        reference_time: None,
        reference_frame: Some(0.0),
      })
      @core.play_animation(groups[1])
      hud.set("control", "additive=BoneMove,reference=0")
    }
  })
}

///|
fn setup_property_extra(
  engine : @core.EngineContext,
  scene : @core.SceneContext,
  hud : @demo.Hud,
) -> Unit {
  let manager = @core.create_animation_manager()
  @core.enable_property_animation_blending(manager)
  @core.on_before_render(scene, fn(delta) {
    try! @core.update_animation_manager(manager, delta)
  })
  let custom = DemoCustom::{ value: 0.0, id: 9001, }
  let cube = @core.create_box(engine, options=@mesh.BoxOptions::new(size=1.0))
  cube.position().set(-1.8, 0.0, 0.0)
  let mat_props = @material.create_standard_material()
  mat_props.diffuse_color = @math.Color3::{ r: 0.85, g: 0.5, b: 0.25, }
  cube.set_material(@material.Material::Standard(mat_props))
  try! @core.add_to_scene(scene, cube.as_entity())
  let cube_node : &@core.SceneNode = cube
  let node_target = @core.create_node_property_animation_target(cube_node)
  let node_clip = try! @core.create_property_animation_clip("property-node", [
    @core.PropertyAnimationTrackOptions::{
      path: "position.x",
      keys: [
        @core.AnimationKeyframe::{
          time: Some(0.0),
          frame: None,
          value: @core.AnimationKeyframeValue::Scalar(-1.8),
        },
        @core.AnimationKeyframe::{
          time: Some(1.0),
          frame: None,
          value: @core.AnimationKeyframeValue::Scalar(-0.4),
        },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: Some(@core.sine_ease),
    },
    @core.PropertyAnimationTrackOptions::{
      path: "rotationQuaternion.y",
      keys: [
        @core.AnimationKeyframe::{
          time: Some(0.0),
          frame: None,
          value: @core.AnimationKeyframeValue::Scalar(0.0),
        },
        @core.AnimationKeyframe::{
          time: Some(1.0),
          frame: None,
          value: @core.AnimationKeyframeValue::Scalar(0.5),
        },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: Some(@core.quadratic_ease),
    },
  ])
  let node_group = try! @core.create_property_animation_group(
    manager,
    node_target,
    node_clip,
    options=@core.CreatePropertyAnimationGroupOptions::{
      loop_: Some(true),
      speed_ratio: Some(1.0),
      from_frame: None,
      to_frame: None,
      from_time: None,
      to_time: None,
    },
  )
  let mat_target = @core.create_material_property_animation_target(
    @material.Material::Standard(mat_props),
  )
  let mat_clip = try! @core.create_property_animation_clip(
    "property-material",
    [
      @core.PropertyAnimationTrackOptions::{
        path: "emissiveColor",
        keys: [
          @core.AnimationKeyframe::{
            time: Some(0.0),
            frame: None,
            value: @core.AnimationKeyframeValue::Tuple([0.0, 0.0, 0.0]),
          },
          @core.AnimationKeyframe::{
            time: Some(1.0),
            frame: None,
            value: @core.AnimationKeyframeValue::Tuple([0.4, 0.25, 0.1]),
          },
        ],
        frame_rate: None,
        interpolation: None,
        quaternion: None,
        easing: None,
      },
    ],
  )
  let _ = try! @core.create_property_animation_group(
    manager,
    mat_target,
    mat_clip,
    options=@core.CreatePropertyAnimationGroupOptions::{
      loop_: Some(true),
      speed_ratio: Some(1.0),
      from_frame: None,
      to_frame: None,
      from_time: Some(0.5),
      to_time: Some(1.0),
    },
  )
  let camera = scene.camera.unwrap()
  let camera_clip = try! @core.create_property_animation_clip(
    "property-camera",
    [
      @core.PropertyAnimationTrackOptions::{
        path: "alpha",
        keys: [
          @core.AnimationKeyframe::{
            time: Some(0.0),
            frame: None,
            value: @core.AnimationKeyframeValue::Scalar(1.25),
          },
          @core.AnimationKeyframe::{
            time: Some(1.0),
            frame: None,
            value: @core.AnimationKeyframeValue::Scalar(1.45),
          },
        ],
        frame_rate: None,
        interpolation: None,
        quaternion: None,
        easing: None,
      },
    ],
  )
  let _ = try! @core.create_property_animation_group(
    manager,
    @core.create_camera_property_animation_target(camera),
    camera_clip,
  )
  let light_clip = try! @core.create_property_animation_clip("property-light", [
    @core.PropertyAnimationTrackOptions::{
      path: "intensity",
      keys: [
        @core.AnimationKeyframe::{
          time: Some(0.0),
          frame: None,
          value: @core.AnimationKeyframeValue::Scalar(1.0),
        },
        @core.AnimationKeyframe::{
          time: Some(1.0),
          frame: None,
          value: @core.AnimationKeyframeValue::Scalar(1.6),
        },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
  let _ = try! @core.create_property_animation_group(
    manager,
    @core.create_light_property_animation_target(scene.lights[0]),
    light_clip,
  )
  let custom_target = custom_property_target(custom)
  let custom_clip = try! @core.create_property_animation_clip(
    "property-custom",
    [
      @core.PropertyAnimationTrackOptions::{
        path: "value",
        keys: [
          @core.AnimationKeyframe::{
            time: Some(0.0),
            frame: None,
            value: @core.AnimationKeyframeValue::Scalar(0.0),
          },
          @core.AnimationKeyframe::{
            time: Some(1.0),
            frame: None,
            value: @core.AnimationKeyframeValue::Scalar(6.0),
          },
        ],
        frame_rate: None,
        interpolation: None,
        quaternion: None,
        easing: None,
      },
    ],
  )
  let _ = try! @core.create_property_animation_group(
    manager, custom_target, custom_clip,
  )
  let cancel_ref : Ref[(() -> Unit)?] = { val: None, }
  @demo.bind_click("demo07-property-seek", fn() {
    @core.go_to_frame(node_group, 30.0)
    hud.set("frame", "seek=30")
    hud.set("pose", "custom=" + custom.value.to_string())
  })
  @demo.bind_click("demo07-property-fade", fn() {
    try! @core.fade_animation_weight(manager, node_group, @core.FadeAnimationWeightOptions::{
      to: 0.25,
      duration_ms: 250.0,
      from: None,
    })
    hud.set("control", "fade=property-weight:0.25")
  })
  @demo.bind_click("demo07-property-curve", fn() {
    let keys : Array[@core.AnimationCurveKey] = [
      @core.AnimationCurveKey::{
        time: 0.0,
        value: [0.0],
        in_tangent: None,
        out_tangent: None,
      },
      @core.AnimationCurveKey::{
        time: 0.5,
        value: [3.0],
        in_tangent: None,
        out_tangent: None,
      },
      @core.AnimationCurveKey::{
        time: 1.0,
        value: [6.0],
        in_tangent: None,
        out_tangent: None,
      },
    ]
    let _ = try! @core.set_animation_track_keys(node_group, 0, keys)
    hud.set("frame", "curve=edited")
  })
  let interp_elapsed = Ref::{ val: 0.0, }
  @demo.bind_click("demo07-property-interp", fn() {
    interp_elapsed.val = 0.0
    let cancel = @core.run_frame_interpolation(
      scene,
      dt => {
        interp_elapsed.val += dt
        interp_elapsed.val < 0.25
      },
      on_done=fn() { hud.set("lifecycle", "interpolation=done") },
      on_error=fn(_e) { hud.set("lifecycle", "interpolation=cancel/error") },
    )
    cancel_ref.val = Some(cancel)
  })
  @demo.bind_click("demo07-property-cancel", fn() {
    match cancel_ref.val {
      Some(cancel) => cancel()
      None => ()
    }
  })
  let _ = node_group
}

///|

///|
fn install_stdskel_controls(bone_group : @core.AnimationGroup) -> Unit {
  stdskel_stage.val = "seek0"
  @demo.bind_click("demo07-stdskel-seek0", fn() {
    @core.go_to_frame(bone_group, 0.0)
    stdskel_stage.val = "seek0"
  })
  @demo.bind_click("demo07-stdskel-seek30", fn() {
    @core.go_to_frame(bone_group, 30.0)
    stdskel_stage.val = "seek30"
  })
  @demo.bind_click("demo07-stdskel-enable", fn() {
    @material.enable_standard_skeleton()
    stdskel_stage.val = "optin"
  })
  @demo.bind_click("demo07-stdskel-check", fn() {
    @material.enable_standard_skeleton()
    stdskel_stage.val = "check"
  })
}

///|
fn start_mode(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
  mode : String,
) -> Unit {
  @demo.show_controls_for(mode)
  let groups_ref : Ref[Array[@core.AnimationGroup]] = { val: [], }
  let skinned_ref : Ref[@core.Mesh?] = { val: None, }
  let morph_ref : Ref[@core.Mesh?] = { val: None, }
  let shadow_ref : Ref[@core.ShadowGenerator?] = { val: None, }
  let (scene, camera) = build_scene(engine, shadow_ref)
  if mode == "property" {
    setup_property_extra(engine, scene, hud)
  }
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("/assets/gltf/animation/animation-rig.glb"),
    on_done=fn(container) {
      try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
      let meshes = @core.get_container_meshes(container)
      for mesh in meshes {
        mesh.set_receive_shadows(true)
        if mesh.name() == "SkinnedCube" {
          skinned_ref.val = Some(mesh)
        } else if mesh.name() == "MorphCube" {
          morph_ref.val = Some(mesh)
        }
      }
      groups_ref.val = container.animation_groups.copy()
      if mode == "std-skel" {
        // Opt-in regression: Standard skeleton must NOT have been enabled yet.
        if @material.standard_skeleton_is_enabled() {
          hud.fail("std-skel mode requires Standard skeleton disabled at start")
          return
        }
        match skinned_ref.val {
          Some(mesh) => {
            let std_mat = @material.create_standard_material()
            std_mat.diffuse_color = @math.Color3::{ r: 0.86, g: 0.34, b: 0.24, }
            std_mat.specular_color = @math.Color3::{ r: 0.1, g: 0.1, b: 0.1, }
            mesh.set_material(@material.Material::Standard(std_mat))
          }
          None => {
            hud.fail("SkinnedCube missing for std-skel")
            return
          }
        }
        if container.animation_groups.length() > 2 {
          // Freeze non-bone clips at rest so only the bone clip pose varies.
          @core.stop_animation(container.animation_groups[0])
          @core.stop_animation(container.animation_groups[2])
          @core.go_to_frame(container.animation_groups[1], 0.0)
        }
        let _ = @core.on_engine_gpu_error(engine, fn(_err) {
          stdskel_errors.val = stdskel_errors.val + 1
        })
      }
      // Upstream starts only clip 0; other clips start from their buttons or
      // the blend manager. Do not autoplay every clip in default/property/pick.
      if mode == "blend" {
        for group in container.animation_groups {
          @core.play_animation(group)
        }
      }
      if mode == "pick" {
        match morph_ref.val {
          Some(mesh) => {
            let first = @math.create_identity_mat4()
            let second = @math.create_identity_mat4()
            second[12] = 1.25
            let matrices = FixedArray::make(32, 0.0)
            for i in 0..<16 {
              matrices[i] = first[i]
              matrices[16 + i] = second[i]
            }
            try! @core.set_thin_instances(mesh, matrices, 2)
          }
          None => ()
        }
      }
      match shadow_ref.val {
        Some(sg) => {
          @core.enable_skeleton_shadows(sg)
          @core.enable_morph_target_shadows(sg)
          @core.set_shadow_task_caster_meshes(sg, scene.meshes.copy())
        }
        None => ()
      }
      if mode == "blend" {
        let manager = @core.create_animation_manager(options=@core.AnimationManagerOptions::{
          engine: Some(engine),
          fixed_delta_ms: None,
          on_update: None,
        })
        @core.enable_animation_blending(manager)
        for group in container.animation_groups {
          try! @core.add_animation_group(manager, group)
        }
        @core.on_before_render(scene, fn(delta) {
          try! @core.update_animation_manager(manager, delta)
        })
        install_blend_controls(manager, container.animation_groups, hud)
      } else {
        install_rig_controls(container.animation_groups)
      }
      if mode == "std-skel" && container.animation_groups.length() > 1 {
        install_stdskel_controls(container.animation_groups[1])
      }
      let seek = @demo.query_param("seek")
      if seek != "" {
        let frame = match seek {
          "0" => 0.0
          "15" => 15.0
          "60" => 60.0
          _ => 30.0
        }
        for group in groups_ref.val {
          @core.go_to_frame(group, frame)
        }
        hud.set("frame", "seek=" + seek + ",paused=true")
      } else if @demo.query_param("freeze") == "1" {
        for group in groups_ref.val {
          @core.pause_animation(group)
        }
        hud.set("frame", "freeze=1,paused=true")
      }
      let ok = match mode {
        "blend" => "MOONBABY_DEMO07_BLEND_OK"
        "property" => "MOONBABY_DEMO07_PROPERTY_OK"
        "pick" => "MOONBABY_DEMO07_PICK_OK"
        "std-skel" => "MOONBABY_DEMO07_STD_SKEL_OK"
        _ => "MOONBABY_DEMO07_OK"
      }
      let info = match mode {
        "blend" =>
          "mode=blend,groups=" +
          container.animation_groups.length().to_string() +
          ",mask=additive"
        "property" =>
          "mode=property,builtin=node+camera+light+material,custom=DemoCustom"
        "pick" => "mode=pick,deform=skeleton+morph,detailed=true"
        "std-skel" => "mode=std-skel,standard=late-optin,mesh=Standard"
        _ => "mode=default,bones=8,morphs=6,sampler=linear"
      }
      begin_scene(
        engine, canvas, scene, camera, hud, mode, ok, info, groups_ref, skinned_ref,
        morph_ref, shadow_ref,
      )
    },
    on_error=fn(err) { hud.fail(@core.decode_error(err)) },
  )
}

///|
#export_name("run_demo")
pub fn run_demo() -> Unit {
  let hud = @demo.hud("demo07")
  hud.set("status", "MOONBABY_DEMO07_PENDING")
  match @web.get_canvas_by_id("gpu") {
    None => hud.fail("canvas #gpu not found")
    Some(canvas) => {
      let mode = @demo.query_param("mode")
      let normalized = if mode == "blend" ||
        mode == "property" ||
        mode == "pick" ||
        mode == "std-skel" {
        mode
      } else {
        "default"
      }
      @web.create_engine(
        canvas,
        on_done=fn(engine) {
          if normalized != "std-skel" {
            @material.enable_standard_skeleton()
          }
          start_mode(engine, canvas, hud, normalized)
        },
        on_error=fn(err) { hud.fail(@core.decode_error(err)) },
      )
    }
  }
}
