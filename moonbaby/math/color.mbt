// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/math/color.ts.

///|
/// Convert linear [0,1] to sRGB [0,255] using the IEC 61966-2-1 transfer curve.
pub fn linear_to_srgb_byte(v : Double) -> Int32 {
  let c = 0.0.max(v).min(1.0)
  let encoded = if c <= 0.0031308 {
    c * 12.92
  } else {
    1.055 * @cmath.pow(c, 1.0 / 2.4) - 0.055
  }
  (encoded * 255.0).round().to_int()
}

///|
/// Inverse of `linear_to_srgb_byte` — sRGB byte [0,255] → linear [0,1].
pub fn srgb_byte_to_linear(b : Double) -> Double {
  let clamped = b.max(0.0).min(255.0)
  let c = clamped / 255.0
  if c <= 0.04045 {
    c / 12.92
  } else {
    @cmath.pow((c + 0.055) / 1.055, 2.4)
  }
}

///|
/// Convert a packed 0xRRGGBB sRGB color to a linear-RGBA tuple.
pub fn packed_srgb_to_linear_rgba(
  packed : Int32,
  alpha~ : Double = 1.0,
) -> CompatColor4 {
  (
    srgb_byte_to_linear(((packed >> 16) & 255).to_double()),
    srgb_byte_to_linear(((packed >> 8) & 255).to_double()),
    srgb_byte_to_linear((packed & 255).to_double()),
    alpha,
  )
}
