// URL loaders for KTX1 (`loadKtxTexture2D`), KTX2 2D main-thread
// (`loadKtx2Texture2D`), six-face cube textures (`loadCubeTexture`) and the
// Standard cubemap skybox (`loadSkybox`).
// Ported from @babylonjs/lite@1.48.0:
// `src/texture/ktx-loader.ts`, `src/texture/ktx2-loader.ts`,
// `src/texture/cube-texture.ts`, `src/loader-skybox/load-skybox.ts`.

// ── KTX2 2D ────────────────────────────────────────────────────────────────

///|
fn release_ktx_texture(tex : @texture.Texture2D) -> Unit {
  let _ = @texture.release_texture(tex)
}

///|
fn finish_ktx_texture(
  engine : @core.EngineContext,
  tex : @texture.Texture2D,
  api : String,
  on_done : (@texture.Texture2D) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if engine.disposed {
    let _ = @texture.release_texture(tex)
    on_error(released_engine_error(api + ": engine disposed during load"))
  } else {
    on_done(tex)
  }
}

///|
fn load_ktx2_impl(
  engine : @core.EngineContext,
  url : String,
  srgb : Bool,
  force_rgba : Bool,
  caps_override : @texture.Ktx2DecoderCaps?,
  on_done : (@texture.Texture2D) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if engine.disposed {
    on_error(released_engine_error("loadKtx2Texture2D: engine is disposed"))
    return
  }
  js_fetch_bytes_cb(
    url,
    true,
    on_resp=fn(ok, status, bytes, _ct) {
      if !ok {
        on_error(
          @core.MoonbabyError::lite(1041, args=[status.to_string(), url]),
        )
        return
      }
      if engine.disposed {
        on_error(
          released_engine_error(
            "loadKtx2Texture2D: engine disposed during load",
          ),
        )
        return
      }
      decode_ktx2_bytes_upload(
        engine.device,
        bytes,
        srgb,
        force_rgba,
        caps_override,
        fn(tex) {
          finish_ktx_texture(
            engine, tex, "loadKtx2Texture2D", on_done, on_error,
          )
        },
        on_error,
      )
    },
    on_err=fn(msg) { on_error(validation_error(msg)) },
  )
}

///|
/// Fetches and decodes a standalone KTX2 / Basis Universal 2D texture using
/// the real main-thread decoder with device compression caps (upstream
/// `loadKtx2Texture2D`). `srgb` defaults to `false` (linear sampling). Non-2xx
/// responses report upstream error 1041 (`KTX2 fetch failed: ...`).
pub fn load_ktx2_texture_2d(
  engine : @core.EngineContext,
  url : String,
  srgb? : Bool,
  on_done~ : (@texture.Texture2D) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  load_ktx2_impl(
    engine,
    url,
    srgb.unwrap_or(false),
    false,
    None,
    on_done,
    on_error,
  )
}

///|
/// Loads a KTX2 2D texture forcing uncompressed RGBA8 transcode output
/// (upstream `RGBA_CAPS` + `{ forceRGBA: true }` decoder options).
/// Cross-package helper for KTX self-tests and S6 glTF fallbacks — not an
/// upstream barrel export.
pub fn load_ktx2_texture_2d_force_rgba(
  engine : @core.EngineContext,
  url : String,
  on_done~ : (@texture.Texture2D) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  load_ktx2_impl(engine, url, false, true, None, on_done, on_error)
}

// ── KTX1 + fallback ─────────────────────────────────────────────────────────

///|
fn try_ktx_suffix(
  engine : @core.EngineContext,
  base_url : String,
  supported : Array[String],
  index : Int32,
  options : @texture.Texture2DOptions?,
  on_done : (@texture.Texture2D) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if engine.disposed {
    on_error(released_engine_error("loadKtxTexture2D: engine is disposed"))
    return
  }
  if index >= supported.length() {
    load_texture_2d_impl(engine, base_url, options, on_done, on_error)
    return
  }
  let suffix = supported[index]
  let ktx_url = @texture.rewrite_ktx_url(base_url, suffix)
  let next_suffix = fn(detail : String) {
    js_console_warn("KTX load failed for suffix \"" + suffix + "\": " + detail)
    try_ktx_suffix(
      engine,
      base_url,
      supported,
      index + 1,
      options,
      on_done,
      on_error,
    )
  }
  js_fetch_bytes_cb(
    ktx_url,
    true,
    on_resp=fn(ok, status, bytes, _ct) {
      if !ok {
        next_suffix("KTX fetch failed: " + status.to_string())
        return
      }
      let parsed_res : Result[@texture.Ktx1Data, @texture.TextureError] = Ok(
        @texture.parse_ktx1(bytes),
      ) catch {
        e => Err(e)
      }
      match parsed_res {
        Err(pe) => next_suffix(pe.message())
        Ok(parsed) =>
          run_gpu_operation_scoped(
            engine.device,
            fn() {
              let uploaded : Result[@texture.Texture2D, @texture.TextureError] = Ok(
                match options {
                  Some(o) =>
                    @texture.upload_ktx1(engine.device, parsed, options=o)
                  None => @texture.upload_ktx1(engine.device, parsed)
                },
              ) catch {
                e => Err(e)
              }
              match uploaded {
                Ok(tex) => Ok(tex)
                Err(ue) => Err(validation_error(ue.message()))
              }
            },
            release_ktx_texture,
            fn(tex) {
              finish_ktx_texture(
                engine, tex, "loadKtxTexture2D", on_done, on_error,
              )
            },
            fn(err) { next_suffix(@core.decode_error(err)) },
          )
      }
    },
    on_err=fn(msg) { next_suffix(msg) },
  )
}

///|
/// Loads a KTX1 compressed texture by trying `suffixes` in priority order
/// filtered by device compressed-texture features (upstream `loadKtxTexture2D`).
/// Suffixes that fail fetch/parse/upload are skipped with a `console.warn`;
/// when none succeeds, falls back to `load_texture_2d(engine, base_url, options)`.
/// `options.mip_maps` does not affect the KTX1 upload path (authored mips are used).
pub fn load_ktx_texture_2d(
  engine : @core.EngineContext,
  base_url : String,
  suffixes : Array[String],
  options? : @texture.Texture2DOptions,
  on_done~ : (@texture.Texture2D) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let supported : Array[String] = []
  for suffix in suffixes {
    match @texture.suffix_to_feature(suffix) {
      Some(feature) =>
        if engine.device.features().has(@gpu.feature_bits_of_name(feature)) {
          supported.push(suffix)
        }
      None => ()
    }
  }
  try_ktx_suffix(engine, base_url, supported, 0, options, on_done, on_error)
}

// ── Cube texture cache (`loadCubeTexture`) ──────────────────────────────────

///|
priv struct CubeCacheEntry {
  mut result : @texture.CubeTexture?
  done_cbs : Array[(@texture.CubeTexture) -> Unit]
  err_cbs : Array[(@core.MoonbabyError) -> Unit]
}

///|
priv struct CubeCacheBucket {
  engine : @core.EngineContext
  entries : Map[String, CubeCacheEntry]
}

///|
let cube_url_caches : Array[CubeCacheBucket] = []

///|
fn cube_bucket_for(engine : @core.EngineContext) -> CubeCacheBucket {
  for b in cube_url_caches {
    if physical_equal(b.engine, engine) {
      return b
    }
  }
  let bucket : CubeCacheBucket = { engine, entries: Map([]), }
  cube_url_caches.push(bucket)
  @core.add_engine_disposable(engine, fn() {
    // Cache-held cubes belong to the URL cache (NOT prefiltered standalone
    // allocations), so release their GPU texture/view directly rather than
    // calling `dispose_prefiltered_cube_texture`.
    for _, entry in bucket.entries {
      match entry.result {
        Some(cube) => release_cube_value(cube)
        None => ()
      }
    }
    bucket.entries.clear()
    let mut index = -1
    for i in 0..<cube_url_caches.length() {
      if physical_equal(cube_url_caches[i].engine, engine) {
        index = i
      }
    }
    if index >= 0 {
      let _ = cube_url_caches.remove(index)
    }
  })
  bucket
}

///|
let cube_face_suffixes : FixedArray[String] = [
  "_px", "_nx", "_py", "_ny", "_pz", "_nz",
]

///|
fn release_cube_value(cube : @texture.CubeTexture) -> Unit {
  cube.view.release()
  cube.texture.destroy()
}

///|
fn close_face_bitmaps(bitmaps : Array[@js.JsValue]) -> Unit {
  for bmp in bitmaps {
    js_close_bitmap(bmp)
  }
}

///|
fn start_cube_face(
  face_index : Int32,
  url : String,
  base_url : String,
  ext : String,
  on_ok_face : (Int32, @js.JsValue) -> Unit,
  on_err_face : (@core.MoonbabyError) -> Unit,
) -> Unit {
  js_fetch_bitmap_cb(
    url,
    "none",
    true,
    on_ok=fn(_status, bmp) { on_ok_face(face_index, bmp) },
    on_http=fn(_status, _ct) {
      on_err_face(
        @core.MoonbabyError::lite(1016, args=[
          base_url,
          cube_face_suffixes[face_index],
          ext,
        ]),
      )
    },
    on_err=fn(msg, _status, _ct) { on_err_face(validation_error(msg)) },
  )
}

///|
fn load_cube_texture_impl(
  engine : @core.EngineContext,
  base_url : String,
  ext : String,
  on_done : (@texture.CubeTexture) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if engine.disposed {
    on_error(released_engine_error("loadCubeTexture: engine is disposed"))
    return
  }
  let bucket = cube_bucket_for(engine)
  let key = base_url.length().to_string() + ":" + base_url + ext
  match bucket.entries.get(key) {
    Some(entry) => {
      match entry.result {
        Some(cube) => on_done(cube)
        None => {
          entry.done_cbs.push(on_done)
          entry.err_cbs.push(on_error)
        }
      }
      return
    }
    None => ()
  }
  let entry : CubeCacheEntry = {
    result: None,
    done_cbs: [on_done],
    err_cbs: [on_error],
  }
  bucket.entries.set(key, entry)
  let bitmaps : Array[@js.JsValue] = []
  for _ in 0..<6 {
    bitmaps.push(@js.JsValue::null())
  }
  let remaining : Ref[Int32] = { val: 6, }
  let settled : Ref[Bool] = { val: false, }
  let notify_error = fn(err : @core.MoonbabyError) {
    ignore(bucket.entries.remove(key))
    let errs = entry.err_cbs.copy()
    entry.done_cbs.clear()
    entry.err_cbs.clear()
    for cb in errs {
      cb(err)
    }
  }
  let fail_all = fn(err : @core.MoonbabyError) {
    if settled.val {
      return
    }
    settled.val = true
    close_face_bitmaps(bitmaps)
    notify_error(err)
  }
  let all_faces_ready = fn() {
    if engine.disposed {
      settled.val = true
      close_face_bitmaps(bitmaps)
      notify_error(
        released_engine_error("loadCubeTexture: engine disposed during load"),
      )
      return
    }
    let sources : Array[@gpu.ExternalImageSource] = []
    for bmp in bitmaps {
      sources.push(@gpu_js.external_image(bmp))
    }
    let w = js_prop_int(bitmaps[0], "width")
    let h = js_prop_int(bitmaps[0], "height")
    run_gpu_operation_scoped(
      engine.device,
      fn() {
        let res : Result[@texture.CubeTexture, @texture.TextureError] = Ok(
          @texture.create_cube_texture_from_external_sources(
            engine.device,
            sources,
            w,
            h,
          ),
        ) catch {
          e => Err(e)
        }
        match res {
          Ok(cube) => Ok(cube)
          Err(te) => Err(validation_error(te.message()))
        }
      },
      release_cube_value,
      fn(cube) {
        settled.val = true
        if engine.disposed {
          release_cube_value(cube)
          notify_error(
            released_engine_error(
              "loadCubeTexture: engine disposed during GPU upload",
            ),
          )
          return
        }
        entry.result = Some(cube)
        let oks = entry.done_cbs.copy()
        entry.done_cbs.clear()
        entry.err_cbs.clear()
        for cb in oks {
          cb(cube)
        }
      },
      fn(err) {
        settled.val = true
        notify_error(err)
      },
    )
    close_face_bitmaps(bitmaps)
    for s in sources {
      s.release()
    }
  }
  let on_face_ok = fn(face_index : Int32, bmp : @js.JsValue) {
    if settled.val {
      js_close_bitmap(bmp)
    } else {
      bitmaps[face_index] = bmp
      remaining.val = remaining.val - 1
      if remaining.val == 0 {
        all_faces_ready()
      }
    }
  }
  for i in 0..<6 {
    start_cube_face(
      i,
      base_url + cube_face_suffixes[i] + ext,
      base_url,
      ext,
      on_face_ok,
      fn(err) { fail_all(err) },
    )
  }
}

///|
/// Loads the six faces `${baseUrl}_px${ext}` .. `${baseUrl}_nz${ext}` into a
/// mipmapped `rgba8unorm` `CubeTexture` with a trilinear sampler (upstream
/// `loadCubeTexture`). `ext` defaults to `".jpg"`. Concurrent and repeated
/// calls with the same device/baseUrl/ext share one cached result; failures
/// evict the pending entry so a retry can succeed.
pub fn load_cube_texture(
  engine : @core.EngineContext,
  base_url : String,
  ext? : String,
  on_done~ : (@texture.CubeTexture) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  load_cube_texture_impl(
    engine,
    base_url,
    ext.unwrap_or(".jpg"),
    on_done,
    on_error,
  )
}

// ── Standard skybox (`loadSkybox`) ─────────────────────────────────────────

///|
/// Loads a six-face LDR cubemap via `load_cube_texture` and registers an
/// order-0 Standard cubemap skybox renderable on the scene (upstream
/// `loadSkybox`). `ext` defaults to `".jpg"` and `size` to `100.0` (matching
/// upstream defaults). `on_done` fires once the background is registered
/// (or immediately if the scene was disposed during loading, without
/// registering a background on the dead scene).
pub fn load_skybox(
  scene : @core.SceneContext,
  base_url : String,
  ext : String,
  size? : Double,
  on_done~ : () -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let sz = size.unwrap_or(100.0)
  load_cube_texture_impl(
    scene.surface.engine,
    base_url,
    ext,
    fn(cube) {
      if !scene.disposed {
        @core.add_cube_skybox_background(scene, cube, sz)
      }
      on_done()
    },
    on_error,
  )
}

///|
/// Loads a KTX2 2D texture with an explicit decoder transcode-target caps
/// override (instead of `device_ktx2_caps`). Cross-package helper for KTX
/// self-tests and S6 glTF format control — not an upstream barrel export.
pub fn load_ktx2_texture_2d_with_caps(
  engine : @core.EngineContext,
  url : String,
  caps : @texture.Ktx2DecoderCaps,
  on_done~ : (@texture.Texture2D) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  load_ktx2_impl(engine, url, false, false, Some(caps), on_done, on_error)
}
