// Pure glTF parser/accessor tests against upstream-generated goldens.

///|
fn golden_values(id : String) -> FixedArray[Double] {
  for entry in @gltf.gltf_number_goldens {
    if entry.id == id {
      return entry.values
    }
  }
  abort("missing gltf golden: " + id)
}

///|
fn assert_values_close(
  actual : FixedArray[Double],
  expected : FixedArray[Double],
) -> Unit raise {
  assert_eq(actual.length(), expected.length())
  for i in 0..<actual.length() {
    assert_true(
      (actual[i] - expected[i]).abs() < 1.0e-5,
      msg="mismatch at " +
        i.to_string() +
        ": " +
        actual[i].to_string() +
        " vs " +
        expected[i].to_string(),
    )
  }
}

///|
fn json_doc_bytes(text : String) -> Bytes {
  @utf8.encode(text)
}

///|
test "gltf goldens consume upstream CPU results" {
  let core = @gltf.parse_gltf_bytes(@gltf.fixture_core_triangle)
  assert_values_close(
    @gltf.resolve_accessor(core, 0).values,
    golden_values("core_position"),
  )
  assert_values_close(
    @gltf.resolve_accessor(core, 1).values,
    golden_values("core_normal"),
  )
  assert_values_close(
    @gltf.resolve_accessor(core, 2).values,
    golden_values("core_uv"),
  )
  assert_values_close(
    @gltf.resolve_accessor(core, 3).values,
    golden_values("core_indices"),
  )

  let sparse = @gltf.parse_gltf_bytes(@gltf.fixture_sparse_triangle)
  assert_values_close(
    @gltf.resolve_accessor(sparse, 0).values,
    golden_values("sparse_position"),
  )

  let inter = @gltf.parse_gltf_bytes(@gltf.fixture_interleaved_quad)
  match @gltf.interleave_source(inter, 0, true) {
    Some(s) => {
      assert_eq(s.stride.to_double(), golden_values("interleave_p_stride")[0])
      assert_eq(s.offset.to_double(), golden_values("interleave_p_offset")[0])
      assert_eq(
        s.count.to_double(),
        golden_values("interleave_vertex_count")[0],
      )
    }
    None => assert_true(false)
  }
  match @gltf.interleave_source(inter, 1, true) {
    Some(s) =>
      assert_eq(s.stride.to_double(), golden_values("interleave_n_stride")[0])
    None => assert_true(false)
  }
  match @gltf.interleave_source(inter, 2, true) {
    Some(s) =>
      assert_eq(s.offset.to_double(), golden_values("interleave_u_offset")[0])
    None => assert_true(false)
  }

  let smooth_pos : FixedArray[Double] = [
    0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 0.0,
  ]
  let smooth_idx : FixedArray[Int32] = [0, 1, 2, 0, 2, 3]
  assert_values_close(
    @gltf.compute_smooth_normals(smooth_pos, smooth_idx, 4),
    golden_values("smooth_normals"),
  )

  let worlds = @gltf.compute_world_matrices(core)
  assert_values_close(worlds[0], golden_values("core_node_world"))

  let inst = @gltf.parse_gltf_bytes(@gltf.fixture_instancing)
  assert_values_close(
    @gltf.resolve_accessor(inst, 4).values,
    golden_values("instancing_translation"),
  )
  assert_eq(golden_values("instancing_primitive_count")[0], 1.0)
}

///|
test "extract scene primitives covers core, interleave and sparse" {
  let core = @gltf.parse_gltf_bytes(@gltf.fixture_core_triangle)
  let prims = @gltf.extract_scene_primitives(core)
  assert_eq(prims.length(), 1)
  let p = prims[0]
  assert_eq(p.vertex_count, 3)
  assert_eq(p.index_count, 3)
  assert_eq(p.index_format, 0)
  assert_eq(p.flat_normal, false)
  assert_eq(p.topology, 0)
  assert_eq(p.material_index, Some(0))
  assert_eq(p.tangents, None)
  assert_eq(p.uvs2, None)
  assert_eq(p.colors, None)
  assert_eq(@gltf.active_node_indices(core), [0])
  assert_eq(@gltf.node_name(core, 0), "TriNode")
  assert_eq(@gltf.mesh_name(core, 0), "TriMesh")
  assert_eq(
    @gltf.mesh_name(@gltf.parse_gltf_bytes(@gltf.fixture_sparse_triangle), 0),
    "gltf_mesh_0",
  )
  assert_eq(
    @gltf.node_name(@gltf.parse_gltf_bytes(@gltf.fixture_sparse_triangle), 0),
    "node_0",
  )

  let inter = @gltf.parse_gltf_bytes(@gltf.fixture_interleaved_quad)
  let ip = @gltf.extract_scene_primitives(inter)[0]
  assert_eq(ip.vertex_count, 4)
  assert_eq(ip.index_count, 6)
  assert_true(ip.interleave_position is Some(_))
  assert_true(ip.interleave_normal is Some(_))
  assert_true(ip.interleave_uv is Some(_))

  let sparse = @gltf.parse_gltf_bytes(@gltf.fixture_sparse_triangle)
  let sp = @gltf.extract_scene_primitives(sparse)[0]
  assert_values_close(sp.positions, golden_values("sparse_position"))
  assert_eq(sp.material_index, None)
  assert_eq(sp.uvs[0], 0.0)
}

///|
test "external multi-buffer glTF resolves relative buffer payloads" {
  let raw = @gltf.parse_gltf_bytes(@gltf.fixture_external_gltf)
  let reqs = @gltf.external_buffer_requests(raw)
  assert_eq(reqs.length(), 2)
  assert_eq(reqs[0].0, 0)
  assert_eq(reqs[0].1, "external0.bin")
  assert_eq(reqs[1].0, 1)
  assert_eq(reqs[1].1, "external1.bin")
  let ext : Map[Int32, Bytes] = Map([
    (0, @gltf.fixture_external0_bin),
    (1, @gltf.fixture_external1_bin),
  ])
  let doc = @gltf.resolve_gltf_buffers(raw, ext)
  assert_eq(@gltf.external_buffer_requests(doc).length(), 0)
  assert_eq(
    @gltf.resolve_gltf_buffers(doc, Map([])).bin.length(),
    doc.bin.length(),
  )
  let p = @gltf.extract_scene_primitives(doc)[0]
  assert_eq(p.vertex_count, 4)
  assert_eq(p.index_count, 6)
  assert_eq(p.positions[0], -1.0)
}

///|
test "data URI buffers decode with base64 and baseless inputs stay pure" {
  let doc = @gltf.resolve_gltf_buffers(
    @gltf.parse_gltf_bytes(
      json_doc_bytes(
        "{\"asset\":{\"version\":\"2.0\"},\"buffers\":[{\"uri\":\"data:application/octet-stream;base64,AAECAwQFBgcICQoL\",\"byteLength\":12}]}",
      ),
    ),
    Map([]),
  )
  assert_eq(doc.bin.length(), 12)
  assert_eq(doc.bin[11], 11)
  let no_buffers = @gltf.resolve_gltf_buffers(
    @gltf.parse_gltf_bytes(json_doc_bytes("{\"asset\":{\"version\":\"2.0\"}}")),
    Map([]),
  )
  assert_eq(no_buffers.bin.length(), 0)
  let empty_buffer = @gltf.resolve_gltf_buffers(
    @gltf.parse_gltf_bytes(
      json_doc_bytes(
        "{\"asset\":{\"version\":\"2.0\"},\"buffers\":[{\"byteLength\":0}]}",
      ),
    ),
    Map([]),
  )
  assert_eq(empty_buffer.bin.length(), 0)
}
