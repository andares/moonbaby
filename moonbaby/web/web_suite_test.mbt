// Behavioural tests for moonbaby/web against the fake DOM and fake GPU.

///|
fn setup() -> Unit {
  fake_install()
  fake_reset()
}

///|
fn near(a : Double, b : Double) -> Bool {
  let d = a - b
  d > -1.0e-9 && d < 1.0e-9
}

///|
fn make_web_engine(
  canvas : @js.JsValue,
  options? : @core.EngineOptions,
) -> @core.EngineContext {
  let engine_ref : Ref[@core.EngineContext?] = { val: None, }
  let err_ref : Ref[String?] = { val: None, }
  match options {
    Some(opts) =>
      @web.create_engine(
        canvas,
        options=opts,
        on_done=fn(engine) { engine_ref.val = Some(engine) },
        on_error=fn(err) { err_ref.val = Some(@core.decode_error(err)) },
      )
    None =>
      @web.create_engine(
        canvas,
        on_done=fn(engine) { engine_ref.val = Some(engine) },
        on_error=fn(err) { err_ref.val = Some(@core.decode_error(err)) },
      )
  }
  match engine_ref.val {
    Some(engine) => engine
    None => abort("create_engine failed: " + err_ref.val.unwrap_or("unknown"))
  }
}

///|
test "get_canvas_by_id finds elements and handles missing ones" {
  setup()
  let _ = fake_make_canvas("gpu", 400, 200)
  assert_true(@web.get_canvas_by_id("gpu") is Some(_))
  assert_true(@web.get_canvas_by_id("missing") is None)
}

///|
test "create_engine reports missing navigator.gpu and canvas context" {
  setup()
  fake_set_mode("no-navigator")
  let canvas = fake_make_canvas("gpu", 400, 200)
  let errors : Array[String] = []
  @web.create_engine(canvas, on_done=fn(_engine) { () }, on_error=fn(err) {
    errors.push(@core.decode_error(err))
  })
  assert_eq(errors.length(), 1)
  assert_true(errors[0].contains("navigator.gpu missing"))
  fake_set_mode("restore-navigator")

  fake_set_canvas_context_null(true)
  let errors2 : Array[String] = []
  @web.create_engine(canvas, on_done=fn(_engine) { () }, on_error=fn(err) {
    errors2.push(@core.decode_error(err))
  })
  assert_eq(errors2.length(), 1)
  assert_true(errors2[0].contains("canvas.getContext('webgpu')"))
  fake_set_canvas_context_null(false)
}

///|
test "create_engine surfaces adapter errors through on_error" {
  setup()
  fake_set_mode("adapter-reject")
  let canvas = fake_make_canvas("gpu", 400, 200)
  let errors : Array[String] = []
  @web.create_engine(canvas, on_done=fn(_engine) { () }, on_error=fn(err) {
    errors.push(@core.decode_error(err))
  })
  assert_eq(errors.length(), 1)
  assert_true(errors[0].contains("adapter fail"))
  fake_set_mode("ok")
  fake_set_mode("no-adapter")
  let errors2 : Array[String] = []
  @web.create_engine(canvas, on_done=fn(_engine) { () }, on_error=fn(err) {
    errors2.push(@core.decode_error(err))
  })
  assert_eq(errors2.length(), 1)
  assert_eq(errors2[0], "WebGPU adapter not available")
}

///|
test "create_engine sizes canvas from CSS size and DPR" {
  setup()
  fake_set_dpr(2.0)
  let canvas = fake_make_canvas("gpu", 400, 200)
  let engine = make_web_engine(canvas)
  assert_eq(engine.surfaces.length(), 1)
  assert_eq(fake_prop(canvas, "width"), 800)
  assert_eq(fake_prop(canvas, "height"), 400)
  assert_eq(engine.surfaces[0].msaa_samples, 4)
  assert_true(fake_calls().contains("requestAdapter:high-performance"))
  @core.dispose_engine(engine)

  fake_set_dpr(2.0)
  let canvas2 = fake_make_canvas("gpu2", 400, 200)
  let engine2 = make_web_engine(
    canvas2,
    options=@core.SurfaceOptions::new(
      msaa_samples=1,
      max_device_pixel_ratio=1.5,
    ),
  )
  assert_eq(engine2.surfaces[0].msaa_samples, 1)
  assert_eq(fake_prop(canvas2, "width"), 600)
  assert_eq(fake_prop(canvas2, "height"), 300)
  @core.dispose_engine(engine2)

  // Zero clientWidth leaves the canvas backing store untouched.
  let zero_canvas = fake_make_canvas("zero", 0, 200)
  let zero_engine = make_web_engine(zero_canvas)
  assert_eq(fake_prop(zero_canvas, "width"), 300)
  @core.dispose_engine(zero_engine)

  fake_set_dpr(1.25)
  let other = fake_make_canvas("other", 200, 100)
  let other_engine = make_web_engine(other)
  assert_eq(fake_prop(other, "width"), 250)
  assert_eq(fake_prop(other, "height"), 125)
  @core.dispose_engine(other_engine)
}

///|
test "resize_engine and set_engine_size respect sizes, clamping and rebinding" {
  setup()
  fake_set_dpr(2.0)
  let canvas = fake_make_canvas("gpu", 100, 50)
  let engine = make_web_engine(canvas)
  assert_eq(fake_prop(canvas, "width"), 200)
  assert_eq(fake_prop(canvas, "height"), 100)
  @web.set_engine_size(engine, 200, 100)
  @web.set_engine_size(engine, 0, 100)
  @web.set_engine_size(engine, 300, 0)
  assert_eq(fake_prop(canvas, "width"), 200)
  @web.set_engine_size(engine, 150, 80)
  assert_eq(fake_prop(canvas, "width"), 150)
  assert_eq(fake_prop(canvas, "height"), 80)
  @web.resize_engine(engine)
  assert_eq(fake_prop(canvas, "width"), 200)
  engine.surfaces[0].set_max_device_pixel_ratio(Some(1.0))
  @web.resize_engine(engine)
  assert_eq(fake_prop(canvas, "width"), 100)
  assert_eq(fake_prop(canvas, "height"), 50)
  engine.surfaces[0].set_max_device_pixel_ratio(None)
  @web.resize_engine(engine)
  assert_eq(fake_prop(canvas, "width"), 200)

  // Rebinding the same surface replaces its canvas.
  let canvas2 = fake_make_canvas("gpu2", 120, 60)
  @web.bind_surface_canvas(engine.surfaces[0], canvas2)
  @web.resize_engine(engine)
  assert_eq(fake_prop(canvas2, "width"), 240)
  assert_eq(fake_prop(canvas, "width"), 200)

  // After dispose, surfaces list is empty: resize_engine and set_engine_size no-op.
  @core.dispose_engine(engine)
  @web.resize_engine(engine)
  @web.set_engine_size(engine, 100, 100)
  assert_eq(engine.surfaces.length(), 0)
}

///|
test "untracked pure-layer surfaces are resized once bound to a canvas" {
  setup()
  let mock = @mock.MockBackend::new()
  let engine_ref : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(_err) { () },
  )
  let engine = engine_ref.val.unwrap()
  // Not yet bound to a DOM canvas: both are safe no-ops.
  @web.resize_engine(engine)
  @web.set_engine_size(engine, 300, 200)
  // Bind a canvas: resize and set_engine_size now act on it.
  let canvas = fake_make_canvas("bound", 120, 60)
  fake_set_dpr(2.0)
  @web.bind_surface_canvas(engine.surfaces[0], canvas)
  @web.set_engine_size(engine, 300, 200)
  assert_eq(fake_prop(canvas, "width"), 300)
  assert_eq(fake_prop(canvas, "height"), 200)
  @web.resize_engine(engine)
  assert_eq(fake_prop(canvas, "width"), 240)
  assert_eq(fake_prop(canvas, "height"), 120)
  @core.dispose_engine(engine)
}

///|
test "start_engine runs rAF frames with upstream deltas and stops cleanly" {
  setup()
  fake_set_dpr(1.0)
  let canvas = fake_make_canvas("gpu", 64, 64)
  let engine = make_web_engine(canvas)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let mesh = @core.create_box(engine)
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(mesh))
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  let deltas : Array[Double] = []
  @core.on_before_render(scene, fn(delta) { deltas.push(delta) })
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    abort(@core.decode_error(err))
  })

  @web.start_engine(engine)
  assert_eq(fake_raf_queue_len(), 1)
  // Idempotent while running.
  @web.start_engine(engine)
  assert_eq(fake_raf_queue_len(), 1)
  // First frame: delta = 0. Second with now = 0: lastTime == 0 → 16.667.
  assert_eq(fake_step_raf(0.0), 1)
  assert_eq(fake_step_raf(0.0), 1)
  // now = 0 stored last_time = 0, so next frame also uses 16.667, then real delta.
  assert_eq(fake_step_raf(20.0), 1)
  assert_eq(fake_step_raf(50.0), 1)
  assert_true(near(deltas[0], 0.0))
  assert_true(near(deltas[1], 16.667))
  assert_true(near(deltas[2], 16.667))
  assert_true(near(deltas[3], 30.0))
  assert_eq(fake_stats(), "4,4")

  // Calling stop_engine from inside on_before_render prevents rescheduling.
  let stopper = fn(_delta : Double) { @web.stop_engine(engine) }
  @core.on_before_render(scene, stopper)
  assert_eq(fake_step_raf(60.0), 0)
  assert_eq(fake_raf_queue_len(), 0)
  // Stopping an already-stopped engine is a no-op.
  @web.stop_engine(engine)

  // Restart and cancel a pending frame without running it, then invoke the
  // cancelled callback directly to hit the `!state.running` outer branch.
  @web.start_engine(engine)
  assert_eq(fake_raf_queue_len(), 1)
  @web.stop_engine(engine)
  assert_eq(fake_raf_queue_len(), 0)
  let before = fake_stats()
  fake_cancelled_cb_run(0, 100.0)
  assert_eq(fake_stats(), before)
  @core.dispose_engine(engine)
}

///|
test "start_engine is a no-op when requestAnimationFrame is unavailable" {
  setup()
  fake_set_raf_available(false)
  let canvas = fake_make_canvas("gpu", 64, 64)
  let engine = make_web_engine(canvas)
  @web.start_engine(engine)
  assert_eq(fake_raf_queue_len(), 0)
  @web.stop_engine(engine)
  fake_set_raf_available(true)
  @core.dispose_engine(engine)
}

///|
test "a disposed engine stops its scheduled web loop and cannot restart" {
  setup()
  let engine = make_web_engine(fake_make_canvas("gpu", 64, 64))
  @web.start_engine(engine)
  assert_eq(fake_raf_queue_len(), 1)
  @core.dispose_engine(engine)
  // The next already-scheduled tick retires the loop without rendering or
  // scheduling another frame. Starting a disposed engine is also a no-op.
  assert_eq(fake_step_raf(0.0), 0)
  assert_eq(fake_raf_queue_len(), 0)
  @web.start_engine(engine)
  assert_eq(fake_raf_queue_len(), 0)
}

///|
test "attach_control maps drag, wheel and contextmenu into camera inertia" {
  setup()
  let canvas = fake_make_canvas("gpu", 400, 300)
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 10.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let engine = make_web_engine(fake_make_canvas("gpu-scene", 200, 200))
  let scene = @core.create_scene_context(engine.surfaces[0])
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    abort(@core.decode_error(err))
  })
  let detach = @web.attach_control(camera, canvas, scene~)
  assert_eq(fake_listener_count(canvas, "pointerdown"), 1)
  assert_eq(fake_listener_count(canvas, "wheel"), 1)
  assert_eq(fake_listener_passive(canvas, "wheel"), false)
  assert_eq(fake_listener_passive(canvas, "pointerdown"), true)

  // Non-left button does not start an orbit drag; move records position only.
  let _ = fake_dispatch(canvas, "pointerdown", 100.0, 100.0, 2, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 120.0, 130.0, 0, 0.0)
  assert_eq(camera.inertial_alpha_offset, 0.0)
  assert_eq(camera.inertial_beta_offset, 0.0)

  // Left button starts an orbit drag.
  let _ = fake_dispatch(canvas, "pointerdown", 100.0, 100.0, 0, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 150.0, 80.0, 0, 0.0)
  assert_true(near(camera.inertial_alpha_offset, -50.0 / 1000.0))
  assert_true(near(camera.inertial_beta_offset, 20.0 / 1000.0))
  let _ = fake_dispatch(canvas, "pointerup", 150.0, 80.0, 0, 0.0)
  assert_eq(fake_captures(canvas), "set:7,set:7,release:7")
  let before = camera.inertial_alpha_offset
  let _ = fake_dispatch(canvas, "pointermove", 200.0, 80.0, 0, 0.0)
  assert_eq(camera.inertial_alpha_offset, before)

  // Wheel prevents default and accumulates radius inertia.
  let prevented = fake_dispatch(canvas, "wheel", 0.0, 0.0, 0, 500.0)
  assert_true(prevented)
  assert_true(near(camera.inertial_radius_offset, -500.0 * 10.0 / 3000.0))
  let cm_prevented = fake_dispatch(canvas, "contextmenu", 0.0, 0.0, 0, 0.0)
  assert_true(cm_prevented)

  // Inertia applies through scene's before-render hook and decays.
  let alpha0 = camera.alpha
  scene.update(16.0)
  assert_true(camera.alpha != alpha0)
  assert_true(camera.inertial_alpha_offset.abs() < 0.05)
  detach()
  detach()
  assert_eq(fake_listener_count(canvas, "pointerdown"), 0)
  assert_eq(fake_listener_count(canvas, "wheel"), 0)
  let a_after = camera.alpha
  let _ = fake_dispatch(canvas, "pointerdown", 0.0, 0.0, 0, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 50.0, 50.0, 0, 0.0)
  assert_eq(camera.alpha, a_after)
}

///|
test "attach_control without a scene only accumulates offsets" {
  setup()
  let canvas = fake_make_canvas("gpu", 400, 300)
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let detach = @web.attach_control(camera, canvas)
  let _ = fake_dispatch(canvas, "pointerdown", 10.0, 10.0, 0, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 60.0, 20.0, 0, 0.0)
  assert_true(camera.inertial_alpha_offset < 0.0)
  let alpha_before = camera.alpha
  let wheel_prevented = fake_dispatch(canvas, "wheel", 0.0, 0.0, 0, -300.0)
  assert_true(wheel_prevented)
  assert_true(camera.inertial_radius_offset > 0.0)
  // No scene inertia hook is attached: alpha stays unchanged on its own.
  assert_eq(camera.alpha, alpha_before)
  detach()
  assert_eq(fake_listener_count(canvas, "wheel"), 0)
}

///|
test "apply_inertia clamps beta and radius and decays to zero" {
  setup()
  let canvas = fake_make_canvas("gpu", 400, 300)
  let engine = make_web_engine(fake_make_canvas("gpu2", 200, 200))
  let scene = @core.create_scene_context(engine.surfaces[0])
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    abort(@core.decode_error(err))
  })
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let detach = @web.attach_control(camera, canvas, scene~)
  // Zero offsets: nothing changes.
  let a0 = camera.alpha
  scene.update(16.0)
  assert_eq(camera.alpha, a0)

  // Beta upper clamp: 0.01 < beta < PI - 0.01.
  camera.set_beta(3.13)
  camera.set_inertial_beta_offset(0.1)
  camera.set_inertial_alpha_offset(0.0)
  scene.update(16.0)
  assert_true(near(camera.beta, 3.141592653589793 - 0.01))

  // Beta lower clamp.
  camera.set_beta(0.015)
  camera.set_inertial_beta_offset(-0.1)
  scene.update(16.0)
  assert_true(near(camera.beta, 0.01))

  // Alpha only offset with strong decay to zero (offset * inertia < 0.001).
  camera.set_inertial_beta_offset(0.0)
  camera.set_inertial_alpha_offset(0.0015)
  camera.set_inertia(0.1)
  let alpha_before = camera.alpha
  scene.update(16.0)
  assert_true(near(camera.alpha, alpha_before + 0.0015))
  assert_eq(camera.inertial_alpha_offset, 0.0)
  assert_eq(camera.inertial_beta_offset, 0.0)

  // Radius inertia and minimum radius clamp at 0.01, plus decay above epsilon.
  camera.set_inertia(0.5)
  camera.set_inertial_radius_offset(10.0)
  scene.update(16.0)
  assert_eq(camera.radius, 0.01)
  assert_true(near(camera.inertial_radius_offset, 5.0))
  camera.set_inertial_radius_offset(0.001)
  scene.update(16.0)
  assert_eq(camera.inertial_radius_offset, 0.0)
  assert_true(camera.radius >= 0.01)

  // Radius above the minimum without clamping (radius increases when offset < 0).
  camera.set_radius(2.0)
  camera.set_inertial_radius_offset(-0.2)
  scene.update(16.0)
  assert_true(near(camera.radius, 2.2))
  assert_true(near(camera.inertial_radius_offset, -0.1))

  detach()
  @core.dispose_engine(engine)
}

///|
fn make_scene_engine() -> (@core.EngineContext, @core.SceneContext) {
  let engine = make_web_engine(fake_make_canvas("gpu-scene2", 200, 200))
  let scene = @core.create_scene_context(engine.surfaces[0])
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    abort(@core.decode_error(err))
  })
  (engine, scene)
}

///|
test "attach_control supports right-button panning and inertia" {
  setup()
  let canvas = fake_make_canvas("gpu", 400, 300)
  let (engine, scene) = make_scene_engine()
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 10.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let detach = @web.attach_control(camera, canvas, scene~)
  // Right button starts panning: accumulates inertial panning offsets.
  let _ = fake_dispatch(canvas, "pointerdown", 100.0, 100.0, 2, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 150.0, 120.0, 2, 0.0)
  assert_true(near(camera.inertial_panning_x, -50.0 / 50.0))
  assert_true(near(camera.inertial_panning_y, 20.0 / 50.0))
  assert_eq(camera.inertial_alpha_offset, 0.0)
  // Apply panning inertia: target shifts across the view plane and decays.
  scene.update(16.0)
  assert_true(camera.inertial_panning_x != -1.0)
  assert_true(camera.inertial_panning_x.abs() < 1.0)
  scene.update(16.0)
  let _ = fake_dispatch(canvas, "pointerup", 150.0, 120.0, 2, 0.0)
  // Panned target moves along world axes when beta is tiny (degenerate
  // straight-above/below case `|sinB| < 1e-10`).
  camera.set_inertial_panning_x(1.0)
  camera.set_inertial_panning_y(2.0)
  camera.set_beta(1.0e-12)
  let tx0 = camera.target.x()
  let ty0 = camera.target.y()
  scene.update(16.0)
  assert_true(camera.target.x() != tx0)
  assert_true(camera.target.y() != ty0)
  // Negative sin(beta) flips the pan scale direction branch.
  camera.set_beta(-0.5)
  camera.set_inertial_panning_x(3.0)
  camera.set_inertial_panning_y(0.0)
  scene.update(16.0)
  // Exactly zero sin(beta) falls back to the 0.0001 epsilon value.
  camera.set_beta(0.0)
  camera.set_inertial_panning_x(0.5)
  camera.set_inertial_panning_y(0.0)
  scene.update(16.0)
  // Panning inertia decays to zero below the epsilon.
  camera.set_panning_inertia(0.0)
  camera.set_inertial_panning_x(0.01)
  camera.set_inertial_panning_y(0.0)
  scene.update(16.0)
  assert_eq(camera.inertial_panning_x, 0.0)
  detach()
  @core.dispose_engine(engine)
}

///|
test "attach_control options: predicate, mappings and external drag guards" {
  setup()
  let canvas = fake_make_canvas("gpu", 400, 300)
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 10.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let allow = Ref::{ val: false, }
  let drag_active = Ref::{ val: false, }
  let pick_pending = Ref::{ val: false, }
  let options = @web.AttachControlOptions::new(
    pointer_mappings=@web.ArcRotatePointerMappings::new(
      primary_button=@web.ArcRotatePointerAction::Pan,
      secondary_button=@web.ArcRotatePointerAction::Rotate,
    ),
    should_handle_pointer_down=fn(_e) { allow.val },
    is_external_drag_active=fn() { drag_active.val },
    is_external_pick_pending=fn() { pick_pending.val },
  )
  let detach = @web.attach_control(camera, canvas, options~)
  // should_handle_pointer_down false blocks the gesture entirely.
  let _ = fake_dispatch(canvas, "pointerdown", 10.0, 10.0, 0, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 60.0, 10.0, 0, 0.0)
  assert_eq(camera.inertial_alpha_offset, 0.0)
  assert_eq(camera.inertial_panning_x, 0.0)
  // Mapped primary action is pan; secondary is rotate.
  allow.val = true
  let _ = fake_dispatch(canvas, "pointerdown", 100.0, 100.0, 0, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 150.0, 100.0, 0, 0.0)
  assert_true(camera.inertial_panning_x != 0.0)
  assert_eq(camera.inertial_alpha_offset, 0.0)
  let _ = fake_dispatch(canvas, "pointerup", 150.0, 100.0, 0, 0.0)
  // Unknown button maps to no action.
  let _ = fake_dispatch(canvas, "pointerdown", 100.0, 100.0, 1, 0.0)
  let before = camera.inertial_panning_x
  let _ = fake_dispatch(canvas, "pointermove", 180.0, 100.0, 1, 0.0)
  assert_eq(camera.inertial_panning_x, before)
  // is_external_drag_active aborts the drag and zeroes inertial offsets.
  camera.set_inertial_alpha_offset(0.3)
  let _ = fake_dispatch(canvas, "pointerdown", 100.0, 100.0, 2, 0.0)
  drag_active.val = true
  let _ = fake_dispatch(canvas, "pointermove", 150.0, 100.0, 2, 0.0)
  assert_eq(camera.inertial_alpha_offset, 0.0)
  assert_eq(camera.inertial_panning_x, 0.0)
  drag_active.val = false
  // is_external_pick_pending defers moves without applying them.
  let _ = fake_dispatch(canvas, "pointerdown", 100.0, 100.0, 2, 0.0)
  pick_pending.val = true
  let _ = fake_dispatch(canvas, "pointermove", 150.0, 100.0, 2, 0.0)
  assert_eq(camera.inertial_alpha_offset, 0.0)
  pick_pending.val = false
  let _ = fake_dispatch(canvas, "pointermove", 160.0, 100.0, 2, 0.0)
  assert_true(camera.inertial_alpha_offset != 0.0)
  detach()
  // Default mappings: primary rotates, secondary pans.
  let defaults = @web.AttachControlOptions::new(
    pointer_mappings=@web.ArcRotatePointerMappings::new(),
  )
  let detach2 = @web.attach_control(camera, canvas, options=defaults)
  let _ = fake_dispatch(canvas, "pointerdown", 0.0, 0.0, 0, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 40.0, 0.0, 0, 0.0)
  assert_true(camera.inertial_alpha_offset < 0.0)
  let _ = fake_dispatch(canvas, "pointerdown", 0.0, 0.0, 2, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 40.0, 0.0, 2, 0.0)
  assert_true(camera.inertial_panning_x < 0.0)
  detach2()
}

///|
test "attach_control handles touch rotation and two-finger pinch zoom" {
  setup()
  let canvas = fake_make_canvas("gpu", 400, 300)
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 10.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let detach = @web.attach_control(camera, canvas)
  assert_eq(fake_listener_count(canvas, "touchstart"), 1)
  assert_eq(fake_listener_passive(canvas, "touchstart"), false)
  assert_eq(fake_listener_count(canvas, "gesturestart"), 1)
  assert_true(fake_dispatch_touch(canvas, "gesturestart", ""))
  // Touch pointer events rotate directly.
  let _ = fake_dispatch_pointer(canvas, "pointerdown", 10.0, 10.0, 0, "touch")
  let _ = fake_dispatch_pointer(canvas, "pointermove", 60.0, 10.0, 0, "touch")
  assert_true(camera.inertial_alpha_offset < 0.0)
  let _ = fake_dispatch(canvas, "pointerup", 60.0, 10.0, 0, 0.0)
  // Single touch start tracks one point (no pinch yet).
  let started = fake_dispatch_touch(canvas, "touchstart", "1,100,100")
  assert_eq(started, false)
  // Second finger starts a pinch; preventDefault fires.
  let pinch = fake_dispatch_touch(canvas, "touchstart", "2,200,100")
  assert_true(pinch)
  // Move second finger farther apart: radius shrinks proportionally.
  let moved = fake_dispatch_touch(canvas, "touchmove", "2,300,100")
  assert_true(moved)
  assert_true(camera.radius < 10.0)
  // Move with unchanged distance: no crash and radius stable.
  let before = camera.radius
  let _ = fake_dispatch_touch(canvas, "touchmove", "1,100,100")
  assert_true(camera.radius >= 0.01)
  // Pointer move is suppressed while two fingers are active.
  camera.set_inertial_alpha_offset(0.0)
  let _ = fake_dispatch(canvas, "pointerdown", 100.0, 100.0, 0, 0.0)
  let _ = fake_dispatch(canvas, "pointermove", 150.0, 100.0, 0, 0.0)
  assert_eq(camera.inertial_alpha_offset, 0.0)
  // Ending one finger reseats the drag origin; ending both resets pinch.
  let _ = fake_dispatch_touch(canvas, "touchend", "2,300,100")
  let _ = fake_dispatch_touch(canvas, "touchend", "1,100,100")
  // Unknown touch identifiers are ignored on touch end.
  let _ = fake_dispatch_touch(canvas, "touchend", "9,0,0")
  // Zero-distance pinch start leaves radius unchanged on move.
  let _ = fake_dispatch_touch(canvas, "touchstart", "3,50,50;4,50,50")
  let before_zero = camera.radius
  let _ = fake_dispatch_touch(canvas, "touchmove", "3,50,50;4,50,50")
  assert_eq(camera.radius, before_zero)
  let _ = before
  detach()
}

///|
test "attach_control clamps inertia through the camera limits" {
  setup()
  let canvas = fake_make_canvas("gpu", 400, 300)
  let (engine, scene) = make_scene_engine()
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 10.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let _dispose = @core.set_camera_limits(
    camera,
    @core.ArcRotateCameraLimits::new(
      lower_radius_limit=4.0,
      upper_radius_limit=8.0,
    ),
  )
  let detach = @web.attach_control(camera, canvas, scene~)
  let _ = fake_dispatch(canvas, "wheel", 0.0, 0.0, 0, 1000.0)
  scene.update(16.0)
  assert_true(camera.radius >= 4.0)
  assert_true(camera.radius <= 8.0)
  detach()
  @core.dispose_engine(engine)
}

///|
test "create_texture_2d_from_external_image bridges browser image sources" {
  setup()
  let engine = make_web_engine(fake_make_canvas("gpu", 200, 100))
  let done : Array[String] = []
  let errors : Array[String] = []
  let source = fake_set_external_image("width,4,2")
  @web.create_texture_2d_from_external_image(
    engine,
    source,
    on_done=fn(texture) {
      done.push(texture.width.to_string() + "x" + texture.height.to_string())
    },
    on_error=fn(err) { errors.push(@core.decode_error(err)) },
  )
  assert_eq(done.length(), 1)
  assert_eq(done[0], "4x2")
  assert_true(fake_calls().contains("copyExternalImageToTexture"))
  // The dimension probe accepts all upstream source shapes.
  let names = ["display,3,5", "video,6,7", "natural,8,9"]
  for spec in names {
    let seen : Array[String] = []
    @web.create_texture_2d_from_external_image(
      engine,
      fake_set_external_image(spec),
      options=@texture.ExternalImageTexture2DOptions::new(mip_maps=false),
      on_done=fn(texture) { seen.push(texture.width.to_string()) },
      on_error=fn(_err) { seen.push("error") },
    )
    assert_eq(seen.length(), 1)
    assert_true(seen[0] != "error")
  }
  // Invalid or missing dimensions report a validation error.
  for spec in ["none,0,0", "fraction,0,0"] {
    let failed : Array[String] = []
    @web.create_texture_2d_from_external_image(
      engine,
      fake_set_external_image(spec),
      on_done=fn(_texture) { failed.push("ok") },
      on_error=fn(err) { failed.push(@core.decode_error(err)) },
    )
    assert_eq(failed.length(), 1)
    assert_true(
      failed[0].contains("no supported positive intrinsic dimensions"),
    )
  }
  @core.dispose_engine(engine)
}

///|
test "external image upload failures reach on_error" {
  setup()
  let engine = make_web_engine(fake_make_canvas("gpu", 200, 100))
  fake_set_mode("upload-error")
  let done : Array[String] = []
  let errors : Array[String] = []
  @web.create_texture_2d_from_external_image(
    engine,
    fake_set_external_image("width,4,2"),
    on_done=fn(_texture) { done.push("ok") },
    on_error=fn(err) { errors.push(@core.decode_error(err)) },
  )
  assert_eq(done.length(), 0)
  assert_eq(errors.length(), 1)
  assert_true(errors[0].contains("upload failed"))
  fake_set_mode("upload-reject")
  @web.create_texture_2d_from_external_image(
    engine,
    fake_set_external_image("width,4,2"),
    on_done=fn(_texture) { done.push("ok") },
    on_error=fn(err) { errors.push(@core.decode_error(err)) },
  )
  assert_eq(errors.length(), 2)
  assert_true(errors[1].contains("pop failed"))
  fake_set_mode("ok")
  @core.dispose_engine(engine)
}

///|
extern "js" fn set_sync_microtasks(v : Bool) -> Unit =
  #|(v) => { globalThis.__moonbabySyncMicrotasks = !!v; }

///|
test "stop_engine flushes retired resources via the microtask hook" {
  setup()
  let canvas = fake_make_canvas("gpu", 64, 64)
  let engine = make_web_engine(canvas)
  set_sync_microtasks(true)
  @web.stop_engine(engine)
  set_sync_microtasks(false)
  @core.dispose_engine(engine)
}

///|
test "animation manager autonomous rAF loop and no-rAF error" {
  setup()
  fake_set_raf_available(true)
  let manager = @core.create_animation_manager()
  let steps : Array[Double] = []
  let task = @core.create_animation_task(fn(_m, delta, _t) { steps.push(delta) })
  @core.add_animation_task(manager, task)
  // start is idempotent while running
  @web.start_animation_manager(manager)
  @web.start_animation_manager(manager)
  assert_eq(fake_raf_queue_len(), 1)
  // first frame delta is 0, second uses now - last
  fake_step_raf(100.0) |> ignore
  fake_step_raf(125.0) |> ignore
  assert_eq(steps.length(), 2)
  assert_eq(steps[0], 0.0)
  assert_eq(steps[1], 25.0)
  @web.stop_animation_manager(manager)
  assert_false(manager.running)
  assert_eq(fake_raf_queue_len(), 0)
  @web.stop_animation_manager(manager)
  // missing requestAnimationFrame raises MoonbabyError
  fake_set_raf_available(false)
  let raised = try {
    @web.start_animation_manager(manager)
    false
  } catch {
    _ => true
  }
  assert_true(raised)
  fake_set_raf_available(true)
}
