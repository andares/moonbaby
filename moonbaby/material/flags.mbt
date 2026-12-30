// Material feature bits (upstream src/material/standard/standard-flags.ts and
// src/material/pbr/pbr-flag-bits.ts, subset implemented in S4).

///|
pub const STD_HAS_DIFFUSE_TEXTURE : Int32 = 1

///|
pub const STD_DOUBLE_SIDED : Int32 = 512

///|
pub const STD_DISABLE_LIGHTING : Int32 = 16384

///|
pub const STD_MATERIAL_ALPHA_BLEND : Int32 = 65536

///|
/// Reserved Standard bit 23 (upstream lazy uv-transform fragment).
pub const STD_HAS_UV_TRANSFORM : Int32 = 8388608

///|
/// Any Standard texture feature bit (derived `NEEDS_UV`).
pub const STD_NEEDS_UV : Int32 = 127

///|
pub const PBR_HAS_NORMAL_MAP : Int32 = 1

///|
pub const PBR_HAS_EMISSIVE : Int32 = 2

///|
pub const PBR_HAS_ALPHA_TEST : Int32 = 8

///|
pub const PBR_HAS_ALPHA_BLEND : Int32 = 64

///|
pub const PBR_HAS_DOUBLE_SIDED : Int32 = 256

///|
pub const PBR_HAS_OCCLUSION : Int32 = 32768

///|
pub const PBR_HAS_EMISSIVE_COLOR : Int32 = 2097152

///|
pub const PBR2_HAS_UV_TRANSFORM : Int32 = 512

///|
pub const PBR2_HAS_BASE_COLOR_FACTOR : Int32 = 4096

///|
/// Material-owned computed feature bits (features + features2).
pub(all) struct MaterialRenderFeatures {
  features : Int32
  features2 : Int32
}

///|
pub fn MaterialRenderFeatures::new(
  features : Int32,
  features2~ : Int32 = 0,
) -> MaterialRenderFeatures {
  { features, features2, }
}

///|
/// Scene-only PBR feature bit: environment IBL (never mixed into material
/// `_render_features`, matches upstream `PBR_HAS_ENV`).
pub const PBR_HAS_ENV : Int32 = 4

///|
/// Scene-only PBR feature bit: tone mapping enabled in scene image processing.
pub const PBR_HAS_TONEMAP : Int32 = 16

///|
/// Standard feature bit for the opt-in cube reflection fragment
/// (upstream `HAS_CUBE_REFLECTION`, `1 << 17`). Does not set `STD_NEEDS_UV`.
pub const STD_HAS_CUBE_REFLECTION : Int32 = 131072
