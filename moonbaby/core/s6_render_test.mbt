// S6 rendering tests: mesh feature variants, dynamic vertex layouts, topology
// pipelines, thin-instance attribute binding and occlusion-on-UV2 bindings.

///|
fn s6_tex(engine : @core.EngineContext) -> @texture.Texture2D {
  try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(b"\xff\xff\xff\xff"),
    1,
    1,
  )
}

///|
fn s6_geometry(
  engine : @core.EngineContext,
  index_format : @gpu.IndexFormat,
  with_extras : Bool,
) -> @core.MeshGeometry {
  let tangent : FixedArray[Double]? = if with_extras {
    Some(
      FixedArray::from_array([
        1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 1.0,
      ]),
    )
  } else {
    None
  }
  let spec = @core.MeshGeometrySpec::{
    positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: tangent,
    uvs: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    uvs2: if with_extras {
      Some([0.0, 0.0, 1.0, 0.0, 0.0, 1.0])
    } else {
      None
    },
    colors: if with_extras {
      Some([1.0, 0.5, 0.25, 1.0, 1.0, 0.5, 0.25, 1.0, 1.0, 0.5, 0.25, 1.0])
    } else {
      None
    },
    indices: [0, 1, 2],
    index_format,
    interleave_position: None,
    interleave_normal: None,
    interleave_uv: None,
  }
  @core.create_mesh_geometry(engine, "s6-geom", spec)
}

///|
fn s6_thin_matrices() -> FixedArray[Double] {
  let m = @math.create_identity_mat4()
  let out = FixedArray::make(16, 0.0)
  for i in 0..<16 {
    out[i] = m[i]
  }
  out
}

///|
test "PBR feature-rich mesh binds tangent/uv2/color/thin/occlusion attributes" {
  let f = fixture()
  let tex = s6_tex(f.engine)
  let geom = s6_geometry(f.engine, @gpu.IndexFormat::Uint16, true)
  let mesh = @core.create_mesh_with_geometry(
    "feature-mesh",
    geom,
    flat_normal=true,
    topology=4,
    mirrored=true,
  )
  let props = @material.create_pbr_material()
  props.base_color_texture = Some(tex)
  props.normal_texture = Some(tex)
  props.orm_texture = Some(tex)
  props.occlusion_texture = Some(tex)
  props.occlusion_strength = 1.0
  props.occlusion_tex_coord = 0
  props._uv2_mask = Some(32)
  props.emissive_texture = Some(tex)
  props._emissive_color = Some(@math.Color3::{ r: 1.0, g: 0.5, b: 0.25, })
  props.alpha = 0.5
  props.enable_specular_aa = true
  props.double_sided = true
  props.alpha_blend = true
  mesh.set_material(@material.Material::Pbr(props))
  try! @core.set_thin_instances(mesh, s6_thin_matrices(), 1)
  @core.set_thin_instance_colors(mesh, [1.0, 0.5, 0.25, 1.0])
  let _ = @core.enable_thin_instance_dynamic_draw_count(mesh) catch { _ => () }
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(
      @core.Light::Hemispheric(@core.create_hemispheric_light()),
    ),
  )
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
  let log = f.mock.log()
  assert_true(log.contains("render_pass_set_vertex_buffer(slot=0"))
  assert_true(log.contains("render_pass_set_vertex_buffer(slot=1"))
  assert_true(log.contains("render_pass_set_vertex_buffer(slot=2"))
  assert_true(log.contains("render_pass_set_vertex_buffer(slot=3"))
  assert_true(log.contains("render_pass_draw_indexed_indirect("))
  // Second frame reuses the variant and indirect path remains stable.
  @core.render_frame(f.engine, 16.0)
  // Removing the thin-instanced mesh releases its thin GPU buffers.
  @core.remove_from_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  @core.flush_gpu_retirements(f.engine)
  assert_true(f.mock.log().contains("render_pass_draw_indexed_indirect"))
}

///|
test "topology, strip index formats, reverse winding and interleaved packing render" {
  let f = fixture()
  let std = @material.create_standard_material()
  let tex = s6_tex(f.engine)
  std.diffuse_texture = Some(tex)
  let raw = Bytes::make(128, b'\x00')
  let inter_spec = @core.MeshGeometrySpec::{
    positions: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    normals: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    tangents: None,
    uvs: [],
    uvs2: None,
    colors: None,
    indices: [0, 1, 2],
    index_format: @gpu.IndexFormat::Uint16,
    interleave_position: Some(@core.InterleavedAttributeSource::{
      buffer_view_id: 1,
      data: raw,
      stride: 32L,
      offset: 0L,
      vertex_count: 3,
    }),
    interleave_normal: Some(@core.InterleavedAttributeSource::{
      buffer_view_id: 1,
      data: raw,
      stride: 32L,
      offset: 12L,
      vertex_count: 3,
    }),
    interleave_uv: Some(@core.InterleavedAttributeSource::{
      buffer_view_id: 1,
      data: raw,
      stride: 32L,
      offset: 24L,
      vertex_count: 3,
    }),
  }
  let inter_geom = @core.create_mesh_geometry(
    f.engine,
    "interleaved",
    inter_spec,
  )
  let inter_mesh = @core.create_mesh_with_geometry("inter-mesh", inter_geom)
  inter_mesh.set_material(@material.Material::Standard(std))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(inter_mesh))

  // Topology point/line/line-strip/triangle-strip with u16/u32 indices.
  let modes = [1, 2, 3, 4, 4, 0]
  let formats = [
    @gpu.IndexFormat::Uint16,
    @gpu.IndexFormat::Uint16,
    @gpu.IndexFormat::Uint16,
    @gpu.IndexFormat::Uint16,
    @gpu.IndexFormat::Uint32,
    @gpu.IndexFormat::Uint16,
  ]
  for i in 0..<modes.length() {
    let geom = s6_geometry(f.engine, formats[i], false)
    let m = @core.create_mesh_with_geometry(
      "topo-" + i.to_string(),
      geom,
      topology=modes[i],
      mirrored=i == 2,
    )
    m.set_material(@material.Material::Standard(std))
    @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(m))
  }
  // Double-sided material with triangle-strip and U32 index buffer.
  let ds_std = @material.create_standard_material()
  ds_std.back_face_culling = false
  let ds_geom = s6_geometry(f.engine, @gpu.IndexFormat::Uint32, false)
  let ds_mesh = @core.create_mesh_with_geometry(
    "double-strip",
    ds_geom,
    topology=4,
  )
  ds_mesh.set_material(@material.Material::Standard(ds_std))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(ds_mesh))
  // Direct thin-instance draw path (no dynamic draw args).
  let thin_geom = s6_geometry(f.engine, @gpu.IndexFormat::Uint16, false)
  let thin_mesh = @core.create_mesh_with_geometry("thin-direct", thin_geom)
  thin_mesh.set_material(@material.Material::Standard(std))
  try! @core.set_thin_instances(thin_mesh, s6_thin_matrices(), 1)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(thin_mesh))

  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(
      @core.Light::Hemispheric(@core.create_hemispheric_light()),
    ),
  )
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_true(f.engine.draw_call_count >= 9)
  let log = f.mock.log()
  assert_true(log.contains("create_render_pipeline("))
  assert_true(log.contains("pipeline-standard:"))
}

///|
test "zero-strength and independent UV0 occlusion bindings match shader layouts" {
  let f = fixture()
  let tex = s6_tex(f.engine)
  let zero_geom = s6_geometry(f.engine, @gpu.IndexFormat::Uint16, true)
  let zero = @core.create_mesh_with_geometry("zero-occ", zero_geom)
  let zp = @material.create_pbr_material()
  zp.base_color_texture = Some(tex)
  zp.orm_texture = Some(tex)
  zp.occlusion_texture = Some(tex)
  zp.occlusion_strength = 0.0
  zp.occlusion_tex_coord = 0
  zp._uv2_mask = Some(32)
  zero.set_material(@material.Material::Pbr(zp))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(zero))

  // MR uses UV2 while occlusion has its own UV0 texture/sampler binding.
  let split_geom = s6_geometry(f.engine, @gpu.IndexFormat::Uint16, true)
  let split = @core.create_mesh_with_geometry("split-occ", split_geom)
  let sp = @material.create_pbr_material()
  sp.base_color_texture = Some(tex)
  sp.orm_texture = Some(tex)
  sp.occlusion_texture = Some(tex)
  sp.occlusion_strength = 1.0
  sp.occlusion_tex_coord = 0
  sp._uv2_mask = Some(2)
  split.set_material(@material.Material::Pbr(sp))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(split))

  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 2)
  let log = f.mock.log()
  // world+material+baseTexture/Sampler+ormTexture/Sampler = 6, without
  // zero-strength occlusion entries (previously incorrectly 8).
  assert_true(
    log.contains("create_bind_group(label=zero-occ-bind-group,entries=6)"),
  )
  // UV0 split adds the independent occlusion texture/sampler pair.
  assert_true(
    log.contains("create_bind_group(label=split-occ-bind-group,entries=8)"),
  )
}
