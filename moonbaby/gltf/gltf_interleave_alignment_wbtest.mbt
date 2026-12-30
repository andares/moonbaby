// White-box tests for matrix column alignment and full-attribute GPU interleave.

///|
fn[T] wgi_try(f : () -> T raise GltfError) -> T {
  f() catch {
    InvalidDocument(m) => abort("GltfError I: " + m)
    Unsupported(m) => abort("GltfError U: " + m)
    Resource(m) => abort("GltfError R: " + m)
  }
}

///|
fn wgi_u16b(vals : Array[Int32]) -> Bytes {
  let out = FixedArray::make(vals.length() * 2, b'\x00')
  for i, v in vals {
    out[i * 2] = (v & 0xff).to_byte()
    out[i * 2 + 1] = ((v >> 8) & 0xff).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn wgi_concat(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for p in parts {
    total += p.length()
  }
  let out = FixedArray::make(total, b'\x00')
  let mut off = 0
  for p in parts {
    for i in 0..<p.length() {
      out[off + i] = p[i]
    }
    off += p.length()
  }
  Bytes::from_array(out)
}

///|
fn wgi_put_u16(out : FixedArray[Byte], off : Int32, v : Int32) -> Unit {
  out[off] = (v & 0xff).to_byte()
  out[off + 1] = ((v >> 8) & 0xff).to_byte()
}

///|
test "matrix accessor column alignment for byte/short/float base and sparse" {
  // MAT2 UBYTE: column stride 4, element 8 bytes; byteOffset 4, byteStride 8.
  let m2 = FixedArray::make(20, b'\x7f')
  let m2_vals = [1, 2, 3, 4, 5, 6, 7, 8]
  for e in 0..<2 {
    for c in 0..<2 {
      for r in 0..<2 {
        m2[4 + e * 8 + c * 4 + r] = m2_vals[e * 4 + c * 2 + r].to_byte()
      }
    }
  }
  let m2_doc = wb_acc_doc(
    "{\"bufferView\":0,\"byteOffset\":4,\"componentType\":5121,\"count\":2,\"type\":\"MAT2\"}",
    "{\"byteLength\":20,\"byteStride\":8}",
    Bytes::from_array(m2),
  )
  assert_eq(resolve_accessor(m2_doc, 0).values, [
    1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0,
  ])

  // MAT3 UBYTE with tight element size 12 (not 9) and extra byteStride 16.
  let m3 = FixedArray::make(32, b'\x55')
  let m3_vals = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18]
  for e in 0..<2 {
    for c in 0..<3 {
      for r in 0..<3 {
        m3[e * 16 + c * 4 + r] = m3_vals[e * 9 + c * 3 + r].to_byte()
      }
    }
  }
  let m3_doc = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5121,\"count\":2,\"type\":\"MAT3\"}",
    "{\"byteLength\":32,\"byteStride\":16}",
    Bytes::from_array(m3),
  )
  assert_eq(resolve_accessor(m3_doc, 0).values, [
    1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0,
    16.0, 17.0, 18.0,
  ])

  // MAT3 USHORT: 3 shorts = 6 bytes -> aligned column stride 8, element 24.
  let u3 = FixedArray::make(24, b'\xee')
  let u3_vals = [11, 12, 13, 21, 22, 23, 31, 32, 33]
  for c in 0..<3 {
    for r in 0..<3 {
      wgi_put_u16(u3, c * 8 + r * 2, u3_vals[c * 3 + r])
    }
  }
  let u3_doc = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5123,\"count\":1,\"type\":\"MAT3\"}",
    "{\"byteLength\":24}",
    Bytes::from_array(u3),
  )
  assert_eq(resolve_accessor(u3_doc, 0).values, [
    11.0, 12.0, 13.0, 21.0, 22.0, 23.0, 31.0, 32.0, 33.0,
  ])

  // MAT4 BYTE (4-byte column natural), MAT2 SHORT, signed MAT3 BYTE sparse override.
  let s4 = FixedArray::make(16, b'\xff')
  for i in 0..<16 {
    s4[i] = (i + 1).to_byte()
  }
  let m4_doc = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5120,\"count\":1,\"type\":\"MAT4\"}",
    "{\"byteLength\":16}",
    Bytes::from_array(s4),
  )
  assert_eq(resolve_accessor(m4_doc, 0).values[0], 1.0)
  assert_eq(resolve_accessor(m4_doc, 0).values[15], 16.0)

  let m2s = FixedArray::make(16, b'\x00')
  for c in 0..<2 {
    for r in 0..<2 {
      wgi_put_u16(m2s, c * 4 + r * 2, c * 10 + r + 1)
    }
  }
  let m2s_doc = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5122,\"count\":1,\"type\":\"MAT2\"}",
    "{\"byteLength\":16}",
    Bytes::from_array(m2s),
  )
  assert_eq(resolve_accessor(m2s_doc, 0).values, [1.0, 2.0, 11.0, 12.0])

  // Sparse MAT3 UBYTE overrides the second matrix using aligned columns.
  let base9 = FixedArray::make(24, b'\x00')
  let sp_idx = b"\x01"
  let sp_val = FixedArray::make(12, b'\x66')
  for c in 0..<3 {
    for r in 0..<3 {
      sp_val[c * 4 + r] = (50 + c * 3 + r).to_byte()
    }
  }
  let sp_bin = wgi_concat([
    Bytes::from_array(base9),
    sp_idx,
    Bytes::from_array(sp_val),
  ])
  let sp_doc = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5121,\"count\":2,\"type\":\"MAT3\",\"sparse\":{\"count\":1,\"indices\":{\"bufferView\":1,\"componentType\":5121},\"values\":{\"bufferView\":2}}}",
    "{\"byteLength\":24},{\"byteOffset\":24,\"byteLength\":1},{\"byteOffset\":25,\"byteLength\":12}",
    sp_bin,
  )
  let sv = resolve_accessor(sp_doc, 0).values
  assert_eq(sv[0], 0.0)
  assert_eq(sv[9], 50.0)
  assert_eq(sv[10], 51.0)
  assert_eq(sv[11], 52.0)
  assert_eq(sv[17], 58.0)

  // Element size check must use 12 bytes (not 9), both for bounds and stride.
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_accessor(
          wb_acc_doc(
            "{\"bufferView\":0,\"componentType\":5121,\"count\":1,\"type\":\"MAT3\"}",
            "{\"byteLength\":10}",
            Bytes::make(10, b'\x00'),
          ),
          0,
        )
      },
      "out of bounds",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_accessor(
          wb_acc_doc(
            "{\"bufferView\":0,\"componentType\":5121,\"count\":1,\"type\":\"MAT3\"}",
            "{\"byteLength\":16,\"byteStride\":10}",
            Bytes::make(16, b'\x00'),
          ),
          0,
        )
      },
      "byteStride smaller than element size",
    ),
  )
  // Sparse value bounds check with aligned matrix element size.
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = resolve_accessor(
          wb_acc_doc(
            "{\"componentType\":5121,\"count\":2,\"type\":\"MAT3\",\"sparse\":{\"count\":1,\"indices\":{\"bufferView\":0,\"componentType\":5121},\"values\":{\"bufferView\":1}}}",
            "{\"byteLength\":1},{\"byteOffset\":1,\"byteLength\":10}",
            wb_b([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]),
          ),
          0,
        )
      },
      "sparse value out of bounds",
    ),
  )
  // Unknown accessor type in element layout.
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = accessor_element_layout(
          Map([
            ("type", Json::string("BAD")),
            ("componentType", Json::number(5121)),
          ]),
        )
      },
      "unknown accessor type",
    ),
  )
  assert_true(
    wb_expect_err(
      fn() -> Unit raise GltfError {
        let _ = accessor_element_layout(
          Map([("componentType", Json::number(5121))]),
        )
      },
      "missing type",
    ),
  )
}

///|
fn wgi_full_interleave_glb() -> GltfDocument {
  // 3 vertices, stride 72: pos(0,12) normal(12,12) tangent(24,16) uv0(40,8) uv1(48,8) color(56,16).
  let verts : Array[Double] = []
  let bases = [0, 10, 20]
  for b in bases {
    verts.push(b.to_double())
    verts.push(b.to_double() + 1.0)
    verts.push(b.to_double() + 2.0)
    verts.push(0.0)
    verts.push(0.0)
    verts.push(1.0)
    verts.push(1.0)
    verts.push(0.0)
    verts.push(0.0)
    verts.push(1.0)
    verts.push(0.25)
    verts.push(0.75)
    verts.push(0.5)
    verts.push(0.125)
    verts.push(0.5)
    verts.push(0.25)
    verts.push(0.125)
    verts.push(1.0)
  }
  let vbuf = wb_f32b(verts)
  if vbuf.length() != 216 {
    abort("bad vertex bytes")
  }
  let i0 = wgi_u16b([0, 1, 2])
  let i1 = wgi_u16b([2, 1, 0])
  let bin = wgi_concat([vbuf, i0, i1])
  wb_glb(
    "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0,1]}],\"nodes\":[{\"mesh\":0},{\"mesh\":0}],\"meshes\":[{\"primitives\":[" +
    "{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"TANGENT\":2,\"TEXCOORD_0\":3,\"TEXCOORD_1\":4,\"COLOR_0\":5},\"indices\":6,\"material\":0}," +
    "{\"attributes\":{\"POSITION\":0,\"NORMAL\":1,\"TANGENT\":2,\"TEXCOORD_0\":3,\"TEXCOORD_1\":4,\"COLOR_0\":5},\"indices\":7,\"material\":0}]}]," +
    "\"materials\":[{\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.8,0.7,0.6,1]}}]," +
    "\"accessors\":[" +
    "{\"bufferView\":0,\"byteOffset\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":0,\"byteOffset\":12,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}," +
    "{\"bufferView\":0,\"byteOffset\":24,\"componentType\":5126,\"count\":3,\"type\":\"VEC4\"}," +
    "{\"bufferView\":0,\"byteOffset\":40,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"}," +
    "{\"bufferView\":0,\"byteOffset\":48,\"componentType\":5126,\"count\":3,\"type\":\"VEC2\"}," +
    "{\"bufferView\":0,\"byteOffset\":56,\"componentType\":5126,\"count\":3,\"type\":\"VEC4\"}," +
    "{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}," +
    "{\"bufferView\":2,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]," +
    "\"bufferViews\":[{\"byteLength\":216,\"byteStride\":72},{\"byteOffset\":216,\"byteLength\":6},{\"byteOffset\":222,\"byteLength\":6}]}",
    bin,
  )
}

///|
test "extract_primitive and build_gltf_asset interleave all six float attributes" {
  let doc = wgi_full_interleave_glb()
  let prims = wgi_try(() => extract_scene_primitives(doc))
  assert_eq(prims.length(), 4)
  let p = prims[0]
  assert_true(p.interleave_position is Some(_))
  assert_true(p.interleave_normal is Some(_))
  assert_true(p.interleave_uv is Some(_))
  assert_true(p.interleave_tangent is Some(_))
  assert_true(p.interleave_uv2 is Some(_))
  assert_true(p.interleave_color is Some(_))
  assert_eq(p.interleave_color.unwrap().offset, 56)
  // Raw interleaved attributes stay as raw GPU sources without eager CPU
  // de-stride copies; the color wrapper is present but has no CPU array.
  assert_eq(p.colors.unwrap().length(), 0)
  assert_eq(p.positions.length(), 0)
  assert_eq(p.normals.length(), 0)
  assert_eq(p.uvs.length(), 0)
  assert_eq(p.tangents.unwrap().length(), 0)
  assert_eq(p.uvs2.unwrap().length(), 0)

  let engine = wba_engine()
  let container = wgi_try(() => build_gltf_asset(engine, doc, Map([]), Map([])))
  let meshes = @core.get_container_meshes(container)
  assert_eq(meshes.length(), 4)
  // Bounds are scanned from raw strided bytes even though no CPU positions
  // were materialized.
  assert_eq(meshes[0].bound_min, Some((0.0, 1.0, 2.0)))
  assert_eq(meshes[0].bound_max, Some((20.0, 21.0, 22.0)))
  assert_eq(meshes[0].gpu.vertex_count, 3)
  let b0 = meshes[0].gpu.positions
  let b1 = meshes[1].gpu.positions
  assert_true(physical_equal(b0, b1))
  assert_false(physical_equal(meshes[0].gpu.indices, meshes[1].gpu.indices))
  assert_true(physical_equal(meshes[0].gpu.indices, meshes[2].gpu.indices))
  for m in meshes {
    assert_true(physical_equal(m.gpu.normals, b0))
    assert_true(physical_equal(m.gpu.uvs, b0))
    assert_true(physical_equal(m.gpu.tangents.unwrap(), b0))
    assert_true(physical_equal(m.gpu.uvs2.unwrap(), b0))
    assert_true(physical_equal(m.gpu.colors.unwrap(), b0))
    assert_eq(m.gpu.tangent_packing.unwrap().stride, 72L)
    assert_eq(m.gpu.tangent_packing.unwrap().offset, 24L)
    assert_eq(m.gpu.uvs2_packing.unwrap().offset, 48L)
    assert_eq(m.gpu.colors_packing.unwrap().offset, 56L)
  }

  // Non-VEC4 float COLOR_0 and normalized u16 UV2 do not use raw interleave.
  let bin2 = wgi_concat([
    wb_f32b([0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0]),
    wb_f32b([0.5, 0.5, 0.5, 0.25, 0.25, 0.25, 1.0, 1.0, 1.0]),
    wgi_u16b([0, 1000, 2000, 0, 3000, 4000, 5000, 0, 0, 0]),
  ])
  let d2 = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0,\"COLOR_0\":1,\"TEXCOORD_1\":2}}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"byteOffset\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":2,\"byteOffset\":0,\"componentType\":5123,\"count\":3,\"type\":\"VEC2\"}]," +
    "\"bufferViews\":[{\"byteLength\":36},{\"byteOffset\":36,\"byteLength\":36,\"byteStride\":12},{\"byteOffset\":72,\"byteLength\":20,\"byteStride\":8}]}",
    bin2,
  )
  let p2_arr = wgi_try(() => extract_scene_primitives(d2))
  let p2 = p2_arr[0]
  assert_true(p2.interleave_position is None)
  assert_true(p2.interleave_color is None)
  assert_true(p2.interleave_uv2 is None)
  assert_eq(p2.colors.unwrap()[3], 1.0)

  let odd_stride = wb_acc_doc(
    "{\"bufferView\":0,\"componentType\":5126,\"count\":1,\"type\":\"VEC3\"}",
    "{\"byteLength\":40,\"byteStride\":30}",
    Bytes::make(40, b'\x00'),
  )
  assert_true(interleave_source(odd_stride, 0, true) is None)
  let bad_offset = wb_acc_doc(
    "{\"bufferView\":0,\"byteOffset\":8,\"componentType\":5126,\"count\":1,\"type\":\"VEC3\"}",
    "{\"byteLength\":32,\"byteStride\":16}",
    Bytes::make(32, b'\x00'),
  )
  assert_true(interleave_source(bad_offset, 0, true) is None)
  let tight_offset = wb_acc_doc(
    "{\"bufferView\":0,\"byteOffset\":4,\"componentType\":5126,\"count\":1,\"type\":\"VEC3\"}",
    "{\"byteLength\":20,\"byteStride\":12}",
    Bytes::make(20, b'\x00'),
  )
  assert_true(interleave_source(tight_offset, 0, true) is None)
}

///|
test "missing NORMAL materializes positions only for generated normals" {
  let vertices = [
    0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0,
  ]
  let doc = wb_glb(
    "{\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"attributes\":{\"POSITION\":0},\"indices\":1}]}]," +
    "\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"},{\"bufferView\":1,\"componentType\":5123,\"count\":3,\"type\":\"SCALAR\"}]," +
    "\"bufferViews\":[{\"byteLength\":60,\"byteStride\":24},{\"byteOffset\":60,\"byteLength\":6}]}",
    wgi_concat([wb_f32b(vertices), wgi_u16b([0, 1, 2])]),
  )
  let p = wgi_try(() => extract_scene_primitives(doc))[0]
  assert_true(p.interleave_position is Some(_))
  assert_eq(p.positions.length(), 0)
  assert_eq(p.normals.length(), 9)
  assert_true(p.flat_normal)
}
