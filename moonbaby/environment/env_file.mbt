// Babylon.js `.env` container parser.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/loader-env/env-parse.ts.

///|
let env_magic_bytes : Bytes = b"\x86\x16\x87\x96\xf6\xd6\x96\x36"

///|
fn json_field_num(obj : Map[String, Json], key : String) -> Double? {
  match obj.get(key) {
    Some(Json::Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
/// Parses a `.env` file buffer into its irradiance polynomial and per-face
/// encoded image byte payloads (upstream `parseEnvFile`). Face payloads are
/// ordered flat `mip0_face0..5, mip1_face0..5, ...` (index `mip * 6 + face`).
pub fn parse_env_file(bytes : Bytes) -> ParsedEnv raise EnvironmentError {
  if bytes.length() < 8 {
    raise EnvironmentError::InvalidEnv("Invalid .env file: bad magic")
  }
  for i in 0..<8 {
    if bytes[i] != env_magic_bytes[i] {
      raise EnvironmentError::InvalidEnv("Invalid .env file: bad magic")
    }
  }
  let mut nul_pos = 8
  while nul_pos < bytes.length() && bytes[nul_pos] != 0 {
    nul_pos += 1
  }
  if nul_pos >= bytes.length() {
    raise EnvironmentError::InvalidEnv(
      "Invalid .env file: missing NUL terminator",
    )
  }
  let json_str = @utf8.decode_lossy(bytes.exact_view(start=8, end=nul_pos))
  let json = @json.parse(json_str) catch {
    _ =>
      raise EnvironmentError::InvalidEnv(
        "Invalid .env file: invalid JSON manifest",
      )
  }
  let root = match json {
    Json::Object(map) => map
    _ =>
      raise EnvironmentError::InvalidEnv(
        "Invalid .env file: manifest must be an object",
      )
  }
  let width_d = match json_field_num(root, "width") {
    Some(w) => w
    None =>
      raise EnvironmentError::InvalidEnv("Invalid .env file: invalid width")
  }
  if width_d < 1.0 || width_d > 2147483647.0 || width_d != width_d.floor() {
    raise EnvironmentError::InvalidEnv("Invalid .env file: invalid width")
  }
  let width = width_d.to_int()
  let mip_count = @texture.mip_level_count(width, width)
  let image_type = match root.get("imageType") {
    Some(Json::String(s)) if s != "" => s
    _ => "image/png"
  }
  let irr_obj = match root.get("irradiance") {
    Some(Json::Object(m)) => m
    _ =>
      raise EnvironmentError::InvalidEnv(
        "Invalid .env file: missing irradiance",
      )
  }
  let sh_keys = ["x", "y", "z", "xx", "yy", "zz", "yz", "zx", "xy"]
  let irradiance = FixedArray::make(27, 0.0)
  for i in 0..<9 {
    let arr = match irr_obj.get(sh_keys[i]) {
      Some(Json::Array(a)) if a.length() >= 3 => a
      _ =>
        raise EnvironmentError::InvalidEnv(
          "Invalid .env file: invalid irradiance coefficients",
        )
    }
    for c in 0..<3 {
      match arr[c] {
        Json::Number(n, ..) =>
          irradiance[i * 3 + c] = @float.Float::from_double(n).to_double()
        _ =>
          raise EnvironmentError::InvalidEnv(
            "Invalid .env file: invalid irradiance coefficients",
          )
      }
    }
  }
  let spec_obj = match root.get("specular") {
    Some(Json::Object(m)) => m
    _ =>
      raise EnvironmentError::InvalidEnv(
        "Invalid .env file: missing specular mipmaps",
      )
  }
  let mipmaps = match spec_obj.get("mipmaps") {
    Some(Json::Array(a)) => a
    _ =>
      raise EnvironmentError::InvalidEnv(
        "Invalid .env file: missing specular mipmaps",
      )
  }
  let binary_start = nul_pos + 1
  let face_bytes : Array[Bytes] = []
  let face_offsets : Array[Int32] = []
  for entry in mipmaps {
    let obj = match entry {
      Json::Object(m) => m
      _ =>
        raise EnvironmentError::InvalidEnv(
          "Invalid .env file: invalid mipmap entry",
        )
    }
    let pos_d = json_field_num(obj, "position")
    let len_d = json_field_num(obj, "length")
    match (pos_d, len_d) {
      (Some(p), Some(l)) => {
        if p < 0.0 || l < 0.0 {
          raise EnvironmentError::InvalidEnv(
            "Invalid .env file: mipmap slice out of bounds",
          )
        }
        if p > 2147483647.0 ||
          l > 2147483647.0 ||
          p != p.floor() ||
          l != l.floor() {
          raise EnvironmentError::InvalidEnv(
            "Invalid .env file: invalid mipmap position/length",
          )
        }
        // Check against the remaining bytes while still using exact Doubles;
        // narrowing or adding first could overflow Int32 and abort exact_view.
        let remaining = (bytes.length() - binary_start).to_double()
        if p > remaining || l > remaining - p {
          raise EnvironmentError::InvalidEnv(
            "Invalid .env file: mipmap slice out of bounds",
          )
        }
        let p_i = p.to_int()
        let l_i = l.to_int()
        let start = binary_start + p_i
        face_offsets.push(start)
        face_bytes.push(bytes.exact_view(start~, end=start + l_i).to_owned())
      }
      _ =>
        raise EnvironmentError::InvalidEnv(
          "Invalid .env file: invalid mipmap position/length",
        )
    }
  }
  {
    face_bytes,
    face_offsets,
    irradiance_sh: irradiance,
    width,
    mip_count,
    image_type,
  }
}
