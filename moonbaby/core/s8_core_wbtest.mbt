// S8 white-box runtime tests for skeleton/morph resources, deformation and
// built-in property targets.

///|

///|
fn s8_blend_manager() -> AnimationManager {
  create_animation_manager(options=AnimationManagerOptions::{
    engine: Some(s8_engine()),
    fixed_delta_ms: None,
    on_update: None,
  })
}

///|
fn s8_engine() -> EngineContext {
  let res : Ref[EngineContext?] = { val: None, }
  let mock = @mock.MockBackend::new()
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { res.val = Some(e) },
    on_error=fn(_) { abort("engine creation failed") },
  )
  res.val.unwrap()
}

///|
fn s8_write(
  target : PropertyAnimationTarget,
  path : String,
  stride : Int32,
  values : FixedArray[Double],
) -> Unit raise MoonbabyError {
  let binding = resolve_property_binding(target, path, stride)
  (binding.write)(values, 0)
}

///|
fn s8_raises_animation(f : () -> Unit raise MoonbabyError) -> Bool {
  try {
    f()
    false
  } catch {
    _ => true
  }
}

///|
test "morph runtime create update dispose and sharing" {
  let engine = s8_engine()
  let targets : Array[MorphTargetGeometry] = [
    MorphTargetGeometry::{
      positions: [0.1, 0.0, 0.0, 0.0, 0.2, 0.0, 0.0, 0.0, 0.3],
      normals: Some([0.0, 0.0, 0.1, 0.0, 0.0, 0.2, 0.0, 0.0, 0.3]),
    },
    MorphTargetGeometry::{
      positions: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
      normals: None,
    },
  ]
  let morph = create_morph_targets(engine, targets, 3, Some([0.5]), names=[
    "a", "b",
  ])
  assert_eq(morph.count, 2)
  assert_eq(morph.weights[0], 0.5)
  assert_eq(morph.weights[1], 0.0)
  assert_eq(morph.names.unwrap().length(), 2)
  assert_eq(morph.vertex_count(), 3)
  set_morph_target_weights(engine, morph, [0.25, 0.75, 0.9])
  assert_eq(morph.weights[0], 0.25)
  assert_eq(morph.weights[1], 0.75)
  set_morph_target_weight(engine, morph, -1, 1.0)
  set_morph_target_weight(engine, morph, 5, 1.0)
  set_morph_target_weight(engine, morph, 1, 0.25)
  assert_eq(morph.weights[1], 0.25)

  let mesh = create_mesh_from_data(
    engine,
    "morph-mesh",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
  )
  adopt_mesh_morph_targets(mesh, morph)
  assert_true(mesh.morph_targets() is Some(_))
  let out = FixedArray::make(3, 0.0)
  assert_true(compute_deformed_position_to_ref(mesh, 0, out))
  assert_true((out[0] - 0.275).abs() < 1.0e-5)
  assert_false(compute_deformed_position_to_ref(mesh, 9, out))
  assert_false(
    compute_deformed_position_to_ref(mesh, 0, FixedArray::make(2, 0.0)),
  )
  retain_morph_targets(morph)
  share_mesh_morph_targets(mesh, Some(morph))
  share_mesh_morph_targets(mesh, None)
  release_morph_targets(morph)
  assert_true(morph.is_disposed())
  release_morph_targets(morph)
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      set_morph_target_weight(engine, morph, 0, 1.0)
    }),
  )
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      set_morph_target_weights(engine, morph, [])
    }),
  )
  release_morph_targets(morph)
  dispose_mesh_gpu(mesh)
  flush_gpu_retirements(engine)
}

///|
test "skeleton runtime upload eight bones and release" {
  let engine = s8_engine()
  let joints = FixedArray::make(16, 0)
  let weights = FixedArray::make(16, 0.25)
  let joints1 = FixedArray::make(16, 1)
  let weights1 = FixedArray::make(16, 0.25)
  let bone_data = FixedArray::make(32, 0.0)
  for b = 0; b < 2; b = b + 1 {
    bone_data[b * 16] = 1.0
    bone_data[b * 16 + 5] = 1.0
    bone_data[b * 16 + 10] = 1.0
    bone_data[b * 16 + 15] = 1.0
  }
  let skeleton = create_skeleton_data(
    engine,
    joints,
    weights,
    2,
    bone_data,
    Some(joints1),
    Some(weights1),
  )
  assert_eq(skeleton.bone_count(), 2)
  assert_true(skeleton.has_eight_influences())
  assert_true(physical_equal(skeleton.bone_texture(), skeleton.bone_texture()))
  let _ = skeleton.joints_buffer()
  let _ = skeleton.weights_buffer()
  let _ = skeleton.joints1_buffer()
  let _ = skeleton.weights1_buffer()
  skeleton.mark_dirty()
  assert_true(skeleton.upload_bone_texture())
  skeleton.mark_dirty()
  assert_true(skeleton.upload_bone_texture())
  let mesh = create_mesh_from_data(
    engine,
    "skin-mesh",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
  )
  adopt_mesh_skeleton(mesh, skeleton)
  adopt_mesh_skeleton(mesh, skeleton)
  assert_true(mesh.skeleton() is Some(_))
  let out = FixedArray::make(3, 0.0)
  assert_true(compute_deformed_position_to_ref(mesh, 0, out))
  assert_eq(out[0], 0.0)
  mesh.mark_deformation_changed()
  assert_eq(mesh.deformation_version(), 2)
  dispose_mesh_gpu(mesh)
  flush_gpu_retirements(engine)
  assert_true(skeleton.is_disposed())
  assert_false(skeleton.upload_bone_texture())
  release_skeleton_data(skeleton)
  retain_skeleton_data(skeleton)
}

///|
test "built-in camera light and material property targets" {
  let camera = create_arc_rotate_camera(1.0, 2.0, 5.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let cam_target = create_camera_property_animation_target(camera)
  let b = resolve_property_binding(cam_target, "alpha", 1)
  (b.write)([0.5], 0)
  assert_eq(camera.alpha, 0.5)
  let b2 = resolve_property_binding(cam_target, "target", 3)
  (b2.write)([1.0, 2.0, 3.0], 0)
  assert_eq(camera.target.x(), 1.0)
  let b3 = resolve_property_binding(cam_target, "target.y", 1)
  (b3.write)([4.0], 0)
  assert_eq(camera.target.y(), 4.0)
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = resolve_property_binding(cam_target, "nope", 1)
    }),
  )
  let b4 = resolve_property_binding(cam_target, "inertia", 1)
  (b4.write)([0.7], 0)
  assert_eq(camera.inertia, 0.7)

  let h = create_hemispheric_light()
  let h_target = create_light_property_animation_target(Light::Hemispheric(h))
  let hb2 = resolve_property_binding(h_target, "diffuse.g", 1)
  (hb2.write)([0.25], 0)
  assert_eq(h.diffuse_color.g, 0.25)
  let hb3 = resolve_property_binding(h_target, "groundColor", 3)
  (hb3.write)([0.1, 0.2, 0.3], 0)
  assert_eq(h.ground_color.b, 0.3)
  let hb4 = resolve_property_binding(h_target, "direction", 3)
  (hb4.write)([0.0, 1.0, 0.0], 0)
  assert_eq(h.direction.y(), 1.0)
  let hb5 = resolve_property_binding(h_target, "direction.z", 1)
  (hb5.write)([2.0], 0)
  assert_eq(h.direction.z(), 2.0)
  let hb6 = resolve_property_binding(h_target, "intensity", 1)
  (hb6.write)([2.0], 0)
  assert_eq(h.intensity, 2.0)
  let hb7 = resolve_property_binding(h_target, "position.x", 1)
  (hb7.write)([3.0], 0)
  assert_eq(h.position().x(), 3.0)
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = resolve_property_binding(h_target, "range", 1)
    }),
  )
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = resolve_property_binding(h_target, "angle", 1)
    }),
  )

  let s = create_spot_light(
    { x: 0.0, y: 0.0, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    1.0,
    2.0,
  )
  let spot_target = create_light_property_animation_target(Light::Spot(s))
  let sb = resolve_property_binding(spot_target, "range", 1)
  (sb.write)([5.0], 0)
  assert_eq(s.range, 5.0)
  let sb2 = resolve_property_binding(spot_target, "angle", 1)
  (sb2.write)([0.8], 0)
  assert_eq(s.angle, 0.8)
  let sb3 = resolve_property_binding(spot_target, "exponent", 1)
  (sb3.write)([4.0], 0)
  assert_eq(s.exponent, 4.0)
  let sb4 = resolve_property_binding(spot_target, "specular.r", 1)
  (sb4.write)([0.4], 0)
  assert_eq(s.specular.r, 0.4)
  let p = create_point_light({ x: 0.0, y: 0.0, z: 0.0, })
  let point_target = create_light_property_animation_target(Light::Point(p))
  let pb = resolve_property_binding(point_target, "diffuseColor", 3)
  (pb.write)([0.2, 0.3, 0.4], 0)
  assert_eq(p.diffuse.b, 0.4)
  let pb2 = resolve_property_binding(point_target, "range", 1)
  (pb2.write)([7.0], 0)
  assert_eq(p.range, 7.0)
  let d = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let dir_target = create_light_property_animation_target(Light::Directional(d))
  let db = resolve_property_binding(dir_target, "direction.y", 1)
  (db.write)([-1.0], 0)
  assert_eq(d.direction.y(), -1.0)

  let std = @material.create_standard_material()
  let std_mat = @material.Material::Standard(std)
  let std_target = create_material_property_animation_target(std_mat)
  s8_write(std_target, "diffuseColor", 3, [0.5, 0.6, 0.7])
  assert_eq(std.diffuse_color.g, 0.6)
  s8_write(std_target, "emissive.r", 1, [0.2])
  assert_eq(std.emissive_color.r, 0.2)
  s8_write(std_target, "ambient", 3, [0.1, 0.2, 0.3])
  assert_eq(std.ambient_color.b, 0.3)
  s8_write(std_target, "specular.g", 1, [0.4])
  assert_eq(std.specular_color.g, 0.4)
  s8_write(std_target, "alpha", 1, [0.5])
  assert_eq(std.alpha, 0.5)
  s8_write(std_target, "specularPower", 1, [32.0])
  assert_eq(std.specular_power, 32.0)
  s8_write(std_target, "alphaCutOff", 1, [0.2])
  assert_eq(std.alpha_cut_off, 0.2)
  s8_write(std_target, "reflectionLevel", 1, [0.9])
  assert_eq(std.reflection_level, 0.9)
  s8_write(std_target, "uvScale", 2, [2.0, 3.0])
  assert_eq(std.uv_scale.1, 3.0)
  s8_write(std_target, "uvOffset", 2, [0.1, 0.2])
  assert_eq(std.uv_offset.0, 0.1)
  s8_write(std_target, "disableLighting", 1, [1.0])
  assert_true(std.disable_lighting)
  s8_write(std_target, "backFaceCulling", 1, [1.0])
  assert_true(std.back_face_culling)
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = resolve_property_binding(std_target, "missing", 1)
    }),
  )

  let pbr = @material.PbrMaterialProps::new()
  let pbr_mat = @material.Material::Pbr(pbr)
  let pbr_target = create_material_property_animation_target(pbr_mat)
  s8_write(pbr_target, "baseColor", 4, [0.1, 0.2, 0.3, 0.4])
  assert_eq(pbr.base_color_factor.unwrap().b, 0.3)
  s8_write(pbr_target, "baseColorFactor.r", 1, [0.8])
  assert_eq(pbr.base_color_factor.unwrap().r, 0.8)
  s8_write(pbr_target, "baseColorFactor.a", 1, [0.6])
  assert_eq(pbr.base_color_factor.unwrap().a, 0.6)
  s8_write(pbr_target, "emissiveColor", 3, [0.2, 0.3, 0.4])
  assert_eq(@material.get_pbr_emissive_color(pbr).unwrap().g, 0.3)
  s8_write(pbr_target, "emissive.b", 1, [0.9])
  assert_eq(@material.get_pbr_emissive_color(pbr).unwrap().b, 0.9)
  for
    pair in [
      ("alpha", 0.5),
      ("metallic", 0.2),
      ("roughness", 0.7),
      ("reflectance", 0.1),
      ("directIntensity", 1.5),
      ("environmentIntensity", 2.0),
      ("normalScale", 0.3),
      ("occlusionStrength", 0.8),
    ] {
    s8_write(pbr_target, pair.0, 1, [pair.1])
  }
  assert_eq(pbr.alpha, 0.5)
  assert_eq(pbr.metallic_factor, 0.2)
  assert_eq(pbr.roughness_factor, 0.7)
  assert_eq(pbr.reflectance, 0.1)
  assert_eq(pbr.direct_intensity, 1.5)
  assert_eq(pbr.environment_intensity, 2.0)
  assert_eq(pbr.normal_texture_scale, 0.3)
  assert_eq(pbr.occlusion_strength, 0.8)
  s8_write(pbr_target, "doubleSided", 1, [1.0])
  assert_true(pbr.double_sided)
  s8_write(pbr_target, "alphaBlend", 1, [1.0])
  assert_true(pbr.alpha_blend)
  s8_write(pbr_target, "enableSpecularAA", 1, [1.0])
  assert_true(pbr.enable_specular_aa)
  assert_true(
    s8_raises_animation(fn() raise MoonbabyError {
      let _ = resolve_property_binding(pbr_target, "missing", 1)
    }),
  )
}

///|
test "deformation-aware shadow bounds and enablers" {
  let engine = s8_engine()
  let mesh = create_box(engine)
  let b0 = shadow_mesh_caster_boxes_expanded(mesh, false, false)
  assert_eq(b0.length(), 1)
  let morph = create_morph_targets(
    engine,
    [
      MorphTargetGeometry::{
        positions: [2.0, 0.0, 0.0, 2.0, 0.0, 0.0, 2.0, 0.0, 0.0],
        normals: None,
      },
    ],
    3,
    Some([1.0]),
  )
  adopt_mesh_morph_targets(mesh, morph)
  let bm = shadow_mesh_caster_boxes_expanded(mesh, true, false)
  assert_true(bm[0].max.0 > b0[0].max.0)
  assert_eq(
    shadow_mesh_caster_boxes_expanded(mesh, false, false)[0].max.0,
    b0[0].max.0,
  )
  let joints = FixedArray::make(3 * 4, 0)
  let weights = FixedArray::make(3 * 4, 0.0)
  for i = 0; i < 3; i = i + 1 {
    weights[i * 4] = 1.0
  }
  let bone = FixedArray::make(16, 0.0)
  bone[0] = 1.0
  bone[5] = 1.0
  bone[10] = 1.0
  bone[15] = 1.0
  bone[12] = 4.0
  let skeleton = create_skeleton_data(
    engine,
    joints,
    weights,
    1,
    bone,
    None,
    None,
  )
  adopt_mesh_skeleton(mesh, skeleton)
  let bs = shadow_mesh_caster_boxes_expanded(mesh, false, true)
  assert_true(bs[0].max.0 > b0[0].max.0 + 3.0)
  let sb = create_pcf_directional_shadow_generator(
    engine,
    create_directional_light({ x: 0.0, y: -1.0, z: 0.0, }),
  )
  assert_false(sb.skeleton_shadows_enabled)
  assert_false(sb.morph_target_shadows_enabled)
  enable_skeleton_shadows(sb)
  enable_morph_target_shadows(sb)
  assert_true(sb.skeleton_shadows_enabled)
  assert_true(sb.morph_target_shadows_enabled)
  assert_true(sb.needs_render)
  // The generator's deformation version check changes when the mesh version changes.
  let v0 = shadow_caster_version_with_deform([mesh], true, true)
  mesh.mark_deformation_changed()
  let v1 = shadow_caster_version_with_deform([mesh], true, true)
  assert_true(v1 > v0)
  assert_eq(
    shadow_caster_version_with_deform([mesh], false, false),
    shadow_caster_version([mesh]),
  )
  dispose_mesh_gpu(mesh)
  flush_gpu_retirements(engine)
}

///|
test "node property target covers components and validation" {
  let node = create_transform_node("node")
  let node_ref : &SceneNode = node
  let target = create_node_property_animation_target(node_ref)
  s8_write(target, "position", 3, [1.0, 2.0, 3.0])
  s8_write(target, "position.x", 1, [4.0])
  s8_write(target, "position.y", 1, [5.0])
  s8_write(target, "position.z", 1, [6.0])
  assert_eq(node.position().x(), 4.0)
  assert_eq(node.position().z(), 6.0)
  s8_write(target, "scaling", 3, [2.0, 3.0, 4.0])
  s8_write(target, "scaling.x", 1, [5.0])
  s8_write(target, "scaling.y", 1, [6.0])
  s8_write(target, "scaling.z", 1, [7.0])
  assert_eq(node.scaling().z(), 7.0)
  s8_write(target, "rotationQuaternion", 4, [0.0, 0.0, 0.0, 1.0])
  s8_write(target, "rotationQuaternion.x", 1, [0.1])
  s8_write(target, "rotationQuaternion.y", 1, [0.2])
  s8_write(target, "rotationQuaternion.z", 1, [0.3])
  s8_write(target, "rotationQuaternion.w", 1, [0.9])
  assert_eq(node.rotation_quaternion().w(), 0.9)
  s8_write(target, "visible", 1, [0.0])
  assert_false(node.visible())
  s8_write(target, "visible", 1, [1.0])
  assert_true(node.visible())
  let mut raised = false
  try {
    let _ = resolve_property_binding(target, "nope", 1)
  } catch {
    _ => raised = true
  }
  assert_true(raised)
  raised = false
  try {
    let _ = resolve_property_binding(target, "position", 1)
  } catch {
    _ => raised = true
  }
  assert_true(raised)
  // Custom binding constructor is public and writes through.
  let custom = PropertyAnimationBinding::new(
    Some("custom"),
    fn() { 77 },
    "value",
    fn(values, offset) { let _ = (values, offset) },
  )
  assert_eq((custom.mix_target_id)(), 77)
  assert_eq(custom.target_name.unwrap(), "custom")
}

///|
test "evaluator cubic quaternion and property boundaries" {
  let dst = FixedArray::make(4, 0.0)
  let cubic = AnimationSampler::new(
    [0.0, 1.0],
    [
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
      0.0, 0.0, 0.70710677, 0.0, 0.70710677, 0.0, 0.0, 0.0, 0.0,
    ],
    AnimationInterpolation::CubicSpline,
  )
  evaluate_sampler(cubic, 0.5, 4, true, dst, 0)
  assert_true(
    (dst[0] * dst[0] + dst[1] * dst[1] + dst[2] * dst[2] + dst[3] * dst[3] - 1.0).abs() <
    1.0e-4,
  )
  // Cubic clamp to first key skips in-tangent.
  evaluate_sampler(cubic, -1.0, 4, true, dst, 0)
  assert_eq(dst[0], 0.0)
  // Property slerp near-parallel and hemisphere flip.
  let qnear = AnimationSampler::new(
    [0.0, 1.0],
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
    AnimationInterpolation::Linear,
  )
  evaluate_property_sampler(qnear, 0.5, 4, true, None, dst, 0)
  assert_eq(dst[3], 1.0)
  let qopp = AnimationSampler::new(
    [0.0, 1.0],
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, -1.0],
    AnimationInterpolation::Linear,
  )
  evaluate_property_sampler(qopp, 0.5, 4, true, None, dst, 0)
  assert_eq(dst[3], 1.0)
  let qfar = AnimationSampler::new(
    [0.0, 1.0],
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0],
    AnimationInterpolation::Linear,
  )
  evaluate_property_sampler(qfar, 0.5, 4, true, None, dst, 0)
  assert_true((dst[2] - 0.70710677).abs() < 1.0e-4)
  // Property clamps to last key.
  let line = AnimationSampler::new(
    [0.0, 1.0],
    [0.0, 10.0],
    AnimationInterpolation::Linear,
  )
  let one = FixedArray::make(1, 0.0)
  evaluate_property_sampler(line, 5.0, 1, false, None, one, 0)
  assert_eq(one[0], 10.0)
  // glTF quaternion linear both near-parallel and hemisphere flip.
  let gnear = AnimationSampler::new(
    [0.0, 1.0],
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
    AnimationInterpolation::Linear,
  )
  evaluate_sampler(gnear, 0.5, 4, true, dst, 0)
  assert_eq(dst[3], 1.0)
  let gfar = AnimationSampler::new(
    [0.0, 1.0],
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0],
    AnimationInterpolation::Linear,
  )
  evaluate_sampler(gfar, 0.5, 4, true, dst, 0)
  assert_true((dst[2] - 0.70710677).abs() < 1.0e-4)
  // Normalize with zero length leaves the zero quaternion.
  let zero = AnimationSampler::new(
    [0.0, 1.0],
    [
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
    ],
    AnimationInterpolation::CubicSpline,
  )
  evaluate_sampler(zero, 0.5, 4, true, dst, 0)
  assert_eq(dst[0], 0.0)
}

///|
test "manager removal disposal and group ordering branches" {
  let manager = create_animation_manager()
  let manager2 = create_animation_manager()
  let calls = Ref::{ val: [], }
  let task = create_animation_task(fn(_m, _d, _t) { () }, options=AnimationTaskOptions::{
    category: Some("a"),
    dispose: Some(fn(_m) { calls.val.push("dispose") }),
  })
  try! add_animation_task(manager, task)
  try! add_animation_task(manager, task)
  assert_true(
    try {
      add_animation_task(manager2, task)
      false
    } catch {
      _ => true
    },
  )
  // remove by ownership fallback when not in list, then idempotent.
  let orphan = create_animation_task(fn(_m, _d, _t) { () })
  remove_animation_task(manager, orphan)
  assert_false(orphan.active)
  remove_animation_task(manager, task)
  assert_eq(calls.val.length(), 1)
  // Task not owned by manager gets inactive without dispose.
  let other_orphan = create_animation_task(fn(_m, _d, _t) { () })
  remove_animation_task(manager, other_orphan)
  assert_false(other_orphan.active)
  // Manager set_running and autonomous tick callback.
  let updated = Ref::{ val: [], }
  let m3 = create_animation_manager(options=AnimationManagerOptions::{
    engine: None,
    fixed_delta_ms: Some(10.0),
    on_update: Some(fn(d) { updated.val.push(d) }),
  })
  animation_manager_set_running(m3, true)
  animation_manager_autonomous_tick(m3, 50.0)
  assert_eq(updated.val[0], 10.0)
  animation_manager_set_running(m3, false)
  // Group attach/remove/reattach and cross-manager error.
  let node = create_transform_node("mnode")
  let nr : &SceneNode = node
  let clip = try! create_property_animation_clip("mc", [
    PropertyAnimationTrackOptions::{
      path: "position.x",
      keys: [
        AnimationKeyframe::{ time: Some(0.0), frame: None, value: Scalar(0.0), },
        AnimationKeyframe::{ time: Some(1.0), frame: None, value: Scalar(1.0), },
      ],
      frame_rate: None,
      interpolation: None,
      quaternion: None,
      easing: None,
    },
  ])
  let g = try! create_property_animation_group(
    manager,
    create_node_property_animation_target(nr),
    clip,
  )
  try! add_animation_group(manager, g)
  assert_eq(get_animation_groups(manager).length(), 1)
  assert_true(
    try {
      add_animation_group(manager2, g)
      false
    } catch {
      _ => true
    },
  )
  remove_animation_group(manager, g)
  assert_eq(get_animation_groups(manager).length(), 0)
  // remove group from manager when not owned due to task absence.
  let g2 = try! create_property_animation_group(
    manager2,
    create_node_property_animation_target(nr),
    clip,
  )
  remove_animation_group(manager2, g2)
  assert_eq(get_animation_groups(manager2).length(), 0)
  let g3 = try! create_property_animation_group(
    manager2,
    create_node_property_animation_target(nr),
    clip,
  )
  add_animation_groups(manager2, [g3])
  // Frozen/stopped group path.
  stop_animation(g3)
  try! update_animation_manager(manager2, 100.0)
  assert_true(g3.stopped)
  // Manager options defaults.
  let bare = create_animation_manager()
  assert_eq(bare.fixed_delta_ms, 0.0)
  assert_eq(bare.animations.length(), 0)
  // Task category branch: handler returns false then matching task runs.
  let ran = Ref::{ val: 0, }
  let handled = Ref::{ val: false, }
  try! set_animation_task_category_handler(manager, "cat", fn(_m, _d) {
    handled.val
  })
  let cat_task = create_animation_task(fn(_m, _d, _t) { ran.val += 1 }, options=AnimationTaskOptions::{
    category: Some("cat"),
    dispose: None,
  })
  try! add_animation_task(manager, cat_task)
  try! update_animation_manager(manager, 0.0)
  assert_eq(ran.val, 1)
  handled.val = true
  try! update_animation_manager(manager, 0.0)
  assert_eq(ran.val, 1)
  // negative/nonfinite steps ignored, fixed_delta positive override.
  try! update_animation_manager(manager, -1.0)
  try! update_animation_manager(manager, 0.0 / 0.0)
  bare.fixed_delta_ms = 16.0
  try! update_animation_manager(bare, 0.0)
}

///|
test "builtin property target remaining fields and error branches" {
  let cam = create_arc_rotate_camera(1.0, 1.0, 5.0, { x: 0.0, y: 0.0, z: 0.0, })
  let ct = create_camera_property_animation_target(cam)
  for
    path in [
      "alpha", "beta", "radius", "fov", "nearPlane", "farPlane", "inertia", "panningInertia",
      "angularSensibility", "panningSensibility", "wheelPrecision", "inertialAlphaOffset",
      "inertialBetaOffset", "inertialRadiusOffset", "inertialPanningX", "inertialPanningY",
    ] {
    let v = if path == "beta" {
      1.1
    } else if path == "radius" {
      4.0
    } else if path == "fov" {
      0.8
    } else if path == "nearPlane" {
      0.5
    } else if path == "farPlane" {
      100.0
    } else if path == "angularSensibility" {
      500.0
    } else if path == "panningSensibility" {
      200.0
    } else if path == "wheelPrecision" {
      50.0
    } else {
      0.5
    }
    s8_write(ct, path, 1, [v])
  }
  s8_write(ct, "target.x", 1, [1.0])
  s8_write(ct, "target.y", 1, [2.0])
  s8_write(ct, "target.z", 1, [3.0])
  assert_eq(cam.target.z(), 3.0)
  let hemi = create_hemispheric_light()
  let ht = create_light_property_animation_target(Light::Hemispheric(hemi))
  s8_write(ht, "intensity", 1, [2.0])
  s8_write(ht, "diffuse", 3, [0.1, 0.2, 0.3])
  s8_write(ht, "diffuse.g", 1, [0.4])
  s8_write(ht, "diffuseColor.b", 1, [0.5])
  s8_write(ht, "specular", 3, [0.1, 0.2, 0.3])
  s8_write(ht, "specularColor.g", 1, [0.4])
  s8_write(ht, "specular.g", 1, [0.6])
  s8_write(ht, "groundColor", 3, [0.1, 0.2, 0.3])
  s8_write(ht, "groundColor.r", 1, [0.7])
  s8_write(ht, "groundColor.g", 1, [0.8])
  s8_write(ht, "direction.x", 1, [0.1])
  s8_write(ht, "direction.y", 1, [0.2])
  s8_write(ht, "direction.z", 1, [0.3])
  s8_write(ht, "position", 3, [0.0, 0.0, 0.0])
  s8_write(ht, "visible", 1, [1.0])
  assert_eq(hemi.ground_color.g, 0.8)
  let dir = create_directional_light({ x: 0.0, y: -1.0, z: 0.0, })
  let dt = create_light_property_animation_target(Light::Directional(dir))
  s8_write(dt, "intensity", 1, [1.2])
  s8_write(dt, "diffuse", 3, [0.2, 0.3, 0.4])
  s8_write(dt, "specular", 3, [0.2, 0.3, 0.4])
  s8_write(dt, "direction.x", 1, [-0.5])
  let point = create_point_light({ x: 0.0, y: 0.0, z: 0.0, })
  let pt = create_light_property_animation_target(Light::Point(point))
  s8_write(pt, "intensity", 1, [1.5])
  s8_write(pt, "diffuse", 3, [0.2, 0.3, 0.4])
  s8_write(pt, "specular", 3, [0.2, 0.3, 0.4])
  s8_write(pt, "range", 1, [4.0])
  let spot = create_spot_light(
    { x: 0.0, y: 0.0, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    1.0,
    2.0,
  )
  let st = create_light_property_animation_target(Light::Spot(spot))
  s8_write(st, "intensity", 1, [1.7])
  s8_write(st, "diffuse", 3, [0.2, 0.3, 0.4])
  s8_write(st, "specular.g", 1, [0.5])
  s8_write(st, "direction", 3, [0.0, -1.0, 0.0])
  s8_write(st, "direction.z", 1, [-0.2])
  let mut raised = false
  try {
    let _ = resolve_property_binding(st, "groundColor", 3)
  } catch {
    _ => raised = true
  }
  assert_true(raised)
  raised = false
  try {
    let _ = resolve_property_binding(pt, "direction", 3)
  } catch {
    _ => raised = true
  }
  assert_true(raised)
  raised = false
  try {
    let _ = resolve_property_binding(pt, "angle", 1)
  } catch {
    _ => raised = true
  }
  assert_true(raised)
  raised = false
  try {
    let _ = resolve_property_binding(pt, "exponent", 1)
  } catch {
    _ => raised = true
  }
  assert_true(raised)
  raised = false
  try {
    let _ = resolve_property_binding(pt, "bogus", 1)
  } catch {
    _ => raised = true
  }
  assert_true(raised)
  raised = false
  try {
    let _ = resolve_property_binding(dt, "range", 1)
  } catch {
    _ => raised = true
  }
  assert_true(raised)

  let std = @material.create_standard_material()
  let starget = create_material_property_animation_target(
    @material.Material::Standard(std),
  )
  s8_write(starget, "diffuseColor.g", 1, [0.3])
  s8_write(starget, "diffuseColor.b", 1, [0.4])
  s8_write(starget, "emissiveColor.r", 1, [0.1])
  s8_write(starget, "emissiveColor.b", 1, [0.2])
  s8_write(starget, "ambientColor.r", 1, [0.1])
  s8_write(starget, "ambientColor.g", 1, [0.2])
  s8_write(starget, "ambientColor.b", 1, [0.3])
  s8_write(starget, "specularColor.r", 1, [0.1])
  s8_write(starget, "specularColor.b", 1, [0.3])
  let pbr = @material.PbrMaterialProps::new()
  let ptarget = create_material_property_animation_target(
    @material.Material::Pbr(pbr),
  )
  s8_write(ptarget, "baseColor.r", 1, [0.1])
  s8_write(ptarget, "baseColor.g", 1, [0.2])
  s8_write(ptarget, "baseColor.b", 1, [0.3])
  s8_write(ptarget, "baseColorFactor.g", 1, [0.4])
  s8_write(ptarget, "baseColorFactor.b", 1, [0.5])
  s8_write(ptarget, "emissiveColor.r", 1, [0.1])
  s8_write(ptarget, "emissiveColor.g", 1, [0.2])
  s8_write(ptarget, "emissiveColor.b", 1, [0.3])
  s8_write(ptarget, "emissive.r", 1, [0.4])
  s8_write(ptarget, "emissive.g", 1, [0.5])
}
