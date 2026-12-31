// Production `FacadePlatform` backed by the browser DOM boundary (`@web`).

///|
pub struct WebPlatform {
  unit : Unit
}

///|
pub fn WebPlatform::new() -> WebPlatform {
  { unit: (), }
}

///|
pub impl FacadePlatform for WebPlatform with fn create_engine(
  self,
  canvas,
  on_done,
  on_error,
) -> Unit {
  let _ = self
  @web.create_engine(
    canvas,
    options=@core.SurfaceOptions::new(msaa_samples=4),
    on_done~,
    on_error~,
  )
}

///|
pub impl FacadePlatform for WebPlatform with fn load_gltf(
  self,
  engine,
  url,
  on_done,
  on_error,
) -> Unit {
  let _ = self
  @web.load_gltf(engine, @web.GltfSource::Url(url), on_done~, on_error~)
}

///|
pub impl FacadePlatform for WebPlatform with fn load_environment(
  self,
  scene,
  kind,
  url,
  on_done,
  on_error,
) -> Unit {
  let _ = self
  match kind {
    Hdr =>
      @web.load_hdr_environment(
        scene,
        url,
        options=@web.HdrLoadOptions::new(face_size=64, use_cubemap_skybox=true),
        on_done~,
        on_error~,
      )
    EnvFile => @web.load_environment(scene, url, on_done~, on_error~)
  }
}

///|
pub impl FacadePlatform for WebPlatform with fn attach_control(
  self,
  camera,
  canvas,
  scene,
) -> () -> Unit {
  let _ = self
  @web.attach_control(camera, canvas, scene~)
}

///|
pub impl FacadePlatform for WebPlatform with fn start_engine(self, engine) -> Unit {
  let _ = self
  @web.start_engine(engine)
}

///|
pub impl FacadePlatform for WebPlatform with fn stop_engine(self, engine) -> Unit {
  let _ = self
  @web.stop_engine(engine)
}

///|
pub impl FacadePlatform for WebPlatform with fn resize_engine(self, engine) -> Unit {
  let _ = self
  @web.resize_engine(engine)
}

///|
pub impl FacadePlatform for WebPlatform with fn start_animation_manager(
  self,
  manager,
) -> Unit raise @core.MoonbabyError {
  let _ = self
  @web.start_animation_manager(manager)
}

///|
pub impl FacadePlatform for WebPlatform with fn stop_animation_manager(
  self,
  manager,
) -> Unit {
  let _ = self
  @web.stop_animation_manager(manager)
}

///|
pub impl FacadePlatform for WebPlatform with fn pick_async(
  self,
  picker,
  x,
  y,
  on_done,
  on_error,
) -> Unit {
  let _ = self
  @web.pick_async(picker, x, y, on_done~, on_error~)
}

///|
pub impl FacadePlatform for WebPlatform with fn add_canvas_click_listener(
  self,
  canvas,
  cb,
) -> Unit {
  let _ = self
  js_add_click_listener(canvas, cb)
}

///|
pub impl FacadePlatform for WebPlatform with fn remove_canvas_click_listener(
  self,
  canvas,
  cb,
) -> Unit {
  let _ = self
  js_remove_click_listener(canvas, cb)
}

///|
pub impl FacadePlatform for WebPlatform with fn click_position(
  self,
  canvas,
  event,
) -> (Double, Double) {
  let _ = self
  (js_click_x(canvas, event), js_click_y(canvas, event))
}
