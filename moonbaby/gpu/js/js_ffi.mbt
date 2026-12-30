// The only place in the repository that touches browser/DOM/WebGPU JS objects
// and promises. Everything here is a thin extern "js" shell; the pure contract
// never sees these types.

///|
/// `navigator.gpu`, or `null` when unavailable (Node, insecure context).
extern "js" fn raw_navigator_gpu() -> @mjs.JsValue = "() => (typeof navigator !== 'undefined' && navigator.gpu) ? navigator.gpu : null"

///|

///|
/// `canvas.getContext("webgpu")`, or `null` when unavailable or when
/// `getContext` throws.
extern "js" fn raw_canvas_context(canvas : @mjs.JsValue) -> @mjs.JsValue = "(c) => { if (!c || typeof c.getContext !== 'function') return null; try { const ctx = c.getContext('webgpu'); return ctx === undefined ? null : ctx; } catch (_) { return null; } }"

///|
/// Reads a property, tolerating nullish receivers (released resources) and
/// property-getter exceptions.
extern "js" fn js_prop(obj : @mjs.JsValue, key : String) -> @mjs.JsValue = "(o, k) => { if (o === undefined || o === null) return undefined; try { return o[k]; } catch (e) { globalThis.__moonbabyGpuError = e; return undefined; } }"

///|
/// Calls `obj[name](...args)`. Returns `null` for a `undefined` result;
/// tolerates nullish receivers and missing methods (released resources).
/// Synchronous JS exceptions are captured so the backend can map them to
/// contract `GpuError` values instead of letting them escape.
extern "js" fn js_invoke(
  obj : @mjs.JsValue,
  name : String,
  args : FixedArray[@mjs.JsValue],
) -> @mjs.JsValue = "(o, n, a) => { if (o === undefined || o === null || typeof o[n] !== 'function') return undefined; try { const r = o[n](...a); return r === undefined ? null : r; } catch (e) { globalThis.__moonbabyGpuError = e; return undefined; } }"

///|
/// Returns and clears the most recent synchronous JS exception captured by
/// `js_invoke` / `js_prop` / `js_get_mapped_range` / `raw_canvas_context`,
/// or `null` when there is none.
extern "js" fn js_take_pending_error() -> @mjs.JsValue = "() => { const e = globalThis.__moonbabyGpuError; globalThis.__moonbabyGpuError = null; return e === undefined ? null : e; }"

///|
/// Attaches an `uncapturederror` listener to a WebGPU device and returns the
/// listener so it can be removed when the handler is replaced or destroyed.
extern "js" fn js_on_uncaptured_error(
  device : @mjs.JsValue,
  cb : (@mjs.JsValue) -> Unit,
) -> @mjs.JsValue = "(d, cb) => { if (d && typeof d.addEventListener === 'function') { const listener = (ev) => cb(ev && ev.error ? ev.error : ev); d.addEventListener('uncapturederror', listener); return listener; } return null; }"

///|
/// Removes a listener returned by `js_on_uncaptured_error`.
extern "js" fn js_remove_uncaptured_error(
  device : @mjs.JsValue,
  listener : @mjs.JsValue,
) -> Unit = "(d, listener) => { if (d && listener && typeof d.removeEventListener === 'function') { d.removeEventListener('uncapturederror', listener); } }"

///|
/// Attaches success/error handlers to a WebGPU promise. A missing promise
/// (released resource) is reported as an error so the contract still sees a
/// defined `GpuError`.
extern "js" fn js_promise_then(
  promise : @mjs.JsValue,
  on_ok : (@mjs.JsValue) -> Unit,
  on_err : (@mjs.JsValue) -> Unit,
) -> Unit = "(v, ok, err) => { if (v && typeof v.then === 'function') { v.then(ok, err); } else { err(new Error('GPU operation unavailable (no promise returned)')); } }"

///|
/// Collects an iterable (e.g. `GPUSupportedFeatures`) into a comma-joined
/// string.
extern "js" fn js_collect_names(v : @mjs.JsValue) -> String = "(v) => { if (!v) return ''; try { return Array.from(v).join(','); } catch (_) { return ''; } }"

///|
extern "js" fn js_error_name(v : @mjs.JsValue) -> String = "(v) => (v && typeof v === 'object' && v.name) ? String(v.name) : 'Error'"

///|
extern "js" fn js_error_message(v : @mjs.JsValue) -> String = "(v) => (v && typeof v === 'object' && v.message !== undefined) ? String(v.message) : String(v)"

///|
extern "js" fn js_seq_len(v : @mjs.JsValue) -> Int32 = "(v) => (v && typeof v.length === 'number') ? v.length : 0"

///|
/// Converts a numeric array to the `Uint32Array` required by the five-argument
/// `setBindGroup` overload.
extern "js" fn js_uint32_array(values : FixedArray[Int32]) -> @mjs.JsValue = "(a) => new Uint32Array(a)"

///|
extern "js" fn js_seq_get(v : @mjs.JsValue, index : Int32) -> @mjs.JsValue = "(v, i) => (v ? v[i] : undefined)"

///|
/// `buffer.getMappedRange(...)` as bytes. `has_offset`/`has_size` say whether
/// the corresponding argument is present.
extern "js" fn js_get_mapped_range(
  buffer : @mjs.JsValue,
  has_offset : Bool,
  offset : Int64,
  has_size : Bool,
  size : Int64,
) -> Bytes = "(b, hasOff, off, hasSz, sz) => { if (!b || typeof b.getMappedRange !== 'function') return new Uint8Array(0); try { let r; if (hasOff && hasSz) r = b.getMappedRange(Number(off), Number(sz)); else if (hasOff) r = b.getMappedRange(Number(off)); else if (hasSz) r = b.getMappedRange(0, Number(sz)); else r = b.getMappedRange(); return new Uint8Array(r); } catch (e) { globalThis.__moonbabyGpuError = e; return new Uint8Array(0); } }"
