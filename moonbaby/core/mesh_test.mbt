// Black-box tests for mesh creation and GPU upload.

///|
test "create_mesh_from_data uploads geometry and computes bounds" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let mesh = @core.create_mesh_from_data(
    engine,
    "tri",
    [0.0, 0.0, 0.0, 1.0, 2.0, 3.0, -1.0, 0.0, 1.0],
    [0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0],
    [0, 1, 2],
  )
  assert_eq(mesh.name(), "tri")
  assert_eq(mesh.gpu.vertex_count, 3)
  assert_eq(mesh.gpu.index_count, 3)
  assert_true(mesh.material is None)
  assert_eq(mesh.disposed, false)
  match mesh.bound_min {
    Some(min) => {
      assert_eq(min.0, -1.0)
      assert_eq(min.1, 0.0)
      assert_eq(min.2, 0.0)
    }
    None => assert_true(false)
  }
  match mesh.bound_max {
    Some(max) => {
      assert_eq(max.0, 1.0)
      assert_eq(max.1, 2.0)
      assert_eq(max.2, 3.0)
    }
    None => assert_true(false)
  }
  let log = mock.log()
  assert_true(log.contains("create_buffer(size=36,usage=40,mapped=false)|"))
  assert_true(log.contains("create_buffer(size=12,usage=24,mapped=false)|"))
  assert_true(
    log.contains(
      "queue_write_buffer(offset=0,data=36,data_offset=none,size=none)|",
    ),
  )
  assert_true(
    log.contains(
      "queue_write_buffer(offset=0,data=12,data_offset=none,size=none)|",
    ),
  )
}

///|
test "create_mesh_from_data accepts uvs and drops non-finite bounds" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let empty = @core.create_mesh_from_data(engine, "empty", [], [], [], uvs=[])
  assert_eq(empty.gpu.vertex_count, 0)
  assert_eq(empty.gpu.index_count, 0)
  assert_true(empty.bound_min is None)
  assert_true(empty.bound_max is None)
  let with_uvs = @core.create_mesh_from_data(
    engine,
    "uv",
    [0.0, 0.0, 0.0],
    [0.0, 1.0, 0.0],
    [0],
    uvs=[0.5, 0.5],
  )
  assert_eq(with_uvs.gpu.vertex_count, 1)
  assert_true(with_uvs.bound_min is Some(_))
}

///|
test "create_box and create_sphere build meshes from geometry data" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let box = @core.create_box(engine)
  assert_eq(box.name(), "box")
  assert_eq(box.gpu.vertex_count, 24)
  assert_eq(box.gpu.index_count, 36)
  let sized = @core.create_box(engine, options=@mesh.BoxOptions::new(size=2.0))
  match sized.bound_max {
    Some(max) => assert_eq(max.0, 1.0)
    None => assert_true(false)
  }
  let sphere = @core.create_sphere(engine)
  assert_eq(sphere.name(), "sphere")
  assert_eq(sphere.gpu.vertex_count, 2415)
  assert_eq(sphere.gpu.index_count, 13872)
  let small = @core.create_sphere(
    engine,
    options=@mesh.SphereOptions::new(segments=4),
  )
  assert_eq(small.gpu.vertex_count, 91)
  assert_eq(small.gpu.index_count, 432)
  assert_true(box.entity_id != sphere.entity_id)
  assert_true(small.entity_id != sphere.entity_id)
}

///|
test "set_material assigns the mesh material" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let mesh = @core.create_box(engine)
  assert_true(mesh.material is None)
  let props = @material.create_standard_material()
  mesh.set_material(@material.Material::Standard(props))
  match mesh.material {
    Some(@material.Material::Standard(seen)) => assert_eq(seen.alpha, 1.0)
    Some(@material.Material::Pbr(_)) => assert_true(false)
    None => assert_true(false)
  }
  props.alpha = 0.5
  match mesh.material {
    Some(@material.Material::Standard(seen)) => assert_eq(seen.alpha, 0.5)
    Some(@material.Material::Pbr(_)) => assert_true(false)
    None => assert_true(false)
  }
}

///|
test "meshes are scene nodes" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let mesh = @core.create_box(engine)
  mesh.set_name("renamed")
  assert_eq(mesh.name(), "renamed")
  mesh.position().set(1.0, 0.0, 0.0)
  assert_true(close(mesh.world_matrix()[12], 1.0))
  match mesh.as_entity() {
    @core.SceneEntity::Mesh(seen) => assert_eq(seen.name(), "renamed")
    _ => assert_true(false)
  }
}

///|
test "mesh IParentable supports camera and node parents via dot syntax" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let mesh = @core.create_box(engine)
  mesh.position().set(1.0, 0.0, 0.0)
  let local_m = mesh.world_matrix().copy()
  let cam = @core.create_arc_rotate_camera(0.0, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  mesh.set_parent(Some(cam))
  assert_true(mesh.parent() is Some(_))
  let expected = @math.multiply_mat4(cam.world_matrix(), local_m)
  for i in 0..<16 {
    assert_true(close(mesh.world_matrix()[i], expected[i]))
  }
  assert_true(mesh.world_matrix_version() > 0)
  mesh.set_parent(None)
  assert_true(mesh.parent() is None)
}
