// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/camera/arc-rotate-controls.ts (S2 subset: primary-button orbit + wheel
// zoom + inertia; panning, touch pinch, keyboard and options omitted — see
// docs/divergences.md).

///|
let rotation_epsilon : Double = 0.001

///|
let radius_epsilon : Double = 0.001

///|
fn decay_inertia(offset : Double, factor : Double, epsilon : Double) -> Double {
  let next = offset * factor
  if next.abs() < epsilon {
    0.0
  } else {
    next
  }
}

///|
fn clamp_beta(beta : Double) -> Double {
  beta.max(0.01).min(3.141592653589793 - 0.01)
}

///|
/// Attach orbit and zoom controls to an `ArcRotateCamera` on a DOM canvas.
///
/// Primary-button drag accumulates into `inertial_alpha_offset` /
/// `inertial_beta_offset`; the mouse wheel accumulates into
/// `inertial_radius_offset` and calls `preventDefault` (listeners registered
/// with `{ passive: false }`). When `scene` is given, inertia is applied each
/// frame through `on_before_render` and decays by `camera.inertia`, matching
/// upstream (`alpha += alphaOffset`, `beta` clamped to `[0.01, PI - 0.01]`,
/// `radius -= radiusOffset` clamped to `>= 0.01`).
///
/// Returns an idempotent cleanup function that removes the canvas listeners
/// and the scene's inertia hook.
pub fn attach_control(
  camera : @core.ArcRotateCamera,
  canvas : @js.JsValue,
  scene? : @core.SceneContext,
) -> () -> Unit {
  let is_dragging = Ref::{ val: false, }
  let last_x = Ref::{ val: 0.0, }
  let last_y = Ref::{ val: 0.0, }
  let detached = Ref::{ val: false, }

  let on_pointer_down = fn(e : @js.JsValue) {
    let pointer_id = js_get(e, "pointerId")
    let _ = js_call(canvas, "setPointerCapture", [pointer_id])
    last_x.val = js_get(e, "clientX").as_double()
    last_y.val = js_get(e, "clientY").as_double()
    if js_get(e, "button").as_int() == 0 {
      is_dragging.val = true
    }
  }

  let on_pointer_move = fn(e : @js.JsValue) {
    let x = js_get(e, "clientX").as_double()
    let y = js_get(e, "clientY").as_double()
    let dx = x - last_x.val
    let dy = y - last_y.val
    last_x.val = x
    last_y.val = y
    if is_dragging.val {
      let angular_sensibility = camera.angular_sensibility
      camera.set_inertial_alpha_offset(
        camera.inertial_alpha_offset - dx / angular_sensibility,
      )
      camera.set_inertial_beta_offset(
        camera.inertial_beta_offset - dy / angular_sensibility,
      )
    }
  }

  let on_pointer_up = fn(e : @js.JsValue) {
    let pointer_id = js_get(e, "pointerId")
    let _ = js_call(canvas, "releasePointerCapture", [pointer_id])
    is_dragging.val = false
  }

  let on_wheel = fn(e : @js.JsValue) {
    let _ = js_call(e, "preventDefault", [])
    let delta_y = js_get(e, "deltaY").as_double()
    camera.set_inertial_radius_offset(
      camera.inertial_radius_offset -
      delta_y * camera.radius / (camera.wheel_precision * 1000.0),
    )
  }

  let on_contextmenu = fn(e : @js.JsValue) {
    let _ = js_call(e, "preventDefault", [])
  }

  let apply_inertia = fn(_delta_ms : Double) {
    let alpha_offset = camera.inertial_alpha_offset
    let beta_offset = camera.inertial_beta_offset
    if alpha_offset != 0.0 || beta_offset != 0.0 {
      camera.set_alpha(camera.alpha + alpha_offset)
      camera.set_beta(clamp_beta(camera.beta + beta_offset))
      camera.set_inertial_alpha_offset(
        decay_inertia(alpha_offset, camera.inertia, rotation_epsilon),
      )
      camera.set_inertial_beta_offset(
        decay_inertia(beta_offset, camera.inertia, rotation_epsilon),
      )
    }
    let radius_offset = camera.inertial_radius_offset
    if radius_offset != 0.0 {
      camera.set_radius((camera.radius - radius_offset).max(0.01))
      camera.set_inertial_radius_offset(
        decay_inertia(radius_offset, camera.inertia, radius_epsilon),
      )
    }
  }

  match scene {
    Some(scene_ctx) => @core.on_before_render(scene_ctx, apply_inertia)
    None => ()
  }

  let non_passive_events = [
    ("wheel", on_wheel, true),
    ("contextmenu", on_contextmenu, true),
  ]
  let passive_events = [
    ("pointerdown", on_pointer_down, false),
    ("pointermove", on_pointer_move, false),
    ("pointerup", on_pointer_up, false),
  ]
  for entry in passive_events {
    js_add_listener(canvas, entry.0, entry.1, entry.2)
  }
  for entry in non_passive_events {
    js_add_listener(canvas, entry.0, entry.1, entry.2)
  }

  fn() -> Unit {
    if detached.val {
      return
    }
    detached.val = true
    match scene {
      Some(scene_ctx) => scene_ctx.remove_before_render(apply_inertia)
      None => ()
    }
    for entry in passive_events {
      js_remove_listener(canvas, entry.0, entry.1)
    }
    for entry in non_passive_events {
      js_remove_listener(canvas, entry.0, entry.1)
    }
  }
}

///|
/// Look up a DOM canvas by element id (`document.getElementById`), or `None`
/// when the document or the element does not exist.
pub fn get_canvas_by_id(id : String) -> @js.JsValue? {
  let canvas = js_get_by_id(id)
  if canvas.is_nullish() {
    None
  } else {
    Some(canvas)
  }
}
