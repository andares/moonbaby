// `mount` orchestration: builds the engine, scene, camera, lights, primitives,
// model, environment, registration, controls, picking and animation from the
// parsed options, then resolves the app object. Any failure releases the
// partially built resources in reverse order and rejects the promise.

///|
fn default_animation_spec() -> AnimationSpec {
  AnimationSpec::{ autoplay: true, clip: None, looping: None, }
}

///|
fn default_mount_options() -> MountOptions {
  {
    model: None,
    environment: None,
    camera: None,
    shadows: false,
    background: None,
    primitives: [],
    animation: default_animation_spec(),
    tone_mapping: None,
    on_pick: None,
  }
}

///|
/// Parses the JS options object into a `Result` (used by `mount` to reject the
/// promise with an option-validation error message).
pub fn parse_options_result(
  options : @js.JsValue,
) -> Result[MountOptions, String] {
  Ok(parse_mount_options(options)) catch {
    FacadeError::InvalidOption(message) => Err(message)
  }
}

///|
priv struct MountContext {
  platform : &FacadePlatform
  canvas : @js.JsValue
  resolvers : @js.JsValue
  mut options : MountOptions
  mut fail_cb : ((@core.MoonbabyError) -> Unit)?
  mut engine : @core.EngineContext?
  mut scene : @core.SceneContext?
  mut camera : @core.ArcRotateCamera?
  mut shadow_generator : @core.ShadowGenerator?
  mut groups : Array[@core.AnimationGroup]
  mut detach_control : (() -> Unit)?
  mut click_handler : ((@js.JsValue) -> Unit)?
  mut picker : @picking.GpuPicker?
  mut manager : @core.AnimationManager?
  mut app : FacadeApp?
}

///|
fn MountContext::error_cb(self : MountContext) -> (@core.MoonbabyError) -> Unit {
  self.fail_cb.unwrap()
}

///|
fn mount_into(
  canvas : @js.JsValue,
  options : @js.JsValue,
  platform : &FacadePlatform,
  resolvers : @js.JsValue,
) -> (MountContext, FacadeApp?) {
  let ctx = MountContext::{
    platform,
    canvas,
    resolvers,
    options: default_mount_options(),
    fail_cb: None,
    engine: None,
    scene: None,
    camera: None,
    shadow_generator: None,
    groups: [],
    detach_control: None,
    click_handler: None,
    picker: None,
    manager: None,
    app: None,
  }
  match parse_options_result(options) {
    Err(message) => js_reject(resolvers, error_object(-1, message))
    Ok(parsed) => {
      ctx.options = parsed
      ctx.fail_cb = Some(fn(err : @core.MoonbabyError) { fail_mount(ctx, err) })
      start_mount(ctx)
    }
  }
  let app = ctx.app
  (ctx, app)
}

///|
/// Mounts a scene with an injected platform and returns the JS Promise that
/// settles with the app object (`mount` uses `WebPlatform`).
pub fn mount_with_platform(
  canvas : @js.JsValue,
  options : @js.JsValue,
  platform : &FacadePlatform,
) -> @js.JsValue {
  let resolvers = js_promise_with_resolvers()
  let _ = mount_into(canvas, options, platform, resolvers)
  js_promise_of(resolvers)
}

///|
fn cleanup_mount(ctx : MountContext) -> Unit {
  match ctx.manager {
    Some(manager) => ctx.platform.stop_animation_manager(manager)
    None => ()
  }
  match ctx.picker {
    Some(picker) => @picking.dispose_picker(picker)
    None => ()
  }
  match ctx.click_handler {
    Some(handler) =>
      ctx.platform.remove_canvas_click_listener(ctx.canvas, handler)
    None => ()
  }
  match ctx.detach_control {
    Some(detach) => detach()
    None => ()
  }
  match ctx.scene {
    Some(scene) => @core.dispose_scene(scene)
    None => ()
  }
  match ctx.engine {
    Some(engine) => {
      ctx.platform.stop_engine(engine)
      @core.dispose_engine(engine)
    }
    None => ()
  }
}

///|
fn fail_mount(ctx : MountContext, err : @core.MoonbabyError) -> Unit {
  cleanup_mount(ctx)
  js_reject(ctx.resolvers, moonbaby_error_object(err))
}

///|
fn start_mount(ctx : MountContext) -> Unit {
  ctx.platform.create_engine(
    ctx.canvas,
    fn(engine) { setup_engine(ctx, engine) },
    ctx.error_cb(),
  )
}

///|
fn color3_of_color4(color : @math.Color4) -> @math.Color3 {
  @math.Color3::{ r: color.r, g: color.g, b: color.b, }
}

///|
fn pbr_props_of_spec(spec : MaterialSpec) -> @material.PbrMaterialProps {
  let props = @material.PbrMaterialProps::new(
    base_color_factor?=spec.base_color,
    metallic_factor?=spec.metallic,
    roughness_factor?=spec.roughness,
    alpha?=spec.alpha,
  )
  match spec.emissive {
    Some(color) => @material.set_pbr_emissive(props, color)
    None => ()
  }
  props
}

///|
fn standard_props_of_spec(
  spec : MaterialSpec,
) -> @material.StandardMaterialProps {
  let props = @material.create_standard_material()
  match spec.base_color {
    Some(color) => props.diffuse_color = color3_of_color4(color)
    None => ()
  }
  match spec.emissive {
    Some(color) => props.emissive_color = color
    None => ()
  }
  match spec.alpha {
    Some(alpha) => props.alpha = alpha
    None => ()
  }
  props
}

///|
fn material_of_spec(spec : MaterialSpec?) -> @material.Material {
  match spec {
    None => @material.Material::Standard(@material.create_standard_material())
    Some(material_spec) =>
      match material_spec.kind {
        Pbr => @material.Material::Pbr(pbr_props_of_spec(material_spec))
        Standard =>
          @material.Material::Standard(standard_props_of_spec(material_spec))
      }
  }
}

///|
fn build_primitive(
  engine : @core.EngineContext,
  spec : PrimitiveSpec,
) -> @core.Mesh {
  let mesh = match spec.shape {
    Sphere(options) => @core.create_sphere(engine, options~)
    Box(options) => @core.create_box(engine, options~)
    Ground(options) => @core.create_ground(engine, options~)
    Plane(options) => @core.create_plane(engine, options~)
    Torus(options) => @core.create_torus(engine, options~)
  }
  mesh.set_material(material_of_spec(spec.material))
  match spec.position {
    Some((x, y, z)) => mesh.position().set(x, y, z)
    None => ()
  }
  match spec.rotation {
    Some((x, y, z, w)) => mesh.rotation_quaternion().set(x, y, z, w)
    None => ()
  }
  match spec.scale {
    Some((x, y, z)) => mesh.scaling().set(x, y, z)
    None => ()
  }
  mesh
}

///|
fn setup_engine(ctx : MountContext, engine : @core.EngineContext) -> Unit {
  ctx.engine = Some(engine)
  let scene = @core.create_scene_context(engine.surfaces[0])
  ctx.scene = Some(scene)
  match ctx.options.background {
    Some(color) => scene.set_clear_color(color)
    None => ()
  }
  // Internally built lights, shadow generators and primitive meshes cannot hit
  // add_to_scene's rejection paths (they are fresh and never disposed), so a
  // panic here would signal a core invariant break.
  let hemi = @core.create_hemispheric_light(
    direction={ x: 0.0, y: 1.0, z: 0.0, },
    intensity=0.6,
  )
  try! @core.add_to_scene(scene, hemi.as_entity())
  if ctx.options.shadows {
    let dir = @core.create_directional_light(
      { x: 0.45, y: -1.0, z: 0.35, },
      intensity=1.25,
    )
    dir.position().set(-4.5, 10.0, -3.5)
    let sg = @core.create_pcf_directional_shadow_generator(
      engine,
      dir,
      cfg=@core.PcfDirectionalShadowGeneratorConfig::new(map_size=256),
    )
    dir.set_shadow_generator(Some(sg))
    ctx.shadow_generator = Some(sg)
    try! @core.add_to_scene(scene, dir.as_entity())
    try! @core.add_to_scene(scene, @core.SceneEntity::Shadow(sg))
  }
  for spec in ctx.options.primitives {
    let mesh = build_primitive(engine, spec)
    try! @core.add_to_scene(scene, mesh.as_entity())
  }
  match ctx.options.model {
    None => on_model_ready(ctx)
    Some(url) =>
      ctx.platform.load_gltf(
        engine,
        url,
        fn(container) { attach_container(ctx, container) },
        ctx.error_cb(),
      )
  }
}

///|
fn attach_container(
  ctx : MountContext,
  container : @core.AssetContainer,
) -> Unit {
  ctx.groups = container.animation_groups.copy()
  let scene = ctx.scene.unwrap()
  @core.add_to_scene(scene, @core.SceneEntity::Container(container)) catch {
    err => {
      // The container owns every loaded mesh, including entities not reached by
      // a partially failed add. Removing every entity releases both the meshes
      // already attached to this scene and the still-unattached GPU resources.
      for entity in container.entities {
        @core.remove_from_scene(scene, entity)
      }
      fail_mount(ctx, err)
      return
    }
  }
  on_model_ready(ctx)
}

///|
fn on_model_ready(ctx : MountContext) -> Unit {
  let scene = ctx.scene.unwrap()
  let camera = @core.create_default_camera(scene)
  match ctx.options.camera {
    Some(spec) => apply_camera_spec(camera, spec)
    None => ()
  }
  scene.set_camera(Some(camera))
  ctx.camera = Some(camera)
  match ctx.options.environment {
    None => continue_after_environment(ctx)
    Some(environment) =>
      ctx.platform.load_environment(
        scene,
        environment.kind,
        environment.url,
        fn(_textures) { continue_after_environment(ctx) },
        ctx.error_cb(),
      )
  }
}

///|
fn continue_after_environment(ctx : MountContext) -> Unit {
  let scene = ctx.scene.unwrap()
  match ctx.options.tone_mapping {
    None => register_scene_step(ctx)
    Some(tone) =>
      @core.set_scene_image_processing(
        scene,
        @core.ImageProcessingUpdate::new(
          exposure?=tone.exposure,
          contrast?=tone.contrast,
        ),
        on_done=fn() { register_scene_step(ctx) },
        on_error=ctx.error_cb(),
      )
  }
}

///|
fn register_scene_step(ctx : MountContext) -> Unit {
  let scene = ctx.scene.unwrap()
  match ctx.shadow_generator {
    Some(sg) => {
      @core.set_shadow_task_caster_meshes(sg, scene.meshes.copy())
      for mesh in scene.meshes {
        mesh.set_receive_shadows(true)
      }
      @core.register_scene_with_shadow_support(
        scene,
        on_done=fn() { after_register(ctx) },
        on_error=ctx.error_cb(),
      )
    }
    None =>
      @core.register_scene(
        scene,
        on_done=fn() { after_register(ctx) },
        on_error=ctx.error_cb(),
      )
  }
}

///|
fn after_register(ctx : MountContext) -> Unit {
  let engine = ctx.engine.unwrap()
  let scene = ctx.scene.unwrap()
  let camera = ctx.camera.unwrap()
  ctx.detach_control = Some(
    ctx.platform.attach_control(camera, ctx.canvas, scene),
  )
  match ctx.options.on_pick {
    None => ()
    Some(callback) => setup_picking(ctx, scene, callback)
  }
  if !setup_animation(ctx, engine) {
    return
  }
  let initial_clip = resolve_clip_index(ctx.groups, ctx.options.animation.clip)
  let app = FacadeApp::{
    engine,
    scene,
    camera,
    platform: ctx.platform,
    canvas: ctx.canvas,
    groups: ctx.groups,
    current_clip: if initial_clip >= 0 {
      initial_clip
    } else {
      0
    },
    manager: ctx.manager,
    picker: ctx.picker,
    detach_control: ctx.detach_control.unwrap(),
    click_handler: ctx.click_handler,
    pending_captures: [],
    disposed: false,
  }
  ctx.app = Some(app)
  ctx.platform.start_engine(engine)
  js_resolve(ctx.resolvers, app.to_js())
}

///|
fn setup_picking(
  ctx : MountContext,
  scene : @core.SceneContext,
  callback : @js.JsValue,
) -> Unit {
  let picker = @picking.create_gpu_picker(scene)
  ctx.picker = Some(picker)
  let platform = ctx.platform
  let canvas = ctx.canvas
  let handler = fn(event : @js.JsValue) {
    let (x, y) = platform.click_position(canvas, event)
    platform.pick_async(
      picker,
      x,
      y,
      fn(info) { deliver_pick(callback, info) },
      fn(_err) { () },
    )
  }
  ctx.click_handler = Some(handler)
  platform.add_canvas_click_listener(canvas, handler)
}

///|
fn setup_animation(ctx : MountContext, engine : @core.EngineContext) -> Bool {
  if ctx.groups.length() == 0 {
    return true
  }
  let manager = @core.create_animation_manager(options=@core.AnimationManagerOptions::{
    engine: Some(engine),
    fixed_delta_ms: None,
    on_update: None,
  })
  let added = try {
    @core.add_animation_groups(manager, ctx.groups)
    true
  } catch {
    err => {
      fail_mount(ctx, err)
      false
    }
  }
  if !added {
    return false
  }
  ctx.manager = Some(manager)
  match ctx.options.animation.looping {
    Some(looping) =>
      for group in ctx.groups {
        group.loop_animation = looping
      }
    None => ()
  }
  let started = try {
    ctx.platform.start_animation_manager(manager)
    true
  } catch {
    err => {
      fail_mount(ctx, err)
      false
    }
  }
  if !started {
    return false
  }
  // glTF marks its first clip playing at load time. Mount owns playback policy:
  // stop every clip first so autoplay=false and a named non-default clip never
  // leave the loader's default clip running in the background.
  for group in ctx.groups {
    @core.stop_animation(group)
  }
  if ctx.options.animation.autoplay {
    let index = resolve_clip_index(ctx.groups, ctx.options.animation.clip)
    if index >= 0 {
      @core.play_animation(ctx.groups[index])
    }
  }
  true
}
