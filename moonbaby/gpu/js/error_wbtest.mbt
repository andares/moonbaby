// White-box coverage for the JS exception -> GpuError mapping.

///|
extern "js" fn make_error(name : String, message : String) -> @mjs.JsValue = "(n, m) => { const e = new Error(m); e.name = n; return e; }"

///|
extern "js" fn make_plain(message : String) -> @mjs.JsValue = "(m) => m"

///|
fn map_name(name : String) -> @gpu.GpuError {
  error_from_js(make_error(name, "msg"))
}

///|
test "error_from_js maps every error name family" {
  assert_eq(
    map_name("GPUOutOfMemoryError").kind,
    @gpu.GpuErrorKind::OutOfMemory,
  )
  assert_eq(map_name("GPUValidationError").kind, @gpu.GpuErrorKind::Validation)
  assert_eq(map_name("GPUInternalError").kind, @gpu.GpuErrorKind::Internal)
  assert_eq(map_name("GPUDeviceLost").kind, @gpu.GpuErrorKind::DeviceLost)
  assert_eq(map_name("GPUPipelineError").kind, @gpu.GpuErrorKind::Pipeline)
  assert_eq(map_name("TypeError").kind, @gpu.GpuErrorKind::Unknown)
  let plain = error_from_js(make_plain("boom"))
  assert_eq(plain.kind, @gpu.GpuErrorKind::Unknown)
  assert_eq(plain.message, "boom")
}
