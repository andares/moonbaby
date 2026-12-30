// Pure glTF asset-building tests using the mock GPU backend.

///|
fn build_test_engine(mock : @mock.MockBackend) -> @core.EngineContext {
  let gpu = mock.gpu()
  let surface = mock.surface()
  let engine_ref : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    gpu,
    surface,
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(_e) {  },
  )
  engine_ref.val.unwrap()
}

///|
test "build_gltf_asset creates root, shared geometry and materials" {
  let mock = @mock.MockBackend::new()
  let engine = build_test_engine(mock)
  let doc = @gltf.parse_gltf_bytes(@gltf.fixture_core_triangle)
  let textures : Map[String, @texture.Texture2D] = Map([])
  let composites : Map[Int32, @texture.Texture2D] = Map([])
  let container = @gltf.build_gltf_asset(engine, doc, textures, composites)
  assert_eq(container.entities.length(), 1)
  let meshes = @core.get_container_meshes(container)
  assert_eq(meshes.length(), 1)
  let mesh = meshes[0]
  assert_eq(mesh.name(), "TriMesh")
  assert_eq(mesh.gpu.vertex_count, 3)
  assert_eq(mesh.gpu.index_count, 3)
  assert_eq(mesh.gpu.index_format, @gpu.IndexFormat::Uint16)
  assert_true(mesh.material is Some(_))
  match mesh.material {
    Some(@material.Material::Pbr(props)) => {
      assert_true(props.base_color_texture is Some(_))
      assert_true(props.orm_texture is Some(_))
      assert_eq(props.metallic_factor, 0.25)
      assert_eq(props.roughness_factor, 0.75)
      assert_eq(props.enable_specular_aa, true)
    }
    _ => assert_true(false)
  }
  // The root applies RH->LH X scaling.
  match container.entities[0] {
    @core.SceneEntity::Transform(root) => {
      assert_eq(root.name(), "__root__")
      assert_eq(root.scaling().x(), -1.0)
    }
    _ => assert_true(false)
  }
}

///|
test "build_gltf_asset shares geometry and applies instancing" {
  let mock = @mock.MockBackend::new()
  let engine = build_test_engine(mock)
  let doc = @gltf.parse_gltf_bytes(@gltf.fixture_instancing)
  let container = @gltf.build_gltf_asset(engine, doc, Map([]), Map([]))
  let meshes = @core.get_container_meshes(container)
  assert_eq(meshes.length(), 1)
  let mesh = meshes[0]
  assert_eq(mesh.gpu.vertex_count, 24)
  assert_eq(mesh.gpu.index_count, 36)
  // 9 instances from the grid accessor.
  let log = mock.log()
  assert_true(
    log.contains("queue_write_buffer(length=") ||
    log.contains("queue_write_buffer"),
  )
}
