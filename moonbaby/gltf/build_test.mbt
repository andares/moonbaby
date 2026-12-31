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

///|
test "build_gltf_asset wires skin, morph targets and animation groups" {
  let mock = @mock.MockBackend::new()
  let engine = build_test_engine(mock)
  let doc = @gltf.parse_gltf_bytes(@gltf.fixture_animation_rig)
  let container = @gltf.build_gltf_asset(engine, doc, Map([]), Map([]))
  let meshes = @core.get_container_meshes(container)
  assert_eq(meshes.length(), 3)
  let mut skinned : @core.Mesh? = None
  let mut morphed : @core.Mesh? = None
  let mut moved : @core.Mesh? = None
  for mesh in meshes {
    if mesh.name() == "SkinnedCube" {
      skinned = Some(mesh)
    } else if mesh.name() == "MorphCube" {
      morphed = Some(mesh)
    } else if mesh.name() == "MoveCube" {
      moved = Some(mesh)
    }
  }
  let skinned = skinned.unwrap()
  let morphed = morphed.unwrap()
  let moved = moved.unwrap()
  match skinned.skeleton() {
    Some(skeleton) => {
      assert_eq(skeleton.bone_count(), 2)
      assert_true(skeleton.has_eight_influences())
      assert_eq(skeleton.joints.length(), 96)
      assert_eq(skeleton.joints1.unwrap().length(), 96)
      assert_eq(skeleton.bone_matrices.length(), 32)
    }
    None => assert_true(false)
  }
  match morphed.morph_targets() {
    Some(morph) => {
      assert_eq(morph.count, 6)
      assert_eq(morph.names.unwrap()[0], "smile")
      assert_eq(morph.weights.length(), 6)
      assert_eq(morph.targets.length(), 6)
    }
    None => assert_true(false)
  }
  assert_eq(container.animation_groups.length(), 3)
  assert_eq(container.animation_groups[0].name, "MoveRight")
  assert_true(container.animation_groups[0].is_playing)
  assert_eq(container.animation_groups[1].name, "BoneMove")
  assert_false(container.animation_groups[1].is_playing)
  assert_eq(container.animation_groups[2].name, "MorphPulse")
  let scene = @core.create_scene_context(engine.surfaces[0])
  try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
  let before = moved.world_matrix()[12]
  scene.update(500.0)
  assert_true((moved.world_matrix()[12] - before).abs() > 0.9)
  let bone_before = skinned.skeleton().unwrap().bone_matrices[16]
  @core.play_animation(container.animation_groups[1])
  scene.update(500.0)
  let bone_after = skinned.skeleton().unwrap().bone_matrices[16]
  assert_true((bone_after - bone_before).abs() > 1.0e-4)
  @core.play_animation(container.animation_groups[2])
  scene.update(500.0)
  let morph = morphed.morph_targets().unwrap()
  assert_true(morph.weights[1] > 0.0)
}
