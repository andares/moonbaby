// demo/04-environment — S5 environment / IBL / texture-variant showcase.
//
// Modes (selected by `?mode=` query parameter; default `hdr`):
// - `hdr` (default): CC0 `studio_small_09_1k.hdr` (`faceSize=64` to keep
//   SwiftShader prefiltering cost bounded), IBL-only smooth/rough metals and a
//   dielectric sphere, HDR cubemap skybox (`useCubemapSkybox=true`), pre-build
//   rotation & blur shader patch paths and live DOM sliders updating the UBO.
// - `lighting`: HDR scene with fixed visible-skybox rotation and
//   `set_environment_lighting_rotation` control (rotates lighting only).
// - `env`: synthetic RGBD `.env` via `load_environment` (default BRDF LUT,
//   solid skybox, upstream `.env` image processing side-effects and
//   `set_scene_image_processing` exposure slider).
// - `standard`: six-face LDR cube via `load_skybox` plus Standard cube
//   reflection sharing the `load_cube_texture` cache, with a live toggle that
//   clears/restores reflection and calls `rebuild_material`.
// - `ktx`: KTX1 (`load_ktx_texture_2d` + fallback), real KTX2 main-thread
//   decoder default caps and `forceRGBA` uploads, plus a real decode-failure
//   retry; reports actual transcoder, GPU format and mip count and uses only
//   self-hosted decoder/WASM assets.
//
// Screenshot readback: normal visits sample the HUD at startup and once after
// each input settles; `?probe=1` (used by `tools/check_demo.sh`) captures every
// frame so the DOM contract (`#demo04-status`, `#demo04-hash`, `#demo04-seq`)
// follows input deterministically.

///|
extern "js" fn set_text(id : String, text : String) -> Unit =
  #|(id, t) => { const el = document.getElementById(id); if (el) el.textContent = t; }

///|
extern "js" fn log_console_error(text : String) -> Unit =
  #|(t) => { console.error(t); }

///|
extern "js" fn set_text_once_fail(reason : String) -> Unit =
  #|(r) => {
  #|  const el = document.getElementById('demo04-status');
  #|  if (!el) return;
  #|  if (el.textContent && el.textContent.startsWith('MOONBABY_DEMO04_FAIL')) return;
  #|  el.textContent = 'MOONBABY_DEMO04_FAIL ' + r;
  #|}

///|
extern "js" fn apply_control_visibility(mode : String) -> Unit =
  #|(mode) => {
  #|  const rows = document.querySelectorAll('.ctl');
  #|  for (const r of rows) {
  #|    const list = (r.getAttribute('data-modes') || '').split(/\s+/);
  #|    r.style.display = list.indexOf(mode) >= 0 ? 'contents' : 'none';
  #|  }
  #|}

///|
extern "js" fn query_param(key : String) -> String = "(k) => new URLSearchParams(globalThis.location.search).get(k) || ''"

///|
/// Marks the HUD readback dirty on real user input (normal mode only).
extern "js" fn on_demo_interaction(cb : () -> Unit) -> Unit =
  #|(cb) => {
  #|  const mark = () => cb();
  #|  globalThis.addEventListener('pointerdown', mark, { passive: true });
  #|  globalThis.addEventListener('pointermove', (e) => { if (e.buttons !== 0 || e.pointerType === 'touch') cb(); }, { passive: true });
  #|  globalThis.addEventListener('pointerup', mark, { passive: true });
  #|  globalThis.addEventListener('pointercancel', mark, { passive: true });
  #|  globalThis.addEventListener('wheel', mark, { passive: true });
  #|  globalThis.addEventListener('input', mark, { passive: true });
  #|  globalThis.addEventListener('change', mark, { passive: true });
  #|  globalThis.addEventListener('click', mark, { passive: true });
  #|  globalThis.addEventListener('keydown', mark, { passive: true });
  #|  globalThis.addEventListener('resize', mark, { passive: true });
  #|}

///|
/// Normal-mode readback waits this many frames after the last input before
/// sampling the frame (probe mode ignores it and captures every frame).
const CAPTURE_SETTLE_FRAMES : Int32 = 10

///|
extern "js" fn bind_slider(id : String, cb : (Double) -> Unit) -> Unit =
  #|(id, cb) => {
  #|  const el = document.getElementById(id);
  #|  if (el) el.addEventListener('input', () => cb(Number(el.value)));
  #|}

///|
extern "js" fn bind_click(id : String, cb : () -> Unit) -> Unit =
  #|(id, cb) => {
  #|  const el = document.getElementById(id);
  #|  if (el) el.addEventListener('click', () => cb());
  #|}

///|
fn fail(reason : String) -> Unit {
  log_console_error("MOONBABY_DEMO04_ERROR: " + reason)
  set_text_once_fail(reason)
}

///|
fn fnv1a_prefix(data : Bytes, byte_count : Int32) -> String {
  let limit = if byte_count > data.length() {
    data.length()
  } else {
    byte_count
  }
  let mut hash : UInt32 = 0x811c9dc5U
  for i in 0..<limit {
    hash = (hash ^ data[i].to_uint()) * 16777619U
  }
  let hex = hash.to_string(radix=16)
  let mut padded = hex
  while padded.length() < 8 {
    padded = "0" + padded
  }
  padded
}

///|
fn fnv1a_hex(data : Bytes) -> String {
  let mut hash : UInt32 = 0x811c9dc5U
  for i in 0..<data.length() {
    hash = (hash ^ data[i].to_uint()) * 16777619U
  }
  let hex = hash.to_string(radix=16)
  let mut padded = hex
  while padded.length() < 8 {
    padded = "0" + padded
  }
  padded
}

///|
fn pixel_at(
  data : Bytes,
  width : Int32,
  height : Int32,
  x : Int32,
  y : Int32,
) -> String {
  let px = if x < 0 { 0 } else if x >= width { width - 1 } else { x }
  let py = if y < 0 { 0 } else if y >= height { height - 1 } else { y }
  let offset = (py * width + px) * 4
  data[offset].to_int().to_string() +
  "," +
  data[offset + 1].to_int().to_string() +
  "," +
  data[offset + 2].to_int().to_string() +
  "," +
  data[offset + 3].to_int().to_string()
}

///|
fn project_point(
  camera : @core.ArcRotateCamera,
  width : Int32,
  height : Int32,
  x : Double,
  y : Double,
  z : Double,
) -> (Int32, Int32) {
  let aspect = width.to_double() / height.to_double()
  let m = @core.get_view_projection_matrix(camera, aspect)
  let clip_x = m[0] * x + m[4] * y + m[8] * z + m[12]
  let clip_y = m[1] * x + m[5] * y + m[9] * z + m[13]
  let clip_w = m[3] * x + m[7] * y + m[11] * z + m[15]
  let ndc_x = if clip_w != 0.0 { clip_x / clip_w } else { 0.0 }
  let ndc_y = if clip_w != 0.0 { clip_y / clip_w } else { 0.0 }
  let px = ((ndc_x * 0.5 + 0.5) * width.to_double()).to_int()
  let py = ((0.5 - ndc_y * 0.5) * height.to_double()).to_int()
  (px, py)
}

///|
fn pbr_sphere(
  engine : @core.EngineContext,
  name : String,
  x : Double,
  y : Double,
  z : Double,
  color : @math.Color3,
  roughness : Double,
  metallic : Double,
) -> (@core.Mesh, @material.PbrMaterialProps) {
  let mesh = @core.create_sphere(
    engine,
    options=@mesh.SphereOptions::new(diameter=2.0, segments=32),
  )
  mesh.set_name(name)
  mesh.position().set(x, y, z)
  let props = @material.create_pbr_material()
  props.base_color_factor = Some(@math.Color4::{
    r: color.r,
    g: color.g,
    b: color.b,
    a: 1.0,
  })
  props.metallic_factor = metallic
  props.roughness_factor = roughness
  props.environment_intensity = 1.0
  mesh.set_material(@material.Material::Pbr(props))
  (mesh, props)
}

///|
fn std_sphere(
  engine : @core.EngineContext,
  name : String,
  x : Double,
  y : Double,
  z : Double,
  props : @material.StandardMaterialProps,
  diameter? : Double,
) -> @core.Mesh {
  let mesh = @core.create_sphere(
    engine,
    options=@mesh.SphereOptions::new(
      diameter=diameter.unwrap_or(2.0),
      segments=32,
    ),
  )
  mesh.set_name(name)
  mesh.position().set(x, y, z)
  mesh.set_material(@material.Material::Standard(props))
  mesh
}

///|
fn attach_screenshot_loop(
  engine : @core.EngineContext,
  scene : @core.SceneContext,
  camera : @core.ArcRotateCamera,
  ok_text : String,
  pending_checks : Ref[Int32],
  pixel_pos : (Double, Double, Double),
  smooth_pos : (Double, Double, Double),
  rough_pos : (Double, Double, Double),
  composite_pos : (Double, Double, Double),
  is_hdr : Bool,
  is_ktx : Bool,
) -> Unit {
  // Probe mode (`?probe=1`) is the headless CI contract and captures every
  // frame; normal mode captures the first frame, then once after each input
  // settles, so the showcase stays at full frame rate.
  let probe = query_param("probe") == "1"
  let capture_pending = Ref::{ val: false, }
  let capture_dirty = Ref::{ val: true, }
  let idle_frames = Ref::{ val: CAPTURE_SETTLE_FRAMES, }
  if !probe {
    on_demo_interaction(fn() {
      capture_dirty.val = true
      idle_frames.val = 0
    })
  }
  let sep_checked = Ref::{ val: false, }
  let capture_seq : Ref[Int32] = { val: 0, }
  let surface = engine.surfaces[0]
  @core.on_before_render(scene, fn(_delta) {
    if capture_pending.val {
      return
    }
    if !probe {
      if !capture_dirty.val {
        return
      }
      if idle_frames.val < CAPTURE_SETTLE_FRAMES {
        idle_frames.val = idle_frames.val + 1
        if idle_frames.val < CAPTURE_SETTLE_FRAMES {
          return
        }
      }
      capture_dirty.val = false
    }
    capture_pending.val = true
    @core.capture_screenshot(
      surface,
      on_done=fn(shot) {
        capture_pending.val = false
        let width = shot.width
        let height = shot.height
        let (px, py) = project_point(
          camera,
          width,
          height,
          pixel_pos.0,
          pixel_pos.1,
          pixel_pos.2,
        )
        let (sx, sy) = project_point(
          camera,
          width,
          height,
          smooth_pos.0,
          smooth_pos.1,
          smooth_pos.2,
        )
        let (rx, ry) = project_point(
          camera,
          width,
          height,
          rough_pos.0,
          rough_pos.1,
          rough_pos.2,
        )
        if !sep_checked.val {
          sep_checked.val = true
          let ddx = (sx - rx).to_double()
          let ddy = (sy - ry).to_double()
          let dist = (ddx * ddx + ddy * ddy).sqrt()
          if dist < 60.0 {
            fail(
              "sphere sample positions too close on screen (dist=" +
              dist.to_string() +
              ")",
            )
            return
          }
        }
        let (cx, cy) = project_point(
          camera,
          width,
          height,
          composite_pos.0,
          composite_pos.1,
          composite_pos.2,
        )
        set_text(PIXEL_ID, pixel_at(shot.data, width, height, px, py))
        set_text(CORNER_ID, pixel_at(shot.data, width, height, 0, 0))
        set_text(SMOOTH_ID, pixel_at(shot.data, width, height, sx, sy))
        set_text(ROUGH_ID, pixel_at(shot.data, width, height, rx, ry))
        set_text(COMPOSITE_ID, pixel_at(shot.data, width, height, cx, cy))
        let sky_hash = fnv1a_prefix(shot.data, width * (height * 15 / 100) * 4)
        set_text(SKY_ID, sky_hash)
        if is_hdr {
          set_text(
            "demo04-gpu",
            "sky_hash=" +
            sky_hash +
            ",smooth=" +
            pixel_at(shot.data, width, height, sx, sy) +
            ",rough=" +
            pixel_at(shot.data, width, height, rx, ry),
          )
        }
        set_text(HASH_ID, fnv1a_hex(shot.data))
        if is_ktx {
          let mut bright = 0
          let mut idx = 0
          while idx < shot.data.length() {
            let r = shot.data[idx].to_int()
            let g = shot.data[idx + 1].to_int()
            let b = shot.data[idx + 2].to_int()
            if r + g + b > 90 {
              bright += 1
            }
            idx += 4
          }
          set_text("demo04-gpu", "bright_px=" + bright.to_string())
        }
        if pending_checks.val == 0 {
          set_text(STATUS_ID, ok_text)
        }
        // Monotonic commit barrier: written LAST so any reader observing a given
        // seq sees all screenshot fields above from that same capture.
        capture_seq.val = capture_seq.val + 1
        set_text("demo04-seq", capture_seq.val.to_string())
      },
      on_error=fn(err) {
        capture_pending.val = false
        fail(@core.decode_error(err))
      },
    )
  })
}

///|
const STATUS_ID : String = "demo04-status"

///|
const PIXEL_ID : String = "demo04-pixel"

///|
const CORNER_ID : String = "demo04-corner"

///|
const SMOOTH_ID : String = "demo04-smooth"

///|
const ROUGH_ID : String = "demo04-rough"

///|
const COMPOSITE_ID : String = "demo04-composite"

///|
const HASH_ID : String = "demo04-hash"

///|
const SKY_ID : String = "demo04-sky"

///|
fn setup_camera_and_base(
  engine : @core.EngineContext,
  target_x : Double,
  target_y : Double,
  radius : Double,
) -> (@core.SceneContext, @core.ArcRotateCamera) {
  let scene = @core.create_scene_context(engine.surfaces[0])
  scene.set_clear_color(@gpu.Color::new(0.11, 0.13, 0.19, a=1.0))
  let camera = @core.create_arc_rotate_camera(0.65, 1.25, radius, {
    x: target_x,
    y: target_y,
    z: 0.0,
  })
  let _ = @core.set_camera_limits(
    camera,
    @core.ArcRotateCameraLimits::new(
      lower_beta_limit=0.25,
      upper_beta_limit=1.48,
      lower_radius_limit=4.0,
      upper_radius_limit=22.0,
    ),
  )
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  let _ = @core.on_engine_gpu_error(engine, fn(err) {
    fail("gpu: " + err.to_string())
  })
  (scene, camera)
}

///|
fn start_hdr_like(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  lighting_only : Bool,
) -> Unit {
  let (scene, camera) = setup_camera_and_base(engine, 0.0, 0.85, 12.0)
  let gold : @math.Color3 = { r: 0.95, g: 0.75, b: 0.32, }
  let blue : @math.Color3 = { r: 0.28, g: 0.52, b: 0.92, }
  let (smooth_m, _) = pbr_sphere(
    engine, "smooth-metal", 0.0, 1.65, -2.8, gold, 0.06, 1.0,
  )
  let (rough_m, _) = pbr_sphere(
    engine, "rough-metal", 0.0, 1.65, 0.0, gold, 0.86, 1.0,
  )
  let (diel, _) = pbr_sphere(
    engine, "smooth-dielectric", 0.0, 1.65, 2.8, blue, 0.14, 0.0,
  )
  for m in [smooth_m, rough_m, diel] {
    try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(m))
  }

  // Install visible-skybox shader patch paths BEFORE the skybox is built:
  // - default `hdr` mode: dynamic `scene.envRotationY` patch (rotation slider
  //   rotates both lighting and skybox).
  // - `lighting` mode: fixed skybox rotation patch so lighting-rotation slider
  //   (`set_environment_lighting_rotation`) only rotates IBL lighting.
  @core.set_environment_blur(scene, 0.0)
  if lighting_only {
    @core.set_environment_skybox_rotation(scene, 0.0)
    bind_slider("demo04-lighting-rotation", fn(v) {
      @core.set_environment_lighting_rotation(scene, v)
    })
  } else {
    @core.set_environment_rotation(scene, 0.0)
    bind_slider("demo04-lighting-rotation", fn(v) {
      @core.set_environment_lighting_rotation(scene, v)
    })
  }
  bind_slider("demo04-rotation", fn(v) {
    @core.set_environment_rotation(scene, v)
  })
  bind_slider("demo04-blur", fn(v) { @core.set_environment_blur(scene, v) })

  let pending_checks : Ref[Int32] = { val: 1, }
  let opts = @web.HdrLoadOptions::new(
    face_size=64,
    use_cubemap_skybox=true,
    skip_ground=true,
  )
  let ok_text = if lighting_only {
    "MOONBABY_DEMO04_LIGHTING_OK"
  } else {
    "MOONBABY_DEMO04_OK"
  }
  @web.load_hdr_environment(
    scene,
    "/assets/environment/studio_small_09_1k.hdr",
    options=opts,
    on_done=fn(_env) {
      @core.register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
        fail(@core.decode_error(e))
      })
      pending_checks.val = 0
      let _attach = @web.attach_control(camera, canvas, scene~)
      attach_screenshot_loop(
        engine,
        scene,
        camera,
        ok_text,
        pending_checks,
        (0.0, 1.65, 2.8),
        (0.0, 1.65, -2.8),
        (0.0, 1.65, 0.0),
        (0.0, 1.65, 2.8),
        true,
        false,
      )
      @web.start_engine(engine)
    },
    on_error=fn(e) { fail(@core.decode_error(e)) },
  )
}

///|
fn start_env_mode(engine : @core.EngineContext, canvas : @js.JsValue) -> Unit {
  let (scene, camera) = setup_camera_and_base(engine, 0.0, 0.85, 12.0)
  let gold : @math.Color3 = { r: 0.92, g: 0.74, b: 0.3, }
  let blue : @math.Color3 = { r: 0.25, g: 0.5, b: 0.92, }
  let (m1, p1) = pbr_sphere(
    engine, "env-metal-a", 0.0, 1.65, -2.8, gold, 0.15, 1.0,
  )
  let (m2, p2) = pbr_sphere(
    engine, "env-metal-b", 0.0, 1.65, 0.0, gold, 0.7, 1.0,
  )
  let (m3, p3) = pbr_sphere(
    engine, "env-dielectric", 0.0, 1.65, 2.8, blue, 0.2, 0.0,
  )
  // Keep a direct-light shader path but zero its contribution, so this mode
  // cannot pass using punctual lighting while RGBD/SH IBL is broken.
  for props in [p1, p2, p3] {
    props.direct_intensity = 0.0
  }
  let dir = @core.create_directional_light(
    { x: -0.5, y: -1.0, z: -0.45, },
    intensity=0.8,
  )
  try! @core.add_to_scene(
    scene,
    @core.SceneEntity::Light(@core.Light::Directional(dir)),
  )
  for m in [m1, m2, m3] {
    try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(m))
  }
  let pending_checks : Ref[Int32] = { val: 1, }
  bind_slider("demo04-exposure", fn(v) {
    let upd = @core.ImageProcessingUpdate::new(exposure=v)
    @core.set_scene_image_processing(scene, upd, on_done=fn() { () }, on_error=fn(
      e,
    ) {
      fail(@core.decode_error(e))
    })
  })
  let opts = @web.EnvironmentLoadOptions::new(skip_ground=true)
  @web.load_environment(
    scene,
    "/assets/environment/synthetic.env",
    options=opts,
    on_done=fn(_) {
      let ip = scene.image_processing
      let side_effect_ok = ip.tone_mapping_enabled &&
        (ip.exposure - 0.8).abs() < 1.0e-6 &&
        (ip.contrast - 1.2).abs() < 1.0e-6
      if !side_effect_ok {
        fail("unexpected .env image processing defaults")
        return
      }
      set_text("demo04-info", "tm=1,exp=0.8,con=1.2,sky=solid")
      @core.register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
        fail(@core.decode_error(e))
      })
      pending_checks.val = 0
      let _attach = @web.attach_control(camera, canvas, scene~)
      attach_screenshot_loop(
        engine,
        scene,
        camera,
        "MOONBABY_DEMO04_ENV_OK",
        pending_checks,
        (0.0, 1.65, 0.0),
        (0.0, 1.65, -2.8),
        (0.0, 1.65, 0.0),
        (0.0, 1.65, 2.8),
        false,
        false,
      )
      @web.start_engine(engine)
    },
    on_error=fn(e) { fail(@core.decode_error(e)) },
  )
}

///|
fn start_standard_mode(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
) -> Unit {
  let (scene, camera) = setup_camera_and_base(engine, 0.0, 1.05, 11.5)
  let pending_checks : Ref[Int32] = { val: 1, }
  let cube_base = "/assets/environment/cube/sky"
  @web.load_cube_texture(
    engine,
    cube_base,
    ext=".png",
    on_done=fn(cube_first) {
      // Set reflection cube BEFORE creating/binding mesh materials so
      // Standard feature bits include STD_HAS_CUBE_REFLECTION on build.
      let refl_props = @material.create_standard_material()
      // Keep diffuse/specular modest so cube reflection chromaticity dominates
      // and neither sphere's centre sample saturates to pure white highlight.
      refl_props.diffuse_color = { r: 0.16, g: 0.16, b: 0.18, }
      refl_props.specular_color = { r: 0.06, g: 0.06, b: 0.06, }
      refl_props.specular_power = 64.0
      refl_props.reflection_level = 1.0
      @material.set_standard_reflection_cube_texture(
        refl_props,
        cube=cube_first,
      )

      let plain_props = @material.create_standard_material()
      plain_props.diffuse_color = { r: 0.42, g: 0.42, b: 0.44, }
      plain_props.specular_color = { r: 0.04, g: 0.04, b: 0.04, }
      plain_props.specular_power = 32.0

      let m_refl = std_sphere(engine, "cube-refl", 0.0, 2.2, -1.9, refl_props)
      let m_plain = std_sphere(engine, "plain-std", 0.0, 2.2, 1.9, plain_props)
      let hemi = @core.create_hemispheric_light(intensity=0.3)
      hemi.set_ground_color({ r: 0.2, g: 0.2, b: 0.25, })
      let dir = @core.create_directional_light(
        { x: -0.3, y: -0.6, z: -1.0, },
        intensity=0.45,
      )
      try! @core.add_to_scene(
        scene,
        @core.SceneEntity::Light(@core.Light::Hemispheric(hemi)),
      )
      try! @core.add_to_scene(
        scene,
        @core.SceneEntity::Light(@core.Light::Directional(dir)),
      )
      try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(m_refl))
      try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(m_plain))

      @web.load_skybox(
        scene,
        cube_base,
        ".png",
        size=100.0,
        on_done=fn() {
          @web.load_cube_texture(
            engine,
            cube_base,
            ext=".png",
            on_done=fn(cube_second) {
              let shared = physical_equal(
                cube_first.texture,
                cube_second.texture,
              )
              set_text(
                "demo04-info",
                "shared_cache=" +
                (if shared { "1" } else { "0" }) +
                ",sky=std_cube",
              )
              let has_refl : Ref[Bool] = { val: true, }
              bind_click("demo04-toggle-reflection", fn() {
                if has_refl.val {
                  @material.set_standard_reflection_cube_texture(refl_props)
                } else {
                  @material.set_standard_reflection_cube_texture(
                    refl_props,
                    cube=cube_first,
                  )
                }
                has_refl.val = !has_refl.val
                @core.rebuild_material(
                  scene,
                  @material.Material::Standard(refl_props),
                ) catch {
                  e => fail(@core.decode_error(e))
                }
              })
              @core.register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
                fail(@core.decode_error(e))
              })
              pending_checks.val = 0
              let _attach = @web.attach_control(camera, canvas, scene~)
              attach_screenshot_loop(
                engine,
                scene,
                camera,
                "MOONBABY_DEMO04_STD_OK",
                pending_checks,
                (0.0, 2.2, -1.9),
                (0.0, 2.2, -1.9),
                (0.0, 2.2, 1.9),
                (0.0, 2.2, 1.9),
                false,
                false,
              )
              @web.start_engine(engine)
            },
            on_error=fn(e) { fail(@core.decode_error(e)) },
          )
        },
        on_error=fn(e) { fail(@core.decode_error(e)) },
      )
    },
    on_error=fn(e) { fail(@core.decode_error(e)) },
  )
}

///|
fn local_ktx2_urls() -> Map[String, Map[String, String]] {
  let dir = "/assets/ktx2-decoder"
  let wm : Map[String, Map[String, String]] = Map([])
  wm.set("Transcoder", Map([("WasmBaseUrl", dir)]))
  wm.set(
    "MSCTranscoder",
    Map([
      ("JSModuleURL", dir + "/msc_basis_transcoder.js"),
      ("WasmModuleURL", dir + "/msc_basis_transcoder.wasm"),
    ]),
  )
  wm.set("ZSTDDecoder", Map([("WasmModuleURL", dir + "/zstddec.wasm")]))
  let simple : Array[(String, String)] = [
    ("LiteTranscoder_UASTC_ASTC", "uastc_astc.wasm"),
    ("LiteTranscoder_UASTC_BC7", "uastc_bc7.wasm"),
    ("LiteTranscoder_UASTC_R8_UNORM", "uastc_r8_unorm.wasm"),
    ("LiteTranscoder_UASTC_RG8_UNORM", "uastc_rg8_unorm.wasm"),
    ("LiteTranscoder_UASTC_RGBA_SRGB", "uastc_rgba8_srgb_v2.wasm"),
    ("LiteTranscoder_UASTC_RGBA_UNORM", "uastc_rgba8_unorm_v2.wasm"),
  ]
  for pair in simple {
    wm.set(pair.0, Map([("WasmModuleURL", dir + "/" + pair.1)]))
  }
  wm
}

///|
fn run_ktx_finish(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  scene : @core.SceneContext,
  camera : @core.ArcRotateCamera,
  tex_ktx1 : @texture.Texture2D,
  tex_fb : @texture.Texture2D,
  tex_k2 : @texture.Texture2D,
  tex_rgba : @texture.Texture2D,
  slot_tex : @texture.Texture2D,
  tr_default : String,
  tr_rgba : String,
  bc_info : String,
  pending_checks : Ref[Int32],
) -> Unit {
  let fmt_k2 = tex_k2.texture.format().to_string()
  let mips_k2 = tex_k2.texture.mip_level_count()
  let mips_rgba = tex_rgba.texture.mip_level_count()
  let fmt_rgba = tex_rgba.texture.format().to_string()
  // Real decoder negative + retry: PNG bytes fail KTX2 signature validation.
  @web.load_ktx2_texture_2d(
    engine,
    "/assets/environment/ktx1/color.png",
    on_done=fn(_) { fail("PNG bytes decoded as valid KTX2") },
    on_error=fn(_) {
      @web.load_ktx2_texture_2d(
        engine,
        "/assets/environment/ktx2/color-uastc.ktx2",
        on_done=fn(_tex_retry) {
          let mats = [tex_ktx1, tex_k2, tex_rgba, tex_fb, slot_tex]
          let zs = [-4.4, -2.2, 0.0, 2.2, 4.4]
          for i in 0..<5 {
            let props = @material.create_standard_material()
            props.disable_lighting = true
            props.emissive_color = { r: 1.0, g: 1.0, b: 1.0, }
            props.diffuse_texture = Some(mats[i])
            let m = std_sphere(
              engine,
              "ktx-" + i.to_string(),
              0.0,
              2.4,
              zs[i],
              props,
              diameter=1.7,
            )
            try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(m))
          }
          set_text(
            "demo04-info",
            "ktx1=" +
            tex_ktx1.texture.format().to_string() +
            ":" +
            tex_ktx1.texture.mip_level_count().to_string() +
            ",fb=" +
            tex_fb.texture.format().to_string() +
            ",ktx2=" +
            fmt_k2 +
            ":" +
            mips_k2.to_string() +
            ",tr=" +
            tr_default +
            ",rgba=" +
            fmt_rgba +
            ":" +
            mips_rgba.to_string() +
            ",trRgba=" +
            tr_rgba +
            ",bc7=" +
            bc_info +
            ",retry=ok",
          )
          set_text("demo04-gpu", "decode_and_upload=ok")
          @core.register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
            fail(@core.decode_error(e))
          })
          pending_checks.val = 0
          let _attach = @web.attach_control(camera, canvas, scene~)
          attach_screenshot_loop(
            engine,
            scene,
            camera,
            "MOONBABY_DEMO04_KTX_OK",
            pending_checks,
            (0.0, 2.4, 0.0),
            (0.0, 2.4, -2.2),
            (0.0, 2.4, 0.0),
            (0.0, 2.4, 2.2),
            false,
            true,
          )
          @web.start_engine(engine)
        },
        on_error=fn(e) { fail("ktx2 retry: " + @core.decode_error(e)) },
      )
    },
  )
}

///|
fn start_ktx_mode(engine : @core.EngineContext, canvas : @js.JsValue) -> Unit {
  // Self-hosted decoder + secondary WASM URLs MUST be set before first KTX2 load.
  @web.set_ktx2_decoder_url(
    "/assets/ktx2-decoder/babylon.ktx2Decoder.js",
    wasm_urls=local_ktx2_urls(),
  )
  let (scene, camera) = setup_camera_and_base(engine, 0.0, 1.2, 14.5)
  scene.set_clear_color(@gpu.Color::new(0.06, 0.07, 0.1, a=1.0))
  let pending_checks : Ref[Int32] = { val: 1, }
  let ktx1_base = "/assets/environment/ktx1/color.png"
  let ktx2_url = "/assets/environment/ktx2/color-uastc.ktx2"

  @web.load_ktx_texture_2d(
    engine,
    ktx1_base,
    ["-bc.ktx", "-etc2.ktx", "-astc.ktx"],
    on_done=fn(tex_ktx1) {
      @web.load_ktx_texture_2d(
        engine,
        ktx1_base,
        ["-nosuchfmt.ktx"],
        on_done=fn(tex_fb) {
          @web.load_ktx2_texture_2d(
            engine,
            ktx2_url,
            srgb=false,
            on_done=fn(tex_k2) {
              let info_default = @web.last_ktx2_transcoder_info()
              let tr_default = info_default.0
              @web.load_ktx2_texture_2d_force_rgba(
                engine,
                ktx2_url,
                on_done=fn(tex_rgba) {
                  let info_rgba = @web.last_ktx2_transcoder_info()
                  if tex_rgba.texture.format() != @gpu.TextureFormat::Rgba8Unorm {
                    fail("forceRGBA produced non-RGBA8 GPU format")
                    return
                  }
                  let tr_rgba = info_rgba.0
                  if engine.device
                    .features()
                    .has(@gpu.FEATURE_TEXTURE_COMPRESSION_BC) {
                    @web.load_ktx2_texture_2d_with_caps(
                      engine,
                      ktx2_url,
                      {
                        astc: false,
                        bptc: true,
                        s3tc: true,
                        pvrtc: false,
                        etc2: false,
                        etc1: false,
                      },
                      on_done=fn(tex_bc7) {
                        let bc_info = tex_bc7.texture.format().to_string() +
                          ":" +
                          tex_bc7.texture.mip_level_count().to_string()
                        run_ktx_finish(
                          engine, canvas, scene, camera, tex_ktx1, tex_fb, tex_k2,
                          tex_rgba, tex_bc7, tr_default, tr_rgba, bc_info, pending_checks,
                        )
                      },
                      on_error=fn(e) {
                        fail("ktx2 bc7: " + @core.decode_error(e))
                      },
                    )
                  } else {
                    run_ktx_finish(
                      engine, canvas, scene, camera, tex_ktx1, tex_fb, tex_k2, tex_rgba,
                      tex_rgba, tr_default, tr_rgba, "skipped", pending_checks,
                    )
                  }
                },
                on_error=fn(e) { fail("forceRGBA: " + @core.decode_error(e)) },
              )
            },
            on_error=fn(e) { fail("ktx2 default: " + @core.decode_error(e)) },
          )
        },
        on_error=fn(e) { fail("ktx1 fallback: " + @core.decode_error(e)) },
      )
    },
    on_error=fn(e) { fail("ktx1: " + @core.decode_error(e)) },
  )
}

///|
fn start_demo_by_mode(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
) -> Unit {
  let raw = query_param("mode")
  let mode = if raw == "" { "hdr" } else { raw }
  set_text("demo04-mode", mode)
  apply_control_visibility(mode)
  match mode {
    "env" => start_env_mode(engine, canvas)
    "standard" => start_standard_mode(engine, canvas)
    "ktx" => start_ktx_mode(engine, canvas)
    "lighting" => start_hdr_like(engine, canvas, true)
    _ => start_hdr_like(engine, canvas, false)
  }
}

///|
#export_name("run_demo")
pub fn run_demo() -> Unit {
  match @web.get_canvas_by_id("gpu") {
    None => fail("canvas #gpu not found")
    Some(canvas) =>
      @web.create_engine(
        canvas,
        options=@core.SurfaceOptions::new(max_device_pixel_ratio=2.0),
        on_done=fn(engine) { start_demo_by_mode(engine, canvas) },
        on_error=fn(err) { fail(@core.decode_error(err)) },
      )
  }
}
