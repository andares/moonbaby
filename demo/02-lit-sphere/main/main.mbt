// demo/02-lit-sphere — S3 demo: textured Standard sphere + ground, specular
// highlight, hemisphere/directional/point/spot lights and an orbit camera with
// panning, touch pinch and limits. The sphere also exercises S4's Standard
// per-texture UV-transform bind-group order on real WebGPU. Page HUD and the
// screenshot probe live in the shared `demo/support` package.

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
fn checker_texture(
  engine : @core.EngineContext,
  pixels : Bytes,
) -> @texture.Texture2D {
  try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(pixels),
    8,
    8,
    options=@texture.PixelsTexture2DOptions::new(
      min_filter=@gpu.FilterMode::Linear,
      mag_filter=@gpu.FilterMode::Linear,
    ),
  )
}

///|
fn start_scene(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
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
  scene.set_camera(Some(camera))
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
  sphere_mat.diffuse_texture = Some(checker_texture(engine, checker_pixels()))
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
  ground_mat.diffuse_texture = Some(
    checker_texture(engine, ground_checker_pixels()),
  )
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
  for
    entity in [
      hemi.as_entity(),
      dir.as_entity(),
      point.as_entity(),
      spot.as_entity(),
      sphere.as_entity(),
      ground.as_entity(),
      torus.as_entity(),
    ] {
    try! @core.add_to_scene(scene, entity)
  }
  let _ = @core.on_engine_gpu_error(engine, fn(err) {
    hud.fail("gpu: " + err.to_string())
  })
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    hud.fail(@core.decode_error(err))
  })
  let _ = @web.attach_control(camera, canvas, scene~)
  hud.attach_capture(engine, scene, "MOONBABY_DEMO02_OK", on_shot=fn(shot) {
    hud.set("pixel", shot.pixel(shot.width / 2, shot.height / 2))
    hud.set("corner", shot.pixel(0, 0))
    hud.set("hash", shot.hash())
  })
  @web.start_engine(engine)
}

///|
#export_name("run_demo")
pub fn run_demo() -> Unit {
  let hud = @demo.hud("demo02")
  match @web.get_canvas_by_id("gpu") {
    None => hud.fail("canvas #gpu not found")
    Some(canvas) =>
      @web.create_engine(
        canvas,
        options=@core.SurfaceOptions::new(max_device_pixel_ratio=2.0),
        on_done=fn(engine) { start_scene(engine, canvas, hud) },
        on_error=fn(err) { hud.fail(@core.decode_error(err)) },
      )
  }
}
