// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/engine/render-target.ts

///|
/// Size source of a render target. Upstream also accepts a scaled surface size
/// (`RenderTargetSurfaceSize`); S2 omits it (see docs/divergences.md).
pub(all) enum RenderTargetSize {
  Surface(SurfaceContext)
  Pixels(Int32, Int32)
}

///|
/// Describes a render target — what attachments to create, not the GPU objects
/// themselves. GPU textures are allocated later, when the target is built.
pub(all) struct RenderTargetDescriptor {
  lbl : String?
  format : @gpu.TextureFormat?
  d_format : @gpu.TextureFormat?
  depth_clear_value : Double?
  depth_compare : @gpu.CompareFunction?
  samples : Int32
  size : RenderTargetSize
}

///|
/// A render target: the attachment description plus, once built, its GPU
/// objects. Upstream's `RenderTarget` is an opaque interface.
pub struct RenderTarget {
  descriptor : RenderTargetDescriptor
  mut size : RenderTargetSize
  mut eager : Bool
  mut color_texture : @gpu.Texture?
  mut color_view : @gpu.TextureView?
  mut depth_texture : @gpu.Texture?
  mut depth_view : @gpu.TextureView?
  mut width : Int32
  mut height : Int32
  mut built : Bool
}

///|
/// Creates a render target from its descriptor. GPU textures are allocated
/// later, when the target is built against a device and a resolved size.
pub fn create_render_target(
  descriptor : RenderTargetDescriptor,
) -> RenderTarget {
  {
    descriptor,
    size: descriptor.size,
    eager: false,
    color_texture: None,
    color_view: None,
    depth_texture: None,
    depth_view: None,
    width: 0,
    height: 0,
    built: false,
  }
}

///|
/// Releases the GPU resources owned by a render target. Eager (surface-owned)
/// targets are left alone, matching upstream.
pub fn dispose_render_target(rt : RenderTarget?) -> Unit {
  match rt {
    Some(target) => if !target.eager { destroy_render_target_textures(target) }
    None => ()
  }
}

///|
fn destroy_render_target_textures(rt : RenderTarget) -> Unit {
  match rt.color_view {
    Some(view) => view.release()
    None => ()
  }
  match rt.color_texture {
    Some(texture) => texture.destroy()
    None => ()
  }
  match rt.depth_view {
    Some(view) => view.release()
    None => ()
  }
  match rt.depth_texture {
    Some(texture) => texture.destroy()
    None => ()
  }
  rt.color_view = None
  rt.color_texture = None
  rt.depth_view = None
  rt.depth_texture = None
  rt.built = false
  rt.width = 0
  rt.height = 0
}

///|
/// Changes the size source of the render target. The attachments are rebuilt
/// on the next frame that renders into it.
pub fn RenderTarget::set_size(
  self : RenderTarget,
  size : RenderTargetSize,
) -> Unit {
  self.size = size
}

///|
/// The target's current size in device pixels.
pub fn RenderTarget::resolve_size(self : RenderTarget) -> (Int32, Int32) {
  match self.size {
    RenderTargetSize::Surface(surface) => (surface.width, surface.height)
    RenderTargetSize::Pixels(width, height) => (width, height)
  }
}

///|
/// Builds (or rebuilds) the target's owned attachments for `width` × `height`.
fn build_render_target(
  rt : RenderTarget,
  device : @gpu.Device,
  width : Int32,
  height : Int32,
) -> Unit {
  destroy_render_target_textures(rt)
  let label = rt.descriptor.lbl.unwrap_or("render-target")
  match rt.descriptor.format {
    Some(format) => {
      let texture = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(width, height),
          format,
          @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
          label=label + "-color",
          sample_count=rt.descriptor.samples,
        ),
      )
      rt.color_texture = Some(texture)
      rt.color_view = Some(texture.create_view())
    }
    None => ()
  }
  match rt.descriptor.d_format {
    Some(format) => {
      let texture = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(width, height),
          format,
          @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
          label=label + "-depth",
          sample_count=rt.descriptor.samples,
        ),
      )
      rt.depth_texture = Some(texture)
      rt.depth_view = Some(texture.create_view())
    }
    None => ()
  }
  rt.width = width
  rt.height = height
  rt.built = true
}
