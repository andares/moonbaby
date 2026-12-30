// demo/05-gltf-viewer — S6 glTF/GLB static viewer + thin instances showcase.
//
// Modes:
// - default: Khronos CC0 BoomBox.glb (PBR + normal + ORM + emissive) with
//   local HDR environment, default camera framing and orbit controls.
// - `?mode=instancing`: synthetic EXT_mesh_gpu_instancing grid plus manual
//   PBR (indirect fixed-pool draw count) and Standard (direct) thin-instanced
//   cubes with RGBA instance colors and live edit/remove/count controls.

///|
extern "js" fn set_text(id : String, text : String) -> Unit =
  #|(id, t) => { const el = document.getElementById(id); if (el) el.textContent = t; }

///|
extern "js" fn log_console_error(text : String) -> Unit =
  #|(t) => { console.error(t); }

///|
extern "js" fn set_text_once_fail(reason : String) -> Unit =
  #|(r) => {
  #|  const el = document.getElementById('demo05-status');
  #|  if (!el) return;
  #|  if (el.textContent && el.textContent.startsWith('MOONBABY_DEMO05_FAIL')) return;
  #|  el.textContent = 'MOONBABY_DEMO05_FAIL ' + r;
  #|}

///|
extern "js" fn query_param(key : String) -> String = "(k) => new URLSearchParams(globalThis.location.search).get(k) || ''"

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
extern "js" fn bind_click(id : String, cb : () -> Unit) -> Unit =
  #|(id, cb) => {
  #|  const el = document.getElementById(id);
  #|  if (el) el.addEventListener('click', () => cb());
  #|}

///|
const CAPTURE_SETTLE_FRAMES : Int32 = 10

///|
const STATUS_ID : String = "demo05-status"

///|
const PIXEL_ID : String = "demo05-pixel"

///|
const CORNER_ID : String = "demo05-corner"

///|
const HASH_ID : String = "demo05-hash"

///|
fn fail(reason : String) -> Unit {
  log_console_error("MOONBABY_DEMO05_ERROR: " + reason)
  set_text_once_fail(reason)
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
fn mesh_stats(meshes : Array[@core.Mesh]) -> (Int32, Int32, Int32) {
  let mut vertices = 0
  let mut indices = 0
  let mut textures = 0
  for mesh in meshes {
    vertices += mesh.gpu.vertex_count
    indices += mesh.gpu.index_count
    match mesh.material {
      Some(@material.Material::Pbr(props)) => {
        if props.base_color_texture is Some(_) {
          textures += 1
        }
        if props.orm_texture is Some(_) {
          textures += 1
        }
        if props.normal_texture is Some(_) {
          textures += 1
        }
        if props.emissive_texture is Some(_) {
          textures += 1
        }
      }
      _ => ()
    }
  }
  (vertices, indices, textures)
}

///|
fn attach_capture(
  engine : @core.EngineContext,
  scene : @core.SceneContext,
  camera : @core.ArcRotateCamera,
  ok_text : String,
  sample_pos : (Double, Double, Double),
  on_after_text : (Bytes, Int32, Int32) -> Unit,
) -> Unit {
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
        let (px, py) = project_point(
          camera,
          shot.width,
          shot.height,
          sample_pos.0,
          sample_pos.1,
          sample_pos.2,
        )
        set_text(PIXEL_ID, pixel_at(shot.data, shot.width, shot.height, px, py))
        set_text(CORNER_ID, pixel_at(shot.data, shot.width, shot.height, 0, 0))
        set_text(HASH_ID, fnv1a_hex(shot.data))
        on_after_text(shot.data, shot.width, shot.height)
        set_text(STATUS_ID, ok_text)
        capture_seq.val = capture_seq.val + 1
        set_text("demo05-seq", capture_seq.val.to_string())
      },
      on_error=fn(err) {
        capture_pending.val = false
        fail(@core.decode_error(err))
      },
    )
  })
}

///|
fn add_environment_and_start(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  scene : @core.SceneContext,
  camera : @core.ArcRotateCamera,
  ok_text : String,
  sample_pos : (Double, Double, Double),
  on_after_text : (Bytes, Int32, Int32) -> Unit,
) -> Unit {
  let _ = @core.on_engine_gpu_error(engine, fn(err) {
    fail("gpu: " + err.to_string())
  })
  @core.set_environment_blur(scene, 0.0)
  let opts = @web.HdrLoadOptions::new(
    face_size=64,
    use_cubemap_skybox=true,
    skip_ground=true,
  )
  @web.load_hdr_environment(
    scene,
    "/assets/environment/studio_small_09_1k.hdr",
    options=opts,
    on_done=fn(_env) {
      @core.register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
        fail(@core.decode_error(e))
      })
      let _ = @web.attach_control(camera, canvas, scene~)
      attach_capture(engine, scene, camera, ok_text, sample_pos, on_after_text)
      @web.start_engine(engine)
    },
    on_error=fn(e) { fail(@core.decode_error(e)) },
  )
}

///|
fn start_default(engine : @core.EngineContext, canvas : @js.JsValue) -> Unit {
  apply_control_visibility("default")
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("/assets/gltf/boombox.glb"),
    on_done=fn(container) {
      let meshes = @core.get_container_meshes(container)
      let (vertices, indices, textures) = mesh_stats(meshes)
      set_text(
        "demo05-info",
        "meshes=" +
        meshes.length().to_string() +
        ",vertices=" +
        vertices.to_string() +
        ",indices=" +
        indices.to_string() +
        ",textures=" +
        textures.to_string() +
        ",source=boombox.glb",
      )
      set_text("demo05-instances", "1")
      let scene = @core.create_scene_context(engine.surfaces[0])
      scene.set_clear_color(@gpu.Color::new(0.09, 0.11, 0.16, a=1.0))
      try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
      let camera = @core.create_default_camera(scene)
      let _ = @core.add_to_scene(scene, @core.SceneEntity::Camera(camera)) catch {
        _ => ()
      }
      let light = @core.create_hemispheric_light(
        direction={ x: 0.0, y: 1.0, z: 0.0, },
        intensity=0.6,
      )
      try! @core.add_to_scene(
        scene,
        @core.SceneEntity::Light(@core.Light::Hemispheric(light)),
      )
      add_environment_and_start(
        engine,
        canvas,
        scene,
        camera,
        "MOONBABY_DEMO05_OK",
        (0.0, 0.0, 0.0),
        fn(_data, _w, _h) { () },
      )
    },
    on_error=fn(err) { fail(@core.decode_error(err)) },
  )
}

///|
fn make_instances(count : Int32, rotate : Bool) -> FixedArray[Double] {
  let out = FixedArray::make(count * 16, 0.0)
  for i in 0..<count {
    let angle = if rotate { (i.to_double() + 0.5) * 0.9 } else { 0.0 }
    let c = @cmath.cos(angle)
    let s = @cmath.sin(angle)
    let tx = (i.to_double() - 1.5) * 0.55
    let ty = if i % 2 == 0 { 0.25 } else { -0.15 }
    let base = i * 16
    out[base + 0] = 0.42 * c
    out[base + 2] = 0.42 * s
    out[base + 5] = 0.42
    out[base + 8] = -0.42 * s
    out[base + 10] = 0.42 * c
    out[base + 12] = tx
    out[base + 13] = ty
    out[base + 14] = 0.0
    out[base + 15] = 1.0
  }
  out
}

///|
fn colorize(count : Int32, shift : Double) -> FixedArray[Double] {
  let out = FixedArray::make(count * 4, 1.0)
  for i in 0..<count {
    let f = i.to_double() /
      (if count > 1 { (count - 1).to_double() } else { 1.0 })
    out[i * 4 + 0] = 0.25 + 0.7 * f
    out[i * 4 + 1] = 0.3 +
      0.5 * @cmath.cos(f * 3.14159 + shift) * @cmath.cos(f * 3.14159 + shift)
    out[i * 4 + 2] = 0.85 - 0.6 * f
    out[i * 4 + 3] = 1.0
  }
  out
}

///|
fn start_instancing(engine : @core.EngineContext, canvas : @js.JsValue) -> Unit {
  apply_control_visibility("instancing")
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("/assets/gltf/instancing.glb"),
    on_done=fn(container) {
      let scene = @core.create_scene_context(engine.surfaces[0])
      scene.set_clear_color(@gpu.Color::new(0.09, 0.11, 0.16, a=1.0))
      try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
      let gltf_count = 9

      let pbr_cube = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=0.55),
      )
      pbr_cube.set_name("manual-pbr-cube")
      pbr_cube.position().set(-2.4, 1.35, 0.0)
      let pbr_props = @material.create_pbr_material()
      pbr_props.base_color_factor = Some(@math.Color4::{
        r: 1.0,
        g: 1.0,
        b: 1.0,
        a: 1.0,
      })
      pbr_props.metallic_factor = 0.65
      pbr_props.roughness_factor = 0.3
      pbr_props.environment_intensity = 1.0
      pbr_cube.set_material(@material.Material::Pbr(pbr_props))

      let std_cube = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=0.55),
      )
      std_cube.set_name("manual-std-cube")
      std_cube.position().set(2.4, 1.35, 0.0)
      let std_props = @material.create_standard_material()
      std_props.diffuse_color = @math.Color3::{ r: 1.0, g: 1.0, b: 1.0, }
      std_props.specular_color = @math.Color3::{ r: 0.8, g: 0.8, b: 0.8, }
      std_cube.set_material(@material.Material::Standard(std_props))

      let count = 4
      @core.set_thin_instances(pbr_cube, make_instances(count, false), count)
      @core.set_thin_instance_colors(pbr_cube, colorize(count, 0.0))
      let _ = @core.enable_thin_instance_world_bounds(pbr_cube) catch {
        _ => ()
      }
      let _ = @core.enable_thin_instance_dynamic_draw_count(pbr_cube) catch {
        _ => ()
      }
      @core.set_thin_instances(std_cube, make_instances(count, false), count)
      @core.set_thin_instance_colors(std_cube, colorize(count, 1.4))
      let _ = @core.enable_thin_instance_world_bounds(std_cube) catch {
        _ => ()
      }
      try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(pbr_cube))
      try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(std_cube))
      let camera = @core.create_default_camera(scene)
      let _ = @core.add_to_scene(scene, @core.SceneEntity::Camera(camera)) catch {
        _ => ()
      }
      let light = @core.create_hemispheric_light(
        direction={ x: 0.0, y: 1.0, z: 0.0, },
        intensity=0.6,
      )
      try! @core.add_to_scene(
        scene,
        @core.SceneEntity::Light(@core.Light::Hemispheric(light)),
      )

      let pbr_zero = Ref::{ val: false, }
      let removed = Ref::{ val: false, }
      let edited = Ref::{ val: false, }
      let active_count = Ref::{ val: count, }
      let update_info = fn() {
        let n = if pbr_zero.val { 0 } else { active_count.val }
        set_text(
          "demo05-instances",
          "gltf=" +
          gltf_count.to_string() +
          ",pbr=" +
          n.to_string() +
          ",std=" +
          n.to_string() +
          ",pbr_mode=" +
          (if pbr_zero.val { "zero" } else { "indirect" }) +
          ",std_mode=direct" +
          (if removed.val { ",removed" } else { "" }) +
          (if edited.val { ",edited" } else { "" }),
        )
      }
      update_info()
      bind_click("demo05-edit", fn() {
        let mat = @math.create_identity_mat4()
        mat[0] = 0.75
        mat[5] = 0.75
        mat[10] = 0.75
        mat[12] = -0.25
        mat[13] = 0.35
        @core.set_thin_instance_matrix(pbr_cube, 0, mat)
        @core.set_thin_instance_matrix(std_cube, 0, mat)
        @core.set_thin_instance_color(std_cube, 0, 1.0, 0.25, 0.1, 1.0)
        @core.set_thin_instance_color(pbr_cube, 0, 1.0, 0.25, 0.1, 1.0)
        edited.val = true
        update_info()
      })
      bind_click("demo05-remove", fn() {
        if removed.val {
          let m = make_instances(1, false)
          let base = 0
          let restored = @math.create_identity_mat4()
          for i in 0..<16 {
            restored[i] = m[base + i]
          }
          let _ = @core.add_thin_instance(std_cube, restored)
          let _ = @core.add_thin_instance(pbr_cube, restored)
          active_count.val = active_count.val + 1
          removed.val = false
        } else {
          @core.remove_thin_instance(std_cube, 0)
          @core.remove_thin_instance(pbr_cube, 0)
          active_count.val = active_count.val - 1
          removed.val = true
        }
        update_info()
      })
      bind_click("demo05-count", fn() {
        let restore = pbr_zero.val
        if restore {
          let _ = @core.set_thin_instance_draw_count(pbr_cube, active_count.val) catch {
            _ => ()
          }
          @core.set_thin_instance_count(std_cube, active_count.val)
        } else {
          let _ = @core.set_thin_instance_draw_count(pbr_cube, 0) catch {
            _ => ()
          }
          @core.set_thin_instance_count(std_cube, 0)
        }
        pbr_zero.val = !restore
        update_info()
      })

      let _ = @core.on_engine_gpu_error(engine, fn(err) {
        fail("gpu: " + err.to_string())
      })
      @core.set_environment_blur(scene, 0.0)
      let opts = @web.HdrLoadOptions::new(
        face_size=64,
        use_cubemap_skybox=true,
        skip_ground=true,
      )
      @web.load_hdr_environment(
        scene,
        "/assets/environment/studio_small_09_1k.hdr",
        options=opts,
        on_done=fn(_env) {
          @core.register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
            fail(@core.decode_error(e))
          })
          let _ = @web.attach_control(camera, canvas, scene~)
          attach_capture(
            engine,
            scene,
            camera,
            "MOONBABY_DEMO05_INSTANCING_OK",
            (0.0, 0.1, 0.0),
            fn(_data, _w, _h) { update_info() },
          )
          @web.start_engine(engine)
        },
        on_error=fn(e) { fail(@core.decode_error(e)) },
      )
    },
    on_error=fn(err) { fail(@core.decode_error(err)) },
  )
}

///|
#export_name("run_demo")
pub fn run_demo() -> Unit {
  set_text(STATUS_ID, "MOONBABY_DEMO05_PENDING")
  match @web.get_canvas_by_id("gpu") {
    None => fail("canvas #gpu not found")
    Some(canvas) => {
      let mode = query_param("mode")
      @web.create_engine(
        canvas,
        on_done=fn(engine) {
          if mode == "instancing" {
            start_instancing(engine, canvas)
          } else {
            start_default(engine, canvas)
          }
        },
        on_error=fn(err) { fail(@core.decode_error(err)) },
      )
    }
  }
}
