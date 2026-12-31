// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/scene/scene-core.ts,
// src/scene/scene-remove.ts, src/scene/scene-camera.ts.

///|
/// Values accepted by `add_to_scene` and `remove_from_scene`.
pub(all) enum SceneEntity {
  Transform(TransformNode)
  Mesh(Mesh)
  Light(Light)
  Camera(ArcRotateCamera)
  Container(AssetContainer)
  Shadow(ShadowGenerator)
}

///|
/// Options passed to the scene-context factory.
pub(all) struct SceneContextOptions {
  default_render_task : Bool?
}

///|
/// A scene: its surface, its renderables and its default frame graph.
pub struct SceneContext {
  id : Int32
  surface : SurfaceContext
  mut name : String?
  mut clear_color : @gpu.Color
  mut camera : Camera?
  lights : Array[Light]
  animation_groups : Array[AnimationGroup]
  shadow_generators : Array[ShadowGenerator]
  meshes : Array[Mesh]
  mut fixed_delta_ms : Double
  mut default_render_task : RenderTask?
  image_processing : ImageProcessingConfig
  mut environment : @texture.EnvironmentTextures?
  priv mut environment_rotation : Double
  priv mut environment_blur : Double
  priv mut env_ubo_enabled : Bool
  priv mut env_blur_ubo_enabled : Bool
  mut environment_primary_color : @math.Color3?
  priv mut skybox_rotation_patch : Int32
  priv mut skybox_fixed_rotation : Double
  priv mut skybox_blur_patch : Bool
  priv deferred_builders : Array[() -> Unit]
  priv mut env_disposables : Array[() -> Unit]
  priv mut environment_generation : Int32
  priv backgrounds : Array[BackgroundItem]
  priv mut next_background_seq : Int32
  frame_graph : FrameGraph
  before_render : Array[(Double) -> Unit]
  priv renderables : Array[Renderable]
  priv mut next_renderable_seq : Int32
  mut registered : Bool
  mut built : Bool
  priv mut registering : Bool
  priv registration_waiters : Array[RegistrationWaiter]
  mut disposed : Bool
  priv dispose_callbacks : Array[(Int32, () -> Unit)]
  priv mut next_dispose_callback_id : Int32
}

///|
/// Create an empty scene context bound to the given `surface`. The default
/// render task is built against the surface's format, MSAA configuration and
/// swapchain target — the scene is permanently bound to that surface.
pub fn create_scene_context(
  surface : SurfaceContext,
  options? : SceneContextOptions,
) -> SceneContext {
  let opts = match options {
    Some(o) => o
    None => SceneContextOptions::{ default_render_task: None, }
  }
  let scene = SceneContext::{
    id: next_entity_id(),
    surface,
    name: None,
    clear_color: @gpu.Color::new(0.2, 0.2, 0.3, a=1.0),
    camera: None,
    lights: [],
    animation_groups: [],
    shadow_generators: [],
    meshes: [],
    fixed_delta_ms: 0.0,
    default_render_task: None,
    image_processing: ImageProcessingConfig::new(),
    environment: None,
    environment_rotation: 0.0,
    environment_blur: 0.0,
    env_ubo_enabled: false,
    env_blur_ubo_enabled: false,
    environment_primary_color: None,
    skybox_rotation_patch: 0,
    skybox_fixed_rotation: 0.0,
    skybox_blur_patch: false,
    deferred_builders: [],
    env_disposables: [],
    environment_generation: 0,
    backgrounds: [],
    next_background_seq: 0,
    frame_graph: FrameGraph::new(),
    before_render: [],
    renderables: [],
    next_renderable_seq: 0,
    registered: false,
    built: false,
    registering: false,
    registration_waiters: [],
    disposed: false,
    dispose_callbacks: [],
    next_dispose_callback_id: 0,
  }
  if opts.default_render_task.unwrap_or(true) {
    let samples = surface.msaa_samples
    let (rt, rst) = if samples > 1 {
      (
        create_render_target(RenderTargetDescriptor::{
          lbl: Some("scene-msaa"),
          format: Some(surface.format),
          d_format: None,
          depth_clear_value: None,
          depth_compare: None,
          samples,
          size: RenderTargetSize::Surface(surface),
        }),
        Some(surface.sc_rt),
      )
    } else {
      (surface.sc_rt, None)
    }
    let task = create_render_task(
      RenderTaskConfig::{
        name: "scene",
        rt,
        rst,
        clr_color: None,
        clr: None,
        depth_clear: None,
        cam: None,
      },
      surface.engine,
      scene,
    )
    scene.default_render_task = Some(task)
    let target : &TaskTarget = scene
    let task_ref : &Task = task
    add_task(target, task_ref)
  }
  scene
}

///|
pub fn SceneContext::set_name(self : SceneContext, name : String?) -> Unit {
  self.name = name
}

///|
pub fn SceneContext::set_clear_color(
  self : SceneContext,
  color : @gpu.Color,
) -> Unit {
  self.clear_color = color
}

///|
pub fn SceneContext::set_camera(self : SceneContext, camera : Camera?) -> Unit {
  self.camera = camera
}

///|
/// Fixed delta time in ms for deterministic animation; 0 uses the real frame
/// delta.
pub fn SceneContext::set_fixed_delta_ms(
  self : SceneContext,
  delta : Double,
) -> Unit {
  self.fixed_delta_ms = delta
}

///|
/// Runs the scene's per-frame callbacks with the frame delta.
pub fn SceneContext::update(self : SceneContext, delta_ms : Double) -> Unit {
  let delta = if self.fixed_delta_ms > 0.0 {
    self.fixed_delta_ms
  } else {
    delta_ms
  }
  for callback in self.before_render {
    callback(delta)
  }
  animation_compact_retired_frame_drivers(self)
  let groups = self.animation_groups.copy()
  for group in groups {
    animation_scene_tick(group, delta)
  }
}

///|
/// Disposes the scene's frame graph (and with it the default render task).
pub fn SceneContext::dispose_frame_graph(self : SceneContext) -> Unit {
  self.frame_graph.dispose()
  self.default_render_task = None
}

///|
pub impl TaskTarget for SceneContext with fn target_frame_graph(self) -> FrameGraph {
  self.frame_graph
}

///|
fn entity_parent_provider(entity : SceneEntity) -> &IWorldMatrixProvider? {
  match entity {
    SceneEntity::Transform(node) => {
      let p : &IWorldMatrixProvider = node
      Some(p)
    }
    SceneEntity::Mesh(mesh) => {
      let p : &IWorldMatrixProvider = mesh
      Some(p)
    }
    SceneEntity::Light(light) => {
      let p : &IWorldMatrixProvider = light.as_node()
      Some(p)
    }
    SceneEntity::Camera(camera) => {
      let p : &IWorldMatrixProvider = camera
      Some(p)
    }
    SceneEntity::Container(_) => None
    SceneEntity::Shadow(_) => None
  }
}

///|
fn entity_children(entity : SceneEntity) -> Array[&SceneNode] {
  match entity {
    SceneEntity::Transform(node) => node.children()
    SceneEntity::Mesh(mesh) => mesh.children()
    SceneEntity::Light(light) => light.as_node().children()
    SceneEntity::Camera(camera) => camera.children
    SceneEntity::Container(_) => []
    SceneEntity::Shadow(_) => []
  }
}

///|
/// Registers an entity with the scene: meshes join `meshes`, lights join
/// `lights`, cameras become the scene camera, and every child (for every entity
/// kind, including cameras) is added with `parent` set to this entity. Adding a
/// disposed mesh raises upstream error 916.
pub fn add_to_scene(
  scene : SceneContext,
  entity : SceneEntity,
) -> Unit raise MoonbabyError {
  match entity {
    SceneEntity::Container(container) => {
      for child in container.entities {
        add_to_scene(scene, child)
      }
      for group in container.animation_groups {
        animation_attach_scene_group(scene, group)
      }
    }
    SceneEntity::Shadow(sg) => {
      let mut present = false
      for existing in scene.shadow_generators {
        if existing.id == sg.id {
          present = true
        }
      }
      if !present {
        scene.shadow_generators.push(sg)
      }
    }
    SceneEntity::Mesh(mesh) => {
      if mesh.disposed {
        raise MoonbabyError::lite(916, args=[mesh.name()])
      }
      if mesh.skeleton is Some(_) && mesh.thin_instances is Some(_) {
        raise MoonbabyError::gpu(
          @gpu.GpuError::new(
            @gpu.GpuErrorKind::Unsupported,
            "Live skeleton animation with thin instances is not supported; use baked VAT or a regular mesh.",
          ),
        )
      }
      if !mesh.scene_ids.contains(scene.id) {
        mesh.scene_ids.push(scene.id)
      }
      let mut present = false
      for existing in scene.meshes {
        if existing.entity_id == mesh.entity_id {
          present = true
        }
      }
      if !present {
        scene.meshes.push(mesh)
      }
    }
    SceneEntity::Light(light) => scene.lights.push(light)
    SceneEntity::Camera(camera) => scene.camera = Some(camera)
    SceneEntity::Transform(_) => ()
  }
  match entity_parent_provider(entity) {
    Some(parent_provider) =>
      for child in entity_children(entity) {
        child.set_parent(Some(parent_provider))
        add_to_scene(scene, child.as_entity())
      }
    None => ()
  }
}

///|
/// Removes an entity from the scene. Mesh scene ownership is reference
/// counted across scenes; the last removal retires its shared geometry after
/// a submission fence, and re-adding that retired mesh raises error 916.
pub fn remove_from_scene(scene : SceneContext, entity : SceneEntity) -> Unit {
  match entity {
    SceneEntity::Container(container) => {
      for group in container.animation_groups {
        animation_detach_scene_group(scene, group)
      }
      for child in container.entities {
        remove_from_scene(scene, child)
      }
    }
    SceneEntity::Shadow(sg) => {
      let mut index = -1
      for i in 0..<scene.shadow_generators.length() {
        if scene.shadow_generators[i].id == sg.id {
          index = i
        }
      }
      if index >= 0 {
        let _ = scene.shadow_generators.remove(index)
      }
      match sg.light.shadow_generator() {
        Some(current) =>
          if current.id == sg.id {
            sg.light.set_shadow_generator(None)
          }
        None => ()
      }
      dispose_shadow_generator(sg)
    }
    SceneEntity::Mesh(mesh) => {
      let mut index = -1
      for i in 0..<scene.meshes.length() {
        if scene.meshes[i].entity_id == mesh.entity_id {
          index = i
        }
      }
      if index >= 0 {
        let _ = scene.meshes.remove(index)
      }
      for task in scene.frame_graph.tasks {
        task.remove_mesh(mesh)
      }
      let old_len = mesh.scene_ids.length()
      let kept : Array[Int32] = []
      for sid in mesh.scene_ids {
        if sid != scene.id {
          kept.push(sid)
        }
      }
      mesh.scene_ids.clear()
      for sid in kept {
        mesh.scene_ids.push(sid)
      }
      let was_owned = old_len != kept.length()
      if (was_owned && kept.length() == 0) || old_len == 0 {
        mesh.release_gpu(scene.surface.engine)
      }
    }
    SceneEntity::Light(light) => {
      let mut index = -1
      for i in 0..<scene.lights.length() {
        if scene.lights[i].id() == light.id() {
          index = i
        }
      }
      if index >= 0 {
        let _ = scene.lights.remove(index)
      }
      match light.shadow_generator() {
        Some(sg) => {
          light.set_shadow_generator(None)
          let mut gi = -1
          for i in 0..<scene.shadow_generators.length() {
            if scene.shadow_generators[i].id == sg.id {
              gi = i
            }
          }
          if gi >= 0 {
            let _ = scene.shadow_generators.remove(gi)
          }
          dispose_shadow_generator(sg)
        }
        None => ()
      }
    }
    SceneEntity::Camera(camera) =>
      match scene.camera {
        Some(current) => if current.id == camera.id { scene.camera = None }
        None => ()
      }
    SceneEntity::Transform(_) => ()
  }
  match entity {
    SceneEntity::Transform(node) => node.set_parent(None)
    SceneEntity::Mesh(mesh) => mesh.set_parent(None)
    SceneEntity::Light(light) => light.as_node().set_parent(None)
    SceneEntity::Camera(camera) => camera.set_parent(None)
    SceneEntity::Container(_) => ()
    SceneEntity::Shadow(_) => ()
  }
  let children = entity_children(entity).copy()
  for child in children {
    remove_from_scene(scene, child.as_entity())
  }
}

///|
/// Register a callback to run before each rendered frame.
pub fn on_before_render(scene : SceneContext, cb : (Double) -> Unit) -> Unit {
  // Upstream uses `unshift`: the most recently registered callback runs first.
  scene.before_render.insert(0, cb)
}

///|
/// Remove a callback previously registered with `on_before_render` (used by
/// `web.attach_control` to detach its per-frame inertia hook on cleanup).
pub fn SceneContext::remove_before_render(
  self : SceneContext,
  cb : (Double) -> Unit,
) -> Unit {
  let mut index = -1
  for i in 0..<self.before_render.length() {
    if physical_equal(self.before_render[i], cb) {
      index = i
    }
  }
  if index >= 0 {
    let _ = self.before_render.remove(index)
  }
}

///|
/// Removes a previously-registered scene from its surface without disposing
/// its resources. Idempotent.
pub fn unregister_scene(scene : SceneContext) -> Unit {
  if !scene.registered {
    return
  }
  scene.registered = false
  let mut index = -1
  for i in 0..<scene.surface.contexts.length() {
    if scene.surface.contexts[i].id() == scene.id {
      index = i
    }
  }
  if index >= 0 {
    let _ = scene.surface.contexts.remove(index)
  }
}

///|
/// Registers a callback to run when `dispose_scene` is called. The returned
/// function removes only this registration and is idempotent.
pub fn on_scene_dispose(
  scene : SceneContext,
  callback : () -> Unit,
) -> () -> Unit {
  let id = scene.next_dispose_callback_id
  scene.next_dispose_callback_id = id + 1
  if !scene.disposed {
    scene.dispose_callbacks.push((id, callback))
  }
  fn() {
    let mut index = -1
    for i in 0..<scene.dispose_callbacks.length() {
      if scene.dispose_callbacks[i].0 == id {
        index = i
      }
    }
    if index >= 0 {
      let _ = scene.dispose_callbacks.remove(index)
    }
  }
}

///|
/// Registers a scene with its surface. Builds renderables/material groups,
/// waits for task preload hooks, records the frame graph (precompiling the
/// current material variants) and finally adds the scene to the surface's
/// render list. Idempotent; callers arriving during an in-flight registration
/// share its completion. Disposed scenes stay retired.
pub fn register_scene(
  scene : SceneContext,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  if scene.disposed || scene.registered {
    on_done()
    return
  }
  if scene.registering {
    scene.registration_waiters.push({ on_done, on_error, })
    return
  }
  scene.registering = true
  scene.registration_waiters.push({ on_done, on_error, })
  scene.run_deferred_builders()
  scene.sync_renderables(force_selection=scene.built)
  scene.frame_graph.preload(
    on_done=fn() {
      scene.registering = false
      if !scene.disposed && !scene.registered {
        scene.frame_graph.build()
        scene.built = true
        scene.registered = true
        scene.surface.contexts.push(RenderingContext::Scene(scene))
      }
      let waiters = scene.registration_waiters.copy()
      scene.registration_waiters.clear()
      complete_registration_waiters(waiters, None)
    },
    on_error=fn(err) {
      scene.registering = false
      let waiters = scene.registration_waiters.copy()
      scene.registration_waiters.clear()
      complete_registration_waiters(waiters, Some(err))
    },
  )
}

///|
/// Register a scene and install the scene-owned shadow frame-graph task.
pub fn register_scene_with_shadow_support(
  scene : SceneContext,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  ensure_shadow_task(scene)
  register_scene(scene, on_done~, on_error~)
}

///|
/// Rebuilds all Standard/PBR renderables and frame-graph draw bindings from
/// the current light/shadow topology. No-op before the initial build.
pub fn rebuild_scene_renderables(
  scene : SceneContext,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  let _ = on_error
  if !scene.built || scene.disposed {
    on_done()
    return
  }
  scene.sync_renderables(force_selection=true)
  for renderable in scene.renderables {
    apply_material_to_renderable(
      renderable,
      renderable.material,
      scene~,
      recompute_selection=true,
    )
  }
  if scene.registered {
    scene.frame_graph.build()
  }
  on_done()
}

///|
/// Options for `rebuild_material`.
pub(all) struct RebuildMaterialOptions {
  rebuild_frame_graph : Bool?
}

///|
/// Rebuilds the material renderables matching `material` after its feature or
/// build-time state changed. UBO-only changes use `mark_material_ubo_dirty`
/// instead. Keeps the `raise MoonbabyError` signature for future async/rebuild
/// failures even though no failure path exists in the S4 synchronous scope.
#warnings("-unused_error_type")
pub fn rebuild_material(
  scene : SceneContext,
  material : @material.Material,
  options? : RebuildMaterialOptions,
) -> Unit raise MoonbabyError {
  @material.invalidate_material_features(material)
  mark_shadow_casters_dirty(scene, material)
  for renderable in scene.renderables {
    if @material.materials_equal(renderable.material, material) {
      apply_material_to_renderable(
        renderable,
        renderable.material,
        scene~,
        recompute_selection=true,
      )
    }
  }
  let rebuild_graph = match options {
    Some(opts) => opts.rebuild_frame_graph.unwrap_or(false)
    None => false
  }
  if rebuild_graph && !scene.disposed {
    scene.frame_graph.build()
  }
}

///|
/// Release all GPU resources owned by this scene.
pub fn dispose_scene(scene : SceneContext) -> Unit {
  if scene.disposed {
    return
  }
  scene.disposed = true
  unregister_scene(scene)
  let callbacks = scene.dispose_callbacks.copy()
  scene.dispose_callbacks.clear()
  for entry in callbacks {
    (entry.1)()
  }
  scene.dispose_frame_graph()
  for mesh in scene.meshes.copy() {
    let kept : Array[Int32] = []
    for sid in mesh.scene_ids {
      if sid != scene.id {
        kept.push(sid)
      }
    }
    let was_owned = kept.length() != mesh.scene_ids.length()
    mesh.scene_ids.clear()
    for sid in kept {
      mesh.scene_ids.push(sid)
    }
    if was_owned && kept.length() == 0 {
      mesh.release_gpu(scene.surface.engine)
    }
  }
  for f in scene.env_disposables {
    f()
  }
  scene.env_disposables.clear()
  let generators = scene_shadow_generators(scene)
  for sg in generators {
    dispose_shadow_generator(sg)
  }
  scene.shadow_generators.clear()
  scene.deferred_builders.clear()
  scene.clear_backgrounds()
  scene.environment = None
  scene.renderables.clear()
  scene.meshes.clear()
  scene.lights.clear()
  scene.animation_groups.clear()
  scene.before_render.clear()
  scene.camera = None
}

///|
/// Creates an ArcRotateCamera framed to fit all visible meshes and assigns it
/// to the scene.
pub fn create_default_camera(scene : SceneContext) -> ArcRotateCamera {
  let mut min_t : @math.Vec3Tuple = (
    @double.infinity, @double.infinity, @double.infinity,
  )
  let mut max_t : @math.Vec3Tuple = (
    @double.neg_infinity, @double.neg_infinity, @double.neg_infinity,
  )
  for mesh in scene.meshes {
    if !mesh.visible() {
      continue
    }
    match expand_mesh_world_bounds(mesh, min_t, max_t) {
      Some(bounds) => {
        min_t = bounds.0
        max_t = bounds.1
      }
      None => ()
    }
  }
  let min_x = min_t.0
  let min_y = min_t.1
  let min_z = min_t.2
  let max_x = max_t.0
  let max_y = max_t.1
  let max_z = max_t.2
  let sx = max_x - min_x
  let sy = max_y - min_y
  let sz = max_z - min_z
  let mut radius = (sx * sx + sy * sy + sz * sz).sqrt() * 1.5
  let mut center = @math.Vec3::{
    x: min_x + sx * 0.5,
    y: min_y + sy * 0.5,
    z: min_z + sz * 0.5,
  }
  if !radius.is_finite() || radius == 0.0 {
    radius = 1.0
    center = { x: 0.0, y: 0.0, z: 0.0, }
  }
  let camera = create_arc_rotate_camera(
    -(@cmath.PI / 2.0),
    @cmath.PI / 2.0,
    radius,
    center,
  )
  camera.set_near_plane(radius * 0.01)
  camera.set_far_plane(radius * 1.0e3)
  scene.camera = Some(camera)
  camera
}
