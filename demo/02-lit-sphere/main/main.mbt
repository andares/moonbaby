// demo/02-lit-sphere — S3 demo: textured Standard material sphere + ground,
// specular highlight, hemisphere/directional/point/spot lights, orbit camera
// with panning, touch pinch and limits, and a swapchain screenshot readback
// that publishes pixels and a frame checksum into the DOM. Normal visits
// sample the HUD at startup and after input settles; `?probe=1` (used by
// `tools/check_demo.sh 02-lit-sphere`) captures every frame. The sphere also
// exercises S4's Standard per-texture UV-transform bind-group order on real
// WebGPU.

///|
extern "js" fn set_text(id : String, text : String) -> Unit =
  #|(id, t) => { const el = document.getElementById(id); if (el) el.textContent = t; }

///|
const STATUS_ID : String = "demo02-status"

///|
const PIXEL_ID : String = "demo02-pixel"

///|
const CORNER_ID : String = "demo02-corner"

///|
const HASH_ID : String = "demo02-hash"

///|
/// `?probe=1` enables the headless CI probe contract (`tools/check_demo.sh`):
/// capture every frame so the DOM hash follows input. Normal visits keep the
/// probe off and sample the HUD only at startup and after input settles.
extern "js" fn probe_mode_enabled() -> Bool = "() => new URLSearchParams(globalThis.location.search).get('probe') === '1'"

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
extern "js" fn log_console_error(text : String) -> Unit =
  #|(t) => { console.error(t); }

///|
fn fail(reason : String) -> Unit {
  log_console_error("MOONBABY_DEMO02_ERROR: " + reason)
  set_text_once_fail(reason)
}

///|
extern "js" fn set_text_once_fail(reason : String) -> Unit =
  #|(r) => {
  #|  const el = document.getElementById('demo02-status');
  #|  if (!el) return;
  #|  if (el.textContent && el.textContent.startsWith('MOONBABY_DEMO02_FAIL')) return;
  #|  el.textContent = 'MOONBABY_DEMO02_FAIL ' + r;
  #|}

///|
/// 32-bit FNV-1a over the frame bytes, hex-encoded.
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
fn pixel_string(data : Bytes, offset : Int32) -> String {
  data[offset].to_int().to_string() +
  "," +
  data[offset + 1].to_int().to_string() +
  "," +
  data[offset + 2].to_int().to_string() +
  "," +
  data[offset + 3].to_int().to_string()
}

///|
/// 8×8 checker RGBA8 texture with strong red/blue squares, generated in code
/// so the demo has no external asset dependency.
fn checker_pixels() -> Bytes {
  let size = 8
  Bytes::makei(size * size * 4, fn(i) {
    let x = i / 4 % size
    let y = i / (size * 4)
    let channel = i % 4
    let red = (x / 4 + y / 4) % 2 == 0
    if channel == 0 {
      (230).to_byte()
    } else if channel == 1 {
      (70).to_byte()
    } else if channel == 2 {
      (if red { 50 } else { 230 }).to_byte()
    } else {
      (255).to_byte()
    }
  })
}

///|
/// 8×8 checker RGBA8 texture for the ground (green / light grey).
fn ground_checker_pixels() -> Bytes {
  let size = 8
  Bytes::makei(size * size * 4, fn(i) {
    let x = i / 4 % size
    let y = i / (size * 4)
    let channel = i % 4
    let light = (x + y) % 2 == 0
    if channel == 0 {
      (if light { 200 } else { 70 }).to_byte()
    } else if channel == 1 {
      (if light { 210 } else { 150 }).to_byte()
    } else if channel == 2 {
      (if light { 190 } else { 90 }).to_byte()
    } else {
      (255).to_byte()
    }
  })
}

///|
fn start_scene(engine : @core.EngineContext, canvas : @js.JsValue) -> Unit {
  let scene = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.05, 6.0, {
    x: 0.0,
    y: 0.8,
    z: 0.0,
  })
  let _ = @core.set_camera_limits(
    camera,
    @core.ArcRotateCameraLimits::new(
      lower_beta_limit=0.2,
      upper_beta_limit=1.5,
      lower_radius_limit=2.5,
      upper_radius_limit=12.0,
    ),
  )
  let hemi = @core.create_hemispheric_light(intensity=0.45)
  hemi.set_ground_color({ r: 0.2, g: 0.2, b: 0.25, })
  let dir = @core.create_directional_light(
    { x: -0.4, y: -1.0, z: -0.5, },
    intensity=0.8,
  )
  let point = @core.create_point_light(
    { x: 2.5, y: 2.0, z: 2.5, },
    intensity=1.2,
  )
  point.set_range(12.0)
  point.set_diffuse({ r: 1.0, g: 0.75, b: 0.4, })
  let spot = @core.create_spot_light(
    { x: -3.0, y: 3.5, z: 1.0, },
    { x: 0.6, y: -0.8, z: -0.2, },
    0.9,
    8.0,
    intensity=1.4,
  )
  spot.set_range(14.0)
  spot.set_diffuse({ r: 0.5, g: 0.8, b: 1.0, })
  let sphere = @core.create_sphere(
    engine,
    options=@mesh.SphereOptions::new(diameter=2.2, segments=32),
  )
  let sphere_mat = @material.create_standard_material()
  sphere_mat.diffuse_color = { r: 1.0, g: 1.0, b: 1.0, }
  sphere_mat.specular_power = 48.0
  sphere_mat.uv_scale = (2.0, 2.0)
  let sphere_texture = try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(checker_pixels()),
    8,
    8,
    options=@texture.PixelsTexture2DOptions::new(
      min_filter=@gpu.FilterMode::Linear,
      mag_filter=@gpu.FilterMode::Linear,
    ),
  )
  sphere_mat.diffuse_texture = Some(sphere_texture)
  // S4 regression: exercise the upstream stdUvTx binding order on the real
  // WebGPU backend while keeping the same pixels and DOM contract.
  let _ = @material.enable_material_uv_transform(
    @material.Material::Standard(sphere_mat),
  )
  sphere.position().set(0.0, 1.1, 0.0)
  sphere.set_material(@material.Material::Standard(sphere_mat))
  let ground = @core.create_ground(
    engine,
    options=@mesh.GroundOptions::new(
      width=12.0,
      height=12.0,
      subdivisions=8,
      uv_scale=(3.0, 3.0),
    ),
  )
  let ground_mat = @material.create_standard_material()
  ground_mat.diffuse_color = { r: 1.0, g: 1.0, b: 1.0, }
  ground_mat.specular_power = 16.0
  let ground_texture = try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(ground_checker_pixels()),
    8,
    8,
    options=@texture.PixelsTexture2DOptions::new(
      min_filter=@gpu.FilterMode::Linear,
      mag_filter=@gpu.FilterMode::Linear,
    ),
  )
  ground_mat.diffuse_texture = Some(ground_texture)
  ground.set_material(@material.Material::Standard(ground_mat))
  let torus = @core.create_torus(
    engine,
    options=@mesh.TorusOptions::new(
      diameter=1.0,
      thickness=0.35,
      tessellation=24,
    ),
  )
  let torus_mat = @material.create_standard_material()
  torus_mat.diffuse_color = { r: 0.75, g: 0.78, b: 0.85, }
  torus_mat.specular_power = 96.0
  torus.position().set(-2.2, 0.9, -0.6)
  torus.set_material(@material.Material::Standard(torus_mat))
  try {
    @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
    @core.add_to_scene(
      scene,
      @core.SceneEntity::Light(@core.Light::Hemispheric(hemi)),
    )
    @core.add_to_scene(
      scene,
      @core.SceneEntity::Light(@core.Light::Directional(dir)),
    )
    @core.add_to_scene(
      scene,
      @core.SceneEntity::Light(@core.Light::Point(point)),
    )
    @core.add_to_scene(scene, @core.SceneEntity::Light(@core.Light::Spot(spot)))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(sphere))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(ground))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(torus))
  } catch {
    err => {
      fail(@core.decode_error(err))
      return
    }
  }
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    fail(@core.decode_error(err))
  })
  let _ = @core.on_engine_gpu_error(engine, fn(err) {
    fail("gpu: " + err.to_string())
  })
  let _detach = @web.attach_control(camera, canvas, scene~)

  // One capture in flight at a time. Probe mode (`?probe=1`) requests a
  // screenshot on each frame as soon as the previous readback completes;
  // normal mode captures the first frame, then once after each input settles.
  let probe = probe_mode_enabled()
  let capture_pending = Ref::{ val: false, }
  let capture_dirty = Ref::{ val: true, }
  let idle_frames = Ref::{ val: CAPTURE_SETTLE_FRAMES, }
  if !probe {
    on_demo_interaction(fn() {
      capture_dirty.val = true
      idle_frames.val = 0
    })
  }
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
        let center_x = shot.width / 2 * 4
        let center_y = shot.height / 2
        let center_offset = center_y * shot.width * 4 + center_x
        set_text(PIXEL_ID, pixel_string(shot.data, center_offset))
        set_text(CORNER_ID, pixel_string(shot.data, 0))
        set_text(HASH_ID, fnv1a_hex(shot.data))
        set_text(STATUS_ID, "MOONBABY_DEMO02_OK")
      },
      on_error=fn(err) {
        capture_pending.val = false
        fail(@core.decode_error(err))
      },
    )
  })
  @web.start_engine(engine)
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
        on_done=fn(engine) { start_scene(engine, canvas) },
        on_error=fn(err) { fail(@core.decode_error(err)) },
      )
  }
}
