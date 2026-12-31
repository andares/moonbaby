// Byte-for-byte consumption of pinned S8 material WGSL goldens (PBR + Standard,
// skeleton/morph/caster) and morph patch negative coverage.

///|
let s8_consumed_material_ids : Array[String] = []

///|
fn s8_find_material_golden(id : String) -> @shader.ShaderGolden {
  for entry in material_shader_goldens {
    if entry.id == id {
      return entry
    }
  }
  abort("missing material golden: " + id)
}

///|
fn s8_assert_material_golden(
  id : String,
  composed : @shader.ComposedShader,
) -> Unit raise {
  s8_consumed_material_ids.push(id)
  let actual = @shader.golden_of_composed(id, composed)
  let expected = s8_find_material_golden(id)
  assert_eq(actual.vertex_wgsl, expected.vertex_wgsl)
  assert_eq(actual.fragment_wgsl, expected.fragment_wgsl)
  assert_eq(actual.fragment_key, expected.fragment_key)
  assert_eq(actual.mesh_bgl, expected.mesh_bgl)
  assert_eq(actual.shadow_bgl, expected.shadow_bgl)
  assert_eq(actual.vertex_layouts, expected.vertex_layouts)
  assert_eq(actual.mesh_ubo_total, expected.mesh_ubo_total)
  assert_eq(actual.mesh_ubo_body, expected.mesh_ubo_body)
  assert_eq(actual.mesh_ubo_offsets, expected.mesh_ubo_offsets)
  assert_eq(actual.material_ubo_present, expected.material_ubo_present)
  assert_eq(actual.material_ubo_total, expected.material_ubo_total)
  assert_eq(actual.material_ubo_body, expected.material_ubo_body)
  assert_eq(actual.material_ubo_offsets, expected.material_ubo_offsets)
}

///|
test "S8 morph and skeleton material WGSL/BGL/layout goldens match upstream byte-for-byte" {
  s8_consumed_material_ids.clear()
  // PBR features from pinned _computePbrMaterialFeatures (32768 = occlusion feature).
  let pf_base = 32768
  let pf_normal = 32769
  let mf_sk = MSH_HAS_SKELETON
  let mf_morph = MSH_HAS_MORPH_TARGETS
  s8_assert_material_golden(
    "s8pbr_sk4",
    compose_pbr_shader(pf_base, 0, 0, "", mesh_features=mf_sk, max_lights=16),
  )
  s8_assert_material_golden(
    "s8pbr_sk8",
    compose_pbr_shader(
      pf_base,
      0,
      0,
      "",
      mesh_features=mf_sk | MSH_HAS_SKELETON_8,
      max_lights=16,
    ),
  )
  s8_assert_material_golden(
    "s8pbr_morph",
    compose_pbr_shader(pf_base, 0, 0, "", mesh_features=mf_morph, max_lights=16),
  )
  s8_assert_material_golden(
    "s8pbr_morph_sk8_multi",
    compose_pbr_shader(
      pf_base,
      0,
      2,
      "",
      mesh_features=mf_sk | MSH_HAS_SKELETON_8 | mf_morph,
      max_lights=16,
    ),
  )
  s8_assert_material_golden(
    "s8pbr_morph_sk4_tangent_multi",
    compose_pbr_shader(
      pf_normal,
      0,
      2,
      "",
      mesh_features=MSH_HAS_TANGENTS | mf_sk | mf_morph,
      max_lights=16,
    ),
  )
  s8_assert_material_golden(
    "s8pbr_morph_sk4_cotangent_dir",
    compose_pbr_shader(
      pf_normal,
      0,
      1,
      "directional",
      mesh_features=mf_sk | mf_morph,
      max_lights=16,
    ),
  )
  s8_assert_material_golden(
    "s8pbr_caster_nc_morph_sk4",
    compose_pbr_shader(
      pf_base,
      PBR2_NO_COLOR_OUTPUT,
      0,
      "",
      mesh_features=mf_sk | mf_morph,
      max_lights=16,
    ),
  )
  s8_assert_material_golden(
    "s8pbr_caster_esm_sk8_morph",
    compose_pbr_shader(
      pf_base,
      PBR2_ESM_SHADOW_OUTPUT,
      0,
      "",
      mesh_features=mf_sk | MSH_HAS_SKELETON_8 | mf_morph,
      max_lights=16,
    ),
  )

  // Standard via deterministic internal opt-in flag (no global state race).
  let std_sk4_f = 1 << 26
  let std_sk8_f = (1 << 26) | (1 << 27)
  s8_assert_material_golden(
    "s8std_sk4_disabled",
    compose_standard_internal(0, None, None, Some(mf_sk), None, None, false),
  )
  s8_assert_material_golden(
    "s8std_sk4_enabled",
    compose_standard_internal(
      std_sk4_f,
      None,
      None,
      Some(mf_sk),
      None,
      None,
      true,
    ),
  )
  s8_assert_material_golden(
    "s8std_sk8_enabled",
    compose_standard_internal(
      std_sk8_f,
      None,
      None,
      Some(mf_sk | MSH_HAS_SKELETON_8),
      None,
      None,
      true,
    ),
  )
  s8_assert_material_golden(
    "s8std_morph_enabled",
    compose_standard_internal(0, None, None, Some(mf_morph), None, None, true),
  )
  s8_assert_material_golden(
    "s8std_morph_sk8_enabled",
    compose_standard_internal(
      std_sk8_f,
      None,
      None,
      Some(mf_sk | MSH_HAS_SKELETON_8 | mf_morph),
      None,
      None,
      true,
    ),
  )
  s8_assert_material_golden(
    "s8std_sk4_thin_guard",
    compose_standard_internal(
      0,
      None,
      None,
      Some(mf_sk | MSH_HAS_THIN_INSTANCES),
      None,
      None,
      true,
    ),
  )
  s8_assert_material_golden(
    "s8std_caster_nc_morph_sk4",
    compose_standard_internal(
      STD_NO_COLOR_OUTPUT | std_sk4_f,
      None,
      None,
      Some(mf_sk | mf_morph),
      None,
      None,
      true,
    ),
  )
  s8_assert_material_golden(
    "s8std_caster_esm_sk8_morph",
    compose_standard_internal(
      STD_ESM_SHADOW_OUTPUT | std_sk8_f,
      None,
      None,
      Some(mf_sk | MSH_HAS_SKELETON_8 | mf_morph),
      None,
      None,
      true,
    ),
  )

  let mut expected_count = 0
  for entry in material_shader_goldens {
    if entry.id.has_prefix("s8pbr_") || entry.id.has_prefix("s8std_") {
      expected_count += 1
      assert_eq(
        s8_consumed_material_ids.filter(fn(x) { x == entry.id }).length(),
        1,
      )
    }
  }
  assert_eq(expected_count, 16)
  assert_eq(s8_consumed_material_ids.length(), expected_count)
}

///|
test "morph storage patch fails on non-placeholder shader and skeleton codes exact" {
  // Negative branch of morph_patch_storage_impl: plain Standard has no morph placeholders.
  let plain = compose_standard_shader(0)
  assert_true(morph_patch_storage_impl(plain) is None)
  assert_eq(
    skeleton_bone_influence_code(false, "boneSampler", "influence"),
    "var influence:mat4x4<f32> =readMatrixFromRawSampler(boneSampler,f32(joints[0]))*weights[0];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints[1]))*weights[1];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints[2]))*weights[2];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints[3]))*weights[3];",
  )
  assert_eq(
    skeleton_skinning_code(true, "mesh.world"),
    skeleton_bone_influence_code(false, "boneSampler", "influence") +
    " influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints1[0]))*weights1[0];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints1[1]))*weights1[1];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints1[2]))*weights1[2];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints1[3]))*weights1[3]; finalWorld= mesh.world *influence;",
  )
}
