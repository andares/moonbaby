// White-box regression for asynchronous screenshot staging ownership.

///|
fn count_occurrences(log : String, needle : String) -> Int32 {
  log.split(needle).count() - 1
}

///|
fn deferred_capture_engine(mock : @mock.MockBackend) -> EngineContext {
  let result : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(engine) { result.val = Some(engine) },
    on_error=fn(_err) { () },
  )
  result.val.unwrap()
}

///|
test "capture requests wait while the reused staging buffer is still mapping" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(64, 1)
  mock.set_mapped_bytes(Bytes::make(256, b'\x00'))
  let engine = deferred_capture_engine(mock)
  let scene = create_scene_context(engine.surfaces[0], options=SceneContextOptions::{
    default_render_task: Some(false),
  })
  register_scene(scene, on_done=fn() { () }, on_error=fn(_err) {
    abort("register failed")
  })
  let surface = engine.surfaces[0]
  // Simulate an earlier real-browser mapAsync which has not settled yet. The
  // synchronous mock cannot express that state by itself.
  surface.capture_busy = true
  let shots : Array[Screenshot] = []
  let errors : Array[MoonbabyError] = []
  for _ in 0..<2 {
    capture_screenshot(surface, on_done=fn(shot) { shots.push(shot) }, on_error=fn(
      err,
    ) {
      errors.push(err)
    })
  }
  render_frame(engine, 16.0)
  assert_eq(surface.capture_busy, true)
  assert_eq(surface.capture_queue.length(), 2)
  assert_eq(count_occurrences(mock.log(), "copy_texture_to_buffer"), 0)
  assert_eq(count_occurrences(mock.log(), "buffer_map_async"), 0)
  assert_eq(shots.length(), 0)
  assert_eq(errors.length(), 0)

  // Once the old map settles, the next frame services both requests with one
  // copy and clears the in-flight flag before delivering their callbacks.
  surface.capture_busy = false
  render_frame(engine, 16.0)
  assert_eq(surface.capture_busy, false)
  assert_eq(surface.capture_queue.length(), 0)
  assert_eq(count_occurrences(mock.log(), "copy_texture_to_buffer"), 1)
  assert_eq(count_occurrences(mock.log(), "buffer_map_async"), 1)
  assert_eq(shots.length(), 2)
  assert_eq(errors.length(), 0)
}
