///|
test "object get/set and conversions" {
  let o = @js.JsValue::object()
  @js.JsValue::set(o, "n", @js.JsValue::from_int(7))
  @js.JsValue::set(o, "d", @js.JsValue::from_double(1.5))
  @js.JsValue::set(o, "s", @js.JsValue::from_string("hi"))
  @js.JsValue::set(o, "b", @js.JsValue::from_bool(true))
  inspect(@js.JsValue::as_int(@js.JsValue::get(o, "n")), content="7")
  inspect(@js.JsValue::as_double(@js.JsValue::get(o, "d")), content="1.5")
  inspect(@js.JsValue::as_string(@js.JsValue::get(o, "s")), content="hi")
  inspect(@js.JsValue::as_bool(@js.JsValue::get(o, "b")), content="true")
  inspect(@js.JsValue::as_int(@js.JsValue::get(o, "missing")), content="0")
}

///|
test "null and undefined" {
  assert_true(@js.JsValue::is_null(@js.JsValue::null()))
  assert_true(@js.JsValue::is_undefined(@js.JsValue::undefined()))
  assert_true(@js.JsValue::is_nullish(@js.JsValue::null()))
  assert_true(@js.JsValue::is_nullish(@js.JsValue::undefined()))
  let o = @js.JsValue::object()
  assert_false(@js.JsValue::is_null(o))
  assert_false(@js.JsValue::is_undefined(o))
  assert_false(@js.JsValue::is_nullish(o))
}

///|
test "array and fixed array conversion" {
  let a = @js.JsValue::array()
  inspect(@js.JsValue::as_int(@js.JsValue::get(a, "length")), content="0")
  let fixed = FixedArray::makei(2, fn(i) { @js.JsValue::from_int(i + 1) })
  let arr = @js.JsValue::from_fixed_array(fixed)
  inspect(@js.JsValue::as_int(@js.JsValue::get(arr, "length")), content="2")
  inspect(@js.JsValue::as_int(@js.JsValue::get(arr, "1")), content="2")
}

///|
extern "js" fn array_buffer_of(bytes : Bytes) -> @js.JsValue = "(b) => { const out = new ArrayBuffer(4); new Uint8Array(out).set(b); return out; }"

///|
test "bytes round trip" {
  let bytes : Bytes = b"\x33\x66\x99\xff"
  let v = @js.JsValue::from_bytes(bytes)
  assert_false(@js.JsValue::is_nullish(v))
  inspect(@js.JsValue::as_int(@js.JsValue::get(v, "length")), content="4")
  let back = @js.bytes_of_array_buffer(array_buffer_of(bytes))
  inspect(back[0].to_int(), content="51")
  inspect(back[1].to_int(), content="102")
  inspect(back[2].to_int(), content="153")
  inspect(back[3].to_int(), content="255")
}

///|
extern "js" fn thenable(v : Int32) -> @js.JsPromise = "(v) => ({ then(cb) { cb(v); } })"

///|
extern "js" fn rejectable(msg : String) -> @js.JsPromise = "(m) => ({ then(_cb, errCb) { if (errCb) errCb(m); }, catch(cb) { cb(m); } })"

///|
test "promise then and on_error" {
  let seen : Ref[Int32] = { val: 0, }
  @js.JsPromise::then(thenable(41), fn(v) {
    seen.val = @js.JsValue::as_int(v) + 1
  })
  inspect(seen.val, content="42")
  let err : Ref[String] = { val: "", }
  @js.JsPromise::on_error(rejectable("boom"), fn(v) {
    err.val = @js.JsValue::as_string(v)
  })
  inspect(err.val, content="boom")
  let then_err : Ref[String] = { val: "", }
  let then_ok : Ref[Bool] = { val: false, }
  @js.JsPromise::then(rejectable("then boom"), fn(_) { then_ok.val = true }, on_error=fn(
    v,
  ) {
    then_err.val = @js.JsValue::as_string(v)
  })
  assert_false(then_ok.val)
  inspect(then_err.val, content="then boom")
}
