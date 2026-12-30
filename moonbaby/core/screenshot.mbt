// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/engine/screenshot.ts,
// src/engine/screenshot-readback.ts.

///|
/// A captured frame: tightly packed, opaque RGBA8 rows, top row first.
/// BGRA swapchains are swizzled to RGBA and alpha is forced to 255, matching
/// upstream `Screenshot` (suitable for `ImageData`).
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
/// serviced frame share a single GPU copy. If the previous staging-buffer map
/// is still in flight, requests remain queued until it settles.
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
  if self.capture_queue.length() == 0 || !self.copy_src || self.capture_busy {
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
  // The staging buffer is reused only after this batch's asynchronous map has
  // finished. Requests queued meanwhile stay in `capture_queue` for a later
  // frame; copying into or mapping an already-pending buffer is invalid.
  self.capture_busy = true
  Some(batch)
}

///|
/// Maps the staging buffer after submit and delivers the unpacked pixels to
/// every request serviced by this capture batch.
fn SurfaceContext::finish_capture(
  self : SurfaceContext,
  batch : CaptureBatch,
) -> Unit {
  let bgra = self.format.to_string().has_prefix("bgra")
  batch.staging.map_async_read(
    on_done=fn() {
      self.capture_busy = false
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
        // Unpack row by row (the mapped stride is 256-aligned) instead of
        // deriving the row/column/channel of every byte with divisions: the
        // readback is full-frame, so this loop is the per-frame hot spot.
        let row_bytes = batch.width * 4
        let out = @buffer.Buffer::Buffer(capacity=row_bytes * batch.height)
        for row in 0..<batch.height {
          let base = row * batch.bytes_per_row
          if bgra {
            for x in 0..<batch.width {
              let i = base + x * 4
              out.write_byte(mapped[i + 2])
              out.write_byte(mapped[i + 1])
              out.write_byte(mapped[i])
              // Upstream screenshots are always opaque: canvas alpha is not a
              // meaningful saved-image alpha channel.
              out.write_byte(b'\xff')
            }
          } else {
            for x in 0..<batch.width {
              let i = base + x * 4
              out.write_byte(mapped[i])
              out.write_byte(mapped[i + 1])
              out.write_byte(mapped[i + 2])
              out.write_byte(b'\xff')
            }
          }
        }
        let data = out.to_bytes()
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
      self.capture_busy = false
      for request in batch.pending {
        (request.on_error)(MoonbabyError::gpu(err))
      }
    },
  )
}
