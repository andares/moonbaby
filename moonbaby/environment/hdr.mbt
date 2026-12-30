// CPU RGBE (.hdr) parser and spherical harmonics extraction.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/loader-hdr/hdr-parser.ts and src/math/spherical-harmonics.ts,
// src/loader-env/load-env.ts (`polynomialToPreScaledHarmonics`).

///|
const PI : Double = 3.141592653589793

///|
fn f32_round(value : Double) -> Double {
  @float.Float::from_double(value).to_double()
}

///|
priv struct ByteCursor {
  bytes : Bytes
  mut pos : Int32
}

///|
fn ByteCursor::read_line(self : ByteCursor) -> String {
  let out : Array[Byte] = []
  while self.pos < self.bytes.length() {
    let ch = self.bytes[self.pos]
    self.pos += 1
    if ch == b'\n' {
      break
    }
    if ch != b'\r' {
      out.push(ch)
    }
  }
  let bytes = Bytes::from_array(out)
  @utf8.decode_lossy(bytes.exact_view(start=0, end=bytes.length()))
}

///|
fn is_space_byte(c : Int32) -> Bool {
  c == 32 || c == 9 || c == 13
}

///|
fn is_digit_byte(c : Int32) -> Bool {
  c >= 48 && c <= 57
}

///|
/// Parses upstream's `-Y <height> +X <width>` resolution line (regex
/// `/-Y\s+(\d+)\s+\+X\s+(\d+)/`).
fn parse_resolution_line(line : String) -> (Int32, Int32)? {
  let b = @utf8.encode(line)
  let n = b.length()
  for start in 0..<n {
    if start + 2 <= n && b[start] == b'-' && b[start + 1] == b'Y' {
      let mut i = start + 2
      let ws1 = i
      while i < n && is_space_byte(b[i].to_int()) {
        i += 1
      }
      if i == ws1 || i >= n || !is_digit_byte(b[i].to_int()) {
        continue
      }
      let mut height = 0
      while i < n && is_digit_byte(b[i].to_int()) {
        height = height * 10 + (b[i].to_int() - 48)
        i += 1
      }
      let ws2 = i
      while i < n && is_space_byte(b[i].to_int()) {
        i += 1
      }
      if i == ws2 || i + 1 >= n || b[i] != b'+' || b[i + 1] != b'X' {
        continue
      }
      i += 2
      let ws3 = i
      while i < n && is_space_byte(b[i].to_int()) {
        i += 1
      }
      if i == ws3 || i >= n || !is_digit_byte(b[i].to_int()) {
        continue
      }
      let mut width = 0
      while i < n && is_digit_byte(b[i].to_int()) {
        width = width * 10 + (b[i].to_int() - 48)
        i += 1
      }
      if width >= 1 && height >= 1 {
        return Some((height, width))
      }
    }
  }
  None
}

///|
fn rgbe_to_float(
  r : Int32,
  g : Int32,
  b : Int32,
  e : Int32,
  out : FixedArray[Double],
  off : Int32,
) -> Unit {
  if e == 0 {
    out[off] = 0.0
    out[off + 1] = 0.0
    out[off + 2] = 0.0
  } else {
    let scale = @cmath.pow(2.0, (e - 136).to_double())
    out[off] = f32_round(r.to_double() * scale)
    out[off + 1] = f32_round(g.to_double() * scale)
    out[off + 2] = f32_round(b.to_double() * scale)
  }
}

///|
fn decode_scanline(
  cursor : ByteCursor,
  width : Int32,
  data : FixedArray[Double],
  out_offset : Int32,
  scanline : FixedArray[Int32],
) -> Unit raise EnvironmentError {
  let bytes = cursor.bytes
  let len = bytes.length()
  let pos = cursor.pos
  let is_rle = width >= 8 &&
    width <= 0x7fff &&
    pos + 3 < len &&
    bytes[pos].to_int() == 2 &&
    bytes[pos + 1].to_int() == 2 &&
    (bytes[pos + 2].to_int() & 0x80) == 0
  if is_rle {
    let encoded_w = bytes[pos + 2].to_int() * 256 + bytes[pos + 3].to_int()
    if encoded_w != width {
      raise EnvironmentError::InvalidHdr(
        "Invalid HDR: RLE scanline width does not match image",
      )
    }
    cursor.pos += 4
    for ch in 0..<4 {
      let mut ptr = ch
      let mut count = 0
      while count < width {
        if cursor.pos >= len {
          raise EnvironmentError::InvalidHdr(
            "Invalid HDR: truncated RLE scanline",
          )
        }
        let a = bytes[cursor.pos].to_int()
        cursor.pos += 1
        if a == 0 {
          raise EnvironmentError::InvalidHdr(
            "Invalid HDR: zero-length RLE packet",
          )
        }
        if a > 128 {
          let run_len = a - 128
          if run_len > width - count || cursor.pos >= len {
            raise EnvironmentError::InvalidHdr(
              "Invalid HDR: RLE run exceeds scanline",
            )
          }
          let value = bytes[cursor.pos].to_int()
          cursor.pos += 1
          for _ in 0..<run_len {
            scanline[ptr] = value
            ptr += 4
          }
          count += run_len
        } else {
          if a > width - count || cursor.pos + a > len {
            raise EnvironmentError::InvalidHdr(
              "Invalid HDR: RLE literal exceeds scanline",
            )
          }
          for _ in 0..<a {
            scanline[ptr] = bytes[cursor.pos].to_int()
            cursor.pos += 1
            ptr += 4
          }
          count += a
        }
      }
    }
    for x in 0..<width {
      let base = x * 4
      rgbe_to_float(
        scanline[base],
        scanline[base + 1],
        scanline[base + 2],
        scanline[base + 3],
        data,
        out_offset + x * 3,
      )
    }
  } else {
    if cursor.pos + width * 4 > len {
      raise EnvironmentError::InvalidHdr("Invalid HDR: truncated scanline")
    }
    for x in 0..<width {
      let base = cursor.pos + x * 4
      rgbe_to_float(
        bytes[base].to_int(),
        bytes[base + 1].to_int(),
        bytes[base + 2].to_int(),
        bytes[base + 3].to_int(),
        data,
        out_offset + x * 3,
      )
    }
    cursor.pos += width * 4
  }
}

///|
/// Parses a Radiance `.hdr` (RGBE) file into linear float RGB pixels
/// (upstream `parseRGBE`).
pub fn parse_rgbe(bytes : Bytes) -> HdrImage raise EnvironmentError {
  let cursor = ByteCursor::{ bytes, pos: 0, }
  let sig = cursor.read_line()
  if !sig.has_prefix("#?") {
    raise EnvironmentError::InvalidHdr("Invalid HDR: missing #? signature")
  }
  let mut format = ""
  while cursor.pos < bytes.length() {
    let line = cursor.read_line()
    if line == "" {
      break
    }
    if line.has_prefix("FORMAT=") {
      format = line.exact_view(start=7, end=line.length()).to_owned()
    }
  }
  if format != "" && format != "32-bit_rle_rgbe" {
    raise EnvironmentError::InvalidHdr("Unsupported HDR format: " + format)
  }
  let res_line = cursor.read_line()
  let (height, width) = match parse_resolution_line(res_line) {
    Some(dims) => dims
    None =>
      raise EnvironmentError::InvalidHdr("Invalid HDR resolution: " + res_line)
  }
  let data = FixedArray::make((width * height * 3).to_int(), 0.0)
  let scanline = FixedArray::make((width * 4).to_int(), 0)
  for y in 0..<height {
    decode_scanline(cursor, width, data, y * width * 3, scanline)
  }
  { width, height, data, }
}

///|
fn sh_to_polynomial(sh : FixedArray[Double]) -> FixedArray[Double] {
  let inv_pi = 1.0 / PI
  let poly = FixedArray::make(27, 0.0)
  for ch in 0..<3 {
    let o = ch * 9
    let l00 = sh[o]
    let l1_1 = sh[o + 1]
    let l10 = sh[o + 2]
    let l11 = sh[o + 3]
    let l2_2 = sh[o + 4]
    let l2_1 = sh[o + 5]
    let l20 = sh[o + 6]
    let l21 = sh[o + 7]
    let l22 = sh[o + 8]
    poly[0 * 3 + ch] = f32_round(l11 * 1.02333 * inv_pi)
    poly[1 * 3 + ch] = f32_round(l1_1 * 1.02333 * inv_pi)
    poly[2 * 3 + ch] = f32_round(l10 * 1.02333 * inv_pi)
    poly[3 * 3 + ch] = f32_round(
      (l00 * 0.886227 - l20 * 0.247708 + l22 * 0.429043) * inv_pi,
    )
    poly[4 * 3 + ch] = f32_round(
      (l00 * 0.886227 - l20 * 0.247708 - l22 * 0.429043) * inv_pi,
    )
    poly[5 * 3 + ch] = f32_round((l00 * 0.886227 + l20 * 0.495417) * inv_pi)
    poly[6 * 3 + ch] = f32_round(l2_1 * 0.858086 * inv_pi)
    poly[7 * 3 + ch] = f32_round(l21 * 0.858086 * inv_pi)
    poly[8 * 3 + ch] = f32_round(l2_2 * 0.858086 * inv_pi)
  }
  poly
}

///|
/// Computes second-order spherical harmonics irradiance from an equirect RGB
/// panorama and converts them to Babylon's 27-float SphericalPolynomial layout
/// (upstream `computeSHFromEquirect`).
pub fn compute_sh_from_equirect(
  data : FixedArray[Double],
  width : Int32,
  height : Int32,
) -> FixedArray[Double] {
  let y00 = 0.282094791773878
  let y1 = 0.48860251190292
  let y2_2c = 1.092548430592079
  let y20c = 0.31539156525252
  let y22c = 0.54627421529604
  let sh = FixedArray::make(27, 0.0)
  let mut total_weight = 0.0
  for py in 0..<height {
    let phi = (py.to_double() + 0.5) / height.to_double() * PI
    let sin_phi = @cmath.sin(phi)
    let cos_phi = @cmath.cos(phi)
    let d_omega = sin_phi *
      (PI / height.to_double()) *
      (2.0 * PI / width.to_double())
    for px in 0..<width {
      let theta = (2.0 * (px.to_double() + 0.5) / width.to_double() - 1.0) * PI
      let x = sin_phi * @cmath.sin(theta)
      let y = cos_phi
      let z = sin_phi * @cmath.cos(theta)
      let idx = ((py * width + px) * 3).to_int()
      let mut cr = data[idx]
      let mut cg = data[idx + 1]
      let mut cb = data[idx + 2]
      let mut max_ch = cr
      if cg > max_ch {
        max_ch = cg
      }
      if cb > max_ch {
        max_ch = cb
      }
      if max_ch > 4096.0 {
        let s = 4096.0 / max_ch
        cr *= s
        cg *= s
        cb *= s
      }
      total_weight += d_omega
      let basis = [
        y00,
        y1 * y,
        y1 * z,
        y1 * x,
        y2_2c * x * y,
        y2_2c * y * z,
        y20c * (3.0 * z * z - 1.0),
        y2_2c * x * z,
        y22c * (x * x - y * y),
      ]
      for i in 0..<9 {
        let bw = basis[i] * d_omega
        sh[i] = sh[i] + cr * bw
        sh[9 + i] = sh[9 + i] + cg * bw
        sh[18 + i] = sh[18 + i] + cb * bw
      }
    }
  }
  let correction = if total_weight != 0.0 {
    4.0 * PI / total_weight
  } else {
    0.0
  }
  for i in 0..<27 {
    sh[i] = sh[i] * correction
  }
  let irrad_scale = [
    1.0,
    2.0 / 3.0,
    2.0 / 3.0,
    2.0 / 3.0,
    0.25,
    0.25,
    0.25,
    0.25,
    0.25,
  ]
  for ch in 0..<3 {
    for i in 0..<9 {
      sh[ch * 9 + i] = sh[ch * 9 + i] * irrad_scale[i]
    }
  }
  sh_to_polynomial(sh)
}

///|
/// Converts a 27-float spherical polynomial into the 36-float stride-4
/// pre-scaled harmonic layout consumed by SceneUniforms (upstream
/// `polynomialToPreScaledHarmonics`).
pub fn polynomial_to_pre_scaled_harmonics(
  poly : FixedArray[Double],
) -> FixedArray[Double] {
  let c00xy = 0.3333338747897695
  let c00z = 0.33333298856284405
  let c1 = 1.4999984284682104
  let c2 = 3.999982863580422
  let c20zz = 1.3333326611423701
  let c20xy = 0.6666653397393608
  let c22 = 1.999991431790211
  let out = FixedArray::make(36, 0.0)
  for i in 0..<3 {
    let x = poly[i]
    let y = poly[3 + i]
    let z = poly[6 + i]
    let xx = poly[9 + i]
    let yy = poly[12 + i]
    let zz = poly[15 + i]
    let yz = poly[18 + i]
    let zx = poly[21 + i]
    let xy = poly[24 + i]
    out[i] = f32_round((xx + yy) * c00xy + zz * c00z)
    out[4 + i] = f32_round(y * c1)
    out[8 + i] = f32_round(z * c1)
    out[12 + i] = f32_round(x * c1)
    out[16 + i] = f32_round(xy * c2)
    out[20 + i] = f32_round(yz * c2)
    out[24 + i] = f32_round(zz * c20zz - (xx + yy) * c20xy)
    out[28 + i] = f32_round(zx * c2)
    out[32 + i] = f32_round((xx - yy) * c22)
  }
  out
}
