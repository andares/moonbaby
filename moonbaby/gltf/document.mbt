// glTF 2.0 JSON/GLB container and buffer resolution (pure).

///|
pub(all) struct GltfDocument {
  json : Map[String, Json]
  bin : Bytes
  buffer_starts : Array[Int32]
  resolved_buffers : Bool
}

///|
fn glb_u32(bytes : Bytes, off : Int32) -> UInt32 {
  let b0 = bytes[off].to_int().reinterpret_as_uint()
  let b1 = bytes[off + 1].to_int().reinterpret_as_uint()
  let b2 = bytes[off + 2].to_int().reinterpret_as_uint()
  let b3 = bytes[off + 3].to_int().reinterpret_as_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_le_u16(bytes : Bytes, off : Int32) -> Int32 {
  bytes[off].to_int() | (bytes[off + 1].to_int() << 8)
}

///|
fn read_le_i16(bytes : Bytes, off : Int32) -> Int32 {
  let raw = read_le_u16(bytes, off)
  if raw >= 32768 {
    raw - 65536
  } else {
    raw
  }
}

///|
fn read_le_u32(bytes : Bytes, off : Int32) -> Int64 {
  bytes[off].to_int().to_int64() |
  (bytes[off + 1].to_int().to_int64() << 8) |
  (bytes[off + 2].to_int().to_int64() << 16) |
  (bytes[off + 3].to_int().to_int64() << 24)
}

///|
fn read_le_f32(bytes : Bytes, off : Int32) -> Double {
  let u = read_le_u32(bytes, off).reinterpret_as_uint64().to_uint()
  @float.Float::reinterpret_from_uint(u).to_double()
}

///|
fn parse_glb_container(
  bytes : Bytes,
) -> (Map[String, Json], Bytes) raise GltfError {
  if bytes.length() < 20 {
    raise gltf_fail("Not a valid GLB file")
  }
  if glb_u32(bytes, 0) != 0x46546c67U {
    raise gltf_fail("Not a valid GLB file")
  }
  let version = glb_u32(bytes, 4)
  let total_length = glb_u32(bytes, 8).to_int64()
  if version != 2U {
    raise gltf_fail("Unsupported GLB version: " + version.to_string())
  }
  if total_length != bytes.length().to_int64() || total_length < 20L {
    raise gltf_fail("Invalid GLB length")
  }
  let json_length = glb_u32(bytes, 12).to_int64()
  let json_type = glb_u32(bytes, 16)
  if json_type != 0x4e4f534aU {
    raise gltf_fail("First GLB chunk is not JSON")
  }
  let json_end = 20L + json_length
  if json_end > total_length {
    raise gltf_fail("GLB JSON chunk out of bounds")
  }
  let json_str = @utf8.decode(bytes.exact_view(start=20, end=json_end.to_int())) catch {
    _ => raise gltf_fail("Invalid GLB UTF-8")
  }
  let json_value = @json.parse(json_str) catch {
    _ => raise gltf_fail("Invalid GLB JSON")
  }
  let json = as_object(json_value, "GLB JSON")
  let mut offset = json_end
  let mut bin = Bytes::make(0, b'\x00')
  while offset < total_length {
    if offset + 8L > total_length {
      raise gltf_fail("GLB chunk header out of bounds")
    }
    let chunk_length = glb_u32(bytes, offset.to_int()).to_int64()
    let chunk_type = glb_u32(bytes, offset.to_int() + 4)
    let data_start = offset + 8L
    let data_end = data_start + chunk_length
    if data_end > total_length {
      if chunk_type == 0x004e4942U {
        raise gltf_fail("GLB BIN chunk out of bounds")
      }
      raise gltf_fail("GLB chunk out of bounds")
    }
    if chunk_type == 0x004e4942U {
      bin = bytes
        .exact_view(start=data_start.to_int(), end=data_end.to_int())
        .to_owned()
    }
    offset = data_end
  }
  (json, bin)
}

///|
/// Parses a GLB or JSON glTF container. JSON glTFs are left unresolved until
/// `resolve_gltf_buffers` supplies their external buffers.
pub fn parse_gltf_bytes(bytes : Bytes) -> GltfDocument raise GltfError {
  if bytes.length() >= 4 && glb_u32(bytes, 0) == 0x46546c67U {
    let (json, bin) = parse_glb_container(bytes)
    let provisional = GltfDocument::{
      json,
      bin,
      buffer_starts: [0],
      resolved_buffers: true,
    }
    let uris = json_buffer_uris(provisional)
    let mut needs_resolution = false
    for uri in uris {
      if uri is Some(_) {
        needs_resolution = true
      }
    }
    if needs_resolution {
      { json, bin, buffer_starts: [0], resolved_buffers: false, }
    } else {
      provisional
    }
  } else {
    let text = @utf8.decode(bytes) catch {
      _ => raise gltf_fail("Invalid glTF UTF-8")
    }
    let json_value = @json.parse(text) catch {
      _ => raise gltf_fail("Invalid glTF JSON")
    }
    let json = as_object(json_value, "glTF JSON")
    {
      json,
      bin: Bytes::make(0, b'\x00'),
      buffer_starts: [],
      resolved_buffers: false,
    }
  }
}

///|
fn decode_data_uri(uri : String) -> Bytes raise GltfError {
  if !uri.has_prefix("data:") {
    raise gltf_fail("glTF: invalid data URI")
  }
  match uri.find(";base64,") {
    Some(pos) => {
      let payload = uri.exact_view(start=pos + 8, end=uri.length()).to_owned()
      @base64.decode(payload, ignore_whitespace=true) catch {
        _ => raise gltf_fail("glTF: invalid base64 data URI")
      }
    }
    None => raise gltf_fail("glTF: only base64 data URIs are supported")
  }
}

///|
fn json_buffer_uris(doc : GltfDocument) -> Array[String?] raise GltfError {
  match doc.json.get("buffers") {
    None => []
    Some(v) =>
      match v {
        Json::Array(items) => {
          let out : Array[String?] = []
          for i, item in items {
            let obj = as_object(item, "buffers[" + i.to_string() + "]")
            out.push(field_str_opt(obj, "uri"))
          }
          out
        }
        _ => raise gltf_fail("glTF: expected array for buffers")
      }
  }
}

///|
/// External buffer URIs that the caller must fetch before resolving.
pub fn external_buffer_requests(
  doc : GltfDocument,
) -> Array[(Int32, String)] raise GltfError {
  if doc.resolved_buffers {
    return []
  }
  let out : Array[(Int32, String)] = []
  let uris = json_buffer_uris(doc)
  for i, uri in uris {
    match uri {
      Some(s) if s.length() > 0 && !s.has_prefix("data:") => out.push((i, s))
      _ => ()
    }
  }
  out
}

///|
/// Builds the combined binary buffer. Every source buffer is placed at a
/// four-byte-aligned offset; bufferView offsets are resolved relative to
/// `buffer_starts`.
pub fn resolve_gltf_buffers(
  doc : GltfDocument,
  external : Map[Int32, Bytes],
) -> GltfDocument raise GltfError {
  if doc.resolved_buffers {
    return doc
  }
  let uris = json_buffer_uris(doc)
  let payloads : Array[Bytes] = []
  let starts : Array[Int32] = []
  let mut cursor = 0
  if doc.json.get("buffers") is Some(Json::Array(items)) {
    for i, _ in items {
      let uri = uris[i]
      let payload = match uri {
        Some(s) if s.has_prefix("data:") => decode_data_uri(s)
        Some(s) if s.length() > 0 =>
          match external.get(i) {
            Some(b) => b
            None =>
              raise GltfError::Resource("glTF: missing external buffer " + s)
          }
        _ =>
          if doc.buffer_starts.length() > 0 && i == 0 {
            doc.bin
          } else {
            Bytes::make(0, b'\x00')
          }
      }
      starts.push(cursor)
      payloads.push(payload)
      let len = payload.length()
      cursor += len
      let pad = (4 - cursor % 4) % 4
      cursor += pad
    }
  }
  let out = FixedArray::make(cursor, b'\x00')
  for i, payload in payloads {
    let start = starts[i]
    for j in 0..<payload.length() {
      out[start + j] = payload[j]
    }
  }
  {
    json: doc.json,
    bin: Bytes::from_array(out),
    buffer_starts: starts,
    resolved_buffers: true,
  }
}

///|
fn json_entry(doc : GltfDocument, key : String) -> Array[Json] raise GltfError {
  match doc.json.get(key) {
    Some(Json::Array(a)) => a
    Some(_) => raise gltf_fail("glTF: expected array for " + key)
    None => []
  }
}

///|
fn json_entry_obj(
  doc : GltfDocument,
  key : String,
  index : Int32,
) -> Map[String, Json] raise GltfError {
  let arr = json_entry(doc, key)
  if index < 0 || index >= arr.length() {
    raise gltf_fail("glTF: " + key + "[" + index.to_string() + "] out of range")
  }
  as_object(arr[index], key + "[" + index.to_string() + "]")
}

///|
fn buffer_view_bytes(
  doc : GltfDocument,
  bv_index : Int32,
) -> (Bytes, Int32, Int32, Int32) raise GltfError {
  let bv = json_entry_obj(doc, "bufferViews", bv_index)
  let buffer = field_int_opt(bv, "buffer").unwrap_or(0)
  if buffer < 0 || buffer >= doc.buffer_starts.length() {
    raise gltf_fail("glTF: bufferView.buffer out of range")
  }
  let byte_offset = field_int_opt(bv, "byteOffset").unwrap_or(0)
  let byte_length = required_index(bv, "byteLength")
  let stride = field_int_opt(bv, "byteStride").unwrap_or(0)
  let start = doc.buffer_starts[buffer] + byte_offset
  if byte_offset < 0 ||
    byte_length < 0 ||
    start < 0 ||
    start + byte_length > doc.bin.length() {
    raise gltf_fail("glTF: bufferView out of bounds")
  }
  (
    doc.bin.exact_view(start~, end=start + byte_length).to_owned(),
    byte_offset,
    byte_length,
    stride,
  )
}

///|
fn field_index_opt(
  obj : Map[String, Json],
  key : String,
) -> Int32? raise GltfError {
  field_int_opt(obj, key)
}
