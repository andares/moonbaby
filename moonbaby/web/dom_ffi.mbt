// Thin DOM / window FFI shells for the js-only `moonbaby/web` boundary package.
// Every function here is a straight delegation; all branching and policy live
// in the MoonBit files (`engine_dom.mbt`, `controls.mbt`).

///|
extern "js" fn js_get_by_id(id : String) -> @js.JsValue =
  #|(id) => {
  #|  if (typeof document === 'undefined' || !document) return null;
  #|  return document.getElementById(id);
  #|}

///|
extern "js" fn js_get(obj : @js.JsValue, key : String) -> @js.JsValue =
  #|(o, k) => (o === null || o === undefined) ? null : o[k]

///|
extern "js" fn js_call(
  obj : @js.JsValue,
  name : String,
  args : FixedArray[@js.JsValue],
) -> @js.JsValue =
  #|(o, n, a) => {
  #|  if (o === null || o === undefined || typeof o[n] !== 'function') return null;
  #|  return o[n](...a);
  #|}

///|
extern "js" fn js_set_size(
  canvas : @js.JsValue,
  width : Int32,
  height : Int32,
) -> Unit =
  #|(c, w, h) => { c.width = w; c.height = h; }

///|
extern "js" fn js_device_pixel_ratio() -> Double =
  #|() => globalThis.devicePixelRatio || 1

///|
extern "js" fn js_add_listener(
  target : @js.JsValue,
  event : String,
  cb : (@js.JsValue) -> Unit,
  non_passive : Bool,
) -> Unit =
  #|(t, ev, cb, np) => {
  #|  if (t && typeof t.addEventListener === 'function') {
  #|    t.addEventListener(ev, cb, np ? { passive: false } : undefined);
  #|  }
  #|}

///|
extern "js" fn js_remove_listener(
  target : @js.JsValue,
  event : String,
  cb : (@js.JsValue) -> Unit,
) -> Unit =
  #|(t, ev, cb) => {
  #|  if (t && typeof t.removeEventListener === 'function') {
  #|    t.removeEventListener(ev, cb);
  #|  }
  #|}

///|
extern "js" fn js_has_raf() -> Bool =
  #|() => typeof globalThis.requestAnimationFrame === 'function'

///|
extern "js" fn js_request_animation_frame(cb : (Double) -> Unit) -> Int32 =
  #|(cb) => globalThis.requestAnimationFrame((now) => cb(now))

///|
extern "js" fn js_cancel_animation_frame(id : Int32) -> Unit =
  #|(id) => { if (typeof globalThis.cancelAnimationFrame === 'function') globalThis.cancelAnimationFrame(id); }
