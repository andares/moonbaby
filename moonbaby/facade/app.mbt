// The runtime application object returned by `mount`: MoonBit state plus the
// JS-facing methods attached to the resolved app object.

///|
pub struct FacadeApp {
  engine : @core.EngineContext
  scene : @core.SceneContext
  camera : @core.ArcRotateCamera
  platform : &FacadePlatform
  canvas : @js.JsValue
  groups : Array[@core.AnimationGroup]
  mut current_clip : Int32
  manager : @core.AnimationManager?
  picker : @picking.GpuPicker?
  detach_control : () -> Unit
  click_handler : ((@js.JsValue) -> Unit)?
  pending_captures : Array[@js.JsValue]
  mut disposed : Bool
}

///|
fn resolve_clip_index(
  groups : Array[@core.AnimationGroup],
  name : String?,
) -> Int32 {
  match name {
    None => if groups.length() > 0 { 0 } else { -1 }
    Some(target) => {
      for i = 0; i < groups.length(); i = i + 1 {
        if groups[i].name == target {
          return i
        }
      }
      -1
    }
  }
}

///|
fn apply_camera_spec(camera : @core.ArcRotateCamera, spec : CameraSpec) -> Unit {
  match spec.alpha {
    Some(v) => camera.set_alpha(v)
    None => ()
  }
  match spec.beta {
    Some(v) => camera.set_beta(v)
    None => ()
  }
  match spec.radius {
    Some(v) => camera.set_radius(v)
    None => ()
  }
  match spec.target {
    Some(t) => camera.target.set(t.x, t.y, t.z)
    None => ()
  }
}

///|
fn parse_clip_argument(value : @js.JsValue) -> (Bool, String?) {
  if value.is_nullish() {
    (true, None)
  } else if js_typeof(value) == "string" {
    (true, Some(value.as_string()))
  } else {
    (false, None)
  }
}

///|
fn FacadeApp::resolve_group(
  self : FacadeApp,
  name : String?,
) -> @core.AnimationGroup? {
  if self.groups.length() == 0 {
    return None
  }
  match name {
    None => Some(self.groups[self.current_clip])
    Some(explicit) => {
      let index = resolve_clip_index(self.groups, Some(explicit))
      if index >= 0 {
        self.current_clip = index
        Some(self.groups[index])
      } else {
        None
      }
    }
  }
}

///|
fn FacadeApp::resolve_js_clip(
  self : FacadeApp,
  value : @js.JsValue,
) -> @core.AnimationGroup? {
  if self.disposed {
    return None
  }
  let (ok, name) = parse_clip_argument(value)
  if !ok {
    return None
  }
  self.resolve_group(name)
}

///|
fn FacadeApp::set_camera_from_js(self : FacadeApp, value : @js.JsValue) -> Unit {
  if self.disposed {
    return
  }
  let spec = parse_camera_spec(value, "camera") catch {
    FacadeError::InvalidOption(_) => return
  }
  apply_camera_spec(self.camera, spec)
}

///|
fn FacadeApp::resize_from_js(self : FacadeApp) -> Unit {
  if self.disposed {
    return
  }
  self.platform.resize_engine(self.engine)
}

///|
fn FacadeApp::play_from_js(self : FacadeApp, value : @js.JsValue) -> Unit {
  match self.resolve_js_clip(value) {
    Some(group) => @core.play_animation(group)
    None => ()
  }
}

///|
fn FacadeApp::pause_from_js(self : FacadeApp, value : @js.JsValue) -> Unit {
  match self.resolve_js_clip(value) {
    Some(group) => @core.pause_animation(group)
    None => ()
  }
}

///|
fn FacadeApp::stop_from_js(self : FacadeApp, value : @js.JsValue) -> Unit {
  match self.resolve_js_clip(value) {
    Some(group) => @core.stop_animation(group)
    None => ()
  }
}

///|
fn FacadeApp::seek_from_js(
  self : FacadeApp,
  seconds_value : @js.JsValue,
  name_value : @js.JsValue,
) -> Unit {
  if self.disposed {
    return
  }
  if js_typeof(seconds_value) != "number" {
    return
  }
  if !js_is_finite(seconds_value) {
    return
  }
  let (ok, name) = parse_clip_argument(name_value)
  if !ok {
    return
  }
  let seconds = seconds_value.as_double()
  match self.resolve_group(name) {
    Some(group) =>
      @core.go_to_frame(group, seconds * group.frame_rate, engine=self.engine)
    None => ()
  }
}

///|
fn FacadeApp::capture_js(self : FacadeApp) -> @js.JsValue {
  let resolvers = js_promise_with_resolvers()
  self.capture_into(resolvers)
  js_promise_of(resolvers)
}

///|
fn FacadeApp::finish_capture(self : FacadeApp, resolvers : @js.JsValue) -> Unit {
  for i = 0; i < self.pending_captures.length(); i = i + 1 {
    if physical_equal(self.pending_captures[i], resolvers) {
      let _ = self.pending_captures.remove(i)
      return
    }
  }
}

///|
fn FacadeApp::capture_into(self : FacadeApp, resolvers : @js.JsValue) -> Unit {
  if self.disposed {
    js_reject(resolvers, error_object(-1, "moonbaby: app is disposed"))
    return
  }
  self.pending_captures.push(resolvers)
  @core.capture_screenshot(
    self.scene.surface,
    on_done=fn(shot) {
      self.finish_capture(resolvers)
      js_resolve(resolvers, screenshot_object(shot))
    },
    on_error=fn(err) {
      self.finish_capture(resolvers)
      js_reject(resolvers, moonbaby_error_object(err))
    },
  )
}

///|
fn FacadeApp::dispose(self : FacadeApp) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  // Core disposal clears the screenshot queue, so reject facade-owned capture
  // promises here instead of leaving their callers pending forever.
  let pending = self.pending_captures.copy()
  self.pending_captures.clear()
  for resolvers in pending {
    js_reject(resolvers, error_object(-1, "moonbaby: app is disposed"))
  }
  self.platform.stop_engine(self.engine)
  match self.manager {
    Some(manager) => self.platform.stop_animation_manager(manager)
    None => ()
  }
  match self.picker {
    Some(picker) => @picking.dispose_picker(picker)
    None => ()
  }
  match self.click_handler {
    Some(handler) =>
      self.platform.remove_canvas_click_listener(self.canvas, handler)
    None => ()
  }
  (self.detach_control)()
  @core.dispose_scene(self.scene)
  @core.dispose_engine(self.engine)
}

///|
fn FacadeApp::to_js(self : FacadeApp) -> @js.JsValue {
  let app = @js.JsValue::object()
  app.set(
    "setCamera",
    js_fn1(fn(value : @js.JsValue) { self.set_camera_from_js(value) }),
  )
  app.set("resize", js_fn0(fn() { self.resize_from_js() }))
  app.set(
    "playAnimation",
    js_fn1(fn(value : @js.JsValue) { self.play_from_js(value) }),
  )
  app.set(
    "pauseAnimation",
    js_fn1(fn(value : @js.JsValue) { self.pause_from_js(value) }),
  )
  app.set(
    "stopAnimation",
    js_fn1(fn(value : @js.JsValue) { self.stop_from_js(value) }),
  )
  app.set(
    "seekAnimation",
    js_fn2(fn(seconds : @js.JsValue, name : @js.JsValue) {
      self.seek_from_js(seconds, name)
    }),
  )
  app.set("capture", js_fn_value0(fn() { self.capture_js() }))
  app.set("dispose", js_fn0(fn() { self.dispose() }))
  app
}
