// demo/03-pbr-sphere — S4 demo: PBR metallic/roughness matrix (smooth/rough
// dielectric and metal plus an intermediate sphere) next to a Standard
// textured ground, a composite PBR sphere using sRGB baseColor, linear ORM,
// normal and emissive textures, four light kinds, orbit camera and screenshot
// readback with fixed sphere samples and a frame checksum. Normal visits sample
// the HUD at startup and after input settles; `?probe=1` (used by
// `tools/check_demo.sh 03-pbr-sphere`) captures every frame.

///|
extern "js" fn set_text(id : String, text : String) -> Unit =
  #|(id, t) => { const el = document.getElementById(id); if (el) el.textContent = t; }

///|
const STATUS_ID : String = "demo03-status"

///|
const PIXEL_ID : String = "demo03-pixel"

///|
const CORNER_ID : String = "demo03-corner"

///|
const SMOOTH_ID : String = "demo03-smooth"

///|
const ROUGH_ID : String = "demo03-rough"

///|
const COMPOSITE_ID : String = "demo03-composite"

///|
const HASH_ID : String = "demo03-hash"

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
extern "js" fn set_text_once_fail(reason : String) -> Unit =
  #|(r) => {
  #|  const el = document.getElementById('demo03-status');
  #|  if (!el) return;
  #|  if (el.textContent && el.textContent.startsWith('MOONBABY_DEMO03_FAIL')) return;
  #|  el.textContent = 'MOONBABY_DEMO03_FAIL ' + r;
  #|}

///|
fn fail(reason : String) -> Unit {
  log_console_error("MOONBABY_DEMO03_ERROR: " + reason)
  set_text_once_fail(reason)
}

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
/// Projects a world-space point through the current camera and returns its
/// pixel coordinate in a readback of `width` x `height`.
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
/// 32×32 sRGB baseColor texture: saturated orange/teal checker tiles.
fn base_color_pixels() -> Bytes {
  let size = 32
  Bytes::makei(size * size * 4, fn(i) {
    let x = i / 4 % size
    let y = i / (size * 4)
    let channel = i % 4
    let warm = (x / 4 + y / 4) % 2 == 0
    match channel {
      0 => (if warm { 240 } else { 40 }).to_byte()
      1 => (if warm { 150 } else { 170 }).to_byte()
      2 => (if warm { 60 } else { 225 }).to_byte()
      _ => (255).to_byte()
    }
  })
}

///|
/// 16×16 linear ORM texture: R occlusion, G roughness, B metallic.
fn orm_pixels() -> Bytes {
  let size = 16
  Bytes::makei(size * size * 4, fn(i) {
    let x = i / 4 % size
    let y = i / (size * 4)
    let channel = i % 4
    let grid = (x + y) % 8 == 0
    let rough = 70 + (x * 12 + y * 5) % 70
    let metal = if (x / 4 + y / 4) % 2 == 0 { 235 } else { 150 }
    match channel {
      0 => (if grid { 170 } else { 255 }).to_byte()
      1 => rough.to_byte()
      2 => metal.to_byte()
      _ => (255).to_byte()
    }
  })
}

///|
/// 32×32 linear tangent-space normal map with a sinusoidal bump field.
fn normal_pixels() -> Bytes {
  let size = 32
  let tau = 6.283185307179586
  Bytes::makei(size * size * 4, fn(i) {
    let x = i / 4 % size
    let y = i / (size * 4)
    let channel = i % 4
    let u = x.to_double() / size.to_double() * tau
    let v = y.to_double() / size.to_double() * tau
    let nx = 0.62 * @cmath.sin(u * 3.0 + v * 2.0)
    let ny = 0.62 * @cmath.cos(u * 2.0 - v * 3.0)
    let nz = (1.0 - nx * nx - ny * ny).sqrt()
    match channel {
      0 => ((nx * 0.5 + 0.5) * 255.0).to_int().to_byte()
      1 => ((ny * 0.5 + 0.5) * 255.0).to_int().to_byte()
      2 => ((nz * 0.5 + 0.5) * 255.0).to_int().to_byte()
      _ => (255).to_byte()
    }
  })
}

///|
/// 32×32 linear emissive texture: glowing magenta/cyan rings and bars.
fn emissive_pixels() -> Bytes {
  let size = 32
  Bytes::makei(size * size * 4, fn(i) {
    let x = i / 4 % size
    let y = i / (size * 4)
    let channel = i % 4
    let cx = x.to_double() - 15.5
    let cy = y.to_double() - 15.5
    let radius = (cx * cx + cy * cy).sqrt()
    let ring = radius > 6.0 && radius < 11.0
    let bar = x >= 14 && x <= 17
    if ring || bar {
      match channel {
        0 => (if bar { 60 } else { 255 }).to_byte()
        1 => (if bar { 220 } else { 90 }).to_byte()
        2 => (if bar { 255 } else { 220 }).to_byte()
        _ => (255).to_byte()
      }
    } else {
      match channel {
        0 => (12).to_byte()
        1 => (6).to_byte()
        2 => (20).to_byte()
        _ => (255).to_byte()
      }
    }
  })
}

///|
/// 8×8 checker RGBA8 texture for the Standard ground (warm grey / dark blue).
fn ground_checker_pixels() -> Bytes {
  let size = 8
  Bytes::makei(size * size * 4, fn(i) {
    let x = i / 4 % size
    let y = i / (size * 4)
    let channel = i % 4
    let light = (x + y) % 2 == 0
    match channel {
      0 => (if light { 210 } else { 55 }).to_byte()
      1 => (if light { 205 } else { 65 }).to_byte()
      2 => (if light { 195 } else { 95 }).to_byte()
      _ => (255).to_byte()
    }
  })
}

///|
fn make_texture(
  engine : @core.EngineContext,
  pixels : Bytes,
  size : Int32,
  srgb : Bool,
) -> @texture.Texture2D {
  try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(pixels),
    size,
    size,
    options=@texture.PixelsTexture2DOptions::new(
      min_filter=@gpu.FilterMode::Linear,
      mag_filter=@gpu.FilterMode::Linear,
      srgb~,
    ),
  )
}

///|
fn pbr_sphere(
  engine : @core.EngineContext,
  name : String,
  x : Double,
  y : Double,
  z : Double,
  props : @material.PbrMaterialProps,
) -> @core.Mesh {
  let mesh = @core.create_sphere(
    engine,
    options=@mesh.SphereOptions::new(diameter=1.8, segments=32),
  )
  mesh.set_name(name)
  mesh.position().set(x, y, z)
  mesh.set_material(@material.Material::Pbr(props))
  mesh
}

///|
fn pbr_material_for(
  color : @math.Color3,
  roughness : Double,
  metallic : Double,
) -> @material.PbrMaterialProps {
  let props = @material.create_pbr_material()
  props.base_color_factor = Some(@math.Color4::{
    r: color.r,
    g: color.g,
    b: color.b,
    a: 1.0,
  })
  props.metallic_factor = metallic
  props.roughness_factor = roughness
  props
}

///|
fn start_scene(engine : @core.EngineContext, canvas : @js.JsValue) -> Unit {
  let scene = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.15, 11.5, {
    x: 0.0,
    y: 1.75,
    z: 0.0,
  })
  let _ = @core.set_camera_limits(
    camera,
    @core.ArcRotateCameraLimits::new(
      lower_beta_limit=0.25,
      upper_beta_limit=1.48,
      lower_radius_limit=5.0,
      upper_radius_limit=20.0,
    ),
  )
  let hemi = @core.create_hemispheric_light(intensity=0.45)
  hemi.set_ground_color({ r: 0.18, g: 0.2, b: 0.26, })
  let dir = @core.create_directional_light(
    { x: -0.7, y: -1.0, z: -0.55, },
    intensity=1.6,
  )
  dir.set_diffuse({ r: 1.0, g: 0.96, b: 0.9, })
  let point = @core.create_point_light(
    { x: 5.5, y: 4.5, z: -4.0, },
    intensity=2.2,
  )
  point.set_range(18.0)
  point.set_diffuse({ r: 1.0, g: 0.75, b: 0.45, })
  let spot = @core.create_spot_light(
    { x: 4.5, y: 6.0, z: 4.5, },
    { x: -0.55, y: -0.75, z: -0.45, },
    1.0,
    8.0,
    intensity=2.2,
  )
  spot.set_range(20.0)
  spot.set_diffuse({ r: 0.55, g: 0.8, b: 1.0, })

  let base_tex = make_texture(engine, base_color_pixels(), 32, true)
  let orm_tex = make_texture(engine, orm_pixels(), 16, false)
  let normal_tex = make_texture(engine, normal_pixels(), 32, false)
  let emissive_tex = make_texture(engine, emissive_pixels(), 32, false)

  // Material matrix: two rows of three. Top row metals, bottom row
  // dielectrics plus the composite sphere in the centre.
  let blue : @math.Color3 = { r: 0.25, g: 0.45, b: 0.9, }
  let gold : @math.Color3 = { r: 0.95, g: 0.72, b: 0.28, }
  let mix_color : @math.Color3 = { r: 0.72, g: 0.42, b: 0.72, }
  let smooth_metal_props = pbr_material_for(gold, 0.1, 1.0)
  let rough_metal_props = pbr_material_for(gold, 0.78, 1.0)
  let mix_props = pbr_material_for(mix_color, 0.45, 0.5)
  let smooth_dielectric_props = pbr_material_for(blue, 0.06, 0.0)
  let rough_dielectric_props = pbr_material_for(blue, 0.85, 0.0)

  let composite_props = @material.create_pbr_material()
  composite_props.base_color_texture = Some(base_tex)
  composite_props.orm_texture = Some(orm_tex)
  composite_props.normal_texture = Some(normal_tex)
  composite_props.normal_texture_scale = 2.0
  composite_props.emissive_texture = Some(emissive_tex)
  composite_props.metallic_factor = 0.9
  composite_props.roughness_factor = 0.65
  @material.set_pbr_emissive(composite_props, { r: 1.0, g: 0.85, b: 0.7, })

  let spacing = 3.0
  let lower_y = 0.95
  let upper_y = 2.75
  let smooth_metal = pbr_sphere(
    engine,
    "smooth-metal",
    0.0,
    upper_y,
    -spacing,
    smooth_metal_props,
  )
  let intermediate = pbr_sphere(
    engine, "intermediate", 0.0, upper_y, 0.0, mix_props,
  )
  let rough_metal = pbr_sphere(
    engine, "rough-metal", 0.0, upper_y, spacing, rough_metal_props,
  )
  let smooth_dielectric = pbr_sphere(
    engine,
    "smooth-dielectric",
    0.0,
    lower_y,
    -spacing,
    smooth_dielectric_props,
  )
  let composite = pbr_sphere(
    engine, "composite", 0.0, lower_y, 0.0, composite_props,
  )
  let rough_dielectric = pbr_sphere(
    engine, "rough-dielectric", 0.0, lower_y, spacing, rough_dielectric_props,
  )

  let ground = @core.create_ground(
    engine,
    options=@mesh.GroundOptions::new(
      width=16.0,
      height=16.0,
      subdivisions=8,
      uv_scale=(4.0, 4.0),
    ),
  )
  let ground_mat = @material.create_standard_material()
  ground_mat.diffuse_color = { r: 0.62, g: 0.62, b: 0.66, }
  ground_mat.specular_color = { r: 0.12, g: 0.12, b: 0.14, }
  ground_mat.specular_power = 96.0
  ground_mat.diffuse_texture = Some(
    make_texture(engine, ground_checker_pixels(), 8, false),
  )
  ground.set_material(@material.Material::Standard(ground_mat))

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
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(smooth_metal))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(intermediate))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(rough_metal))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(smooth_dielectric))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(composite))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(rough_dielectric))
    @core.add_to_scene(scene, @core.SceneEntity::Mesh(ground))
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
  let smooth_pos = (0.0, upper_y, -spacing)
  let rough_pos = (0.0, upper_y, spacing)
  let composite_pos = (0.0, lower_y, 0.0)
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
        let (cx, cy) = project_point(
          camera,
          width,
          height,
          composite_pos.0,
          composite_pos.1,
          composite_pos.2,
        )
        let smooth = pixel_at(shot.data, width, height, sx, sy)
        let rough = pixel_at(shot.data, width, height, rx, ry)
        let composite_px = pixel_at(shot.data, width, height, cx, cy)
        let corner = pixel_at(shot.data, width, height, 0, 0)
        set_text(PIXEL_ID, composite_px)
        set_text(CORNER_ID, corner)
        set_text(SMOOTH_ID, smooth)
        set_text(ROUGH_ID, rough)
        set_text(COMPOSITE_ID, composite_px)
        set_text(HASH_ID, fnv1a_hex(shot.data))
        set_text(STATUS_ID, "MOONBABY_DEMO03_OK")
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
