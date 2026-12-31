// White-box S7 coverage for shadow helpers, configs, readiness and cleanup.

///|
test "shadow shader helpers produce blur kernels and float formatting" {
  assert_eq(shadow_nearest_best_kernel(0.2), 3)
  assert_eq(shadow_nearest_best_kernel(1.0), 3)
  assert_eq(shadow_nearest_best_kernel(5.0), 5)
  assert_eq(shadow_nearest_best_kernel(8.0), 9)
  let f0 = shadow_wgsl_float(0.0)
  let f1 = shadow_wgsl_float(1.0)
  let f2 = shadow_wgsl_float(0.5)
  assert_true(f0.contains("0"))
  assert_true(f1.contains("1"))
  assert_true(f2.contains("0.5"))
  assert_eq(shadow_pad10("123"), "0000000123")
  assert_true(shadow_wgsl_float(9.99999999999).has_prefix("10."))
  assert_true(shadow_wgsl_float(1.0e-9).contains("e-9"))
  assert_true(shadow_wgsl_float(1.0e12).contains("e+12"))
  assert_true(shadow_wgsl_float(1234567890.5).length() == 10)
  assert_true(shadow_wgsl_float(-2.5).has_prefix("-2.500000000"))
  let blur3 = shadow_blur_fragment_wgsl(0.2)
  assert_true(blur3.contains("const OFFSETS=array<f32,"))
  let blur5 = shadow_blur_fragment_wgsl(5.0)
  assert_true(blur5.contains("OFFSETS"))
  assert_true(shadow_blur_vertex_wgsl.contains("sampleCenter"))
}

///|
test "shadow bounds helpers cover all light kinds, thin boxes and omni/spot matrices" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let mesh = s6_tri_mesh(engine)
  mesh.set_name("caster")
  let d = create_directional_light({ x: 0.3, y: -1.0, z: 0.2, })
  let dl : Light = Light::Directional(d)
  let dd = shadow_light_direction_world(dl)
  assert_true(dd.y < 0.0)
  let sp = create_spot_light(
    { x: 0.0, y: 3.0, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    1.0,
    2.0,
  )
  let sl : Light = Light::Spot(sp)
  let ds = shadow_light_direction_world(sl)
  assert_true(ds.y < 0.0)
  let hl = create_hemispheric_light(direction={ x: 0.0, y: 1.0, z: 0.0, })
  let hl_light : Light = Light::Hemispheric(hl)
  assert_eq(shadow_light_direction_world(hl_light).y, 1.0)
  let pl = create_point_light({ x: 0.0, y: 1.0, z: 0.0, })
  let pl_light : Light = Light::Point(pl)
  let dp = shadow_light_direction_world(pl_light)
  assert_eq(dp.x, 0.0)
  // Ordinary mesh box and thin boxes (zero-linear skipped, nonzero kept).
  assert_eq(shadow_mesh_caster_boxes(mesh).length(), 1)
  let mats = FixedArray::make(32, 0.0)
  let ident = @math.create_identity_mat4()
  for i in 0..<16 {
    mats[i] = ident[i]
  }
  try! set_thin_instances(mesh, mats, 2)
  let boxes2 = shadow_mesh_caster_boxes(mesh)
  assert_eq(boxes2.length(), 1)
  mats[16] = ident[0]
  mats[17] = ident[1]
  mats[18] = ident[2]
  mats[19] = 0.0
  mats[20] = ident[4]
  mats[21] = ident[5]
  mats[22] = ident[6]
  mats[23] = 0.0
  mats[24] = ident[8]
  mats[25] = ident[9]
  mats[26] = ident[10]
  mats[27] = 0.0
  mats[28] = 1.0
  mats[29] = 2.0
  mats[30] = 3.0
  mats[31] = 1.0
  try! set_thin_instances(mesh, mats, 2)
  assert_eq(shadow_mesh_caster_boxes(mesh).length(), 2)
  let zero_mats = FixedArray::make(32, 0.0)
  for i in 0..<16 {
    zero_mats[i] = ident[i]
  }
  try! set_thin_instances(mesh, zero_mats, 2)
  assert_eq(shadow_mesh_caster_boxes(mesh).length(), 1)
  // Count > matrix capacity path uses matrices.length/16.
  try! set_thin_instances(mesh, ident, 2)
  assert_eq(shadow_mesh_caster_boxes(mesh).length(), 1)
  // Empty caster fit fallback.
  let (_, vp_empty) = shadow_compute_directional_matrix(dl, [], 1.0, 100.0)
  assert_true(vp_empty[0] != 0.0)
  // Spot matrix and non-spot fallback.
  let (_, spot_vp) = shadow_compute_spot_matrix(sl, 0.5, 20.0)
  assert_true(spot_vp[0] != 0.0)
  let (_, fallback_vp) = shadow_compute_spot_matrix(dl, 0.5, 20.0)
  assert_true(fallback_vp[0] != 0.0)
  // Omni six-face matrices.
  let (lm, views, projs) = shadow_write_omni_matrices(pl_light, 0.5, 10.0, 1.0)
  assert_eq(lm.length(), 16)
  assert_eq(views.length(), 96)
  assert_eq(projs.length(), 96)
  // Caster version includes thin version.
  try! set_thin_instances(mesh, ident, 1)
  assert_true(shadow_caster_version([mesh]) > 0)
  assert_true(shadow_light_visibility_version(dl) >= 0)
  assert_true(
    shadow_light_matrix_dirty(
      create_pcf_directional_shadow_generator(engine, d),
      shadow_caster_version([mesh]),
    ),
  )
}

///|
test "shadow generator configs, types, readiness and override errors" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let sp = create_spot_light(
    { x: 0.0, y: 3.0, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    1.0,
    2.0,
  )
  let pl = create_point_light({ x: 0.0, y: 1.0, z: 0.0, })
  let pl_light : Light = Light::Point(pl)
  assert_eq(shadow_texture_dimension(Esm), @gpu.TextureFormat::Rgba16Float)
  assert_eq(shadow_texture_dimension(Pcf), @gpu.TextureFormat::Depth32Float)
  assert_eq(PcfFilteringQuality::Low.kernel_size(), 1)
  assert_eq(PcfFilteringQuality::Medium.kernel_size(), 3)
  assert_eq(PcfFilteringQuality::High.kernel_size(), 5)
  // Explicit and default configs for every factory.
  let esm_ex = create_esm_directional_shadow_generator(
    engine,
    d,
    cfg=EsmDirectionalShadowGeneratorConfig::new(
      map_size=128,
      depth_scale=20.0,
      blur_kernel=3.0,
      blur_scale=4.0,
      darkness=0.2,
      frustum_edge_falloff=0.3,
      ortho_min_z=0.5,
      ortho_max_z=50.0,
      force_refresh_every_frame=true,
    ),
  )
  assert_eq(shadow_generator_shadow_type(esm_ex), "esm")
  let esm_def = create_esm_directional_shadow_generator(engine, d)
  assert_eq(shadow_generator_shadow_type(esm_def), "esm")
  let esm_small_blur = create_esm_directional_shadow_generator(
    engine,
    d,
    cfg=EsmDirectionalShadowGeneratorConfig::new(map_size=16, blur_scale=64.0),
  )
  assert_eq(shadow_generator_shadow_type(esm_small_blur), "esm")
  let pcf_ex = create_pcf_directional_shadow_generator(
    engine,
    d,
    cfg=PcfDirectionalShadowGeneratorConfig::new(
      map_size=128,
      bias=0.001,
      darkness=0.1,
      ortho_min_z=0.5,
      ortho_max_z=50.0,
      force_refresh_every_frame=true,
    ),
  )
  assert_eq(shadow_generator_shadow_type(pcf_ex), "pcf")
  let pcf_def = create_pcf_directional_shadow_generator(engine, d)
  let spot_ex = create_pcf_spotlight_shadow_generator(
    engine,
    sp,
    cfg=PcfSpotlightShadowGeneratorConfig::new(
      map_size=128,
      bias=0.001,
      darkness=0.1,
      near=0.5,
      far=30.0,
      force_refresh_every_frame=true,
    ),
  )
  let spot_def = create_pcf_spotlight_shadow_generator(engine, sp)
  // Infinite range spot falls back to far=10000; finite uses light.range.
  sp.set_range(42.0)
  let spot_finite = create_pcf_spotlight_shadow_generator(engine, sp)
  assert_eq(spot_finite.far, 42.0)
  sp.set_range(1.7976931348623157e308)
  let spot_inf = create_pcf_spotlight_shadow_generator(engine, sp)
  assert_eq(spot_inf.far, 10000.0)
  let omni_ex = create_pcf_point_light_shadow_generator(
    engine,
    pl,
    cfg=PcfPointLightShadowGeneratorConfig::new(
      map_size=128,
      bias=0.001,
      darkness=0.1,
      filtering_quality=PcfFilteringQuality::Low,
      near=0.2,
      far=25.0,
      force_refresh_every_frame=true,
    ),
  )
  assert_eq(shadow_generator_shadow_type(omni_ex), "omni")
  let omni_med = create_pcf_point_light_shadow_generator(
    engine,
    pl,
    cfg=PcfPointLightShadowGeneratorConfig::new(
      filtering_quality=PcfFilteringQuality::Medium,
    ),
  )
  let omni_high = create_pcf_point_light_shadow_generator(engine, pl)
  pl.set_range(77.0)
  let omni_finite = create_pcf_point_light_shadow_generator(engine, pl)
  assert_eq(omni_finite.far, 77.0)
  pl.set_range(1.7976931348623157e308)
  let omni_inf = create_pcf_point_light_shadow_generator(engine, pl)
  assert_eq(omni_inf.far, 10000.0)
  let _ = omni_med
  let _ = omni_high

  // Enabled toggle writes darkness both ways.
  set_shadow_generator_enabled(pcf_ex, false)
  assert_eq(pcf_ex.shadows_info[0], 1.0)
  set_shadow_generator_enabled(pcf_ex, true)
  assert_eq(pcf_ex.shadows_info[0], 0.1)

  // Readiness: immediate done, failed error, pending waiter then settled.
  let ready_done = Ref::{ val: false, }
  when_shadow_generator_ready(pcf_def, on_done=fn() { ready_done.val = true }, on_error=fn(
    _,
  ) {
    ()
  })
  assert_true(ready_done.val)
  assert_true(is_shadow_generator_ready(pcf_def))
  pcf_def.ready = false
  pcf_def.failed = true
  pcf_def.last_error = Some(
    MoonbabyError::gpu(
      @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, "shadow fail"),
    ),
  )
  let ready_err = Ref::{ val: false, }
  when_shadow_generator_ready(pcf_def, on_done=fn() { () }, on_error=fn(e) {
    ready_err.val = decode_error(e).contains("shadow fail")
  })
  assert_true(ready_err.val)
  // Pending waiter: settled with last_error None (done) and with error.
  pcf_def.failed = false
  pcf_def.ready = false
  pcf_def.last_error = None
  let pending_done = Ref::{ val: false, }
  when_shadow_generator_ready(
    pcf_def,
    on_done=fn() { pending_done.val = true },
    on_error=fn(_) { () },
  )
  set_shadow_task_caster_meshes(pcf_def, [])
  assert_true(pending_done.val)
  pcf_def.ready = false
  pcf_def.failed = false
  pcf_def.last_error = Some(
    MoonbabyError::gpu(
      @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, "pending fail"),
    ),
  )
  let pending_err = Ref::{ val: false, }
  when_shadow_generator_ready(pcf_def, on_done=fn() { () }, on_error=fn(e) {
    pending_err.val = decode_error(e).contains("pending fail")
  })
  settle_ready_waiters(pcf_def)
  assert_true(pending_err.val)

  // Override assignment, cycle error and soft transparent wrappers.
  let std_mat = @material.Material::Standard(
    @material.create_standard_material(),
  )
  let pbr_mat = @material.Material::Pbr(@material.create_pbr_material())
  set_shadow_caster_material(std_mat, Some(pbr_mat))
  assert_true(
    s6_raises(() => set_shadow_caster_material(pbr_mat, Some(std_mat)), "cycle"),
  )
  set_shadow_caster_material(std_mat, None)
  let pbr_props = @material.create_pbr_material()
  set_pbr_soft_transparent_shadow(pbr_props)
  assert_true(pbr_props._soft_transparent_shadow)
  let std_props = @material.create_standard_material()
  set_standard_soft_transparent_shadow(std_props)
  assert_true(std_props._soft_transparent_shadow)

  // Dispose resources: ESM Some then None branches, PCF and Omni releases,
  // and guarded early-return path.
  esm_ex.dispose_resources()
  esm_ex.dispose_resources()
  esm_ex.resources_disposed = true
  esm_ex.dispose_resources()
  pcf_ex.dispose_resources()
  omni_ex.dispose_resources()
  // PCF generator with a point light exercises the Pcf light-match false branch.
  let weird = make_pcf_generator(
    engine, pl_light, 64, 0.0, 0.0, 1.0, 10.0, false,
  )
  weird.dispose_resources()
  flush_gpu_retirements(engine)
  let _ = spot_ex
  let _ = spot_def
  let _ = spot_finite
  let _ = spot_inf
  let _ = pcf_def
}

///|
test "shadow task methods, dedup, dirty marking and disposal" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  d.position().set(0.0, 10.0, 0.0)
  let sg = create_pcf_directional_shadow_generator(engine, d)
  d.set_shadow_generator(Some(sg))
  // Generator reachable only via light (not in scene.shadow_generators).
  add_to_scene(scene, SceneEntity::Light(Light::Directional(d)))
  assert_eq(scene_shadow_generators(scene).length(), 1)
  // Also add Shadow entity with same generator -> dedupe in scene list.
  add_to_scene(scene, SceneEntity::Shadow(sg))
  assert_eq(scene_shadow_generators(scene).length(), 1)
  ensure_shadow_task(scene)
  ensure_shadow_task(scene)
  assert_eq(scene.frame_graph.tasks.length(), 2)
  let shadow_task = scene.frame_graph.tasks[0]
  assert_eq(shadow_task.name(), "shadow")
  assert_true(shadow_task.task_id() != 0)
  assert_true(physical_equal(shadow_task.engine(), engine))
  assert_true(shadow_task.scene() is Some(_))
  shadow_task.record()
  assert_true(shadow_task.execute() is Some(_))
  shadow_task.dispose()
  // mark_shadow_casters_dirty via rebuild_material: Some material, override, None.
  let cast = s6_tri_mesh(engine)
  let mat = @material.Material::Standard(@material.create_standard_material())
  cast.set_material(mat)
  let cast_no_mat = s6_tri_mesh(engine)
  set_shadow_task_caster_meshes(sg, [cast, cast_no_mat])
  sg.needs_render = false
  mark_shadow_casters_dirty(scene, mat)
  assert_true(sg.needs_render)
  sg.needs_render = false
  let over_mat = @material.Material::Pbr(@material.create_pbr_material())
  set_shadow_caster_material(mat, Some(over_mat))
  mark_shadow_casters_dirty(scene, over_mat)
  assert_true(sg.needs_render)
  sg.needs_render = false
  mark_shadow_casters_dirty(
    scene,
    @material.Material::Standard(@material.create_standard_material()),
  )
  assert_false(sg.needs_render)
  let _ = cast_no_mat
  // Dispose through ShadowTask state and duplicate dispose early return.
  sg.task_state = None
  dispose_shadow_generator(sg)
  dispose_shadow_generator(sg)
  // Register, render, and dispose scene so task state exists and task.dispose runs.
  let scene2 = s7_scene(engine)
  let d2 = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  d2.position().set(0.0, 10.0, 0.0)
  let sg2 = create_pcf_directional_shadow_generator(engine, d2)
  d2.set_shadow_generator(Some(sg2))
  add_to_scene(scene2, SceneEntity::Light(Light::Directional(d2)))
  add_to_scene(scene2, SceneEntity::Shadow(sg2))
  let caster = s6_tri_mesh(engine)
  caster.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  add_to_scene(scene2, SceneEntity::Mesh(caster))
  set_shadow_task_caster_meshes(sg2, [caster])
  s7_camera(scene2)
  register_scene_with_shadow_support(scene2, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  assert_true(sg2.task_state is Some(_))
  sg2.dispose_resources()
  dispose_scene(scene2)
  assert_true(sg2.resources_disposed)
  let _ = scene
}

///|
test "shadow dirty tracking includes light world and terminal material UBO versions" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let light = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let scene_light : Light = Light::Directional(light)
  let sg = create_pcf_directional_shadow_generator(engine, light)
  let material = @material.Material::Standard(
    @material.create_standard_material(),
  )
  let caster = s6_tri_mesh(engine)
  caster.set_material(material)
  set_shadow_task_caster_meshes(sg, [caster])
  let version = shadow_caster_version(sg.casters)
  sg.last_caster_version = version
  sg.last_light_version = scene_light.light_version()
  sg.last_visibility_version = shadow_light_visibility_version(scene_light)
  sg.needs_render = false
  assert_false(shadow_light_matrix_dirty(sg, version))
  light.position().set(0.0, 10.0, 0.0)
  assert_true(shadow_light_matrix_dirty(sg, version))
  sg.last_light_version = scene_light.light_version()
  assert_false(shadow_light_matrix_dirty(sg, version))
  @material.mark_material_ubo_dirty(material)
  let next_version = shadow_caster_version(sg.casters)
  assert_true(next_version > version)
  assert_true(shadow_light_matrix_dirty(sg, next_version))
  dispose_shadow_generator(sg)
  drain_gpu_retirements(engine)
  assert_eq(mock.log().split("resource_release(kind=sampler,").count() - 1, 1)
}

///|
test "ESM fractional blur delta and unique resource ownership" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let light = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let sg = create_esm_directional_shadow_generator(
    engine,
    light,
    cfg=EsmDirectionalShadowGeneratorConfig::new(map_size=64, blur_scale=3.0),
  )
  let payloads = mock.buffer_write_payloads()
  assert_eq(payloads.length(), 4)
  let expected_h = @buffer.Buffer::Buffer(capacity=16)
  for value in [3.0 / 64.0, 0.0, 0.0, 0.0] {
    expected_h.write_float_le(@float.Float::from_double(value))
  }
  assert_true(payloads.contains(expected_h.to_bytes()))
  dispose_shadow_generator(sg)
  drain_gpu_retirements(engine)
  assert_eq(mock.log().split("texture_destroy").count() - 1, 4)
  assert_eq(mock.log().split("resource_release(kind=sampler,").count() - 1, 0)
}
