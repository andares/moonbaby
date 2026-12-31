// DOM-facing AnimationManager autonomous rAF loop.

///|
extern "js" fn js_request_animation_frame_fallible(
  cb : (Double) -> Unit raise @core.MoonbabyError,
) -> Int32 =
  #|(cb) => globalThis.requestAnimationFrame((now) => cb(now))

///|
priv struct AnimationManagerLoop {
  manager : @core.AnimationManager
  mut handle : Int32
  mut last_time : Double
  mut running : Bool
}

///|
let animation_manager_loops : Array[AnimationManagerLoop] = []

///|
#warnings("-unused_error_type")
fn AnimationManagerLoop::tick(
  self : AnimationManagerLoop,
  now : Double,
) -> Unit raise @core.MoonbabyError {
  if !self.running || !self.manager.running {
    return
  }
  let delta_ms = if self.last_time > 0.0 { now - self.last_time } else { 0.0 }
  self.last_time = now
  try! @core.animation_manager_autonomous_tick(self.manager, delta_ms)
  if self.running && self.manager.running {
    self.handle = js_request_animation_frame_fallible(next => {
      try! self.tick(next)
    })
  }
}

///|
/// Starts the manager's autonomous requestAnimationFrame loop. Idempotent
/// while already running; raises when the host has no rAF.
pub fn start_animation_manager(
  manager : @core.AnimationManager,
) -> Unit raise @core.MoonbabyError {
  if manager.running {
    return
  }
  if !js_has_raf() || !js_has_cancel_raf() {
    raise @core.MoonbabyError::gpu(
      @gpu.GpuError::new(
        @gpu.GpuErrorKind::Unsupported,
        "AnimationManager autonomous mode requires requestAnimationFrame",
      ),
    )
  }
  @core.animation_manager_set_running(manager, true)
  let state = AnimationManagerLoop::{
    manager,
    handle: 0,
    last_time: 0.0,
    running: true,
  }
  animation_manager_loops.push(state)
  state.handle = js_request_animation_frame_fallible(now => try! state.tick(now))
}

///|
pub fn stop_animation_manager(manager : @core.AnimationManager) -> Unit {
  for i = animation_manager_loops.length() - 1; i >= 0; i = i - 1 {
    let entry = animation_manager_loops[i]
    if physical_equal(entry.manager, manager) {
      entry.running = false
      if entry.handle != 0 {
        js_cancel_animation_frame(entry.handle)
      }
      entry.handle = 0
      entry.last_time = 0.0
      let _ = animation_manager_loops.remove(i)
    }
  }
  @core.animation_manager_set_running(manager, false)
}
