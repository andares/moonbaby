// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/engine/engine.ts
// (`renderFrame`).

///|
/// Acquires this surface's swapchain texture for the frame: reconfigures the
/// swapchain with `COPY_SRC` when a screenshot is queued, releases the previous
/// frame's view and publishes the new texture through the surface's `sc_rt`.
/// Returns the frame's swapchain texture so a readback copy can be recorded
/// into the same command encoder.
fn SurfaceContext::pre_frame(self : SurfaceContext) -> @gpu.Texture {
  if self.capture_queue.length() > 0 && !self.copy_src {
    self.copy_src = true
    self.surface.configure(
      @gpu.SurfaceConfiguration::new(
        self.engine.device,
        self.format,
        usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
        alpha_mode=self.alpha_mode,
      ),
    )
  }
  match self.frame_view {
    Some(view) => view.release()
    None => ()
  }
  let texture = self.surface.get_current_texture()
  let view = texture.create_view()
  self.frame_texture = Some(texture)
  self.frame_view = Some(view)
  self.width = texture.width()
  self.height = texture.height()
  self.sc_rt.color_texture = Some(texture)
  self.sc_rt.color_view = Some(view)
  self.sc_rt.width = self.width
  self.sc_rt.height = self.height
  self.sc_rt.built = true
  texture
}

///|
/// Render one frame through one shared command encoder and queue submission.
/// Omitting `surfaces` renders every registered engine surface in registration
/// order. Raises upstream error 73 when a target surface belongs to a different
/// engine; when the target surfaces have no registered rendering contexts the
/// frame is skipped (`draw_call_count` becomes 0), matching upstream.
pub fn render_frame(
  engine : EngineContext,
  delta : Double,
  surfaces? : Array[SurfaceContext],
) -> Unit raise MoonbabyError {
  let targets = match surfaces {
    Some(list) => list
    None => engine.surfaces
  }
  for surface in targets {
    if !physical_equal(surface.engine, engine) {
      raise MoonbabyError::lite(73)
    }
  }
  let mut context_count = 0
  for surface in targets {
    context_count += surface.contexts.length()
  }
  if context_count == 0 {
    engine.draw_call_count = 0
    flush_gpu_retirements(engine)
    return
  }
  let encoder = engine.device.create_command_encoder()
  engine.current_encoder = Some(encoder)
  let mut draws = 0
  let captures : Array[(SurfaceContext, CaptureBatch)] = []
  for surface in targets {
    let texture = surface.pre_frame()
    for ctx in surface.contexts {
      ctx.update(delta)
      draws += ctx.record()
    }
    match surface.service_capture(encoder, texture) {
      Some(batch) => captures.push((surface, batch))
      None => ()
    }
  }
  engine.current_encoder = None
  let command_buffer = encoder.finish()
  engine.device.queue().submit([command_buffer])
  flush_gpu_retirements(engine)
  command_buffer.release()
  encoder.release()
  engine.draw_call_count = draws
  for pair in captures {
    pair.0.finish_capture(pair.1)
  }
}
