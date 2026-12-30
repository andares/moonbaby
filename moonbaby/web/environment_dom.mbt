// High-level browser environment loaders (`loadHdrEnvironment`,
// `loadEnvironment`) for `moonbaby/web`.
// Fetch + ImageBitmap decode + join-owned concurrency live here; pure parsing,
// SH, HDR GPU pipeline and RGBD compute decode are delegated to the pure
// `environment` package; scene installation / UBO / skybox state live in `core`.
// Ported from @babylonjs/lite@1.48.0 `src/loader-hdr/load-hdr.ts`,
// `src/loader-env/load-env.ts` and `src/loader-env/env-helpers.ts`.

///|
/// Options for `load_hdr_environment` (upstream `loadHdrEnvironment` options).
/// `skip_ground` is accepted for compatibility; S5 never builds a ground
/// background (documented in `docs/divergences.md`).
pub(all) struct HdrLoadOptions {
  face_size : Int32?
  use_cubemap_skybox : Bool?
  skip_skybox : Bool?
  skip_ground : Bool?
  skybox_size : Double?
  skybox_position : @math.Vec3?
}

///|
pub fn HdrLoadOptions::new(
  face_size? : Int32,
  use_cubemap_skybox? : Bool,
  skip_skybox? : Bool,
  skip_ground? : Bool,
  skybox_size? : Double,
  skybox_position? : @math.Vec3,
) -> HdrLoadOptions {
  {
    face_size,
    use_cubemap_skybox,
    skip_skybox,
    skip_ground,
    skybox_size,
    skybox_position,
  }
}

///|
/// Options for `load_environment` (upstream `loadEnvironment` options).
/// `ground_texture_url` (`Some`) and a `.dds` `skybox_url` raise an explicit
/// `Unsupported` error in S5 rather than being silently ignored.
pub(all) struct EnvironmentLoadOptions {
  ground_texture_url : String?
  skip_skybox : Bool?
  skip_ground : Bool?
  skybox_url : String?
  skybox_size : Double?
  brdf_url : String?
}

///|
pub fn EnvironmentLoadOptions::new(
  ground_texture_url? : String,
  skip_skybox? : Bool,
  skip_ground? : Bool,
  skybox_url? : String,
  skybox_size? : Double,
  brdf_url? : String,
) -> EnvironmentLoadOptions {
  {
    ground_texture_url,
    skip_skybox,
    skip_ground,
    skybox_url,
    skybox_size,
    brdf_url,
  }
}

///|
fn unsupported_load_error(detail : String) -> @core.MoonbabyError {
  @core.MoonbabyError::gpu(
    @gpu.GpuError::new(@gpu.GpuErrorKind::Unsupported, "Unsupported: " + detail),
  )
}

///|
fn is_dds_skybox_url(url : String?) -> Bool {
  match url {
    Some(s) => js_lower_ends_with(s, ".dds")
    None => false
  }
}

///|
fn primary_color_or_default(scene : @core.SceneContext) -> @math.Vec3 {
  match scene.environment_primary_color {
    Some(c) => { x: c.r, y: c.g, z: c.b, }
    None =>
      { x: 0.08697355964132344, y: 0.08697355964132344, z: 0.2122208331110881, }
  }
}

///|
fn sky_size_and_root(
  scene : @core.SceneContext,
  user_size : Double?,
) -> (Double, @math.Vec3) {
  let (_, ss, root) = match user_size {
    Some(u) => @core.compute_scene_environment_size(scene, user_skybox_size=u)
    None => @core.compute_scene_environment_size(scene)
  }
  (ss, root)
}

///|
fn release_uninstalled_env(env : @texture.EnvironmentTextures) -> Unit {
  env.specular_cube_view.release()
  env.brdf_lut_view.release()
  env.specular_cube.destroy()
  env.brdf_lut.destroy()
}

// ── `joinOwned` and owned face decode (upstream semantics) ─────────────────

///|
/// Joins two independently started async inputs (upstream `joinOwned`).
/// The first failure settles the join via `on_error`, releases whichever side
/// has already produced a value, and arranges for the still-pending side's
/// late-arriving value to be released when it settles. Neither branch's error
/// is left unobserved, and neither side's resource is released twice.
fn[A, B] join_two_owned(
  start_a : ((A) -> Unit, (@core.MoonbabyError) -> Unit) -> Unit,
  start_b : ((B) -> Unit, (@core.MoonbabyError) -> Unit) -> Unit,
  release_a : (A) -> Unit,
  release_b : (B) -> Unit,
  on_done : (A, B) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let a_val : Ref[A?] = { val: None, }
  let b_val : Ref[B?] = { val: None, }
  let settled : Ref[Bool] = { val: false, }
  let fail_once = fn(err : @core.MoonbabyError) {
    if settled.val {
      return
    }
    settled.val = true
    match a_val.val {
      Some(va) => {
        a_val.val = None
        release_a(va)
      }
      None => ()
    }
    match b_val.val {
      Some(vb) => {
        b_val.val = None
        release_b(vb)
      }
      None => ()
    }
    on_error(err)
  }
  let on_a_ok = fn(va : A) {
    if settled.val {
      release_a(va)
      return
    }
    a_val.val = Some(va)
    match b_val.val {
      Some(vb) => {
        a_val.val = None
        b_val.val = None
        settled.val = true
        on_done(va, vb)
      }
      None => ()
    }
  }
  let on_b_ok = fn(vb : B) {
    if settled.val {
      release_b(vb)
      return
    }
    b_val.val = Some(vb)
    match a_val.val {
      Some(va) => {
        a_val.val = None
        b_val.val = None
        settled.val = true
        on_done(va, vb)
      }
      None => ()
    }
  }
  start_a(on_a_ok, fn(err) { fail_once(err) })
  start_b(on_b_ok, fn(err) { fail_once(err) })
}

///|
fn start_env_face_blob(
  index : Int32,
  blob_bytes : Bytes,
  mime : String,
  on_ok_face : (Int32, @js.JsValue) -> Unit,
  on_err_face : (@core.MoonbabyError) -> Unit,
) -> Unit {
  js_bytes_bitmap_cb(
    blob_bytes,
    mime,
    on_ok=fn(bmp) { on_ok_face(index, bmp) },
    on_err=fn(msg) { on_err_face(validation_error(msg)) },
  )
}

///|
/// Decodes all `.env` face blobs with raw RGBD decode options (upstream
/// `decodeEnvFaces`). Rejects on the first failed face without waiting for
/// siblings; already-decoded and later-arriving sibling bitmaps are closed.
fn decode_blobs_owned(
  blobs : Array[Bytes],
  mime : String,
  on_done : (Array[@js.JsValue]) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let n = blobs.length()
  if n == 0 {
    on_done([])
    return
  }
  let bitmaps : Array[@js.JsValue] = []
  for _ in 0..<n {
    bitmaps.push(@js.JsValue::null())
  }
  let remaining : Ref[Int32] = { val: n, }
  let failed : Ref[Bool] = { val: false, }
  let on_face_ok = fn(index : Int32, bmp : @js.JsValue) {
    if failed.val {
      js_close_bitmap(bmp)
    } else {
      bitmaps[index] = bmp
      remaining.val = remaining.val - 1
      if remaining.val == 0 {
        on_done(bitmaps)
      }
    }
  }
  let on_face_err = fn(err : @core.MoonbabyError) {
    if failed.val {
      return
    }
    failed.val = true
    close_face_bitmaps(bitmaps)
    on_error(err)
  }
  for i in 0..<n {
    start_env_face_blob(i, blobs[i], mime, on_face_ok, on_face_err)
  }
}

///|
priv struct DecodedEnvFaces {
  parsed : @environment.ParsedEnv
  bitmaps : Array[@js.JsValue]
}

// ── `loadHdrEnvironment` ───────────────────────────────────────────────────

///|
/// Loads a Radiance `.hdr` (RGBE) panorama from `url` and builds GPU IBL
/// textures (prefiltered specular cube, BRDF LUT, irradiance SH), installs them
/// on `scene` (with upstream HDR image-processing side-effects: exposure 0.8,
/// contrast 1.2, `toneMappingEnabled = false`) and queues deferred skybox
/// background builders (solid skybox by default, HDR cubemap skybox when
/// `use_cubemap_skybox` is true; ground is never built in S5).
///
/// Call before `register_scene`. Upstream returns a Promise; delivered via
/// `on_done~` / `on_error~`.
pub fn load_hdr_environment(
  scene : @core.SceneContext,
  url : String,
  options? : HdrLoadOptions,
  on_done~ : (@texture.EnvironmentTextures) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let engine = scene.surface.engine
  if scene.disposed || engine.disposed {
    on_error(
      released_engine_error("loadHdrEnvironment: scene or engine is disposed"),
    )
    return
  }
  let o = options.unwrap_or(HdrLoadOptions::new())
  let face_size = o.face_size.unwrap_or(256)
  js_fetch_bytes_cb(
    url,
    true,
    on_resp=fn(ok, status, bytes, _ct) {
      if !ok {
        on_error(@core.MoonbabyError::lite(324, args=[status.to_string(), url]))
        return
      }
      let parsed_res : Result[
        @environment.HdrImage,
        @environment.EnvironmentError,
      ] = Ok(@environment.parse_rgbe(bytes)) catch { e => Err(e) }
      let hdr = match parsed_res {
        Ok(h) => h
        Err(he) => {
          on_error(validation_error(he.message()))
          return
        }
      }
      run_gpu_operation_scoped(
        engine.device,
        fn() {
          let built : Result[
            @texture.EnvironmentTextures,
            @environment.EnvironmentError,
          ] = Ok(
            @environment.build_hdr_environment_textures(
              engine.device,
              hdr,
              face_size,
            ),
          ) catch {
            e => Err(e)
          }
          match built {
            Ok(env) => Ok(env)
            Err(be) => Err(validation_error(be.message()))
          }
        },
        release_uninstalled_env,
        fn(env) {
          if scene.disposed || engine.disposed {
            release_uninstalled_env(env)
            on_error(
              released_engine_error(
                if scene.disposed {
                  "loadHdrEnvironment: scene disposed during load"
                } else {
                  "loadHdrEnvironment: engine disposed during load"
                },
              ),
            )
            return
          }
          @core.install_scene_environment(scene, env, false)
          let use_hdr = o.use_cubemap_skybox.unwrap_or(false)
          let skip_skybox = o.skip_skybox.unwrap_or(false)
          let skybox_size = o.skybox_size
          let skybox_pos = o.skybox_position
          scene.add_environment_deferred_builder(fn() {
            let pc = primary_color_or_default(scene)
            if use_hdr && !skip_skybox {
              let (sz, rpos) = match (skybox_size, skybox_pos) {
                (Some(s), Some(p)) => (s, p)
                _ => sky_size_and_root(scene, skybox_size)
              }
              scene.add_hdr_skybox_background(env, sz / 2.0, rpos, pc)
            }
            if !use_hdr && !skip_skybox {
              let (cs, cr) = sky_size_and_root(scene, skybox_size)
              scene.add_solid_skybox_background(cs / 2.0, cr, pc)
            }
          })
          on_done(env)
        },
        on_error,
      )
    },
    on_err=fn(msg) { on_error(validation_error(msg)) },
  )
}

// ── `loadEnvironment` (`.env`) ─────────────────────────────────────────────

///|
/// Loads a Babylon `.env` environment file from `url`, decoding cubemap face
/// images and BRDF LUT image concurrently with join-owned resource release.
/// Installs environment textures on `scene` with upstream `.env` image
/// processing side-effects (`toneMappingEnabled = true`, `exposure = 0.8`,
/// `contrast = 1.2`) and queues a deferred solid skybox (or HDR skybox when
/// `skybox_url` is the `.env` URL itself or ends with `.env`, unless
/// `skip_skybox`). `.dds` `skybox_url` and `ground_texture_url` fail explicitly
/// with `Unsupported` before fetching. Call before `register_scene`.
pub fn load_environment(
  scene : @core.SceneContext,
  url : String,
  options? : EnvironmentLoadOptions,
  on_done~ : (@texture.EnvironmentTextures) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let engine = scene.surface.engine
  if scene.disposed || engine.disposed {
    on_error(
      released_engine_error("loadEnvironment: scene or engine is disposed"),
    )
    return
  }
  let o = options.unwrap_or(EnvironmentLoadOptions::new())
  if o.ground_texture_url is Some(_) {
    on_error(
      unsupported_load_error(
        "loadEnvironment groundTextureUrl is not supported in S5",
      ),
    )
    return
  }
  if is_dds_skybox_url(o.skybox_url) {
    on_error(
      unsupported_load_error(
        "loadEnvironment DDS skyboxUrl is not supported in S5",
      ),
    )
    return
  }
  let skybox_is_env = match o.skybox_url {
    None => false
    Some(su) => if su == url { true } else { js_lower_ends_with(su, ".env") }
  }
  let skip_solid = o.skip_skybox.unwrap_or(false) || skybox_is_env
  let user_skybox_size = o.skybox_size
  let brdf_url = o.brdf_url

  let start_env_branch = fn(
    ok_a : (DecodedEnvFaces) -> Unit,
    err_a : (@core.MoonbabyError) -> Unit,
  ) {
    js_fetch_bytes_cb(
      url,
      false,
      on_resp=fn(_ok, _status, bytes, _ct) {
        let parsed_res : Result[
          @environment.ParsedEnv,
          @environment.EnvironmentError,
        ] = Ok(@environment.parse_env_file(bytes)) catch { e => Err(e) }
        match parsed_res {
          Err(pe) => err_a(validation_error(pe.message()))
          Ok(parsed) =>
            decode_blobs_owned(
              parsed.face_bytes,
              parsed.image_type,
              fn(bitmaps) { ok_a({ parsed, bitmaps, }) },
              err_a,
            )
        }
      },
      on_err=fn(msg) { err_a(validation_error(msg)) },
    )
  }
  let start_brdf_branch = fn(
    ok_b : (@js.JsValue) -> Unit,
    err_b : (@core.MoonbabyError) -> Unit,
  ) {
    match brdf_url {
      None =>
        js_bytes_bitmap_cb(
          js_base64_to_bytes(@environment.default_brdf_base64),
          "image/png",
          on_ok=ok_b,
          on_err=fn(msg) { err_b(validation_error(msg)) },
        )
      Some(burl) =>
        js_fetch_bitmap_cb(
          burl,
          "none",
          true,
          on_ok=fn(_st, bmp) { ok_b(bmp) },
          on_http=fn(st, ct) {
            err_b(
              @core.MoonbabyError::lite(260, args=[burl, st.to_string(), ct]),
            )
          },
          on_err=fn(msg, st, ct) {
            if st == 0 {
              // fetch itself rejected before any response/decode existed.
              err_b(validation_error(msg))
            } else {
              err_b(
                @core.MoonbabyError::lite(260, args=[burl, st.to_string(), ct]),
              )
            }
          },
        )
    }
  }
  join_two_owned(
    start_env_branch,
    start_brdf_branch,
    fn(env_res : DecodedEnvFaces) { close_face_bitmaps(env_res.bitmaps) },
    fn(bmp : @js.JsValue) { js_close_bitmap(bmp) },
    fn(env_res, brdf_bmp) {
      let face_bitmaps = env_res.bitmaps
      let parsed = env_res.parsed
      if scene.disposed || engine.disposed {
        close_face_bitmaps(face_bitmaps)
        js_close_bitmap(brdf_bmp)
        on_error(
          released_engine_error("loadEnvironment: scene disposed during load"),
        )
        return
      }
      let sources : Array[@gpu.ExternalImageSource] = []
      for bmp in face_bitmaps {
        sources.push(@gpu_js.external_image(bmp))
      }
      let brdf_src = @gpu_js.external_image(brdf_bmp)
      let brdf_w = js_prop_int(brdf_bmp, "width")
      let brdf_h = js_prop_int(brdf_bmp, "height")
      run_gpu_operation_scoped(
        engine.device,
        fn() {
          let built : Result[@texture.EnvironmentTextures, @core.MoonbabyError] = Ok(
            @environment.build_env_environment_textures(
              engine.device,
              parsed,
              sources,
              brdf_src,
              brdf_w,
              brdf_h,
            ),
          )
          built
        },
        release_uninstalled_env,
        fn(env) {
          if scene.disposed || engine.disposed {
            release_uninstalled_env(env)
            on_error(
              released_engine_error(
                "loadEnvironment: scene or engine disposed during GPU upload",
              ),
            )
            return
          }
          @core.install_scene_environment(scene, env, true)
          scene.add_environment_deferred_builder(fn() {
            let pc = primary_color_or_default(scene)
            let (cs, cr) = sky_size_and_root(scene, user_skybox_size)
            if !skip_solid {
              scene.add_solid_skybox_background(cs / 2.0, cr, pc)
            }
            if skybox_is_env {
              scene.add_hdr_skybox_background(env, cs / 2.0, cr, pc)
            }
          })
          on_done(env)
        },
        on_error,
      )
      close_face_bitmaps(face_bitmaps)
      js_close_bitmap(brdf_bmp)
      for s in sources {
        s.release()
      }
      brdf_src.release()
    },
    on_error,
  )
}
