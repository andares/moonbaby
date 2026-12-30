// Pure 2D texture handles and creation options.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/texture/texture-2d.ts,
// src/texture/pixels-texture.ts, src/texture/external-image-texture.ts.
//
// `Texture2D` holds contract GPU handles (`@gpu.Texture` / `@gpu.TextureView` /
// `@gpu.Sampler`), never WebGPU/DOM objects (see docs/divergences.md). The
// texture package is pure and depends only on the `gpu` contract; its factory
// functions take a `@gpu.Device` instead of the `EngineContext` upstream takes
// so that the package never depends on `core` (which depends on `texture`).

///|
/// Raised by texture factories on invalid arguments (non-positive dimensions,
/// too-short pixel buffers). Upstream throws a plain `Error` with a message.
pub suberror TextureError {
  InvalidSize(String)
  DataTooShort(String)
  InvalidData(String)
  UnsupportedFormat(String)
}

///|
/// Message of a texture validation error.
pub fn TextureError::message(self : TextureError) -> String {
  match self {
    InvalidSize(message) => message
    DataTooShort(message) => message
    InvalidData(message) => message
    UnsupportedFormat(message) => message
  }
}

///|
/// A 2D texture: the GPU texture, its default view, sampler, pixel dimensions
/// and optional per-texture UV transform. The UV transform fields are
/// build-time (mutating them after a pipeline is built requires a rebuild,
/// matching upstream), see `docs/divergences.md`.
pub(all) struct Texture2D {
  texture : @gpu.Texture
  view : @gpu.TextureView
  sampler : @gpu.Sampler
  width : Int32
  height : Int32
  mut u_scale : Double?
  mut v_scale : Double?
  mut u_offset : Double?
  mut v_offset : Double?
  mut u_ang : Double?
  mut invert_y : Bool?
  mut _has_tx : Bool?
  mut _tex_coord : Int32?
}

///|
/// Sampler, format and decode options for external-image textures (subset of
/// upstream `Texture2DOptions`).
pub(all) struct Texture2DOptions {
  mip_maps : Bool?
  address_mode_u : @gpu.AddressMode?
  address_mode_v : @gpu.AddressMode?
  min_filter : @gpu.FilterMode?
  mag_filter : @gpu.FilterMode?
  invert_y : Bool?
  srgb : Bool?
  premultiply_alpha : Bool?
}

///|
/// Creates texture options; every field is optional and `None` means "use the
/// upstream default".
pub fn Texture2DOptions::new(
  mip_maps? : Bool,
  address_mode_u? : @gpu.AddressMode,
  address_mode_v? : @gpu.AddressMode,
  min_filter? : @gpu.FilterMode,
  mag_filter? : @gpu.FilterMode,
  invert_y? : Bool,
  srgb? : Bool,
  premultiply_alpha? : Bool,
) -> Texture2DOptions {
  {
    mip_maps,
    address_mode_u,
    address_mode_v,
    min_filter,
    mag_filter,
    invert_y,
    srgb,
    premultiply_alpha,
  }
}

///|
/// Sampler and format overrides for `create_texture_2d_from_pixels`.
pub(all) struct PixelsTexture2DOptions {
  address_mode_u : @gpu.AddressMode?
  address_mode_v : @gpu.AddressMode?
  min_filter : @gpu.FilterMode?
  mag_filter : @gpu.FilterMode?
  srgb : Bool?
}

///|
/// Creates pixel-texture options with the upstream defaults unset
/// (clamp-to-edge addressing, nearest filtering, non-sRGB).
pub fn PixelsTexture2DOptions::new(
  address_mode_u? : @gpu.AddressMode,
  address_mode_v? : @gpu.AddressMode,
  min_filter? : @gpu.FilterMode,
  mag_filter? : @gpu.FilterMode,
  srgb? : Bool,
) -> PixelsTexture2DOptions {
  { address_mode_u, address_mode_v, min_filter, mag_filter, srgb, }
}

///|
/// Options for `create_texture_2d_from_external_source`: the full
/// `Texture2DOptions` set (upstream's `ExternalImageTexture2DOptions` also has
/// a browser-only `maxDimension` downscale, which is not ported — see
/// `docs/divergences.md`).
pub(all) struct ExternalImageTexture2DOptions {
  mip_maps : Bool?
  address_mode_u : @gpu.AddressMode?
  address_mode_v : @gpu.AddressMode?
  min_filter : @gpu.FilterMode?
  mag_filter : @gpu.FilterMode?
  invert_y : Bool?
  srgb : Bool?
  premultiply_alpha : Bool?
}

///|
/// Creates external-image options; `None` fields take upstream defaults
/// (mipmaps on, repeat addressing, linear filtering, invertY on, non-sRGB,
/// straight alpha).
pub fn ExternalImageTexture2DOptions::new(
  mip_maps? : Bool,
  address_mode_u? : @gpu.AddressMode,
  address_mode_v? : @gpu.AddressMode,
  min_filter? : @gpu.FilterMode,
  mag_filter? : @gpu.FilterMode,
  invert_y? : Bool,
  srgb? : Bool,
  premultiply_alpha? : Bool,
) -> ExternalImageTexture2DOptions {
  {
    mip_maps,
    address_mode_u,
    address_mode_v,
    min_filter,
    mag_filter,
    invert_y,
    srgb,
    premultiply_alpha,
  }
}
