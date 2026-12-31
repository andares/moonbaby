// JS-facing exports of the facade package. Only `mount` carries an
// `#export_name`, so DCE keeps just the mount-reachable code.

///|
/// Mounts a moonbaby scene on `canvas` and resolves with the app object.
/// Rejects with `{ code, message }` when the options are invalid or a resource
/// fails to load (the partially built scene is released first).
#export_name("mount")
pub fn mount(canvas : @js.JsValue, options : @js.JsValue) -> @js.JsValue {
  let web = WebPlatform::new()
  let platform : &FacadePlatform = web
  mount_with_platform(canvas, options, platform)
}
