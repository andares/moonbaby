// White-box coverage tests for JSON helpers, container parsing, accessors,
// primitive geometry conversion and hierarchy transforms.

///|
fn wb_expect_err(f : () -> Unit raise GltfError, needle : String) -> Bool {
  try {
    f()
    false
  } catch {
    e => e.message().contains(needle)
  }
}

///|
fn wb_doc(text : String) -> GltfDocument {
  parse_gltf_bytes(@utf8.encode(text)) catch {
    e => abort("wb_doc parse failed: " + e.message() + " for " + text)
  }
}

///|
fn wb_make_glb(
  json_text : String,
  bin : Bytes,
  json_type : UInt32,
  bin_type : UInt32,
  version : UInt32,
  json_len_override : Int32,
  bin_len_override : Int32,
  total_override : Int32,
) -> Bytes {
  let jb = @utf8.encode(json_text)
  let json_pad = (jb.length() + 3) & -4
  let bin_pad = (bin.length() + 3) & -4
  let total = 12 + 8 + json_pad + 8 + bin_pad
  let out = FixedArray::make(total, b' ')
  for i in 0..<jb.length() {
    out[20 + i] = jb[i]
  }
  for i in 0..<bin.length() {
    out[28 + json_pad + i] = bin[i]
  }
  let put = fn(off : Int32, v : UInt32) {
    out[off] = (v & 0xFFU).reinterpret_as_int().to_byte()
    out[off + 1] = ((v >> 8) & 0xFFU).reinterpret_as_int().to_byte()
    out[off + 2] = ((v >> 16) & 0xFFU).reinterpret_as_int().to_byte()
    out[off + 3] = ((v >> 24) & 0xFFU).reinterpret_as_int().to_byte()
  }
  put(0, 0x46546c67U)
  put(4, version)
  put(
    8,
    if total_override != 0 {
      total_override.reinterpret_as_uint()
    } else {
      total.reinterpret_as_uint()
    },
  )
  put(
    12,
    if json_len_override != 0 {
      json_len_override.reinterpret_as_uint()
    } else {
      json_pad.reinterpret_as_uint()
    },
  )
  put(16, json_type)
  let boff = 20 + json_pad
  put(
    boff,
    if bin_len_override != 0 {
      bin_len_override.reinterpret_as_uint()
    } else {
      bin_pad.reinterpret_as_uint()
    },
  )
  put(boff + 4, bin_type)
  Bytes::from_array(out)
}

///|
fn wb_glb(json_text : String, bin : Bytes) -> GltfDocument {
  let bytes = wb_make_glb(json_text, bin, 0x4e4f534aU, 0x004e4942U, 2U, 0, 0, 0)
  parse_gltf_bytes(bytes) catch {
    e => abort("wb_glb failed: " + e.message())
  }
}

///|
fn wb_json_only_glb(json_text : String) -> Bytes {
  let jb = @utf8.encode(json_text)
  let json_pad = (jb.length() + 3) & -4
  let out = FixedArray::make(20 + json_pad, b' ')
  for i in 0..<jb.length() {
    out[20 + i] = jb[i]
  }
  let put = fn(off : Int32, v : UInt32) {
    out[off] = (v & 0xFFU).reinterpret_as_int().to_byte()
    out[off + 1] = ((v >> 8) & 0xFFU).reinterpret_as_int().to_byte()
    out[off + 2] = ((v >> 16) & 0xFFU).reinterpret_as_int().to_byte()
    out[off + 3] = ((v >> 24) & 0xFFU).reinterpret_as_int().to_byte()
  }
  put(0, 0x46546c67U)
  put(4, 2U)
  put(8, out.length().reinterpret_as_uint())
  put(12, json_pad.reinterpret_as_uint())
  put(16, 0x4e4f534aU)
  Bytes::from_array(out)
}

///|
fn wb_replace_byte(bytes : Bytes, index : Int32, value : Byte) -> Bytes {
  let out = FixedArray::make(bytes.length(), b'\x00')
  for i in 0..<bytes.length() {
    out[i] = bytes[i]
  }
  out[index] = value
  Bytes::from_array(out)
}

///|
fn wb_with_total_length(bytes : Bytes, total : Int32) -> Bytes {
  let out = FixedArray::make(bytes.length(), b'\x00')
  for i in 0..<bytes.length() {
    out[i] = bytes[i]
  }
  let v = total.reinterpret_as_uint()
  out[8] = (v & 0xFFU).reinterpret_as_int().to_byte()
  out[9] = ((v >> 8) & 0xFFU).reinterpret_as_int().to_byte()
  out[10] = ((v >> 16) & 0xFFU).reinterpret_as_int().to_byte()
  out[11] = ((v >> 24) & 0xFFU).reinterpret_as_int().to_byte()
  Bytes::from_array(out)
}

///|
test "json helper error branches" {
  let one = Json::number(1.0)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = as_object(one, "x") },
      "expected object",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = as_array(one, "x") },
      "expected array",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = as_number(Json::string("x"), "x") },
      "expected number",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = as_int(Json::number(-1.0), "x") },
      "non-negative integer",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = as_int(Json::number(2147483648.0), "x")
      },
      "non-negative integer",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = as_int(Json::number(1.5), "x") },
      "non-negative integer",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = as_bool(Json::string("x"), "x") },
      "expected boolean",
    ),
  )
  let obj : Map[String, Json] = Map([
    ("o", one),
    ("a", one),
    ("s", one),
    ("b", one),
  ])
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = field_obj_opt(obj, "o") },
      "expected object",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = field_arr_opt(obj, "a") },
      "expected array",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = field_str_opt(obj, "s") },
      "expected string",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = field_bool_opt(obj, "b") },
      "expected boolean",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = required_obj(obj, "missing") },
      "missing object",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = required_arr(obj, "missing") },
      "missing array",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = required_index(obj, "missing") },
      "missing integer",
    ),
  )
  assert_false(as_bool(Json::boolean(false), "ok"))
  assert_eq(GltfError::Resource("r").message(), "r")
  assert_eq(GltfError::InvalidDocument("i").message(), "i")
  assert_eq(GltfError::Unsupported("u").message(), "u")
}

///|
test "GLB/JSON container parse error branches and buffer resolution" {
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(b"glTF") },
      "Not a valid GLB file",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = parse_glb_container(Bytes::make(20, b'\x00'))
      },
      "Not a valid GLB file",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(b"not json") },
      "Invalid glTF JSON",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(b"[]") },
      "expected object",
    ),
  )
  let bad_ver = wb_make_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0x004e4942U,
    1U,
    0,
    0,
    0,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_ver) },
      "Unsupported GLB version",
    ),
  )
  let bad_total_hi = wb_make_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0x004e4942U,
    2U,
    0,
    0,
    999999,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_total_hi) },
      "Invalid GLB length",
    ),
  )
  let bad_total_lo = wb_make_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0x004e4942U,
    2U,
    0,
    0,
    12,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_total_lo) },
      "Invalid GLB length",
    ),
  )
  let bad_jtype = wb_make_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    Bytes::make(0, b'\x00'),
    0xdeadbeefU,
    0x004e4942U,
    2U,
    0,
    0,
    0,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_jtype) },
      "First GLB chunk is not JSON",
    ),
  )
  let bad_jlen = wb_make_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0x004e4942U,
    2U,
    -1,
    0,
    0,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_jlen) },
      "JSON chunk out of bounds",
    ),
  )
  let bad_jlen2 = wb_make_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0x004e4942U,
    2U,
    999999,
    0,
    0,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_jlen2) },
      "JSON chunk out of bounds",
    ),
  )
  let bad_json = wb_make_glb(
    "{not json",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0x004e4942U,
    2U,
    0,
    0,
    0,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_json) },
      "Invalid GLB JSON",
    ),
  )
  let non_obj = wb_make_glb(
    "[]",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0x004e4942U,
    2U,
    0,
    0,
    0,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(non_obj) },
      "expected object",
    ),
  )
  let bad_btype = wb_make_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0xdeadbeefU,
    2U,
    0,
    0,
    0,
  )
  // Unknown chunks are ignored as required by GLB 2.0.
  let unknown_chunk = parse_gltf_bytes(bad_btype)
  assert_eq(unknown_chunk.bin.length(), 0)
  let bad_blen = wb_make_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0x004e4942U,
    2U,
    0,
    999999,
    0,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_blen) },
      "BIN chunk out of bounds",
    ),
  )

  let non_bin_oob = wb_make_glb(
    "{\"asset\":{\"version\":\"2.0\"}}",
    Bytes::make(0, b'\x00'),
    0x4e4f534aU,
    0xdeadbeefU,
    2U,
    0,
    999999,
    0,
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(non_bin_oob) },
      "GLB chunk out of bounds",
    ),
  )

  // JSON-only GLB is valid; declared length is authoritative.
  let json_only = wb_json_only_glb("{\"asset\":{\"version\":\"2.0\"}}")
  let parsed_json_only = parse_gltf_bytes(json_only)
  assert_eq(parsed_json_only.bin.length(), 0)
  assert_true(parsed_json_only.resolved_buffers)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = parse_gltf_bytes(
          wb_with_total_length(json_only, json_only.length() - 4),
        )
      },
      "Invalid GLB length",
    ),
  )
  let trailing = FixedArray::make(json_only.length() + 4, b' ')
  for i in 0..<json_only.length() {
    trailing[i] = json_only[i]
  }
  let short_chunk_header = wb_with_total_length(
    Bytes::from_array(trailing),
    trailing.length(),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = parse_gltf_bytes(short_chunk_header)
      },
      "chunk header out of bounds",
    ),
  )

  // Invalid UTF-8 is rejected even when it appears inside a JSON string.
  let bad_utf8_json = wb_replace_byte(
    @utf8.encode("{\"name\":\"ok\"}"),
    9,
    b'\xff',
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_utf8_json) },
      "Invalid glTF UTF-8",
    ),
  )
  let bad_utf8_glb = wb_replace_byte(
    wb_make_glb(
      "{\"asset\":{\"version\":\"2.0\"}}",
      Bytes::make(0, b'\x00'),
      0x4e4f534aU,
      0x004e4942U,
      2U,
      0,
      0,
      0,
    ),
    24,
    b'\xff',
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = parse_gltf_bytes(bad_utf8_glb) },
      "Invalid GLB UTF-8",
    ),
  )

  // A GLB's embedded buffer participates in the same ordered multi-buffer
  // resolution as external JSON glTF buffers.
  let glb_external = wb_make_glb(
    "{\"buffers\":[{\"byteLength\":4},{\"uri\":\"b.bin\",\"byteLength\":3}]}", b"\x01\x02\x03\x04",
    0x4e4f534aU, 0x004e4942U, 2U, 0, 0, 0,
  )
  let unresolved_glb = parse_gltf_bytes(glb_external)
  assert_false(unresolved_glb.resolved_buffers)
  let glb_reqs = external_buffer_requests(unresolved_glb)
  assert_eq(glb_reqs.length(), 1)
  assert_eq(glb_reqs[0].0, 1)
  let resolved_glb = resolve_gltf_buffers(
    unresolved_glb,
    Map([(1, b"\x05\x06\x07")]),
  )
  assert_eq(resolved_glb.buffer_starts, [0, 4])
  assert_eq(resolved_glb.bin.length(), 8)
  assert_eq(resolved_glb.bin[0], b'\x01')
  assert_eq(resolved_glb.bin[4], b'\x05')

  // Data URI errors.
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = decode_data_uri("http://x") },
      "invalid data URI",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = decode_data_uri("data:text/plain,abc")
      },
      "only base64",
    ),
  )
  assert_true(
    wb_expect_err(
      () => {
        let _ = decode_data_uri("data:;base64,@@@")
        ()
      },
      "invalid base64",
    ),
  )

  // Buffer resolution branches.
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = external_buffer_requests(wb_doc("{\"buffers\":5}"))
      },
      "expected array for buffers",
    ),
  )
  let doc = wb_doc(
    "{\"buffers\":[{\"byteLength\":3},{\"uri\":\"data:;base64,AQID\"},{\"uri\":\"\",\"byteLength\":0},{\"uri\":\"a.bin\"}]}",
  )
  let reqs = external_buffer_requests(doc)
  assert_eq(reqs.length(), 1)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_gltf_buffers(doc, Map([]))
      },
      "missing external buffer a.bin",
    ),
  )
  let resolved = resolve_gltf_buffers(doc, Map([(3, b"\x00\x00\x80\x3f")]))
  assert_true(resolved.resolved_buffers)
  assert_eq(resolved.bin.length(), 8)
  assert_eq(resolved.buffer_starts[1], 0)
  assert_eq(external_buffer_requests(resolved).length(), 0)
  assert_true(resolve_gltf_buffers(resolved, Map([])).resolved_buffers)

  // Entry and bufferView errors.
  let d2 = wb_doc("{\"nodes\":5,\"meshes\":[1]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = json_entry(d2, "nodes") },
      "expected array for nodes",
    ),
  )
  let d3 = wb_doc("{\"nodes\":[],\"meshes\":[1]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = json_entry_obj(d3, "nodes", 0) },
      "out of range",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = json_entry_obj(d3, "meshes", 0) },
      "expected object for meshes[0]",
    ),
  )
  let bv_doc = wb_glb(
    "{\"bufferViews\":[{\"buffer\":0,\"byteLength\":4},{\"buffer\":2,\"byteLength\":4},{\"buffer\":0,\"byteLength\":99},{\"buffer\":0}]}",
    b"\x00\x00\x00\x00",
  )
  let _ = buffer_view_bytes(bv_doc, 0)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = buffer_view_bytes(bv_doc, 1) },
      "buffer out of range",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = buffer_view_bytes(bv_doc, 2) },
      "out of bounds",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = buffer_view_bytes(bv_doc, 3) },
      "missing integer byteLength",
    ),
  )
}
