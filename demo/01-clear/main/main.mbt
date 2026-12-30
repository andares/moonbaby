// demo/01-clear — moonbaby's first real rendering demo (S2).
//
// Pure MoonBit on top of `moonbaby/core` and `moonbaby/web`: a sphere and a box
// with StandardMaterial under a hemispheric + a directional light, 4x MSAA,
// reverse-Z depth, an ArcRotateCamera controlled by mouse drag / wheel, and a
// swapchain screenshot readback that publishes pixels and a frame checksum
// into the DOM. Normal visits sample the HUD at startup and after input
// settles; `?probe=1` (used by `tools/check_demo.sh`) captures every frame.

///|
extern "js" fn set_text(id : String, text : String) -> Unit =
  #|(id, t) => { const el = document.getElementById(id); if (el) el.textContent = t; }

///|
const STATUS_ID : String = "demo01-status"

///|
const PIXEL_ID : String = "demo01-pixel"

///|
const CORNER_ID : String = "demo01-corner"

///|
const HASH_ID : String = "demo01-hash"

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
  log_console_error("MOONBABY_DEMO01_ERROR: " + reason)
  set_text_once_fail(reason)
}

///|
extern "js" fn set_text_once_fail(reason : String) -> Unit =
  #|(r) => {
  #|  const el = document.getElementById('demo01-status');
  #|  if (!el) return;
  #|  if (el.textContent && el.textContent.startsWith('MOONBABY_DEMO01_FAIL')) return;
  #|  el.textContent = 'MOONBABY_DEMO01_FAIL ' + r;
  #|}

///|
/// 32-bit FNV-1a over the frame bytes, hex-encoded (padding-agnostic, so only
/// the tightly packed RGBA8 data is hashed).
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

///|
fn start_scene(engine : @core.EngineContext, canvas : @js.JsValue) -> Unit {
  let scene = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.05, 6.5, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let hemi = @core.create_hemispheric_light(intensity=0.65)
  hemi.set_ground_color({ r: 0.15, g: 0.15, b: 0.2, })
  let dir = @core.create_directional_light(
    { x: -0.45, y: -1.0, z: -0.5, },
    intensity=0.85,
  )
  let sphere = @core.create_sphere(
    engine,
    options=@mesh.SphereOptions::new(diameter=2.0, segments=32),
  )
  let sphere_mat = @material.create_standard_material()
  sphere_mat.diffuse_color = { r: 0.85, g: 0.32, b: 0.24, }
  sphere.set_material(@material.Material::Standard(sphere_mat))
  let box = @core.create_box(engine, options=@mesh.BoxOptions::new(size=1.2))
  let box_mat = @material.create_standard_material()
  box_mat.diffuse_color = { r: 0.25, g: 0.58, b: 0.88, }
  box.position().set(0.0, -0.25, 2.2)
  box.set_material(@material.Material::Standard(box_mat))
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
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(sphere))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(box))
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
        set_text(STATUS_ID, "MOONBABY_DEMO01_OK")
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
