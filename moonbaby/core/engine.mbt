// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/engine/engine.ts,
// src/engine/surface.ts.

///|
/// Per-surface options (subset of upstream `SurfaceOptions`).
pub(all) struct SurfaceOptions {
  msaa_samples : Int32
  alpha_mode : @gpu.CanvasAlphaMode
  format : @gpu.TextureFormat?
  max_device_pixel_ratio : Double?
}

///|
/// Upstream `EngineOptions extends SurfaceOptions`; S2 keeps the surface
/// subset, so `EngineOptions` is an alias (see docs/divergences.md).
pub type EngineOptions = SurfaceOptions

///|
/// Creates surface options with the upstream defaults: 4x MSAA, an opaque
/// canvas, the preferred canvas format and an unclamped device pixel ratio.
/// `msaa_samples` follows upstream runtime normalization: exactly 1 selects
/// single-sampling; every other value falls back to 4 (WebGPU's only other
/// permitted sample count).
pub fn SurfaceOptions::new(
  msaa_samples? : Int32,
  alpha_mode? : @gpu.CanvasAlphaMode,
  format? : @gpu.TextureFormat,
  max_device_pixel_ratio? : Double,
) -> SurfaceOptions {
  {
    msaa_samples: if msaa_samples.unwrap_or(4) == 1 {
      1
    } else {
      4
    },
    alpha_mode: alpha_mode.unwrap_or(@gpu.CanvasAlphaMode::Opaque),
    format,
    max_device_pixel_ratio,
  }
}

///|
/// A surface: the canvas swapchain plus the rendering contexts that draw into
/// it. Upstream's `SurfaceContext` also carries the DOM canvas; moonbaby keeps
/// the contract `Surface` handle instead (see docs/divergences.md).
pub struct SurfaceContext {
  engine : EngineContext
  surface : @gpu.Surface
  format : @gpu.TextureFormat
  alpha_mode : @gpu.CanvasAlphaMode
  msaa_samples : Int32
  mut max_device_pixel_ratio : Double?
  sc_rt : RenderTarget
  contexts : Array[RenderingContext]
  mut frame_texture : @gpu.Texture?
  mut frame_view : @gpu.TextureView?
  mut width : Int32
  mut height : Int32
  mut copy_src : Bool
  capture_queue : Array[CaptureRequest]
  mut capture_staging : @gpu.Buffer?
  mut capture_busy : Bool
}

///|
/// Clamps the effective device pixel ratio used for this surface's swapchain
/// backing store (`None` = unclamped).
pub fn SurfaceContext::set_max_device_pixel_ratio(
  self : SurfaceContext,
  ratio : Double?,
) -> Unit {
  self.max_device_pixel_ratio = ratio
}

///|
/// The engine: the device plus every attached surface (index 0 is the primary
/// surface created with the engine).
pub struct EngineContext {
  device : @gpu.Device
  surfaces : Array[SurfaceContext]
  mut draw_call_count : Int32
  mut current_encoder : @gpu.CommandEncoder?
  gpu_error_handlers : Array[(Int32, (@gpu.GpuError) -> Unit)]
  mut next_handler_id : Int32
  mut disposed : Bool
  disposables : Array[() -> Unit]
  priv retirements : Array[() -> Unit]
  priv retiring : Array[(Int32, Array[() -> Unit])]
  priv mut next_retirement_id : Int32
  priv mut microtask : ((() -> Unit) -> Unit)?
}

///|
/// A rendering context registered on a surface (upstream `RenderingContext`):
/// a scene or a scene-less frame graph.
pub(all) enum RenderingContext {
  Scene(SceneContext)
  FrameGraph(FrameGraphContext)
}

///|
/// Identity of the registered context (scene id or frame-graph context id).
pub fn RenderingContext::id(self : RenderingContext) -> Int32 {
  match self {
    Scene(scene) => scene.id
    FrameGraph(ctx) => ctx.id
  }
}

///|
pub fn RenderingContext::clear_color(self : RenderingContext) -> @gpu.Color {
  match self {
    Scene(scene) => scene.clear_color
    FrameGraph(ctx) => ctx.clear_color
  }
}

///|
pub fn RenderingContext::update(
  self : RenderingContext,
  delta_ms : Double,
) -> Unit {
  match self {
    Scene(scene) => scene.update(delta_ms)
    FrameGraph(ctx) => ctx.update(delta_ms)
  }
}

///|
pub fn RenderingContext::record(self : RenderingContext) -> Int32 {
  match self {
    Scene(scene) => scene.frame_graph.execute()
    FrameGraph(ctx) => ctx.frame_graph.execute()
  }
}

///|
pub fn RenderingContext::dispose(self : RenderingContext) -> Unit {
  match self {
    Scene(scene) => scene.dispose_frame_graph()
    FrameGraph(ctx) => ctx.frame_graph.dispose()
  }
}

///|
/// Builds the upstream `OPTIONAL_DEVICE_FEATURES` request descriptor:
/// each optional feature is requested only when the adapter supports it.
/// `required_limits` stays `None`: upstream's default `createDevice` also
/// passes no `requiredLimits`, and serializing `adapter.limits()` wholesale
/// would send newer limit names (e.g. `maxImmediateSize`) to older browsers
/// whose `requiredLimits` validation rejects unknown keys.
fn optional_device_descriptor(
  adapter : @gpu.Adapter,
) -> @gpu.RequestDeviceDescriptor {
  let supported = adapter.features()
  let optional_bits = @gpu.FEATURE_FLOAT32_FILTERABLE |
    @gpu.FEATURE_TEXTURE_COMPRESSION_ASTC |
    @gpu.FEATURE_TEXTURE_COMPRESSION_BC |
    @gpu.FEATURE_TEXTURE_COMPRESSION_ETC2 |
    @gpu.FEATURE_TEXTURE_COMPRESSION_UNALIGNED |
    @gpu.FEATURE_TIMESTAMP_QUERY |
    @gpu.FEATURE_PRIMITIVE_INDEX
  let mut chosen = @gpu.GpuFeatures::empty()
  for name in @gpu.feature_names_of_bits(optional_bits) {
    let bit = @gpu.feature_bits_of_name(name)
    if supported.has(bit) {
      chosen = @gpu.GpuFeatures::from_bits(chosen.bits() | bit)
    }
  }
  @gpu.RequestDeviceDescriptor::{
    label: "",
    required_features: chosen,
    required_limits: None,
    default_queue_label: None,
  }
}

///|
/// Creates an engine on an already-acquired contract surface: requests an
/// adapter and a device, configures the surface and installs the uncaptured
/// error handler. `moonbaby/web`'s `create_engine(canvas, …)` wraps this with
/// the DOM boundary.
pub fn create_engine_with(
  gpu : @gpu.Gpu,
  surface : @gpu.Surface,
  options? : EngineOptions,
  on_done~ : (EngineContext) -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  let opts = match options {
    Some(o) => o
    None => SurfaceOptions::new()
  }
  let adapter_options = @gpu.RequestAdapterOptions::{
    power_preference: Some(@gpu.PowerPreference::HighPerformance),
    force_fallback_adapter: false,
    feature_level: None,
    xr_compatible: false,
  }
  gpu.request_adapter(
    options=adapter_options,
    on_done=fn(adapter) {
      match adapter {
        None => on_error(MoonbabyError::lite(70))
        Some(adapter) =>
          adapter.request_device(
            descriptor=optional_device_descriptor(adapter),
            on_done=fn(device) {
              match device {
                None =>
                  on_error(
                    MoonbabyError::gpu(
                      @gpu.GpuError::new(
                        @gpu.GpuErrorKind::Unsupported,
                        "WebGPU device not available",
                      ),
                    ),
                  )
                Some(device) => {
                  let format = match opts.format {
                    Some(f) => f
                    None => gpu.preferred_canvas_format()
                  }
                  surface.configure(
                    @gpu.SurfaceConfiguration::new(
                      device,
                      format,
                      alpha_mode=opts.alpha_mode,
                    ),
                  )
                  let engine = EngineContext::{
                    device,
                    surfaces: [],
                    draw_call_count: 0,
                    current_encoder: None,
                    gpu_error_handlers: [],
                    next_handler_id: 0,
                    disposed: false,
                    disposables: [],
                    retirements: [],
                    retiring: [],
                    next_retirement_id: 0,
                    microtask: None,
                  }
                  device.on_uncaptured_error(fn(err) {
                    for entry in engine.gpu_error_handlers {
                      (entry.1)(err)
                    }
                  })
                  let sc_rt = create_render_target(RenderTargetDescriptor::{
                    lbl: Some("swapchain"),
                    format: Some(format),
                    d_format: None,
                    depth_clear_value: None,
                    depth_compare: None,
                    samples: 1,
                    size: RenderTargetSize::Pixels(0, 0),
                  })
                  sc_rt.eager = true
                  let msaa_samples = if opts.msaa_samples == 1 { 1 } else { 4 }
                  let surface_ctx = SurfaceContext::{
                    engine,
                    surface,
                    format,
                    alpha_mode: opts.alpha_mode,
                    msaa_samples,
                    max_device_pixel_ratio: opts.max_device_pixel_ratio,
                    sc_rt,
                    contexts: [],
                    frame_texture: None,
                    frame_view: None,
                    width: 0,
                    height: 0,
                    copy_src: false,
                    capture_queue: [],
                    capture_staging: None,
                    capture_busy: false,
                  }
                  sc_rt.size = RenderTargetSize::Surface(surface_ctx)
                  engine.surfaces.push(surface_ctx)
                  on_done(engine)
                }
              }
            },
            on_error=fn(err) { on_error(MoonbabyError::gpu(err)) },
          )
      }
    },
    on_error=fn(err) { on_error(MoonbabyError::gpu(err)) },
  )
}

///|
/// Installs the platform microtask scheduler used by retirement waits.
pub fn set_engine_microtask(
  engine : EngineContext,
  scheduler : (() -> Unit) -> Unit,
) -> Unit {
  engine.microtask = Some(scheduler)
}

///|
/// Runs a zero-argument callback after the current synchronous frame has
/// yielded (or immediately when no platform scheduler is installed).
fn schedule_engine_microtask(engine : EngineContext, cb : () -> Unit) -> Unit {
  match engine.microtask {
    Some(schedule) => schedule(cb)
    None => cb()
  }
}

///|
/// Registers a callback for WebGPU errors no error scope caught. Returns a
/// function that removes the callback again.
pub fn on_engine_gpu_error(
  engine : EngineContext,
  callback : (@gpu.GpuError) -> Unit,
) -> () -> Unit {
  let id = engine.next_handler_id
  engine.next_handler_id = id + 1
  engine.gpu_error_handlers.push((id, callback))
  fn() {
    let mut index = -1
    for i in 0..<engine.gpu_error_handlers.length() {
      if engine.gpu_error_handlers[i].0 == id {
        index = i
      }
    }
    if index >= 0 {
      let _ = engine.gpu_error_handlers.remove(index)
    }
  }
}

///|
/// Releases all engine-owned GPU resources (the device and every attached
/// surface's swapchain context). Rendering contexts own their own GPU
/// resources and dispose them separately.
pub fn dispose_engine(engine : EngineContext) -> Unit {
  if engine.disposed {
    return
  }
  engine.disposed = true
  for surface in engine.surfaces {
    match surface.frame_view {
      Some(view) => view.release()
      None => ()
    }
    surface.frame_view = None
    surface.frame_texture = None
    match surface.capture_staging {
      Some(staging) => staging.destroy()
      None => ()
    }
    surface.capture_staging = None
    surface.capture_queue.clear()
    surface.capture_busy = false
    surface.contexts.clear()
    surface.surface.unconfigure()
  }
  engine.surfaces.clear()
  let cleanups = engine.disposables.copy()
  engine.disposables.clear()
  for cleanup in cleanups {
    cleanup()
  }
  drain_gpu_retirements(engine)
  @texture.clear_sampler_cache(engine.device)
  engine.device.destroy()
  engine.gpu_error_handlers.clear()
  engine.current_encoder = None
}

///|
/// Registers a callback run when `dispose_engine` tears down the engine's GPU
/// device (before sampler caches and device destroy). Runs immediately if the
/// engine is already disposed. Used by URL texture/cube caches to release
/// cache-held GPU references on device disposal.
pub fn add_engine_disposable(
  engine : EngineContext,
  cleanup : () -> Unit,
) -> Unit {
  if engine.disposed {
    cleanup()
  } else {
    engine.disposables.push(cleanup)
  }
}
