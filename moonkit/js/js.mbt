///|
/// An opaque JavaScript value.
#external
pub type JsValue

///|
/// An opaque JavaScript Promise.
#external
pub type JsPromise

///|
/// Creates an empty JavaScript object.
///
/// # Example
/// ```mbt check
/// test {
///   let o = @js.JsValue::object()
///   @js.JsValue::set(o, "answer", @js.JsValue::from_int(42))
///   inspect(@js.JsValue::as_int(@js.JsValue::get(o, "answer")), content="42")
/// }
/// ```
pub extern "js" fn JsValue::object() -> JsValue = "() => ({})"

///|
/// Creates an empty JavaScript array.
pub extern "js" fn JsValue::array() -> JsValue = "() => []"

///|
/// The JavaScript `null` value.
pub extern "js" fn JsValue::null() -> JsValue = "() => null"

///|
/// The JavaScript `undefined` value.
pub extern "js" fn JsValue::undefined() -> JsValue = "() => undefined"

///|
/// Whether the value is JavaScript `null`.
pub extern "js" fn JsValue::is_null(self : JsValue) -> Bool = "(v) => v === null"

///|
/// Whether the value is JavaScript `undefined`.
pub extern "js" fn JsValue::is_undefined(self : JsValue) -> Bool = "(v) => v === undefined"

///|
/// Whether the value is `null` or `undefined`.
pub extern "js" fn JsValue::is_nullish(self : JsValue) -> Bool = "(v) => v === null || v === undefined"

///|
/// Reads a property by key.
pub extern "js" fn JsValue::get(self : JsValue, key : String) -> JsValue = "(o, k) => o[k]"

///|
/// Writes a property by key.
pub extern "js" fn JsValue::set(
  self : JsValue,
  key : String,
  value : JsValue,
) -> Unit = "(o, k, v) => { o[k] = v; }"

///|
/// Wraps a MoonBit `String` as a JS value.
pub extern "js" fn JsValue::from_string(value : String) -> JsValue = "(v) => v"

///|
/// Wraps a MoonBit `Double` as a JS value.
pub extern "js" fn JsValue::from_double(value : Double) -> JsValue = "(v) => v"

///|
/// Wraps a MoonBit `Int` as a JS value.
pub extern "js" fn JsValue::from_int(value : Int32) -> JsValue = "(v) => v"

///|
/// Wraps a MoonBit `Bool` as a JS value.
pub extern "js" fn JsValue::from_bool(value : Bool) -> JsValue = "(v) => v"

///|
/// Converts any JS value to a string (`String(value)`).
pub extern "js" fn JsValue::as_string(self : JsValue) -> String = "(v) => String(v)"

///|
/// Converts any JS value to a double (`Number(value)`).
pub extern "js" fn JsValue::as_double(self : JsValue) -> Double = "(v) => Number(v)"

///|
/// Converts any JS value to an int (`Number(value) | 0`).
pub extern "js" fn JsValue::as_int(self : JsValue) -> Int32 = "(v) => Number(v) | 0"

///|
/// Converts any JS value to a bool (`!!value`).
pub extern "js" fn JsValue::as_bool(self : JsValue) -> Bool = "(v) => !!v"

///|
/// Wraps MoonBit `Bytes` (a `Uint8Array` on the JS backend) as a JS value.
pub extern "js" fn JsValue::from_bytes(value : Bytes) -> JsValue = "(v) => v"

///|
/// Views an `ArrayBuffer` as MoonBit `Bytes` (`new Uint8Array(buffer)`).
pub extern "js" fn bytes_of_array_buffer(buffer : JsValue) -> Bytes = "(b) => new Uint8Array(b)"

///|
/// Builds a JS array from a fixed array of values.
pub extern "js" fn JsValue::from_fixed_array(
  items : FixedArray[JsValue],
) -> JsValue = "(a) => a"

///|
/// Attaches fulfilment and optional rejection handlers in one `then` call
/// (`promise.then(on_ok, on_error)`). Keeping both handlers on the same chain
/// avoids an unhandled derived Promise when the original Promise rejects.
pub fn JsPromise::then(
  self : JsPromise,
  on_ok : (JsValue) -> Unit,
  on_error? : (JsValue) -> Unit,
) -> Unit {
  promise_then(self, on_ok, on_error?)
}

///|
/// Attaches a rejection handler to the promise (`promise.catch(on_err)`).
pub fn JsPromise::on_error(
  self : JsPromise,
  on_err : (JsValue) -> Unit,
) -> Unit {
  promise_catch(self, on_err)
}

///|
extern "js" fn promise_then(
  promise : JsPromise,
  on_ok : (JsValue) -> Unit,
  on_error? : (JsValue) -> Unit,
) -> Unit = "(p, cb, err) => { p.then(cb, err); }"

///|
extern "js" fn promise_catch(
  promise : JsPromise,
  on_err : (JsValue) -> Unit,
) -> Unit = "(p, cb) => { p.catch(cb); }"
