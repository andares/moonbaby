// demo/04-environment — S5 environment / IBL / texture-variant showcase.
//
// Modes (`?mode=`; default `hdr`):
// - `hdr`: CC0 HDR IBL (smooth/rough metal + dielectric), HDR cubemap skybox,
//   rotation/blur sliders.
// - `lighting`: fixed skybox with lighting-only rotation slider.
// - `env`: RGBD `.env` + solid skybox + `.env` image-processing defaults.
// - `standard`: six-face LDR cube skybox + Standard cube reflection toggle.
// - `ktx`: KTX1 fallback + self-hosted KTX2 decoder paths.
//
// Page HUD and the screenshot probe live in the shared demo support package
// (`@demo`): normal visits sample once at startup and once after input settles,
// `?probe=1` captures every frame for `tools/check_demo.sh`.

///|
fn scene_base(
  engine : @core.EngineContext,
  hud : @demo.Hud,
  target_y : Double,
  radius : Double,
) -> (@core.SceneContext, @core.ArcRotateCamera) {
  let scene = @core.create_scene_context(engine.surfaces[0])
  scene.set_clear_color(@gpu.Color::new(0.11, 0.13, 0.19, a=1.0))
  let camera = @core.create_arc_rotate_camera(0.65, 1.25, radius, {
    x: 0.0,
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
  scene.set_camera(Some(camera))
  let _ = @core.on_engine_gpu_error(engine, fn(err) {
    hud.fail("gpu: " + err.to_string())
  })
  (scene, camera)
}

///|
fn pbr_sphere(
  engine : @core.EngineContext,
  name : String,
  pos : (Double, Double, Double),
  color : @math.Color3,
  roughness : Double,
  metallic : Double,
  direct_intensity~ : Double = 1.0,
) -> @core.Mesh {
  let mesh = @core.create_sphere(
    engine,
    options=@mesh.SphereOptions::new(diameter=2.0, segments=32),
  )
  mesh.set_name(name)
  mesh.position().set(pos.0, pos.1, pos.2)
  let props = @material.PbrMaterialProps::new(
    base_color_factor=@math.Color4::{
      r: color.r,
      g: color.g,
      b: color.b,
      a: 1.0,
    },
    metallic_factor=metallic,
    roughness_factor=roughness,
    environment_intensity=1.0,
    direct_intensity~,
  )
  mesh.set_material(@material.Material::Pbr(props))
  mesh
}

///|
fn std_sphere(
  engine : @core.EngineContext,
  name : String,
  pos : (Double, Double, Double),
  props : @material.StandardMaterialProps,
  diameter~ : Double = 2.0,
) -> @core.Mesh {
  let mesh = @core.create_sphere(
    engine,
    options=@mesh.SphereOptions::new(diameter~, segments=32),
  )
  mesh.set_name(name)
  mesh.position().set(pos.0, pos.1, pos.2)
  mesh.set_material(@material.Material::Standard(props))
  mesh
}

///|
fn sky_hash(shot : @demo.Shot) -> String {
  shot.prefix_hash(shot.width * (shot.height * 15 / 100) * 4)
}

///|
/// Writes the common HUD frame fields: sampled pixels, sky strip hash and the
/// whole-frame checksum.
fn sample_fields(
  hud : @demo.Hud,
  shot : @demo.Shot,
  camera : @core.ArcRotateCamera,
  pixel_pos : (Double, Double, Double),
  smooth_pos : (Double, Double, Double),
  rough_pos : (Double, Double, Double),
  composite_pos : (Double, Double, Double),
) -> Unit {
  hud.set(
    "pixel",
    shot.projected(camera, pixel_pos.0, pixel_pos.1, pixel_pos.2),
  )
  hud.set("corner", shot.pixel(0, 0))
  hud.set(
    "smooth",
    shot.projected(camera, smooth_pos.0, smooth_pos.1, smooth_pos.2),
  )
  hud.set(
    "rough",
    shot.projected(camera, rough_pos.0, rough_pos.1, rough_pos.2),
  )
  hud.set(
    "composite",
    shot.projected(camera, composite_pos.0, composite_pos.1, composite_pos.2),
  )
  hud.set("sky", sky_hash(shot))
  hud.set("hash", shot.hash())
}

///|
/// Registers the scene, wires orbit controls and starts the engine with the
/// HUD capture loop.
fn start_scene(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  scene : @core.SceneContext,
  camera : @core.ArcRotateCamera,
  hud : @demo.Hud,
  ok_text : String,
  on_shot~ : (@demo.Shot) -> Unit,
) -> Unit {
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
    hud.fail(@core.decode_error(e))
  })
  let _ = @web.attach_control(camera, canvas, scene~)
  hud.attach_capture(engine, scene, ok_text, on_shot~)
  @web.start_engine(engine)
}

///|
fn start_demo_by_mode(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
  let raw = @demo.query_param("mode")
  let mode = if raw == "" { "hdr" } else { raw }
  hud.set("mode", mode)
  @demo.show_controls_for(mode)
  match mode {
    "env" => start_env_mode(engine, canvas, hud)
    "standard" => start_standard_mode(engine, canvas, hud)
    "ktx" => start_ktx_mode(engine, canvas, hud)
    "lighting" => start_hdr_like(engine, canvas, hud, true)
    _ => start_hdr_like(engine, canvas, hud, false)
  }
}

///|
#export_name("run_demo")
pub fn run_demo() -> Unit {
  let hud = @demo.hud("demo04")
  match @web.get_canvas_by_id("gpu") {
    None => hud.fail("canvas #gpu not found")
    Some(canvas) =>
      @web.create_engine(
        canvas,
        options=@core.SurfaceOptions::new(max_device_pixel_ratio=2.0),
        on_done=fn(engine) { start_demo_by_mode(engine, canvas, hud) },
        on_error=fn(err) { hud.fail(@core.decode_error(err)) },
      )
  }
}
