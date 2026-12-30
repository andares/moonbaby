// Types and errors for pure environment parsing and GPU pipelines.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/loader-hdr/hdr-parser.ts,
// src/loader-env/env-parse.ts, src/loader-env/load-env.ts.

///|
/// Error raised by pure environment parsing / RGBD helpers. `message()` holds
/// the upstream error text (decoded from upstream error codes).
pub suberror EnvironmentError {
  InvalidHdr(String)
  InvalidEnv(String)
  Unsupported(String)
}

///|
pub fn EnvironmentError::message(self : EnvironmentError) -> String {
  match self {
    InvalidHdr(message) => message
    InvalidEnv(message) => message
    Unsupported(message) => message
  }
}

///|
/// Decoded RGBE panorama: `width × height` linear RGB triples (stored with
/// `Float32` rounding, matching upstream's `Float32Array` data).
pub(all) struct HdrImage {
  width : Int32
  height : Int32
  data : FixedArray[Double]
}

///|
/// Parsed `.env` container (`parseEnvFile` result): irradiance polynomial
/// (27 floats) and ordered face image byte payloads (`mip * 6 + face` order)
/// together with their byte offsets inside the source file.
pub(all) struct ParsedEnv {
  face_bytes : Array[Bytes]
  face_offsets : Array[Int32]
  irradiance_sh : FixedArray[Double]
  width : Int32
  mip_count : Int32
  image_type : String
}

// ── Golden case types (consumed by generated_environment_goldens.mbt) ─────────

///|
pub(all) struct HdrGoldenCase {
  id : String
  bytes : Bytes
  width : Int32
  height : Int32
  data : FixedArray[Double]
}

///|
pub(all) struct HdrErrorCase {
  id : String
  bytes : Bytes
  message_part : String
}

///|
pub(all) struct ShGoldenCase {
  id : String
  input : FixedArray[Double]
  width : Int32
  height : Int32
  poly : FixedArray[Double]
  harmonics : FixedArray[Double]
}

///|
pub(all) struct EnvFileGoldenCase {
  id : String
  bytes : Bytes
  width : Int32
  mip_count : Int32
  irradiance : FixedArray[Double]
  face_offsets : Array[Int32]
  face_lengths : Array[Int32]
  face_sums : Array[Int32]
}

///|
pub(all) struct EnvErrorCase {
  id : String
  bytes : Bytes
  message_part : String
}

///|
pub(all) struct PrefilterGoldenCase {
  id : String
  size : Int32
  source_mips : Int32
  gamma_space : Bool
  expected_copy : Bool
  params : Array[FixedArray[Double]]
  dispatches : Array[(Int32, Int32, Int32)]
}
