// White-box S7 shadow render integration: ESM/PCF/omni passes, caster
// material variants (Standard/PBR, textures, override, soft transparent),
// thin instances and topology branches.

///|
fn s7_tex(engine : EngineContext) -> @texture.Texture2D {
  try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(b"\xff\xff\xff\xff"),
    1,
    1,
  )
}

///|
fn s7_cube(engine : EngineContext) -> @texture.CubeTexture {
  let tex = engine.device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(2, 2, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
      label="s7-cube",
    ),
  )
  let view = tex.create_view(descriptor=@gpu.TextureViewDescriptor::{
    label: "s7-cube-view",
    format: None,
    dimension: Some(@gpu.TextureViewDimension::Cube),
    aspect: @gpu.TextureAspect::All,
    base_mip_level: 0,
    mip_level_count: None,
    base_array_layer: 0,
    array_layer_count: None,
    usage: None,
    swizzle: None,
  })
  let sampler = @texture.get_trilinear_sampler(engine.device)
  @texture.cube_texture_from_parts(
    tex,
    view,
    sampler,
    2,
    2,
    1,
    @gpu.TextureFormat::Rgba8Unorm,
    @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
  )
}

///|
fn s7_std_mesh(
  engine : EngineContext,
  name : String,
  props : @material.StandardMaterialProps,
) -> Mesh {
  let m = create_box(engine)
  m.set_name(name)
  m.set_material(@material.Material::Standard(props))
  m
}

///|
fn s7_pbr_mesh(
  engine : EngineContext,
  name : String,
  props : @material.PbrMaterialProps,
) -> Mesh {
  let m = create_box(engine)
  m.set_name(name)
  m.set_material(@material.Material::Pbr(props))
  m
}

///|
fn s7_attr_mesh(
  engine : EngineContext,
  name : String,
  mat : @material.Material,
  topology : Int32,
  index_u32 : Bool,
  mirrored : Bool,
  has_attrs : Bool,
) -> Mesh {
  let spec = MeshGeometrySpec::{
    positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: if has_attrs {
      Some([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 2.0])
    } else {
      None
    },
    uvs: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    uvs2: if has_attrs {
      Some([0.0, 0.0, 1.0, 0.0, 0.0, 1.0])
    } else {
      None
    },
    colors: if has_attrs {
      Some([1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
    } else {
      None
    },
    indices: [0, 1, 2],
    index_format: if index_u32 {
      @gpu.IndexFormat::Uint32
    } else {
      @gpu.IndexFormat::Uint16
    },
    interleave_position: None,
    interleave_normal: None,
    interleave_uv: None,
  }
  let geom = create_mesh_geometry(engine, name, spec)
  let mesh = create_mesh_with_geometry(name, geom, topology~, mirrored~)
  mesh.set_material(mat)
  mesh
}

///|
test "render_shadow_generator guards: disabled, empty casters and no encoder" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let sg = create_pcf_directional_shadow_generator(engine, d)
  assert_eq(render_shadow_generator(engine, sg), 0)
  let mesh = s6_tri_mesh(engine)
  set_shadow_task_caster_meshes(sg, [mesh])
  set_shadow_generator_enabled(sg, false)
  assert_eq(render_shadow_generator(engine, sg), 0)
  set_shadow_generator_enabled(sg, true)
  assert_eq(render_shadow_generator(engine, sg), 0)
  dispose_shadow_generator(sg)
}

///|
test "ESM shadow renders rich Standard/PBR casters, soft, override, thin and topology variants" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  let d = create_directional_light({ x: 0.45, y: -1.0, z: 0.35, })
  d.position().set(-4.5, 10.0, -3.5)
  let sg = create_esm_directional_shadow_generator(
    engine,
    d,
    cfg=EsmDirectionalShadowGeneratorConfig::new(map_size=64, blur_kernel=5.0),
  )
  d.set_shadow_generator(Some(sg))
  add_to_scene(scene, SceneEntity::Light(Light::Directional(d)))
  add_to_scene(scene, SceneEntity::Shadow(sg))
  let casters : Array[Mesh] = []

  // Standard: diffuse texture + uv transform + cube reflection + soft.
  let std_props = @material.create_standard_material()
  std_props.diffuse_texture = Some(s7_tex(engine))
  let _ = @material.enable_material_uv_transform(
    @material.Material::Standard(std_props),
  )
  @material.set_standard_reflection_cube_texture(
    std_props,
    cube=s7_cube(engine),
  )
  @material.set_standard_soft_transparent_shadow(std_props)
  let std_rich = s7_std_mesh(engine, "std-rich", std_props)
  casters.push(std_rich)

  // PBR: all texture slots, double sided, uv transform, occlusion split, soft.
  let pbr_props = @material.create_pbr_material()
  pbr_props.base_color_texture = Some(s7_tex(engine))
  pbr_props.orm_texture = Some(s7_tex(engine))
  pbr_props.normal_texture = Some(s7_tex(engine))
  pbr_props.emissive_texture = Some(s7_tex(engine))
  pbr_props.occlusion_texture = Some(s7_tex(engine))
  pbr_props.occlusion_strength = 0.7
  pbr_props.occlusion_tex_coord = 0
  pbr_props.double_sided = true
  @material.set_pbr_emissive(pbr_props, { r: 0.2, g: 0.3, b: 0.4, })
  let _ = @material.enable_material_uv_transform(
    @material.Material::Pbr(pbr_props),
  )
  @material.set_pbr_soft_transparent_shadow(pbr_props)
  let pbr_mesh = s7_attr_mesh(
    engine,
    "pbr-rich",
    @material.Material::Pbr(pbr_props),
    0,
    false,
    false,
    true,
  )
  casters.push(pbr_mesh)

  // PBR occlusion UV2 path with missing occlusion texture (fallback binding).
  let pbr2 = @material.create_pbr_material()
  pbr2.occlusion_strength = 1.0
  pbr2._uv2_mask = Some(32)
  casters.push(
    s7_attr_mesh(
      engine,
      "pbr-uv2",
      @material.Material::Pbr(pbr2),
      0,
      false,
      false,
      true,
    ),
  )

  // Standard cube cleared after feature caching -> None binding branch.
  let cube_none_props = @material.create_standard_material()
  @material.set_standard_reflection_cube_texture(
    cube_none_props,
    cube=s7_cube(engine),
  )
  let _ = @material.standard_material_features(cube_none_props)
  let cube_none_mesh = s7_std_mesh(engine, "cube-none", cube_none_props)
  @material.set_standard_reflection_cube_texture(cube_none_props)
  casters.push(cube_none_mesh)
  // Standard diffuse feature cached then texture cleared -> None binding branch.
  let diffuse_none = @material.create_standard_material()
  diffuse_none.diffuse_texture = Some(s7_tex(engine))
  let _ = @material.standard_material_features(diffuse_none)
  diffuse_none.diffuse_texture = None
  casters.push(s7_std_mesh(engine, "diffuse-none", diffuse_none))

  // Override: Standard visible -> PBR caster terminal (with material swap later).
  let vis = @material.Material::Standard(@material.create_standard_material())
  let over = @material.Material::Pbr(@material.create_pbr_material())
  set_shadow_caster_material(vis, Some(over))
  let override_mesh = s7_std_mesh(
    engine,
    "override",
    @material.create_standard_material(),
  )
  override_mesh.set_material(vis)
  casters.push(override_mesh)

  // Casters with no material (skipped before draw creation); one later gets a
  // material cleared after draw creation to hit terminal fallback.
  let no_mat = s6_tri_mesh(engine)
  casters.push(no_mat)
  let clear_later = s7_std_mesh(
    engine,
    "clear-later",
    @material.create_standard_material(),
  )
  casters.push(clear_later)

  // Thin-instance caster with color; first draw non-indirect, then indirect.
  let thin_mesh = s7_std_mesh(
    engine,
    "thin",
    @material.create_standard_material(),
  )
  let mats = FixedArray::make(32, 0.0)
  let ident = @math.create_identity_mat4()
  for i in 0..<16 {
    mats[i] = ident[i]
    mats[16 + i] = ident[i]
  }
  try! set_thin_instances(thin_mesh, mats, 2)
  set_thin_instance_colors(thin_mesh, [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
  casters.push(thin_mesh)

  // Topology variants covering point/line/line-strip/triangle-strip and Uint32 strip.
  let topo_base = @material.Material::Standard(
    @material.create_standard_material(),
  )
  casters.push(s7_attr_mesh(engine, "t1", topo_base, 1, false, false, false))
  casters.push(s7_attr_mesh(engine, "t2", topo_base, 2, false, true, false))
  casters.push(s7_attr_mesh(engine, "t3", topo_base, 3, false, false, false))
  casters.push(s7_attr_mesh(engine, "t4", topo_base, 4, false, false, false))
  casters.push(s7_attr_mesh(engine, "t4u32", topo_base, 4, true, true, false))
  set_shadow_task_caster_meshes(sg, casters)
  s7_camera(scene)
  register_scene_with_shadow_support(scene, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  assert_true(engine.draw_call_count > 0)
  let _ = mock
  // Re-render after changing override material link and clearing mesh material
  // to cover variant rebuild + terminal fallback + thin indirect/direct paths.
  no_mat.disposed = true
  std_rich.set_visible(false)
  override_mesh.set_material(
    @material.Material::Pbr(@material.create_pbr_material()),
  )
  clear_later.material = None
  set_thin_instance_count(thin_mesh, 1)
  @material.mark_material_ubo_dirty(@material.Material::Pbr(pbr_props))
  sg.needs_render = true
  render_frame(engine, 16.0)
  // Rebuild material path marks shadow casters dirty and rebuilds frame graph.
  rebuild_material(
    scene,
    @material.Material::Standard(@material.create_standard_material()),
  ) catch {
    _ => ()
  }
  // Dispose scene cleans task state and retires caster resources.
  dispose_scene(scene)
  flush_gpu_retirements(engine)
  let _ = no_mat
}

///|
test "PCF spot/omni/ESM shadow renders custom point and force refresh" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  // ESM force refresh with empty-ish caster and forced rerender.
  let scene = s7_scene(engine)
  let sp = create_spot_light(
    { x: 0.0, y: 3.0, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    1.05,
    3.0,
  )
  sp.set_range(12.0)
  let spot_sg = create_pcf_spotlight_shadow_generator(
    engine,
    sp,
    cfg=PcfSpotlightShadowGeneratorConfig::new(map_size=64, near=0.5, far=12.0),
  )
  sp.set_shadow_generator(Some(spot_sg))
  add_to_scene(scene, SceneEntity::Light(Light::Spot(sp)))
  add_to_scene(scene, SceneEntity::Shadow(spot_sg))
  let caster = s7_std_mesh(
    engine,
    "spot-caster",
    @material.create_standard_material(),
  )
  set_shadow_task_caster_meshes(spot_sg, [caster])
  s7_camera(scene)
  register_scene_with_shadow_support(scene, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  render_frame(engine, 16.0)
  dispose_scene(scene)

  // Omni point-light shadow render with all filtering qualities.
  for
    q in [
      PcfFilteringQuality::Low,
      PcfFilteringQuality::Medium,
      PcfFilteringQuality::High,
    ] {
    let scene2 = s7_scene(engine)
    let pl = create_point_light({ x: 0.0, y: 1.5, z: 0.0, })
    pl.set_range(10.0)
    let sg = create_pcf_point_light_shadow_generator(
      engine,
      pl,
      cfg=PcfPointLightShadowGeneratorConfig::new(
        map_size=32,
        filtering_quality=q,
        near=0.5,
        far=10.0,
      ),
    )
    pl.set_shadow_generator(Some(sg))
    add_to_scene(scene2, SceneEntity::Light(Light::Point(pl)))
    add_to_scene(scene2, SceneEntity::Shadow(sg))
    let pbr = @material.create_pbr_material()
    let caster2 = s7_pbr_mesh(engine, "omni-caster", pbr)
    set_shadow_task_caster_meshes(sg, [caster2])
    s7_camera(scene2)
    register_scene_with_shadow_support(scene2, on_done=fn() { () }, on_error=fn(
      e,
    ) {
      abort(decode_error(e))
    })
    render_frame(engine, 16.0)
    dispose_scene(scene2)
  }
  // PCF generator manually bound to a point light: no bias branch.
  let scene_weird = s7_scene(engine)
  let plw = create_point_light({ x: 0.0, y: 1.5, z: 0.0, })
  let weird = make_pcf_generator(
    engine,
    Light::Point(plw),
    32,
    0.001,
    0.0,
    1.0,
    10.0,
    false,
  )
  plw.set_shadow_generator(Some(weird))
  add_to_scene(scene_weird, SceneEntity::Light(Light::Point(plw)))
  add_to_scene(scene_weird, SceneEntity::Shadow(weird))
  let wc = s7_std_mesh(
    engine,
    "weird-caster",
    @material.create_standard_material(),
  )
  set_shadow_task_caster_meshes(weird, [wc])
  s7_camera(scene_weird)
  register_scene_with_shadow_support(scene_weird, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  dispose_scene(scene_weird)

  // ESM generator with force refresh.
  let scene3 = s7_scene(engine)
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  d.position().set(0.0, 10.0, 0.0)
  let esm = create_esm_directional_shadow_generator(
    engine,
    d,
    cfg=EsmDirectionalShadowGeneratorConfig::new(
      map_size=32,
      force_refresh_every_frame=true,
    ),
  )
  d.set_shadow_generator(Some(esm))
  add_to_scene(scene3, SceneEntity::Light(Light::Directional(d)))
  add_to_scene(scene3, SceneEntity::Shadow(esm))
  let c3 = s7_std_mesh(
    engine,
    "esm-caster",
    @material.create_standard_material(),
  )
  set_shadow_task_caster_meshes(esm, [c3])
  s7_camera(scene3)
  register_scene_with_shadow_support(scene3, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  render_frame(engine, 16.0)
  dispose_scene(scene3)
  flush_gpu_retirements(engine)
}

///|
test "ESM caster PBR occlusion uv2/split and double-sided paths render" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  d.position().set(0.0, 10.0, 0.0)
  let sg = create_pcf_directional_shadow_generator(engine, d)
  d.set_shadow_generator(Some(sg))
  add_to_scene(scene, SceneEntity::Light(Light::Directional(d)))
  add_to_scene(scene, SceneEntity::Shadow(sg))
  let pbr = @material.create_pbr_material()
  pbr.occlusion_strength = 0.5
  pbr.occlusion_texture = Some(s7_tex(engine))
  pbr.double_sided = false
  let m = s7_attr_mesh(
    engine,
    "pbr-split",
    @material.Material::Pbr(pbr),
    0,
    false,
    false,
    true,
  )
  set_shadow_task_caster_meshes(sg, [m])
  s7_camera(scene)
  register_scene_with_shadow_support(scene, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  dispose_scene(scene)
  flush_gpu_retirements(engine)
  let _ = mock
}

///|
test "shadow caster dedup, empty clear, material removal and Standard UV fragment" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let light = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let sg = create_pcf_directional_shadow_generator(engine, light)
  let props = @material.create_standard_material()
  props.diffuse_texture = Some(s7_tex(engine))
  let material = @material.Material::Standard(props)
  let _ = @material.enable_material_uv_transform(material)
  let caster = s7_std_mesh(engine, "uv-caster", props)
  set_shadow_task_caster_meshes(sg, [caster, caster])
  assert_eq(sg.casters.length(), 1)
  let encoder = engine.device.create_command_encoder()
  engine.current_encoder = Some(encoder)
  assert_eq(render_shadow_generator(engine, sg), 1)
  let state = sg.task_state.unwrap()
  assert_eq(state.draws.length(), 1)
  assert_true(state.draws[0].variant.composed.vertex_wgsl.contains("stdTxfUV"))
  assert_true(
    state.draws[0].variant.composed.mesh_bgl_descriptor.entries.length() >= 3,
  )

  set_shadow_task_caster_meshes(sg, [])
  let before_clear = mock.call_count()
  assert_eq(render_shadow_generator(engine, sg), 0)
  assert_true(mock.call_count() > before_clear)
  assert_eq(state.draws.length(), 0)
  assert_true(mock.log().contains("begin_render_pass(label=shadow-caster"))

  set_shadow_task_caster_meshes(sg, [caster])
  assert_eq(render_shadow_generator(engine, sg), 1)
  assert_eq(state.draws.length(), 1)
  caster.material = None
  assert_eq(render_shadow_generator(engine, sg), 0)
  assert_eq(state.draws.length(), 0)
  engine.current_encoder = None
  encoder.release()
  dispose_shadow_generator(sg)
  drain_gpu_retirements(engine)
}
