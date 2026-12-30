// Shadow generator/rendering tests (S7).

///|
test "pcf directional shadow renders caster depth pass before scene" {
  let f = fixture()
  let props = @material.create_pbr_material()
  let mesh = pbr_mesh(f.engine, "receiver", props)
  mesh.set_receive_shadows(true)
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  let caster = std_mesh(
    f.engine,
    "caster",
    @material.create_standard_material(),
  )
  @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(caster))
  let dir = @core.create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let sg = @core.create_pcf_directional_shadow_generator(f.engine, dir)
  dir.set_shadow_generator(Some(sg))
  @core.add_to_scene(
    f.scene,
    @core.SceneEntity::Light(@core.Light::Directional(dir)),
  )
  @core.add_to_scene(f.scene, @core.SceneEntity::Shadow(sg))
  @core.set_shadow_task_caster_meshes(sg, [caster])
  with_camera(f.scene)
  @core.register_scene_with_shadow_support(f.scene, on_done=fn() { () }, on_error=fn(
    e,
  ) {
    abort(@core.decode_error(e))
  })
  @core.render_frame(f.engine, 16.0)
  assert_eq(f.engine.draw_call_count, 3)
  let log = f.mock.log()
  assert_true(log.contains("create_texture(1024x1024,depth32float"))
  assert_true(log.contains("create_render_pipeline(label=shadow-caster-"))
  assert_true(log.contains("begin_render_pass(label=shadow-caster"))
}
