// Black-box tests for scene assembly, registration and disposal.

///|
fn box_mesh(engine : @core.EngineContext, name : String) -> @core.Mesh {
  let mesh = @core.create_box(engine)
  mesh.set_name(name)
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  mesh
}

///|
test "create_scene_context builds the default render task" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  assert_eq(scene.meshes.length(), 0)
  assert_eq(scene.lights.length(), 0)
  assert_true(scene.camera is None)
  assert_eq(scene.clear_color.r, 0.2)
  assert_eq(scene.clear_color.g, 0.2)
  assert_eq(scene.clear_color.b, 0.3)
  assert_eq(scene.clear_color.a, 1.0)
  assert_eq(scene.fixed_delta_ms, 0.0)
  assert_true(scene.name is None)
  assert_eq(scene.registered, false)
  assert_eq(scene.disposed, false)
  assert_true(scene.default_render_task is Some(_))
  assert_eq(scene.frame_graph.tasks.length(), 1)
  let bare = @core.create_scene_context(engine.surfaces[0], options=@core.SceneContextOptions::{
    default_render_task: Some(false),
  })
  assert_true(bare.default_render_task is None)
  assert_eq(bare.frame_graph.tasks.length(), 0)
  scene.set_name(Some("main"))
  assert_eq(scene.name, Some("main"))
  scene.set_clear_color(@gpu.Color::new(1.0, 0.0, 0.0, a=0.5))
  assert_eq(scene.clear_color.r, 1.0)
  assert_eq(scene.clear_color.a, 0.5)
  scene.set_fixed_delta_ms(16.0)
  assert_eq(scene.fixed_delta_ms, 16.0)
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  scene.set_camera(Some(camera))
  assert_true(scene.camera is Some(_))
  scene.set_camera(None)
  assert_true(scene.camera is None)
}

///|
test "add_to_scene collects meshes, lights, cameras and children" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let mesh = box_mesh(engine, "box")
  let light = @core.create_hemispheric_light()
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let parent = @core.create_transform_node("parent")
  parent.position().set_x(3.0)
  let child = @core.create_transform_node("child")
  let child_node : &@core.SceneNode = child
  parent.children().push(child_node)
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(mesh))
  @core.add_to_scene(
    scene,
    @core.SceneEntity::Light(@core.Light::Hemispheric(light)),
  )
  @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  @core.add_to_scene(scene, @core.SceneEntity::Transform(parent))
  assert_eq(scene.meshes.length(), 1)
  assert_eq(scene.lights.length(), 1)
  assert_true(scene.camera is Some(_))
  assert_true(child.parent() is Some(_))
  match child.parent() {
    Some(provider) => assert_eq(provider.world_matrix()[12], 3.0)
    None => assert_true(false)
  }
}

///|
test "add_to_scene rejects a disposed mesh with upstream error 916" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let mesh = box_mesh(engine, "box")
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(mesh))
  @core.remove_from_scene(scene, @core.SceneEntity::Mesh(mesh))
  let mut raised = false
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(mesh)) catch {
    err => {
      raised = true
      match err {
        @core.MoonbabyError::LiteError(code, args) => {
          assert_eq(code, 916)
          assert_eq(args.length(), 1)
          assert_eq(args[0], "box")
        }
        @core.MoonbabyError::Gpu(_) => assert_true(false)
      }
      assert_eq(
        @core.decode_error(err),
        "Mesh \"box\" cannot be added: it was disposed when it left its last scene. Create a new mesh instead.",
      )
    }
  }
  assert_true(raised)
}

///|
test "remove_from_scene releases meshes and detaches hierarchies" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let mesh = box_mesh(engine, "box")
  let light = @core.create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 3.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let parent = @core.create_transform_node("parent")
  let child = @core.create_transform_node("child")
  let child_node : &@core.SceneNode = child
  parent.children().push(child_node)
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(mesh))
  @core.add_to_scene(
    scene,
    @core.SceneEntity::Light(@core.Light::Directional(light)),
  )
  @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  @core.add_to_scene(scene, @core.SceneEntity::Transform(parent))
  @core.remove_from_scene(scene, @core.SceneEntity::Mesh(mesh))
  assert_eq(scene.meshes.length(), 0)
  assert_eq(mesh.disposed, true)
  assert_false(mock.log().contains("buffer_destroy|"))
  @core.flush_gpu_retirements(engine)
  assert_true(mock.log().contains("buffer_destroy|"))
  @core.remove_from_scene(
    scene,
    @core.SceneEntity::Light(@core.Light::Directional(light)),
  )
  assert_eq(scene.lights.length(), 0)
  @core.remove_from_scene(scene, @core.SceneEntity::Camera(camera))
  assert_true(scene.camera is None)
  @core.remove_from_scene(scene, @core.SceneEntity::Transform(parent))
  assert_true(child.parent() is None)
  // Removing a mesh that is not in the scene still releases its buffers.
  let orphan = box_mesh(engine, "orphan")
  @core.remove_from_scene(scene, @core.SceneEntity::Mesh(orphan))
  assert_eq(orphan.disposed, true)
  // Removing an unknown camera / light / transform is a no-op.
  @core.remove_from_scene(scene, @core.SceneEntity::Camera(camera))
  @core.remove_from_scene(
    scene,
    @core.SceneEntity::Light(
      @core.Light::Hemispheric(@core.create_hemispheric_light()),
    ),
  )
  @core.remove_from_scene(
    scene,
    @core.SceneEntity::Transform(@core.create_transform_node("unused")),
  )
}

///|
test "register_scene is idempotent and on_before_render runs per update" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  register_scene_ready(scene)
  register_scene_ready(scene)
  assert_eq(scene.registered, true)
  assert_eq(engine.surfaces[0].contexts.length(), 1)
  let deltas : Array[Double] = []
  @core.on_before_render(scene, fn(delta) { deltas.push(delta) })
  @core.on_before_render(scene, fn(_delta) { deltas.push(-1.0) })
  scene.update(16.0)
  assert_eq(deltas.length(), 2)
  // Upstream `onBeforeRender` uses unshift: latest registration runs first.
  assert_eq(deltas[0], -1.0)
  assert_eq(deltas[1], 16.0)
  scene.set_fixed_delta_ms(33.0)
  scene.update(16.0)
  assert_eq(deltas[2], -1.0)
  assert_eq(deltas[3], 33.0)
  scene.set_fixed_delta_ms(0.0)
  scene.update(8.0)
  assert_eq(deltas[4], -1.0)
  assert_eq(deltas[5], 8.0)
}

///|
test "dispose_scene unregisters, disposes the frame graph and releases meshes" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let mesh = box_mesh(engine, "box")
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(mesh))
  register_scene_ready(scene)
  @core.dispose_scene(scene)
  assert_eq(scene.disposed, true)
  assert_eq(scene.registered, false)
  assert_eq(engine.surfaces[0].contexts.length(), 0)
  assert_eq(scene.meshes.length(), 0)
  assert_eq(scene.lights.length(), 0)
  assert_eq(scene.frame_graph.tasks.length(), 0)
  assert_true(scene.default_render_task is None)
  assert_true(scene.camera is None)
  assert_eq(mesh.disposed, true)
  @core.dispose_scene(scene)
  assert_eq(engine.surfaces[0].contexts.length(), 0)
  // Disposing an unregistered scene skips the context removal.
  let other = @core.create_scene_context(engine.surfaces[0])
  @core.dispose_scene(other)
  assert_eq(other.disposed, true)
  // A disposed scene cannot be registered again (upstream leaves it retired).
  register_scene_ready(other)
  assert_eq(other.registered, false)
  assert_eq(engine.surfaces[0].contexts.length(), 0)
}

///|
test "create_default_camera frames the visible meshes" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let empty = @core.create_default_camera(scene)
  assert_eq(empty.radius, 1.0)
  assert_eq(empty.near_plane, 0.01)
  assert_eq(empty.far_plane, 1000.0)
  assert_eq(empty.target.x(), 0.0)
  assert_true(scene.camera is Some(_))
  let mesh = @core.create_box(engine, options=@mesh.BoxOptions::new(size=2.0))
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(mesh))
  let framed = @core.create_default_camera(scene)
  assert_true(close(framed.radius, 12.0.sqrt() * 1.5))
  assert_true(close(framed.near_plane, framed.radius * 0.01))
  assert_true(close(framed.far_plane, framed.radius * 1000.0))
  assert_eq(framed.alpha, -(@cmath.PI / 2.0))
  assert_eq(framed.beta, @cmath.PI / 2.0)
  // A hidden mesh contributes nothing; a mesh without bounds is skipped.
  let mesh_node : &@core.SceneNode = mesh
  @core.set_mesh_visible(mesh_node, false)
  let hidden = @core.create_default_camera(scene)
  assert_eq(hidden.radius, 1.0)
  let unbounded = @core.create_mesh_from_data(engine, "empty", [], [], [])
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(unbounded))
  let with_unbounded = @core.create_default_camera(scene)
  assert_eq(with_unbounded.radius, 1.0)
}

///|
test "camera children use the camera as parent and follow camera pose" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  camera.set_parent(
    Some(@core.create_transform_node("rig", px=2.0, py=0.0, pz=0.0)),
  )
  let child_mesh = box_mesh(engine, "attached")
  child_mesh.position().set(0.5, 1.0, -0.25)
  let local_before = child_mesh.world_matrix().copy()
  camera.children.push(child_mesh)
  @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  assert_eq(scene.meshes.length(), 1)
  match child_mesh.parent() {
    Some(provider) =>
      for i in 0..<16 {
        assert_true(close(provider.world_matrix()[i], camera.world_matrix()[i]))
      }
    None => assert_true(false)
  }
  // Child world = camera.world * child_local (parent transform included).
  let expected0 = @math.multiply_mat4(camera.world_matrix(), local_before)
  for i in 0..<16 {
    assert_true(close(child_mesh.world_matrix()[i], expected0[i]))
  }
  // Moving the camera pose (not touching the child) updates the child.
  camera.set_alpha(0.6)
  let expected1 = @math.multiply_mat4(camera.world_matrix(), local_before)
  let mut moved = false
  for i in 0..<16 {
    assert_true(close(child_mesh.world_matrix()[i], expected1[i]))
    if (expected1[i] - expected0[i]).abs() > 1.0e-3 {
      moved = true
    }
  }
  assert_true(moved)
  @core.remove_from_scene(scene, @core.SceneEntity::Camera(camera))
  assert_eq(scene.meshes.length(), 0)
  assert_true(child_mesh.disposed)
  assert_true(child_mesh.parent() is None)
  assert_true(camera.parent() is None)
}

///|
test "nested carrier -> camera -> mesh chain propagates ancestor motion" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let scene = @core.create_scene_context(engine.surfaces[0])
  let carrier = @core.create_transform_node("carrier", px=4.0)
  let camera = @core.create_arc_rotate_camera(0.0, 1.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  // Camera is parented to the carrier; the mesh is a child of the camera.
  camera.set_parent(Some(carrier))
  let child_mesh = box_mesh(engine, "payload")
  child_mesh.position().set(0.0, 0.0, 1.5)
  let local_before = child_mesh.world_matrix().copy()
  camera.children.push(child_mesh)
  @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  let eye_before = @core.get_camera_position(camera)
  let local_cam = @core.create_arc_rotate_camera(0.0, 1.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let expected_local_chain = @math.multiply_mat4(
    local_cam.world_matrix(),
    local_before,
  )
  let world_before = @math.multiply_mat4(
    carrier.world_matrix(),
    expected_local_chain,
  )
  for i in 0..<16 {
    assert_true(close(child_mesh.world_matrix()[i], world_before[i]))
  }
  // Move ONLY the carrier TransformNode: camera and child mesh both follow
  // without touching camera or child fields.
  carrier.position().set(10.0, 0.0, 0.0)
  let eye_after = @core.get_camera_position(camera)
  assert_true(close(eye_after.x - eye_before.x, 6.0))
  let expected_after = @math.multiply_mat4(camera.world_matrix(), local_before)
  for i in 0..<16 {
    assert_true(close(child_mesh.world_matrix()[i], expected_after[i]))
  }
  assert_true((child_mesh.world_matrix()[12] - world_before[12]).abs() > 1.0)
}
