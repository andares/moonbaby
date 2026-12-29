// Black-box tests for the render loop: frame recording, draw filtering,
// pipeline caching, attachment management and frame-graph contexts.

///|
fn count_of(log : String, needle : String) -> Int32 {
  log.split(needle).count() - 1
}

///|
struct Fixture {
  mock : @mock.MockBackend
  engine : @core.EngineContext
  scene : @core.SceneContext
}

///|
fn fixture(msaa_samples? : Int32) -> Fixture {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(8, 4)
  let engine = match msaa_samples {
    Some(samples) =>
      make_engine(mock, options=@core.SurfaceOptions::new(msaa_samples=samples))
    None => make_engine(mock)
  }
  let scene = @core.create_scene_context(engine.surfaces[0])
  { mock, engine, scene, }
}

///|
fn lit_mesh(engine : @core.EngineContext, name : String) -> @core.Mesh {
  let mesh = @core.create_box(engine)
  mesh.set_name(name)
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  mesh
}

///|
fn with_camera(scene : @core.SceneContext) -> Unit raise @core.MoonbabyError {
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 4.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
}

///|
test "render_frame records one pass and draws the scene meshes" {
  let f = fixture()
  let mesh = lit_mesh(f.engine, "box")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(
      @core.Light::Hemispheric(@core.create_hemispheric_light()),
    ),
  )
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
  let surface = f.engine.surfaces[0]
  assert_eq(surface.width, 8)
  assert_eq(surface.height, 4)
  assert_eq(surface.sc_rt.width, 8)
  assert_eq(surface.sc_rt.height, 4)
  assert_true(surface.sc_rt.built)
  let log = f.mock.log()
  assert_true(
    log.contains("create_shader_module(label=standard:0:0:1:hemispheric:16-vs"),
  )
  assert_true(log.contains("create_bind_group_layout(entries=2)|"))
  assert_true(count_of(log, "create_bind_group_layout(entries=2)|") >= 2)
  assert_true(log.contains("create_pipeline_layout(layouts=2)|"))
  assert_true(log.contains("create_texture(8x4,bgra8unorm,usage=16)|"))
  assert_true(log.contains("create_texture(8x4,depth24plus,usage=16)|"))
  assert_true(
    log.contains("begin_render_pass(label=scene,colors=1,load=clear)|"),
  )
  assert_true(log.contains("render_pass_set_bind_group(index=0,bound=yes"))
  assert_true(log.contains("render_pass_set_bind_group(index=1,bound=yes"))
  assert_true(log.contains("render_pass_set_vertex_buffer(slot=0"))
  assert_true(log.contains("render_pass_set_vertex_buffer(slot=1"))
  assert_true(log.contains("render_pass_set_index_buffer(format=uint32"))
  assert_true(log.contains("render_pass_draw_indexed(indices=36"))
  assert_true(log.contains("render_pass_end|"))
  assert_true(log.contains("command_encoder_finish|"))
  assert_true(log.contains("queue_submit(count=1)|"))
  assert_true(f.engine.current_encoder is None)
  assert_eq(count_of(log, "queue_write_buffer(offset=0,data=368"), 1)
  assert_eq(count_of(log, "queue_write_buffer(offset=0,data=1040"), 1)
  // 144 bytes: the box's index upload plus the per-mesh world UBO.
  assert_eq(count_of(log, "queue_write_buffer(offset=0,data=144"), 2)
  assert_eq(count_of(log, "queue_write_buffer(offset=0,data=96"), 1)
}

///|
test "render_frame skips hidden, disposed and material-less meshes" {
  let f = fixture()
  let visible = lit_mesh(f.engine, "visible")
  let hidden = lit_mesh(f.engine, "hidden")
  let without_material = @core.create_box(f.engine)
  let disposed = lit_mesh(f.engine, "disposed")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(visible))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(hidden))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(without_material))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(disposed))
  let hidden_node : &@core.SceneNode = hidden
  @core.set_mesh_visible(hidden_node, false)
  @core.remove_from_scene(f.scene, @core.SceneEntity::Mesh(disposed))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
  assert_eq(count_of(f.mock.log(), "render_pass_draw_indexed"), 1)
  // The disposed mesh's explicit re-add stays rejected.
  let mut raised = false
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(disposed)) catch {
    _ => raised = true
  }
  assert_true(raised)
}

///|
test "pipeline cache reuses pipelines and keys them by material flags" {
  let f = fixture()
  let first = lit_mesh(f.engine, "first")
  let second = lit_mesh(f.engine, "second")
  let unlit = lit_mesh(f.engine, "unlit")
  match unlit.material {
    Some(@material.Material::Standard(props)) => {
      props.disable_lighting = true
      props.back_face_culling = false
    }
    Some(@material.Material::Pbr(_)) => assert_true(false)
    None => assert_true(false)
  }
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(first))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(second))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(unlit))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 3)
  let log = f.mock.log()
  assert_eq(count_of(log, "create_render_pipeline("), 2)
  assert_true(
    log.contains("pipeline-standard:0:0:0::16-bgra8unorm:4:opaque:cull"),
  )
  assert_true(
    log.contains("pipeline-standard:16896:0:0::16-bgra8unorm:4:opaque:double"),
  )
  @core.render_frame(f.engine, 16.0)
  assert_eq(count_of(f.mock.log(), "create_render_pipeline("), 2)
  assert_eq(f.engine.draw_call_count, 3)
}

///|
test "single-sample surfaces render straight into the swapchain" {
  let f = fixture(msaa_samples=1)
  let mesh = lit_mesh(f.engine, "box")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  assert_eq(count_of(log, "create_texture(8x4,bgra8unorm"), 0)
  assert_eq(count_of(log, "create_texture(8x4,depth24plus"), 1)
  assert_true(
    log.contains("pipeline-standard:0:0:0::16-bgra8unorm:1:opaque:cull"),
  )
  assert_eq(f.engine.draw_call_count, 1)
}

///|
test "a scene without a camera still clears its target" {
  let f = fixture()
  let mesh = lit_mesh(f.engine, "box")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  assert_true(
    log.contains("begin_render_pass(label=scene,colors=1,load=clear)|"),
  )
  assert_true(log.contains("render_pass_end|"))
  assert_eq(count_of(log, "render_pass_draw_indexed"), 0)
  assert_eq(f.engine.draw_call_count, 0)
}

///|
test "a disabled render task skips the pass entirely" {
  let f = fixture()
  let mesh = lit_mesh(f.engine, "box")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  match f.scene.default_render_task {
    Some(task) => task.set_enabled(false)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  assert_eq(count_of(log, "begin_render_pass"), 0)
  assert_eq(f.engine.draw_call_count, 0)
  match f.scene.default_render_task {
    Some(task) => task.set_enabled(true)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  assert_eq(count_of(f.mock.log(), "begin_render_pass"), 1)
  assert_eq(f.engine.draw_call_count, 1)
}

///|
test "explicit task meshes render alongside the scene meshes" {
  let f = fixture()
  let scene_mesh = lit_mesh(f.engine, "scene")
  let explicit_mesh = lit_mesh(f.engine, "explicit")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(scene_mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  match f.scene.default_render_task {
    Some(task) => {
      @core.add_mesh_to_task(task, explicit_mesh)
      @core.add_meshes_to_task(task, [scene_mesh])
    }
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  // scene mesh + explicit mesh; the duplicate scene mesh is drawn once.
  assert_eq(f.engine.draw_call_count, 2)
}

///|
test "render_frame renders only the requested surfaces" {
  let f = fixture()
  let mesh = lit_mesh(f.engine, "box")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0, surfaces=[])
  assert_eq(f.engine.draw_call_count, 0)
  assert_eq(count_of(f.mock.log(), "surface_get_current_texture"), 0)
  @core.render_frame(f.engine, 16.0, surfaces=[f.engine.surfaces[0]])
  assert_eq(f.engine.draw_call_count, 1)
  assert_eq(count_of(f.mock.log(), "surface_get_current_texture"), 1)
}

///|
test "owned attachments are rebuilt when the surface size changes" {
  let f = fixture()
  let mesh = lit_mesh(f.engine, "box")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  f.mock.set_surface_size(16, 8)
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  assert_eq(count_of(log, "create_texture(8x4,depth24plus"), 1)
  assert_eq(count_of(log, "create_texture(16x8,depth24plus"), 1)
  assert_eq(count_of(log, "texture_destroy"), 2)
  assert_eq(f.engine.surfaces[0].width, 16)
  assert_eq(f.engine.surfaces[0].height, 8)
}

///|
test "frame graph contexts render through render_frame" {
  let f = fixture()
  let deltas : Array[Double] = []
  let ctx = @core.create_frame_graph_context(f.engine.surfaces[0], options=@core.FrameGraphContextOptions::{
    name: Some("fg"),
    clear_color: Some(@gpu.Color::new(1.0, 1.0, 1.0, a=1.0)),
    update: Some(fn(delta) { deltas.push(delta) }),
  })
  assert_eq(ctx.name, "fg")
  assert_eq(ctx.clear_color.r, 1.0)
  @core.register_frame_graph_context(ctx)
  @core.register_frame_graph_context(ctx)
  assert_eq(f.engine.surfaces[0].contexts.length(), 1)
  @core.render_frame(f.engine, 33.0)
  assert_eq(deltas.length(), 1)
  assert_eq(deltas[0], 33.0)
  assert_eq(f.engine.draw_call_count, 0)
  ctx.set_name("renamed")
  assert_eq(ctx.name, "renamed")
  ctx.set_clear_color(@gpu.Color::new(0.0, 0.0, 0.0, a=1.0))
  assert_eq(ctx.clear_color.r, 0.0)
  let bare = @core.create_frame_graph_context(f.engine.surfaces[0])
  @core.register_frame_graph_context(bare)
  @core.render_frame(f.engine, 1.0)
  assert_eq(f.engine.surfaces[0].contexts.length(), 2)
  @core.unregister_frame_graph_context(bare)
  @core.unregister_frame_graph_context(bare)
  assert_eq(f.engine.surfaces[0].contexts.length(), 1)
  @core.dispose_frame_graph_context(ctx)
  @core.dispose_frame_graph_context(ctx)
  assert_eq(f.engine.surfaces[0].contexts.length(), 0)
  assert_eq(ctx.frame_graph.tasks.length(), 0)
}

///|
test "render_frame rejects a surface owned by another engine with code 73" {
  let f1 = fixture()
  let f2 = fixture()
  with_camera(f1.scene)
  register_scene_ready(f1.scene)
  let other_surface = f2.engine.surfaces[0]
  let mut raised = false
  @core.render_frame(f1.engine, 16.0, surfaces=[other_surface]) catch {
    err => {
      raised = true
      assert_eq(
        @core.decode_error(err),
        "renderFrame: surface belongs to a different engine.",
      )
    }
  }
  assert_true(raised)
  assert_eq(f1.engine.draw_call_count, 0)
}

///|
test "remove_before_render detaches a registered callback" {
  let f = fixture()
  let calls : Array[Int32] = []
  let cb1 = fn(_delta : Double) { calls.push(1) }
  let cb2 = fn(_delta : Double) { calls.push(2) }
  @core.on_before_render(f.scene, cb1)
  @core.on_before_render(f.scene, cb2)
  f.scene.update(16.0)
  assert_eq(calls.length(), 2)
  f.scene.remove_before_render(cb1)
  f.scene.remove_before_render(cb1)
  calls.clear()
  f.scene.update(16.0)
  assert_eq(calls.length(), 1)
  assert_eq(calls[0], 2)
}
