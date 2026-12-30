// Texture creation, cloning and reference-counted release.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/texture/pixels-texture.ts, src/texture/external-image-texture.ts,
// src/texture/texture-2d.ts (`cloneTexture2D`), src/resource/texture-acquire.ts,
// src/resource/texture-allocation-release.ts.

///|
let texture_usage_rgba : Int32 = @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
  @gpu.TEXTURE_USAGE_COPY_DST

///|
let texture_usage_rgba_mip : Int32 = @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
  @gpu.TEXTURE_USAGE_COPY_DST |
  @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT

///|
/// Creates a `Texture2D` from a tightly packed RGBA8 byte buffer
/// (`width * height * 4` bytes, row-major, top-to-bottom, straight alpha).
/// Passing `None` creates an all-zero texture (WebGPU zero-initializes
/// textures). Defaults match upstream: clamp-to-edge addressing, nearest
/// filtering, non-sRGB format, no mipmaps.
pub fn create_texture_2d_from_pixels(
  device : @gpu.Device,
  data : Bytes?,
  width : Int32,
  height : Int32,
  options? : PixelsTexture2DOptions,
) -> Texture2D raise TextureError {
  if width < 1 || height < 1 {
    raise TextureError::InvalidSize(
      "createTexture2DFromPixels: width/height must be >= 1 (got " +
      width.to_string() +
      "x" +
      height.to_string() +
      ")",
    )
  }
  let expected = width * height * 4
  match data {
    Some(bytes) =>
      if bytes.length() < expected {
        raise TextureError::DataTooShort(
          "createTexture2DFromPixels: data too short — need " +
          expected.to_string() +
          " bytes for " +
          width.to_string() +
          "x" +
          height.to_string() +
          " RGBA, got " +
          bytes.length().to_string(),
        )
      }
    None => ()
  }
  let opts = match options {
    Some(o) => o
    None => PixelsTexture2DOptions::new()
  }
  let format = if opts.srgb.unwrap_or(false) {
    @gpu.TextureFormat::Rgba8UnormSrgb
  } else {
    @gpu.TextureFormat::Rgba8Unorm
  }
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(width, height),
      format,
      texture_usage_rgba,
      label="pixels-texture",
    ),
  )
  match data {
    Some(bytes) =>
      device
      .queue()
      .write_texture(
        @gpu.TexelCopyTextureInfo::{
          texture,
          mip_level: 0,
          origin: @gpu.Origin3D::new(),
          aspect: @gpu.TextureAspect::All,
        },
        bytes,
        @gpu.TexelCopyBufferLayout::{
          offset: 0L,
          bytes_per_row: Some(width * 4),
          rows_per_image: Some(height),
        },
        @gpu.Extent3D::new(width, height),
      )
    None => ()
  }
  let sampler = sampler_for_texture(
    device,
    address_mode_u=opts.address_mode_u,
    address_mode_v=opts.address_mode_v,
    min_filter=opts.min_filter,
    mag_filter=opts.mag_filter,
    default_address=@gpu.AddressMode::ClampToEdge,
    default_filter=@gpu.FilterMode::Nearest,
  )
  let tex = Texture2D::{
    texture,
    view: texture.create_view(),
    sampler,
    width,
    height,
    u_scale: None,
    v_scale: None,
    u_offset: None,
    v_offset: None,
    u_ang: None,
    invert_y: None,
    _has_tx: None,
    _tex_coord: None,
  }
  acquire_texture(tex)
  tex
}

///|
/// Creates a `Texture2D` from an already-decoded external image source (a GPU
/// contract `ExternalImageSource`; the browser boundary wraps an `ImageBitmap`
/// / canvas / video element with `gpu/js.external_image`). Uploads via
/// `queue.copyExternalImageToTexture`, generates a full mip chain when
/// `mipMaps` is on (default true), and uses upstream's defaults: repeat
/// addressing, linear filtering, `invertY` on, non-sRGB, straight alpha.
pub fn create_texture_2d_from_external_source(
  device : @gpu.Device,
  source : @gpu.ExternalImageSource,
  width : Int32,
  height : Int32,
  options? : ExternalImageTexture2DOptions,
) -> Texture2D raise TextureError {
  if width < 1 || height < 1 {
    raise TextureError::InvalidSize(
      "createTexture2DFromExternalImage: width/height must be >= 1 (got " +
      width.to_string() +
      "x" +
      height.to_string() +
      ")",
    )
  }
  let opts = match options {
    Some(o) => o
    None => ExternalImageTexture2DOptions::new()
  }
  let mip_maps = opts.mip_maps.unwrap_or(true)
  let format = if opts.srgb.unwrap_or(false) {
    @gpu.TextureFormat::Rgba8UnormSrgb
  } else {
    @gpu.TextureFormat::Rgba8Unorm
  }
  let levels = if mip_maps { mip_level_count(width, height) } else { 1 }
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(width, height),
      format,
      texture_usage_rgba_mip,
      label="external-image-texture",
      mip_level_count=levels,
    ),
  )
  let queue = device.queue()
  queue.copy_external_image_to_texture(
    @gpu.CopyExternalImageSourceInfo::{
      source,
      origin: None,
      flip_y: opts.invert_y.unwrap_or(true),
    },
    @gpu.CopyExternalImageDestInfo::{
      texture,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
      color_space: None,
      premultiplied_alpha: opts.premultiply_alpha.unwrap_or(false),
    },
    @gpu.Extent3D::new(width, height),
  )
  if levels > 1 {
    generate_mipmaps(device, texture, format)
  }
  let min_filter = opts.min_filter.unwrap_or(@gpu.FilterMode::Linear)
  let mag_filter = opts.mag_filter.unwrap_or(@gpu.FilterMode::Linear)
  let sampler = sampler_for_texture(
    device,
    address_mode_u=opts.address_mode_u,
    address_mode_v=opts.address_mode_v,
    min_filter=Some(min_filter),
    mag_filter=Some(mag_filter),
    mipmap_filter=Some(
      if mip_maps {
        @gpu.MipmapFilterMode::Linear
      } else {
        @gpu.MipmapFilterMode::Nearest
      },
    ),
    default_address=@gpu.AddressMode::Repeat,
    default_filter=@gpu.FilterMode::Linear,
    max_anisotropy=if min_filter == @gpu.FilterMode::Linear &&
      mag_filter == @gpu.FilterMode::Linear &&
      mip_maps {
      4
    } else {
      1
    },
  )
  let tex = Texture2D::{
    texture,
    view: texture.create_view(),
    sampler,
    width,
    height,
    u_scale: None,
    v_scale: None,
    u_offset: None,
    v_offset: None,
    u_ang: None,
    invert_y: None,
    _has_tx: None,
    _tex_coord: None,
  }
  acquire_texture(tex)
  tex
}

///|
priv struct TextureRefEntry {
  texture : @gpu.Texture
  count : Ref[Int32]
}

///|
let texture_refcounts : Array[TextureRefEntry] = []

///|
/// Increments the reference count on a texture's underlying GPU allocation.
/// The first acquire sets the count to one.
pub fn acquire_texture(texture : Texture2D) -> Unit {
  for entry in texture_refcounts {
    if physical_equal(entry.texture, texture.texture) {
      entry.count.val = entry.count.val + 1
      return
    }
  }
  texture_refcounts.push({ texture: texture.texture, count: { val: 1, }, })
}

///|
/// Decrements the reference count on a texture's underlying GPU allocation and
/// returns `true` when that release destroyed it (count reached zero or the
/// texture was never acquired, mirroring upstream's `(count ?? 1) - 1`).
pub fn release_texture(texture : Texture2D) -> Bool {
  let mut index = -1
  for i in 0..<texture_refcounts.length() {
    if physical_equal(texture_refcounts[i].texture, texture.texture) {
      index = i
    }
  }
  if index < 0 {
    texture.texture.destroy()
    return true
  }
  let entry = texture_refcounts[index]
  let next = entry.count.val - 1
  if next <= 0 {
    texture.texture.destroy()
    let _ = texture_refcounts.remove(index)
    true
  } else {
    entry.count.val = next
    false
  }
}

///|
/// Creates a fresh `Texture2D` wrapper that shares the underlying GPU texture,
/// view and sampler with `base` but carries its own UV transform (build-time
/// fields). The caller is responsible for `acquire_texture` / `release_texture`
/// pairing if the clone outlives the base, matching upstream.
pub fn clone_texture_2d(
  base : Texture2D,
  u_scale? : Double,
  v_scale? : Double,
  u_offset? : Double,
  v_offset? : Double,
  u_ang? : Double,
  sampler? : @gpu.Sampler,
  has_tx? : Bool,
  tex_coord? : Int32,
) -> Texture2D {
  Texture2D::{
    texture: base.texture,
    view: base.view,
    sampler: match sampler {
      Some(s) => s
      None => base.sampler
    },
    width: base.width,
    height: base.height,
    u_scale: match u_scale {
      Some(v) => Some(v)
      None => base.u_scale
    },
    v_scale: match v_scale {
      Some(v) => Some(v)
      None => base.v_scale
    },
    u_offset: match u_offset {
      Some(v) => Some(v)
      None => base.u_offset
    },
    v_offset: match v_offset {
      Some(v) => Some(v)
      None => base.v_offset
    },
    u_ang: match u_ang {
      Some(v) => Some(v)
      None => base.u_ang
    },
    invert_y: base.invert_y,
    _has_tx: match has_tx {
      Some(v) => Some(v)
      None => base._has_tx
    },
    _tex_coord: match tex_coord {
      Some(v) => Some(v)
      None => base._tex_coord
    },
  }
}

///|
/// Drops a creation-time ownership claim without destroying the GPU texture.
/// Used by loaders that hand ownership directly to material wrappers/renderables
/// (matching upstream textures being owned by their first renderable consumer).
pub fn disown_texture(texture : Texture2D) -> Bool {
  let mut index = -1
  for i in 0..<texture_refcounts.length() {
    if physical_equal(texture_refcounts[i].texture, texture.texture) {
      index = i
    }
  }
  if index < 0 {
    return true
  }
  let entry = texture_refcounts[index]
  if entry.count.val <= 1 {
    let _ = texture_refcounts.remove(index)
    true
  } else {
    entry.count.val = entry.count.val - 1
    false
  }
}
