// demo/00-smoke — the S0 smoke page.
//
// Pure MoonBit: requests a WebGPU adapter and device, clears the canvas and an
// offscreen 1x1 rgba8unorm texture to rgba(51, 102, 153, 255), copies the
// texture to a buffer, maps it and writes the read-back pixel into the DOM
// (#smoke-status). tools/smoke_chrome.sh runs this in headless Chrome.

///|
extern "js" fn set_status(text : String) -> Unit = "(t) => { const el = document.getElementById('smoke-status'); if (el) el.textContent = t; }"

///|
extern "js" fn canvas_element() -> @js.JsValue = "() => document.getElementById('gpu')"

///|
const CLEAR_R : Double = 0.2

///|
const CLEAR_G : Double = 0.4

///|
const CLEAR_B : Double = 0.6

///|
const CLEAR_A : Double = 1.0

///|
const EXPECTED : String = "MOONBABY_SMOKE_OK 51,102,153,255"

///|
fn fail(reason : String) -> Unit {
  set_status("MOONBABY_SMOKE_FAIL " + reason)
}

///|
fn clear_and_read(
  device : @gpu.GpuDevice,
  gpu : @gpu.Gpu,
  canvas : @js.JsValue,
) -> Unit {
  match @gpu.canvas_context(canvas) {
    None => fail("canvas.getContext('webgpu') returned null")
    Some(ctx) => {
      let format = gpu.preferred_canvas_format()
      ctx.configure(device, format)
      let canvas_view = ctx.current_texture_view()
      let encoder = device.create_command_encoder()
      let pass = encoder.begin_clear_pass(
        canvas_view,
        CLEAR_R,
        CLEAR_G,
        CLEAR_B,
        CLEAR_A,
      )
      pass.end()
      device.queue().submit(encoder.finish())
      let texture = device.create_texture(
        1,
        1,
        "rgba8unorm",
        @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
      )
      let buffer = device.create_buffer(
        256,
        @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
      )
      let encoder2 = device.create_command_encoder()
      let pass2 = encoder2.begin_clear_pass(
        texture.create_view(),
        CLEAR_R,
        CLEAR_G,
        CLEAR_B,
        CLEAR_A,
      )
      pass2.end()
      encoder2.copy_texture_to_buffer(texture, buffer, 256, 1, 1)
      device.queue().submit(encoder2.finish())
      buffer.map_async_read(
        fn() {
          let bytes = buffer.mapped_bytes()
          let r = bytes[0].to_int()
          let g = bytes[1].to_int()
          let b = bytes[2].to_int()
          let a = bytes[3].to_int()
          buffer.unmap()
          if r == 51 && g == 102 && b == 153 && a == 255 {
            set_status(EXPECTED)
          } else {
            fail(
              "unexpected pixel " +
              r.to_string() +
              "," +
              g.to_string() +
              "," +
              b.to_string() +
              "," +
              a.to_string(),
            )
          }
        },
        on_error=fn(e) {
          fail("mapAsync rejected: " + @js.JsValue::as_string(e))
        },
      )
    }
  }
}

///|
fn run_with_device(
  device : @gpu.GpuDevice,
  gpu : @gpu.Gpu,
  canvas : @js.JsValue,
) -> Unit {
  clear_and_read(device, gpu, canvas)
}

///|
#export_name("run_smoke")
pub fn run_smoke() -> Unit {
  match @gpu.navigator_gpu() {
    None => fail("navigator.gpu unavailable")
    Some(gpu) => {
      let canvas = canvas_element()
      gpu.request_adapter(
        on_done=fn(adapter) {
          match adapter {
            None => fail("no adapter")
            Some(adapter) =>
              adapter.request_device(
                on_done=fn(device) {
                  match device {
                    None => fail("no device")
                    Some(device) => run_with_device(device, gpu, canvas)
                  }
                },
                on_error=fn(e) {
                  fail("requestDevice rejected: " + @js.JsValue::as_string(e))
                },
              )
          }
        },
        on_error=fn(e) {
          fail("requestAdapter rejected: " + @js.JsValue::as_string(e))
        },
      )
    }
  }
}
