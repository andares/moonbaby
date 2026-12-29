// demo/00-smoke — the smoke page (S1: contract + gpu/js backend).
//
// Pure MoonBit: requests a WebGPU adapter and device through the gpu contract,
// clears the canvas and an offscreen 1x1 rgba8unorm texture to
// rgba(51, 102, 153, 255), copies the texture to a buffer, maps it and writes
// the read-back pixel into the DOM (#smoke-status). tools/smoke_chrome.sh runs
// this in headless Chrome.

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
fn clear_pass(
  encoder : @gpu.CommandEncoder,
  view : @gpu.TextureView,
  label : String,
) -> Unit {
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label,
    color_attachments: [
      Some(@gpu.RenderPassColorAttachment::{
        view,
        resolve_target: None,
        clear_value: @gpu.Color::new(CLEAR_R, CLEAR_G, CLEAR_B, a=CLEAR_A),
        load_op: @gpu.LoadOp::Clear,
        store_op: @gpu.StoreOp::Store,
        depth_slice: None,
      }),
    ],
    depth_stencil_attachment: None,
    occlusion_query_set: None,
    timestamp_writes: None,
    max_draw_count: None,
  })
  pass.end()
}

///|
fn clear_and_read(
  device : @gpu.Device,
  gpu : @gpu.Gpu,
  canvas : @js.JsValue,
) -> Unit {
  match @gpu_js.canvas_context(canvas) {
    None => fail("canvas.getContext('webgpu') returned null")
    Some(surface) => {
      let format = gpu.preferred_canvas_format()
      surface.configure(@gpu.SurfaceConfiguration::new(device, format))
      let canvas_view = surface.get_current_texture().create_view()
      let encoder = device.create_command_encoder()
      clear_pass(encoder, canvas_view, "smoke-canvas")
      let queue = device.queue()
      queue.submit([encoder.finish()])
      let texture = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(1, 1),
          @gpu.TextureFormat::Rgba8Unorm,
          @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
        ),
      )
      let buffer = device.create_buffer(
        @gpu.BufferDescriptor::new(
          256L,
          @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
        ),
      )
      let encoder2 = device.create_command_encoder()
      clear_pass(encoder2, texture.create_view(), "smoke-offscreen")
      encoder2.copy_texture_to_buffer(
        @gpu.TexelCopyTextureInfo::{
          texture,
          mip_level: 0,
          origin: @gpu.Origin3D::new(),
          aspect: @gpu.TextureAspect::All,
        },
        @gpu.TexelCopyBufferInfo::{
          buffer,
          offset: 0L,
          bytes_per_row: Some(256),
          rows_per_image: Some(1),
        },
        @gpu.Extent3D::new(1, 1),
      )
      queue.submit([encoder2.finish()])
      buffer.map_async_read(
        on_done=fn() {
          let bytes = buffer.get_mapped_range()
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
        on_error=fn(e) { fail("mapAsync rejected: " + e.to_string()) },
      )
    }
  }
}

///|
fn run_with_device(
  device : @gpu.Device,
  gpu : @gpu.Gpu,
  canvas : @js.JsValue,
) -> Unit {
  clear_and_read(device, gpu, canvas)
}

///|
#export_name("run_smoke")
pub fn run_smoke() -> Unit {
  match @gpu_js.navigator_gpu() {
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
                  fail("requestDevice rejected: " + e.to_string())
                },
              )
          }
        },
        on_error=fn(e) { fail("requestAdapter rejected: " + e.to_string()) },
      )
    }
  }
}
