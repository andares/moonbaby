// DOM boundary for GPU picking: CSS-space coordinates to backing pixels.

///|
/// Pick at CSS-space canvas coordinates, matching upstream `pickAsync`.
pub fn pick_async(
  picker : @picking.GpuPicker,
  x : Double,
  y : Double,
  options? : @picking.PickOptions,
  on_done~ : (@picking.PickingInfo) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let surface = picker.scene.surface
  let mut backing_width = surface.width
  let mut backing_height = surface.height
  let mut pick_x = x
  let mut pick_y = y
  match canvas_for_surface(surface) {
    Some(canvas) => {
      let bw = js_get(canvas, "width").as_int()
      let bh = js_get(canvas, "height").as_int()
      // A bound canvas is authoritative, including a zero backing extent.
      // Falling back to a live surface size here would turn a zero-size pick
      // into an unexpected GPU hit instead of an empty result.
      backing_width = bw
      backing_height = bh
      let cw_raw = js_get(canvas, "clientWidth").as_int()
      let ch_raw = js_get(canvas, "clientHeight").as_int()
      let cw = if cw_raw > 0 { cw_raw } else { backing_width }
      let ch = if ch_raw > 0 { ch_raw } else { backing_height }
      if cw > 0 && ch > 0 {
        pick_x = x * backing_width.to_double() / cw.to_double()
        pick_y = y * backing_height.to_double() / ch.to_double()
      }
    }
    None => ()
  }
  @picking.pick_async_pixels(
    picker,
    pick_x,
    pick_y,
    options?,
    viewport_width=backing_width,
    viewport_height=backing_height,
    on_done~,
    on_error~,
  )
}
