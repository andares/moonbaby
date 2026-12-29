// Maps JS exceptions / promise rejections to the contract's GpuError.

///|
fn error_from_js(e : @mjs.JsValue) -> @gpu.GpuError {
  let name = js_error_name(e)
  let message = js_error_message(e)
  let kind = if name.contains("OutOfMemory") {
    @gpu.GpuErrorKind::OutOfMemory
  } else if name.contains("Validation") {
    @gpu.GpuErrorKind::Validation
  } else if name.contains("Internal") {
    @gpu.GpuErrorKind::Internal
  } else if name.contains("DeviceLost") {
    @gpu.GpuErrorKind::DeviceLost
  } else if name.contains("Pipeline") {
    @gpu.GpuErrorKind::Pipeline
  } else {
    @gpu.GpuErrorKind::Unknown
  }
  @gpu.GpuError::new(kind, message)
}
