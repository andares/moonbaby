// `hdr` and `lighting` modes: HDR environment IBL + cubemap skybox.

///|
fn start_hdr_like(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
  lighting_only : Bool,
) -> Unit {
  let (scene, camera) = scene_base(engine, hud, 0.85, 12.0)
  let gold : @math.Color3 = { r: 0.95, g: 0.75, b: 0.32, }
  let blue : @math.Color3 = { r: 0.28, g: 0.52, b: 0.92, }
  let spheres = [
    pbr_sphere(engine, "smooth-metal", (0.0, 1.65, -2.8), gold, 0.06, 1.0),
    pbr_sphere(engine, "rough-metal", (0.0, 1.65, 0.0), gold, 0.86, 1.0),
    pbr_sphere(engine, "smooth-dielectric", (0.0, 1.65, 2.8), blue, 0.14, 0.0),
  ]
  for mesh in spheres {
    try! @core.add_to_scene(scene, mesh.as_entity())
  }
  // Install the skybox shader patch paths before the skybox is built: in
  // `lighting` mode the visible skybox keeps a fixed rotation, so the slider
  // rotates IBL lighting only.
  @core.set_environment_blur(scene, 0.0)
  if lighting_only {
    @core.set_environment_skybox_rotation(scene, 0.0)
  } else {
    @core.set_environment_rotation(scene, 0.0)
  }
  @demo.bind_slider("demo04-lighting-rotation", fn(v) {
    @core.set_environment_lighting_rotation(scene, v)
  })
  @demo.bind_slider("demo04-rotation", fn(v) {
    @core.set_environment_rotation(scene, v)
  })
  @demo.bind_slider("demo04-blur", fn(v) {
    @core.set_environment_blur(scene, v)
  })
  let ok_text = if lighting_only {
    "MOONBABY_DEMO04_LIGHTING_OK"
  } else {
    "MOONBABY_DEMO04_OK"
  }
  @web.load_hdr_environment(
    scene,
    "/assets/environment/studio_small_09_1k.hdr",
    options=@web.HdrLoadOptions::new(
      face_size=64,
      use_cubemap_skybox=true,
      skip_ground=true,
    ),
    on_done=fn(_env) {
      start_scene(engine, canvas, scene, camera, hud, ok_text, on_shot=fn(
        shot,
      ) {
        let (sx, sy) = @demo.project_point(
          camera,
          shot.width,
          shot.height,
          0.0,
          1.65,
          -2.8,
        )
        let (rx, ry) = @demo.project_point(
          camera,
          shot.width,
          shot.height,
          0.0,
          1.65,
          0.0,
        )
        if (sx - rx) * (sx - rx) + (sy - ry) * (sy - ry) < 3600 {
          hud.fail("sphere sample positions too close on screen")
          return
        }
        sample_fields(
          hud,
          shot,
          camera,
          (0.0, 1.65, 2.8),
          (0.0, 1.65, -2.8),
          (0.0, 1.65, 0.0),
          (0.0, 1.65, 2.8),
        )
        hud.set(
          "gpu",
          "sky_hash=" +
          sky_hash(shot) +
          ",smooth=" +
          shot.pixel(sx, sy) +
          ",rough=" +
          shot.pixel(rx, ry),
        )
      })
    },
    on_error=fn(e) { hud.fail(@core.decode_error(e)) },
  )
}
