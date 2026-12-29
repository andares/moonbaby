// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/frame-graph/frame-graph-context.ts

///|
/// Options for a standalone frame-graph rendering context.
pub(all) struct FrameGraphContextOptions {
  name : String?
  clear_color : @gpu.Color?
  update : ((Double) -> Unit)?
}

///|
/// A scene-less rendering context driven directly by a frame graph.
pub struct FrameGraphContext {
  id : Int32
  mut name : String
  surface : SurfaceContext
  frame_graph : FrameGraph
  mut clear_color : @gpu.Color
  update : ((Double) -> Unit)?
  mut registered : Bool
  mut disposed : Bool
}

///|
/// Creates a scene-less frame-graph context bound to `surface`.
pub fn create_frame_graph_context(
  surface : SurfaceContext,
  options? : FrameGraphContextOptions,
) -> FrameGraphContext {
  let opts = match options {
    Some(o) => o
    None =>
      FrameGraphContextOptions::{ name: None, clear_color: None, update: None, }
  }
  {
    id: next_entity_id(),
    name: opts.name.unwrap_or("frame-graph"),
    surface,
    frame_graph: FrameGraph::new(),
    clear_color: opts.clear_color.unwrap_or(
      @gpu.Color::new(0.0, 0.0, 0.0, a=1.0),
    ),
    update: opts.update,
    registered: false,
    disposed: false,
  }
}

///|
pub fn FrameGraphContext::set_clear_color(
  self : FrameGraphContext,
  color : @gpu.Color,
) -> Unit {
  self.clear_color = color
}

///|
pub fn FrameGraphContext::set_name(
  self : FrameGraphContext,
  name : String,
) -> Unit {
  self.name = name
}

///|
/// Runs the context's per-frame update callback.
pub fn FrameGraphContext::update(
  self : FrameGraphContext,
  delta_ms : Double,
) -> Unit {
  match self.update {
    Some(callback) => callback(delta_ms)
    None => ()
  }
}

///|
/// Registers the context on its surface and builds its frame graph. Idempotent.
pub fn register_frame_graph_context(ctx : FrameGraphContext) -> Unit {
  if ctx.disposed || ctx.registered {
    return
  }
  ctx.frame_graph.build()
  ctx.surface.contexts.push(RenderingContext::FrameGraph(ctx))
  ctx.registered = true
}

///|
/// Asynchronously registers a standalone frame-graph context: runs the task
/// preload hooks first, then builds the frame graph and attaches it to the
/// surface. A disposed context resolves without registering; a preload failure
/// calls `on_error` and does not register.
pub fn register_frame_graph_context_async(
  ctx : FrameGraphContext,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  if ctx.disposed || ctx.registered {
    on_done()
    return
  }
  ctx.frame_graph.preload(
    on_done=fn() {
      if ctx.disposed || ctx.registered {
        on_done()
        return
      }
      ctx.frame_graph.build()
      ctx.surface.contexts.push(RenderingContext::FrameGraph(ctx))
      ctx.registered = true
      on_done()
    },
    on_error~,
  )
}

///|
/// Removes the context from its surface's render list (its GPU resources stay
/// owned by the frame graph until it is disposed).
pub fn unregister_frame_graph_context(ctx : FrameGraphContext) -> Unit {
  if !ctx.registered {
    return
  }
  ctx.registered = false
  let mut index = -1
  for i in 0..<ctx.surface.contexts.length() {
    if ctx.surface.contexts[i].id() == ctx.id {
      index = i
    }
  }
  if index >= 0 {
    let _ = ctx.surface.contexts.remove(index)
  }
}

///|
/// Unregisters the context and frees the GPU resources its frame graph owns.
pub fn dispose_frame_graph_context(ctx : FrameGraphContext) -> Unit {
  if ctx.disposed {
    return
  }
  ctx.disposed = true
  unregister_frame_graph_context(ctx)
  ctx.frame_graph.dispose()
}
