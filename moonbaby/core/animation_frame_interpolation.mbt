// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/animation/frame-interpolation.ts. Promise/AbortSignal are mapped to
// completion/error callbacks and an idempotent cancel function (DIV).

///|
fn animation_frame_retired(_delta_ms : Double) -> Unit {

}

///|
priv struct FrameInterpolationState {
  scene : SceneContext
  step : (Double) -> Bool raise MoonbabyError
  on_done : () -> Unit
  on_error : (MoonbabyError) -> Unit
  mut settled : Bool
  mut callback : ((Double) -> Unit)?
  cancel_error : MoonbabyError
}

///|
fn animation_frame_finish(state : FrameInterpolationState) -> Bool {
  if state.settled {
    return false
  }
  state.settled = true
  match state.callback {
    Some(callback) => {
      for i = 0; i < state.scene.before_render.length(); i = i + 1 {
        if physical_equal(state.scene.before_render[i], callback) {
          state.scene.before_render[i] = animation_frame_retired
        }
      }
      while state.scene.before_render.length() > 0 &&
            physical_equal(
              state.scene.before_render[state.scene.before_render.length() - 1],
              animation_frame_retired,
            ) {
        let _ = state.scene.before_render.pop()
      }
    }
    None => ()
  }
  true
}

///|
fn animation_compact_retired_frame_drivers(scene : SceneContext) -> Unit {
  // Scene.update walks the live callback array. Compacting non-tail sentinels
  // is safe only after that walk, not from inside a finishing driver.
  for i = scene.before_render.length() - 1; i >= 0; i = i - 1 {
    if physical_equal(scene.before_render[i], animation_frame_retired) {
      let _ = scene.before_render.remove(i)
    }
  }
}

///|
/// Drive `step` from the scene before-render loop. Returns an idempotent cancel
/// function; completion, error and cancellation each settle exactly once.
pub fn run_frame_interpolation(
  scene : SceneContext,
  step : (Double) -> Bool raise MoonbabyError,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> () -> Unit {
  let state = FrameInterpolationState::{
    scene,
    step,
    on_done,
    on_error,
    settled: false,
    callback: None,
    cancel_error: animation_error("Animation interpolation was canceled"),
  }
  let driver = fn(delta_ms : Double) -> Unit {
    if state.settled {
      return
    }
    let delta_seconds = (if delta_ms > 0.0 { delta_ms } else { 1000.0 / 60.0 }) /
      1000.0
    let mut keep_going = true
    let mut failure : MoonbabyError? = None
    try {
      keep_going = (state.step)(delta_seconds)
    } catch {
      err => failure = Some(err)
    }
    // A step may cancel itself reentrantly. The returned cancel function has
    // already delivered on_error in that case; do not also resolve or reject a
    // second time after the step returns/raises.
    if state.settled {
      return
    }
    match failure {
      Some(err) => if animation_frame_finish(state) { (state.on_error)(err) }
      None =>
        if !keep_going && animation_frame_finish(state) {
          (state.on_done)()
        }
    }
  }
  state.callback = Some(driver)
  scene.before_render.push(driver)
  fn() {
    if animation_frame_finish(state) {
      (state.on_error)(state.cancel_error)
    }
  }
}
