// S6 AssetContainer, shared geometry lifecycle and raw-matrix node tests.

///|
test "get_container_meshes walks nested entities and dedups meshes" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let m1 = box_mesh(engine, "m1")
  let m2 = box_mesh(engine, "m2")
  let node = @core.create_transform_node("tn")
  let node_ref : &@core.SceneNode = node
  let m1_node : &@core.SceneNode = m1
  node.children().push(m1_node)
  let light = @core.create_hemispheric_light()
  let light_node = @core.Light::Hemispheric(light).as_node()
  let m2_node : &@core.SceneNode = m2
  light_node.children().push(m2_node)
  let cam = @core.create_arc_rotate_camera(0.0, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let mdup_node : &@core.SceneNode = m1
  cam.children.push(mdup_node)
  let inner = @core.AssetContainer::{
    entities: [@core.SceneEntity::Transform(node), @core.SceneEntity::Mesh(m1)],
    animation_groups: [],
  }
  let outer = @core.AssetContainer::{
    entities: [
      @core.SceneEntity::Container(inner),
      @core.SceneEntity::Light(@core.Light::Hemispheric(light)),
      @core.SceneEntity::Camera(cam),
      @core.SceneEntity::Transform(@core.create_transform_node("plain")),
      @core.SceneEntity::Transform(@core.create_transform_node("empty")),
    ],
    animation_groups: [],
  }
  let meshes = @core.get_container_meshes(outer)
  assert_eq(meshes.length(), 2)
  assert_eq(meshes[0].name(), "m1")
  assert_eq(meshes[1].name(), "m2")
  let _ = node_ref
}

///|
test "container add/remove, shared geometry refcount and scene disposal" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let spec = @core.MeshGeometrySpec::{
    positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: None,
    uvs: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    uvs2: None,
    colors: None,
    indices: [0, 1, 2],
    index_format: @gpu.IndexFormat::Uint16,
    interleave_position: None,
    interleave_normal: None,
    interleave_uv: None,
  }
  let geom = @core.create_mesh_geometry(engine, "shared", spec)
  let m1 = @core.create_mesh_with_geometry("shared-a", geom)
  let m2 = @core.create_mesh_with_geometry("shared-b", geom)
  m1.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  m2.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  let scene1 = @core.create_scene_context(engine.surfaces[0])
  let scene2 = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let cam_ref = @core.SceneEntity::Camera(camera)

  // Nested container adds camera, meshes and light through hierarchy.
  let tn = @core.create_transform_node("parent")
  let m1_node : &@core.SceneNode = m1
  tn.children().push(m1_node)
  let inner = @core.AssetContainer::{
    entities: [@core.SceneEntity::Mesh(m2)],
    animation_groups: [],
  }
  let container = @core.AssetContainer::{
    entities: [
      @core.SceneEntity::Container(inner),
      @core.SceneEntity::Mesh(m1),
      @core.SceneEntity::Transform(tn),
      cam_ref,
      @core.SceneEntity::Light(
        @core.Light::Hemispheric(@core.create_hemispheric_light()),
      ),
    ],
    animation_groups: [],
  }
  try! @core.add_to_scene(scene1, @core.SceneEntity::Container(container))
  assert_eq(scene1.meshes.length(), 2)
  assert_eq(scene1.lights.length(), 1)
  assert_true(scene1.camera is Some(_))
  assert_true(m1.parent() is Some(_))
  // Re-adding a mesh to the same scene is idempotent.
  try! @core.add_to_scene(scene1, @core.SceneEntity::Mesh(m1))
  assert_eq(scene1.meshes.length(), 2)
  // Add both shared meshes to scene2 as well.
  try! @core.add_to_scene(scene2, @core.SceneEntity::Mesh(m1))

  // Removing m1 from scene1 keeps shared GPU alive (still owned by scene2 and m2).
  @core.remove_from_scene(scene1, @core.SceneEntity::Mesh(m1))
  assert_eq(scene1.meshes.length(), 1)
  assert_eq(m1.disposed, false)
  assert_false(mock.log().contains("buffer_destroy|"))
  // Removing container from scene1 releases m2 but keeps m1 (scene2) alive.
  @core.remove_from_scene(scene1, @core.SceneEntity::Container(container))
  assert_eq(m2.disposed, true)
  assert_eq(m1.disposed, false)
  assert_eq(scene1.lights.length(), 0)
  assert_true(scene1.camera is None)

  // Dispose scene2 releases last owners; disposing already-disposed scene is a no-op.
  @core.dispose_scene(scene2)
  assert_eq(m1.disposed, true)
  assert_eq(scene2.disposed, true)
  @core.dispose_scene(scene2)
  @core.flush_gpu_retirements(engine)
  assert_true(mock.log().contains("buffer_destroy|"))
}

///|
test "add_to_scene through a container rejects disposed meshes and remove handles cam/light" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let m = box_mesh(engine, "dead")
  @core.remove_from_scene(scene, @core.SceneEntity::Mesh(m))
  assert_eq(m.disposed, true)
  let container = @core.AssetContainer::{
    entities: [@core.SceneEntity::Mesh(m)],
    animation_groups: [],
  }
  let raised = try {
    @core.add_to_scene(scene, @core.SceneEntity::Container(container))
    false
  } catch {
    _ => true
  }
  assert_true(raised)
  // Removing a light/camera that is not in the scene is a no-op.
  let cam = @core.create_arc_rotate_camera(0.0, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  @core.remove_from_scene(scene, @core.SceneEntity::Camera(cam))
  @core.remove_from_scene(
    scene,
    @core.SceneEntity::Light(
      @core.Light::Hemispheric(@core.create_hemispheric_light()),
    ),
  )
  @core.remove_from_scene(
    scene,
    @core.SceneEntity::Container(@core.AssetContainer::{
      entities: [],
      animation_groups: [],
    }),
  )
  // Add a light then remove it; add camera then a different camera removes old.
  let l = @core.create_hemispheric_light()
  try! @core.add_to_scene(
    scene,
    @core.SceneEntity::Light(@core.Light::Hemispheric(l)),
  )
  @core.remove_from_scene(
    scene,
    @core.SceneEntity::Light(@core.Light::Hemispheric(l)),
  )
  assert_eq(scene.lights.length(), 0)
  let cam2 = @core.create_arc_rotate_camera(0.0, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(cam))
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(cam2))
  @core.remove_from_scene(scene, @core.SceneEntity::Camera(cam))
  assert_true(scene.camera is Some(_))
}

///|
test "raw matrix scene nodes honor override and lock semantics" {
  let m = @math.create_identity_mat4()
  m[0] = 2.0
  m[5] = 3.0
  m[10] = 4.0
  m[12] = 5.0
  m[13] = 6.0
  m[14] = 7.0
  let node = @core.create_scene_node_from_matrix("raw", m)
  let world = node.world_matrix()
  assert_eq(world[0], 2.0)
  assert_eq(world[5], 3.0)
  assert_eq(world[12], 5.0)
  assert_eq(world[15], 1.0)
  // Locked matrix ignores TRS mutations.
  node.position().set_x(99.0)
  node.scaling().set_x(99.0)
  assert_eq(node.world_matrix()[12], 5.0)
  assert_eq(node.world_matrix()[0], 2.0)
  // Unlocked when translation is supplied; mutating transforms clears override.
  let node2 = @core.create_scene_node_from_matrix(
    "raw2",
    m,
    translation=@math.Vec3::{ x: 1.0, y: 2.0, z: 3.0, },
    rotation=@math.Quat::{ x: 0.0, y: 0.0, z: 0.0, w: 1.0, },
    scale=@math.Vec3::{ x: 0.5, y: 0.5, z: 0.5, },
  )
  // Before mutation, override matrix takes precedence.
  assert_eq(node2.world_matrix()[0], 2.0)
  assert_eq(node2.world_matrix()[12], 5.0)
  node2.position().set_x(10.0)
  let after = node2.world_matrix()
  assert_eq(after[12], 10.0)
  assert_eq(after[0], 0.5)
  // Child inherits the raw matrix world transform.
  let child = @core.create_transform_node("child")
  let child_node : &@core.SceneNode = child
  node.children().push(child_node)
  let parent_provider : &@core.IWorldMatrixProvider = node
  child.set_parent(Some(parent_provider))
  let cw = child.world_matrix()
  assert_eq(cw[12], 5.0)
  assert_eq(cw[13], 6.0)
  assert_eq(cw[14], 7.0)
}

///|
test "dispose_scene preserves shared mesh owned by another scene" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene1 = @core.create_scene_context(engine.surfaces[0])
  let scene2 = @core.create_scene_context(engine.surfaces[0])
  let m = box_mesh(engine, "shared")
  try! @core.add_to_scene(scene1, @core.SceneEntity::Mesh(m))
  try! @core.add_to_scene(scene2, @core.SceneEntity::Mesh(m))
  @core.dispose_scene(scene1)
  assert_eq(m.disposed, false)
  @core.dispose_scene(scene2)
  assert_eq(m.disposed, true)
}
