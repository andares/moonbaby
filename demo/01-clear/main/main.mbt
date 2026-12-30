// demo/01-clear — moonbaby's first real rendering demo (S2).
//
// Pure MoonBit on top of `moonbaby/core` and `moonbaby/web`: a sphere and a box
// with StandardMaterial under a hemispheric + a directional light, 4x MSAA,
// reverse-Z depth and an ArcRotateCamera controlled by mouse drag / wheel.
// Page HUD and the screenshot probe live in the shared `demo/support` package.

///|
fn start_scene(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
  let scene = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.05, 6.5, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  scene.set_camera(Some(camera))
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
  for
    entity in [
      hemi.as_entity(),
      dir.as_entity(),
      sphere.as_entity(),
      box.as_entity(),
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
  hud.attach_capture(engine, scene, "MOONBABY_DEMO01_OK", on_shot=fn(shot) {
    hud.set("pixel", shot.pixel(shot.width / 2, shot.height / 2))
    hud.set("corner", shot.pixel(0, 0))
    hud.set("hash", shot.hash())
  })
  @web.start_engine(engine)
}

///|
#export_name("run_demo")
pub fn run_demo() -> Unit {
  let hud = @demo.hud("demo01")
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
