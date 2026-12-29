// Black-box tests for engine creation, GPU error callbacks and disposal.

///|
struct EngineOutcome {
  engine : @core.EngineContext?
  error : @core.MoonbabyError?
}

///|
fn create_engine_outcome(
  mock : @mock.MockBackend,
  options? : @core.EngineOptions,
) -> EngineOutcome {
  let gpu = mock.gpu()
  let surface = mock.surface()
  let engine_ref : Ref[@core.EngineContext?] = { val: None, }
  let error_ref : Ref[@core.MoonbabyError?] = { val: None, }
  match options {
    Some(opts) =>
      @core.create_engine_with(
        gpu,
        surface,
        options=opts,
        on_done=fn(engine) { engine_ref.val = Some(engine) },
        on_error=fn(err) { error_ref.val = Some(err) },
      )
    None =>
      @core.create_engine_with(
        gpu,
        surface,
        on_done=fn(engine) { engine_ref.val = Some(engine) },
        on_error=fn(err) { error_ref.val = Some(err) },
      )
  }
  { engine: engine_ref.val, error: error_ref.val, }
}

///|
fn make_engine(
  mock : @mock.MockBackend,
  options? : @core.EngineOptions,
) -> @core.EngineContext {
  create_engine_outcome(mock, options?).engine.unwrap()
}

///|
test "create_engine_with acquires a device and configures the surface" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  assert_eq(engine.surfaces.length(), 1)
  assert_eq(engine.draw_call_count, 0)
  assert_true(engine.current_encoder is None)
  let surface = engine.surfaces[0]
  assert_eq(surface.format.to_string(), "bgra8unorm")
  assert_eq(surface.msaa_samples, 4)
  assert_eq(surface.alpha_mode.to_string(), "opaque")
  assert_true(surface.max_device_pixel_ratio is None)
  assert_eq(surface.contexts.length(), 0)
  assert_eq(surface.width, 0)
  assert_eq(surface.height, 0)
  assert_true(surface.sc_rt.eager)
  let log = mock.log()
  assert_true(
    log.contains("request_adapter(power=high-performance,fallback=false)|"),
  )
  assert_true(log.contains("adapter_request_device(label=,features=-)|"))
  assert_true(
    log.contains("surface_configure(format=bgra8unorm,usage=16,alpha=opaque)|"),
  )
}

///|
test "create_engine_with honours the surface options" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(
    mock,
    options=@core.SurfaceOptions::new(
      msaa_samples=1,
      alpha_mode=@gpu.CanvasAlphaMode::Premultiplied,
      format=@gpu.TextureFormat::Rgba8Unorm,
      max_device_pixel_ratio=2.0,
    ),
  )
  let surface = engine.surfaces[0]
  assert_eq(surface.msaa_samples, 1)
  assert_eq(surface.alpha_mode.to_string(), "premultiplied")
  assert_eq(surface.format.to_string(), "rgba8unorm")
  assert_eq(surface.max_device_pixel_ratio, Some(2.0))
  surface.set_max_device_pixel_ratio(Some(1.5))
  assert_eq(surface.max_device_pixel_ratio, Some(1.5))
  surface.set_max_device_pixel_ratio(None)
  assert_true(surface.max_device_pixel_ratio is None)
  assert_true(
    mock
    .log()
    .contains(
      "surface_configure(format=rgba8unorm,usage=16,alpha=premultiplied)|",
    ),
  )
}

///|
test "create_engine_with normalizes unsupported MSAA counts like upstream" {
  assert_eq(@core.SurfaceOptions::new(msaa_samples=1).msaa_samples, 1)
  assert_eq(@core.SurfaceOptions::new(msaa_samples=0).msaa_samples, 4)
  assert_eq(@core.SurfaceOptions::new(msaa_samples=2).msaa_samples, 4)
  assert_eq(@core.SurfaceOptions::new(msaa_samples=8).msaa_samples, 4)
  assert_eq(@core.SurfaceOptions::new(msaa_samples=-1).msaa_samples, 4)
}

///|
test "create_engine_with reports a missing adapter with upstream code 70" {
  let mock = @mock.MockBackend::new()
  mock.set_request_adapter(@mock.MockOutcome::Missing)
  let outcome = create_engine_outcome(mock)
  assert_true(outcome.engine is None)
  match outcome.error {
    Some(err) =>
      assert_eq(@core.decode_error(err), "WebGPU adapter not available")
    None => assert_true(false)
  }
}

///|
test "create_engine_with reports adapter and device failures" {
  let adapter_mock = @mock.MockBackend::new()
  adapter_mock.set_request_adapter(@mock.MockOutcome::Error("adapter boom"))
  match create_engine_outcome(adapter_mock).error {
    Some(@core.MoonbabyError::Gpu(err)) =>
      assert_eq(err.message, "adapter boom")
    _ => assert_true(false)
  }
  let missing_device = @mock.MockBackend::new()
  missing_device.set_request_device(@mock.MockOutcome::Missing)
  match create_engine_outcome(missing_device).error {
    Some(@core.MoonbabyError::Gpu(err)) => {
      assert_eq(err.kind.to_string(), "unsupported")
      assert_eq(err.message, "WebGPU device not available")
    }
    _ => assert_true(false)
  }
  let device_mock = @mock.MockBackend::new()
  device_mock.set_request_device(@mock.MockOutcome::Error("device boom"))
  match create_engine_outcome(device_mock).error {
    Some(@core.MoonbabyError::Gpu(err)) => assert_eq(err.message, "device boom")
    _ => assert_true(false)
  }
}

///|
test "on_engine_gpu_error fans out uncaptured errors until removed" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let seen : Array[String] = []
  let remove_first = @core.on_engine_gpu_error(engine, fn(err) {
    seen.push("first:" + err.message)
  })
  let _remove_second = @core.on_engine_gpu_error(engine, fn(err) {
    seen.push("second:" + err.message)
  })
  mock.trigger_uncaptured_error(
    @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, "boom"),
  )
  assert_eq(seen.length(), 2)
  assert_eq(seen[0], "first:boom")
  assert_eq(seen[1], "second:boom")
  remove_first()
  remove_first()
  mock.trigger_uncaptured_error(
    @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, "again"),
  )
  assert_eq(seen.length(), 3)
  assert_eq(seen[2], "second:again")
}

///|
test "dispose_engine releases the surface and the device once" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let _ = @texture.get_or_create_sampler(engine.device)
  let surface = engine.surfaces[0]
  @core.dispose_engine(engine)
  assert_eq(engine.surfaces.length(), 0)
  assert_eq(surface.contexts.length(), 0)
  let log = mock.log()
  assert_true(log.contains("surface_unconfigure|"))
  assert_true(log.contains("resource_release(kind=sampler"))
  assert_true(log.contains("device_destroy|"))
  @core.dispose_engine(engine)
  assert_eq(mock.log().split("device_destroy|").count(), 2)
}

///|
test "create_engine_with normalizes literal SurfaceOptions msaa_samples" {
  for pair in [(1, 1), (0, 4), (2, 4), (8, 4), (-1, 4)] {
    let opts = @core.SurfaceOptions::{
      msaa_samples: pair.0,
      alpha_mode: @gpu.CanvasAlphaMode::Opaque,
      format: None,
      max_device_pixel_ratio: None,
    }
    let mock = @mock.MockBackend::new()
    let engine = make_engine(mock, options=opts)
    assert_eq(engine.surfaces[0].msaa_samples, pair.1)
  }
}
