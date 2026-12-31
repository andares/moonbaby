// demo/06-shadows — S7 non-CSM shadows, picking and lifecycle showcase.

///|
extern "js" fn js_bind_canvas_click(
  canvas : @js.JsValue,
  cb : (Double, Double) -> Unit,
) -> Unit =
  #|(c, cb) => {
  #|  if (!c || typeof c.addEventListener !== 'function') return;
  #|  c.addEventListener('click', (e) => {
  #|    const r = c.getBoundingClientRect();
  #|    // web.pick_async accepts CSS-space coordinates and performs the backing
  #|    // conversion itself; do not pre-scale here.
  #|    cb(e.clientX - r.left, e.clientY - r.top);
  #|  });
  #|}

///|
extern "js" fn js_canvas_css_center_x(canvas : @js.JsValue) -> Double =
  #|(c) => (c ? c.clientWidth * 0.5 : 0);

///|
extern "js" fn js_canvas_css_center_y(canvas : @js.JsValue) -> Double =
  #|(c) => (c ? c.clientHeight * 0.5 : 0);

///|
fn canvas_css_center(canvas : @js.JsValue) -> (Double, Double) {
  (js_canvas_css_center_x(canvas), js_canvas_css_center_y(canvas))
}

///|
fn std_material(
  color : @math.Color3,
  specular? : @math.Color3,
) -> @material.StandardMaterialProps {
  let props = @material.create_standard_material()
  props.diffuse_color = color
  props.specular_color = specular.unwrap_or({ r: 0.25, g: 0.25, b: 0.25, })
  props
}

///|
fn alpha_checker_texture(engine : @core.EngineContext) -> @texture.Texture2D {
  let data = @buffer.Buffer::Buffer(capacity=4 * 4 * 4)
  for y in 0..<4 {
    for x in 0..<4 {
      data.write_byte(b'\xff')
      data.write_byte(b'\xff')
      data.write_byte(b'\xff')
      data.write_byte(if (x + y) % 2 == 0 { b'\xff' } else { b'\x00' })
    }
  }
  try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(data.to_bytes()),
    4,
    4,
  )
}

///|
fn start_scene_capture(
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
  let _ = @web.attach_control(camera, canvas, scene~)
  hud.attach_capture(engine, scene, ok_text, on_shot~)
  @web.start_engine(engine)
}

///|
fn start_shadow_with_env(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  scene : @core.SceneContext,
  camera : @core.ArcRotateCamera,
  hud : @demo.Hud,
  ok_text : String,
  on_shot~ : (@demo.Shot) -> Unit,
) -> Unit {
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
      @core.register_scene_with_shadow_support(scene, on_done=fn() { () }, on_error=fn(
        e,
      ) {
        hud.fail(@core.decode_error(e))
      })
      start_scene_capture(engine, canvas, scene, camera, hud, ok_text, on_shot~)
    },
    on_error=fn(e) { hud.fail(@core.decode_error(e)) },
  )
}

///|
fn start_esm_or_pcf(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
  pcf : Bool,
) -> Unit {
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("/assets/gltf/boombox.glb"),
    on_done=fn(container) {
      let scene = @core.create_scene_context(engine.surfaces[0])
      scene.set_clear_color(@gpu.Color::new(0.08, 0.10, 0.14, a=1.0))
      try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
      let model_meshes = @core.get_container_meshes(container)
      for mesh in model_meshes {
        mesh.set_receive_shadows(true)
      }
      let ground = @core.create_ground(
        engine,
        options=@mesh.GroundOptions::new(
          width=10.0,
          height=10.0,
          subdivisions=4,
        ),
      )
      ground.set_name("shadow-ground")
      ground.position().set(0.0, -0.65, 0.0)
      ground.set_material(
        @material.Material::Standard(
          std_material({ r: 0.56, g: 0.58, b: 0.64, }),
        ),
      )
      ground.set_receive_shadows(true)
      try! @core.add_to_scene(scene, ground.as_entity())

      let cube = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=0.7),
      )
      cube.set_name("shadow-cube")
      cube.position().set(1.35, 0.0, 0.0)
      cube.set_material(
        @material.Material::Standard(
          std_material({ r: 0.95, g: 0.72, b: 0.22, }),
        ),
      )
      cube.set_receive_shadows(true)
      try! @core.add_to_scene(scene, cube.as_entity())

      let soft_props = @material.PbrMaterialProps::new(
        base_color_factor=@math.Color4::{ r: 1.0, g: 0.55, b: 0.2, a: 1.0, },
        alpha=0.55,
        alpha_blend=true,
        metallic_factor=0.0,
        roughness_factor=0.75,
      )
      @core.set_pbr_soft_transparent_shadow(soft_props)
      let soft = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=0.85),
      )
      soft.set_name("soft-caster")
      soft.position().set(-1.45, 0.15, 0.0)
      soft.set_material(@material.Material::Pbr(soft_props))
      try! @core.add_to_scene(scene, soft.as_entity())

      let override_vis = @material.create_standard_material()
      override_vis.diffuse_color = @math.Color3::{ r: 0.2, g: 0.45, b: 0.95, }
      override_vis.specular_color = @math.Color3::{ r: 0.2, g: 0.2, b: 0.2, }
      let override_caster = @material.create_standard_material()
      override_caster.diffuse_color = @math.Color3::{ r: 1.0, g: 1.0, b: 1.0, }
      override_caster.diffuse_texture = Some(alpha_checker_texture(engine))
      override_caster.alpha_cut_off = 0.5
      override_caster.alpha = 0.55
      @core.set_standard_soft_transparent_shadow(override_caster)
      let override_vis_mat = @material.Material::Standard(override_vis)
      let override_caster_mat = @material.Material::Standard(override_caster)
      // Exercise the standalone Standard caster UV-transform BGL in Chrome.
      let _ = @material.enable_material_uv_transform(override_caster_mat)
      try! @core.set_shadow_caster_material(
        override_vis_mat,
        Some(override_caster_mat),
      )
      let override_box = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=0.75),
      )
      override_box.set_name("override-caster")
      override_box.position().set(0.0, 0.35, -1.35)
      override_box.set_material(override_vis_mat)
      try! @core.add_to_scene(scene, override_box.as_entity())

      let dir = @core.create_directional_light(
        { x: 0.45, y: -1.0, z: 0.35, },
        intensity=1.25,
      )
      dir.position().set(-4.5, 10.0, -3.5)
      let sg = if pcf {
        @core.create_pcf_directional_shadow_generator(
          engine,
          dir,
          cfg=@core.PcfDirectionalShadowGeneratorConfig::new(map_size=256),
        )
      } else {
        @core.create_esm_directional_shadow_generator(
          engine,
          dir,
          cfg=@core.EsmDirectionalShadowGeneratorConfig::new(
            map_size=256,
            depth_scale=50.0,
            blur_kernel=5.0,
          ),
        )
      }
      dir.set_shadow_generator(Some(sg))
      try! @core.add_to_scene(
        scene,
        @core.SceneEntity::Light(@core.Light::Directional(dir)),
      )
      try! @core.add_to_scene(scene, @core.SceneEntity::Shadow(sg))
      let casters : Array[@core.Mesh] = []
      for mesh in model_meshes {
        casters.push(mesh)
      }
      casters.push(cube)
      casters.push(soft)
      casters.push(override_box)
      @core.set_shadow_task_caster_meshes(sg, casters)
      let hemi = @core.create_hemispheric_light(
        direction={ x: 0.0, y: 1.0, z: 0.0, },
        intensity=0.25,
      )
      try! @core.add_to_scene(scene, hemi.as_entity())
      let camera = @core.create_arc_rotate_camera(1.45, 1.12, 4.8, @math.Vec3::{
        x: 0.0,
        y: 0.0,
        z: 0.0,
      })
      try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
      let enabled = Ref::{ val: true, }
      let override_on = Ref::{ val: true, }
      let update_info = fn() {
        hud.set(
          "info",
          "algo=" +
          (if pcf { "pcf" } else { "esm" }) +
          ",fmt=" +
          (if pcf { "depth32float" } else { "rgba16float" }) +
          ",map=256,passes=" +
          (if pcf { "1" } else { "3" }) +
          ",casters=" +
          casters.length().to_string() +
          ",draws=" +
          casters.length().to_string() +
          ",enabled=" +
          enabled.val.to_string() +
          ",ready=" +
          @core.is_shadow_generator_ready(sg).to_string() +
          ",override=" +
          override_on.val.to_string(),
        )
      }
      update_info()
      @demo.bind_click("demo06-toggle", fn() {
        enabled.val = !enabled.val
        @core.set_shadow_generator_enabled(sg, enabled.val)
        update_info()
      })
      @demo.bind_click("demo06-override", fn() {
        override_on.val = !override_on.val
        @core.set_shadow_caster_material(
          override_vis_mat,
          if override_on.val {
            Some(override_caster_mat)
          } else {
            None
          },
        ) catch {
          e => hud.fail(@core.decode_error(e))
        }
        @core.rebuild_scene_renderables(scene, on_done=fn() { () }, on_error=fn(
          e,
        ) {
          hud.fail(@core.decode_error(e))
        })
        update_info()
      })
      @demo.bind_click("demo06-lifecycle-shadow", fn() {
        @core.unregister_scene(scene)
        @core.register_scene_with_shadow_support(
          scene,
          on_done=fn() {
            @core.wait_for_gpu_resource_retirements(
              engine,
              on_done=fn() {
                hud.set("lifecycle", "unregister=ok,reregister=ok,drain=ok")
              },
              on_error=fn(e) { hud.fail(@core.decode_error(e)) },
            )
          },
          on_error=fn(e) { hud.fail(@core.decode_error(e)) },
        )
      })
      hud.set("lifecycle", "ready")
      start_shadow_with_env(
        engine,
        canvas,
        scene,
        camera,
        hud,
        if pcf {
          "MOONBABY_DEMO06_PCF_OK"
        } else {
          "MOONBABY_DEMO06_ESM_OK"
        },
        on_shot=fn(shot) {
          hud.set("pixel", shot.projected(camera, 1.55, -0.64, 0.23))
          hud.set("lit", shot.projected(camera, 2.7, -0.64, 1.6))
          hud.set("soft", shot.projected(camera, -1.02, -0.64, 0.3))
          hud.set("corner", shot.pixel(0, 0))
          hud.set("hash", shot.hash())
        },
      )
    },
    on_error=fn(e) { hud.fail(@core.decode_error(e)) },
  )
}

///|
fn start_spot_or_point(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
  point : Bool,
) -> Unit {
  let scene = @core.create_scene_context(engine.surfaces[0])
  scene.set_clear_color(@gpu.Color::new(0.08, 0.10, 0.14, a=1.0))
  let ground = @core.create_ground(
    engine,
    options=@mesh.GroundOptions::new(width=9.0, height=9.0, subdivisions=4),
  )
  ground.position().set(0.0, -0.55, 0.0)
  ground.set_material(
    @material.Material::Standard(std_material({ r: 0.55, g: 0.57, b: 0.62, })),
  )
  ground.set_receive_shadows(true)
  try! @core.add_to_scene(scene, ground.as_entity())
  let box_a = @core.create_box(engine, options=@mesh.BoxOptions::new(size=0.8))
  box_a.position().set(-0.85, 0.15, 0.0)
  box_a.set_material(
    @material.Material::Standard(std_material({ r: 0.95, g: 0.35, b: 0.28, })),
  )
  try! @core.add_to_scene(scene, box_a.as_entity())
  let box_b = @core.create_box(engine, options=@mesh.BoxOptions::new(size=0.8))
  box_b.position().set(0.85, 0.25, 0.2)
  box_b.set_material(
    @material.Material::Standard(std_material({ r: 0.3, g: 0.55, b: 0.95, })),
  )
  try! @core.add_to_scene(scene, box_b.as_entity())
  let sg = if point {
    let light = @core.create_point_light(
      { x: 0.0, y: 1.6, z: 0.0, },
      intensity=2.0,
    )
    light.set_range(10.0)
    let sg = @core.create_pcf_point_light_shadow_generator(
      engine,
      light,
      cfg=@core.PcfPointLightShadowGeneratorConfig::new(
        map_size=256,
        filtering_quality=@core.PcfFilteringQuality::Medium,
        near=0.5,
        far=10.0,
      ),
    )
    light.set_shadow_generator(Some(sg))
    try! @core.add_to_scene(
      scene,
      @core.SceneEntity::Light(@core.Light::Point(light)),
    )
    sg
  } else {
    let light = @core.create_spot_light(
      { x: 0.0, y: 3.2, z: 0.0, },
      { x: 0.0, y: -1.0, z: 0.0, },
      1.05,
      4.0,
      intensity=2.2,
    )
    light.set_range(12.0)
    let sg = @core.create_pcf_spotlight_shadow_generator(
      engine,
      light,
      cfg=@core.PcfSpotlightShadowGeneratorConfig::new(
        map_size=256,
        near=1.0,
        far=12.0,
      ),
    )
    light.set_shadow_generator(Some(sg))
    try! @core.add_to_scene(
      scene,
      @core.SceneEntity::Light(@core.Light::Spot(light)),
    )
    sg
  }
  try! @core.add_to_scene(scene, @core.SceneEntity::Shadow(sg))
  @core.set_shadow_task_caster_meshes(sg, [box_a, box_b])
  let hemi = @core.create_hemispheric_light(
    direction={ x: 0.0, y: 1.0, z: 0.0, },
    intensity=0.18,
  )
  try! @core.add_to_scene(scene, hemi.as_entity())
  let camera = @core.create_arc_rotate_camera(1.2, 1.12, 5.2, @math.Vec3::{
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  let enabled = Ref::{ val: true, }
  let update_info = fn() {
    hud.set(
      "info",
      "algo=" +
      (if point { "point" } else { "spot" }) +
      ",fmt=depth32float,map=256,passes=" +
      (if point { "6" } else { "1" }) +
      ",casters=2,draws=2,enabled=" +
      enabled.val.to_string() +
      ",ready=" +
      @core.is_shadow_generator_ready(sg).to_string(),
    )
  }
  update_info()
  @demo.bind_click("demo06-toggle", fn() {
    enabled.val = !enabled.val
    @core.set_shadow_generator_enabled(sg, enabled.val)
    update_info()
  })
  @demo.bind_click("demo06-lifecycle-shadow", fn() {
    @core.unregister_scene(scene)
    @core.register_scene_with_shadow_support(
      scene,
      on_done=fn() {
        @core.wait_for_gpu_resource_retirements(
          engine,
          on_done=fn() {
            hud.set("lifecycle", "unregister=ok,reregister=ok,drain=ok")
          },
          on_error=fn(e) { hud.fail(@core.decode_error(e)) },
        )
      },
      on_error=fn(e) { hud.fail(@core.decode_error(e)) },
    )
  })
  hud.set("lifecycle", "ready")
  @core.register_scene_with_shadow_support(
    scene,
    on_done=fn() {
      start_scene_capture(
        engine,
        canvas,
        scene,
        camera,
        hud,
        if point {
          "MOONBABY_DEMO06_POINT_OK"
        } else {
          "MOONBABY_DEMO06_SPOT_OK"
        },
        on_shot=fn(shot) {
          // Fixed ground point inside box_b's outward shadow; the cone/
          // point-light centre remains the fully lit comparison.
          hud.set("pixel", shot.projected(camera, 1.55, -0.55, 0.35))
          hud.set("lit", shot.projected(camera, 0.0, -0.55, 0.0))
          hud.set("soft", shot.projected(camera, -0.5, 0.15, 0.0))
          hud.set("corner", shot.pixel(0, 0))
          hud.set("hash", shot.hash())
        },
      )
    },
    on_error=fn(e) { hud.fail(@core.decode_error(e)) },
  )
}

///|
fn pick_summary(info : @picking.PickingInfo) -> String {
  if !info.hit {
    return "hit=false"
  }
  let mesh = match info.picked_mesh {
    Some(mesh) => mesh
    None => return "hit=true,mesh=none"
  }
  let id = mesh.get_id().unwrap_or("unnamed")
  let point = match info.picked_point {
    Some(point) => point
    None => return "hit=true,mesh=" + id + ",point=none"
  }
  let uv = match @picking.get_picked_uv(info) {
    Some(v) => v.x.to_string() + "," + v.y.to_string()
    None => "none"
  }
  let normal = match @picking.get_picked_normal(info) {
    Some(n) => n.x.to_string()
    None => "none"
  }
  "hit=true,mesh=" +
  id +
  ",thin=" +
  info.thin_instance_index.to_string() +
  ",face=" +
  info.face_id.to_string() +
  ",bu=" +
  info.bu.to_string() +
  ",bv=" +
  info.bv.to_string() +
  ",point=" +
  point.x.to_string() +
  "," +
  point.y.to_string() +
  "," +
  point.z.to_string() +
  ",dist=" +
  info.distance.to_string() +
  ",normal=" +
  normal +
  ",uv=" +
  uv
}

///|
fn start_picking(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("/assets/gltf/interleaved-attributes.glb"),
    on_done=fn(container) {
      let scene = @core.create_scene_context(engine.surfaces[0])
      scene.set_clear_color(@gpu.Color::new(0.08, 0.10, 0.14, a=1.0))
      try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
      let inter = @core.get_container_meshes(container)
      for mesh in inter {
        mesh.set_id(Some("interleave"))
      }
      let back = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=1.2),
      )
      back.set_name("back")
      back.set_id(Some("back"))
      back.position().set(0.0, 0.0, -0.5)
      back.set_material(
        @material.Material::Standard(std_material({ r: 0.3, g: 0.5, b: 0.9, })),
      )
      try! @core.add_to_scene(scene, back.as_entity())
      let front = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=0.8),
      )
      front.set_name("front")
      front.set_id(Some("front"))
      front.position().set(0.0, 0.0, 1.15)
      front.set_material(
        @material.Material::Standard(
          std_material({ r: 0.95, g: 0.45, b: 0.2, }),
        ),
      )
      try! @core.add_to_scene(scene, front.as_entity())
      let thin_cube = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=0.42),
      )
      thin_cube.set_name("thin-cube")
      thin_cube.set_id(Some("thin-cube"))
      thin_cube.set_material(
        @material.Material::Standard(
          std_material({ r: 0.35, g: 0.9, b: 0.45, }),
        ),
      )
      let mats = @math.create_identity_mat4()
      mats[12] = -1.8
      mats[13] = 0.0
      mats[14] = 0.3
      @core.set_thin_instances(thin_cube, mats, 1) catch {
        err => abort(@core.decode_error(err))
      }
      @core.set_thin_instance_colors(thin_cube, [1.0, 0.4, 0.2, 1.0])
      try! @core.add_to_scene(scene, thin_cube.as_entity())
      let hemi = @core.create_hemispheric_light(
        direction={ x: 0.0, y: 1.0, z: 0.0, },
        intensity=0.8,
      )
      try! @core.add_to_scene(scene, hemi.as_entity())
      let dir = @core.create_directional_light(
        { x: -0.4, y: -1.0, z: -0.5, },
        intensity=1.4,
      )
      try! @core.add_to_scene(scene, dir.as_entity())
      let camera = @core.create_arc_rotate_camera(
        1.5707963267948966,
        1.25,
        5.0,
        @math.Vec3::{ x: 0.0, y: 0.0, z: 0.0, },
      )
      try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
      @core.register_scene(
        scene,
        on_done=fn() {
          let picker = @picking.create_gpu_picker(scene)
          @picking.enable_detailed_picking(picker)
          let has_feature = engine.device
            .features()
            .has(@gpu.FEATURE_PRIMITIVE_INDEX)
          hud.set(
            "info",
            "mode=pick,detailed=" +
            has_feature.to_string() +
            ",primitiveIndex=" +
            has_feature.to_string() +
            ",candidates=4,queue=serial",
          )
          let ignore_front = Ref::{ val: false, }
          let queue_count = Ref::{ val: 0, }
          let picker_disposed = Ref::{ val: false, }
          let do_pick = fn(x : Double, y : Double) {
            if picker_disposed.val {
              return
            }
            let options = if ignore_front.val {
              Some(
                @picking.PickOptions::new(ignore=[
                  @picking.PickIgnore::new(front),
                ]),
              )
            } else {
              None
            }
            @web.pick_async(
              picker,
              x,
              y,
              options?,
              on_done=fn(info) {
                hud.set("pick", pick_summary(info))
                queue_count.val = queue_count.val + 1
                hud.set("lifecycle", "queue=" + queue_count.val.to_string())
              },
              on_error=fn(e) { hud.fail(@core.decode_error(e)) },
            )
          }
          js_bind_canvas_click(canvas, fn(x, y) { do_pick(x, y) })
          @demo.bind_click("demo06-pick-btn", fn() {
            let (cx, cy) = canvas_css_center(canvas)
            do_pick(cx, cy)
          })
          @demo.bind_click("demo06-ignore", fn() {
            ignore_front.val = !ignore_front.val
            let options = if ignore_front.val {
              Some(
                @picking.PickOptions::new(ignore=[
                  @picking.PickIgnore::new(front),
                ]),
              )
            } else {
              None
            }
            let (cx, cy) = canvas_css_center(canvas)
            @web.pick_async(
              picker,
              cx,
              cy,
              options?,
              on_done=fn(info) {
                hud.set("pick", pick_summary(info))
                hud.set("lifecycle", "ignore=" + ignore_front.val.to_string())
              },
              on_error=fn(e) { hud.fail(@core.decode_error(e)) },
            )
          })
          @demo.bind_click("demo06-stress", fn() {
            queue_count.val = 0
            let (cx, cy) = canvas_css_center(canvas)
            do_pick(cx, cy)
            do_pick(cx, cy)
            hud.set("lifecycle", "queue=0")
          })
          @demo.bind_click("demo06-lifecycle-pick", fn() {
            if picker_disposed.val {
              return
            }
            picker_disposed.val = true
            @picking.dispose_picker(picker)
            @web.pick_async(
              picker,
              10.0,
              10.0,
              on_done=fn(_) { hud.fail("disposed picker succeeded") },
              on_error=fn(_) { hud.set("lifecycle", "disposed=ok") },
            )
          })
          start_scene_capture(
            engine,
            canvas,
            scene,
            camera,
            hud,
            "MOONBABY_DEMO06_PICK_OK",
            on_shot=fn(shot) {
              hud.set("pixel", shot.projected(camera, 0.0, 0.0, 1.55))
              hud.set("lit", shot.projected(camera, -1.8, 0.0, 0.3))
              hud.set("soft", "n/a")
              hud.set("corner", shot.pixel(0, 0))
              hud.set("hash", shot.hash())
            },
          )
        },
        on_error=fn(e) { hud.fail(@core.decode_error(e)) },
      )
    },
    on_error=fn(e) { hud.fail(@core.decode_error(e)) },
  )
}

///|
#export_name("run_demo")
pub fn run_demo() -> Unit {
  let hud = @demo.hud("demo06")
  hud.set("status", "MOONBABY_DEMO06_PENDING")
  match @web.get_canvas_by_id("gpu") {
    None => hud.fail("canvas #gpu not found")
    Some(canvas) =>
      @web.create_engine(
        canvas,
        on_done=fn(engine) {
          let mode = @demo.query_param("mode")
          if mode == "pcf" {
            @demo.show_controls_for("shadow")
            start_esm_or_pcf(engine, canvas, hud, true)
          } else if mode == "spot" {
            @demo.show_controls_for("shadow")
            start_spot_or_point(engine, canvas, hud, false)
          } else if mode == "point" {
            @demo.show_controls_for("shadow")
            start_spot_or_point(engine, canvas, hud, true)
          } else if mode == "pick" {
            @demo.show_controls_for("pick")
            start_picking(engine, canvas, hud)
          } else {
            @demo.show_controls_for("shadow")
            start_esm_or_pcf(engine, canvas, hud, false)
          }
        },
        on_error=fn(err) { hud.fail(@core.decode_error(err)) },
      )
  }
}
