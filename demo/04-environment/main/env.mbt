// `env` mode: synthetic RGBD `.env` (24 faces + default BRDF LUT).

///|
fn start_env_mode(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
  let (scene, camera) = scene_base(engine, hud, 0.85, 12.0)
  let gold : @math.Color3 = { r: 0.92, g: 0.74, b: 0.3, }
  let blue : @math.Color3 = { r: 0.25, g: 0.5, b: 0.92, }
  // direct_intensity = 0 removes the punctual-light contribution: the image
  // must prove the RGBD/SH environment lighting.
  let spheres = [
    pbr_sphere(
      engine,
      "env-metal-a",
      (0.0, 1.65, -2.8),
      gold,
      0.15,
      1.0,
      direct_intensity=0.0,
    ),
    pbr_sphere(
      engine,
      "env-metal-b",
      (0.0, 1.65, 0.0),
      gold,
      0.7,
      1.0,
      direct_intensity=0.0,
    ),
    pbr_sphere(
      engine,
      "env-dielectric",
      (0.0, 1.65, 2.8),
      blue,
      0.2,
      0.0,
      direct_intensity=0.0,
    ),
  ]
  let dir = @core.create_directional_light(
    { x: -0.5, y: -1.0, z: -0.45, },
    intensity=0.8,
  )
  try! @core.add_to_scene(scene, dir.as_entity())
  for mesh in spheres {
    try! @core.add_to_scene(scene, mesh.as_entity())
  }
  @demo.bind_slider("demo04-exposure", fn(v) {
    let upd = @core.ImageProcessingUpdate::new(exposure=v)
    @core.set_scene_image_processing(scene, upd, on_done=fn() { () }, on_error=fn(
      e,
    ) {
      hud.fail(@core.decode_error(e))
    })
  })
  @web.load_environment(
    scene,
    "/assets/environment/synthetic.env",
    options=@web.EnvironmentLoadOptions::new(skip_ground=true),
    on_done=fn(_) {
      let ip = scene.image_processing
      let defaults_ok = ip.tone_mapping_enabled &&
        (ip.exposure - 0.8).abs() < 1.0e-6 &&
        (ip.contrast - 1.2).abs() < 1.0e-6
      if !defaults_ok {
        hud.fail("unexpected .env image processing defaults")
        return
      }
      hud.set("info", "tm=1,exp=0.8,con=1.2,sky=solid")
      start_scene(
        engine,
        canvas,
        scene,
        camera,
        hud,
        "MOONBABY_DEMO04_ENV_OK",
        on_shot=fn(shot) {
          sample_fields(
            hud,
            shot,
            camera,
            (0.0, 1.65, 0.0),
            (0.0, 1.65, -2.8),
            (0.0, 1.65, 0.0),
            (0.0, 1.65, 2.8),
          )
        },
      )
    },
    on_error=fn(e) { hud.fail(@core.decode_error(e)) },
  )
}
