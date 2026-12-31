// S8 morph/skeleton shader assembly tests.

///|
test "morph and skeleton fragments compose into PBR and Standard shaders" {
  let morph = @material.create_morph_fragment()
  assert_eq(morph.id, "morph")
  assert_true(
    morph.vertex_slots.unwrap().get("VR").unwrap().contains("morphedPos"),
  )
  assert_eq(morph.vertex_bindings.unwrap().length(), 2)
  let skel4 = @material.create_skeleton_fragment(false, false)
  let skel8 = @material.create_skeleton_fragment(true, true)
  assert_eq(skel8.id, "std-skeleton")
  assert_eq(skel4.vertex_attributes.unwrap().length(), 2)
  assert_eq(skel8.vertex_attributes.unwrap().length(), 4)
  assert_true(
    skel8.vertex_slots.unwrap().get("VW").unwrap().contains("joints1"),
  )
  assert_eq(skel4.vertex_bindings.unwrap().length(), 1)
  assert_eq(skel8.bindings.unwrap().length(), 1)

  let pbr = @material.compose_pbr_shader(
    0,
    0,
    0,
    "",
    mesh_features=@material.MSH_HAS_MORPH_TARGETS |
      @material.MSH_HAS_SKELETON |
      @material.MSH_HAS_SKELETON_8,
  )
  assert_true(pbr.vertex_wgsl.contains("morph.count"))
  assert_true(pbr.vertex_wgsl.contains("morphedPos"))
  assert_true(pbr.vertex_wgsl.contains("joints1"))
  assert_true(pbr.vertex_wgsl.contains("@builtin(vertex_index)"))
  assert_true(pbr.mesh_bgl_descriptor.entries.length() >= 4)
  assert_true(pbr.fragment_wgsl.contains("morphedNorm") == false)

  let std_morph = @material.compose_standard_shader(
    0,
    mesh_features=@material.MSH_HAS_MORPH_TARGETS,
  )
  assert_true(std_morph.vertex_wgsl.contains("morphedPos"))
  assert_true(std_morph.vertex_wgsl.contains("finalWorld=mesh.world"))
  assert_false(@material.standard_skeleton_is_enabled())
  let std_no_skel = @material.compose_standard_shader(
    0,
    mesh_features=@material.MSH_HAS_SKELETON,
  )
  assert_false(std_no_skel.vertex_wgsl.contains("boneSampler"))
  @material.enable_standard_skeleton()
  assert_true(@material.standard_skeleton_is_enabled())
  let std_skel = @material.compose_standard_shader(
    0,
    mesh_features=@material.MSH_HAS_SKELETON | @material.MSH_HAS_SKELETON_8,
  )
  assert_true(std_skel.vertex_wgsl.contains("boneSampler"))
  assert_true(std_skel.vertex_wgsl.contains("joints1"))
  // Skeleton + thin instances is guarded: no skeleton fragment on Standard.
  let std_thin = @material.compose_standard_shader(
    0,
    mesh_features=@material.MSH_HAS_SKELETON | @material.MSH_HAS_THIN_INSTANCES,
  )
  assert_false(std_thin.vertex_wgsl.contains("boneSampler"))
}
