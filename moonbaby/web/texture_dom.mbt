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

// ── URL 2D texture loader (`loadTexture2D`) ──────────────────────────────────

///|
priv struct Tex2DCacheEntry {
  mut result : @texture.Texture2D?
  done_cbs : Array[(@texture.Texture2D) -> Unit]
  err_cbs : Array[(@core.MoonbabyError) -> Unit]
}

///|
priv struct Tex2DCacheBucket {
  engine : @core.EngineContext
  entries : Map[String, Tex2DCacheEntry]
}

///|
let tex2d_url_caches : Array[Tex2DCacheBucket] = []

///|
fn released_engine_error(msg : String) -> @core.MoonbabyError {
  @core.MoonbabyError::gpu(@gpu.GpuError::new(@gpu.GpuErrorKind::Released, msg))
}

///|
fn validation_error(msg : String) -> @core.MoonbabyError {
  @core.MoonbabyError::gpu(
    @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, msg),
  )
}

///|
/// Runs a synchronous GPU build inside validation/OOM scopes and settles only
/// after both scope pops complete. Both pops are always started and observed;
/// a late GPU failure releases the just-built result exactly once.
fn[T] run_gpu_operation_scoped(
  device : @gpu.Device,
  build : () -> Result[T, @core.MoonbabyError],
  release : (T) -> Unit,
  on_done : (T) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  device.push_error_scope(@gpu.ErrorFilter::Validation)
  device.push_error_scope(@gpu.ErrorFilter::OutOfMemory)
  let result = build()
  let captured : Ref[@gpu.GpuError?] = { val: None, }
  let rejection : Ref[@gpu.GpuError?] = { val: None, }
  let remaining : Ref[Int32] = { val: 2, }
  let complete = fn() {
    remaining.val = remaining.val - 1
    if remaining.val == 0 {
      match result {
        Err(err) => on_error(err)
        Ok(value) =>
          match (captured.val, rejection.val) {
            (Some(err), _) => {
              release(value)
              on_error(@core.MoonbabyError::gpu(err))
            }
            (None, Some(err)) => {
              release(value)
              on_error(@core.MoonbabyError::gpu(err))
            }
            (None, None) => on_done(value)
          }
      }
    }
  }
  let capture = fn(err : @gpu.GpuError?) {
    if captured.val is None {
      captured.val = err
    }
    complete()
  }
  let reject = fn(err : @gpu.GpuError) {
    if rejection.val is None {
      rejection.val = Some(err)
    }
    complete()
  }
  device.pop_error_scope(on_done=capture, on_error=reject)
  device.pop_error_scope(on_done=capture, on_error=reject)
}

///|
fn tex2d_bucket_for(engine : @core.EngineContext) -> Tex2DCacheBucket {
  for b in tex2d_url_caches {
    if physical_equal(b.engine, engine) {
      return b
    }
  }
  let bucket : Tex2DCacheBucket = { engine, entries: Map([]), }
  tex2d_url_caches.push(bucket)
  @core.add_engine_disposable(engine, fn() {
    for _, entry in bucket.entries {
      match entry.result {
        Some(tex) => {
          let _ = @texture.release_texture(tex)
        }
        None => ()
      }
    }
    bucket.entries.clear()
    let mut index = -1
    for i in 0..<tex2d_url_caches.length() {
      if physical_equal(tex2d_url_caches[i].engine, engine) {
        index = i
      }
    }
    if index >= 0 {
      let _ = tex2d_url_caches.remove(index)
    }
  })
  bucket
}

///|
fn noop_loader_http_cb(_status : Int32, _content_type : String) -> Unit {

}

///|
fn texture_cache_key(url : String, o : @texture.Texture2DOptions) -> String {
  let mip_maps = o.mip_maps.unwrap_or(true)
  let min_f = o.min_filter.unwrap_or(@gpu.FilterMode::Linear)
  let mag_f = o.mag_filter.unwrap_or(@gpu.FilterMode::Linear)
  url +
  "\u{0}" +
  mip_maps.to_string() +
  "\u{0}" +
  o.address_mode_u.unwrap_or(@gpu.AddressMode::Repeat).to_string() +
  "\u{0}" +
  o.address_mode_v.unwrap_or(@gpu.AddressMode::Repeat).to_string() +
  "\u{0}" +
  min_f.to_string() +
  "\u{0}" +
  mag_f.to_string() +
  "\u{0}" +
  o.invert_y.unwrap_or(true).to_string() +
  "\u{0}" +
  o.srgb.unwrap_or(false).to_string() +
  "\u{0}" +
  o.premultiply_alpha.unwrap_or(false).to_string()
}

///|
fn load_texture_2d_impl(
  engine : @core.EngineContext,
  url : String,
  options : @texture.Texture2DOptions?,
  on_done : (@texture.Texture2D) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if engine.disposed {
    on_error(released_engine_error("loadTexture2D: engine is disposed"))
    return
  }
  let o = options.unwrap_or(@texture.Texture2DOptions::new())
  let ext_opts : @texture.ExternalImageTexture2DOptions = {
    mip_maps: o.mip_maps,
    address_mode_u: o.address_mode_u,
    address_mode_v: o.address_mode_v,
    min_filter: o.min_filter,
    mag_filter: o.mag_filter,
    invert_y: o.invert_y,
    srgb: o.srgb,
    premultiply_alpha: o.premultiply_alpha,
  }
  let bucket = tex2d_bucket_for(engine)
  let key = texture_cache_key(url, o)
  match bucket.entries.get(key) {
    Some(entry) => {
      match entry.result {
        Some(tex) => on_done(tex)
        None => {
          entry.done_cbs.push(on_done)
          entry.err_cbs.push(on_error)
        }
      }
      return
    }
    None => ()
  }
  let entry : Tex2DCacheEntry = {
    result: None,
    done_cbs: [on_done],
    err_cbs: [on_error],
  }
  bucket.entries.set(key, entry)
  let pm = if o.premultiply_alpha.unwrap_or(false) {
    "premultiply"
  } else {
    "none"
  }
  let fail_entry = fn(err : @core.MoonbabyError) {
    ignore(bucket.entries.remove(key))
    let errs = entry.err_cbs.copy()
    entry.done_cbs.clear()
    entry.err_cbs.clear()
    for cb in errs {
      cb(err)
    }
  }
  let succeed_entry = fn(tex : @texture.Texture2D) {
    entry.result = Some(tex)
    let oks = entry.done_cbs.copy()
    entry.done_cbs.clear()
    entry.err_cbs.clear()
    for cb in oks {
      cb(tex)
    }
  }
  js_fetch_bitmap_cb(
    url,
    pm,
    false,
    on_ok=fn(_status, bmp) {
      create_texture_2d_from_external_image(
        engine,
        bmp,
        options=ext_opts,
        on_done=fn(tex) {
          js_close_bitmap(bmp)
          if engine.disposed {
            let _ = @texture.release_texture(tex)
            fail_entry(
              released_engine_error(
                "loadTexture2D: engine disposed during texture load",
              ),
            )
          } else {
            succeed_entry(tex)
          }
        },
        on_error=fn(err) {
          js_close_bitmap(bmp)
          fail_entry(err)
        },
      )
    },
    on_http=noop_loader_http_cb,
    on_err=fn(msg, _, _) { fail_entry(validation_error(msg)) },
  )
}

///|
/// Loads a `Texture2D` from `url` (upstream `loadTexture2D`). Results are
/// cached per engine by URL + effective sampler/decode options; concurrent
/// callers with the same key share one fetch/decode/upload, failures evict
/// the cache entry so a later call can retry. Like upstream, HTTP status is
/// not pre-checked on this path (`createImageBitmap` reports decode errors).
pub fn load_texture_2d(
  engine : @core.EngineContext,
  url : String,
  options? : @texture.Texture2DOptions,
  on_done~ : (@texture.Texture2D) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  load_texture_2d_impl(engine, url, options, on_done, on_error)
}
