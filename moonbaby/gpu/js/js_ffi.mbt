// The only place in the repository that touches browser/DOM/WebGPU JS objects
// and promises. Everything here is a thin extern "js" shell; the pure contract
// never sees these types.

///|
/// `navigator.gpu`, or `null` when unavailable (Node, insecure context).
extern "js" fn raw_navigator_gpu() -> @mjs.JsValue = "() => (typeof navigator !== 'undefined' && navigator.gpu) ? navigator.gpu : null"

///|
/// `canvas.getContext("webgpu")`, or `null` when unavailable.
extern "js" fn raw_canvas_context(canvas : @mjs.JsValue) -> @mjs.JsValue = "(c) => { if (!c || typeof c.getContext !== 'function') return null; const ctx = c.getContext('webgpu'); return ctx === undefined ? null : ctx; }"

///|
/// Reads a property, tolerating nullish receivers (released resources).
extern "js" fn js_prop(obj : @mjs.JsValue, key : String) -> @mjs.JsValue = "(o, k) => (o === undefined || o === null) ? undefined : o[k]"

///|
/// Calls `obj[name](...args)`. Returns `null` for a `undefined` result;
/// tolerates nullish receivers and missing methods (released resources).
extern "js" fn js_invoke(
  obj : @mjs.JsValue,
  name : String,
  args : FixedArray[@mjs.JsValue],
) -> @mjs.JsValue = "(o, n, a) => { if (o === undefined || o === null || typeof o[n] !== 'function') return undefined; const r = o[n](...a); return r === undefined ? null : r; }"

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
) -> Bytes = "(b, hasOff, off, hasSz, sz) => { if (!b || typeof b.getMappedRange !== 'function') return new Uint8Array(0); let r; if (hasOff && hasSz) r = b.getMappedRange(off, sz); else if (hasOff) r = b.getMappedRange(off); else if (hasSz) r = b.getMappedRange(0, sz); else r = b.getMappedRange(); return new Uint8Array(r); }"
