// `standard` mode: six-face LDR cube skybox + Standard cube reflection.

///|
fn start_standard_mode(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
  let (scene, camera) = scene_base(engine, hud, 1.05, 11.5)
  let cube_base = "/assets/environment/cube/sky"
  @web.load_cube_texture(
    engine,
    cube_base,
    ext=".png",
    on_done=fn(cube_first) {
      // Set the reflection cube before building the material so the Standard
      // feature bits include cube reflection on the first build.
      let refl_props = @material.create_standard_material()
      // Modest diffuse/specular so the cube reflection chromaticity dominates
      // and neither sphere centre saturates to pure white.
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
      let refl = std_sphere(engine, "cube-refl", (0.0, 2.2, -1.9), refl_props)
      let plain = std_sphere(engine, "plain-std", (0.0, 2.2, 1.9), plain_props)
      let hemi = @core.create_hemispheric_light(intensity=0.3)
      hemi.set_ground_color({ r: 0.2, g: 0.2, b: 0.25, })
      let dir = @core.create_directional_light(
        { x: -0.3, y: -0.6, z: -1.0, },
        intensity=0.45,
      )
      try! @core.add_to_scene(scene, hemi.as_entity())
      try! @core.add_to_scene(scene, dir.as_entity())
      try! @core.add_to_scene(scene, refl.as_entity())
      try! @core.add_to_scene(scene, plain.as_entity())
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
              hud.set(
                "info",
                "shared_cache=" +
                (if shared { "1" } else { "0" }) +
                ",sky=std_cube",
              )
              let has_refl : Ref[Bool] = { val: true, }
              @demo.bind_click("demo04-toggle-reflection", fn() {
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
                  e => hud.fail(@core.decode_error(e))
                }
              })
              start_scene(
                engine,
                canvas,
                scene,
                camera,
                hud,
                "MOONBABY_DEMO04_STD_OK",
                on_shot=fn(shot) {
                  sample_fields(
                    hud,
                    shot,
                    camera,
                    (0.0, 2.2, -1.9),
                    (0.0, 2.2, -1.9),
                    (0.0, 2.2, 1.9),
                    (0.0, 2.2, 1.9),
                  )
                },
              )
            },
            on_error=fn(e) { hud.fail(@core.decode_error(e)) },
          )
        },
        on_error=fn(e) { hud.fail(@core.decode_error(e)) },
      )
    },
    on_error=fn(e) { hud.fail(@core.decode_error(e)) },
  )
}
