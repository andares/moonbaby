// The minimal WebGPU surface S0 needs to clear a canvas and read one pixel
// back. Full WebGPU bindings (generated from a spec) land in S1.

///|
/// `navigator.gpu`, the WebGPU entry point.
#external
pub type Gpu

///|
/// A `GPUAdapter`.
#external
pub type GpuAdapter

///|
/// A `GPUDevice`.
#external
pub type GpuDevice

///|
/// A `GPUQueue`.
#external
pub type GpuQueue

///|
/// A `GPUCanvasContext`.
#external
pub type GpuCanvasContext

///|
/// A `GPUTexture`.
#external
pub type GpuTexture

///|
/// A `GPUTextureView`.
#external
pub type GpuTextureView

///|
/// A `GPUCommandEncoder`.
#external
pub type GpuCommandEncoder

///|
/// A `GPURenderPassEncoder`.
#external
pub type GpuRenderPassEncoder

///|
/// A `GPUBuffer`.
#external
pub type GpuBuffer

///|
/// `GPUTextureUsage.COPY_SRC`.
pub const TEXTURE_USAGE_COPY_SRC : Int32 = 0x01

///|
/// `GPUTextureUsage.RENDER_ATTACHMENT`.
pub const TEXTURE_USAGE_RENDER_ATTACHMENT : Int32 = 0x10

///|
/// `GPUBufferUsage.MAP_READ`.
pub const BUFFER_USAGE_MAP_READ : Int32 = 0x0001

///|
/// `GPUBufferUsage.COPY_DST`.
pub const BUFFER_USAGE_COPY_DST : Int32 = 0x0008

// --- handle conversions (all `#external type`s are `any` at runtime) ---

///|
extern "js" fn as_gpu(v : @js.JsValue) -> Gpu = "(v) => v"

///|
extern "js" fn as_adapter(v : @js.JsValue) -> GpuAdapter = "(v) => v"

///|
extern "js" fn as_device(v : @js.JsValue) -> GpuDevice = "(v) => v"

///|
extern "js" fn as_context(v : @js.JsValue) -> GpuCanvasContext = "(v) => v"

///|
extern "js" fn as_texture(v : @js.JsValue) -> GpuTexture = "(v) => v"

///|
extern "js" fn as_texture_view(v : @js.JsValue) -> GpuTextureView = "(v) => v"

///|
extern "js" fn as_command_encoder(v : @js.JsValue) -> GpuCommandEncoder = "(v) => v"

///|
extern "js" fn as_render_pass(v : @js.JsValue) -> GpuRenderPassEncoder = "(v) => v"

///|
extern "js" fn as_buffer(v : @js.JsValue) -> GpuBuffer = "(v) => v"

// --- entry point ---

///|
extern "js" fn raw_navigator_gpu() -> @js.JsValue = "() => (typeof navigator !== 'undefined' && navigator.gpu) ? navigator.gpu : undefined"

///|
/// The browser's `navigator.gpu`, or `None` when WebGPU is unavailable
/// (for example under Node or in a non-secure context).
///
/// # Example
/// ```mbt check
/// test {
///   // The MoonBit JS test runner is Node: there is no navigator.gpu there.
///   inspect(@gpu.navigator_gpu() is None, content="true")
/// }
/// ```
pub fn navigator_gpu() -> Gpu? {
  let v = raw_navigator_gpu()
  if @js.JsValue::is_nullish(v) {
    None
  } else {
    Some(as_gpu(v))
  }
}

// --- adapter / device ---

///|
extern "js" fn raw_request_adapter(gpu : Gpu) -> @js.JsPromise = "(g) => g.requestAdapter()"

///|
/// Requests an adapter. `on_done(None)` when the browser provides none.
pub fn Gpu::request_adapter(
  self : Gpu,
  on_done~ : (GpuAdapter?) -> Unit,
  on_error? : (@js.JsValue) -> Unit,
) -> Unit {
  let promise = raw_request_adapter(self)
  @js.JsPromise::then(
    promise,
    fn(v) {
      if @js.JsValue::is_nullish(v) {
        on_done(None)
      } else {
        on_done(Some(as_adapter(v)))
      }
    },
    on_error?,
  )
}

///|
extern "js" fn raw_request_device(adapter : GpuAdapter) -> @js.JsPromise = "(a) => a.requestDevice()"

///|
/// Requests a device from the adapter. `on_done(None)` when no device is given.
pub fn GpuAdapter::request_device(
  self : GpuAdapter,
  on_done~ : (GpuDevice?) -> Unit,
  on_error? : (@js.JsValue) -> Unit,
) -> Unit {
  let promise = raw_request_device(self)
  @js.JsPromise::then(
    promise,
    fn(v) {
      if @js.JsValue::is_nullish(v) {
        on_done(None)
      } else {
        on_done(Some(as_device(v)))
      }
    },
    on_error?,
  )
}

///|
extern "js" fn raw_preferred_canvas_format(gpu : Gpu) -> String = "(g) => g.getPreferredCanvasFormat()"

///|
/// `gpu.getPreferredCanvasFormat()`.
pub fn Gpu::preferred_canvas_format(self : Gpu) -> String {
  raw_preferred_canvas_format(self)
}

// --- canvas ---

///|
extern "js" fn raw_canvas_context(canvas : @js.JsValue) -> @js.JsValue = "(c) => c.getContext('webgpu')"

///|
/// `canvas.getContext("webgpu")`; `None` when the context cannot be created.
pub fn canvas_context(canvas : @js.JsValue) -> GpuCanvasContext? {
  let v = raw_canvas_context(canvas)
  if @js.JsValue::is_nullish(v) {
    None
  } else {
    Some(as_context(v))
  }
}

///|
extern "js" fn raw_configure(
  ctx : GpuCanvasContext,
  device : GpuDevice,
  format : String,
) -> Unit = "(ctx, d, f) => { ctx.configure({ device: d, format: f, alphaMode: 'premultiplied' }); }"

///|
/// Configures the canvas context with the device and preferred format.
pub fn GpuCanvasContext::configure(
  self : GpuCanvasContext,
  device : GpuDevice,
  format : String,
) -> Unit {
  raw_configure(self, device, format)
}

///|
extern "js" fn raw_current_texture_view(ctx : GpuCanvasContext) -> @js.JsValue = "(ctx) => ctx.getCurrentTexture().createView()"

///|
/// A view of the canvas's current swap-chain texture.
pub fn GpuCanvasContext::current_texture_view(
  self : GpuCanvasContext,
) -> GpuTextureView {
  as_texture_view(raw_current_texture_view(self))
}

// --- command encoding ---

///|
extern "js" fn raw_queue(device : GpuDevice) -> GpuQueue = "(d) => d.queue"

///|
/// The device's command queue.
pub fn GpuDevice::queue(self : GpuDevice) -> GpuQueue {
  raw_queue(self)
}

///|
extern "js" fn raw_submit(
  queue : GpuQueue,
  command_buffer : @js.JsValue,
) -> Unit = "(q, b) => { q.submit([b]); }"

///|
/// Submits one command buffer to the queue.
pub fn GpuQueue::submit(self : GpuQueue, command_buffer : @js.JsValue) -> Unit {
  raw_submit(self, command_buffer)
}

///|
extern "js" fn raw_create_command_encoder(device : GpuDevice) -> @js.JsValue = "(d) => d.createCommandEncoder()"

///|
/// Starts a command encoder.
pub fn GpuDevice::create_command_encoder(self : GpuDevice) -> GpuCommandEncoder {
  as_command_encoder(raw_create_command_encoder(self))
}

///|
extern "js" fn raw_begin_clear_pass(
  encoder : GpuCommandEncoder,
  view : GpuTextureView,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> @js.JsValue = "(enc, view, r, g, b, a) => enc.beginRenderPass({ colorAttachments: [{ view, clearValue: { r, g, b, a }, loadOp: 'clear', storeOp: 'store' }] })"

///|
/// Begins a single-color-attachment render pass that clears `view` to
/// `(r, g, b, a)`.
pub fn GpuCommandEncoder::begin_clear_pass(
  self : GpuCommandEncoder,
  view : GpuTextureView,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> GpuRenderPassEncoder {
  as_render_pass(raw_begin_clear_pass(self, view, r, g, b, a))
}

///|
extern "js" fn raw_end_pass(pass : GpuRenderPassEncoder) -> Unit = "(p) => { p.end(); }"

///|
/// Ends the render pass.
pub fn GpuRenderPassEncoder::end(self : GpuRenderPassEncoder) -> Unit {
  raw_end_pass(self)
}

///|
extern "js" fn raw_finish(encoder : GpuCommandEncoder) -> @js.JsValue = "(e) => e.finish()"

///|
/// Finishes the encoder and returns the `GPUCommandBuffer` to submit.
pub fn GpuCommandEncoder::finish(self : GpuCommandEncoder) -> @js.JsValue {
  raw_finish(self)
}

// --- textures and buffers (pixel readback) ---

///|
extern "js" fn raw_create_texture(
  device : GpuDevice,
  width : Int32,
  height : Int32,
  format : String,
  usage : Int32,
) -> @js.JsValue = "(d, w, h, fmt, usage) => d.createTexture({ size: { width: w, height: h }, format: fmt, usage })"

///|
/// Creates a texture of the given size and format.
pub fn GpuDevice::create_texture(
  self : GpuDevice,
  width : Int32,
  height : Int32,
  format : String,
  usage : Int32,
) -> GpuTexture {
  as_texture(raw_create_texture(self, width, height, format, usage))
}

///|
extern "js" fn raw_create_view(texture : GpuTexture) -> @js.JsValue = "(t) => t.createView()"

///|
/// Creates a default texture view.
pub fn GpuTexture::create_view(self : GpuTexture) -> GpuTextureView {
  as_texture_view(raw_create_view(self))
}

///|
extern "js" fn raw_create_buffer(
  device : GpuDevice,
  size : Int32,
  usage : Int32,
) -> @js.JsValue = "(d, size, usage) => d.createBuffer({ size, usage })"

///|
/// Creates a buffer of `size` bytes.
pub fn GpuDevice::create_buffer(
  self : GpuDevice,
  size : Int32,
  usage : Int32,
) -> GpuBuffer {
  as_buffer(raw_create_buffer(self, size, usage))
}

///|
extern "js" fn raw_copy_texture_to_buffer(
  encoder : GpuCommandEncoder,
  texture : GpuTexture,
  buffer : GpuBuffer,
  bytes_per_row : Int32,
  width : Int32,
  height : Int32,
) -> Unit = "(enc, t, b, bpr, w, h) => { enc.copyTextureToBuffer({ texture: t }, { buffer: b, bytesPerRow: bpr, rowsPerImage: h }, { width: w, height: h }); }"

///|
/// Copies `texture` into `buffer` (row stride `bytes_per_row`, must be a
/// multiple of 256 as WebGPU requires).
pub fn GpuCommandEncoder::copy_texture_to_buffer(
  self : GpuCommandEncoder,
  texture : GpuTexture,
  buffer : GpuBuffer,
  bytes_per_row : Int32,
  width : Int32,
  height : Int32,
) -> Unit {
  raw_copy_texture_to_buffer(
    self, texture, buffer, bytes_per_row, width, height,
  )
}

///|
extern "js" fn raw_map_async_read(buffer : GpuBuffer) -> @js.JsPromise = "(b) => b.mapAsync(1)"

///|
/// Maps the buffer for reading (`mapAsync(GPUMapMode.READ)`), then calls
/// `on_done`. A rejected mapping calls `on_error` when supplied.
pub fn GpuBuffer::map_async_read(
  self : GpuBuffer,
  on_done : () -> Unit,
  on_error? : (@js.JsValue) -> Unit,
) -> Unit {
  @js.JsPromise::then(raw_map_async_read(self), fn(_) { on_done() }, on_error?)
}

///|
extern "js" fn raw_mapped_bytes(buffer : GpuBuffer) -> Bytes = "(b) => new Uint8Array(b.getMappedRange())"

///|
/// The mapped range as bytes (`new Uint8Array(buffer.getMappedRange())`).
pub fn GpuBuffer::mapped_bytes(self : GpuBuffer) -> Bytes {
  raw_mapped_bytes(self)
}

///|
extern "js" fn raw_unmap(buffer : GpuBuffer) -> Unit = "(b) => { b.unmap(); }"

///|
/// Unmaps the buffer (`buffer.unmap()`).
pub fn GpuBuffer::unmap(self : GpuBuffer) -> Unit {
  raw_unmap(self)
}
