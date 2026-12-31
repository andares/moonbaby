// White-box S7 coverage for light filters, mesh CPU geometry/accessors,
// scene shadow entity handling, lifecycle entry points, and task removal.

///|
fn s7_scene(engine : EngineContext) -> SceneContext {
  create_scene_context(engine.surfaces[0])
}

///|
fn s7_camera(scene : SceneContext) -> Unit {
  let camera = create_arc_rotate_camera(0.0, 1.0, 4.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  try! add_to_scene(scene, SceneEntity::Camera(camera))
}

///|
test "mesh cpu geometry lazy destride, ids and single disposal" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let raw = Bytes::make(3 * 24, b'\x00')
  let src_pos = InterleavedAttributeSource::{
    buffer_view_id: 1,
    data: raw,
    stride: 24L,
    offset: 0L,
    vertex_count: 3,
  }
  let src_norm = InterleavedAttributeSource::{
    buffer_view_id: 1,
    data: raw,
    stride: 24L,
    offset: 12L,
    vertex_count: 3,
  }
  let src_uv = InterleavedAttributeSource::{
    buffer_view_id: 1,
    data: raw,
    stride: 24L,
    offset: 20L,
    vertex_count: 2,
  }
  let spec = MeshGeometrySpec::{
    positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: None,
    uvs: [],
    uvs2: None,
    colors: None,
    indices: [0, 1, 2],
    index_format: @gpu.IndexFormat::Uint16,
    interleave_position: Some(src_pos),
    interleave_normal: Some(src_norm),
    interleave_uv: Some(src_uv),
  }
  let geom = create_mesh_geometry(engine, "cpu-geom", spec)
  let mesh = create_mesh_with_geometry("cpu-mesh", geom)
  assert_eq(mesh.cpu_vertex_count(), 3)
  assert_eq(mesh.cpu_indices().length(), 3)
  let p1 = mesh.cpu_positions().unwrap()
  let p2 = mesh.cpu_positions().unwrap()
  assert_eq(p1.length(), 9)
  assert_true(physical_equal(p1, p2))
  let n1 = mesh.cpu_normals().unwrap()
  assert_eq(n1.length(), 9)
  assert_eq(mesh.cpu_uvs().unwrap().length(), 4)
  assert_eq(mesh.cpu_uvs().unwrap().length(), 4)
  // Tight sources are returned directly and missing sources return None.
  let tight = create_mesh_from_data(
    engine,
    "tight",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
  )
  assert_true(tight.cpu_positions() is Some(_))
  assert_true(tight.cpu_normals() is Some(_))
  assert_true(tight.cpu_uvs() is None)
  // Empty arrays in a tight geometry produce None CPU views.
  let spec2 = MeshGeometrySpec::{
    positions: [],
    normals: [],
    tangents: None,
    uvs: [],
    uvs2: None,
    colors: None,
    indices: [0],
    index_format: @gpu.IndexFormat::Uint16,
    interleave_position: None,
    interleave_normal: None,
    interleave_uv: None,
  }
  let geom2 = create_mesh_geometry(engine, "empty-cpu", spec2)
  let empty = create_mesh_with_geometry("empty-cpu", geom2)
  assert_true(empty.cpu_positions() is None)
  assert_true(empty.cpu_normals() is None)
  assert_true(empty.cpu_uvs() is None)

  assert_true(mesh.get_id() is None)
  mesh.set_id(Some("my-id"))
  assert_eq(mesh.get_id().unwrap(), "my-id")
  assert_false(mesh.receive_shadows())
  mesh.set_receive_shadows(true)
  assert_true(mesh.receive_shadows())
  assert_true(mesh.pickable())
  mesh.set_pickable(false)
  assert_false(mesh.pickable())

  dispose_mesh_gpu(mesh)
  dispose_mesh_gpu(mesh)
  let loader_mesh = s6_tri_mesh(engine)
  release_mesh_gpu_for_loader(loader_mesh, engine)
  assert_true(loader_mesh.disposed)
  flush_gpu_retirements(engine)
  assert_true(mesh.disposed)
  // ensure_thin_instance_gpu covers absent and present thin state.
  assert_true(ensure_thin_instance_gpu(tight) is None)
  let mats = FixedArray::make(16, 0.0)
  let ident = @math.create_identity_mat4()
  for i in 0..<16 {
    mats[i] = ident[i]
  }
  try! set_thin_instances(tight, mats, 1)
  set_thin_instance_colors(tight, [1.0, 1.0, 1.0, 1.0])
  assert_true(ensure_thin_instance_gpu(tight) is Some(_))
  let no_color = s6_tri_mesh(engine)
  try! set_thin_instances(no_color, mats, 1)
  assert_true(ensure_thin_instance_gpu(no_color) is Some(_))
}

///|
test "light filters truth table, wrappers and versions" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  let m_a = s6_tri_mesh(engine)
  m_a.set_name("a")
  m_a.set_id(Some("id-a"))
  let m_b = s6_tri_mesh(engine)
  m_b.set_name("b")
  m_b.set_id(Some("id-b"))
  let m_none = s6_tri_mesh(engine)
  m_none.set_name("none")
  let h = create_hemispheric_light()
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let p = create_point_light({ x: 0.0, y: 1.0, z: 0.0, })
  let s = create_spot_light(
    { x: 0.0, y: 3.0, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    1.0,
    2.0,
  )
  // Exercise each concrete setter/getter and enum wrappers.
  let vh0 = h.light_version()
  h.set_included_only_meshes(Some([m_a]))
  h.set_excluded_meshes(Some([m_b]))
  h.set_included_only_mesh_ids(Some(["id-a"]))
  h.set_excluded_mesh_ids(Some(["id-b"]))
  assert_true(h.included_only_meshes() is Some(_))
  assert_true(h.excluded_meshes() is Some(_))
  assert_true(h.included_only_mesh_ids() is Some(_))
  assert_true(h.excluded_mesh_ids() is Some(_))
  assert_true(h.light_version() != vh0)
  h.set_shadow_generator(None)
  assert_true(h.shadow_generator() is None)

  let vd0 = d.light_version()
  d.set_included_only_meshes(Some([m_a]))
  d.set_excluded_meshes(Some([m_b]))
  d.set_included_only_mesh_ids(Some(["id-a"]))
  d.set_excluded_mesh_ids(Some(["id-b"]))
  assert_true(d.included_only_meshes() is Some(_))
  assert_true(d.excluded_meshes() is Some(_))
  assert_true(d.included_only_mesh_ids() is Some(_))
  assert_true(d.excluded_mesh_ids() is Some(_))
  assert_true(d.light_version() != vd0)
  let dg = create_pcf_directional_shadow_generator(engine, d)
  d.set_shadow_generator(Some(dg))
  assert_true(d.shadow_generator() is Some(_))
  let dg2 = create_esm_directional_shadow_generator(engine, d)
  d.set_shadow_generator(Some(dg2))
  assert_true(d.shadow_generator() is Some(_))
  d.set_shadow_generator(None)

  let vp0 = p.light_version()
  p.set_included_only_meshes(Some([m_a]))
  p.set_excluded_meshes(Some([m_b]))
  p.set_included_only_mesh_ids(Some(["id-a"]))
  p.set_excluded_mesh_ids(Some(["id-b"]))
  assert_true(p.included_only_meshes() is Some(_))
  assert_true(p.excluded_meshes() is Some(_))
  assert_true(p.included_only_mesh_ids() is Some(_))
  assert_true(p.excluded_mesh_ids() is Some(_))
  assert_true(p.light_version() != vp0)
  p.set_shadow_generator(None)
  assert_true(p.shadow_generator() is None)

  let vs0 = s.light_version()
  s.set_included_only_meshes(Some([m_a]))
  s.set_excluded_meshes(Some([m_b]))
  s.set_included_only_mesh_ids(Some(["id-a"]))
  s.set_excluded_mesh_ids(Some(["id-b"]))
  assert_true(s.included_only_meshes() is Some(_))
  assert_true(s.excluded_meshes() is Some(_))
  assert_true(s.included_only_mesh_ids() is Some(_))
  assert_true(s.excluded_mesh_ids() is Some(_))
  assert_true(s.light_version() != vs0)
  s.set_shadow_generator(None)
  assert_true(s.shadow_generator() is None)

  // Enum wrappers.
  let le : Light = Light::Directional(d)
  le.set_shadow_generator(None)
  assert_true(le.shadow_generator() is None)
  le.set_included_only_meshes(Some([m_a]))
  le.set_excluded_meshes(Some([m_b]))
  le.set_included_only_mesh_ids(Some(["id-a"]))
  le.set_excluded_mesh_ids(Some(["id-b"]))
  assert_true(le.included_only_meshes() is Some(_))
  assert_true(le.excluded_meshes() is Some(_))
  assert_true(le.included_only_mesh_ids() is Some(_))
  assert_true(le.excluded_mesh_ids() is Some(_))

  // truth table
  let base_hemi : Light = Light::Hemispheric(h)
  h.set_included_only_meshes(None)
  h.set_excluded_meshes(None)
  h.set_included_only_mesh_ids(None)
  h.set_excluded_mesh_ids(None)
  assert_true(light_affects_mesh(base_hemi, m_a))
  h.set_included_only_meshes(Some([]))
  assert_true(light_affects_mesh(base_hemi, m_a))
  h.set_included_only_meshes(Some([m_a]))
  assert_true(light_affects_mesh(base_hemi, m_a))
  assert_false(light_affects_mesh(base_hemi, m_b))
  h.set_excluded_meshes(Some([m_a]))
  assert_false(light_affects_mesh(base_hemi, m_a))
  h.set_included_only_meshes(None)
  h.set_excluded_meshes(None)
  h.set_included_only_mesh_ids(Some(["id-a"]))
  assert_true(light_affects_mesh(base_hemi, m_a))
  assert_false(light_affects_mesh(base_hemi, m_b))
  assert_false(light_affects_mesh(base_hemi, m_none))
  h.set_included_only_mesh_ids(Some([]))
  assert_true(light_affects_mesh(base_hemi, m_a))
  h.set_included_only_mesh_ids(None)
  h.set_excluded_mesh_ids(Some(["id-b"]))
  assert_false(light_affects_mesh(base_hemi, m_b))
  assert_true(light_affects_mesh(base_hemi, m_a))
  assert_true(light_affects_mesh(base_hemi, m_none))
  h.set_excluded_mesh_ids(None)
  assert_true(light_affects_mesh(base_hemi, m_a))

  // mesh_light_indices honors filters and max lights.
  h.set_excluded_meshes(Some([m_b]))
  scene.lights.push(base_hemi)
  let light2 : Light = Light::Directional(d)
  light2.set_included_only_meshes(None)
  light2.set_excluded_meshes(None)
  light2.set_included_only_mesh_ids(None)
  light2.set_excluded_mesh_ids(None)
  light2.set_included_only_meshes(Some([m_b]))
  scene.lights.push(light2)
  let sel_a = mesh_light_indices(scene, m_a)
  assert_eq(sel_a.length(), 1)
  assert_eq(sel_a[0], 0)
  let sel_b = mesh_light_indices(scene, m_b)
  assert_eq(sel_b.length(), 1)
  assert_eq(sel_b[0], 1)
  // cleanup generators created above
  dispose_shadow_generator(dg)
  dispose_shadow_generator(dg2)
  let _ = s
  let _ = p
  let _ = m_none
}

///|
test "scene shadow entity add/remove, light removal and dispose callbacks" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let sg = create_pcf_directional_shadow_generator(engine, d)
  d.set_shadow_generator(Some(sg))
  add_to_scene(scene, SceneEntity::Light(Light::Directional(d)))
  add_to_scene(scene, SceneEntity::Shadow(sg))
  add_to_scene(scene, SceneEntity::Shadow(sg))
  assert_eq(scene.shadow_generators.length(), 1)
  assert_eq(entity_children(SceneEntity::Shadow(sg)).length(), 0)
  // Light removal detaches and disposes its generator.
  remove_from_scene(scene, SceneEntity::Light(Light::Directional(d)))
  assert_eq(scene.shadow_generators.length(), 0)
  assert_true(d.shadow_generator() is None)

  let sg2 = create_pcf_directional_shadow_generator(engine, d)
  d.set_shadow_generator(Some(sg2))
  add_to_scene(scene, SceneEntity::Shadow(sg2))
  remove_from_scene(scene, SceneEntity::Shadow(sg2))
  assert_eq(scene.shadow_generators.length(), 0)
  assert_true(d.shadow_generator() is None)
  // Shadow without attached light generator.
  let sg3 = create_pcf_directional_shadow_generator(engine, d)
  add_to_scene(scene, SceneEntity::Shadow(sg3))
  remove_from_scene(scene, SceneEntity::Shadow(sg3))
  // Container shadow entity branch in asset container traversal.
  let cont = AssetContainer::{
    entities: [SceneEntity::Shadow(sg3)],
    animation_groups: [],
  }
  assert_eq(get_container_meshes(cont).length(), 0)

  // Rebuild before registration is a no-op callback.
  let rebuilt = Ref::{ val: false, }
  rebuild_scene_renderables(scene, on_done=fn() { rebuilt.val = true }, on_error=fn(
    _,
  ) {
    ()
  })
  assert_true(rebuilt.val)
  // Dispose callbacks: snapshot-once, unsubscribe one, idempotent dispose.
  let count = Ref::{ val: 0, }
  let unsub = on_scene_dispose(scene, fn() { count.val = count.val + 1 })
  let _ = on_scene_dispose(scene, fn() { count.val = count.val + 10 })
  unsub()
  unsub()
  dispose_scene(scene)
  dispose_scene(scene)
  assert_eq(count.val, 10)
  // Register callback after dispose is not invoked.
  let _ = on_scene_dispose(scene, fn() { count.val = count.val + 100 })
  assert_eq(count.val, 10)

  // Scene with a shadow generator disposed through dispose_scene.
  let scene2 = s7_scene(engine)
  let d2 = create_spot_light(
    { x: 0.0, y: 3.0, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    1.0,
    2.0,
  )
  let sg4 = create_pcf_spotlight_shadow_generator(engine, d2)
  d2.set_shadow_generator(Some(sg4))
  add_to_scene(scene2, SceneEntity::Light(Light::Spot(d2)))
  add_to_scene(scene2, SceneEntity::Shadow(sg4))
  dispose_scene(scene2)
  assert_true(sg4.resources_disposed)
}

///|
test "engine microtask scheduling immediate and deferred" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let events : Array[Int32] = []
  schedule_engine_microtask(engine, fn() { events.push(1) })
  assert_eq(events.length(), 1)
  let queued : Array[() -> Unit] = []
  set_engine_microtask(engine, fn(cb) { queued.push(cb) })
  schedule_engine_microtask(engine, fn() { events.push(2) })
  assert_eq(events.length(), 1)
  queued[0]()
  assert_eq(events.length(), 2)
}

///|
test "lifecycle remove/wait APIs and retirement loop branches" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  let mesh = s6_tri_mesh(engine)
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  add_to_scene(scene, SceneEntity::Mesh(mesh))
  s7_camera(scene)
  register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  let task = scene.default_render_task.unwrap()
  add_mesh_to_task(task, mesh)
  render_frame(engine, 16.0)
  assert_true(task.explicit_renderables.length() == 1)
  remove_mesh_from_task(task, mesh)
  assert_eq(task.explicit_renderables.length(), 0)
  remove_mesh_from_task(task, mesh)
  let other_excluded = s6_tri_mesh(engine)
  remove_mesh_from_task(task, other_excluded)
  add_mesh_to_task(task, mesh)
  assert_true(task.excluded_mesh_ids.contains(other_excluded.entity_id))
  render_frame(engine, 16.0)
  assert_eq(task.draws.length(), 1)
  remove_meshes_from_task(task, [mesh, mesh])
  assert_eq(task.explicit_meshes.length(), 0)
  render_frame(engine, 16.0)
  render_frame(engine, 16.0)
  assert_eq(task.draws.length(), 0)
  // disposed errors
  task.disposed = true
  assert_true(s6_raises(() => remove_mesh_from_task(task, mesh), "disposed"))
  assert_true(
    s6_raises(() => remove_meshes_from_task(task, [mesh]), "disposed"),
  )
  task.disposed = false

  // wait_for_gpu_idle success and error
  let idle = Ref::{ val: false, }
  wait_for_gpu_idle(engine, on_done=fn() { idle.val = true }, on_error=fn(_) {
    ()
  })
  assert_true(idle.val)
  let mock_err = @mock.MockBackend::new()
  mock_err.set_on_submitted_work_done(@mock.MockOutcome::Error("boom"))
  let engine_err = s6_engine(mock_err)
  let idle_err = Ref::{ val: false, }
  wait_for_gpu_idle(engine_err, on_done=fn() { () }, on_error=fn(e) {
    idle_err.val = decode_error(e).contains("boom")
  })
  assert_true(idle_err.val)

  // wait_for_gpu_resource_retirements without scheduler and with retirements.
  let done = Ref::{ val: 0, }
  wait_for_gpu_resource_retirements(
    engine,
    on_done=fn() { done.val = done.val + 1 },
    on_error=fn(_) { () },
  )
  assert_eq(done.val, 1)
  let retired = Ref::{ val: 0, }
  retire_gpu_resource(engine, fn() { retired.val = retired.val + 1 })
  wait_for_gpu_resource_retirements(
    engine,
    on_done=fn() { done.val = done.val + 1 },
    on_error=fn(_) { () },
  )
  assert_eq(retired.val, 1)
  assert_eq(done.val, 2)
  // Deferred scheduler with a still-retiring batch that errors on fence.
  let queued : Array[() -> Unit] = []
  set_engine_microtask(engine_err, fn(cb) { queued.push(cb) })
  retire_gpu_resource(engine_err, fn() { () })
  let err_cb = Ref::{ val: false, }
  wait_for_gpu_resource_retirements(engine_err, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    err_cb.val = decode_error(e).contains("boom")
  })
  assert_eq(queued.length(), 1)
  queued[0]()
  assert_true(err_cb.val)
  drain_gpu_retirements(engine_err)
}

///|
priv struct S7NoopTask {
  id : Int32
  engine : EngineContext
}

///|
impl Task for S7NoopTask with fn task_id(self) -> Int32 {
  self.id
}

///|
impl Task for S7NoopTask with fn name(self) -> String {
  let _ = self
  "s7-noop"
}

///|
impl Task for S7NoopTask with fn engine(self) -> EngineContext {
  self.engine
}

///|
impl Task for S7NoopTask with fn scene(self) -> SceneContext? {
  let _ = self
  None
}

///|
impl Task for S7NoopTask with fn record(self) -> Unit {
  let _ = self
}

///|
impl Task for S7NoopTask with fn dispose(self) -> Unit {
  let _ = self
}

///|
test "default task remove_mesh hook is a no-op and render task handles shadow/stale draws" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let mesh = s6_tri_mesh(engine)
  let noop = S7NoopTask::{ id: 99, engine, }
  let task_ref : &Task = noop
  task_ref.remove_mesh(mesh)
  // Render with a shadow receiver, then remove it so shadow bind group draw
  // resources are retired, and force a stale draw through direct mesh removal.
  let scene = s7_scene(engine)
  let std = mesh
  std.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  std.set_receive_shadows(true)
  add_to_scene(scene, SceneEntity::Mesh(std))
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  d.position().set(0.0, 10.0, 0.0)
  let sg = create_pcf_directional_shadow_generator(engine, d)
  d.set_shadow_generator(Some(sg))
  add_to_scene(scene, SceneEntity::Light(Light::Directional(d)))
  add_to_scene(scene, SceneEntity::Shadow(sg))
  set_shadow_task_caster_meshes(sg, [std])
  s7_camera(scene)
  register_scene_with_shadow_support(scene, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  let rt = scene.default_render_task.unwrap()
  // Remove through task hook -> retire draw with shadow_bind_group.
  rt.remove_mesh_internal(std)
  flush_gpu_retirements(engine)
  // Re-add for stale draw branch: render, then clear scene meshes directly.
  add_to_scene(scene, SceneEntity::Mesh(std))
  render_frame(engine, 16.0)
  scene.meshes.clear()
  render_frame(engine, 16.0)
  // Dispose task with a shadow variant releases shadow layout.
  let rt2 = scene.default_render_task.unwrap()
  rt2.dispose()
}

///|
test "selection change detection in sync_renderable_list" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  let mesh = s6_tri_mesh(engine)
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  add_to_scene(scene, SceneEntity::Mesh(mesh))
  let h = create_hemispheric_light()
  add_to_scene(scene, SceneEntity::Light(Light::Hemispheric(h)))
  s7_camera(scene)
  let seq : Ref[Int32] = { val: 0, }
  let r1 = sync_renderable_list([], [mesh], seq, scene~)
  assert_eq(r1[0].light_indices.length(), 1)
  // Changing the filter list shrinks selection -> selection_changed branch.
  let other = s6_tri_mesh(engine)
  h.set_included_only_meshes(Some([other]))
  let r2 = sync_renderable_list(r1, [mesh], seq, scene~, force_selection=true)
  assert_eq(r2[0].light_indices.length(), 0)
  // A light with no generator covers None branch in shadow slot collection.
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  add_to_scene(scene, SceneEntity::Light(Light::Directional(d)))
  mesh.set_receive_shadows(true)
  let r3 = sync_renderable_list(r2, [mesh], seq, scene~, force_selection=true)
  assert_eq(r3[0].shadow_slots.length(), 0)
  // Without scene, selection is empty.
  let r4 = sync_renderable_list(r3, [mesh], seq, force_selection=true)
  assert_eq(r4[0].light_indices.length(), 0)
}

///|
test "small branch coverage: uniforms cap, shadow slot kinds, task removal, environment builder" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  // write_mesh_ubo with more light indices than max_lights.
  let queue = engine.device.queue()
  let buffer = engine.device.create_buffer(
    @gpu.BufferDescriptor::new(
      144L,
      @gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
      label="s7-ubo",
    ),
  )
  let many : Array[Int32] = []
  for i in 0..<20 {
    many.push(i)
  }
  write_mesh_ubo(queue, buffer, @math.create_identity_mat4(), many)
  buffer.destroy()
  // Renderable shadow slots for all three generator kinds + single light type.
  let receiver = s6_tri_mesh(engine)
  receiver.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  receiver.set_receive_shadows(true)
  add_to_scene(scene, SceneEntity::Mesh(receiver))
  let dl = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let pl = create_point_light({ x: 0.0, y: 1.0, z: 0.0, })
  let sl = create_spot_light(
    { x: 0.0, y: 3.0, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    1.0,
    2.0,
  )
  let esm = create_esm_directional_shadow_generator(engine, dl)
  let omni = create_pcf_point_light_shadow_generator(engine, pl)
  let pcf = create_pcf_spotlight_shadow_generator(engine, sl)
  dl.set_shadow_generator(Some(esm))
  pl.set_shadow_generator(Some(omni))
  sl.set_shadow_generator(Some(pcf))
  add_to_scene(scene, SceneEntity::Light(Light::Directional(dl)))
  add_to_scene(scene, SceneEntity::Light(Light::Point(pl)))
  add_to_scene(scene, SceneEntity::Light(Light::Spot(sl)))
  add_to_scene(scene, SceneEntity::Shadow(esm))
  add_to_scene(scene, SceneEntity::Shadow(omni))
  add_to_scene(scene, SceneEntity::Shadow(pcf))
  s7_camera(scene)
  let seq : Ref[Int32] = { val: 0, }
  let rs = sync_renderable_list([], [receiver], seq, scene~)
  assert_eq(rs[0].shadow_slots.length(), 3)
  // Change selection while keeping length 1 by swapping which light affects the mesh.
  let scene2 = s7_scene(engine)
  let m2 = s6_tri_mesh(engine)
  m2.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  add_to_scene(scene2, SceneEntity::Mesh(m2))
  let l0 = create_hemispheric_light()
  let l1 = create_hemispheric_light()
  l0.set_included_only_meshes(Some([m2]))
  l1.set_included_only_meshes(Some([m2]))
  add_to_scene(scene2, SceneEntity::Light(Light::Hemispheric(l0)))
  add_to_scene(scene2, SceneEntity::Light(Light::Hemispheric(l1)))
  s7_camera(scene2)
  let seq2 : Ref[Int32] = { val: 0, }
  let r0 = sync_renderable_list([], [m2], seq2, scene=scene2)
  assert_eq(r0[0].light_indices.length(), 2)
  // Filter l1 out -> selected list shrinks; then swap filter so [0] -> [1]? Simpler
  // cover selection_changed by changing which single light is selected.
  let l2 = create_hemispheric_light()
  l2.set_included_only_meshes(Some([m2]))
  l0.set_included_only_meshes(Some([]))
  l0.set_excluded_meshes(Some([m2]))
  l1.set_included_only_meshes(Some([]))
  l1.set_excluded_meshes(Some([m2]))
  add_to_scene(scene2, SceneEntity::Light(Light::Hemispheric(l2)))
  let r1 = sync_renderable_list(
    r0,
    [m2],
    seq2,
    scene=scene2,
    force_selection=true,
  )
  assert_eq(r1[0].light_indices.length(), 1)
  assert_eq(r1[0].light_indices[0], 2)
  // Same-length selection changes one element: force_selection recomputes by comparing values.
  let scene3 = s7_scene(engine)
  let m3 = s6_tri_mesh(engine)
  m3.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  add_to_scene(scene3, SceneEntity::Mesh(m3))
  let la = create_hemispheric_light()
  let lb = create_hemispheric_light()
  la.set_included_only_meshes(Some([m3]))
  lb.set_excluded_meshes(Some([m3]))
  add_to_scene(scene3, SceneEntity::Light(Light::Hemispheric(la)))
  add_to_scene(scene3, SceneEntity::Light(Light::Hemispheric(lb)))
  s7_camera(scene3)
  let seq3 : Ref[Int32] = { val: 0, }
  let rv1 = sync_renderable_list([], [m3], seq3, scene=scene3)
  assert_eq(rv1[0].light_indices.length(), 1)
  assert_eq(rv1[0].light_indices[0], 0)
  la.set_excluded_meshes(Some([m3]))
  lb.set_excluded_meshes(None)
  lb.set_included_only_meshes(Some([m3]))
  // First sync sees selection length change (0); use new renderable list via refresh recompute:
  let _ = sync_renderable_list(
    rv1,
    [m3],
    seq3,
    scene=scene3,
    force_selection=true,
  )
  let rv2 = sync_renderable_list([], [m3], seq3, scene=scene3)
  assert_eq(rv2[0].light_indices[0], 1)

  // render_task remove_mesh_internal on disposed task and non-matching entries.
  add_to_scene(scene, SceneEntity::Mesh(receiver))
  register_scene_with_shadow_support(scene, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  let rt = scene.default_render_task.unwrap()
  let other = s6_tri_mesh(engine)
  other.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  add_mesh_to_task(rt, other)
  add_mesh_to_task(rt, receiver)
  render_frame(engine, 16.0)
  rt.remove_mesh_internal(other)
  assert_eq(rt.explicit_meshes.length(), 1)
  assert_eq(rt.explicit_renderables.length(), 1)
  rt.disposed = true
  rt.remove_mesh_internal(receiver)
  rt.disposed = false
  // environment deferred builder stale generation and primary color setter.
  let ran = Ref::{ val: false, }
  scene2.add_environment_deferred_builder(fn() { ran.val = true })
  scene2.environment_generation = scene2.environment_generation + 1
  scene2.run_deferred_builders()
  assert_false(ran.val)
  let ran2 = Ref::{ val: false, }
  scene2.add_environment_deferred_builder(fn() { ran2.val = true })
  scene2.run_deferred_builders()
  assert_true(ran2.val)
  scene2.set_environment_primary_color(Some({ r: 1.0, g: 0.5, b: 0.25, }))
  scene2.set_environment_primary_color(None)
}

///|
test "nested retirement pushes re-enter wait loop through fence callback" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let nested = Ref::{ val: false, }
  retire_gpu_resource(engine, fn() {
    retire_gpu_resource(engine, fn() { nested.val = true })
  })
  let done = Ref::{ val: false, }
  wait_for_gpu_resource_retirements(engine, on_done=fn() { done.val = true }, on_error=fn(
    _,
  ) {
    ()
  })
  assert_true(nested.val)
  assert_true(done.val)
}

///|
test "re-register refreshes generator-only shadow topology" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  let mesh = s6_tri_mesh(engine)
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  mesh.set_receive_shadows(true)
  add_to_scene(scene, SceneEntity::Mesh(mesh))
  let light = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  add_to_scene(scene, SceneEntity::Light(Light::Directional(light)))
  s7_camera(scene)
  register_scene(scene, on_done=fn() { () }, on_error=fn(e) {
    abort(decode_error(e))
  })
  assert_eq(scene.renderables[0].shadow_slots.length(), 0)

  unregister_scene(scene)
  let sg = create_pcf_directional_shadow_generator(engine, light)
  light.set_shadow_generator(Some(sg))
  add_to_scene(scene, SceneEntity::Shadow(sg))
  register_scene_with_shadow_support(scene, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  assert_eq(scene.renderables[0].shadow_slots.length(), 1)

  unregister_scene(scene)
  remove_from_scene(scene, SceneEntity::Shadow(sg))
  register_scene_with_shadow_support(scene, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  assert_eq(scene.renderables[0].shadow_slots.length(), 0)
  dispose_scene(scene)
  drain_gpu_retirements(engine)
}

///|
test "retirement wait reclaims failed fence batches and drain reaches fixed point" {
  let mock = @mock.MockBackend::new()
  mock.set_on_submitted_work_done(@mock.MockOutcome::Error("first fence fails"))
  let engine = s6_engine(mock)
  let events : Array[Int32] = []
  retire_gpu_resource(engine, fn() { events.push(1) })
  flush_gpu_retirements(engine)
  assert_eq(events.length(), 0)
  assert_eq(engine.retiring.length(), 1)
  mock.set_on_submitted_work_done(@mock.MockOutcome::Ok)
  let done = Ref::{ val: false, }
  wait_for_gpu_resource_retirements(engine, on_done=fn() { done.val = true }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  assert_true(done.val)
  assert_eq(events, [1])
  assert_eq(engine.retiring.length(), 0)
  retire_gpu_resource(engine, fn() {
    events.push(2)
    retire_gpu_resource(engine, fn() { events.push(3) })
  })
  drain_gpu_retirements(engine)
  assert_eq(events, [1, 2, 3])
  assert_eq(engine.retirements.length(), 0)
  assert_eq(engine.retiring.length(), 0)
}
