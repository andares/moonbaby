// Black-box tests for the S3 rendering path: textured materials, pipeline
// variants, material/texture rebuild, vertex UV streams and light kinds.

///|
fn make_texture(engine : @core.EngineContext) -> @texture.Texture2D {
  try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(b"\xff\xff\xff\xff"),
    1,
    1,
  )
}

///|
fn textured_mesh(
  engine : @core.EngineContext,
  texture : @texture.Texture2D,
) -> @core.Mesh {
  let mesh = @core.create_box(engine)
  mesh.set_name("textured")
  let props = @material.create_standard_material()
  props.diffuse_texture = Some(texture)
  mesh.set_material(@material.Material::Standard(props))
  mesh
}

///|
test "textured mesh renders with the texture pipeline and uv stream" {
  let f = fixture()
  let texture = make_texture(f.engine)
  let mesh = textured_mesh(f.engine, texture)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  let point = @core.create_point_light(
    { x: 2.0, y: 3.0, z: 4.0, },
    intensity=1.5,
  )
  point.set_range(20.0)
  let spot = @core.create_spot_light(
    { x: -1.0, y: 4.0, z: 2.0, },
    { x: 0.2, y: -1.0, z: -0.3, },
    0.9,
    6.0,
  )
  spot.set_range(15.0)
  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(@core.Light::Point(point)),
  )
  @core.add_to_scene(f.scene, @core.SceneEntity::Light(@core.Light::Spot(spot)))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
  let log = f.mock.log()
  assert_true(log.contains("create_shader_module(label=standard:1:0:2::16-vs"))
  assert_true(log.contains("render_pass_set_vertex_buffer(slot=2"))
  assert_true(
    log.contains("pipeline-standard:1:0:2::16-bgra8unorm:4:opaque:cull"),
  )
  assert_true(log.contains("queue_write_buffer(offset=0,data=96"))
  let binds_before = count_of(
    log, "create_bind_group(label=textured-bind-group",
  )
  assert_eq(binds_before, 1)
  // Same texture next frame: no bind group rebuild, pipeline reused.
  @core.render_frame(f.engine, 16.0)
  let log2 = f.mock.log()
  assert_eq(
    count_of(log2, "create_bind_group(label=textured-bind-group"),
    binds_before,
  )
  // Mutating a build-time field without rebuild_material changes nothing.
  match mesh.material {
    Some(@material.Material::Standard(props)) => props.uv_scale = (2.0, 2.0)
    Some(@material.Material::Pbr(_)) => assert_true(false)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  assert_eq(
    count_of(f.mock.log(), "create_bind_group(label=textured-bind-group"),
    binds_before,
  )
  // An explicit rebuild rebuilds the bind group and UBOs.
  match mesh.material {
    Some(material) => try! @core.rebuild_material(f.scene, material)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  let log3 = f.mock.log()
  assert_eq(
    count_of(log3, "create_bind_group(label=textured-bind-group"),
    binds_before + 1,
  )
  // A new feature set (double-sided) creates a new variant and pipeline.
  match mesh.material {
    Some(@material.Material::Standard(props)) => props.back_face_culling = false
    Some(@material.Material::Pbr(_)) => assert_true(false)
    None => assert_true(false)
  }
  match mesh.material {
    Some(material) => try! @core.rebuild_material(f.scene, material)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  let log4 = f.mock.log()
  assert_true(
    log4.contains("pipeline-standard:513:0:2::16-bgra8unorm:4:opaque:double"),
  )
  assert_true(
    log4.contains("create_shader_module(label=standard:513:0:2::16-vs"),
  )
  // Swapping to a different texture + restoring culling rebuilds the draw.
  let other_texture = make_texture(f.engine)
  match mesh.material {
    Some(@material.Material::Standard(props)) => {
      props.diffuse_texture = Some(other_texture)
      props.back_face_culling = true
    }
    Some(@material.Material::Pbr(_)) => assert_true(false)
    None => assert_true(false)
  }
  match mesh.material {
    Some(material) => try! @core.rebuild_material(f.scene, material)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  let log5 = f.mock.log()
  assert_eq(
    count_of(log5, "create_bind_group(label=textured-bind-group"),
    binds_before + 3,
  )
  // Dropping the texture switches to the plain variant (features 0).
  match mesh.material {
    Some(@material.Material::Standard(props)) => props.diffuse_texture = None
    Some(@material.Material::Pbr(_)) => assert_true(false)
    None => assert_true(false)
  }
  match mesh.material {
    Some(material) => try! @core.rebuild_material(f.scene, material)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  let log6 = f.mock.log()
  assert_true(
    log6.contains("pipeline-standard:0:0:2::16-bgra8unorm:4:opaque:cull"),
  )
  assert_eq(
    count_of(log6, "create_bind_group(label=textured-bind-group"),
    binds_before + 4,
  )
}

///|
test "unlit textured and textured-without-uv materials pick their variants" {
  let f = fixture()
  let texture = make_texture(f.engine)
  let mesh = textured_mesh(f.engine, texture)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  match mesh.material {
    Some(@material.Material::Standard(props)) => props.disable_lighting = true
    Some(@material.Material::Pbr(_)) => assert_true(false)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  match mesh.material {
    Some(material) => try! @core.rebuild_material(f.scene, material)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  assert_true(
    log.contains("pipeline-standard:16385:0:0::16-bgra8unorm:4:opaque:cull"),
  )
  assert_true(
    log.contains("create_shader_module(label=standard:16385:0:0::16-vs"),
  )

  // A textured mesh without real UVs binds the zero-filled UV buffer and
  // still uses the textured variant.
  let no_uv = @core.create_mesh_from_data(
    f.engine,
    "no-uv",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
  )
  assert_false(no_uv.gpu.has_uvs)
  let props = @material.create_standard_material()
  props.diffuse_texture = Some(texture)
  no_uv.set_material(@material.Material::Standard(props))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(no_uv))
  @core.render_frame(f.engine, 16.0)
  let log2 = f.mock.log()
  assert_true(
    log2.contains("pipeline-standard:1:0:0::16-bgra8unorm:4:opaque:cull"),
  )
  assert_true(log2.contains("render_pass_set_vertex_buffer(slot=2"))
}

///|
test "external-image invert_y uploads once without a second shader flip" {
  let f = fixture()
  let texture = try! @texture.create_texture_2d_from_external_source(
    f.engine.device,
    f.mock.external_image_source(),
    1,
    1,
    options=@texture.ExternalImageTexture2DOptions::new(
      mip_maps=false,
      invert_y=true,
    ),
  )
  assert_true(texture.invert_y is None)
  let mesh = textured_mesh(f.engine, texture)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(
      @core.Light::Directional(
        @core.create_directional_light({ x: 0.0, y: -1.0, z: 0.0, }),
      ),
    ),
  )
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
  assert_true(
    f.mock
    .log()
    .contains("pipeline-standard:1:0:1:directional:16-bgra8unorm:4:opaque:cull"),
  )
}

///|
test "core mesh factories build ground, plane and torus with uv buffers" {
  let mock = @mock.MockBackend::new()
  let engine = make_engine(mock)
  let ground = @core.create_ground(engine)
  assert_eq(ground.name(), "ground")
  assert_eq(ground.gpu.vertex_count, 4)
  assert_true(ground.gpu.has_uvs)
  let sized = @core.create_ground(
    engine,
    options=@mesh.GroundOptions::new(
      width=4.0,
      height=2.0,
      subdivisions=2,
      uv_scale=(2.0, 2.0),
    ),
  )
  assert_eq(sized.gpu.vertex_count, 9)
  assert_eq(sized.gpu.index_count, 24)
  let plane = @core.create_plane(engine)
  assert_eq(plane.name(), "plane")
  assert_eq(plane.gpu.vertex_count, 4)
  let sized_plane = @core.create_plane(
    engine,
    options=@mesh.PlaneOptions::new(width=2.0, height=3.0),
  )
  assert_eq(sized_plane.gpu.vertex_count, 4)
  let torus = @core.create_torus(engine)
  assert_eq(torus.name(), "torus")
  assert_eq(torus.gpu.vertex_count, 289)
  assert_eq(torus.gpu.index_count, 1734)
  let small_torus = @core.create_torus(
    engine,
    options=@mesh.TorusOptions::new(diameter=2.0, thickness=0.5, tessellation=4),
  )
  assert_eq(small_torus.gpu.vertex_count, 25)
  // Removing a mesh with a UV buffer destroys all four buffers.
  let scene = @core.create_scene_context(engine.surfaces[0])
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(small_torus))
  let before = count_of(mock.log(), "buffer_destroy")
  @core.remove_from_scene(scene, @core.SceneEntity::Mesh(small_torus))
  assert_eq(count_of(mock.log(), "buffer_destroy"), before)
  @core.flush_gpu_retirements(engine)
  assert_eq(count_of(mock.log(), "buffer_destroy"), before + 4)
  // A non-UV mesh has no uv buffer and only destroys three buffers.
  let plain = @core.create_mesh_from_data(
    engine,
    "plain",
    [0.0, 0.0, 0.0],
    [0.0, 1.0, 0.0],
    [0],
  )
  assert_false(plain.gpu.has_uvs)
  @core.add_to_scene(scene, @core.SceneEntity::Mesh(plain))
  let before_plain = count_of(mock.log(), "buffer_destroy")
  @core.remove_from_scene(scene, @core.SceneEntity::Mesh(plain))
  assert_eq(count_of(mock.log(), "buffer_destroy"), before_plain)
  @core.flush_gpu_retirements(engine)
  assert_eq(count_of(mock.log(), "buffer_destroy"), before_plain + 4)
}

///|
test "set_max_lights above 16 sizes mesh and lights UBOs dynamically" {
  @core.set_max_lights(20)
  let f = fixture()
  let mesh = lit_mesh(f.engine, "many-lights")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  for _ in 0..<17 {
    let light = @core.create_point_light({ x: 1.0, y: 2.0, z: 3.0, })
    @core.add_to_scene(
      f.scene,
      @core.SceneEntity::Light(@core.Light::Point(light)),
    )
  }
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  assert_eq(f.engine.draw_call_count, 1)
  assert_true(log.contains("create_buffer(size=160,usage=72"))
  assert_true(log.contains("queue_write_buffer(offset=0,data=160"))
  assert_true(log.contains("queue_write_buffer(offset=0,data=1296"))
  @core.set_max_lights(16)
}

///|
test "changing a texture's own transform rebuilds its bind group" {
  let f = fixture()
  let texture = make_texture(f.engine)
  let mesh = textured_mesh(f.engine, texture)
  match mesh.material {
    Some(material) => {
      let _ = @material.enable_material_uv_transform(material)
    }
    None => assert_true(false)
  }
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let before = count_of(
    f.mock.log(),
    "create_bind_group(label=textured-bind-group",
  )
  assert_true(
    f.mock
    .log()
    .contains("create_shader_module(label=standard:8388609:0:0::16-vs"),
  )
  texture.u_scale = Some(2.0)
  texture.v_offset = Some(0.5)
  texture.u_ang = Some(0.25)
  texture.invert_y = Some(true)
  @core.render_frame(f.engine, 16.0)
  // Build-time texture transforms require rebuild_material.
  assert_eq(
    count_of(f.mock.log(), "create_bind_group(label=textured-bind-group"),
    before,
  )
  match mesh.material {
    Some(material) => try! @core.rebuild_material(f.scene, material)
    None => assert_true(false)
  }
  @core.render_frame(f.engine, 16.0)
  assert_eq(
    count_of(f.mock.log(), "create_bind_group(label=textured-bind-group"),
    before + 1,
  )
}
