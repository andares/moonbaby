// demo/05-gltf-viewer — S6 glTF/GLB static viewer + thin instances showcase.
//
// Modes:
// - default: Khronos CC0 BoomBox.glb (PBR + normal + ORM + emissive) with a
//   local HDR environment and orbit controls.
// - `?mode=instancing`: synthetic EXT_mesh_gpu_instancing grid plus manual PBR
//   (indirect fixed-pool draw count) and Standard (direct) thin-instanced
//   cubes with RGBA instance colors and live edit/remove/count controls.
//
// Page HUD and the screenshot probe live in the shared `demo/support` package.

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
/// Registers the scene, loads the local HDR environment and starts orbit
/// controls, the HUD capture loop and the engine.
fn start_with_env(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  scene : @core.SceneContext,
  camera : @core.ArcRotateCamera,
  hud : @demo.Hud,
  ok_text : String,
  on_shot~ : (@demo.Shot) -> Unit,
) -> Unit {
  let _ = @core.on_engine_gpu_error(engine, fn(err) {
    hud.fail("gpu: " + err.to_string())
  })
  @core.set_environment_blur(scene, 0.0)
  @web.load_hdr_environment(
    scene,
    "/assets/environment/studio_small_09_1k.hdr",
    options=@web.HdrLoadOptions::new(
      face_size=64,
      use_cubemap_skybox=true,
      skip_ground=true,
    ),
    on_done=fn(_env) {
      @core.register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
        hud.fail(@core.decode_error(e))
      })
      let _ = @web.attach_control(camera, canvas, scene~)
      hud.attach_capture(engine, scene, ok_text, on_shot~)
      @web.start_engine(engine)
    },
    on_error=fn(e) { hud.fail(@core.decode_error(e)) },
  )
}

///|
fn start_default(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
  @demo.show_controls_for("default")
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("/assets/gltf/boombox.glb"),
    on_done=fn(container) {
      let meshes = @core.get_container_meshes(container)
      let (vertices, indices, textures) = mesh_stats(meshes)
      hud.set(
        "info",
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
      hud.set("instances", "1")
      let scene = @core.create_scene_context(engine.surfaces[0])
      scene.set_clear_color(@gpu.Color::new(0.09, 0.11, 0.16, a=1.0))
      try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
      let camera = @core.create_default_camera(scene)
      let light = @core.create_hemispheric_light(
        direction={ x: 0.0, y: 1.0, z: 0.0, },
        intensity=0.6,
      )
      try! @core.add_to_scene(scene, light.as_entity())
      start_with_env(engine, canvas, scene, camera, hud, "MOONBABY_DEMO05_OK", on_shot=fn(
        shot,
      ) {
        hud.set("pixel", shot.projected(camera, 0.0, 0.0, 0.0))
        hud.set("corner", shot.pixel(0, 0))
        hud.set("hash", shot.hash())
      })
    },
    on_error=fn(err) { hud.fail(@core.decode_error(err)) },
  )
}

///|
#export_name("run_demo")
pub fn run_demo() -> Unit {
  let hud = @demo.hud("demo05")
  hud.set("status", "MOONBABY_DEMO05_PENDING")
  match @web.get_canvas_by_id("gpu") {
    None => hud.fail("canvas #gpu not found")
    Some(canvas) => {
      let mode = @demo.query_param("mode")
      @web.create_engine(
        canvas,
        on_done=fn(engine) {
          if mode == "instancing" {
            start_instancing(engine, canvas, hud)
          } else if mode == "fixture" {
            start_fixture_mode(engine, canvas, hud, @demo.query_param("name"))
          } else {
            start_default(engine, canvas, hud)
          }
        },
        on_error=fn(err) { hud.fail(@core.decode_error(err)) },
      )
    }
  }
}
