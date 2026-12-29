// Black-box tests for the scene-node transform and hierarchy.

///|
fn close(a : Double, b : Double) -> Bool {
  let diff = a - b
  diff < 1.0e-9 && diff > -1.0e-9
}

///|
test "create_transform_node defaults to the identity transform" {
  let node = @core.create_transform_node("root")
  assert_eq(node.name(), "root")
  assert_eq(node.children().length(), 0)
  assert_true(node.parent() is None)
  assert_eq(node.visible(), true)
  assert_eq(node.position().x(), 0.0)
  assert_eq(node.position().y(), 0.0)
  assert_eq(node.position().z(), 0.0)
  assert_eq(node.rotation_quaternion().x(), 0.0)
  assert_eq(node.rotation_quaternion().w(), 1.0)
  assert_eq(node.scaling().x(), 1.0)
  let world = node.world_matrix()
  assert_eq(world[0], 1.0)
  assert_eq(world[5], 1.0)
  assert_eq(world[10], 1.0)
  assert_eq(world[15], 1.0)
  assert_eq(world[12], 0.0)
  assert_eq(node.world_matrix_version(), 1)
}

///|
test "create_transform_node applies TRS arguments" {
  let node = @core.create_transform_node(
    "t",
    px=1.0,
    py=2.0,
    pz=3.0,
    qx=0.0,
    qy=0.0,
    qz=0.0,
    qw=1.0,
    sx=2.0,
    sy=3.0,
    sz=4.0,
  )
  assert_eq(node.position().y(), 2.0)
  assert_eq(node.scaling().z(), 4.0)
  let world = node.world_matrix()
  assert_true(close(world[0], 2.0))
  assert_true(close(world[5], 3.0))
  assert_true(close(world[10], 4.0))
  assert_true(close(world[12], 1.0))
  assert_true(close(world[13], 2.0))
  assert_true(close(world[14], 3.0))
  let partial = @core.create_transform_node("p", qy=0.0, qw=1.0, sz=2.0)
  assert_true(close(partial.world_matrix()[10], 2.0))
}

///|
test "world matrix recomputes only when the transform changes" {
  let node = @core.create_transform_node("n")
  let v0 = node.world_matrix_version()
  let _ = node.world_matrix()
  assert_eq(node.world_matrix_version(), v0)
  node.position().set_x(1.0)
  let v1 = node.world_matrix_version()
  assert_true(v1 > v0)
  assert_true(close(node.world_matrix()[12], 1.0))
  node.rotation_quaternion().set(0.0, 0.0, 0.0, 1.0)
  let v2 = node.world_matrix_version()
  assert_true(v2 > v1)
  node.scaling().set(2.0, 2.0, 2.0)
  let v3 = node.world_matrix_version()
  assert_true(v3 > v2)
  assert_true(close(node.world_matrix()[0], 2.0))
}

///|
test "parent and children compose world matrices" {
  let parent = @core.create_transform_node("parent", px=1.0)
  let child = @core.create_transform_node("child", px=2.0)
  let parent_node : &@core.SceneNode = parent
  let child_node : &@core.SceneNode = child
  parent.children().push(child_node)
  child.set_parent(Some(parent_node))
  assert_true(close(child.world_matrix()[12], 3.0))
  parent.position().set(5.0, 0.0, 0.0)
  assert_true(close(child.world_matrix()[12], 7.0))
  child.set_parent(None)
  assert_true(close(child.world_matrix()[12], 2.0))
  child.set_name("renamed")
  assert_eq(child.name(), "renamed")
  assert_eq(parent.children().length(), 1)
}

///|
test "set_mesh_visible cascades through the subtree" {
  let root = @core.create_transform_node("root")
  let child = @core.create_transform_node("child")
  let grandchild = @core.create_transform_node("grandchild")
  let root_node : &@core.SceneNode = root
  let child_node : &@core.SceneNode = child
  let grandchild_node : &@core.SceneNode = grandchild
  root.children().push(child_node)
  child.children().push(grandchild_node)
  @core.set_mesh_visible(root_node, false)
  assert_eq(root.visible(), false)
  assert_eq(child.visible(), false)
  assert_eq(grandchild.visible(), false)
  @core.set_mesh_visible(root_node, true)
  assert_eq(root.visible(), true)
  assert_eq(child.visible(), true)
  assert_eq(grandchild.visible(), true)
}

///|
test "nodes keep identity through trait objects" {
  let node = @core.create_transform_node("n")
  let obj : &@core.SceneNode = node
  node.set_name("changed")
  assert_eq(obj.name(), "changed")
  obj.set_name("via-object")
  assert_eq(node.name(), "via-object")
  obj.position().set(1.0, 2.0, 3.0)
  assert_eq(node.position().z(), 3.0)
  assert_true(close(obj.world_matrix()[13], 2.0))
}

///|
test "SceneNode::as_entity round-trips the node kind" {
  let node = @core.create_transform_node("t")
  match node.as_entity() {
    @core.SceneEntity::Transform(seen) => assert_eq(seen.name(), "t")
    _ => assert_true(false)
  }
}

///|
test "NodeState exposes the shared transform state" {
  let state = @core.NodeState::new("state")
  assert_eq(state.name(), "state")
  state.set_name("other")
  assert_eq(state.name(), "other")
  assert_eq(state.children().length(), 0)
  assert_true(state.parent() is None)
  state.set_parent(None)
  assert_eq(state.visible(), true)
  state.set_visible(false)
  assert_eq(state.visible(), false)
  state.position().set(1.0, 0.0, 0.0)
  assert_true(close(state.world_matrix()[12], 1.0))
  assert_true(state.world_matrix_version() > 0)
}

///|
test "IParentable and IWorldMatrixProvider traits accept node and camera parents" {
  let node = @core.create_transform_node("n", px=1.0, py=2.0, pz=3.0)
  let local_node = node.world_matrix().copy()
  let cam = @core.create_arc_rotate_camera(0.0, 1.0, 4.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  // Concrete struct call syntax via IParentable extend.
  node.set_parent(Some(cam))
  assert_true(node.parent() is Some(_))
  let expected = @math.multiply_mat4(cam.world_matrix(), local_node)
  for i in 0..<16 {
    assert_true(close(node.world_matrix()[i], expected[i]))
  }
  // Trait-object methods on IWorldMatrixProvider directly.
  let provider : &@core.IWorldMatrixProvider = node
  assert_true(close(provider.world_matrix()[12], expected[12]))
  assert_true(provider.world_matrix_version() > 0)
  let cam_provider : &@core.IWorldMatrixProvider = cam
  assert_eq(cam_provider.world_matrix_version(), cam.world_matrix_version())
  // Concrete light IParentable methods with a camera parent and a node parent.
  let hemi = @core.create_hemispheric_light()
  let dir = @core.create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  hemi.set_parent(Some(cam))
  dir.set_parent(Some(cam))
  assert_true(hemi.parent() is Some(_))
  assert_true(dir.parent() is Some(_))
  for i in 0..<16 {
    assert_true(close(hemi.world_matrix()[i], cam.world_matrix()[i]))
    assert_true(close(dir.world_matrix()[i], cam.world_matrix()[i]))
  }
  assert_true(hemi.world_matrix_version() > 0)
  assert_true(dir.world_matrix_version() > 0)
  // Reparent concrete light to a TransformNode and to a Mesh.
  hemi.set_parent(Some(node))
  assert_true(hemi.parent() is Some(_))
  // Exercise IParentable methods through &SceneNode trait object upcast too.
  let dir_node : &@core.SceneNode = dir
  let node_provider : &@core.IWorldMatrixProvider = dir_node
  assert_true(node_provider.world_matrix_version() > 0)
  dir_node.set_parent(None)
  assert_true(dir.parent() is None)
  // Light can be a parent of another node (upstream LightBase extends SceneNode).
  node.set_parent(Some(hemi))
  assert_true(node.parent() is Some(_))
  hemi.set_parent(None)
  assert_true(hemi.parent() is None)
}
