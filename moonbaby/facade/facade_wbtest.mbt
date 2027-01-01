// White-box tests for the facade orchestration: a recording stub platform
// drives the happy path, every failure path and the JS-facing app methods (via
// the real `@js.JsValue` objects `mount_into` builds).

///|
extern "js" fn js_call0(obj : @js.JsValue, name : String) -> @js.JsValue = "(o, n) => o[n]()"

///|
extern "js" fn js_call1(
  obj : @js.JsValue,
  name : String,
  arg : @js.JsValue,
) -> @js.JsValue = "(o, n, a) => o[n](a)"

///|
extern "js" fn js_call2(
  obj : @js.JsValue,
  name : String,
  a : @js.JsValue,
  b : @js.JsValue,
) -> @js.JsValue = "(o, n, a, b) => o[n](a, b)"

///|
extern "js" fn js_is_function(v : @js.JsValue) -> Bool = "(v) => typeof v === 'function'"

///|
extern "js" fn js_make_recorder() -> @js.JsValue =
  #|() => {
  #|  const calls = [];
  #|  const fn = (v) => { calls.push(v); };
  #|  fn.calls = calls;
  #|  return fn;
  #|}

///|
extern "js" fn js_recorded_count(callback : @js.JsValue) -> Int32 = "(f) => f.calls.length"

///|
extern "js" fn js_recorded_get(
  callback : @js.JsValue,
  i : Int32,
) -> @js.JsValue = "(f, i) => f.calls[i]"

///|
extern "js" fn js_byte_length(v : @js.JsValue) -> Int32 = "(v) => v.length"

///|
fn wb_num(x : Double) -> @js.JsValue {
  @js.JsValue::from_double(x)
}

///|
fn wb_str(s : String) -> @js.JsValue {
  @js.JsValue::from_string(s)
}

///|
fn wb_bool(b : Bool) -> @js.JsValue {
  @js.JsValue::from_bool(b)
}

///|
fn wb_arr(items : Array[@js.JsValue]) -> @js.JsValue {
  @js.JsValue::from_fixed_array(FixedArray::from_array(items))
}

///|
fn wb_obj(entries : Array[(String, @js.JsValue)]) -> @js.JsValue {
  let obj = @js.JsValue::object()
  for entry in entries {
    obj.set(entry.0, entry.1)
  }
  obj
}

///|
extern "js" fn wb_event(x : Double, y : Double) -> @js.JsValue = "(x, y) => ({ clientX: x, clientY: y })"

///|
priv enum StubGltfMode {
  Fail
  Rig
  RigAttachedElsewhere
  DisposedEntity
  PartiallyDisposedEntities
}

///|
priv struct StubPlatform {
  mock : @mock.MockBackend
  calls : Array[String]
  mut fail_engine : Bool
  mut gltf_mode : StubGltfMode
  mut fail_environment : Bool
  mut fail_start_manager : Int32
  mut engine : @core.EngineContext?
  mut unattached_mesh : @core.Mesh?
  mut env_kind : EnvironmentKind?
  mut click_cb : ((@js.JsValue) -> Unit)?
  mut click_x : Double
  mut click_y : Double
  mut pick_on_done : ((@picking.PickingInfo) -> Unit)?
  mut pick_on_error : ((@core.MoonbabyError) -> Unit)?
  detach_count : Ref[Int32]
  listener_adds : Ref[Int32]
  listener_removes : Ref[Int32]
}

///|
fn StubPlatform::new(mock : @mock.MockBackend) -> StubPlatform {
  {
    mock,
    calls: [],
    fail_engine: false,
    gltf_mode: Rig,
    fail_environment: false,
    fail_start_manager: 0,
    engine: None,
    unattached_mesh: None,
    env_kind: None,
    click_cb: None,
    click_x: 0.0,
    click_y: 0.0,
    pick_on_done: None,
    pick_on_error: None,
    detach_count: { val: 0, },
    listener_adds: { val: 0, },
    listener_removes: { val: 0, },
  }
}

///|
fn wb_rig_container(engine : @core.EngineContext) -> @core.AssetContainer {
  let doc = try! @gltf.parse_gltf_bytes(@gltf.fixture_animation_rig)
  let textures : Map[String, @texture.Texture2D] = Map([])
  let composites : Map[Int32, @texture.Texture2D] = Map([])
  try! @gltf.build_gltf_asset(engine, doc, textures, composites)
}

///|
fn wb_stub_env_textures(device : @gpu.Device) -> @texture.EnvironmentTextures {
  let desc = @gpu.TextureDescriptor::new(
    @gpu.Extent3D::new(1, 1),
    @gpu.TextureFormat::Rgba8Unorm,
    @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST,
  )
  let texture = device.create_texture(desc)
  let view = texture.create_view()
  let sampler = device.create_sampler()
  {
    specular_cube: texture,
    specular_cube_view: view,
    brdf_lut: texture,
    brdf_lut_view: view,
    cube_sampler: sampler,
    brdf_sampler: sampler,
    irradiance_sh: FixedArray::make(27, 0.0),
    spherical_harmonics: FixedArray::make(36, 0.0),
    lod_generation_scale: 1.0,
    lod_generation_offset: None,
  }
}

///|
impl FacadePlatform for StubPlatform with fn create_engine(
  self,
  canvas,
  on_done,
  on_error,
) -> Unit {
  let _ = canvas
  self.calls.push("create_engine")
  if self.fail_engine {
    on_error(@core.MoonbabyError::lite(70))
  } else {
    @core.create_engine_with(
      self.mock.gpu(),
      self.mock.surface(),
      options=@core.SurfaceOptions::new(msaa_samples=4),
      on_done=fn(engine) {
        self.engine = Some(engine)
        on_done(engine)
      },
      on_error~,
    )
  }
}

///|
impl FacadePlatform for StubPlatform with fn load_gltf(
  self,
  engine,
  url,
  on_done,
  on_error,
) -> Unit {
  self.calls.push("load_gltf:" + url)
  match self.gltf_mode {
    Fail => on_error(@core.MoonbabyError::lite(324, args=["404", url]))
    Rig => on_done(wb_rig_container(engine))
    RigAttachedElsewhere => {
      let container = wb_rig_container(engine)
      let other = @core.create_animation_manager()
      for group in container.animation_groups {
        let _ = try {
          @core.add_animation_group(other, group)
          true
        } catch {
          _ => false
        }
      }
      on_done(container)
    }
    DisposedEntity => {
      // Retiring a mesh through remove_from_scene disposes it; re-adding the
      // retired mesh raises upstream error 916 inside add_to_scene.
      let mesh = @core.create_box(engine)
      let scratch = @core.create_scene_context(engine.surfaces[0])
      try! @core.add_to_scene(scratch, mesh.as_entity())
      @core.remove_from_scene(scratch, mesh.as_entity())
      on_done(@core.AssetContainer::{
        entities: [@core.SceneEntity::Mesh(mesh)],
        animation_groups: [],
      })
    }
    PartiallyDisposedEntities => {
      let mesh = @core.create_box(engine)
      let scratch = @core.create_scene_context(engine.surfaces[0])
      try! @core.add_to_scene(scratch, mesh.as_entity())
      @core.remove_from_scene(scratch, mesh.as_entity())
      let fresh = @core.create_box(engine)
      self.unattached_mesh = Some(fresh)
      on_done(@core.AssetContainer::{
        entities: [
          @core.SceneEntity::Mesh(mesh),
          @core.SceneEntity::Mesh(fresh),
        ],
        animation_groups: [],
      })
    }
  }
}

///|
impl FacadePlatform for StubPlatform with fn load_environment(
  self,
  scene,
  kind,
  url,
  on_done,
  on_error,
) -> Unit {
  self.calls.push("load_environment:" + url)
  self.env_kind = Some(kind)
  if self.fail_environment {
    on_error(@core.MoonbabyError::lite(325))
  } else {
    on_done(wb_stub_env_textures(scene.surface.engine.device))
  }
}

///|
impl FacadePlatform for StubPlatform with fn attach_control(
  self,
  camera,
  canvas,
  scene,
) -> () -> Unit {
  let _ = camera
  let _ = canvas
  let _ = scene
  self.calls.push("attach_control")
  fn() { self.detach_count.val = self.detach_count.val + 1 }
}

///|
impl FacadePlatform for StubPlatform with fn start_engine(self, engine) -> Unit {
  let _ = engine
  self.calls.push("start_engine")
}

///|
impl FacadePlatform for StubPlatform with fn stop_engine(self, engine) -> Unit {
  let _ = engine
  self.calls.push("stop_engine")
}

///|
impl FacadePlatform for StubPlatform with fn resize_engine(self, engine) -> Unit {
  let _ = engine
  self.calls.push("resize_engine")
}

///|
impl FacadePlatform for StubPlatform with fn start_animation_manager(
  self,
  manager,
) -> Unit raise @core.MoonbabyError {
  let _ = manager
  self.calls.push("start_animation_manager")
  if self.fail_start_manager == 1 {
    raise @core.MoonbabyError::lite(999)
  } else if self.fail_start_manager == 2 {
    raise @core.MoonbabyError::gpu(
      @gpu.GpuError::new(@gpu.GpuErrorKind::Unsupported, "no rAF"),
    )
  }
  @core.animation_manager_set_running(manager, true)
}

///|
impl FacadePlatform for StubPlatform with fn stop_animation_manager(
  self,
  manager,
) -> Unit {
  let _ = manager
  self.calls.push("stop_animation_manager")
}

///|
impl FacadePlatform for StubPlatform with fn pick_async(
  self,
  picker,
  x,
  y,
  on_done,
  on_error,
) -> Unit {
  let _ = picker
  self.calls.push("pick_async:" + x.to_string() + "," + y.to_string())
  self.pick_on_done = Some(on_done)
  self.pick_on_error = Some(on_error)
}

///|
impl FacadePlatform for StubPlatform with fn add_canvas_click_listener(
  self,
  canvas,
  cb,
) -> Unit {
  let _ = canvas
  self.calls.push("add_click_listener")
  self.click_cb = Some(cb)
  self.listener_adds.val = self.listener_adds.val + 1
}

///|
impl FacadePlatform for StubPlatform with fn remove_canvas_click_listener(
  self,
  canvas,
  cb,
) -> Unit {
  let _ = canvas
  let _ = cb
  self.calls.push("remove_click_listener")
  self.listener_removes.val = self.listener_removes.val + 1
}

///|
impl FacadePlatform for StubPlatform with fn click_position(self, canvas, event) -> (
  Double,
  Double,
) {
  let _ = canvas
  let _ = event
  (self.click_x, self.click_y)
}

///|
priv struct ResolverCapture {
  resolved : Ref[@js.JsValue?]
  rejected : Ref[@js.JsValue?]
  resolvers : @js.JsValue
}

///|
fn wb_resolvers() -> ResolverCapture {
  let resolved : Ref[@js.JsValue?] = { val: None, }
  let rejected : Ref[@js.JsValue?] = { val: None, }
  let resolvers = @js.JsValue::object()
  resolvers.set("resolve", js_fn1(fn(v) { resolved.val = Some(v) }))
  resolvers.set("reject", js_fn1(fn(e) { rejected.val = Some(e) }))
  { resolved, rejected, resolvers, }
}

///|
fn wb_mount(
  stub : StubPlatform,
  options : @js.JsValue,
) -> (MountContext, FacadeApp?, ResolverCapture) {
  let capture = wb_resolvers()
  let platform : &FacadePlatform = stub
  let canvas = @js.JsValue::object()
  let (ctx, app) = mount_into(canvas, options, platform, capture.resolvers)
  (ctx, app, capture)
}

///|
fn wb_assert_error(capture : ResolverCapture, code : Int32) -> String raise {
  assert_true(capture.resolved.val is None)
  let rejected = capture.rejected.val.unwrap()
  assert_eq(rejected.get("code").as_int(), code)
  rejected.get("message").as_string()
}

///|
fn wb_test_engine(mock : @mock.MockBackend) -> @core.EngineContext {
  let result : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(engine) { result.val = Some(engine) },
    on_error=fn(err) { abort(@core.decode_error(err)) },
  )
  result.val.unwrap()
}

///|
test "parse_clip_argument accepts nullish, strings and rejects other values" {
  assert_eq(parse_clip_argument(@js.JsValue::undefined()), (true, None))
  assert_eq(parse_clip_argument(@js.JsValue::null()), (true, None))
  assert_eq(parse_clip_argument(wb_str("Walk")), (true, Some("Walk")))
  assert_eq(parse_clip_argument(wb_num(1.0)), (false, None))
}

///|
test "deliver_pick builds payloads for every optional shape" {
  let mock = @mock.MockBackend::new()
  let engine = wb_test_engine(mock)
  let recorder = js_make_recorder()
  let mesh = @core.create_box(engine)
  mesh.set_id(Some("mesh-1"))
  let info = @picking.PickingInfo::{
    hit: true,
    distance: 2.5,
    picked_point: Some(@math.Vec3::{ x: 1.0, y: 2.0, z: 3.0, }),
    picked_normal: None,
    picked_normal_world: None,
    picked_face_normal: None,
    picked_face_normal_world: None,
    picked_mesh: Some(mesh),
    face_id: 3,
    bu: 0.0,
    bv: 0.0,
    sub_mesh_id: 0,
    thin_instance_index: -1,
    ray: None,
  }
  deliver_pick(recorder, info)
  assert_eq(js_recorded_count(recorder), 1)
  let payload = js_recorded_get(recorder, 0)
  assert_true(payload.get("hit").as_bool())
  assert_eq(payload.get("id").as_string(), "mesh-1")
  assert_eq(payload.get("distance").as_double(), 2.5)
  assert_eq(payload.get("faceId").as_int(), 3)
  assert_eq(payload.get("thinInstanceIndex").as_int(), -1)
  let point = payload.get("point")
  assert_eq(js_array_length(point), 3)
  assert_eq(js_array_get(point, 1).as_double(), 2.0)
  // A mesh without an id and a missed pick produce null fields.
  let plain = @core.create_box(engine)
  let second = @picking.PickingInfo::{
    hit: false,
    distance: 0.0,
    picked_point: None,
    picked_normal: None,
    picked_normal_world: None,
    picked_face_normal: None,
    picked_face_normal_world: None,
    picked_mesh: Some(plain),
    face_id: -1,
    bu: 0.0,
    bv: 0.0,
    sub_mesh_id: 0,
    thin_instance_index: -1,
    ray: None,
  }
  deliver_pick(recorder, second)
  let second_payload = js_recorded_get(recorder, 1)
  assert_true(second_payload.get("id").is_null())
  assert_true(second_payload.get("point").is_null())
  let third = @picking.PickingInfo::{
    hit: false,
    distance: 0.0,
    picked_point: None,
    picked_normal: None,
    picked_normal_world: None,
    picked_face_normal: None,
    picked_face_normal_world: None,
    picked_mesh: None,
    face_id: -1,
    bu: 0.0,
    bv: 0.0,
    sub_mesh_id: 0,
    thin_instance_index: -1,
    ray: None,
  }
  deliver_pick(recorder, third)
  assert_true(js_recorded_get(recorder, 2).get("id").is_null())
}

///|
test "mount minimal scene resolves, exposes methods and disposes once" {
  let mock = @mock.MockBackend::new()
  let stub = StubPlatform::new(mock)
  let (_ctx, app_opt, capture) = wb_mount(stub, @js.JsValue::undefined())
  assert_true(capture.rejected.val is None)
  let js_app = capture.resolved.val.unwrap()
  let app = app_opt.unwrap()
  for
    name in [
      "setCamera", "resize", "playAnimation", "pauseAnimation", "stopAnimation",
      "seekAnimation", "capture", "dispose",
    ] {
    assert_true(js_is_function(js_app.get(name)))
  }
  assert_true(stub.calls.contains("create_engine"))
  assert_true(stub.calls.contains("attach_control"))
  assert_true(stub.calls.contains("start_engine"))
  assert_false(stub.calls.contains("start_animation_manager"))
  assert_true(app.manager is None)
  assert_true(app.picker is None)
  assert_eq(app.groups.length(), 0)
  assert_eq(app.current_clip, 0)
  // Empty-scene animation methods are silent no-ops.
  let _ = js_call1(js_app, "playAnimation", @js.JsValue::undefined())
  let _ = js_call1(js_app, "pauseAnimation", wb_str("missing"))
  let _ = js_call1(js_app, "stopAnimation", wb_num(1.0))
  let _ = js_call1(js_app, "playAnimation", wb_str("missing"))
  let _ = js_call2(
    js_app,
    "seekAnimation",
    wb_num(0.5),
    @js.JsValue::undefined(),
  )
  let _ = js_call2(
    js_app,
    "seekAnimation",
    wb_str("x"),
    @js.JsValue::undefined(),
  )
  let _ = js_call2(
    js_app,
    "seekAnimation",
    @js.JsValue::from_double(@double.infinity),
    @js.JsValue::undefined(),
  )
  let _ = js_call2(js_app, "seekAnimation", wb_num(0.5), wb_num(1.0))
  // setCamera validates and applies its spec.
  let _ = js_call1(js_app, "setCamera", @js.JsValue::null())
  let _ = js_call1(js_app, "setCamera", wb_obj([("alpha", wb_num(0.25))]))
  assert_eq(app.camera.alpha, 0.25)
  let _ = js_call1(js_app, "setCamera", wb_obj([("radius", wb_num(7.0))]))
  assert_eq(app.camera.radius, 7.0)
  let _ = js_call1(
    js_app,
    "setCamera",
    wb_obj([
      ("alpha", wb_num(0.5)),
      ("beta", wb_num(1.0)),
      ("radius", wb_num(2.0)),
      ("target", wb_arr([wb_num(1.0), wb_num(2.0), wb_num(3.0)])),
    ]),
  )
  assert_eq(app.camera.alpha, 0.5)
  assert_eq(app.camera.beta, 1.0)
  assert_eq(app.camera.radius, 2.0)
  assert_eq(app.camera.target.x(), 1.0)
  // resize forwards to the platform.
  let _ = js_call0(js_app, "resize")
  assert_true(stub.calls.contains("resize_engine"))
  // capture returns a pending promise object.
  let pending = js_call0(js_app, "capture")
  assert_true(js_is_function(pending.get("then")))
  js_swallow_promise(pending)
  // A capture queued but not serviced by a frame must reject on dispose rather
  // than leave its JavaScript promise pending forever.
  let queued_capture = wb_resolvers()
  app.capture_into(queued_capture.resolvers)
  assert_true(queued_capture.rejected.val is None)
  // An unrelated completion must not consume another capture's pending entry.
  app.finish_capture(wb_resolvers().resolvers)
  assert_eq(app.pending_captures.length(), 2)
  // dispose releases the controls and engine.
  let _ = js_call0(js_app, "dispose")
  assert_true(app.disposed)
  assert_eq(app.pending_captures.length(), 0)
  // A late completion for an already rejected capture finds no pending entry.
  app.finish_capture(wb_resolvers().resolvers)
  assert_eq(queued_capture.rejected.val.unwrap().get("code").as_int(), -1)
  assert_true(
    queued_capture.rejected.val
    .unwrap()
    .get("message")
    .as_string()
    .contains("disposed"),
  )
  assert_true(stub.calls.contains("stop_engine"))
  assert_eq(stub.detach_count.val, 1)
  assert_eq(stub.listener_removes.val, 0)
  // Second dispose and post-dispose methods are no-ops.
  let _ = js_call0(js_app, "dispose")
  let _ = js_call1(js_app, "setCamera", wb_obj([("radius", wb_num(1.0))]))
  let _ = js_call1(js_app, "playAnimation", wb_str("x"))
  let _ = js_call1(js_app, "pauseAnimation", @js.JsValue::undefined())
  let _ = js_call1(js_app, "stopAnimation", @js.JsValue::undefined())
  let _ = js_call0(js_app, "resize")
  let _ = js_call2(
    js_app,
    "seekAnimation",
    wb_num(0.5),
    @js.JsValue::undefined(),
  )
  assert_eq(stub.engine.unwrap().disposed, true)
  // capture after dispose rejects with a facade error.
  let post = wb_resolvers()
  app.capture_into(post.resolvers)
  assert_eq(post.rejected.val.unwrap().get("code").as_int(), -1)
}

///|
test "mount full scene wires model, environment, shadows, primitives, animation and picking" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(64, 1)
  mock.set_mapped_bytes(Bytes::make(256, b'\x00'))
  let stub = StubPlatform::new(mock)
  let recorder = js_make_recorder()
  // Configure the stub before it is wrapped as a trait object.
  let options = wb_obj([
    ("model", wb_str("/assets/animated.glb")),
    ("environment", wb_str("/assets/sky.hdr")),
    ("camera", wb_obj([("alpha", wb_num(1.0)), ("radius", wb_num(5.0))])),
    ("shadows", wb_bool(true)),
    ("background", wb_str("#336699")),
    (
      "primitives",
      wb_arr([
        wb_obj([
          ("kind", wb_str("sphere")),
          ("diameter", wb_num(2.0)),
          ("position", wb_arr([wb_num(1.0), wb_num(2.0), wb_num(3.0)])),
          (
            "rotation",
            wb_arr([wb_num(0.0), wb_num(0.0), wb_num(0.0), wb_num(1.0)]),
          ),
          ("scale", wb_arr([wb_num(1.0), wb_num(1.0), wb_num(1.0)])),
          (
            "material",
            wb_obj([
              ("type", wb_str("pbr")),
              ("baseColor", wb_str("#ff8800")),
              ("metallic", wb_num(0.25)),
              ("roughness", wb_num(0.5)),
              ("emissive", wb_str("#102030")),
              ("alpha", wb_num(0.9)),
            ]),
          ),
        ]),
        wb_obj([
          ("kind", wb_str("box")),
          (
            "material",
            wb_obj([
              ("type", wb_str("standard")),
              ("baseColor", wb_str("#00ff00")),
              ("emissive", wb_str("#112233")),
              ("alpha", wb_num(0.5)),
            ]),
          ),
        ]),
        wb_obj([
          ("kind", wb_str("ground")),
          ("material", wb_obj([("type", wb_str("pbr"))])),
        ]),
        wb_obj([
          ("kind", wb_str("plane")),
          ("material", wb_obj([("type", wb_str("standard"))])),
        ]),
        wb_obj([("kind", wb_str("torus"))]),
      ]),
    ),
    (
      "animation",
      wb_obj([("clip", wb_str("BoneMove")), ("loop", wb_bool(true))]),
    ),
    (
      "toneMapping",
      wb_obj([("exposure", wb_num(0.9)), ("contrast", wb_num(1.1))]),
    ),
    ("onPick", recorder),
  ])
  let (ctx, app_opt, capture) = wb_mount(stub, options)
  assert_true(capture.rejected.val is None)
  let js_app = capture.resolved.val.unwrap()
  let app = app_opt.unwrap()
  let engine = ctx.engine.unwrap()
  let scene = ctx.scene.unwrap()
  assert_true(stub.calls.contains("load_gltf:/assets/animated.glb"))
  assert_true(stub.calls.contains("load_environment:/assets/sky.hdr"))
  assert_true(stub.env_kind.unwrap() is EnvironmentKind::Hdr)
  assert_true(stub.calls.contains("attach_control"))
  assert_true(stub.calls.contains("start_animation_manager"))
  assert_true(stub.calls.contains("start_engine"))
  assert_true(stub.calls.contains("add_click_listener"))
  // Camera overrides came from the spec.
  assert_eq(ctx.camera.unwrap().alpha, 1.0)
  assert_eq(ctx.camera.unwrap().radius, 5.0)
  // Background applied and image processing ran before registration.
  assert_eq(scene.clear_color.r, 0.2)
  assert_eq(scene.clear_color.g, 0.4)
  assert_eq(scene.clear_color.b, 0.6)
  assert_true(scene.image_processing.exposure == 0.9)
  assert_true(scene.registered)
  // Every mesh (5 primitives + 3 rig meshes) receives shadows.
  assert_eq(scene.meshes.length(), 8)
  for mesh in scene.meshes {
    assert_true(mesh.receive_shadows())
  }
  // Animation: clip resolved by name, all groups looping, manager running.
  assert_eq(app.groups.length(), 3)
  for group in app.groups {
    assert_true(group.loop_animation)
  }
  assert_eq(app.groups[1].name, "BoneMove")
  assert_false(app.groups[0].is_playing)
  assert_false(app.groups[2].is_playing)
  assert_true(app.groups[1].is_playing)
  assert_eq(app.current_clip, 1)
  assert_true(app.manager.unwrap().running)
  // Picking: click uses CSS coordinates and the recorded JS callback runs.
  stub.click_x = 12.0
  stub.click_y = 34.0
  let click = stub.click_cb.unwrap()
  click(wb_event(12.0, 34.0))
  assert_true(stub.calls.contains("pick_async:12,34"))
  let picked_mesh = @core.create_box(engine)
  picked_mesh.set_id(Some("mesh-7"))
  stub.pick_on_done.unwrap()(@picking.PickingInfo::{
    hit: true,
    distance: 1.5,
    picked_point: Some(@math.Vec3::{ x: 1.0, y: 2.0, z: 3.0, }),
    picked_normal: None,
    picked_normal_world: None,
    picked_face_normal: None,
    picked_face_normal_world: None,
    picked_mesh: Some(picked_mesh),
    face_id: 5,
    bu: 0.0,
    bv: 0.0,
    sub_mesh_id: 0,
    thin_instance_index: -1,
    ray: None,
  })
  assert_eq(js_recorded_count(recorder), 1)
  let payload = js_recorded_get(recorder, 0)
  assert_true(payload.get("hit").as_bool())
  assert_eq(payload.get("id").as_string(), "mesh-7")
  assert_eq(js_array_get(payload.get("point"), 0).as_double(), 1.0)
  // The pick error callback is a silent no-op.
  stub.pick_on_error.unwrap()(@core.MoonbabyError::lite(1))
  // App animation methods manipulate the group state.
  let _ = js_call1(js_app, "playAnimation", wb_str("MoveRight"))
  assert_eq(app.current_clip, 0)
  assert_true(app.groups[0].is_playing)
  let _ = js_call1(js_app, "playAnimation", wb_str("Nope"))
  assert_eq(app.current_clip, 0)
  let _ = js_call1(js_app, "pauseAnimation", @js.JsValue::undefined())
  assert_false(app.groups[0].is_playing)
  let _ = js_call1(js_app, "stopAnimation", wb_str("BoneMove"))
  assert_eq(app.current_clip, 1)
  assert_eq(app.groups[1].current_time, 0.0)
  let _ = js_call2(js_app, "seekAnimation", wb_num(0.5), wb_str("BoneMove"))
  assert_eq(app.groups[1].current_time, 0.5)
  assert_eq(app.groups[1].is_playing, false)
  let _ = js_call2(
    js_app,
    "seekAnimation",
    wb_num(0.25),
    @js.JsValue::undefined(),
  )
  assert_eq(app.groups[1].current_time, 0.25)
  // capture reads back a frame into { width, height, data }.
  let shot_capture = wb_resolvers()
  app.capture_into(shot_capture.resolvers)
  try! @core.render_frame(engine, 16.0)
  let shot = shot_capture.resolved.val.unwrap()
  assert_eq(shot.get("width").as_int(), 64)
  assert_eq(shot.get("height").as_int(), 1)
  assert_eq(js_byte_length(shot.get("data")), 256)
  assert_eq(app.pending_captures.length(), 0)
  // A too-short mapped range reports through the capture rejection path.
  mock.set_mapped_bytes(b"\x00\x01")
  let bad_capture = wb_resolvers()
  app.capture_into(bad_capture.resolvers)
  try! @core.render_frame(engine, 16.0)
  let failure = bad_capture.rejected.val.unwrap()
  assert_eq(failure.get("code").as_int(), -1)
  assert_true(failure.get("message").as_string().contains("capture_screenshot"))
  assert_eq(app.pending_captures.length(), 0)
  // dispose tears everything down including the picker and manager.
  let _ = js_call0(js_app, "dispose")
  assert_true(stub.calls.contains("stop_animation_manager"))
  assert_true(stub.calls.contains("remove_click_listener"))
  assert_eq(stub.listener_removes.val, 1)
  assert_eq(stub.detach_count.val, 1)
  assert_true(app.disposed)
}

///|
test "mount failure paths reject and release partial resources" {
  // Engine creation fails: nothing to release.
  let stub = StubPlatform::new(@mock.MockBackend::new())
  stub.fail_engine = true
  let (ctx, app_opt, capture) = wb_mount(stub, @js.JsValue::undefined())
  let message = wb_assert_error(capture, 70)
  assert_true(message.length() > 0)
  assert_true(app_opt is None)
  assert_true(ctx.engine is None)
  assert_false(stub.calls.contains("stop_engine"))
  // glTF failure: scene and engine are released.
  let stub = StubPlatform::new(@mock.MockBackend::new())
  stub.gltf_mode = StubGltfMode::Fail
  let (ctx, app_opt, capture) = wb_mount(
    stub,
    wb_obj([("model", wb_str("/missing.glb"))]),
  )
  let message = wb_assert_error(capture, 324)
  assert_true(message.contains("404"))
  assert_true(app_opt is None)
  assert_true(ctx.scene.unwrap().disposed)
  assert_true(ctx.engine.unwrap().disposed)
  assert_true(stub.calls.contains("stop_engine"))
  // Environment failure releases the scene.
  let stub = StubPlatform::new(@mock.MockBackend::new())
  stub.fail_environment = true
  let (ctx, app_opt, capture) = wb_mount(
    stub,
    wb_obj([("environment", wb_str("/assets/x.env"))]),
  )
  let _ = wb_assert_error(capture, 325)
  assert_true(app_opt is None)
  assert_true(stub.env_kind.unwrap() is EnvironmentKind::EnvFile)
  assert_true(ctx.scene.unwrap().disposed)
  // add_to_scene failure on a disposed loader mesh rejects with upstream 916.
  let stub = StubPlatform::new(@mock.MockBackend::new())
  stub.gltf_mode = StubGltfMode::DisposedEntity
  let (ctx, app_opt, capture) = wb_mount(
    stub,
    wb_obj([("model", wb_str("/assets/bad.glb"))]),
  )
  let _ = wb_assert_error(capture, 916)
  assert_true(app_opt is None)
  assert_true(ctx.scene.unwrap().disposed)
  // A partial container add also retires entities the failing add never reached.
  let stub = StubPlatform::new(@mock.MockBackend::new())
  stub.gltf_mode = StubGltfMode::PartiallyDisposedEntities
  let (ctx, app_opt, capture) = wb_mount(
    stub,
    wb_obj([("model", wb_str("/assets/partial.glb"))]),
  )
  let _ = wb_assert_error(capture, 916)
  assert_true(app_opt is None)
  let fresh = stub.unattached_mesh.unwrap()
  let fresh_retired = try {
    @core.add_to_scene(ctx.scene.unwrap(), fresh.as_entity())
    false
  } catch {
    @core.MoonbabyError::LiteError(916, _) => true
    _ => false
  }
  assert_true(fresh_retired)
  // Animation groups owned by another manager reject and release.
  let stub = StubPlatform::new(@mock.MockBackend::new())
  stub.gltf_mode = StubGltfMode::RigAttachedElsewhere
  let (ctx, app_opt, capture) = wb_mount(
    stub,
    wb_obj([("model", wb_str("/assets/rig.glb"))]),
  )
  let rejected = capture.rejected.val.unwrap()
  assert_eq(rejected.get("code").as_int(), -1)
  assert_true(rejected.get("message").as_string().contains("already attached"))
  assert_true(app_opt is None)
  assert_true(ctx.manager is None)
  assert_true(ctx.scene.unwrap().disposed)
  // Animation manager start failure (upstream error code) with picking wired.
  let stub = StubPlatform::new(@mock.MockBackend::new())
  stub.fail_start_manager = 1
  let (ctx, app_opt, capture) = wb_mount(
    stub,
    wb_obj([
      ("model", wb_str("/assets/rig.glb")),
      ("onPick", js_make_recorder()),
    ]),
  )
  let _ = wb_assert_error(capture, 999)
  assert_true(stub.calls.contains("stop_animation_manager"))
  assert_true(stub.calls.contains("remove_click_listener"))
  assert_true(app_opt is None)
  assert_true(ctx.scene.unwrap().disposed)
  assert_eq(stub.detach_count.val, 1)
  // Animation manager start failure (GPU error has no upstream code).
  let stub = StubPlatform::new(@mock.MockBackend::new())
  stub.fail_start_manager = 2
  let (_ctx, _app_opt, capture) = wb_mount(
    stub,
    wb_obj([("model", wb_str("/assets/rig.glb"))]),
  )
  let _ = wb_assert_error(capture, -1)
  // Invalid options reject before creating any resource.
  let stub = StubPlatform::new(@mock.MockBackend::new())
  let (_ctx, app_opt, capture) = wb_mount(
    stub,
    wb_obj([("model", wb_num(1.0))]),
  )
  let missing = wb_assert_error(capture, -1)
  assert_eq(missing, "model must be a string")
  assert_true(app_opt is None)
  assert_eq(stub.calls.length(), 0)
}

///|
test "mount .env environment, autoplay off and unknown clip name" {
  let stub = StubPlatform::new(@mock.MockBackend::new())
  let (_ctx, app_opt, capture) = wb_mount(
    stub,
    wb_obj([
      ("model", wb_str("/assets/rig.glb")),
      ("environment", wb_str("/assets/studio.env")),
      ("animation", wb_obj([("clip", wb_str("Nope"))])),
    ]),
  )
  assert_true(capture.rejected.val is None)
  assert_true(stub.env_kind.unwrap() is EnvironmentKind::EnvFile)
  let app = app_opt.unwrap()
  // Unknown clip name skips autoplay and keeps the first group selected.
  assert_eq(app.current_clip, 0)
  for group in app.groups {
    assert_false(group.is_playing)
  }
  // autoplay=false skips play entirely.
  let stub2 = StubPlatform::new(@mock.MockBackend::new())
  let (_ctx2, app2_opt, capture2) = wb_mount(
    stub2,
    wb_obj([
      ("model", wb_str("/assets/rig.glb")),
      ("animation", wb_obj([("autoplay", wb_bool(false))])),
    ]),
  )
  assert_true(capture2.rejected.val is None)
  let app2 = app2_opt.unwrap()
  for group in app2.groups {
    assert_false(group.is_playing)
  }
}

///|
extern "js" fn js_is_promise(v : @js.JsValue) -> Bool = "(v) => v instanceof Promise"

///|
extern "js" fn js_swallow_promise(v : @js.JsValue) -> Unit = "(v) => { v.catch(() => {}); }"

///|
test "mount and mount_with_platform return promises" {
  let mock = @mock.MockBackend::new()
  let stub = StubPlatform::new(mock)
  let platform : &FacadePlatform = stub
  let canvas = @js.JsValue::object()
  let promise = mount_with_platform(canvas, @js.JsValue::undefined(), platform)
  assert_true(js_is_promise(promise))
  js_swallow_promise(promise)
  // The production entry uses WebPlatform; Node has no navigator.gpu, so it
  // rejects (and the rejection is swallowed by the test).
  let failing = mount(canvas, @js.JsValue::undefined())
  assert_true(js_is_promise(failing))
  js_swallow_promise(failing)
}
