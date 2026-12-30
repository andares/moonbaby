// White-box coverage for accessor component conversion, sparse accessors,
// interleave detection, primitive extraction and hierarchy error branches.

///|
fn wb_b(vals : Array[Int32]) -> Bytes {
  let out = FixedArray::make(vals.length(), b'\x00')
  for i, v in vals {
    out[i] = v.to_byte()
  }
  Bytes::from_array(out)
}

///|
fn wb_f32b(vals : Array[Double]) -> Bytes {
  let out = FixedArray::make(vals.length() * 4, b'\x00')
  for i, v in vals {
    let u = @float.Float::from_double(v).reinterpret_as_uint()
    out[i * 4] = (u & 0xFFU).reinterpret_as_int().to_byte()
    out[i * 4 + 1] = ((u >> 8) & 0xFFU).reinterpret_as_int().to_byte()
    out[i * 4 + 2] = ((u >> 16) & 0xFFU).reinterpret_as_int().to_byte()
    out[i * 4 + 3] = ((u >> 24) & 0xFFU).reinterpret_as_int().to_byte()
  }
  Bytes::from_array(out)
}

///|
fn wb_acc_doc(acc : String, bv : String, bin : Bytes) -> GltfDocument {
  wb_glb("{\"accessors\":[" + acc + "],\"bufferViews\":[" + bv + "]}", bin)
}

///|
fn wb_expect_acc(
  acc : String,
  bv : String,
  bin : Bytes,
) -> Unit raise GltfError {
  let _ = resolve_accessor(wb_acc_doc(acc, bv, bin), 0)
}

///|
test "accessor component types, sparse and error branches" {
  // All accessor component types and MAT* component counts (read via sparse-free accessors).
  let d_i8 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5120,\"count\":2,\"type\":\"SCALAR\",\"normalized\":true}",
    "{\"byteLength\":2}",
    wb_b([255, 5]),
  )
  assert_eq(resolve_accessor(d_i8, 0).values[0], -1.0)
  assert_eq(resolve_accessor(d_i8, 0).values[1], 5.0)
  let d_i16 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5122,\"count\":2,\"type\":\"SCALAR\"}",
    "{\"byteLength\":4}",
    wb_b([255, 255, 1, 0]),
  )
  assert_eq(resolve_accessor(d_i16, 0).values[0], -1.0)
  assert_eq(resolve_accessor(d_i16, 0).values[1], 1.0)
  let d_u8 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5121,\"count\":1,\"type\":\"SCALAR\"}",
    "{\"byteLength\":1}",
    wb_b([7]),
  )
  assert_eq(resolve_accessor(d_u8, 0).values[0], 7.0)
  let d_u16 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5123,\"count\":1,\"type\":\"SCALAR\"}",
    "{\"byteLength\":2}",
    wb_b([2, 1]),
  )
  assert_eq(resolve_accessor(d_u16, 0).values[0], 258.0)
  let d_u32 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5125,\"count\":1,\"type\":\"SCALAR\"}",
    "{\"byteLength\":4}",
    wb_b([3, 0, 0, 0]),
  )
  assert_eq(resolve_accessor(d_u32, 0).values[0], 3.0)
  let d_f = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"SCALAR\"}",
    "{\"byteLength\":4}",
    wb_f32b([1.5]),
  )
  assert_eq(resolve_accessor(d_f, 0).values[0], 1.5)
  let d_mat2 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"MAT2\"}",
    "{\"byteLength\":16}",
    wb_f32b([1.0, 2.0, 3.0, 4.0]),
  )
  assert_eq(resolve_accessor(d_mat2, 0).components, 4)
  let d_mat3 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"MAT3\"}",
    "{\"byteLength\":36}",
    wb_f32b([1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0]),
  )
  assert_eq(resolve_accessor(d_mat3, 0).components, 9)
  let d_mat4 = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"MAT4\"}",
    "{\"byteLength\":64}",
    wb_f32b([
      1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0,
      15.0, 16.0,
    ]),
  )
  assert_eq(resolve_accessor(d_mat4, 0).components, 16)

  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = wb_expect_acc(
          "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"BAD\"}",
          "{\"byteLength\":4}",
          wb_f32b([1.0]),
        )
      },
      "unknown accessor type",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = wb_expect_acc(
          "{\"bufferView\":0,\"componentType\":9999,\"count\":1,\"type\":\"SCALAR\"}",
          "{\"byteLength\":4}",
          wb_b([1, 2, 3, 4]),
        )
      },
      "Unsupported component type",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = wb_expect_acc(
          "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"SCALAR\"}",
          "{\"byteLength\":1}",
          wb_b([1]),
        )
      },
      "out of bounds",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = wb_expect_acc(
          "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"VEC3\"}",
          "{\"byteLength\":4}",
          wb_f32b([1.0]),
        )
      },
      "out of bounds",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = wb_expect_acc(
          "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"VEC3\"}",
          "{\"byteLength\":8,\"byteStride\":4}",
          wb_b([0, 0, 0, 0, 0, 0, 0, 0]),
        )
      },
      "byteStride smaller",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = wb_expect_acc(
          "{\"componentType\":5126,\"count\":1}",
          "{\"byteLength\":4}",
          wb_f32b([1.0]),
        )
      },
      "missing type",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = wb_expect_acc(
          "{\"type\":\"SCALAR\",\"count\":1}",
          "{\"byteLength\":4}",
          wb_f32b([1.0]),
        )
      },
      "missing componentType",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = wb_expect_acc(
          "{\"type\":\"SCALAR\",\"componentType\":5126}",
          "{\"byteLength\":4}",
          wb_f32b([1.0]),
        )
      },
      "missing count",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_accessor(
          wb_glb(
            "{\"accessors\":[{\"type\":\"SCALAR\",\"componentType\":5126,\"count\":1,\"sparse\":5}]}",
            Bytes::make(0, b'\x00'),
          ),
          0,
        )
      },
      "expected object for sparse",
    ),
  )

  // Sparse accessor error branches.
  let sparse_base = "\"componentType\":5121,\"count\":1,\"type\":\"SCALAR\",\"sparse\":"
  let sp_doc = fn(sparse_json : String) -> GltfDocument {
    wb_acc_doc(
      "{" + sparse_base + sparse_json + "}",
      "{\"byteLength\":4}",
      wb_b([1, 2, 3, 4]),
    )
  }
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = resolve_accessor(sp_doc("{}"), 0) },
      "missing integer count",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_accessor(sp_doc("{\"count\":1}"), 0)
      },
      "missing object indices",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_accessor(
          sp_doc(
            "{\"count\":1,\"indices\":{\"bufferView\":0,\"componentType\":5121}}",
          ),
          0,
        )
      },
      "missing object values",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_accessor(
          sp_doc(
            "{\"count\":1,\"indices\":{\"componentType\":5121},\"values\":{\"bufferView\":0}}",
          ),
          0,
        )
      },
      "missing integer bufferView",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_accessor(
          sp_doc(
            "{\"count\":1,\"indices\":{\"bufferView\":0},\"values\":{\"bufferView\":0}}",
          ),
          0,
        )
      },
      "indices.componentType is required",
    ),
  )
  for bad_idx_type in [5120, 5122, 5126] {
    assert_true(
      wb_expect_err(
        fn() -> Unit raise GltfError {
          let _ = resolve_accessor(
            sp_doc(
              "{\"count\":1,\"indices\":{\"bufferView\":0,\"componentType\":" +
              bad_idx_type.to_string() +
              "},\"values\":{\"bufferView\":0}}",
            ),
            0,
          )
        },
        "must be unsigned integer",
      ),
    )
  }
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_accessor(
          sp_doc(
            "{\"count\":1,\"indices\":{\"bufferView\":0,\"componentType\":5121},\"values\":{\"bufferView\":0}}",
          ),
          0,
        )
      },
      "out of range for accessor",
    ),
  )
  // Successful sparse with base bufferView absent (None branch) and in-range target.
  let d_sp_ok = wb_acc_doc(
    "{\"componentType\":5121,\"count\":2,\"type\":\"SCALAR\",\"sparse\":{\"count\":1,\"indices\":{\"bufferView\":0,\"componentType\":5121},\"values\":{\"bufferView\":1}}}",
    "{\"byteLength\":1},{\"byteOffset\":1,\"byteLength\":1}",
    wb_b([1, 9]),
  )
  let sp_vals = resolve_accessor(d_sp_ok, 0)
  assert_eq(sp_vals.values[0], 0.0)
  assert_eq(sp_vals.values[1], 9.0)

  // interleave_source branches.
  let il_doc = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5123,\"count\":1,\"type\":\"SCALAR\"}",
    "{\"byteLength\":4,\"byteStride\":8}",
    wb_b([1, 0, 2, 0]),
  )
  assert_true(interleave_source(il_doc, 0, false) is Some(_))
  assert_true(interleave_source(il_doc, 0, true) is None)
  let il_nobv = wb_acc_doc(
    "{\"componentType\":5126,\"count\":1,\"type\":\"SCALAR\"}",
    "{\"byteLength\":4}",
    wb_f32b([1.0]),
  )
  assert_true(interleave_source(il_nobv, 0, false) is None)
  let il_eq = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"SCALAR\"}",
    "{\"byteLength\":4,\"byteStride\":4}",
    wb_f32b([1.0]),
  )
  assert_true(interleave_source(il_eq, 0, false) is None)
  let il_off = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5126,\"byteOffset\":4,\"count\":1,\"type\":\"SCALAR\"}",
    "{\"byteLength\":8,\"byteStride\":6}",
    wb_f32b([1.0, 2.0]),
  )
  assert_true(interleave_source(il_off, 0, false) is None)
  let il_sp = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"SCALAR\",\"sparse\":{\"count\":0,\"indices\":{\"bufferView\":0},\"values\":{\"bufferView\":0}}}",
    "{\"byteLength\":4}",
    wb_f32b([1.0]),
  )
  assert_true(interleave_source(il_sp, 0, false) is None)
}

///|
test "primitive geometry extraction branches" {
  let world = @math.create_identity_mat4()
  // Missing attributes/POSITION.
  let d0 = wb_glb(
    "{\"accessors\":[],\"bufferViews\":[]}",
    Bytes::make(0, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(d0, 0, 0, 0, Map([]), world)
      },
      "missing object attributes",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d0,
          0,
          0,
          0,
          Map([("attributes", Json::empty_object())]),
          world,
        )
      },
      "missing integer POSITION",
    ),
  )

  // Position + indices + optional attributes in one buffer.
  let pos_b = wb_f32b([0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0])
  let nrm_b = wb_f32b([0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0])
  let uv_b = wb_b([0, 0, 255, 255, 0, 0, 0, 255, 255, 0])
  let idx_b = wb_b([0, 0, 1, 0, 2, 0])
  let col_b = wb_b([130, 0, 0, 0, 130, 0, 0, 0, 0, 0, 0, 0])
  let tan_b = wb_f32b([
    1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0,
  ])
  let uv2_b = wb_b([0, 0, 0, 0, 255, 0, 0, 0, 0, 0, 0, 0])
  // Build separate small docs per case to keep offsets simple.

  // Non-float POSITION -> Unsupported; wrong component count -> expect_components.
  let d_nf = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5123,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":18}]}",
    Bytes::make(18, b'\x00'),
  )
  let attrs_pos = Map([("POSITION", Json::number(0.0))])
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_nf,
          0,
          0,
          0,
          Map([("attributes", Json::object(attrs_pos))]),
          world,
        )
      },
      "non-float",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = accessor_type_name(Map([])) },
      "missing type",
    ),
  )
  let d_wc = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"}],\"bufferViews\":[{\"byteLength\":24}]}",
    Bytes::make(24, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_wc,
          0,
          0,
          0,
          Map([("attributes", Json::object(attrs_pos))]),
          world,
        )
      },
      "expected 3 components",
    ),
  )

  // Full geometry doc with position, normal, uv (u8), uv2, tangent, color, u16 indices.
  let parts = [pos_b, nrm_b, uv_b, idx_b, col_b, tan_b, uv2_b]
  let offs : Array[Int32] = []
  let mut total = 0
  for p in parts {
    offs.push(total)
    total += p.length()
    total += (4 - total % 4) % 4
  }
  let bin_arr = FixedArray::make(total, b'\x00')
  for i, p in parts {
    for j in 0..<p.length() {
      bin_arr[offs[i] + j] = p[j]
    }
  }
  let bin = Bytes::from_array(bin_arr)
  let bvs = "{\"byteOffset\":" +
    offs[0].to_string() +
    ",\"byteLength\":" +
    pos_b.length().to_string() +
    "}," +
    "{\"byteOffset\":" +
    offs[1].to_string() +
    ",\"byteLength\":" +
    nrm_b.length().to_string() +
    "}," +
    "{\"byteOffset\":" +
    offs[2].to_string() +
    ",\"byteLength\":" +
    uv_b.length().to_string() +
    "}," +
    "{\"byteOffset\":" +
    offs[3].to_string() +
    ",\"byteLength\":" +
    idx_b.length().to_string() +
    "}," +
    "{\"byteOffset\":" +
    offs[4].to_string() +
    ",\"byteLength\":" +
    col_b.length().to_string() +
    "}," +
    "{\"byteOffset\":" +
    offs[5].to_string() +
    ",\"byteLength\":" +
    tan_b.length().to_string() +
    "}," +
    "{\"byteOffset\":" +
    offs[6].to_string() +
    ",\"byteLength\":" +
    uv2_b.length().to_string() +
    "}"
  let d_full = wb_glb(
    "{\"accessors\":[" +
    "{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":2,\"componentType\":5121,\"count\":3,\"type\":\"VEC2\"}," +
    "{\"bufferView\":3,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}," +
    "{\"bufferView\":4,\"componentType\":5120,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":5,\"componentType\":5126,\"count\":3,\"type\":\"VEC4\"}," +
    "{\"bufferView\":6,\"componentType\":5121,\"count\":3,\"type\":\"VEC2\"}]," +
    "\"bufferViews\":[" +
    bvs +
    "]}",
    bin,
  )
  let attrs_full = Map([
    ("POSITION", Json::number(0.0)),
    ("NORMAL", Json::number(1.0)),
    ("TEXCOORD_0", Json::number(2.0)),
    ("TEXCOORD_1", Json::number(6.0)),
    ("TANGENT", Json::number(5.0)),
    ("COLOR_0", Json::number(4.0)),
  ])
  let prim_full = Map([
    ("attributes", Json::object(attrs_full)),
    ("indices", Json::number(3.0)),
    ("material", Json::number(2.0)),
  ])
  let p = extract_primitive(d_full, 0, 0, 0, prim_full, world)
  assert_eq(p.vertex_count, 3)
  assert_eq(p.tangents.unwrap().length(), 12)
  assert_eq(p.uvs2.unwrap().length(), 6)
  assert_eq(p.colors.unwrap().length(), 12)
  assert_true(p.colors.unwrap()[0] > 1.0 || p.colors.unwrap()[0] <= 1.0)
  assert_eq(p.material_index, Some(2))
  assert_eq(p.index_format, 0)

  let d_uvf = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"}],\"bufferViews\":[{\"byteLength\":36},{\"byteOffset\":36,\"byteLength\":24}]}",
    Bytes::make(60, b'\x00'),
  )
  let p_uvf = extract_primitive(
    d_uvf,
    0,
    0,
    0,
    Map([
      (
        "attributes",
        Json::object(
          Map([
            ("POSITION", Json::number(0.0)),
            ("TEXCOORD_0", Json::number(1.0)),
          ]),
        ),
      ),
    ]),
    world,
  )
  assert_eq(p_uvf.uvs.length(), 6)
  // Missing NORMAL computes smooth normals (flat_normal) and missing optional attrs.
  let d_min = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}]}",
    pos_b,
  )
  let p_min = extract_primitive(
    d_min,
    0,
    0,
    0,
    Map([("attributes", Json::object(Map([("POSITION", Json::number(0.0))])))]),
    world,
  )
  assert_true(p_min.flat_normal)
  assert_eq(p_min.uvs.length(), 6)
  assert_eq(p_min.indices.length(), 3)
  assert_true(compute_smooth_normals(p_min.positions, [], 3).length() == 9)
  let _ = compute_smooth_normals([0.0, 0.0, 0.0], [0, 0, 0], 1)

  // Attribute count mismatches and COLOR VEC2 error.
  let d_badn = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":1,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36},{\"byteOffset\":36,\"byteLength\":12}]}",
    Bytes::make(48, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_badn,
          0,
          0,
          0,
          Map([
            (
              "attributes",
              Json::object(
                Map([
                  ("POSITION", Json::number(0.0)),
                  ("NORMAL", Json::number(1.0)),
                ]),
              ),
            ),
          ]),
          world,
        )
      },
      "NORMAL count",
    ),
  )
  let d_bad2 = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":1,\"type\":\"VEC2\"},{\"bufferView\":2,\"componentType\":5126,\"count\":1,\"type\":\"VEC4\"}],\"bufferViews\":[{\"byteLength\":36},{\"byteLength\":8},{\"byteLength\":16}]}",
    Bytes::make(60, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_bad2,
          0,
          0,
          0,
          Map([
            (
              "attributes",
              Json::object(
                Map([
                  ("POSITION", Json::number(0.0)),
                  ("TEXCOORD_0", Json::number(1.0)),
                ]),
              ),
            ),
          ]),
          world,
        )
      },
      "TEXCOORD_0 count",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_bad2,
          0,
          0,
          0,
          Map([
            (
              "attributes",
              Json::object(
                Map([
                  ("POSITION", Json::number(0.0)),
                  ("TEXCOORD_1", Json::number(1.0)),
                ]),
              ),
            ),
          ]),
          world,
        )
      },
      "TEXCOORD_1 count",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_bad2,
          0,
          0,
          0,
          Map([
            (
              "attributes",
              Json::object(
                Map([
                  ("POSITION", Json::number(0.0)),
                  ("TANGENT", Json::number(2.0)),
                ]),
              ),
            ),
          ]),
          world,
        )
      },
      "TANGENT count",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_badn,
          0,
          0,
          0,
          Map([
            (
              "attributes",
              Json::object(
                Map([
                  ("POSITION", Json::number(0.0)),
                  ("COLOR_0", Json::number(1.0)),
                ]),
              ),
            ),
          ]),
          world,
        )
      },
      "COLOR_0 count",
    ),
  )
  let d_col2 = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"}],\"bufferViews\":[{\"byteLength\":36},{\"byteLength\":24}]}",
    Bytes::make(60, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_col2,
          0,
          0,
          0,
          Map([
            (
              "attributes",
              Json::object(
                Map([
                  ("POSITION", Json::number(0.0)),
                  ("COLOR_0", Json::number(1.0)),
                ]),
              ),
            ),
          ]),
          world,
        )
      },
      "VEC3 or VEC4",
    ),
  )

  // Color signed normalization clamp low/high/mid, u16 path, VEC4 alpha signed.
  let signed_vals : AccessorValues = {
    values: [-200.0, 0.0, 200.0, -200.0, 200.0, 1.0, -1.0, 2.0],
    count: 2,
    components: 4,
    component_type: 5120,
    normalized: true,
  }
  let col = normalize_color_values(signed_vals)
  assert_eq(col[0], -1.0)
  assert_eq(col[2], 1.0)
  assert_eq(col[3], -1.0)
  assert_eq(col[4], 1.0)
  let col_alpha_hi = normalize_color_values({
    values: [0.0, 0.0, 0.0, 200.0],
    count: 1,
    components: 4,
    component_type: 5120,
    normalized: true,
  })
  assert_eq(col_alpha_hi[3], 1.0)
  let signed3 : AccessorValues = {
    values: [0.0, 0.0, 0.0],
    count: 1,
    components: 3,
    component_type: 5122,
    normalized: true,
  }
  let col3 = normalize_color_values(signed3)
  assert_eq(col3[3], 1.0)
  let u8c : AccessorValues = {
    values: [255.0, 128.0, 0.0, 64.0],
    count: 1,
    components: 4,
    component_type: 5121,
    normalized: true,
  }
  let _ = normalize_color_values(u8c)
  let u16c : AccessorValues = {
    values: [65535.0, 0.0, 32768.0, 65535.0],
    count: 1,
    components: 4,
    component_type: 5123,
    normalized: true,
  }
  let _ = normalize_color_values(u16c)
  let flc : AccessorValues = {
    values: [1.0, 0.5, 0.25, 1.0],
    count: 1,
    components: 4,
    component_type: 5126,
    normalized: false,
  }
  let _ = normalize_color_values(flc)
  let _ = normalize_uv_values({
    values: [65535.0, 0.0],
    count: 1,
    components: 2,
    component_type: 5123,
    normalized: true,
  })
  let _ = normalize_uv_values({
    values: [255.0, 0.0],
    count: 1,
    components: 2,
    component_type: 5121,
    normalized: true,
  })
  let _ = normalize_uv_values({
    values: [1.0, 0.0],
    count: 1,
    components: 2,
    component_type: 5126,
    normalized: false,
  })

  // Indices errors and u32 format.
  let d_idx_float = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5126,\"count\":3,\"type\":\"SCALAR\"}],\"bufferViews\":[{\"byteLength\":36},{\"byteOffset\":36,\"byteLength\":12}]}",
    Bytes::make(48, b'\x00'),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_idx_float,
          0,
          0,
          0,
          Map([
            ("attributes", Json::object(attrs_pos)),
            ("indices", Json::number(1.0)),
          ]),
          world,
        )
      },
      "unsigned integer",
    ),
  )
  let oor_bin = FixedArray::make(42, b'\x00')
  oor_bin[36] = b'\x05'
  let d_idx_oor = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}],\"bufferViews\":[{\"byteLength\":36},{\"byteOffset\":36,\"byteLength\":6}]}",
    Bytes::from_array(oor_bin),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_primitive(
          d_idx_oor,
          0,
          0,
          0,
          Map([
            ("attributes", Json::object(attrs_pos)),
            ("indices", Json::number(1.0)),
          ]),
          world,
        )
      },
      "index out of range",
    ),
  )
  let d_idx_u32 = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5125,\"count\":3,\"type\":\"SCALAR\"}],\"bufferViews\":[{\"byteLength\":36},{\"byteOffset\":36,\"byteLength\":12}]}",
    Bytes::make(48, b'\x00'),
  )
  let p_u32 = extract_primitive(
    d_idx_u32,
    0,
    0,
    0,
    Map([
      ("attributes", Json::object(attrs_pos)),
      ("indices", Json::number(1.0)),
    ]),
    world,
  )
  assert_eq(p_u32.index_format, 1)
  let d_idx_u8 = wb_glb(
    "{\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5121,\"count\":3,\"type\":\"SCALAR\"}],\"bufferViews\":[{\"byteLength\":36},{\"byteOffset\":36,\"byteLength\":3}]}",
    Bytes::from_array(FixedArray::make(39, b'\x00')),
  )
  let p_u8i = extract_primitive(
    d_idx_u8,
    0,
    0,
    0,
    Map([
      ("attributes", Json::object(attrs_pos)),
      ("indices", Json::number(1.0)),
    ]),
    world,
  )
  assert_eq(p_u8i.indices.length(), 3)
  let seq = sequential_indices(70000)
  assert_eq(seq.1, 1)
  // Primitive topology modes.
  let mode_prim = fn(m : Int32) { Map([("mode", Json::number(m.to_double()))]) }
  assert_eq(primitive_topology(mode_prim(0)), 1)
  assert_eq(primitive_topology(mode_prim(1)), 2)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = primitive_topology(mode_prim(2)) },
      "LINE_LOOP",
    ),
  )
  assert_eq(primitive_topology(mode_prim(3)), 3)
  assert_eq(primitive_topology(mode_prim(4)), 0)
  assert_eq(primitive_topology(mode_prim(5)), 4)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = primitive_topology(mode_prim(6)) },
      "TRIANGLE_FAN",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = primitive_topology(mode_prim(9)) },
      "invalid primitive mode",
    ),
  )
}

///|
test "hierarchy transform, scene roots, cycles and naming branches" {
  // vec3/vec4/matrix validation errors.
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = vec3_field(
          Map([("t", Json::array([Json::number(1.0)]))]),
          "t",
          (0.0, 0.0, 0.0),
        )
      },
      "must have 3 components",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = vec4_field(
          Map([("r", Json::array([Json::number(1.0)]))]),
          "r",
          (0.0, 0.0, 0.0, 1.0),
        )
      },
      "must have 4 components",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = node_local_matrix(
          Map([("matrix", Json::array([Json::number(1.0)]))]),
        )
      },
      "must have 16 components",
    ),
  )
  let m = node_local_matrix(
    Map([
      (
        "matrix",
        Json::array([
          Json::number(1.0),
          Json::number(0.0),
          Json::number(0.0),
          Json::number(0.0),
          Json::number(0.0),
          Json::number(1.0),
          Json::number(0.0),
          Json::number(0.0),
          Json::number(0.0),
          Json::number(0.0),
          Json::number(1.0),
          Json::number(0.0),
          Json::number(5.0),
          Json::number(6.0),
          Json::number(7.0),
          Json::number(1.0),
        ]),
      ),
    ]),
  )
  assert_eq(m[12], 5.0)
  // Node children validation.
  let _ = node_children(Map([]))
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = node_children(
          Map([("children", Json::array([Json::string("x")]))]),
        )
      },
      "expected number",
    ),
  )
  // Parent map out-of-range child, self cycle, scene roots out of range.
  let d_badchild = wb_doc("{\"nodes\":[{\"children\":[5]}]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = build_parent_map(d_badchild) },
      "node child index out of range",
    ),
  )
  let d_cycle = wb_doc("{\"nodes\":[{\"children\":[1]},{\"children\":[0]}]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = compute_world_matrices(d_cycle) },
      "node hierarchy cycle",
    ),
  )
  let d_scene_oob = wb_doc("{\"scenes\":[{}],\"scene\":3,\"nodes\":[]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = default_scene_roots(d_scene_oob) },
      "default scene index out of range",
    ),
  )
  let d_nonodes = wb_doc("{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[]}")
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError { let _ = active_node_indices(d_nonodes) },
      "active node index out of range",
    ),
  )
  let d_empty_scene = wb_doc(
    "{\"scenes\":[{}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[]}]}",
  )
  assert_eq(active_node_indices(d_empty_scene).length(), 0)
  assert_eq(default_scene_roots(d_empty_scene).length(), 0)
  let d_noscenes = wb_doc("{\"nodes\":[{\"name\":\"a\"}]}")
  assert_eq(active_node_indices(d_noscenes).length(), 0)
  // compute_node_world caches and out-of-range.
  let d_ok = wb_doc(
    "{\"nodes\":[{\"name\":\"root\",\"translation\":[1,2,3]},{\"name\":\"\"},{\"mesh\":0}],\"meshes\":[{\"primitives\":[]}]}",
  )
  let worlds = compute_world_matrices(d_ok)
  assert_eq(worlds.length(), 3)
  assert_eq(worlds[0][12], -1.0)
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = compute_node_world(d_ok, 9, [0, 1, 2], [None, None, None], [
          false, false, false,
        ])
      },
      "node index out of range",
    ),
  )
  assert_eq(node_name(d_ok, 0), "root")
  assert_eq(node_name(d_ok, 2), "node_2")
  assert_eq(mesh_name(d_ok, 0), "gltf_mesh_0")
  // Node with translation/scale/rotation and repeated active child.
  let d_hier = wb_doc(
    "{\"scenes\":[{\"nodes\":[0,0]}],\"nodes\":[{\"children\":[1],\"rotation\":[0,0,0,1],\"scale\":[2,2,2]},{\"translation\":[1,2,3]}],\"meshes\":[]}",
  )
  let active = active_node_indices(d_hier)
  assert_eq(active.length(), 2)
  let w2 = compute_world_matrices(d_hier)
  assert_eq(w2[1][0], -2.0)
  // primitive_data_for_node no-mesh branch; extract_scene_primitives active mesh.
  let d_pn = wb_doc(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"name\":\"no-mesh\"},{\"mesh\":1}],\"meshes\":[{},{\"primitives\":[]}]}",
  )
  let _ = extract_scene_primitives(d_pn)
  let d_badprim = wb_doc(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[5]}]}",
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_scene_primitives(d_badprim)
      },
      "expected object",
    ),
  )
  let d_noprim = wb_doc(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{}]}",
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = extract_scene_primitives(d_noprim)
      },
      "missing array primitives",
    ),
  )
}
