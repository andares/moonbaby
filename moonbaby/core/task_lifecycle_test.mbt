// Black-box tests for cross-cutting behaviours: light collections in the
// lights UBO, attachment rebuilds, render-task disposal and rendering-context
// lifecycle on the surface.

///|
test "lights UBO packs directional and hemispheric lights and caps at 16" {
  let f = fixture()
  let mesh = lit_mesh(f.engine, "box")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  for i in 0..<20 {
    @core.add_to_scene(
      f.scene,
      @core.SceneEntity::Light(
        @core.Light::Directional(
          @core.create_directional_light(
            { x: 0.0, y: -1.0, z: 0.0, },
            intensity=i.to_double(),
          ),
        ),
      ),
    )
  }
  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(
      @core.Light::Hemispheric(@core.create_hemispheric_light()),
    ),
  )
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.scene.lights.length(), 21)
  // count field (u32 at byte 0) of the 1040-byte lights UBO write equals 16.
  assert_true(
    f.mock
    .log()
    .contains(
      "queue_write_buffer(offset=0,data=1040,data_offset=none,size=none)|",
    ),
  )
  assert_eq(f.engine.draw_call_count, 1)
}

///|
test "light observables and Light union accessors" {
  let hemi = @core.create_hemispheric_light()
  hemi.direction.set(1.0, 2.0, 3.0)
  assert_eq(hemi.direction.z(), 3.0)
  let dir = @core.create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  dir.direction.set(0.0, 0.0, -1.0)
  assert_eq(dir.direction.z(), -1.0)
  let hemi_union = @core.Light::Hemispheric(hemi)
  let dir_union = @core.Light::Directional(dir)
  assert_eq(hemi_union.id(), hemi.id)
  assert_eq(dir_union.id(), dir.id)
  assert_true(hemi_union.id() != dir_union.id())
  assert_true(physical_equal(dir_union.state(), dir.state))
  assert_eq(hemi_union.as_node().name(), hemi.name())
}

///|
test "adding a mesh after rendering rebuilds per-mesh draw state" {
  let f = fixture()
  let first = lit_mesh(f.engine, "first")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(first))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let second = lit_mesh(f.engine, "second")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(second))
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 2)
  assert_true(count_of(f.mock.log(), "bind_group") >= 3)
  // Removing the first mesh leaves only the second.
  @core.remove_from_scene(f.scene, @core.SceneEntity::Mesh(first))
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
}

///|
test "a zero-sized render target is skipped for drawing" {
  let f = fixture()
  let rt = @core.create_render_target(@core.RenderTargetDescriptor::{
    lbl: Some("zero"),
    format: Some(@gpu.TextureFormat::Rgba8Unorm),
    d_format: Some(@gpu.TextureFormat::Depth24Plus),
    depth_clear_value: None,
    depth_compare: None,
    samples: 1,
    size: @core.RenderTargetSize::Pixels(0, 10),
  })
  let task = @core.create_render_task(
    @core.RenderTaskConfig::{
      name: "zero",
      rt,
      rst: None,
      clr_color: None,
      clr: None,
      depth_clear: None,
      cam: None,
    },
    f.engine,
    f.scene,
  )
  f.scene.frame_graph.dispose()
  let target : &@core.TaskTarget = f.scene
  let task_ref : &@core.Task = task
  @core.add_task(target, task_ref)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 0)
  assert_eq(rt.built, false)
  task.dispose()
  @core.dispose_render_target(Some(rt))
}

///|
test "disposing a recorded render task releases pipelines, buffers and targets" {
  let f = fixture()
  let mesh = lit_mesh(f.engine, "box")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  let rt = offscreen_target(true, samples=1)
  let rst = @core.create_render_target(@core.RenderTargetDescriptor::{
    lbl: Some("rst"),
    format: Some(@gpu.TextureFormat::Rgba8Unorm),
    d_format: None,
    depth_clear_value: None,
    depth_compare: None,
    samples: 1,
    size: @core.RenderTargetSize::Pixels(16, 8),
  })
  let task = @core.create_render_task(
    @core.RenderTaskConfig::{
      name: "disposable",
      rt,
      rst: Some(rst),
      clr_color: None,
      clr: None,
      depth_clear: None,
      cam: None,
    },
    f.engine,
    f.scene,
  )
  assert_true(task.task_id() >= 0)
  f.scene.frame_graph.dispose()
  let target : &@core.TaskTarget = f.scene
  let task_ref : &@core.Task = task
  @core.add_task(target, task_ref)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  task.record()
  let destroys_before = f.mock.log().split("buffer_destroy|").count()
  task.dispose()
  assert_eq(f.mock.log().split("buffer_destroy|").count(), destroys_before)
  @core.drain_gpu_retirements(f.engine)
  assert_true(f.mock.log().split("buffer_destroy|").count() > destroys_before)
  // Disposing again is safe even though the task has no GPU resources now.
  task.dispose()
  // Re-registering the frame graph rebuilds the task on the next frame.
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
  task.dispose()
  @core.drain_gpu_retirements(f.engine)
}

///|
test "rendering contexts report clear colour and dispose through the surface list" {
  let f = fixture()
  register_scene_ready(f.scene)
  let fg = @core.create_frame_graph_context(f.engine.surfaces[0], options=@core.FrameGraphContextOptions::{
    name: None,
    clear_color: Some(@gpu.Color::new(0.5, 0.5, 0.5, a=1.0)),
    update: None,
  })
  @core.register_frame_graph_context(fg)
  let contexts = f.engine.surfaces[0].contexts
  assert_eq(contexts.length(), 2)
  assert_eq(contexts[0].id(), f.scene.id)
  assert_eq(contexts[0].clear_color().r, 0.2)
  assert_eq(contexts[1].clear_color().r, 0.5)
  contexts[0].dispose()
  assert_true(f.scene.default_render_task is None)
  contexts[1].dispose()
  assert_eq(fg.frame_graph.tasks.length(), 0)
}

///|
test "dispose_engine releases an active swapchain view and a capture staging buffer" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(64, 1)
  mock.set_mapped_bytes(Bytes::make(256, b'\x00'))
  let engine = make_engine(mock)
  register_noop_context(engine)
  @core.capture_screenshot(engine.surfaces[0], on_done=fn(_shot) { () }, on_error=fn(
    _err,
  ) {
    ()
  })
  @core.render_frame(engine, 16.0)
  let surface = engine.surfaces[0]
  assert_true(surface.frame_view is Some(_))
  assert_true(surface.capture_staging is Some(_))
  @core.dispose_engine(engine)
  assert_true(engine.disposed)
  assert_eq(engine.surfaces.length(), 0)
  assert_true(surface.frame_view is None)
  assert_true(surface.capture_staging is None)
  assert_eq(surface.capture_queue.length(), 0)
}
