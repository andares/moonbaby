// Black-box tests for render targets and MSAA attachment wiring.

///|
fn offscreen_target(has_color : Bool, samples? : Int32) -> @core.RenderTarget {
  @core.create_render_target(@core.RenderTargetDescriptor::{
    lbl: Some("offscreen"),
    format: if has_color {
      Some(@gpu.TextureFormat::Rgba8Unorm)
    } else {
      None
    },
    d_format: Some(@gpu.TextureFormat::Depth24Plus),
    depth_clear_value: Some(0.0),
    depth_compare: Some(@gpu.CompareFunction::GreaterEqual),
    samples: samples.unwrap_or(4),
    size: @core.RenderTargetSize::Pixels(16, 8),
  })
}

///|
fn render_offscreen(
  f : Fixture,
  task : @core.RenderTask,
) -> Unit raise @core.MoonbabyError {
  f.scene.frame_graph.dispose()
  let target : &@core.TaskTarget = f.scene
  let task_ref : &@core.Task = task
  @core.add_task(target, task_ref)
  @core.register_scene(f.scene)
  @core.render_frame(f.engine, 16.0)
}

///|
test "create_render_target builds MSAA attachments and disposes them" {
  let f = fixture()
  let rt = offscreen_target(true)
  assert_eq(rt.resolve_size(), (16, 8))
  assert_eq(rt.built, false)
  assert_true(rt.color_texture is None)
  assert_true(rt.depth_texture is None)
  let task = @core.create_render_task(
    @core.RenderTaskConfig::{
      name: "offscreen",
      rt,
      rst: Some(f.engine.surfaces[0].sc_rt),
      clr_color: Some(@gpu.Color::new(0.0, 0.0, 0.0, a=1.0)),
      clr: Some(false),
      depth_clear: Some(false),
      cam: Some(
        @core.create_arc_rotate_camera(0.0, 1.0, 4.0, {
          x: 0.0,
          y: 0.0,
          z: 0.0,
        }),
      ),
    },
    f.engine,
    f.scene,
  )
  assert_eq(task.name(), "offscreen")
  assert_true(physical_equal(task.engine(), f.engine))
  assert_true(task.scene() is Some(_))
  task.set_enabled(true)
  render_offscreen(f, task)
  assert_eq(rt.width, 16)
  assert_eq(rt.height, 8)
  assert_eq(rt.built, true)
  assert_true(rt.color_texture is Some(_))
  assert_true(rt.depth_texture is Some(_))
  match rt.color_texture {
    Some(texture) => assert_eq(texture.sample_count(), 4)
    None => assert_true(false)
  }
  assert_true(
    f.mock
    .log()
    .contains("begin_render_pass(label=offscreen,colors=1,load=load)|"),
  )
  // Calling execute again outside render_frame returns 0 (no current encoder).
  assert_eq(task.execute(), Some(0))
  // Resizing the target rebuilds it and destroys the old textures.
  rt.set_size(@core.RenderTargetSize::Pixels(32, 16))
  @core.render_frame(f.engine, 16.0)
  assert_eq(rt.width, 32)
  assert_eq(rt.height, 16)
  assert_eq(rt.resolve_size(), (32, 16))
  // Surface-backed size resolves against the surface's current dimensions.
  rt.set_size(@core.RenderTargetSize::Surface(f.engine.surfaces[0]))
  assert_eq(rt.resolve_size(), (8, 4))
  @core.dispose_render_target(Some(rt))
  assert_eq(rt.built, false)
  assert_true(rt.color_texture is None)
  assert_true(rt.depth_texture is None)
  assert_true(rt.color_view is None)
  assert_true(rt.depth_view is None)
  assert_eq(rt.width, 0)
  // Disposing an eager target (the swapchain) leaves it alone.
  @core.dispose_render_target(Some(f.engine.surfaces[0].sc_rt))
  assert_true(f.engine.surfaces[0].sc_rt.color_view is Some(_))
  @core.dispose_render_target(None)
  @core.dispose_render_target(Some(rt))
}

///|
test "a render target without a format has no colour attachment to draw into" {
  let f = fixture()
  let rt = offscreen_target(false, samples=1)
  let task = @core.create_render_task(
    @core.RenderTaskConfig::{
      name: "no-color",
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
  render_offscreen(f, task)
  assert_eq(rt.built, true)
  assert_true(rt.color_view is None)
  assert_eq(f.engine.draw_call_count, 0)
  @core.dispose_render_target(Some(rt))
}

///|
test "a non-eager resolve target is built on demand" {
  let f = fixture()
  let rt = offscreen_target(true, samples=4)
  let rst = @core.create_render_target(@core.RenderTargetDescriptor::{
    lbl: Some("resolve"),
    format: Some(@gpu.TextureFormat::Rgba8Unorm),
    d_format: None,
    depth_clear_value: None,
    depth_compare: None,
    samples: 1,
    size: @core.RenderTargetSize::Pixels(16, 8),
  })
  let task = @core.create_render_task(
    @core.RenderTaskConfig::{
      name: "with-resolve",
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
  render_offscreen(f, task)
  assert_eq(rst.built, true)
  assert_eq(rst.width, 16)
  assert_true(rst.color_view is Some(_))
  @core.dispose_render_target(Some(rt))
  @core.dispose_render_target(Some(rst))
}
