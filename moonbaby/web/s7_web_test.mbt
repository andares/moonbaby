// S7 web boundary coverage: engine microtask scheduler and CSS picking bridge.

///|
extern "js" fn s7_set_canvas_metrics(
  canvas : @js.JsValue,
  w : Int32,
  h : Int32,
  cw : Int32,
  ch : Int32,
) -> Unit =
  #|(c, w, h, cw, ch) => { c.width = w; c.height = h; c.clientWidth = cw; c.clientHeight = ch; }

///|
test "engine microtask scheduler runs retirement waits for both option paths" {
  setup()
  set_sync_microtasks(true)
  let canvas = fake_make_canvas("gpu", 64, 64)
  let engine = make_web_engine(canvas)
  let done = Ref::{ val: false, }
  @core.wait_for_gpu_resource_retirements(
    engine,
    on_done=fn() { done.val = true },
    on_error=fn(_) { () },
  )
  assert_true(done.val)
  @core.dispose_engine(engine)

  let canvas2 = fake_make_canvas("gpu2", 64, 64)
  let engine2 = make_web_engine(
    canvas2,
    options=@core.SurfaceOptions::new(msaa_samples=1),
  )
  let done2 = Ref::{ val: false, }
  @core.wait_for_gpu_resource_retirements(
    engine2,
    on_done=fn() { done2.val = true },
    on_error=fn(_) { () },
  )
  assert_true(done2.val)
  @core.dispose_engine(engine2)
  set_sync_microtasks(false)
}

///|
test "web pick_async scales CSS coordinates to backing pixels and handles missing canvas" {
  setup()
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(8, 8)
  let engine_ref : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    options=@core.SurfaceOptions::new(msaa_samples=1),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  let engine = engine_ref.val.unwrap()
  let scene = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.5707963267948966, 4.0, @math.Vec3::{
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  let mesh = @core.create_box(engine)
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(mesh))
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
    abort(@core.decode_error(e))
  })
  @core.render_frame(engine, 16.0)
  let picker = @picking.create_gpu_picker(scene)
  // No canvas bound: uses surface size directly.
  mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  let hits : Array[Bool] = []
  @web.pick_async(picker, 4.0, 4.0, on_done=fn(i) { hits.push(i.hit) }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  assert_true(hits[0])
  // Bound canvas: CSS 50 -> backing 4 with 8x8 backing and 100x100 CSS.
  let canvas = fake_make_canvas("pick", 100, 100)
  s7_set_canvas_metrics(canvas, 8, 8, 100, 100)
  @web.bind_surface_canvas(engine.surfaces[0], canvas)
  mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  @web.pick_async(picker, 50.0, 50.0, on_done=fn(i) { hits.push(i.hit) }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  assert_true(hits[1])
  // A bound canvas with zero backing extent returns empty without a GPU pick.
  s7_set_canvas_metrics(canvas, 0, 0, 100, 100)
  @web.pick_async(picker, 50.0, 50.0, on_done=fn(i) { hits.push(i.hit) }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  assert_false(hits[2])
  // Zero CSS client size falls back to backing size (scale 1).
  s7_set_canvas_metrics(canvas, 8, 8, 0, 0)
  mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  @web.pick_async(picker, 4.0, 4.0, on_done=fn(i) { hits.push(i.hit) }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  assert_true(hits[3])
  s7_set_canvas_metrics(canvas, 8, 0, 100, 100)
  @web.pick_async(picker, 50.0, 50.0, on_done=fn(i) { hits.push(i.hit) }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  assert_false(hits[4])
  @picking.dispose_picker(picker)
  @core.dispose_engine(engine)
}
