// KTX2 / Basis Universal decoded-mip validation and GPU upload.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/texture/ktx2-loader.ts (pure GPU/format parts; the decoder script
// boundary lives in moonbaby/web).

///|
/// Decoder transcode target caps derived from enabled device features
/// (upstream `Ktx2DecoderCaps`).
pub(all) struct Ktx2DecoderCaps {
  astc : Bool
  bptc : Bool
  s3tc : Bool
  pvrtc : Bool
  etc2 : Bool
  etc1 : Bool
}

///|
/// Computes `deviceKtx2Caps` from `device.features()`.
pub fn device_ktx2_caps(device : @gpu.Device) -> Ktx2DecoderCaps {
  let f = device.features()
  let bc = f.has(@gpu.FEATURE_TEXTURE_COMPRESSION_BC)
  let etc2 = f.has(@gpu.FEATURE_TEXTURE_COMPRESSION_ETC2)
  {
    astc: f.has(@gpu.FEATURE_TEXTURE_COMPRESSION_ASTC),
    bptc: bc,
    s3tc: bc,
    pvrtc: false,
    etc2,
    etc1: etc2,
  }
}

///|
/// One decoded mip level reported by the KTX2 decoder.
pub(all) struct Ktx2DecodedMip {
  width : Int32
  height : Int32
  data : Bytes
}

///|
/// Validated structure reported by the KTX2 decoder (upstream
/// `Ktx2DecodedData` internal interface).
pub(all) struct Ktx2DecodedData {
  width : Int32
  height : Int32
  transcoded_format : Int32
  is_in_gamma_space : Bool
  has_alpha : Bool
  transcoder_name : String
  errors : String?
  mipmaps : Array[Ktx2DecodedMip]
}

///|
/// Maps a linear GPU format to its sRGB twin (identity when there is none).
/// Mirrors upstream `srgbFormat`.
pub fn srgb_format(format : @gpu.TextureFormat) -> @gpu.TextureFormat {
  match format {
    @gpu.TextureFormat::Rgba8Unorm => @gpu.TextureFormat::Rgba8UnormSrgb
    @gpu.TextureFormat::Bc1RgbaUnorm => @gpu.TextureFormat::Bc1RgbaUnormSrgb
    @gpu.TextureFormat::Bc2RgbaUnorm => @gpu.TextureFormat::Bc2RgbaUnormSrgb
    @gpu.TextureFormat::Bc3RgbaUnorm => @gpu.TextureFormat::Bc3RgbaUnormSrgb
    @gpu.TextureFormat::Bc7RgbaUnorm => @gpu.TextureFormat::Bc7RgbaUnormSrgb
    @gpu.TextureFormat::Etc2Rgb8Unorm => @gpu.TextureFormat::Etc2Rgb8UnormSrgb
    @gpu.TextureFormat::Etc2Rgb8A1Unorm =>
      @gpu.TextureFormat::Etc2Rgb8A1UnormSrgb
    @gpu.TextureFormat::Etc2Rgba8Unorm => @gpu.TextureFormat::Etc2Rgba8UnormSrgb
    @gpu.TextureFormat::Astc4X4Unorm => @gpu.TextureFormat::Astc4X4UnormSrgb
    @gpu.TextureFormat::Astc5X4Unorm => @gpu.TextureFormat::Astc5X4UnormSrgb
    @gpu.TextureFormat::Astc5X5Unorm => @gpu.TextureFormat::Astc5X5UnormSrgb
    @gpu.TextureFormat::Astc6X5Unorm => @gpu.TextureFormat::Astc6X5UnormSrgb
    @gpu.TextureFormat::Astc6X6Unorm => @gpu.TextureFormat::Astc6X6UnormSrgb
    @gpu.TextureFormat::Astc8X5Unorm => @gpu.TextureFormat::Astc8X5UnormSrgb
    @gpu.TextureFormat::Astc8X6Unorm => @gpu.TextureFormat::Astc8X6UnormSrgb
    @gpu.TextureFormat::Astc8X8Unorm => @gpu.TextureFormat::Astc8X8UnormSrgb
    @gpu.TextureFormat::Astc10X5Unorm => @gpu.TextureFormat::Astc10X5UnormSrgb
    @gpu.TextureFormat::Astc10X6Unorm => @gpu.TextureFormat::Astc10X6UnormSrgb
    @gpu.TextureFormat::Astc10X8Unorm => @gpu.TextureFormat::Astc10X8UnormSrgb
    @gpu.TextureFormat::Astc10X10Unorm => @gpu.TextureFormat::Astc10X10UnormSrgb
    @gpu.TextureFormat::Astc12X10Unorm => @gpu.TextureFormat::Astc12X10UnormSrgb
    @gpu.TextureFormat::Astc12X12Unorm => @gpu.TextureFormat::Astc12X12UnormSrgb
    other => other
  }
}

///|
fn uncompressed_info(gl_format : Int32) -> (@gpu.TextureFormat, Int32)? {
  match gl_format {
    0x8058 => Some((@gpu.TextureFormat::Rgba8Unorm, 4))
    0x8229 => Some((@gpu.TextureFormat::R8Unorm, 1))
    0x822b => Some((@gpu.TextureFormat::Rg8Unorm, 2))
    _ => None
  }
}

///|
fn make_ktx2_sampler(device : @gpu.Device, mip_count : Int32) -> @gpu.Sampler {
  let mip_mapped = mip_count > 1
  sampler_for_texture(
    device,
    min_filter=Some(@gpu.FilterMode::Linear),
    mag_filter=Some(@gpu.FilterMode::Linear),
    mipmap_filter=Some(
      if mip_mapped {
        @gpu.MipmapFilterMode::Linear
      } else {
        @gpu.MipmapFilterMode::Nearest
      },
    ),
    default_address=@gpu.AddressMode::Repeat,
    default_filter=@gpu.FilterMode::Linear,
    max_anisotropy=if mip_mapped { 4 } else { 1 },
  )
}

///|
/// Uploads decoder-produced mip levels to a `Texture2D`, selecting the
/// compressed GPU format or uncompressed RGBA8/R8/RG8 path just like
/// upstream `uploadKtx2Texture2D` / `decodeKtx2Async` validation.
pub fn upload_ktx2_decoded(
  device : @gpu.Device,
  decoded : Ktx2DecodedData,
  srgb : Bool,
) -> Texture2D raise TextureError {
  match decoded.errors {
    Some(err) => raise TextureError::InvalidData("KTX2: " + err)
    None => ()
  }
  if decoded.mipmaps.length() == 0 {
    raise TextureError::InvalidData("KTX2: decoder produced no mipmaps")
  }
  for i in 0..<decoded.mipmaps.length() {
    if decoded.mipmaps[i].data.length() == 0 {
      raise TextureError::InvalidData(
        "KTX2: decoder produced an empty mip " + i.to_string(),
      )
    }
  }
  let mips = decoded.mipmaps
  let width = mips[0].width
  let height = mips[0].height
  if width <= 0 ||
    height <= 0 ||
    decoded.width != width ||
    decoded.height != height {
    raise TextureError::InvalidData(
      "KTX2: base dimensions " +
      decoded.width.to_string() +
      "x" +
      decoded.height.to_string() +
      " do not match mip 0 " +
      width.to_string() +
      "x" +
      height.to_string(),
    )
  }
  if mips.length() > mip_level_count(width, height) {
    raise TextureError::InvalidData(
      "KTX2: too many mip levels " + mips.length().to_string(),
    )
  }
  for level in 0..<mips.length() {
    let expected_w = if width >> level > 0 { width >> level } else { 1 }
    let expected_h = if height >> level > 0 { height >> level } else { 1 }
    let mip = mips[level]
    if mip.width != expected_w || mip.height != expected_h {
      raise TextureError::InvalidData(
        "KTX2: mip " +
        level.to_string() +
        " dimensions " +
        mip.width.to_string() +
        "x" +
        mip.height.to_string() +
        ", expected " +
        expected_w.to_string() +
        "x" +
        expected_h.to_string(),
      )
    }
  }
  let usage = @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST
  let queue = device.queue()
  match get_compressed_format(decoded.transcoded_format) {
    Some(fmt) => {
      if !device.features().has(@gpu.feature_bits_of_name(fmt.feature)) {
        raise TextureError::UnsupportedFormat(
          "KTX2: device does not support " + fmt.feature,
        )
      }
      let format = if srgb {
        srgb_format(fmt.gpu_format)
      } else {
        fmt.gpu_format
      }
      // Validate every physical block footprint before allocating the texture.
      for level in 0..<mips.length() {
        let mip = mips[level]
        let blocks_per_row = (mip.width + fmt.block_w - 1) / fmt.block_w
        let blocks_high = (mip.height + fmt.block_h - 1) / fmt.block_h
        let expected = blocks_per_row.to_int64() *
          fmt.block_bytes.to_int64() *
          blocks_high.to_int64()
        if mip.data.length().to_int64() != expected {
          raise TextureError::InvalidData(
            "KTX2: compressed mip " +
            level.to_string() +
            " has " +
            mip.data.length().to_string() +
            " bytes, expected " +
            expected.to_string(),
          )
        }
      }
      let texture = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(width, height),
          format,
          usage,
          label="ktx2-texture",
          mip_level_count=mips.length(),
        ),
      )
      for level in 0..<mips.length() {
        let mip = mips[level]
        let blocks_per_row = (mip.width + fmt.block_w - 1) / fmt.block_w
        let row_bytes = blocks_per_row * fmt.block_bytes
        let copy_w = blocks_per_row * fmt.block_w
        let copy_h = (mip.height + fmt.block_h - 1) / fmt.block_h * fmt.block_h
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
        sampler: make_ktx2_sampler(device, mips.length()),
        width,
        height,
        u_scale: None,
        v_scale: None,
        u_offset: None,
        v_offset: None,
        u_ang: None,
        invert_y: Some(true),
        _has_tx: None,
        _tex_coord: None,
      }
      acquire_texture(tex)
      return tex
    }
    None => ()
  }
  match uncompressed_info(decoded.transcoded_format) {
    Some((base_format, bpp)) => {
      let format = if srgb { srgb_format(base_format) } else { base_format }
      for level in 0..<mips.length() {
        let mip = mips[level]
        let expected = mip.width.to_int64() *
          mip.height.to_int64() *
          bpp.to_int64()
        if mip.data.length().to_int64() != expected {
          raise TextureError::InvalidData(
            "KTX2: uncompressed mip " +
            level.to_string() +
            " has " +
            mip.data.length().to_string() +
            " bytes, expected " +
            expected.to_string(),
          )
        }
      }
      let texture = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(width, height),
          format,
          usage,
          label="ktx2-texture",
          mip_level_count=mips.length(),
        ),
      )
      for level in 0..<mips.length() {
        let mip = mips[level]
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
            bytes_per_row: Some(mip.width * bpp),
            rows_per_image: None,
          },
          @gpu.Extent3D::new(mip.width, mip.height, depth_or_array_layers=1),
        )
      }
      let tex = Texture2D::{
        texture,
        view: texture.create_view(),
        sampler: make_ktx2_sampler(device, mips.length()),
        width,
        height,
        u_scale: None,
        v_scale: None,
        u_offset: None,
        v_offset: None,
        u_ang: None,
        invert_y: Some(true),
        _has_tx: None,
        _tex_coord: None,
      }
      acquire_texture(tex)
      tex
    }
    None =>
      raise TextureError::UnsupportedFormat(
        "KTX2: unsupported transcoded format 0x" +
        decoded.transcoded_format.reinterpret_as_uint().to_string(radix=16),
      )
  }
}
