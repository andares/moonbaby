// demo/03-pbr-sphere — S4 demo: PBR metallic/roughness matrix (smooth/rough
// dielectric and metal plus an intermediate sphere) next to a Standard
// textured ground, a composite PBR sphere using sRGB baseColor + linear ORM +
// normal + emissive textures, four light kinds and an orbit camera. Page HUD
// and the screenshot probe live in the shared `demo/support` package.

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
fn pbr_props(
  color : @math.Color3,
  roughness : Double,
  metallic : Double,
) -> @material.PbrMaterialProps {
  @material.PbrMaterialProps::new(
    base_color_factor=@math.Color4::{
      r: color.r,
      g: color.g,
      b: color.b,
      a: 1.0,
    },
    metallic_factor=metallic,
    roughness_factor=roughness,
  )
}

///|
fn pbr_sphere(
  engine : @core.EngineContext,
  name : String,
  pos : (Double, Double, Double),
  props : @material.PbrMaterialProps,
) -> @core.Mesh {
  let mesh = @core.create_sphere(
    engine,
    options=@mesh.SphereOptions::new(diameter=1.8, segments=32),
  )
  mesh.set_name(name)
  mesh.position().set(pos.0, pos.1, pos.2)
  mesh.set_material(@material.Material::Pbr(props))
  mesh
}

///|
fn start_scene(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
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
  scene.set_camera(Some(camera))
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

  // Material matrix: top row metals, bottom row dielectrics with the
  // composite textured sphere in the centre.
  let blue : @math.Color3 = { r: 0.25, g: 0.45, b: 0.9, }
  let gold : @math.Color3 = { r: 0.95, g: 0.72, b: 0.28, }
  let mix_color : @math.Color3 = { r: 0.72, g: 0.42, b: 0.72, }
  let composite_props = @material.PbrMaterialProps::new(
    base_color_texture=base_tex,
    orm_texture=orm_tex,
    normal_texture=normal_tex,
    normal_texture_scale=2.0,
    emissive_texture=emissive_tex,
    metallic_factor=0.9,
    roughness_factor=0.65,
  )
  @material.set_pbr_emissive(composite_props, { r: 1.0, g: 0.85, b: 0.7, })
  let spacing = 3.0
  let lower_y = 0.95
  let upper_y = 2.75
  let spheres = [
    pbr_sphere(
      engine,
      "smooth-metal",
      (0.0, upper_y, -spacing),
      pbr_props(gold, 0.1, 1.0),
    ),
    pbr_sphere(
      engine,
      "intermediate",
      (0.0, upper_y, 0.0),
      pbr_props(mix_color, 0.45, 0.5),
    ),
    pbr_sphere(
      engine,
      "rough-metal",
      (0.0, upper_y, spacing),
      pbr_props(gold, 0.78, 1.0),
    ),
    pbr_sphere(
      engine,
      "smooth-dielectric",
      (0.0, lower_y, -spacing),
      pbr_props(blue, 0.06, 0.0),
    ),
    pbr_sphere(engine, "composite", (0.0, lower_y, 0.0), composite_props),
    pbr_sphere(
      engine,
      "rough-dielectric",
      (0.0, lower_y, spacing),
      pbr_props(blue, 0.85, 0.0),
    ),
  ]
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

  for
    entity in [
      hemi.as_entity(),
      dir.as_entity(),
      point.as_entity(),
      spot.as_entity(),
      ground.as_entity(),
    ] {
    try! @core.add_to_scene(scene, entity)
  }
  for mesh in spheres {
    try! @core.add_to_scene(scene, mesh.as_entity())
  }
  let _ = @core.on_engine_gpu_error(engine, fn(err) {
    hud.fail("gpu: " + err.to_string())
  })
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    hud.fail(@core.decode_error(err))
  })
  let _ = @web.attach_control(camera, canvas, scene~)
  hud.attach_capture(engine, scene, "MOONBABY_DEMO03_OK", on_shot=fn(shot) {
    let smooth = shot.projected(camera, 0.0, upper_y, -spacing)
    let rough = shot.projected(camera, 0.0, upper_y, spacing)
    let composite = shot.projected(camera, 0.0, lower_y, 0.0)
    hud.set("pixel", composite)
    hud.set("corner", shot.pixel(0, 0))
    hud.set("smooth", smooth)
    hud.set("rough", rough)
    hud.set("composite", composite)
    hud.set("hash", shot.hash())
  })
  @web.start_engine(engine)
}

///|
#export_name("run_demo")
pub fn run_demo() -> Unit {
  let hud = @demo.hud("demo03")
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
