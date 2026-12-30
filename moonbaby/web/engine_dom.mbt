// DOM-facing engine lifecycle functions for the browser boundary (`web`).

///|
/// Weak surface→DOM-canvas bindings. Unlike a global array of strong pairs,
/// this does not keep disposed surfaces, engines or canvases alive.
let tracked_canvases : @js.JsValue = js_weak_map_new()

///|
/// Associates a DOM canvas with a contract surface so `resize_engine` and
/// `set_engine_size` can size its backing store. Called automatically by
/// `create_engine` for the primary surface.
pub fn bind_surface_canvas(
  surface : @core.SurfaceContext,
  canvas : @js.JsValue,
) -> Unit {
  js_weak_map_set(tracked_canvases, surface, canvas)
}

///|
fn canvas_for_surface(surface : @core.SurfaceContext) -> @js.JsValue? {
  let canvas = js_weak_map_get(tracked_canvases, surface)
  if canvas.is_nullish() {
    None
  } else {
    Some(canvas)
  }
}

///|
/// Backing-store size (width, height) for a canvas from its CSS layout size and
/// the surface's `max_device_pixel_ratio` (`None` = unclamped, matching
/// upstream's `Infinity` default).
fn backing_size(
  canvas : @js.JsValue,
  max_device_pixel_ratio : Double?,
) -> (Int32, Int32) {
  let cw = js_get(canvas, "clientWidth").as_double()
  let ch = js_get(canvas, "clientHeight").as_double()
  if !(cw > 0.0 && ch > 0.0) {
    return (0, 0)
  }
  let dpr = match max_device_pixel_ratio {
    Some(cap) => js_device_pixel_ratio().min(cap)
    None => js_device_pixel_ratio()
  }
  ((cw * dpr).to_int(), (ch * dpr).to_int())
}

///|
fn set_canvas_size(canvas : @js.JsValue, width : Int32, height : Int32) -> Unit {
  if !(width > 0 && height > 0) {
    return
  }
  let cur_w = js_get(canvas, "width").as_int()
  let cur_h = js_get(canvas, "height").as_int()
  if cur_w == width && cur_h == height {
    return
  }
  js_set_size(canvas, width, height)
}

///|
fn resize_surface_canvas(surface : @core.SurfaceContext) -> Unit {
  match canvas_for_surface(surface) {
    Some(canvas) => {
      let (w, h) = backing_size(canvas, surface.max_device_pixel_ratio)
      if w > 0 && h > 0 {
        set_canvas_size(canvas, w, h)
      }
    }
    None => ()
  }
}

///|
/// Create the Babylon Lite engine bound to a DOM `canvas`: gets
/// `navigator.gpu`, obtains a `webgpu` canvas context, sizes the canvas
/// backing store from its CSS size and device pixel ratio, then acquires the
/// adapter and device through the pure engine entry.
pub fn create_engine(
  canvas : @js.JsValue,
  options? : @core.EngineOptions,
  on_done~ : (@core.EngineContext) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  match @gpu_js.navigator_gpu() {
    None =>
      on_error(
        @core.MoonbabyError::gpu(
          @gpu.GpuError::new(
            @gpu.GpuErrorKind::Unsupported,
            "WebGPU is not available (navigator.gpu missing)",
          ),
        ),
      )
    Some(gpu) =>
      match @gpu_js.canvas_context(canvas) {
        None =>
          on_error(
            @core.MoonbabyError::gpu(
              @gpu.GpuError::new(
                @gpu.GpuErrorKind::Unsupported,
                "canvas.getContext('webgpu') unavailable",
              ),
            ),
          )
        Some(surface) => {
          let max_dpr = match options {
            Some(opts) => opts.max_device_pixel_ratio
            None => None
          }
          let (w, h) = backing_size(canvas, max_dpr)
          if w > 0 && h > 0 {
            set_canvas_size(canvas, w, h)
          }
          match options {
            Some(opts) =>
              @core.create_engine_with(
                gpu,
                surface,
                options=opts,
                on_done=fn(engine) {
                  @core.set_engine_microtask(engine, fn(cb) { js_microtask(cb) })
                  bind_surface_canvas(engine.surfaces[0], canvas)
                  on_done(engine)
                },
                on_error~,
              )
            None =>
              @core.create_engine_with(
                gpu,
                surface,
                on_done=fn(engine) {
                  @core.set_engine_microtask(engine, fn(cb) { js_microtask(cb) })
                  bind_surface_canvas(engine.surfaces[0], canvas)
                  on_done(engine)
                },
                on_error~,
              )
          }
        }
      }
  }
}

///|
/// Resize every tracked DOM surface attached to this engine to
/// `clientWidth × clientHeight × min(devicePixelRatio, maxDevicePixelRatio)`
/// (`clientWidth`/`clientHeight` ≤ 0 surfaces are skipped, matching upstream).
pub fn resize_engine(engine : @core.EngineContext) -> Unit {
  for surface in engine.surfaces {
    resize_surface_canvas(surface)
  }
}

///|
/// Set the engine's primary-surface swapchain backing-store size directly in
/// device pixels (no-op if `width_px <= 0`, `height_px <= 0` or unchanged).
pub fn set_engine_size(
  engine : @core.EngineContext,
  width_px : Int32,
  height_px : Int32,
) -> Unit {
  if engine.surfaces.length() > 0 {
    match canvas_for_surface(engine.surfaces[0]) {
      Some(canvas) => set_canvas_size(canvas, width_px, height_px)
      None => ()
    }
  }
}

///|
priv struct EngineLoop {
  engine : @core.EngineContext
  mut running : Bool
  mut handle : Int32
  mut first : Bool
  mut last_time : Double
}

///|
let engine_loops : Array[EngineLoop] = []

///|
fn loop_for(engine : @core.EngineContext) -> EngineLoop? {
  for entry in engine_loops {
    if physical_equal(entry.engine, engine) {
      return Some(entry)
    }
  }
  None
}

///|
/// Start the `requestAnimationFrame` render loop. Idempotent while running;
/// no-op when `requestAnimationFrame` is unavailable or the engine is disposed.
/// Disposing an engine with an active loop retires it on the next scheduled tick.
pub fn start_engine(engine : @core.EngineContext) -> Unit {
  if engine.disposed || !js_has_raf() {
    return
  }
  match loop_for(engine) {
    Some(_) => return
    None => ()
  }
  let state = EngineLoop::{
    engine,
    running: true,
    handle: 0,
    first: true,
    last_time: 0.0,
  }
  engine_loops.push(state)
  state.handle = js_request_animation_frame(fn(now) { state.tick(now) })
}

///|
fn EngineLoop::tick(self : EngineLoop, now : Double) -> Unit {
  if !self.running {
    return
  }
  if self.engine.disposed {
    // `core.dispose_engine` cannot call back into this js-only package. Stop
    // the loop on the next scheduled tick instead of spinning forever on an
    // empty, destroyed engine and retaining it in `engine_loops`.
    stop_engine(self.engine)
    return
  }
  let delta = if self.first {
    0.0
  } else if self.last_time > 0.0 {
    now - self.last_time
  } else {
    16.667
  }
  self.last_time = now
  self.first = false
  resize_engine(self.engine)
  try! @core.render_frame(self.engine, delta)
  if self.running {
    self.handle = js_request_animation_frame(fn(next) { self.tick(next) })
  }
}

///|
/// Stop the render loop started by `start_engine` (no-op if not running).
pub fn stop_engine(engine : @core.EngineContext) -> Unit {
  let mut index = -1
  for i in 0..<engine_loops.length() {
    if physical_equal(engine_loops[i].engine, engine) {
      index = i
    }
  }
  if index >= 0 {
    let entry = engine_loops.remove(index)
    entry.running = false
    js_cancel_animation_frame(entry.handle)
  }
  js_microtask(fn() { @core.flush_gpu_retirements(engine) })
}
