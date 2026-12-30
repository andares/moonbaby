// White-box tests for scene sizing goldens, skybox UBO byte goldens and
// patcher edge branches.

///|
fn s5bg_near(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
fn s5bg_fixed_matrix(values : Array[Double]) -> @math.Mat4 {
  FixedArray::from_array(values)
}

///|
fn s5bg_set_fake_mesh_world(
  m : Mesh,
  bmin : (Double, Double, Double),
  bmax : (Double, Double, Double),
  world : @math.Mat4,
) -> Unit {
  m.bound_min = Some(bmin)
  m.bound_max = Some(bmax)
  for i in 0..<16 {
    m.state.world_matrix[i] = world[i]
  }
  m.state.dirty.dirty = false
  m.state.cached = true
  m.state.parent_version = 0
}

///|
test "compute_scene_environment_size matches all upstream goldens" {
  let mock = @mock.MockBackend::new()
  let engine_ref : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(_) { abort("engine failed") },
  )
  let e = engine_ref.val.unwrap()
  let seen : Map[String, Bool] = Map([])
  for g in scene_size_goldens {
    seen.set(g.id, true)
    let scene = create_scene_context(e.surfaces[0], options=SceneContextOptions::{
      default_render_task: Some(false),
    })
    if g.has_bounds {
      let m = create_box(e)
      let (bmin, bmax, wm) : (
        (Double, Double, Double),
        (Double, Double, Double),
        @math.Mat4,
      ) = match g.id {
        "size_unit_box" =>
          ((-1.0, -1.0, -1.0), (1.0, 1.0, 1.0), @math.create_identity_mat4())
        "size_explicit_sky" =>
          ((-1.0, -1.0, -1.0), (1.0, 1.0, 1.0), @math.create_identity_mat4())
        "size_large_diag" =>
          (
            (-20.0, -5.0, -10.0),
            (20.0, 5.0, 10.0),
            s5bg_fixed_matrix([
              1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 2.0, 3.0,
              0.5, 1.0,
            ]),
          )
        "size_upper_limit" =>
          ((-2.0, -2.0, -2.0), (2.0, 2.0, 2.0), @math.create_identity_mat4())
        "size_rotated_scaled" =>
          (
            (-1.0, -2.0, -3.0),
            (1.0, 2.0, 3.0),
            s5bg_fixed_matrix([
              0.0, 0.0, 2.0, 0.0, -2.0, 0.0, 0.0, 0.0, 0.0, 1.5, 0.0, 0.0, 3.0, 4.0,
              5.0, 1.0,
            ]),
          )
        _ => ((-1.0, -1.0, -1.0), (1.0, 1.0, 1.0), @math.create_identity_mat4())
      }
      s5bg_set_fake_mesh_world(m, bmin, bmax, wm)
      scene.meshes.push(m)
    }
    if g.has_upper_limit {
      let cam = create_arc_rotate_camera(0.0, 1.0, 4.0, {
        x: 0.0,
        y: 0.0,
        z: 0.0,
      })
      cam.upper_radius_limit = Some(g.upper_limit)
      scene.camera = Some(cam)
    }
    let user_size = if g.has_user_size {
      Some(g.user_skybox_size)
    } else {
      None
    }
    let (gs, ss, root) = match user_size {
      Some(u) => compute_scene_environment_size(scene, user_skybox_size=u)
      None => compute_scene_environment_size(scene)
    }
    assert_true(s5bg_near(gs, g.ground_size, 1.0e-9), msg=g.id + " ground")
    assert_true(s5bg_near(ss, g.skybox_size, 1.0e-9), msg=g.id + " sky")
    assert_true(s5bg_near(root.x, g.root[0], 1.0e-9), msg=g.id + " rx")
    assert_true(s5bg_near(root.y, g.root[1], 1.0e-9), msg=g.id + " ry")
    assert_true(s5bg_near(root.z, g.root[2], 1.0e-9), msg=g.id + " rz")
    dispose_scene(scene)
  }
  assert_eq(seen.length(), scene_size_goldens.length())
}

///|
test "skybox UBO bytes match upstream golden writeBuffer bytes" {
  let mock = @mock.MockBackend::new()
  let engine_ref : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(_) { abort("engine failed") },
  )
  let e = engine_ref.val.unwrap()
  let scene = create_scene_context(e.surfaces[0], options=SceneContextOptions::{
    default_render_task: Some(false),
  })
  scene.clear_color = @gpu.Color::new(0.125, 0.25, 0.375, a=1.0)
  scene.add_solid_skybox_background(10.0, { x: 1.0, y: 2.0, z: 3.0, }, {
    x: 0.05,
    y: 0.06,
    z: 0.07,
  })
  assert_eq(
    f32_bytes(scene.backgrounds[0].ubo_floats),
    golden_solid_sky_ubo_bytes,
  )
  let env = @texture.assemble_environment_textures(
    e.device,
    e.device.create_texture(
      @gpu.TextureDescriptor::new(
        @gpu.Extent3D::new(4, 4, depth_or_array_layers=6),
        @gpu.TextureFormat::Rgba16Float,
        @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
      ),
    ),
    e.device.create_texture(
      @gpu.TextureDescriptor::new(
        @gpu.Extent3D::new(4, 4),
        @gpu.TextureFormat::Rgba16Float,
        @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
      ),
    ),
    FixedArray::make(27, 0.0),
    0.8,
    FixedArray::make(36, 0.0),
  )
  scene.image_processing.exposure = 0.8
  scene.image_processing.contrast = 1.2
  scene.add_hdr_skybox_background(env, 12.0, { x: 0.5, y: 1.5, z: -2.5, }, {
    x: 0.086,
    y: 0.086,
    z: 0.212,
  })
  assert_eq(
    f32_bytes(scene.backgrounds[1].ubo_floats),
    golden_hdr_sky_ubo_bytes,
  )
}

///|
test "environment blur UBO branch and skybox dds lod tail / patcher fallbacks" {
  let mock = @mock.MockBackend::new()
  let engine_ref : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(_) { abort("engine failed") },
  )
  let e = engine_ref.val.unwrap()
  let scene = create_scene_context(e.surfaces[0], options=SceneContextOptions::{
    default_render_task: Some(false),
  })
  let cam = create_arc_rotate_camera(0.0, 1.0, 4.0, { x: 0.0, y: 0.0, z: 0.0, })
  scene.camera = Some(cam)
  set_environment_blur(scene, 0.4)
  set_environment_rotation(scene, 0.25)
  // kind == "dds" uses 0.8 lod tail branch in blur rewrite.
  let dds_frag = scene.compose_skybox_fragment(
    @shader.scene_ubo_wgsl + bg_hdr_frag_wgsl,
    "dds",
  )
  assert_true(dds_frag.contains("*0.8,0.0"))

  // Fallback branches in rewrite helpers return original string.
  assert_eq(
    rewrite_skybox_rotation("no rotation here", "x"),
    "no rotation here",
  )
  assert_eq(rewrite_skybox_blur("no sample", "x"), "no sample")
  assert_eq(
    rewrite_skybox_blur("textureSampleLevel(a,b,c,1.5).rgb", "x"),
    "textureSampleLevel(a,b,c,1.5).rgb",
  )
  // Scanner branch exploration for every partial pattern:
  let samples = [
    "var ", "var 1bad=normalize(a.positionUVW);", "var x ", "var x =", "var x = norm",
    "var x = normalize", "var x = normalize(", "var x = normalize(a", "var x = normalize(a.positionUV);",
    "var x = normalize(a.positionUVW)",
  ]
  for s in samples {
    assert_eq(rewrite_skybox_rotation(s, "a"), s)
  }

  // Exact runtime style `var e=normalize(d.positionUVW);`:
  let runtime_style = "var e=normalize(d.positionUVW);"
  let patched_rt = rewrite_skybox_rotation(runtime_style, "scene.envRotationY")
  assert_true(patched_rt.contains("let _erc=cos(scene.envRotationY);"))
  assert_true(patched_rt.contains("e=vec3f(e.x*_erc"))
  assert_true(
    rewrite_skybox_rotation("var dir = normalize(input.positionUVW);", "t").contains(
      "_erc",
    ),
  )
  let ok_re = rewrite_skybox_rotation("var x=normalize(a.positionUVW);", "a")
  assert_true(ok_re.contains("_erc"))
}

///|
test "write_scene_ubo leaves SH zeros when env contributor not enabled" {
  let mock = @mock.MockBackend::new()
  let engine_ref : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(_) { abort("engine failed") },
  )
  let e = engine_ref.val.unwrap()
  let scene = create_scene_context(e.surfaces[0])
  let cam = create_arc_rotate_camera(0.0, 1.0, 4.0, { x: 0.0, y: 0.0, z: 0.0, })
  scene.camera = Some(cam)
  let env = @texture.assemble_environment_textures(
    e.device,
    e.device.create_texture(
      @gpu.TextureDescriptor::new(
        @gpu.Extent3D::new(4, 4, depth_or_array_layers=6),
        @gpu.TextureFormat::Rgba16Float,
        @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
      ),
    ),
    e.device.create_texture(
      @gpu.TextureDescriptor::new(
        @gpu.Extent3D::new(4, 4),
        @gpu.TextureFormat::Rgba16Float,
        @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
      ),
    ),
    FixedArray::make(27, 1.0),
    0.8,
    FixedArray::make(36, 3.0),
  )
  scene.environment = Some(env)
  let _ = write_scene_ubo(
    e.device.queue(),
    e.device.create_buffer(@gpu.BufferDescriptor::new(368L, 0x40 | 0x08)),
    @math.create_identity_mat4(),
    @math.create_identity_mat4(),
    { x: 0.0, y: 0.0, z: 0.0, },
    8,
    4,
    scene,
  )
  // Also rotation enabled without env (SH None branch with env_ubo_enabled=true).
  set_environment_rotation(scene, 0.2)
  scene.environment = None
  let _ = write_scene_ubo(
    e.device.queue(),
    e.device.create_buffer(@gpu.BufferDescriptor::new(368L, 0x40 | 0x08)),
    @math.create_identity_mat4(),
    @math.create_identity_mat4(),
    { x: 0.0, y: 0.0, z: 0.0, },
    8,
    4,
    scene,
  )
  let payloads = mock.buffer_write_payloads()
  assert_true(payloads.length() >= 2)
  // 36..39 floats: rotation=0 (contributor off in first write).
  assert_eq(
    payloads[0].exact_view(start=144, end=160).to_owned(),
    b"\x00\x00\x00\x00\x00\x00\x80\x40\x00\x00\x00\x00\x00\x00\x00\x00",
  )
}

///|
test "patcher whitespace, numeric and truncation edge branches" {
  let rot = rewrite_skybox_rotation(
    "var   dir = normalize(input.positionUVW);", "t",
  )
  assert_true(rot.contains("let _erc=cos(t);"))
  assert_true(rot.contains("dir=vec3f(dir.x*_erc"))
  assert_eq(rewrite_skybox_rotation("var x = norm", "t"), "var x = norm")
  assert_eq(rewrite_skybox_rotation("var x", "t"), "var x")

  let spaces = rewrite_skybox_blur(
    "textureSampleLevel( b , c , dir , 0.0 ).rgb", "L",
  )
  assert_true(spaces.contains("textureSampleLevel(b,c,dir,0.0+("))
  assert_true(spaces.contains("0.0+("))
  assert_true(spaces.contains(".rgb"))
  let one_dot = rewrite_skybox_blur("textureSampleLevel(a,b,c,0. ).rgb", "L")
  assert_true(one_dot.contains("0.0+("))
  let zero_only = rewrite_skybox_blur("textureSampleLevel(a,b,c,0 ).rgb", "L")
  assert_true(zero_only.contains("0.0+("))
  assert_eq(
    rewrite_skybox_blur("textureSampleLevel(a,b,c,0", "L"),
    "textureSampleLevel(a,b,c,0",
  )
  assert_eq(
    rewrite_skybox_blur("textureSampleLevel(a,b,c,0.x).rgb", "L"),
    "textureSampleLevel(a,b,c,0.x).rgb",
  )
  assert_eq(
    rewrite_skybox_blur("textureSampleLevel(a,b,c,2.0).rgb", "L"),
    "textureSampleLevel(a,b,c,2.0).rgb",
  )
}

///|
test "scene size with partial bounds, zero upper limit and unbounded camera" {
  let mock = @mock.MockBackend::new()
  let engine_ref : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(_) { abort("engine failed") },
  )
  let e = engine_ref.val.unwrap()
  let scene = create_scene_context(e.surfaces[0])
  let m1 = create_box(e)
  m1.bound_min = None
  m1.bound_max = Some((9.0, 9.0, 9.0))
  let m2 = create_box(e)
  m2.bound_min = Some((-2.0, -2.0, -2.0))
  m2.bound_max = None
  let m3 = create_box(e)
  s5bg_set_fake_mesh_world(
    m3,
    (-1.0, -1.0, -1.0),
    (1.0, 1.0, 1.0),
    @math.create_identity_mat4(),
  )
  scene.meshes.push(m1)
  scene.meshes.push(m2)
  scene.meshes.push(m3)
  let cam = create_arc_rotate_camera(0.0, 1.0, 4.0, { x: 0.0, y: 0.0, z: 0.0, })
  scene.camera = Some(cam)
  let (_, s0, _) = compute_scene_environment_size(scene)
  assert_eq(s0, 30.0)
  cam.upper_radius_limit = Some(0.0)
  let (g0, s_zero, _) = compute_scene_environment_size(scene)
  assert_eq(s_zero, 30.0)
  assert_eq(g0, 16.5)
}

///|
test "background removal, frame graph release and std cube None binding branch" {
  let mock = @mock.MockBackend::new()
  let engine_ref : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(_) { abort("engine failed") },
  )
  let e = engine_ref.val.unwrap()
  let scene = create_scene_context(e.surfaces[0])
  let cam = create_arc_rotate_camera(0.0, 1.0, 4.0, { x: 0.0, y: 0.0, z: 0.0, })
  scene.camera = Some(cam)
  let cube = e.device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(4, 4, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST,
    ),
  )
  let cube_tex = @texture.cube_texture_from_parts(
    cube,
    cube.create_view(),
    @texture.get_trilinear_sampler(e.device),
    4,
    4,
    1,
    @gpu.TextureFormat::Rgba8Unorm,
    @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
  )
  add_cube_skybox_background(scene, cube_tex, 10.0)
  scene.add_solid_skybox_background(10.0, { x: 0.0, y: 0.0, z: 0.0, }, {
    x: 0.2,
    y: 0.2,
    z: 0.2,
  })

  let props = @material.create_standard_material()
  @material.set_standard_reflection_cube_texture(props, cube=cube_tex)
  let m = create_box(e)
  m.set_material(@material.Material::Standard(props))
  add_to_scene(scene, SceneEntity::Mesh(m))

  let rt = scene.default_render_task.unwrap()
  rt.record()
  rt.execute() |> ignore
  assert_eq(rt.bg_draws.length(), 2)

  // Remove one background -> stale BackgroundDraw released.
  ignore(scene.backgrounds.remove(0))
  rt.record()
  rt.execute() |> ignore
  assert_eq(rt.bg_draws.length(), 1)

  // Standard cube None branch in create_draw while feature bit still set:
  let gpu = rt.gpu.unwrap()
  let r = scene.renderables[0]
  assert_true((r.features & @material.STD_HAS_CUBE_REFLECTION) != 0)
  @material.set_standard_reflection_cube_texture(props)
  let extra = rt.create_draw(gpu, r)
  release_draw_resources(extra)

  scene.dispose_frame_graph()
  scene.dispose_frame_graph()
  dispose_scene(scene)
}
