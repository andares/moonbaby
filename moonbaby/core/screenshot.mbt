// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/engine/screenshot.ts,
// src/engine/screenshot-readback.ts.

///|
/// A captured frame: tightly packed RGBA8 rows, top row first.
pub(all) struct Screenshot {
  width : Int32
  height : Int32
  data : Bytes
}

///|
/// A queued screenshot request.
pub struct CaptureRequest {
  on_done : (Screenshot) -> Unit
  on_error : (MoonbabyError) -> Unit
}

///|
/// The metadata of one recorded capture batch: its staging buffer, frame
/// dimensions, aligned row stride and the requests it serves.
pub struct CaptureBatch {
  staging : @gpu.Buffer
  width : Int32
  height : Int32
  bytes_per_row : Int32
  pending : Array[CaptureRequest]
}

///|
/// Capture the current canvas backbuffer of a surface — the final presented
/// frame with no DOM overlay. The read is serviced on the next rendered frame:
/// the copy is recorded into that frame's command encoder and the staging
/// buffer is mapped after submit. Multiple calls queued before the next
/// serviced frame share a single GPU copy.
pub fn capture_screenshot(
  surface : SurfaceContext,
  on_done~ : (Screenshot) -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  surface.capture_queue.push(CaptureRequest::{ on_done, on_error, })
}

///|
/// copyTextureToBuffer requires the per-row stride to be a multiple of 256.
fn align_bytes_per_row(width : Int32) -> Int32 {
  (width * 4 + 255) / 256 * 256
}

///|
fn create_capture_staging(device : @gpu.Device, size : Int32) -> @gpu.Buffer {
  device.create_buffer(
    @gpu.BufferDescriptor::new(
      size.to_int64(),
      @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
      label="capture-staging",
    ),
  )
}

///|
/// Records the readback copy for every queued request into this frame's
/// encoder. Returns `None` when there is nothing to capture for this frame, or
/// when `COPY_SRC` was not enabled before the swapchain texture was acquired
/// (matching upstream `screenshot-readback.ts` — the queue stays pending and is
/// serviced on the next frame).
fn SurfaceContext::service_capture(
  self : SurfaceContext,
  encoder : @gpu.CommandEncoder,
  texture : @gpu.Texture,
) -> CaptureBatch? {
  if self.capture_queue.length() == 0 || !self.copy_src {
    return None
  }
  let width = self.width
  let height = self.height
  if width <= 0 || height <= 0 {
    return None
  }
  let bytes_per_row = align_bytes_per_row(width)
  let size = bytes_per_row * height
  let device = self.engine.device
  let staging = match self.capture_staging {
    Some(buffer) =>
      if buffer.size() == size.to_int64() {
        buffer
      } else {
        buffer.destroy()
        create_capture_staging(device, size)
      }
    None => create_capture_staging(device, size)
  }
  self.capture_staging = Some(staging)
  encoder.copy_texture_to_buffer(
    @gpu.TexelCopyTextureInfo::{
      texture,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
    },
    @gpu.TexelCopyBufferInfo::{
      buffer: staging,
      offset: 0L,
      bytes_per_row: Some(bytes_per_row),
      rows_per_image: Some(height),
    },
    @gpu.Extent3D::new(width, height),
  )
  let batch = CaptureBatch::{
    staging,
    width,
    height,
    bytes_per_row,
    pending: self.capture_queue.copy(),
  }
  self.capture_queue.clear()
  Some(batch)
}

///|
/// Maps the staging buffer after submit and delivers the unpacked pixels to
/// every request serviced by this capture batch.
fn SurfaceContext::finish_capture(
  self : SurfaceContext,
  batch : CaptureBatch,
) -> Unit {
  let _ = self
  batch.staging.map_async_read(
    on_done=fn() {
      // Read and copy out of the mapped range BEFORE `unmap()`: `unmap()`
      // detaches the mapped ArrayBuffer, which would zero `mapped.length`
      // and clear its contents underneath us.
      let mapped = batch.staging.get_mapped_range()
      let needed = batch.bytes_per_row * batch.height
      if mapped.length() < needed {
        batch.staging.unmap()
        for request in batch.pending {
          (request.on_error)(
            MoonbabyError::gpu(
              @gpu.GpuError::new(
                @gpu.GpuErrorKind::Internal,
                "capture_screenshot: mapped range " +
                mapped.length().to_string() +
                " < " +
                needed.to_string(),
              ),
            ),
          )
        }
      } else {
        let row_bytes = batch.width * 4
        let data = Bytes::makei(row_bytes * batch.height, fn(i) {
          let row = i / row_bytes
          let column = i % row_bytes
          mapped[row * batch.bytes_per_row + column]
        })
        batch.staging.unmap()
        let screenshot = Screenshot::{
          width: batch.width,
          height: batch.height,
          data,
        }
        for request in batch.pending {
          (request.on_done)(screenshot)
        }
      }
    },
    on_error=fn(err) {
      for request in batch.pending {
        (request.on_error)(MoonbabyError::gpu(err))
      }
    },
  )
}
