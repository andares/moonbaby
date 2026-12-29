// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/camera/arc-rotate-controls.ts. S3 adds right-button panning, touch
// pinch/drag and `AttachControlOptions` predicates/mappings; keyboard control
// remains deferred (see docs/divergences.md).

///|
let rotation_epsilon : Double = 0.001

///|
let radius_epsilon : Double = 0.001

///|
let panning_epsilon : Double = 0.0001

///|
/// Pointer-button gesture mapping (upstream `ArcRotatePointerAction`).
pub(all) enum ArcRotatePointerAction {
  Rotate
  Pan
}

///|
/// Non-touch pointer button mappings (upstream `ArcRotatePointerMappings`).
pub(all) struct ArcRotatePointerMappings {
  primary_button : ArcRotatePointerAction?
  secondary_button : ArcRotatePointerAction?
}

///|
/// Creates pointer mappings; omitted buttons fall back to the upstream
/// defaults (primary rotates, secondary pans).
pub fn ArcRotatePointerMappings::new(
  primary_button? : ArcRotatePointerAction,
  secondary_button? : ArcRotatePointerAction,
) -> ArcRotatePointerMappings {
  { primary_button, secondary_button, }
}

///|
/// Optional hooks for `attach_control` (subset of upstream
/// `AttachControlOptions`: `keyboard` remains deferred).
pub(all) struct AttachControlOptions {
  pointer_mappings : ArcRotatePointerMappings?
  should_handle_pointer_down : ((@js.JsValue) -> Bool)?
  is_external_drag_active : (() -> Bool)?
  is_external_pick_pending : (() -> Bool)?
}

///|
/// Creates attach-control options; all fields are optional.
pub fn AttachControlOptions::new(
  pointer_mappings? : ArcRotatePointerMappings,
  should_handle_pointer_down? : (@js.JsValue) -> Bool,
  is_external_drag_active? : () -> Bool,
  is_external_pick_pending? : () -> Bool,
) -> AttachControlOptions {
  {
    pointer_mappings,
    should_handle_pointer_down,
    is_external_drag_active,
    is_external_pick_pending,
  }
}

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
priv struct TouchPoint {
  id : Double
  mut x : Double
  mut y : Double
}

///|
fn touch_point(touch : @js.JsValue) -> TouchPoint {
  {
    id: js_get(touch, "identifier").as_double(),
    x: js_get(touch, "clientX").as_double(),
    y: js_get(touch, "clientY").as_double(),
  }
}

///|
fn find_touch(touches : Array[TouchPoint], id : Double) -> Int32 {
  for i in 0..<touches.length() {
    if touches[i].id == id {
      return i
    }
  }
  -1
}

///|
/// Records the changed touches; returns true while two or more fingers are
/// down (referencing `touches`, the tracked list).
fn track_touches(event : @js.JsValue, touches : Array[TouchPoint]) -> Bool {
  let changed = js_get(event, "changedTouches")
  let count = js_array_len(changed)
  for i in 0..<count {
    let touch = touch_point(js_array_at(changed, i))
    let index = find_touch(touches, touch.id)
    if index >= 0 {
      touches[index].x = touch.x
      touches[index].y = touch.y
    } else {
      touches.push(touch)
    }
  }
  touches.length() >= 2
}

///|
fn pinch_distance(touches : Array[TouchPoint]) -> Double {
  let dx = touches[1].x - touches[0].x
  let dy = touches[1].y - touches[0].y
  (dx * dx + dy * dy).sqrt()
}

///|
/// Attach orbit / zoom / pan controls to an `ArcRotateCamera` on a DOM canvas.
///
/// Primary-button drag rotates (alpha/beta inertia), secondary-button drag
/// pans the target (panning inertia), the wheel zooms (radius inertia), and
/// touch input does one-finger rotate plus two-finger pinch zoom. When
/// `scene` is given, inertia is applied each frame through `on_before_render`
/// and decays by `camera.inertia` / `camera.panning_inertia`, matching
/// upstream.
///
/// Returns an idempotent cleanup function that removes the canvas listeners
/// and the scene's inertia hook.
pub fn attach_control(
  camera : @core.ArcRotateCamera,
  canvas : @js.JsValue,
  scene? : @core.SceneContext,
  options? : AttachControlOptions,
) -> () -> Unit {
  let opts = match options {
    Some(o) => o
    None => AttachControlOptions::new()
  }
  let is_dragging = Ref::{ val: false, }
  let is_panning = Ref::{ val: false, }
  let last_x = Ref::{ val: 0.0, }
  let last_y = Ref::{ val: 0.0, }
  let detached = Ref::{ val: false, }
  let active_touches : Array[TouchPoint] = []
  let pinch_start_dist = Ref::{ val: 0.0, }
  let pinch_start_radius = Ref::{ val: 0.0, }

  let on_pointer_down = fn(e : @js.JsValue) {
    match opts.should_handle_pointer_down {
      Some(predicate) => if !predicate(e) { return }
      None => ()
    }
    let pointer_id = js_get(e, "pointerId")
    let _ = js_call(canvas, "setPointerCapture", [pointer_id])
    last_x.val = js_get(e, "clientX").as_double()
    last_y.val = js_get(e, "clientY").as_double()
    let button = js_get(e, "button").as_int()
    let pointer_type = js_get(e, "pointerType").as_string()
    let mappings = opts.pointer_mappings
    let primary_action = match mappings {
      Some(m) =>
        match m.primary_button {
          Some(a) => a
          None => ArcRotatePointerAction::Rotate
        }
      None => ArcRotatePointerAction::Rotate
    }
    let secondary_action = match mappings {
      Some(m) =>
        match m.secondary_button {
          Some(a) => a
          None => ArcRotatePointerAction::Pan
        }
      None => ArcRotatePointerAction::Pan
    }
    let action : ArcRotatePointerAction? = if button == 0 {
      if pointer_type == "touch" {
        Some(ArcRotatePointerAction::Rotate)
      } else {
        Some(primary_action)
      }
    } else if button == 2 {
      Some(secondary_action)
    } else {
      None
    }
    match action {
      Some(a) => {
        is_dragging.val = match a {
          Rotate => true
          Pan => false
        }
        is_panning.val = !is_dragging.val
      }
      None => ()
    }
  }

  let on_pointer_move = fn(e : @js.JsValue) {
    let x = js_get(e, "clientX").as_double()
    let y = js_get(e, "clientY").as_double()
    let dx = x - last_x.val
    let dy = y - last_y.val
    last_x.val = x
    last_y.val = y
    if active_touches.length() >= 2 {
      return
    }
    if !is_dragging.val && !is_panning.val {
      return
    }
    match opts.is_external_drag_active {
      Some(predicate) =>
        if predicate() {
          is_dragging.val = false
          is_panning.val = false
          camera.set_inertial_alpha_offset(0.0)
          camera.set_inertial_beta_offset(0.0)
          camera.set_inertial_panning_x(0.0)
          camera.set_inertial_panning_y(0.0)
          return
        }
      None => ()
    }
    match opts.is_external_pick_pending {
      Some(predicate) => if predicate() { return }
      None => ()
    }
    if is_dragging.val {
      let angular_sensibility = camera.angular_sensibility
      camera.set_inertial_alpha_offset(
        camera.inertial_alpha_offset - dx / angular_sensibility,
      )
      camera.set_inertial_beta_offset(
        camera.inertial_beta_offset - dy / angular_sensibility,
      )
    }
    if is_panning.val {
      let panning_sensibility = camera.panning_sensibility
      camera.set_inertial_panning_x(
        camera.inertial_panning_x - dx / panning_sensibility,
      )
      camera.set_inertial_panning_y(
        camera.inertial_panning_y + dy / panning_sensibility,
      )
    }
  }

  let on_pointer_up = fn(e : @js.JsValue) {
    let pointer_id = js_get(e, "pointerId")
    let _ = js_call(canvas, "releasePointerCapture", [pointer_id])
    is_dragging.val = false
    is_panning.val = false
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

  let on_touch_start = fn(e : @js.JsValue) {
    if track_touches(e, active_touches) {
      is_dragging.val = false
      is_panning.val = false
      pinch_start_dist.val = pinch_distance(active_touches)
      pinch_start_radius.val = camera.radius
      let _ = js_call(e, "preventDefault", [])
    }
  }

  let on_touch_move = fn(e : @js.JsValue) {
    if track_touches(e, active_touches) {
      let _ = js_call(e, "preventDefault", [])
      let dist = pinch_distance(active_touches)
      if pinch_start_dist.val > 0.0 && dist > 0.0 {
        let scale = pinch_start_dist.val / dist
        let next_radius = (pinch_start_radius.val * scale).max(0.01)
        camera.set_radius(next_radius)
      }
    }
  }

  let on_touch_end = fn(e : @js.JsValue) {
    let changed = js_get(e, "changedTouches")
    let count = js_array_len(changed)
    for i in 0..<count {
      let id = js_get(js_array_at(changed, i), "identifier").as_double()
      let index = find_touch(active_touches, id)
      if index >= 0 {
        let _ = active_touches.remove(index)
      }
    }
    if active_touches.length() == 1 {
      last_x.val = active_touches[0].x
      last_y.val = active_touches[0].y
    }
    if active_touches.length() < 2 {
      pinch_start_dist.val = 0.0
    }
  }

  let prevent_default = fn(e : @js.JsValue) {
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
    let panning_x = camera.inertial_panning_x
    let panning_y = camera.inertial_panning_y
    if panning_x != 0.0 || panning_y != 0.0 {
      let raw_sin_b = @cmath.sin(camera.beta)
      let sin_b = if raw_sin_b == 0.0 { 0.0001 } else { raw_sin_b }
      let pan_scale = camera.radius /
        (if sin_b <= -1.0e-10 { -1000.0 } else { 1000.0 })
      let pan_x = panning_x * pan_scale
      let pan_y = panning_y * pan_scale
      let target = camera.target
      if sin_b.abs() < 1.0e-10 {
        target.set_x(target.x() + pan_x)
        target.set_y(target.y() + pan_y)
      } else {
        let cos_a = @cmath.cos(camera.alpha)
        let sin_a = @cmath.sin(camera.alpha)
        let pan_y_across = @cmath.cos(camera.beta) * pan_y
        let tx = target.x() - sin_a * pan_x - cos_a * pan_y_across
        let ty = target.y() + sin_b * pan_y
        let tz = target.z() + cos_a * pan_x - sin_a * pan_y_across
        target.set(tx, ty, tz)
      }
      camera.set_inertial_panning_x(
        decay_inertia(panning_x, camera.panning_inertia, panning_epsilon),
      )
      camera.set_inertial_panning_y(
        decay_inertia(panning_y, camera.panning_inertia, panning_epsilon),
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
    ("touchstart", on_touch_start, true),
    ("touchmove", on_touch_move, true),
    ("gesturestart", prevent_default, true),
    ("gesturechange", prevent_default, true),
    ("gestureend", prevent_default, true),
  ]
  let passive_events = [
    ("pointerdown", on_pointer_down, false),
    ("pointermove", on_pointer_move, false),
    ("pointerup", on_pointer_up, false),
    ("touchend", on_touch_end, false),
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
