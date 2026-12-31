// S8 render/shadow branch coverage for deformation-aware draw and caster
// pipelines.

///|
fn s8_cov_bone_identity() -> FixedArray[Double] {
  let bone = FixedArray::make(16, 0.0)
  bone[0] = 1.0
  bone[5] = 1.0
  bone[10] = 1.0
  bone[15] = 1.0
  bone
}

///|
fn s8_cov_skeleton(engine : EngineContext, eight : Bool) -> SkeletonData {
  let joints = FixedArray::make(8, 0)
  let weights = FixedArray::make(8, 0.25)
  create_skeleton_data(
    engine,
    joints,
    weights,
    1,
    s8_cov_bone_identity(),
    if eight {
      Some(FixedArray::make(8, 0))
    } else {
      None
    },
    if eight {
      Some(FixedArray::make(8, 0.25))
    } else {
      None
    },
  )
}

///|
test "coverage: PBR/Standard skeleton+morph draws and shadow casters" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let scene = s7_scene(engine)
  enable_standard_skeleton()
  let d = create_directional_light({ x: 0.45, y: -1.0, z: 0.35, })
  d.position().set(-4.5, 10.0, -3.5)
  let sg = create_pcf_directional_shadow_generator(
    engine,
    d,
    cfg=PcfDirectionalShadowGeneratorConfig::new(map_size=32),
  )
  d.set_shadow_generator(Some(sg))
  enable_skeleton_shadows(sg)
  enable_morph_target_shadows(sg)
  add_to_scene(scene, SceneEntity::Light(Light::Directional(d)))
  add_to_scene(scene, SceneEntity::Shadow(sg))
  // ESM generator with deformation bounds enabled.
  let d2 = create_directional_light({ x: -0.3, y: -1.0, z: 0.2, })
  d2.position().set(4.0, 9.0, 3.0)
  let esm = create_esm_directional_shadow_generator(
    engine,
    d2,
    cfg=EsmDirectionalShadowGeneratorConfig::new(map_size=32),
  )
  d2.set_shadow_generator(Some(esm))
  enable_skeleton_shadows(esm)
  enable_morph_target_shadows(esm)
  add_to_scene(scene, SceneEntity::Light(Light::Directional(d2)))
  add_to_scene(scene, SceneEntity::Shadow(esm))

  let casters : Array[Mesh] = []
  // PBR with 8 influences + morph.
  let pbr_mesh = create_box(engine)
  pbr_mesh.set_name("pbr-def")
  pbr_mesh.set_material(
    @material.Material::Pbr(@material.create_pbr_material()),
  )
  adopt_mesh_skeleton(pbr_mesh, s8_cov_skeleton(engine, true))
  adopt_mesh_morph_targets(
    pbr_mesh,
    create_morph_targets(
      engine,
      [
        MorphTargetGeometry::{
          positions: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
          normals: None,
        },
      ],
      3,
      Some([0.5]),
    ),
  )
  add_to_scene(scene, SceneEntity::Mesh(pbr_mesh))
  casters.push(pbr_mesh)
  // Standard with 4 influences + morph.
  let std_mesh = create_box(engine)
  std_mesh.set_name("std-def")
  std_mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  adopt_mesh_skeleton(std_mesh, s8_cov_skeleton(engine, false))
  adopt_mesh_morph_targets(
    std_mesh,
    create_morph_targets(
      engine,
      [
        MorphTargetGeometry::{
          positions: [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
          normals: None,
        },
      ],
      3,
      Some([0.25]),
    ),
  )
  add_to_scene(scene, SceneEntity::Mesh(std_mesh))
  casters.push(std_mesh)
  // Morph remains supported with thin instances; live skeleton combinations
  // are rejected at the mutation boundary and tested separately.
  let thin_mesh = create_box(engine)
  thin_mesh.set_name("thin-no-flag")
  thin_mesh.set_material(
    @material.Material::Pbr(@material.create_pbr_material()),
  )
  adopt_mesh_morph_targets(
    thin_mesh,
    create_morph_targets(
      engine,
      [MorphTargetGeometry::{ positions: [0.0, 0.0, 0.0], normals: None, }],
      1,
      Some([0.0]),
    ),
  )
  add_to_scene(scene, SceneEntity::Mesh(thin_mesh))
  try! set_thin_instances(thin_mesh, FixedArray::make(16, 0.0), 1)
  casters.push(thin_mesh)
  set_shadow_task_caster_meshes(sg, casters)
  set_shadow_task_caster_meshes(esm, casters)
  s7_camera(scene)
  register_scene_with_shadow_support(scene, on_done=fn() {  }, on_error=fn(e) {
    abort(decode_error(e))
  })
  render_frame(engine, 16.0)
  assert_true(engine.draw_call_count > 0)
  // Force rebuild on a second frame after changing deformation versions.
  pbr_mesh.mark_deformation_changed()
  std_mesh.mark_deformation_changed()
  sg.needs_render = true
  esm.needs_render = true
  render_frame(engine, 16.0)
  dispose_scene(scene)
  flush_gpu_retirements(engine)
  let _ = mock
}
