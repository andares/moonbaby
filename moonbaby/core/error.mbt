// Error type and upstream message decoding.
// Upstream throws `new Error("#<code>")` with the interpolation arguments
// attached to the error (`err.lite`); `decodeError` renders the full text from
// the code + args table (`lib/error-messages.js`, 0-based codes).

///|
/// An error raised by moonbaby. `LiteError` carries the upstream error code and
/// the arguments its message interpolates; `Gpu` wraps a contract GPU error
/// (upstream rejects with the raw WebGPU error in those cases).
pub suberror MoonbabyError {
  LiteError(Int32, Array[String])
  Gpu(@gpu.GpuError)
}

///|
/// Builds an upstream-coded error, optionally with interpolation arguments.
pub fn MoonbabyError::lite(
  code : Int32,
  args? : Array[String],
) -> MoonbabyError {
  MoonbabyError::LiteError(code, args.unwrap_or([]))
}

///|
/// Wraps a contract GPU error.
pub fn MoonbabyError::gpu(err : @gpu.GpuError) -> MoonbabyError {
  MoonbabyError::Gpu(err)
}

///|
/// Decodes an error into its message text. Unknown upstream codes render as
/// `Error #<code>`, exactly like upstream's `decodeLiteError`; GPU errors
/// render as the contract error string.
pub fn decode_error(err : MoonbabyError) -> String {
  match err {
    MoonbabyError::LiteError(code, args) =>
      match lite_error_template(code) {
        Some(template) => interpolate(template, args)
        None => "Error #" + code.to_string()
      }
    MoonbabyError::Gpu(gpu_err) => gpu_err.to_string()
  }
}

///|
/// Substitutes the stored `{a0}`..`{a7}` placeholders (upstream's `${aN}`).
/// A missing argument renders as `undefined`, matching upstream's JavaScript
/// interpolation.
fn interpolate(template : String, args : Array[String]) -> String {
  let chars = template.to_array()
  let out : Array[Char] = []
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '{' && i + 1 < chars.length() && chars[i + 1] == 'a' {
      let mut matched = false
      for index in 0..<8 {
        let placeholder = "{a" + index.to_string() + "}"
        if matches_at(chars, i, placeholder) {
          let value = if index < args.length() {
            args[index]
          } else {
            "undefined"
          }
          for c in value.to_array() {
            out.push(c)
          }
          i += placeholder.length()
          matched = true
          break
        }
      }
      if matched {
        continue
      }
    }
    out.push(chars[i])
    i += 1
  }
  String::from_array(out)
}

///|
fn matches_at(chars : Array[Char], start : Int32, needle : String) -> Bool {
  let needle_chars = needle.to_array()
  if start + needle_chars.length() > chars.length() {
    return false
  }
  for offset in 0..<needle_chars.length() {
    if chars[start + offset] != needle_chars[offset] {
      return false
    }
  }
  true
}
