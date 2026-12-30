// HUD facade, screenshot readback loop and frame helpers shared by demo pages.
// A demo page only writes scene code; the DOM contract lives here.

///|
/// One readback frame passed to the per-demo capture callback.
pub(all) struct Shot {
  data : Bytes
  width : Int32
  height : Int32
}

///|
/// Normal-mode readback waits this many frames after the last input before
/// sampling the frame (probe mode ignores it and captures every frame).
const CAPTURE_SETTLE_FRAMES : Int32 = 10

///|
/// 32-bit FNV-1a over the first `byte_count` bytes, hex-encoded.
pub fn fnv1a_hex_prefix(data : Bytes, byte_count : Int32) -> String {
  let limit = if byte_count > data.length() {
    data.length()
  } else {
    byte_count
  }
  let mut hash : UInt32 = 0x811c9dc5U
  for i in 0..<limit {
    hash = (hash ^ data[i].to_uint()) * 16777619U
  }
  let hex = hash.to_string(radix=16)
  let mut padded = hex
  while padded.length() < 8 {
    padded = "0" + padded
  }
  padded
}

///|
/// 32-bit FNV-1a over the whole frame, hex-encoded.
pub fn fnv1a_hex(data : Bytes) -> String {
  fnv1a_hex_prefix(data, data.length())
}

///|
/// `"r,g,b,a"` of pixel `(x, y)`, clamped to the image bounds.
pub fn pixel_at(
  data : Bytes,
  width : Int32,
  height : Int32,
  x : Int32,
  y : Int32,
) -> String {
  let px = if x < 0 { 0 } else if x >= width { width - 1 } else { x }
  let py = if y < 0 { 0 } else if y >= height { height - 1 } else { y }
  let offset = (py * width + px) * 4
  data[offset].to_int().to_string() +
  "," +
  data[offset + 1].to_int().to_string() +
  "," +
  data[offset + 2].to_int().to_string() +
  "," +
  data[offset + 3].to_int().to_string()
}

///|
/// Projects a world-space point through the camera into pixel coordinates of
/// a `width` x `height` readback frame.
pub fn project_point(
  camera : @core.ArcRotateCamera,
  width : Int32,
  height : Int32,
  x : Double,
  y : Double,
  z : Double,
) -> (Int32, Int32) {
  let aspect = width.to_double() / height.to_double()
  let m = @core.get_view_projection_matrix(camera, aspect)
  let clip_x = m[0] * x + m[4] * y + m[8] * z + m[12]
  let clip_y = m[1] * x + m[5] * y + m[9] * z + m[13]
  let clip_w = m[3] * x + m[7] * y + m[11] * z + m[15]
  let ndc_x = if clip_w != 0.0 { clip_x / clip_w } else { 0.0 }
  let ndc_y = if clip_w != 0.0 { clip_y / clip_w } else { 0.0 }
  let px = ((ndc_x * 0.5 + 0.5) * width.to_double()).to_int()
  let py = ((0.5 - ndc_y * 0.5) * height.to_double()).to_int()
  (px, py)
}

///|
/// Reads a pixel (`"r,g,b,a"`) from a readback frame.
pub fn Shot::pixel(self : Shot, x : Int32, y : Int32) -> String {
  pixel_at(self.data, self.width, self.height, x, y)
}

///|
/// Reads the pixel where world point `(x, y, z)` projects on screen.
pub fn Shot::projected(
  self : Shot,
  camera : @core.ArcRotateCamera,
  x : Double,
  y : Double,
  z : Double,
) -> String {
  let (px, py) = project_point(camera, self.width, self.height, x, y, z)
  self.pixel(px, py)
}

///|
/// Whole-frame FNV-1a checksum.
pub fn Shot::hash(self : Shot) -> String {
  fnv1a_hex(self.data)
}

///|
/// FNV-1a checksum of the first `byte_count` frame bytes.
pub fn Shot::prefix_hash(self : Shot, byte_count : Int32) -> String {
  fnv1a_hex_prefix(self.data, byte_count)
}

///|
/// Number of pixels whose RGB channel sum exceeds `min_sum`.
pub fn Shot::bright_pixels(self : Shot, min_sum : Int32) -> Int32 {
  let mut count = 0
  let mut idx = 0
  while idx < self.data.length() {
    let r = self.data[idx].to_int()
    let g = self.data[idx + 1].to_int()
    let b = self.data[idx + 2].to_int()
    if r + g + b > min_sum {
      count += 1
    }
    idx += 4
  }
  count
}

///|
/// Per-page HUD facade: element prefix (`demo04`) and write-once failure
/// state.
pub struct Hud {
  prefix : String
  mut failed : Bool
}

///|
/// Creates the HUD facade for element ids `<prefix>-*` and the matching
/// `MOONBABY_<PREFIX>_FAIL` status text.
pub fn hud(prefix : String) -> Hud {
  { prefix, failed: false, }
}

///|
/// Writes `text` into `#<prefix>-<field>`.
pub fn Hud::set(self : Hud, field : String, text : String) -> Unit {
  set_text(self.prefix + "-" + field, text)
}

///|
/// Writes the OK status text unless the page already failed.
pub fn Hud::ok(self : Hud, text : String) -> Unit {
  if !self.failed {
    self.set("status", text)
  }
}

///|
/// Sticky failure: console error plus `<prefix>-status` = `..._FAIL <reason>`.
pub fn Hud::fail(self : Hud, reason : String) -> Unit {
  self.failed = true
  let tag = "MOONBABY_" + self.prefix.to_upper()
  log_error(tag + "_ERROR: " + reason)
  fail_status(self.prefix + "-status", tag + "_FAIL", reason)
}

///|
/// Starts the screenshot readback loop: every frame in probe mode (`?probe=1`),
/// otherwise the first frame and one frame after each user input settles.
/// `on_shot` writes the demo-specific fields, then the OK status and the
/// monotonic `<prefix>-seq` commit barrier are written.
pub fn Hud::attach_capture(
  self : Hud,
  engine : @core.EngineContext,
  scene : @core.SceneContext,
  ok_text : String,
  on_shot~ : (Shot) -> Unit,
) -> Unit {
  let probe = query_param("probe") == "1"
  let pending : Ref[Bool] = { val: false, }
  let dirty : Ref[Bool] = { val: true, }
  let idle : Ref[Int32] = { val: CAPTURE_SETTLE_FRAMES, }
  if !probe {
    on_interaction(fn() {
      dirty.val = true
      idle.val = 0
    })
  }
  let seq : Ref[Int32] = { val: 0, }
  let surface = engine.surfaces[0]
  @core.on_before_render(scene, fn(_delta) {
    let (capture, next_dirty, next_idle) = should_capture(
      pending.val,
      dirty.val,
      idle.val,
      probe,
      CAPTURE_SETTLE_FRAMES,
    )
    if !capture {
      dirty.val = next_dirty
      idle.val = next_idle
      return
    }
    dirty.val = next_dirty
    idle.val = next_idle
    pending.val = true
    @core.capture_screenshot(
      surface,
      on_done=fn(frame) {
        pending.val = false
        on_shot(Shot::{
          data: frame.data,
          width: frame.width,
          height: frame.height,
        })
        self.ok(ok_text)
        // Monotonic commit barrier: written LAST so any reader observing a
        // given seq sees all frame fields above from that same capture.
        seq.val = seq.val + 1
        self.set("seq", seq.val.to_string())
      },
      on_error=fn(err) {
        pending.val = false
        self.fail(@core.decode_error(err))
      },
    )
  })
}
