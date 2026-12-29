// DOM-boundary texture helpers: bridge browser external image sources
// (ImageBitmap / canvas / video elements) into the pure texture package.

///|
fn js_positive_int_prop(obj : @js.JsValue, key : String) -> Int32? {
  let v = js_get(obj, key).as_double()
  if v >= 1.0 && v - v.floor() == 0.0 {
    Some(v.to_int())
  } else {
    None
  }
}

///|
/// Intrinsic pixel dimensions of an external image source, probing the same
/// dimension pairs as upstream (`displayWidth`, `videoWidth`, `naturalWidth`,
/// `width`), or `None` when none is a positive integer pair.
fn external_image_size(source : @js.JsValue) -> (Int32, Int32)? {
  let pairs = [
    ("displayWidth", "displayHeight"),
    ("videoWidth", "videoHeight"),
    ("naturalWidth", "naturalHeight"),
    ("width", "height"),
  ]
  for pair in pairs {
    match
      (
        js_positive_int_prop(source, pair.0),
        js_positive_int_prop(source, pair.1),
      ) {
      (Some(w), Some(h)) => return Some((w, h))
      _ => ()
    }
  }
  None
}

///|
/// Create a `Texture2D` from an already-decoded browser external image source
/// (`ImageBitmap`, canvas, video element...). The source stays caller-owned.
/// Upstream returns a Promise; moonbaby delivers through `on_done~` /
/// `on_error~` (see `docs/divergences.md`).
pub fn create_texture_2d_from_external_image(
  engine : @core.EngineContext,
  source : @js.JsValue,
  options? : @texture.ExternalImageTexture2DOptions,
  on_done~ : (@texture.Texture2D) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let size = match external_image_size(source) {
    Some(size) => size
    None => {
      on_error(
        @core.MoonbabyError::gpu(
          @gpu.GpuError::new(
            @gpu.GpuErrorKind::Validation,
            "createTexture2DFromExternalImage: source has no supported positive intrinsic dimensions",
          ),
        ),
      )
      return
    }
  }
  let (width, height) = size
  let device = engine.device
  device.push_error_scope(@gpu.ErrorFilter::Validation)
  device.push_error_scope(@gpu.ErrorFilter::OutOfMemory)
  let source_handle = @gpu_js.external_image(source)
  let texture = match options {
    Some(opts) =>
      try! @texture.create_texture_2d_from_external_source(
        device,
        source_handle,
        width,
        height,
        options=opts,
      )
    None =>
      try! @texture.create_texture_2d_from_external_source(
        device, source_handle, width, height,
      )
  }
  // The upload is already recorded; the caller retains ownership of the DOM
  // source itself, but not of our backend registration.
  source_handle.release()
  let report_rejection = fn(err : @gpu.GpuError) {
    on_error(@core.MoonbabyError::gpu(err))
  }
  let finish = fn(
    validation_error : @gpu.GpuError?,
    memory_error : @gpu.GpuError?,
  ) {
    let captured = match validation_error {
      Some(err) => Some(err)
      None => memory_error
    }
    match captured {
      Some(err) => {
        let _ = @texture.release_texture(texture)
        on_error(@core.MoonbabyError::gpu(err))
      }
      None => on_done(texture)
    }
  }
  device.pop_error_scope(
    on_done=fn(memory_error) {
      device.pop_error_scope(
        on_done=fn(validation_error) { finish(validation_error, memory_error) },
        on_error=report_rejection,
      )
    },
    on_error=report_rejection,
  )
}
