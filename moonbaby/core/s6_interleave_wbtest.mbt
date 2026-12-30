// White-box S6 tests for all-attribute interleave packing, cross-geometry
// bufferView upload sharing, bind offset 0 and unique destruction.

///|
fn count_inter_str(haystack : String, needle : String) -> Int32 {
  haystack.split(needle).count() - 1
}

///|
fn inter_full_spec(indices : FixedArray[Int32]) -> MeshGeometrySpec {
  MeshGeometrySpec::{
    positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: Some([1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0]),
    uvs: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    uvs2: Some([0.0, 0.0, 1.0, 0.0, 0.0, 1.0]),
    colors: Some([1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]),
    indices,
    index_format: @gpu.IndexFormat::Uint16,
    interleave_position: Some(InterleavedAttributeSource::{
      buffer_view_id: 10,
      data: Bytes::make(216, b'\x00'),
      stride: 72L,
      offset: 0L,
      vertex_count: 3,
    }),
    interleave_normal: Some(InterleavedAttributeSource::{
      buffer_view_id: 10,
      data: Bytes::make(216, b'\x00'),
      stride: 72L,
      offset: 12L,
      vertex_count: 3,
    }),
    interleave_uv: Some(InterleavedAttributeSource::{
      buffer_view_id: 10,
      data: Bytes::make(216, b'\x00'),
      stride: 72L,
      offset: 40L,
      vertex_count: 3,
    }),
  }
}

///|
test "all-attribute interleave shares bufferView across geometries and destroys once" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let pool : Map[Int32, InterleavedAllocation] = Map([])
  let extras : Array[(String, InterleavedAttributeSource)] = [
    (
      "tangent",
      InterleavedAttributeSource::{
        buffer_view_id: 10,
        data: Bytes::make(216, b'\x00'),
        stride: 72L,
        offset: 24L,
        vertex_count: 3,
      },
    ),
    (
      "uv2",
      InterleavedAttributeSource::{
        buffer_view_id: 10,
        data: Bytes::make(216, b'\x00'),
        stride: 72L,
        offset: 48L,
        vertex_count: 3,
      },
    ),
    (
      "color",
      InterleavedAttributeSource::{
        buffer_view_id: 10,
        data: Bytes::make(216, b'\x00'),
        stride: 72L,
        offset: 56L,
        vertex_count: 3,
      },
    ),
  ]
  let geom_a = create_mesh_geometry(
    engine,
    "ia",
    inter_full_spec([0, 1, 2]),
    extra_interleave=extras,
    interleave_pool=pool,
  )
  // Second geometry uses a fresh closure with non-matching extra key too to
  // exercise the lookup miss path on its unused attributes.
  let geom_b = create_mesh_geometry(
    engine,
    "ib",
    inter_full_spec([2, 1, 0]),
    extra_interleave=extras + [("unused", extras[0].1)],
    interleave_pool=pool,
  )
  // Only one 216-byte raw buffer was created for both geometries.
  assert_eq(count_inter_str(mock.log(), "create_buffer(size=216"), 1)
  assert_eq(pool.get(10).unwrap().ref_count, 2)
  assert_true(physical_equal(geom_a.gpu.positions, geom_b.gpu.positions))
  assert_true(
    physical_equal(geom_a.gpu.positions, geom_b.gpu.tangents.unwrap()),
  )
  assert_true(physical_equal(geom_a.gpu.positions, geom_b.gpu.uvs2.unwrap()))
  assert_true(physical_equal(geom_a.gpu.positions, geom_b.gpu.colors.unwrap()))
  assert_false(physical_equal(geom_a.gpu.indices, geom_b.gpu.indices))

  // Build a feature-rich PBR shader and verify per-attribute packing offsets.
  let props = @material.create_pbr_material()
  props.normal_texture = Some(
    try! @texture.create_texture_2d_from_pixels(
      engine.device,
      Some(b"\xff\x80\x80\xff"),
      1,
      1,
    ),
  )
  let feats = @material.pbr_material_features(props)
  let composed = @material.compose_pbr_shader(
    feats.features,
    feats.features2,
    2,
    "",
    mesh_features=@material.MSH_HAS_TANGENTS |
      @material.MSH_HAS_UV2 |
      @material.MSH_HAS_VERTEX_COLOR,
  )
  let mesh_a = create_mesh_with_geometry("ia", geom_a)
  mesh_a.set_material(@material.Material::Pbr(props))
  let packed = with_mesh_packing(composed, mesh_a)
  for i, layout in packed.vertex_buffer_layouts {
    assert_eq(layout.array_stride, 72L)
    let first = packed.vertex_buffer_attributes[i][0]
    let offset = layout.attributes[0].offset
    if first == "position" {
      assert_eq(offset, 0L)
    } else if first == "normal" {
      assert_eq(offset, 12L)
    } else if first == "tangent" {
      assert_eq(offset, 24L)
    } else if first == "uv" {
      assert_eq(offset, 40L)
    } else if first == "uv2" {
      assert_eq(offset, 48L)
    } else if first == "color" {
      assert_eq(offset, 56L)
    }
  }
  assert_eq(packing_key(mesh_a), "72,0/72,12/72,40/72,24/72,48/72,56")

  let scene = create_scene_context(engine.surfaces[0])
  let _cam = create_default_camera(scene)
  add_to_scene(scene, SceneEntity::Mesh(mesh_a))
  let mesh_b = create_mesh_with_geometry("ib", geom_b)
  mesh_b.set_material(@material.Material::Pbr(props))
  add_to_scene(scene, SceneEntity::Mesh(mesh_b))
  let mut reg_ok = false
  register_scene(scene, on_done=fn() { reg_ok = true }, on_error=fn(_) {
    abort("interleave scene register failed")
  })
  assert_true(reg_ok)
  render_frame(engine, 16.0)
  assert_eq(engine.draw_call_count, 2)
  assert_true(
    mock.log().contains("render_pass_set_vertex_buffer(slot=1,offset=none"),
  )

  // Releasing geometry A retires only its own index buffer; shared vertex
  // allocation stays alive for geometry B.
  let d0 = count_inter_str(mock.log(), "buffer_destroy")
  mesh_a.release_gpu(engine)
  drain_gpu_retirements(engine)
  assert_eq(count_inter_str(mock.log(), "buffer_destroy") - d0, 1)
  assert_eq(pool.get(10).unwrap().ref_count, 1)

  // Releasing geometry B drops the last owner of the raw buffer -> destroyed once.
  let d1 = count_inter_str(mock.log(), "buffer_destroy")
  mesh_b.release_gpu(engine)
  drain_gpu_retirements(engine)
  assert_eq(count_inter_str(mock.log(), "buffer_destroy") - d1, 2)
  assert_eq(pool.get(10).unwrap().ref_count, 0)

  // Default non-interleaved call without optional args keeps tight fallback
  // and packing_key's original 3-segment shape.
  let plain = create_mesh_geometry(engine, "plain", inter_full_spec([0, 1, 2]))
  assert_true(plain.gpu.position_packing is Some(_))
  let tight = s6_tri_mesh(engine)
  assert_eq(packing_key(tight), "-/-/-")
  // Suppress unused warning on tight (release through mesh ownership).
  tight.release_gpu(engine)
  drain_gpu_retirements(engine)
  let _ = plain
  dispose_scene(scene)
}

///|
test "empty optional attributes do not allocate orphaned zero-sized buffers" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let spec = inter_full_spec([0, 1, 2])
  let empty = MeshGeometrySpec::{
    ..spec,
    tangents: Some([]),
    uvs2: Some([]),
    colors: Some([]),
  }
  let geom = create_mesh_geometry(engine, "empty-options", empty)
  assert_true(geom.gpu.tangents is None)
  assert_true(geom.gpu.uvs2 is None)
  assert_true(geom.gpu.colors is None)
  assert_false(mock.log().contains("create_buffer(size=0"))
}

///|
test "zero-ref interleaved pool entries are never resurrected" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let pool : Map[Int32, InterleavedAllocation] = Map([])
  let extras : Array[(String, InterleavedAttributeSource)] = [
    (
      "tangent",
      InterleavedAttributeSource::{
        buffer_view_id: 10,
        data: Bytes::make(216, b'\x00'),
        stride: 72L,
        offset: 24L,
        vertex_count: 3,
      },
    ),
  ]
  let ga = create_mesh_geometry(
    engine,
    "retire-a",
    inter_full_spec([0, 1, 2]),
    extra_interleave=extras,
    interleave_pool=pool,
  )
  let ma = create_mesh_with_geometry("retire-a", ga)
  let old_buffer = ga.gpu.positions
  ma.release_gpu(engine)
  assert_eq(pool.get(10).unwrap().ref_count, 0)

  // Create before the old retirement callback has run: a new allocation must
  // be uploaded rather than reusing the buffer the callback is about to destroy.
  let gb = create_mesh_geometry(
    engine,
    "retire-b",
    inter_full_spec([2, 1, 0]),
    extra_interleave=extras,
    interleave_pool=pool,
  )
  assert_false(physical_equal(old_buffer, gb.gpu.positions))
  assert_eq(pool.get(10).unwrap().ref_count, 1)
  drain_gpu_retirements(engine)
  let mb = create_mesh_with_geometry("retire-b", gb)
  mb.release_gpu(engine)
  drain_gpu_retirements(engine)
  assert_eq(count_inter_str(mock.log(), "create_buffer(size=216"), 2)
}

///|
test "interleaved AABB and vertex count use accessor count not bufferView length" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let values = FixedArray::make(72, 0.0)
  // vertex 1 = (1,0,0), vertex 2 = (0,1,0), then unrelated trailing data.
  values[18] = 1.0
  values[36 + 1] = 1.0
  for i in 54..<72 {
    values[i] = 99.0
  }
  let spec = MeshGeometrySpec::{
    ..inter_full_spec([0, 1, 2]),
    positions: [],
    normals: [],
    uvs: [],
    interleave_position: Some(InterleavedAttributeSource::{
      buffer_view_id: 99,
      data: f32_bytes(values),
      stride: 72L,
      offset: 0L,
      vertex_count: 3,
    }),
  }
  let geom = create_mesh_geometry(engine, "trailing-view", spec)
  assert_eq(geom.gpu.vertex_count, 3)
  assert_eq(geom.bound_min, Some((0.0, 0.0, 0.0)))
  assert_eq(geom.bound_max, Some((1.0, 1.0, 0.0)))
}
