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
extern "js" fn js_has_cancel_raf() -> Bool =
  #|() => typeof globalThis.cancelAnimationFrame === 'function'

///|
extern "js" fn js_cancel_animation_frame(id : Int32) -> Unit =
  #|(id) => { if (typeof globalThis.cancelAnimationFrame === 'function') globalThis.cancelAnimationFrame(id); }

///|
/// Weak surface→canvas bindings. A WeakMap avoids retaining disposed engines,
/// their SurfaceContext objects and DOM canvases for the process lifetime.
extern "js" fn js_weak_map_new() -> @js.JsValue = "() => new WeakMap()"

///|
extern "js" fn js_weak_map_set(
  map : @js.JsValue,
  key : @core.SurfaceContext,
  value : @js.JsValue,
) -> Unit = "(m, k, v) => m.set(k, v)"

///|
extern "js" fn js_weak_map_get(
  map : @js.JsValue,
  key : @core.SurfaceContext,
) -> @js.JsValue = "(m, k) => m.get(k)"

///|
/// Length of a JS array-like (`e.changedTouches` / `e.touches`); 0 when
/// missing or nullish.
extern "js" fn js_array_len(value : @js.JsValue) -> Int32 =
  #|(v) => (v && typeof v.length === 'number') ? v.length : 0

///|
/// Reads element `index` of a JS array-like, or `null` when out of range.
extern "js" fn js_array_at(value : @js.JsValue, index : Int32) -> @js.JsValue =
  #|(v, i) => (v && i >= 0 && i < v.length) ? v[i] : null
