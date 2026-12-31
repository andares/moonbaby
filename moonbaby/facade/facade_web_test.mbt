// Black-box Node tests for `WebPlatform`, the production `FacadePlatform`
// backed by the browser boundary. DOM-only behaviour is exercised on headless
// Chrome by demo/08-embed; here every delegation runs once against Node's
// missing navigator.gpu / requestAnimationFrame and a fake canvas object.

///|
extern "js" fn fake_canvas() -> @js.JsValue =
  #|() => {
  #|  const c = { listeners: {}, added: [], removed: [] };
  #|  c.addEventListener = (ev, cb) => { c.listeners[ev] = cb; c.added.push(ev); };
  #|  c.removeEventListener = (ev, cb) => {
  #|    c.removed.push(ev);
  #|    if (c.listeners[ev] === cb) delete c.listeners[ev];
  #|  };
  #|  c.getBoundingClientRect = () => ({ left: 100, top: 50 });
  #|  return c;
  #|}

///|
extern "js" fn fake_dispatch_click(
  canvas : @js.JsValue,
  x : Double,
  y : Double,
) -> Unit =
  #|(c, x, y) => {
  #|  if (c.listeners.click) c.listeners.click({ clientX: x, clientY: y });
  #|}

///|
extern "js" fn fake_listener_count(canvas : @js.JsValue, key : String) -> Int32 = "(c, k) => c[k].length"

///|
extern "js" fn fake_install_create_image_bitmap() -> Unit =
  #|() => {
  #|  if (typeof globalThis.createImageBitmap !== 'function') {
  #|    globalThis.createImageBitmap = () => Promise.resolve({ width: 1, height: 1, close() {} });
  #|  }
  #|}

///|
fn test_engine(mock : @mock.MockBackend, msaa? : Int32) -> @core.EngineContext {
  let result : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    options=@core.SurfaceOptions::new(msaa_samples=msaa.unwrap_or(4)),
    on_done=fn(engine) { result.val = Some(engine) },
    on_error=fn(err) { abort(@core.decode_error(err)) },
  )
  result.val.unwrap()
}

///|
test "web platform create_engine reports missing navigator.gpu in Node" {
  let web = @facade.WebPlatform::new()
  let platform : &@facade.FacadePlatform = web
  let errors : Array[@core.MoonbabyError] = []
  platform.create_engine(
    fake_canvas(),
    fn(_engine) { abort("engine unexpectedly created") },
    fn(err) { errors.push(err) },
  )
  assert_eq(errors.length(), 1)
  assert_true(@core.decode_error(errors[0]).contains("WebGPU"))
}

///|
test "web platform loaders start fetching without throwing in Node" {
  fake_install_create_image_bitmap()
  let web = @facade.WebPlatform::new()
  let platform : &@facade.FacadePlatform = web
  let mock = @mock.MockBackend::new()
  let engine = test_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let hits = Ref::{ val: 0, }
  let on_gltf_done = fn(_c : @core.AssetContainer) { hits.val = hits.val + 1 }
  let on_gltf_error = fn(_e : @core.MoonbabyError) { hits.val = hits.val + 1 }
  platform.load_gltf(engine, "/missing.glb", on_gltf_done, on_gltf_error)
  let on_env_done = fn(_t : @texture.EnvironmentTextures) {
    hits.val = hits.val + 1
  }
  let on_env_error = fn(_e : @core.MoonbabyError) { hits.val = hits.val + 1 }
  platform.load_environment(
    scene,
    @facade.EnvironmentKind::Hdr,
    "/missing.hdr",
    on_env_done,
    on_env_error,
  )
  platform.load_environment(
    scene,
    @facade.EnvironmentKind::EnvFile,
    "/missing.env",
    on_env_done,
    on_env_error,
  )
  assert_eq(hits.val, 0)
}

///|
test "web platform engine loop, controls and click helpers" {
  let web = @facade.WebPlatform::new()
  let platform : &@facade.FacadePlatform = web
  let mock = @mock.MockBackend::new()
  let engine = test_engine(mock)
  platform.start_engine(engine)
  platform.resize_engine(engine)
  platform.stop_engine(engine)
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 4.0, @math.Vec3::{
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let scene = @core.create_scene_context(engine.surfaces[0])
  let canvas = fake_canvas()
  let detach = platform.attach_control(camera, canvas, scene)
  let attached = fake_listener_count(canvas, "added")
  assert_true(attached > 0)
  detach()
  assert_eq(fake_listener_count(canvas, "removed"), attached)
  let clicks : Array[@js.JsValue] = []
  let callback = fn(event : @js.JsValue) { clicks.push(event) }
  platform.add_canvas_click_listener(canvas, callback)
  assert_eq(fake_listener_count(canvas, "added"), attached + 1)
  fake_dispatch_click(canvas, 130.0, 90.0)
  assert_eq(clicks.length(), 1)
  let (x, y) = platform.click_position(canvas, clicks[0])
  assert_eq(x, 30.0)
  assert_eq(y, 40.0)
  platform.remove_canvas_click_listener(canvas, callback)
  assert_eq(fake_listener_count(canvas, "removed"), attached + 1)
  // A bare object without listeners or bounding rect degrades gracefully.
  let bare = @js.JsValue::object()
  platform.add_canvas_click_listener(bare, callback)
  platform.remove_canvas_click_listener(bare, callback)
  let (bx, by) = platform.click_position(bare, @js.JsValue::null())
  assert_eq(bx, 0.0)
  assert_eq(by, 0.0)
}

///|
test "web platform animation manager start requires requestAnimationFrame" {
  let web = @facade.WebPlatform::new()
  let platform : &@facade.FacadePlatform = web
  let manager = @core.create_animation_manager()
  let raised = try {
    platform.start_animation_manager(manager)
    false
  } catch {
    _ => true
  }
  assert_true(raised)
  platform.stop_animation_manager(manager)
}

///|
test "web platform pick_async delegates to the pure picker" {
  let web = @facade.WebPlatform::new()
  let platform : &@facade.FacadePlatform = web
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(8, 8)
  let engine = test_engine(mock, msaa=1)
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
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    abort(@core.decode_error(err))
  })
  try! @core.render_frame(engine, 16.0)
  let picker = @picking.create_gpu_picker(scene)
  mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  let hits : Array[Bool] = []
  platform.pick_async(
    picker,
    4.0,
    4.0,
    fn(info : @picking.PickingInfo) { hits.push(info.hit) },
    fn(err : @core.MoonbabyError) { abort(@core.decode_error(err)) },
  )
  assert_true(hits[0])
}
