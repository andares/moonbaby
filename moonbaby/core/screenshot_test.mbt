// Black-box tests for swapchain screenshot readback.

///|
fn patterned_bytes(
  pixels_per_row : Int32,
  rows : Int32,
  stride : Int32,
) -> Bytes {
  Bytes::makei(stride * rows, fn(i) {
    let row = i / stride
    let col = i % stride
    if col >= pixels_per_row * 4 {
      0 // padding bytes in the aligned row stride
    } else {
      ((row * pixels_per_row + col / 4 + col % 4) % 251).to_byte()
    }
  })
}

///|
fn expected_bgra_pixel_byte(
  pixels_per_row : Int32,
  row : Int32,
  column : Int32,
) -> Byte {
  let channel = column % 4
  if channel == 3 {
    b'\xff'
  } else {
    ((row * pixels_per_row + column / 4 + 2 - channel) % 251).to_byte()
  }
}

///|
fn register_noop_context(engine : @core.EngineContext) -> Unit {
  let scene = @core.create_scene_context(engine.surfaces[0], options=@core.SceneContextOptions::{
    default_render_task: Some(false),
  })
  @core.register_scene(scene)
}

///|
test "capture_screenshot reads back tightly packed pixels on the next frame" {
  let mock = @mock.MockBackend::new()
  // 64 px × 4 = 256 bytes per row (already 256-aligned); use 40 px to test
  // non-aligned width (40 × 4 = 160 → stride 256).
  mock.set_surface_size(40, 2)
  mock.set_mapped_bytes(patterned_bytes(40, 2, 256))
  let engine = make_engine(mock)
  register_noop_context(engine)
  let surface = engine.surfaces[0]
  let first : Array[@core.Screenshot] = []
  let second : Array[@core.Screenshot] = []
  let errors : Array[String] = []
  @core.capture_screenshot(surface, on_done=fn(shot) { first.push(shot) }, on_error=fn(
    err,
  ) {
    errors.push(@core.decode_error(err))
  })
  @core.capture_screenshot(surface, on_done=fn(shot) { second.push(shot) }, on_error=fn(
    err,
  ) {
    errors.push(@core.decode_error(err))
  })
  assert_eq(first.length(), 0)
  assert_eq(errors.length(), 0)
  @core.render_frame(engine, 16.0)
  assert_eq(first.length(), 1)
  assert_eq(second.length(), 1)
  assert_eq(errors.length(), 0)
  let shot = first[0]
  assert_eq(shot.width, 40)
  assert_eq(shot.height, 2)
  assert_eq(shot.data.length(), 40 * 4 * 2)
  for row in 0..<2 {
    for col in 0..<(40 * 4) {
      assert_eq(shot.data[row * 160 + col], second[0].data[row * 160 + col])
      assert_eq(
        shot.data[row * 160 + col],
        expected_bgra_pixel_byte(40, row, col),
      )
    }
  }
  assert_eq(shot.data[0], second[0].data[0])
  let log = mock.log()
  // COPY_SRC was configured before the frame's swapchain texture was acquired,
  // and only once even for two queued captures.
  assert_true(
    log.contains("surface_configure(format=bgra8unorm,usage=17,alpha=opaque)|"),
  )
  assert_eq(count_of(log, "surface_configure(format=bgra8unorm,usage=17"), 1)
  assert_eq(count_of(log, "copy_texture_to_buffer(40x2,aspect=all)|"), 1)
  assert_true(log.contains("buffer_map_async("))
  assert_true(log.contains("buffer_unmap|"))
  assert_eq(surface.capture_busy, false)
}

///|
test "capture_screenshot preserves RGBA channels and forces opaque alpha" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(1, 1)
  mock.set_mapped_bytes(
    Bytes::makei(256, fn(i) {
      match i {
        0 => b'\x01'
        1 => b'\x02'
        2 => b'\x03'
        _ => b'\x00'
      }
    }),
  )
  let engine = make_engine(
    mock,
    options=@core.SurfaceOptions::new(format=@gpu.TextureFormat::Rgba8Unorm),
  )
  register_noop_context(engine)
  let shots : Array[@core.Screenshot] = []
  @core.capture_screenshot(
    engine.surfaces[0],
    on_done=fn(shot) { shots.push(shot) },
    on_error=fn(_err) { () },
  )
  @core.render_frame(engine, 16.0)
  assert_eq(shots.length(), 1)
  assert_eq(shots[0].data.length(), 4)
  assert_eq(shots[0].data[0], b'\x01')
  assert_eq(shots[0].data[1], b'\x02')
  assert_eq(shots[0].data[2], b'\x03')
  assert_eq(shots[0].data[3], b'\xff')
}

///|
test "queued captures during an in-flight capture are serviced on a later frame" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(64, 1)
  mock.set_mapped_bytes(patterned_bytes(64, 1, 256))
  let engine = make_engine(mock)
  register_noop_context(engine)
  let surface = engine.surfaces[0]
  let shots : Array[Int32] = []
  let errors : Array[String] = []
  @core.capture_screenshot(
    surface,
    on_done=fn(shot) { shots.push(shot.width) },
    on_error=fn(err) { errors.push(@core.decode_error(err)) },
  )
  @core.render_frame(engine, 16.0)
  assert_eq(shots.length(), 1)
  // A new capture on the next frame is not starved by `capture_busy` (mock
  // resolves map_async synchronously, so finish_capture clears the flag).
  @core.capture_screenshot(
    surface,
    on_done=fn(shot) { shots.push(shot.width) },
    on_error=fn(err) { errors.push(@core.decode_error(err)) },
  )
  @core.render_frame(engine, 16.0)
  assert_eq(shots.length(), 2)
  // Resizing the surface recreates the staging buffer for the new size.
  mock.set_surface_size(128, 2)
  mock.set_mapped_bytes(patterned_bytes(128, 2, 512))
  @core.capture_screenshot(
    surface,
    on_done=fn(shot) { shots.push(shot.width) },
    on_error=fn(err) { errors.push(@core.decode_error(err)) },
  )
  @core.render_frame(engine, 16.0)
  assert_eq(shots.length(), 3)
  assert_eq(shots[2], 128)
  assert_eq(errors.length(), 0)
  assert_eq(engine.surfaces[0].capture_busy, false)
}

///|
test "capture_screenshot reports mapping failures" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(64, 1)
  mock.set_map_async(@mock.MockOutcome::Error("map failed"))
  let engine = make_engine(mock)
  register_noop_context(engine)
  let errors : Array[String] = []
  let successes : Array[Int32] = []
  @core.capture_screenshot(
    engine.surfaces[0],
    on_done=fn(shot) { successes.push(shot.width) },
    on_error=fn(err) { errors.push(@core.decode_error(err)) },
  )
  @core.render_frame(engine, 16.0)
  assert_eq(errors.length(), 1)
  assert_eq(successes.length(), 0)
  assert_true(errors[0].contains("map failed"))
  assert_eq(engine.surfaces[0].capture_busy, false)
}

///|
test "capture_screenshot rejects a mapped range that is too small" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(64, 2)
  mock.set_mapped_bytes(b"\x00\x00\x00\x00")
  let engine = make_engine(mock)
  register_noop_context(engine)
  let errors : Array[String] = []
  let successes : Array[Int32] = []
  @core.capture_screenshot(
    engine.surfaces[0],
    on_done=fn(shot) { successes.push(shot.width) },
    on_error=fn(err) { errors.push(@core.decode_error(err)) },
  )
  @core.render_frame(engine, 16.0)
  assert_eq(errors.length(), 1)
  assert_eq(successes.length(), 0)
  assert_eq(errors[0], "internal: capture_screenshot: mapped range 4 < 512")
}

///|
test "capture_screenshot skips a zero-sized surface" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(0, 0)
  let engine = make_engine(mock)
  register_noop_context(engine)
  let shots : Array[@core.Screenshot] = []
  let errors : Array[String] = []
  @core.capture_screenshot(
    engine.surfaces[0],
    on_done=fn(shot) { shots.push(shot) },
    on_error=fn(err) { errors.push(@core.decode_error(err)) },
  )
  @core.render_frame(engine, 16.0)
  assert_eq(shots.length(), 0)
  assert_eq(errors.length(), 0)
  assert_eq(count_of(mock.log(), "copy_texture_to_buffer"), 0)
}

///|
test "rendering a context without capture requests records no copy" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(64, 4)
  let engine = make_engine(mock)
  register_noop_context(engine)
  @core.render_frame(engine, 16.0)
  assert_eq(count_of(mock.log(), "copy_texture_to_buffer"), 0)
}

///|
test "a capture queued mid-frame waits for the next frame's COPY_SRC configure" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(64, 1)
  mock.set_mapped_bytes(patterned_bytes(64, 1, 256))
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let shots : Array[@core.Screenshot] = []
  let queued = Ref::{ val: false, }
  @core.on_before_render(scene, fn(_delta) {
    if !queued.val {
      queued.val = true
      @core.capture_screenshot(
        engine.surfaces[0],
        on_done=fn(shot) { shots.push(shot) },
        on_error=fn(_err) { () },
      )
    }
  })
  @core.register_scene(scene)
  @core.render_frame(engine, 16.0)
  // Frame 1 queued the request inside on_before_render, AFTER pre_frame had
  // already acquired the swapchain texture without COPY_SRC: no copy allowed.
  assert_eq(shots.length(), 0)
  assert_eq(count_of(mock.log(), "copy_texture_to_buffer"), 0)
  assert_true(!mock.log().contains("usage=17"))
  @core.render_frame(engine, 16.0)
  assert_eq(shots.length(), 1)
  let log = mock.log()
  let reconfigure_pos = log.find(
    "surface_configure(format=bgra8unorm,usage=17,alpha=opaque)|",
  )
  let copy_pos = log.find("copy_texture_to_buffer(64x1,aspect=all)|")
  assert_true(reconfigure_pos is Some(_))
  assert_true(copy_pos is Some(_))
  assert_true(reconfigure_pos.unwrap() < copy_pos.unwrap())
  assert_eq(count_of(log, "copy_texture_to_buffer(64x1,aspect=all)|"), 1)
}
