// Thin JS boundary helpers for the `facade` package: type probes, array
// access, callback invocation, Promise resolving and DOM click listeners.
// Every branch and policy decision lives in MoonBit (`options.mbt`, `app.mbt`,
// `mount.mbt`); the snippets here are straight delegations.

///|
extern "js" fn js_typeof(value : @js.JsValue) -> String = "(v) => typeof v"

///|
extern "js" fn js_is_plain_object(value : @js.JsValue) -> Bool = "(v) => typeof v === 'object' && v !== null && !Array.isArray(v)"

///|
extern "js" fn js_is_array(value : @js.JsValue) -> Bool = "(v) => Array.isArray(v)"

///|
extern "js" fn js_array_length(value : @js.JsValue) -> Int32 = "(v) => v.length"

///|
extern "js" fn js_array_get(value : @js.JsValue, index : Int32) -> @js.JsValue = "(v, i) => v[i]"

///|
extern "js" fn js_is_finite(value : @js.JsValue) -> Bool = "(v) => Number.isFinite(v)"

///|
extern "js" fn js_is_integer(value : @js.JsValue) -> Bool = "(v) => Number.isInteger(v)"

///|
/// Calls a JavaScript function value with one argument.
extern "js" fn js_invoke1(
  function : @js.JsValue,
  argument : @js.JsValue,
) -> Unit = "(f, a) => { f(a); }"

///|
/// Wraps a MoonBit closure as a callable JavaScript value.
extern "js" fn js_fn0(f : () -> Unit) -> @js.JsValue = "(f) => () => f()"

///|
/// Wraps a MoonBit closure returning a JS value as a JavaScript function.
extern "js" fn js_fn_value0(f : () -> @js.JsValue) -> @js.JsValue = "(f) => () => f()"

///|
extern "js" fn js_fn1(f : (@js.JsValue) -> Unit) -> @js.JsValue = "(f) => (a) => f(a)"

///|
extern "js" fn js_fn2(f : (@js.JsValue, @js.JsValue) -> Unit) -> @js.JsValue = "(f) => (a, b) => f(a, b)"

///|
/// `{ promise, resolve, reject }` via `Promise.withResolvers` when available.
extern "js" fn js_promise_with_resolvers() -> @js.JsValue =
  #|() => {
  #|  if (typeof Promise.withResolvers === 'function') return Promise.withResolvers();
  #|  let resolve;
  #|  let reject;
  #|  const promise = new Promise((res, rej) => { resolve = res; reject = rej; });
  #|  return { promise, resolve, reject };
  #|}

///|
extern "js" fn js_promise_of(resolvers : @js.JsValue) -> @js.JsValue = "(r) => r.promise"

///|
extern "js" fn js_resolve(resolvers : @js.JsValue, value : @js.JsValue) -> Unit = "(r, v) => { r.resolve(v); }"

///|
extern "js" fn js_reject(resolvers : @js.JsValue, error : @js.JsValue) -> Unit = "(r, e) => { r.reject(e); }"

///|
extern "js" fn js_add_click_listener(
  canvas : @js.JsValue,
  cb : (@js.JsValue) -> Unit,
) -> Unit =
  #|(c, cb) => {
  #|  if (c && typeof c.addEventListener === 'function') c.addEventListener('click', cb);
  #|}

///|
extern "js" fn js_remove_click_listener(
  canvas : @js.JsValue,
  cb : (@js.JsValue) -> Unit,
) -> Unit =
  #|(c, cb) => {
  #|  if (c && typeof c.removeEventListener === 'function') c.removeEventListener('click', cb);
  #|}

///|
extern "js" fn js_click_x(canvas : @js.JsValue, event : @js.JsValue) -> Double =
  #|(c, e) => {
  #|  const r = c && typeof c.getBoundingClientRect === 'function' ? c.getBoundingClientRect() : { left: 0 };
  #|  const x = e ? Number(e.clientX) : 0;
  #|  return (Number.isFinite(x) ? x : 0) - Number(r && r.left || 0);
  #|}

///|
extern "js" fn js_click_y(canvas : @js.JsValue, event : @js.JsValue) -> Double =
  #|(c, e) => {
  #|  const r = c && typeof c.getBoundingClientRect === 'function' ? c.getBoundingClientRect() : { top: 0 };
  #|  const y = e ? Number(e.clientY) : 0;
  #|  return (Number.isFinite(y) ? y : 0) - Number(r && r.top || 0);
  #|}
