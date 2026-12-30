// Black-box tests for the S4 PBR render path: direct lighting variants,
// texture bindings and refcounts, explicit dirty/rebuild, material swaps,
// transparency and renderable ordering.

///|
fn pbr_texture(engine : @core.EngineContext) -> @texture.Texture2D {
  try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(b"\xff\xff\xff\xff"),
    1,
    1,
  )
}

///|
fn pbr_mesh(
  engine : @core.EngineContext,
  name : String,
  props : @material.PbrMaterialProps,
) -> @core.Mesh {
  let mesh = @core.create_box(engine)
  mesh.set_name(name)
  mesh.set_material(@material.Material::Pbr(props))
  mesh
}

///|
fn std_mesh(
  engine : @core.EngineContext,
  name : String,
  props : @material.StandardMaterialProps,
) -> @core.Mesh {
  let mesh = @core.create_box(engine)
  mesh.set_name(name)
  mesh.set_material(@material.Material::Standard(props))
  mesh
}

///|
fn pbr_key(
  props : @material.PbrMaterialProps,
  light_mode : Int32,
  single_type : String,
) -> String {
  let feats = @material.pbr_material_features(props)
  "pbr:" +
  feats.features.to_string() +
  ":" +
  feats.features2.to_string() +
  ":" +
  light_mode.to_string() +
  ":" +
  single_type +
  ":16"
}

///|
test "pbr factor-only material renders with fallback textures and direct light" {
  let f = fixture()
  let props = @material.create_pbr_material()
  let mesh = pbr_mesh(f.engine, "pbr", props)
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
  let key = pbr_key(props, 1, "hemispheric")
  assert_eq(key, "pbr:32768:0:1:hemispheric:16")
  assert_true(log.contains("create_shader_module(label=" + key + "-vs"))
  assert_true(log.contains("pipeline-" + key + "-bgra8unorm:4:opaque:cull"))
  assert_true(log.contains("create_bind_group_layout(entries=6)|"))
  assert_true(log.contains("create_bind_group(label=pbr-bind-group,entries=6)"))
  assert_true(log.contains("queue_write_buffer(offset=0,data=32,"))
  assert_true(log.contains("render_pass_set_vertex_buffer(slot=2"))
  // Second frame reuses everything and does not rewrite the material UBO.
  let writes = count_of(log, "queue_write_buffer(offset=0,data=32,")
  @core.render_frame(f.engine, 16.0)
  let log2 = f.mock.log()
  assert_eq(count_of(log2, "queue_write_buffer(offset=0,data=32,"), writes)
  assert_eq(count_of(log2, "create_render_pipeline("), 1)
}

///|
test "pbr multi-light textured material binds all maps and releases refs" {
  let f = fixture()
  let base_tex = pbr_texture(f.engine)
  let orm_tex = pbr_texture(f.engine)
  let normal_tex = pbr_texture(f.engine)
  let emissive_tex = pbr_texture(f.engine)
  base_tex.u_scale = Some(2.0)
  let props = @material.create_pbr_material()
  props.base_color_texture = Some(base_tex)
  props.orm_texture = Some(orm_tex)
  props.normal_texture = Some(normal_tex)
  props.emissive_texture = Some(emissive_tex)
  props.base_color_factor = Some(@math.Color4::{
    r: 0.9,
    g: 0.8,
    b: 0.7,
    a: 1.0,
  })
  props.double_sided = true
  @material.set_pbr_emissive(props, { r: 0.3, g: 0.4, b: 0.5, })
  @material.set_pbr_alpha_cutoff(props, 0.4)
  let _ = @material.enable_material_uv_transform(@material.Material::Pbr(props))
  let mesh = pbr_mesh(f.engine, "pbr-all", props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(
      @core.Light::Directional(
        @core.create_directional_light({ x: 0.0, y: -1.0, z: 0.0, }),
      ),
    ),
  )
  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(
      @core.Light::Point(@core.create_point_light({ x: 1.0, y: 2.0, z: 3.0, })),
    ),
  )
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
  let log = f.mock.log()
  let key = pbr_key(props, 2, "")
  assert_true(log.contains("create_shader_module(label=" + key + "-vs"))
  assert_true(log.contains("pipeline-" + key + "-bgra8unorm:4:opaque:double"))
  assert_true(
    log.contains("create_bind_group(label=pbr-all-bind-group,entries=10)"),
  )
  let composed = @material.compose_pbr_shader(
    @material.pbr_material_features(props).features,
    @material.pbr_material_features(props).features2,
    2,
    "",
  )
  let mat_bytes = composed.material_ubo_spec.unwrap().total_bytes
  assert_true(
    log.contains(
      "queue_write_buffer(offset=0,data=" + mat_bytes.to_string() + ",",
    ),
  )
  // Dispose releases the draw's texture references; each user reference still
  // owns the allocation and the final release destroys it. The two render
  // targets and the task's white fallback are destroyed during disposal too.
  let destroys_before = count_of(log, "texture_destroy")
  @core.dispose_scene(f.scene)
  @core.drain_gpu_retirements(f.engine)
  assert_true(@texture.release_texture(base_tex))
  assert_true(@texture.release_texture(orm_tex))
  assert_true(@texture.release_texture(normal_tex))
  assert_true(@texture.release_texture(emissive_tex))
  let destroys_after = count_of(f.mock.log(), "texture_destroy")
  assert_eq(destroys_after, destroys_before + 7)
}

///|
test "pbr material UBO updates follow mark dirty and rebuild" {
  let f = fixture()
  let props = @material.create_pbr_material()
  let mesh = pbr_mesh(f.engine, "pbr-dirty", props)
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
  let initial = count_of(f.mock.log(), "queue_write_buffer(offset=0,data=32,")
  assert_eq(initial, 1)
  @core.render_frame(f.engine, 16.0)
  assert_eq(count_of(f.mock.log(), "queue_write_buffer(offset=0,data=32,"), 1)
  // Scalar change without mark_material_ubo_dirty is not uploaded.
  props.direct_intensity = 2.0
  @core.render_frame(f.engine, 16.0)
  assert_eq(count_of(f.mock.log(), "queue_write_buffer(offset=0,data=32,"), 1)
  @material.mark_material_ubo_dirty(@material.Material::Pbr(props))
  @core.render_frame(f.engine, 16.0)
  assert_eq(count_of(f.mock.log(), "queue_write_buffer(offset=0,data=32,"), 2)
  // Adding a normal map needs rebuild_material to change the variant.
  let normal_tex = pbr_texture(f.engine)
  props.normal_texture = Some(normal_tex)
  let old_key = pbr_key(props, 1, "hemispheric")
  @core.render_frame(f.engine, 16.0)
  assert_eq(
    count_of(f.mock.log(), "create_bind_group(label=pbr-dirty-bind-group"),
    1,
  )
  try! @core.rebuild_material(f.scene, @material.Material::Pbr(props))
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  let new_key = pbr_key(props, 1, "hemispheric")
  assert_true(new_key != old_key)
  assert_true(log.contains("create_shader_module(label=" + new_key + "-vs"))
  assert_true(
    log.contains("create_bind_group(label=pbr-dirty-bind-group,entries=8)"),
  )
  // The rebuilt draw acquires the new texture and releases it on rebuild back.
  @core.dispose_scene(f.scene)
  @core.drain_gpu_retirements(f.engine)
  assert_true(@texture.release_texture(normal_tex))
}

///|
test "pbr transparent material uses blend pipeline and alpha wiring" {
  let f = fixture()
  let props = @material.create_pbr_material()
  props.alpha = 0.5
  props.alpha_blend = true
  let mesh = pbr_mesh(f.engine, "pbr-alpha", props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  let key = pbr_key(props, 0, "")
  assert_true(log.contains("pipeline-" + key + "-bgra8unorm:4:blend:cull"))
  assert_eq(f.engine.draw_call_count, 1)
}

///|
test "standard transparent material uses blend pipeline" {
  let f = fixture()
  let props = @material.create_standard_material()
  props.alpha = 0.25
  let mesh = std_mesh(f.engine, "std-alpha", props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  assert_true(
    log.contains("pipeline-standard:65536:0:0::16-bgra8unorm:4:blend:cull"),
  )
  assert_eq(f.engine.draw_call_count, 1)
}

///|
test "material replacement, duplicate meshes and mixed transparency order" {
  let f = fixture()
  let first = lit_mesh(f.engine, "first")
  let third = lit_mesh(f.engine, "third")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(first))
  // Adding the same mesh twice is deduplicated.
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(first))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(third))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 2)
  // Replace the material on a built mesh: the next frame rebuilds the draw
  // instead of drawing both materials.
  let props = @material.create_standard_material()
  props.alpha = 0.5
  first.set_material(@material.Material::Standard(props))
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 2)
  let log = f.mock.log()
  assert_true(
    log.contains("pipeline-standard:65536:0:0::16-bgra8unorm:4:blend:cull"),
  )
  // Removing a mesh drops its draw.
  @core.remove_from_scene(f.scene, @core.SceneEntity::Mesh(third))
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
}

///|
test "texture removal without rebuild falls back to the white texture" {
  let f = fixture()
  let texture = pbr_texture(f.engine)
  let props = @material.create_pbr_material()
  props.base_color_texture = Some(texture)
  let mesh = pbr_mesh(f.engine, "pbr-fallback", props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  // Drop the texture without rebuild: the variant still samples baseColor but
  // the renderer binds the white fallback instead of panicking.
  props.base_color_texture = None
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
  // Standard path too.
  let std_props = @material.create_standard_material()
  let std_texture = pbr_texture(f.engine)
  std_props.diffuse_texture = Some(std_texture)
  let std = std_mesh(f.engine, "std-fallback", std_props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(std))
  @core.render_frame(f.engine, 16.0)
  std_props.diffuse_texture = None
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 2)
  // Cached features claiming a diffuse texture with the texture removed before
  // the draw is built also falls back to the white sampler.
  let stale_props = @material.create_standard_material()
  stale_props.diffuse_texture = Some(pbr_texture(f.engine))
  let _ = @material.standard_material_features(stale_props)
  stale_props.diffuse_texture = None
  let stale = std_mesh(f.engine, "std-stale", stale_props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(stale))
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 3)
}

///|
test "pbr draws with zero and single directional lights" {
  let f = fixture()
  let props = @material.create_pbr_material()
  let mesh = pbr_mesh(f.engine, "pbr-light-mode", props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let log = f.mock.log()
  let key0 = pbr_key(props, 0, "")
  assert_true(log.contains("create_shader_module(label=" + key0 + "-vs"))
  // Adding one light changes the light path and rebuilds the variant.
  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(
      @core.Light::Directional(
        @core.create_directional_light({ x: 0.0, y: -1.0, z: 0.0, }),
      ),
    ),
  )
  @core.rebuild_scene_renderables(f.scene, on_done=fn() { () }, on_error=fn(_) {
    abort("rebuild failed")
  })
  @core.render_frame(f.engine, 16.0)
  let log2 = f.mock.log()
  let key1 = pbr_key(props, 1, "directional")
  assert_true(log2.contains("create_shader_module(label=" + key1 + "-vs"))
  assert_eq(f.engine.draw_call_count, 1)
}

///|
test "rebuild_material with rebuild_frame_graph rebuilds immediately" {
  let f = fixture()
  let props = @material.create_pbr_material()
  let mesh = pbr_mesh(f.engine, "pbr-rebuild-graph", props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  let before = count_of(
    f.mock.log(),
    "create_bind_group(label=pbr-rebuild-graph-bind-group",
  )
  props.double_sided = true
  try! @core.rebuild_material(f.scene, @material.Material::Pbr(props), options=@core.RebuildMaterialOptions::{
    rebuild_frame_graph: Some(true),
  })
  // record rebuilt the draw immediately without another render_frame.
  assert_eq(
    count_of(
      f.mock.log(),
      "create_bind_group(label=pbr-rebuild-graph-bind-group",
    ),
    before + 1,
  )
  // Some(false) and None leave the frame graph untouched until the next frame.
  try! @core.rebuild_material(f.scene, @material.Material::Pbr(props), options=@core.RebuildMaterialOptions::{
    rebuild_frame_graph: Some(false),
  })
  try! @core.rebuild_material(f.scene, @material.Material::Pbr(props), options=@core.RebuildMaterialOptions::{
    rebuild_frame_graph: None,
  })
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
}

///|
test "material rebuild after scene dispose is ignored" {
  let f = fixture()
  let props = @material.create_standard_material()
  let mesh = std_mesh(f.engine, "std-disposed", props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.dispose_scene(f.scene)
  try! @core.rebuild_material(f.scene, @material.Material::Standard(props), options=@core.RebuildMaterialOptions::{
    rebuild_frame_graph: Some(true),
  })
}

///|
test "opaque and transparent renderables keep stable order" {
  let f = fixture()
  let transparent_first_props = @material.create_pbr_material()
  transparent_first_props.alpha = 0.4
  let transparent_first = pbr_mesh(
    f.engine,
    "transparent-first",
    transparent_first_props,
  )
  let opaque_one = lit_mesh(f.engine, "opaque-one")
  let transparent_second_props = @material.create_standard_material()
  transparent_second_props.alpha = 0.5
  let transparent_second = std_mesh(
    f.engine,
    "transparent-second",
    transparent_second_props,
  )
  let opaque_two = lit_mesh(f.engine, "opaque-two")
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(transparent_first))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(opaque_one))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(transparent_second))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(opaque_two))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 4)
  let log = f.mock.log()
  let opaque_one_pos = log
    .find("create_bind_group(label=opaque-one-bind-group")
    .unwrap()
  let opaque_two_pos = log
    .find("create_bind_group(label=opaque-two-bind-group")
    .unwrap()
  let transparent_first_pos = log
    .find("create_bind_group(label=transparent-first-bind-group")
    .unwrap()
  let transparent_second_pos = log
    .find("create_bind_group(label=transparent-second-bind-group")
    .unwrap()
  assert_true(opaque_one_pos < opaque_two_pos)
  assert_true(opaque_two_pos < transparent_first_pos)
  assert_true(transparent_first_pos < transparent_second_pos)
}

///|
test "removing one renderable preserves a shared texture for the others" {
  let f = fixture()
  let shared = pbr_texture(f.engine)
  let props = @material.create_pbr_material()
  props.base_color_texture = Some(shared)
  let first = pbr_mesh(f.engine, "shared-first", props)
  let second = pbr_mesh(f.engine, "shared-second", props)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(first))
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(second))
  with_camera(f.scene)
  register_scene_ready(f.scene)
  @core.render_frame(f.engine, 16.0)
  @core.remove_from_scene(f.scene, @core.SceneEntity::Mesh(first))
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 1)
  // user + remaining draw still own the texture after the first draw released
  // its reference, so the caller's release is not the final one.
  assert_false(@texture.release_texture(shared))
  assert_eq(count_of(f.mock.log(), "texture_destroy"), 0)
  @core.dispose_scene(f.scene)
  @core.drain_gpu_retirements(f.engine)
  assert_true(count_of(f.mock.log(), "texture_destroy") > 0)
}
