// Black-box tests for S5 scene environment, IBL PBR variants, image processing
// and background skybox renderers in core.

///|
fn s5_make_env_bundle(
  device : @gpu.Device,
  lod_scale : Double,
  lod_off? : Double,
) -> @texture.EnvironmentTextures {
  let spec_src = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(8, 8, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba16Float,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
      @gpu.TEXTURE_USAGE_COPY_DST |
      @gpu.TEXTURE_USAGE_COPY_SRC,
    ),
  )
  let spec_cube = @texture.prefilter_cube_texture(
    device,
    @texture.cube_texture_from_parts(
      spec_src,
      spec_src.create_view(),
      @texture.get_trilinear_sampler(device),
      8,
      8,
      1,
      @gpu.TextureFormat::Rgba16Float,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_SRC,
    ),
    options=@texture.PrefilterCubeTextureOptions::new(gamma_space=false),
  )
  let brdf = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(256, 256),
      @gpu.TextureFormat::Rgba16Float,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
    ),
  )
  let sh = FixedArray::make(36, 0.0)
  for i in 0..<36 {
    sh[i] = (i % 4).to_double() * 0.5
  }
  let ir = FixedArray::make(27, 0.25)
  match lod_off {
    Some(v) =>
      @texture.assemble_environment_textures(
        device,
        spec_cube.texture,
        brdf,
        ir,
        lod_scale,
        sh,
        lod_generation_offset=v,
      )
    None =>
      @texture.assemble_environment_textures(
        device,
        spec_cube.texture,
        brdf,
        ir,
        lod_scale,
        sh,
      )
  }
}

///|
fn s5_sub_bytes(b : Bytes, start : Int32, len : Int32) -> Bytes {
  b.exact_view(start~, end=start + len).to_owned()
}

///|
test "set_scene_image_processing updates UBO fields and rebuilds only tone-map variants" {
  let f = fixture()
  try! with_camera(f.scene)
  let mesh = @core.create_box(f.engine)
  mesh.set_material(@material.Material::Pbr(@material.create_pbr_material()))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  let standard = @core.create_box(f.engine)
  standard.set_name("std-keep")
  standard.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(standard))
  let ip = f.scene.image_processing
  assert_eq(ip.exposure, 1.0)
  assert_eq(ip.contrast, 1.0)
  assert_false(ip.tone_mapping_enabled)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let base_pipelines = count_of(f.mock.log(), "create_render_pipeline(")
  let base_standard_bgs = count_of(f.mock.log(), "std-keep-bind-group")

  let mut done1 = 0
  @core.set_scene_image_processing(
    f.scene,
    @core.ImageProcessingUpdate::new(exposure=0.5, contrast=1.4),
    on_done=fn() { done1 += 1 },
    on_error=fn(_) { abort("unexpected on_error") },
  )
  assert_eq(done1, 1)
  @core.render_frame(f.engine, 16.0)
  assert_eq(count_of(f.mock.log(), "create_render_pipeline("), base_pipelines)

  let pipelines_at_done : Ref[Int32] = { val: 0, }
  let standard_bgs_at_done : Ref[Int32] = { val: 0, }
  @core.set_scene_image_processing(
    f.scene,
    @core.ImageProcessingUpdate::new(tone_mapping_enabled=true),
    on_done=fn() {
      done1 += 1
      // Capture during the callback: completion must mean the PBR rebuild has
      // already happened, without a helping render_frame.
      pipelines_at_done.val = count_of(f.mock.log(), "create_render_pipeline(")
      standard_bgs_at_done.val = count_of(f.mock.log(), "std-keep-bind-group")
    },
    on_error=fn(_) { abort("unexpected on_error") },
  )
  assert_eq(done1, 2)
  assert_true(pipelines_at_done.val > base_pipelines)
  assert_eq(standard_bgs_at_done.val, base_standard_bgs)
  @core.render_frame(f.engine, 16.0)
  assert_eq(
    count_of(f.mock.log(), "create_render_pipeline("),
    pipelines_at_done.val,
  )
  assert_true(f.scene.image_processing.tone_mapping_enabled)

  @core.set_scene_image_processing(
    f.scene,
    @core.ImageProcessingUpdate::new(),
    on_done=fn() { () },
    on_error=fn(_) { abort("unexpected on_error") },
  )
  assert_eq(f.scene.image_processing.exposure, 0.5)
  assert_eq(f.scene.image_processing.contrast, 1.4)
  @core.dispose_scene(f.scene)
}

///|
test "environment install, UBO slices, rotation/blur and disposables" {
  let f = fixture()
  try! with_camera(f.scene)
  let env = s5_make_env_bundle(f.engine.device, 0.9, lod_off=0.25)
  @core.install_scene_environment(f.scene, env, false)
  assert_true(f.scene.environment is Some(_))
  assert_eq(f.scene.image_processing.exposure, 0.8)
  assert_eq(f.scene.image_processing.contrast, 1.2)
  assert_false(f.scene.image_processing.tone_mapping_enabled)

  @core.set_environment_rotation(f.scene, 0.5)
  @core.set_environment_blur(f.scene, 0.25)
  let mesh = @core.create_box(f.engine)
  mesh.set_material(@material.Material::Pbr(@material.create_pbr_material()))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)

  let payloads = f.mock.buffer_write_payloads()
  let mut found : Bytes? = None
  for p in payloads {
    if p.length() == 368 {
      found = Some(p)
    }
  }
  assert_true(found is Some(_))
  let expected : Array[Double] = []
  expected.push(0.5)
  expected.push(4.0)
  expected.push(0.25)
  expected.push(0.25)
  for i in 0..<36 {
    expected.push((i % 4).to_double() * 0.5)
  }
  expected.push(0.8)
  expected.push(1.2)
  expected.push(0.9)
  expected.push(0.0)
  let b = @buffer.Buffer::Buffer(capacity=expected.length() * 4)
  for v in expected {
    b.write_float_le(@float.Float::from_double(v))
  }
  assert_eq(sub_slice_176(found.unwrap()), b.to_bytes())

  let env2 = s5_make_env_bundle(f.engine.device, 0.8)
  let before_release = f.mock.released_count()
  let before_views = count_of(
    f.mock.log(),
    "resource_release(kind=texture_view",
  )
  @core.install_scene_environment(f.scene, env2, true)
  assert_true(f.mock.released_count() > before_release)
  assert_eq(
    count_of(f.mock.log(), "resource_release(kind=texture_view"),
    before_views + 2,
  )
  assert_true(f.scene.image_processing.tone_mapping_enabled)
  // Reinstalling the exact same bundle is a no-op for ownership: no raw
  // texture or view may be destroyed/released before final scene disposal.
  let before_same_destroy = count_of(f.mock.log(), "texture_destroy")
  let before_same_views = count_of(
    f.mock.log(),
    "resource_release(kind=texture_view",
  )
  @core.install_scene_environment(f.scene, env2, true)
  assert_eq(count_of(f.mock.log(), "texture_destroy"), before_same_destroy)
  assert_eq(
    count_of(f.mock.log(), "resource_release(kind=texture_view"),
    before_same_views,
  )
  @core.render_frame(f.engine, 16.0)

  @core.set_environment_lighting_rotation(f.scene, -0.3)
  @core.set_environment_skybox_rotation(f.scene, 0.2)
  @core.dispose_scene(f.scene)
  @core.dispose_scene(f.scene)
  assert_true(f.scene.environment is None)
}

///|
test "environment scene disposal releases both owned views exactly once" {
  let f = fixture()
  let env = s5_make_env_bundle(f.engine.device, 0.8)
  @core.install_scene_environment(f.scene, env, false)
  let before = count_of(f.mock.log(), "resource_release(kind=texture_view")
  @core.dispose_scene(f.scene)
  assert_eq(
    count_of(f.mock.log(), "resource_release(kind=texture_view"),
    before + 2,
  )
  @core.dispose_scene(f.scene)
  assert_eq(
    count_of(f.mock.log(), "resource_release(kind=texture_view"),
    before + 2,
  )
}

///|
fn sub_slice_176(b : Bytes) -> Bytes {
  s5_sub_bytes(b, 36 * 4, 44 * 4)
}

///|
test "optional device features requested opportunistically per adapter support" {
  let opt_all = @gpu.FEATURE_FLOAT32_FILTERABLE |
    @gpu.FEATURE_TEXTURE_COMPRESSION_ASTC |
    @gpu.FEATURE_TEXTURE_COMPRESSION_BC |
    @gpu.FEATURE_TEXTURE_COMPRESSION_ETC2 |
    @gpu.FEATURE_TEXTURE_COMPRESSION_UNALIGNED |
    @gpu.FEATURE_TIMESTAMP_QUERY |
    @gpu.FEATURE_PRIMITIVE_INDEX
  let extra_nonopt = @gpu.FEATURE_TEXTURE_COMPRESSION_BC_SLICED_3D

  let m1 = @mock.MockBackend::new()
  m1.set_features(@gpu.GpuFeatures::from_bits(opt_all | extra_nonopt))
  ignore(make_engine(m1))
  assert_true(
    m1
    .log()
    .contains(
      "adapter_request_device(label=,features=" +
      opt_all.to_string() +
      ",limits=default)|",
    ),
  )

  let m2 = @mock.MockBackend::new()
  m2.set_features(@gpu.GpuFeatures::from_bits(@gpu.FEATURE_TIMESTAMP_QUERY))
  ignore(make_engine(m2))
  assert_true(
    m2
    .log()
    .contains(
      "adapter_request_device(label=,features=" +
      @gpu.FEATURE_TIMESTAMP_QUERY.to_string() +
      ",limits=default)|",
    ),
  )

  let m3 = @mock.MockBackend::new()
  m3.set_features(@gpu.GpuFeatures::empty())
  ignore(make_engine(m3))
  assert_true(
    m3
    .log()
    .contains("adapter_request_device(label=,features=0,limits=default)|"),
  )
}

///|
test "skybox shader constants and patched fragments match upstream goldens" {
  let f = fixture()
  let seen : Map[String, Bool] = Map([])
  for g in @core.skybox_shader_goldens {
    seen.set(g.id, true)
    match g.id {
      "sky_solid" => {
        assert_eq(@core.bg_solid_vert_wgsl, g.vertex_wgsl)
        assert_eq(@core.bg_solid_frag_wgsl, g.fragment_wgsl)
      }
      "sky_hdr_plain" => {
        assert_eq(@core.bg_hdr_vert_wgsl, g.vertex_wgsl)
        assert_eq(@core.bg_hdr_frag_wgsl, g.fragment_wgsl)
        assert_eq(
          f.scene.compose_skybox_fragment(@core.bg_hdr_frag_wgsl, "hdr"),
          g.fragment_wgsl,
        )
      }
      "sky_hdr_rot_blur" => {
        let fs = fixture()
        @core.set_environment_rotation(fs.scene, 0.0)
        @core.set_environment_blur(fs.scene, 0.0)
        assert_eq(
          fs.scene.compose_skybox_fragment(@core.bg_hdr_frag_wgsl, "hdr"),
          g.fragment_wgsl,
        )
      }
      "sky_hdr_fixed_rot" => {
        let f2 = fixture()
        @core.set_environment_skybox_rotation(f2.scene, 0.5)
        assert_eq(
          f2.scene.compose_skybox_fragment(@core.bg_hdr_frag_wgsl, "hdr"),
          g.fragment_wgsl,
        )
      }
      "sky_std_cubemap" => {
        assert_eq(@core.bg_std_cube_vert_wgsl, g.vertex_wgsl)
        assert_eq(@core.bg_std_cube_frag_wgsl, g.fragment_wgsl)
      }
      other => abort("unexpected sky golden " + other)
    }
  }
  assert_eq(seen.length(), 5)
}

///|
test "background skyboxes and Standard cube reflection render together" {
  let f = fixture()
  try! with_camera(f.scene)
  let env = s5_make_env_bundle(f.engine.device, 0.8)
  @core.install_scene_environment(f.scene, env, false)

  let pbr_props = @material.create_pbr_material()
  let pm = @core.create_box(f.engine)
  pm.set_material(@material.Material::Pbr(pbr_props))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(pm))

  let cube_imgs : Array[@gpu.ExternalImageSource] = []
  for i in 0..<6 {
    let _ = i
    cube_imgs.push(f.mock.external_image_source())
  }
  let cube = try! @texture.create_cube_texture_from_external_sources(
    f.engine.device,
    cube_imgs,
    4,
    4,
  )
  let std_props = @material.create_standard_material()
  std_props.diffuse_texture = Some(pbr_texture(f.engine))
  let _ = @material.enable_material_uv_transform(
    @material.Material::Standard(std_props),
  )
  @material.set_standard_reflection_cube_texture(std_props, cube~)
  std_props.reflection_level = 0.75
  let sm = @core.create_box(f.engine)
  sm.set_material(@material.Material::Standard(std_props))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(sm))

  let unlit_props = @material.create_standard_material()
  unlit_props.disable_lighting = true
  @material.set_standard_reflection_cube_texture(unlit_props, cube~)
  let um = @core.create_box(f.engine)
  um.set_material(@material.Material::Standard(unlit_props))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(um))

  f.scene.add_deferred_builder(fn() {
    f.scene.add_solid_skybox_background(10.0, { x: 0.0, y: 0.0, z: 0.0, }, {
      x: 0.1,
      y: 0.1,
      z: 0.1,
    })
  })
  let hdr_env = f.scene.environment.unwrap()
  f.scene.add_deferred_builder(fn() {
    f.scene.add_hdr_skybox_background(
      hdr_env,
      12.0,
      { x: 0.0, y: 0.0, z: 0.0, },
      { x: 0.1, y: 0.1, z: 0.1, },
    )
  })
  @core.add_cube_skybox_background(f.scene, cube, 50.0)

  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 6)
  let pipelines_after_first = count_of(f.mock.log(), "create_render_pipeline(")
  @core.render_frame(f.engine, 16.0)
  assert_eq(
    count_of(f.mock.log(), "create_render_pipeline("),
    pipelines_after_first,
  )

  let rt = f.scene.default_render_task.unwrap()
  rt.record()
  rt.execute() |> ignore

  @material.set_standard_reflection_cube_texture(std_props)
  try! @core.rebuild_material(f.scene, @material.Material::Standard(std_props))
  @core.render_frame(f.engine, 16.0)

  f.scene.dispose_frame_graph()
  f.scene.dispose_frame_graph()
  @core.dispose_scene(f.scene)
}

///|
test "add_engine_disposable runs at dispose or immediately when already disposed" {
  let f = fixture()
  let ran : Array[String] = []
  @core.add_engine_disposable(f.engine, fn() { ran.push("first") })
  assert_eq(ran.length(), 0)
  @core.dispose_engine(f.engine)
  assert_eq(ran.length(), 1)
  assert_eq(ran[0], "first")
  @core.dispose_engine(f.engine)
  assert_eq(ran.length(), 1)
  @core.add_engine_disposable(f.engine, fn() { ran.push("late") })
  assert_eq(ran.length(), 2)
  assert_eq(ran[1], "late")
}
