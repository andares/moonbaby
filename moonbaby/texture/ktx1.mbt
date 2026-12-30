// KTX1 compressed texture parsing and GPU upload.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/texture/ktx-loader.ts and src/texture/compressed-formats.ts.

///|
/// Compressed format mapping entry (GL internal format → WebGPU format,
/// required feature and block footprint).
pub(all) struct CompressedFormatInfo {
  gpu_format : @gpu.TextureFormat
  feature : String
  block_w : Int32
  block_h : Int32
  block_bytes : Int32
}

///|
pub fn CompressedFormatInfo::new(
  gpu_format : @gpu.TextureFormat,
  feature : String,
  block_w : Int32,
  block_h : Int32,
  block_bytes : Int32,
) -> CompressedFormatInfo {
  { gpu_format, feature, block_w, block_h, block_bytes, }
}

///|
const BC_FEATURE : String = "texture-compression-bc"

///|
const ETC_FEATURE : String = "texture-compression-etc2"

///|
const ASTC_FEATURE : String = "texture-compression-astc"

///|
fn bc_info(format : @gpu.TextureFormat, bytes : Int32) -> CompressedFormatInfo {
  CompressedFormatInfo::new(format, BC_FEATURE, 4, 4, bytes)
}

///|
fn etc_info(format : @gpu.TextureFormat, bytes : Int32) -> CompressedFormatInfo {
  CompressedFormatInfo::new(format, ETC_FEATURE, 4, 4, bytes)
}

///|
/// Looks up a KTX/GL `glInternalFormat` in upstream's compressed format
/// table (`getCompressedFormat`). PVRTC is excluded because WebGPU does
/// not support it.
pub fn get_compressed_format(
  gl_internal_format : Int32,
) -> CompressedFormatInfo? {
  match gl_internal_format {
    0x83f0 | 0x83f1 => Some(bc_info(@gpu.TextureFormat::Bc1RgbaUnorm, 8))
    0x83f2 => Some(bc_info(@gpu.TextureFormat::Bc2RgbaUnorm, 16))
    0x83f3 => Some(bc_info(@gpu.TextureFormat::Bc3RgbaUnorm, 16))
    0x8dbb => Some(bc_info(@gpu.TextureFormat::Bc4RUnorm, 8))
    0x8dbc => Some(bc_info(@gpu.TextureFormat::Bc4RSnorm, 8))
    0x8dbd => Some(bc_info(@gpu.TextureFormat::Bc5RgUnorm, 16))
    0x8dbe => Some(bc_info(@gpu.TextureFormat::Bc5RgSnorm, 16))
    0x8e8f => Some(bc_info(@gpu.TextureFormat::Bc6HRgbUfloat, 16))
    0x8e8e => Some(bc_info(@gpu.TextureFormat::Bc6HRgbFloat, 16))
    0x8e8c => Some(bc_info(@gpu.TextureFormat::Bc7RgbaUnorm, 16))
    0x8e8d => Some(bc_info(@gpu.TextureFormat::Bc7RgbaUnormSrgb, 16))
    0x9270 => Some(etc_info(@gpu.TextureFormat::EacR11Unorm, 8))
    0x9271 => Some(etc_info(@gpu.TextureFormat::EacR11Snorm, 8))
    0x9272 => Some(etc_info(@gpu.TextureFormat::EacRg11Unorm, 16))
    0x9273 => Some(etc_info(@gpu.TextureFormat::EacRg11Snorm, 16))
    0x9274 => Some(etc_info(@gpu.TextureFormat::Etc2Rgb8Unorm, 8))
    0x9275 => Some(etc_info(@gpu.TextureFormat::Etc2Rgb8UnormSrgb, 8))
    0x9276 => Some(etc_info(@gpu.TextureFormat::Etc2Rgb8A1Unorm, 8))
    0x9277 => Some(etc_info(@gpu.TextureFormat::Etc2Rgb8A1UnormSrgb, 8))
    0x9278 => Some(etc_info(@gpu.TextureFormat::Etc2Rgba8Unorm, 16))
    0x9279 => Some(etc_info(@gpu.TextureFormat::Etc2Rgba8UnormSrgb, 16))
    _ => astc_compressed_format(gl_internal_format)
  }
}

///|
fn astc_compressed_format(gl : Int32) -> CompressedFormatInfo? {
  let formats : Array[@gpu.TextureFormat] = [
    @gpu.TextureFormat::Astc4X4Unorm,
    @gpu.TextureFormat::Astc5X4Unorm,
    @gpu.TextureFormat::Astc5X5Unorm,
    @gpu.TextureFormat::Astc6X5Unorm,
    @gpu.TextureFormat::Astc6X6Unorm,
    @gpu.TextureFormat::Astc8X5Unorm,
    @gpu.TextureFormat::Astc8X6Unorm,
    @gpu.TextureFormat::Astc8X8Unorm,
    @gpu.TextureFormat::Astc10X5Unorm,
    @gpu.TextureFormat::Astc10X6Unorm,
    @gpu.TextureFormat::Astc10X8Unorm,
    @gpu.TextureFormat::Astc10X10Unorm,
    @gpu.TextureFormat::Astc12X10Unorm,
    @gpu.TextureFormat::Astc12X12Unorm,
  ]
  let srgb_formats : Array[@gpu.TextureFormat] = [
    @gpu.TextureFormat::Astc4X4UnormSrgb,
    @gpu.TextureFormat::Astc5X4UnormSrgb,
    @gpu.TextureFormat::Astc5X5UnormSrgb,
    @gpu.TextureFormat::Astc6X5UnormSrgb,
    @gpu.TextureFormat::Astc6X6UnormSrgb,
    @gpu.TextureFormat::Astc8X5UnormSrgb,
    @gpu.TextureFormat::Astc8X6UnormSrgb,
    @gpu.TextureFormat::Astc8X8UnormSrgb,
    @gpu.TextureFormat::Astc10X5UnormSrgb,
    @gpu.TextureFormat::Astc10X6UnormSrgb,
    @gpu.TextureFormat::Astc10X8UnormSrgb,
    @gpu.TextureFormat::Astc10X10UnormSrgb,
    @gpu.TextureFormat::Astc12X10UnormSrgb,
    @gpu.TextureFormat::Astc12X12UnormSrgb,
  ]
  let blocks : Array[(Int32, Int32)] = [
    (4, 4),
    (5, 4),
    (5, 5),
    (6, 5),
    (6, 6),
    (8, 5),
    (8, 6),
    (8, 8),
    (10, 5),
    (10, 6),
    (10, 8),
    (10, 10),
    (12, 10),
    (12, 12),
  ]
  if gl >= 0x93b0 && gl < 0x93b0 + 14 {
    let i = (gl - 0x93b0).to_int()
    let (w, h) = blocks[i]
    return Some(CompressedFormatInfo::new(formats[i], ASTC_FEATURE, w, h, 16))
  }
  if gl >= 0x93d0 && gl < 0x93d0 + 14 {
    let i = (gl - 0x93d0).to_int()
    let (w, h) = blocks[i]
    return Some(
      CompressedFormatInfo::new(srgb_formats[i], ASTC_FEATURE, w, h, 16),
    )
  }
  None
}

///|
fn string_contains_ignore_case(s : String, needle : String) -> Bool {
  let lower = s.to_lower()
  lower.find(needle) != None
}

///|
/// Maps a KTX file suffix (`-astc.ktx`, `-dxt.ktx`, `-bc.ktx`, `-etc2.ktx`) to
/// its required WebGPU feature name, or `None` if unsupported (upstream
/// `suffixToFeature`).
pub fn suffix_to_feature(suffix : String) -> String? {
  if string_contains_ignore_case(suffix, "astc") {
    Some(ASTC_FEATURE)
  } else if string_contains_ignore_case(suffix, "dxt") ||
    string_contains_ignore_case(suffix, "s3tc") ||
    string_contains_ignore_case(suffix, "bc") {
    Some(BC_FEATURE)
  } else if string_contains_ignore_case(suffix, "etc") {
    Some(ETC_FEATURE)
  } else {
    None
  }
}

///|
/// Rewrites `base_url` by inserting `suffix` before its file extension
/// (preserving query strings), matching upstream `rewriteUrl`.
pub fn rewrite_ktx_url(base_url : String, suffix : String) -> String {
  let q_pos = base_url.find("?")
  let base = match q_pos {
    Some(i) => base_url.exact_view(start=0, end=i).to_owned()
    None => base_url
  }
  let query = match q_pos {
    Some(i) => base_url.exact_view(start=i, end=base_url.length()).to_owned()
    None => ""
  }
  // Find last '.' in base.
  let mut dot = -1
  for i in 0..<base.length() {
    if base.at(i) == '.' {
      dot = i
    }
  }
  if dot < 0 {
    base + suffix + query
  } else {
    base.exact_view(start=0, end=dot).to_owned() + suffix + query
  }
}

///|
fn read_u32_le(bytes : Bytes, offset : Int32) -> Int64 {
  let b0 = bytes[offset].to_int().to_int64()
  let b1 = bytes[offset + 1].to_int().to_int64()
  let b2 = bytes[offset + 2].to_int().to_int64()
  let b3 = bytes[offset + 3].to_int().to_int64()
  ((b3 * 256L + b2) * 256L + b1) * 256L + b0
}

///|
fn slice_bytes(bytes : Bytes, offset : Int32, length : Int32) -> Bytes {
  Bytes::makei(length, fn(i) { bytes[offset + i] })
}

///|
fn hex_u32(value : Int64) -> String {
  value.to_string(radix=16)
}

///|
/// One parsed KTX1 mip level view into the source bytes.
pub(all) struct Ktx1Mip {
  data : Bytes
  width : Int32
  height : Int32
}

///|
/// Parsed KTX1 texture payload (`parseKtx1`).
pub(all) struct Ktx1Data {
  format : CompressedFormatInfo
  width : Int32
  height : Int32
  mips : Array[Ktx1Mip]
}

///|
/// Parses a KTX1 container (`parseKtx1` in upstream). Only single-face 2D
/// compressed textures with little-endian headers are accepted; mip level
/// payloads are copied into `Bytes` slices and aligned to 4 bytes.
pub fn parse_ktx1(bytes : Bytes) -> Ktx1Data raise TextureError {
  if bytes.length() < 64 {
    raise TextureError::InvalidData("KTX: file too small")
  }
  let magic : Array[Int32] = [
    0xab, 0x4b, 0x54, 0x58, 0x20, 0x31, 0x31, 0xbb, 0x0d, 0x0a, 0x1a, 0x0a,
  ]
  for i in 0..<12 {
    if bytes[i].to_int() != magic[i] {
      raise TextureError::InvalidData("KTX: invalid magic")
    }
  }
  if read_u32_le(bytes, 12) != 0x04030201 {
    raise TextureError::InvalidData("KTX: unsupported endianness")
  }
  if read_u32_le(bytes, 16) != 0 {
    raise TextureError::InvalidData(
      "KTX: not a compressed texture (glType != 0)",
    )
  }
  if read_u32_le(bytes, 24) != 0 {
    raise TextureError::InvalidData(
      "KTX: not a compressed texture (glFormat != 0)",
    )
  }
  let gl_internal_format = read_u32_le(bytes, 28)
  let format = match
    (if gl_internal_format <= 0x7fffffffL {
      get_compressed_format(gl_internal_format.to_int())
    } else {
      None
    }) {
    Some(f) => f
    None =>
      raise TextureError::InvalidData(
        "KTX: unknown glInternalFormat 0x" + hex_u32(gl_internal_format),
      )
  }
  let width64 = read_u32_le(bytes, 36)
  let height64 = read_u32_le(bytes, 40)
  let pixel_depth = read_u32_le(bytes, 44)
  let array_elements = read_u32_le(bytes, 48)
  let faces = read_u32_le(bytes, 52)
  let raw_mips = read_u32_le(bytes, 56)
  let kv_bytes = read_u32_le(bytes, 60)
  if width64 == 0L ||
    height64 == 0L ||
    width64 > 0x7fffffffL ||
    height64 > 0x7fffffffL {
    raise TextureError::InvalidData(
      "KTX: invalid dimensions " +
      width64.to_string() +
      "x" +
      height64.to_string(),
    )
  }
  let width = width64.to_int()
  let height = height64.to_int()
  if pixel_depth != 0L {
    raise TextureError::InvalidData("KTX: 3D textures not supported")
  }
  if array_elements != 0L {
    raise TextureError::InvalidData("KTX: texture arrays not supported")
  }
  if faces != 1L {
    raise TextureError::InvalidData(
      "KTX: cubemaps not supported (use loadCubeTexture)",
    )
  }
  if raw_mips > 32L {
    raise TextureError::InvalidData(
      "KTX: invalid mip level count " + raw_mips.to_string(),
    )
  }
  let mip_levels = if raw_mips > 1L { raw_mips.to_int() } else { 1 }
  if kv_bytes > (bytes.length() - 64).to_int64() {
    raise TextureError::InvalidData("KTX: key/value data overflows buffer")
  }
  let mut offset = 64L + kv_bytes
  let mips : Array[Ktx1Mip] = []
  let mut mip_w = width
  let mut mip_h = height
  for i in 0..<mip_levels {
    if offset + 4L > bytes.length().to_int64() {
      raise TextureError::InvalidData(
        "KTX: truncated at mip " + i.to_string() + " size field",
      )
    }
    let image_size = read_u32_le(bytes, offset.to_int())
    offset += 4L
    if image_size > bytes.length().to_int64() - offset {
      raise TextureError::InvalidData(
        "KTX: mip " + i.to_string() + " data overflows buffer",
      )
    }
    mips.push({
      data: slice_bytes(bytes, offset.to_int(), image_size.to_int()),
      width: mip_w,
      height: mip_h,
    })
    offset += image_size
    offset = (offset + 3L) / 4L * 4L
    mip_w = if mip_w >> 1 > 0 { mip_w >> 1 } else { 1 }
    mip_h = if mip_h >> 1 > 0 { mip_h >> 1 } else { 1 }
  }
  { format, width, height, mips, }
}

///|
fn compressed_sampler_for(
  device : @gpu.Device,
  mip_count : Int32,
  options : Texture2DOptions?,
) -> @gpu.Sampler {
  let opts = options.unwrap_or(Texture2DOptions::new())
  let min_f = opts.min_filter.unwrap_or(@gpu.FilterMode::Linear)
  let mag_f = opts.mag_filter.unwrap_or(@gpu.FilterMode::Linear)
  let mip_f = if mip_count > 1 {
    @gpu.MipmapFilterMode::Linear
  } else {
    @gpu.MipmapFilterMode::Nearest
  }
  let all_linear = min_f == @gpu.FilterMode::Linear &&
    mag_f == @gpu.FilterMode::Linear &&
    mip_f == @gpu.MipmapFilterMode::Linear
  sampler_for_texture(
    device,
    address_mode_u=opts.address_mode_u,
    address_mode_v=opts.address_mode_v,
    min_filter=Some(min_f),
    mag_filter=Some(mag_f),
    mipmap_filter=Some(mip_f),
    default_address=@gpu.AddressMode::Repeat,
    default_filter=@gpu.FilterMode::Linear,
    max_anisotropy=if all_linear { 4 } else { 1 },
  )
}

///|
/// Uploads parsed KTX1 mip data to a compressed GPU `Texture2D` using
/// block-padded physical copy extents (upstream `uploadCompressed`).
pub fn upload_ktx1(
  device : @gpu.Device,
  parsed : Ktx1Data,
  options? : Texture2DOptions,
) -> Texture2D raise TextureError {
  let fmt = parsed.format
  if !device.features().has(@gpu.feature_bits_of_name(fmt.feature)) {
    raise TextureError::UnsupportedFormat(
      "KTX: device does not support " + fmt.feature,
    )
  }
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(parsed.width, parsed.height),
      fmt.gpu_format,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST,
      label="ktx1-texture",
      mip_level_count=parsed.mips.length(),
    ),
  )
  let queue = device.queue()
  for level in 0..<parsed.mips.length() {
    let mip = parsed.mips[level]
    let blocks_per_row = (mip.width + fmt.block_w - 1) / fmt.block_w
    let row_bytes = blocks_per_row * fmt.block_bytes
    let copy_w = blocks_per_row * fmt.block_w
    let blocks_high = (mip.height + fmt.block_h - 1) / fmt.block_h
    let copy_h = blocks_high * fmt.block_h
    queue.write_texture(
      @gpu.TexelCopyTextureInfo::{
        texture,
        mip_level: level,
        origin: @gpu.Origin3D::new(),
        aspect: @gpu.TextureAspect::All,
      },
      mip.data,
      @gpu.TexelCopyBufferLayout::{
        offset: 0L,
        bytes_per_row: Some(row_bytes),
        rows_per_image: None,
      },
      @gpu.Extent3D::new(copy_w, copy_h, depth_or_array_layers=1),
    )
  }
  let tex = Texture2D::{
    texture,
    view: texture.create_view(),
    sampler: compressed_sampler_for(device, parsed.mips.length(), options),
    width: parsed.width,
    height: parsed.height,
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
  return tex
}
