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
  @core.register_scene(scene)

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
  @core.register_scene(scene)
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
  @core.register_scene(scene)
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
