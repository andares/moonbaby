// Golden comparisons of the Standard / PBR shader composers against the
// pinned @babylonjs/lite@1.48.0 runtime output.

// Every generated Standard/PBR id must be asserted exactly once by this file.

///|
let consumed_material_golden_ids : Array[String] = []

///|
fn assert_consumed_material_ids(prefix : String) -> Unit raise {
  let expected : Array[String] = []
  for entry in @material.material_shader_goldens {
    let s5_extra = entry.id.has_prefix("std_cube_") ||
      entry.id.has_prefix("pbr_ibl_") ||
      entry.id.has_prefix("pbr_tonemap_") ||
      entry.id.has_prefix("std_thin_") ||
      entry.id.has_prefix("pbr_s6_")
    if entry.id.has_prefix(prefix) && !s5_extra {
      expected.push(entry.id)
    }
  }
  let mut consumed_count = 0
  for id in consumed_material_golden_ids {
    if id.has_prefix(prefix) {
      consumed_count += 1
      assert_true(expected.contains(id))
    }
  }
  assert_eq(consumed_count, expected.length())
  for id in expected {
    let mut count = 0
    for consumed in consumed_material_golden_ids {
      if consumed == id {
        count += 1
      }
    }
    assert_eq(count, 1)
  }
}

///|
fn assert_consumed_s6_ids(prefix : String) -> Unit raise {
  for entry in @material.material_shader_goldens {
    if entry.id.has_prefix(prefix) {
      let mut count = 0
      for consumed in consumed_material_golden_ids {
        if consumed == entry.id {
          count += 1
        }
      }
      assert_eq(count, 1)
    }
  }
}

///|
fn find_material_golden(id : String) -> @shader.ShaderGolden {
  for entry in @material.material_shader_goldens {
    if entry.id == id {
      return entry
    }
  }
  abort("missing material golden: " + id)
}

///|
fn assert_material_golden(
  id : String,
  composed : @shader.ComposedShader,
) -> Unit raise {
  consumed_material_golden_ids.push(id)
  let actual = @shader.golden_of_composed(id, composed)
  let expected = find_material_golden(id)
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
fn compose_std_case(
  features : Int32,
  uv_transform : Bool,
  lights : Int32,
) -> @shader.ComposedShader {
  let fragments = if uv_transform {
    [@material.standard_uv_transform_fragment(features)]
  } else {
    []
  }
  @material.compose_standard_shader(features, fragments~, max_lights=lights)
}

///|
test "Standard shader goldens match upstream byte-for-byte" {
  assert_material_golden("std_plain", compose_std_case(0, false, 16))
  assert_material_golden(
    "std_unlit",
    compose_std_case(@material.STD_DISABLE_LIGHTING, false, 16),
  )
  assert_material_golden(
    "std_diffuse",
    compose_std_case(@material.STD_HAS_DIFFUSE_TEXTURE, false, 16),
  )
  assert_material_golden(
    "std_diffuse_unlit",
    compose_std_case(
      @material.STD_HAS_DIFFUSE_TEXTURE | @material.STD_DISABLE_LIGHTING,
      false,
      16,
    ),
  )
  assert_material_golden(
    "std_diffuse_nocull",
    compose_std_case(
      @material.STD_HAS_DIFFUSE_TEXTURE | @material.STD_DOUBLE_SIDED,
      false,
      16,
    ),
  )
  assert_material_golden(
    "std_diffuse_alpha",
    compose_std_case(
      @material.STD_HAS_DIFFUSE_TEXTURE | @material.STD_MATERIAL_ALPHA_BLEND,
      false,
      16,
    ),
  )
  assert_material_golden(
    "std_diffuse_uvtx",
    compose_std_case(
      @material.STD_HAS_DIFFUSE_TEXTURE | @material.STD_HAS_UV_TRANSFORM,
      true,
      16,
    ),
  )
  assert_material_golden(
    "std_diffuse_uvtx_alpha",
    compose_std_case(
      @material.STD_HAS_DIFFUSE_TEXTURE |
      @material.STD_HAS_UV_TRANSFORM |
      @material.STD_MATERIAL_ALPHA_BLEND,
      true,
      16,
    ),
  )
  assert_material_golden("std_plain_lights20", compose_std_case(0, false, 20))
  assert_material_golden(
    "std_diffuse_uvtx_nocull_alpha_lights20",
    compose_std_case(
      @material.STD_HAS_DIFFUSE_TEXTURE |
      @material.STD_HAS_UV_TRANSFORM |
      @material.STD_DOUBLE_SIDED |
      @material.STD_MATERIAL_ALPHA_BLEND,
      true,
      20,
    ),
  )
  assert_consumed_material_ids("std_")
}

///|
fn pbr_props() -> @material.PbrMaterialProps {
  @material.create_pbr_material()
}

///|
fn pbr_check(
  id : String,
  props : @material.PbrMaterialProps,
  light_mode : Int32,
  single_type : String,
  lights : Int32,
) -> Unit raise {
  let features = @material.pbr_material_features(props)
  let composed = @material.compose_pbr_shader(
    features.features,
    features.features2,
    light_mode,
    single_type,
    max_lights=lights,
  )
  assert_material_golden(id, composed)
}

///|
fn pbr_emit(props : @material.PbrMaterialProps) -> Unit {
  @material.set_pbr_emissive(props, { r: 0.25, g: 0.5, b: 0.75, })
}

///|
fn pbr_cut(props : @material.PbrMaterialProps, cutoff : Double) -> Unit {
  @material.set_pbr_alpha_cutoff(props, cutoff)
}

///|
fn pbr_enable_uv(props : @material.PbrMaterialProps) -> Unit {
  let _ = @material.enable_material_uv_transform(@material.Material::Pbr(props))
}

///|
test "PBR shader goldens match upstream byte-for-byte" {
  let base = pbr_props()
  pbr_check("pbr_factor_nolight", base, 0, "", 16)
  pbr_check("pbr_factor_directional", pbr_props(), 1, "directional", 16)
  pbr_check("pbr_factor_hemispheric", pbr_props(), 1, "hemispheric", 16)
  pbr_check("pbr_factor_point", pbr_props(), 1, "point", 16)
  pbr_check("pbr_factor_spot", pbr_props(), 1, "spot", 16)
  pbr_check("pbr_multi", pbr_props(), 2, "", 16)

  let factor = pbr_props()
  factor.base_color_factor = Some({ r: 0.8, g: 0.6, b: 0.4, a: 1.0, })
  pbr_check("pbr_basecolor_factor", factor, 2, "", 16)

  let base_orm = pbr_props()
  base_orm.base_color_texture = Some(dummy_texture())
  base_orm.orm_texture = Some(dummy_texture())
  pbr_check("pbr_textures_base_orm", base_orm, 2, "", 16)

  let base_only = pbr_props()
  base_only.base_color_texture = Some(dummy_texture())
  pbr_check("pbr_texture_base_only", base_only, 1, "directional", 16)

  let orm_only = pbr_props()
  orm_only.orm_texture = Some(dummy_texture())
  pbr_check("pbr_texture_orm_only", orm_only, 1, "point", 16)

  let normal = pbr_props()
  normal.normal_texture = Some(dummy_texture())
  pbr_check("pbr_normal", normal, 2, "", 16)

  let all_tex = pbr_props()
  all_tex.base_color_texture = Some(dummy_texture())
  all_tex.orm_texture = Some(dummy_texture())
  all_tex.normal_texture = Some(dummy_texture())
  all_tex.emissive_texture = Some(dummy_texture())
  pbr_check("pbr_all_base_textures", all_tex, 2, "", 16)

  let emissive_color = pbr_props()
  pbr_emit(emissive_color)
  pbr_check("pbr_emissive_color", emissive_color, 2, "", 16)

  let emissive_tex = pbr_props()
  emissive_tex.emissive_texture = Some(dummy_texture())
  pbr_check("pbr_emissive_texture", emissive_tex, 2, "", 16)

  let emissive_both = pbr_props()
  emissive_both.emissive_texture = Some(dummy_texture())
  pbr_emit(emissive_both)
  pbr_check("pbr_emissive_both", emissive_both, 2, "", 16)

  let alpha_test = pbr_props()
  pbr_cut(alpha_test, 0.5)
  pbr_check("pbr_alpha_test", alpha_test, 2, "", 16)

  let alpha_blend = pbr_props()
  alpha_blend.alpha = 0.5
  alpha_blend.alpha_blend = true
  pbr_check("pbr_alpha_blend", alpha_blend, 2, "", 16)

  let alpha_auto = pbr_props()
  alpha_auto.alpha = 0.5
  pbr_check("pbr_alpha_auto_blend", alpha_auto, 2, "", 16)

  let alpha_both = pbr_props()
  alpha_both.alpha = 0.5
  alpha_both.alpha_blend = true
  pbr_cut(alpha_both, 0.3)
  pbr_check("pbr_alpha_blend_and_cutoff", alpha_both, 2, "", 16)

  let double_sided = pbr_props()
  double_sided.double_sided = true
  pbr_check("pbr_double_sided", double_sided, 2, "", 16)

  let uv = pbr_props()
  uv.base_color_texture = Some(dummy_texture())
  pbr_enable_uv(uv)
  pbr_check("pbr_uv_transform", uv, 2, "", 16)

  let uv_emissive = pbr_props()
  uv_emissive.base_color_texture = Some(dummy_texture())
  uv_emissive.emissive_texture = Some(dummy_texture())
  pbr_enable_uv(uv_emissive)
  pbr_check("pbr_uv_transform_emissive", uv_emissive, 2, "", 16)

  let combined = pbr_props()
  combined.double_sided = true
  combined.base_color_factor = Some({ r: 0.9, g: 0.8, b: 0.7, a: 1.0, })
  combined.base_color_texture = Some(dummy_texture())
  combined.orm_texture = Some(dummy_texture())
  combined.normal_texture = Some(dummy_texture())
  combined.emissive_texture = Some(dummy_texture())
  pbr_emit(combined)
  pbr_cut(combined, 0.45)
  pbr_enable_uv(combined)
  pbr_check("pbr_combined", combined, 2, "", 16)

  pbr_check("pbr_multi_lights20", pbr_props(), 2, "", 20)
  assert_consumed_material_ids("pbr_")
}

///|
fn dummy_texture() -> @texture.Texture2D {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  try! @texture.create_texture_2d_from_pixels(device.val.unwrap(), None, 1, 1)
}

///|
fn s6_pbr_check(
  id : String,
  props : @material.PbrMaterialProps,
  light_mode : Int32,
  mesh_features : Int32,
  uv2_mask : Int32,
  scene_features : Int32,
) -> Unit raise {
  let features = @material.pbr_material_features(props)
  let composed = @material.compose_pbr_shader(
    features.features,
    features.features2,
    light_mode,
    "",
    mesh_features~,
    uv2_mask~,
    scene_features~,
  )
  assert_material_golden(id, composed)
}

///|
test "S6 material mesh-feature goldens match upstream byte-for-byte" {
  let vc = pbr_props()
  s6_pbr_check(
    "pbr_s6_vertex_color",
    vc,
    2,
    @material.MSH_HAS_VERTEX_COLOR,
    0,
    0,
  )

  let flat = pbr_props()
  s6_pbr_check("pbr_s6_flat_normal", flat, 2, @material.MSH_FLAT_NORMAL, 0, 0)

  let tan = pbr_props()
  tan.normal_texture = Some(dummy_texture())
  s6_pbr_check(
    "pbr_s6_tangent_normal",
    tan,
    2,
    @material.MSH_HAS_TANGENTS,
    0,
    0,
  )

  let uv2 = pbr_props()
  uv2._uv2_mask = Some(32)
  uv2.occlusion_tex_coord = 1
  s6_pbr_check("pbr_s6_uv2_occlusion", uv2, 2, @material.MSH_HAS_UV2, 32, 0)

  let uv2color = pbr_props()
  uv2color._uv2_mask = Some(1)
  uv2color.base_color_texture = Some(dummy_texture())
  s6_pbr_check(
    "pbr_s6_uv2_basecolor_color",
    uv2color,
    2,
    @material.MSH_HAS_UV2 | @material.MSH_HAS_VERTEX_COLOR,
    1,
    0,
  )

  let occl = pbr_props()
  occl.base_color_texture = Some(dummy_texture())
  occl.occlusion_texture = Some(dummy_texture())
  occl.occlusion_tex_coord = 0
  let _ = @material.enable_material_uv_transform(@material.Material::Pbr(occl))
  s6_pbr_check("pbr_s6_occl_split", occl, 2, 0, 0, 0)

  let occ_mr_uv2 = pbr_props()
  occ_mr_uv2.occlusion_texture = Some(dummy_texture())
  occ_mr_uv2.occlusion_tex_coord = 0
  occ_mr_uv2._uv2_mask = Some(2)
  s6_pbr_check(
    "pbr_s6_occlusion_uv0_mr_uv2",
    occ_mr_uv2,
    2,
    @material.MSH_HAS_UV2,
    2,
    0,
  )

  let aa = pbr_props()
  aa.enable_specular_aa = true
  s6_pbr_check("pbr_s6_specular_aa", aa, 2, 0, 0, 0)

  let unlit = pbr_props()
  @material.set_pbr_unlit(unlit)
  s6_pbr_check("pbr_s6_unlit", unlit, 2, 0, 0, 0)
  @material.set_pbr_unlit(unlit, unlit_color={ r: 0.5, g: 0.25, b: 0.125, })
  s6_pbr_check("pbr_s6_unlit_ibl", unlit, 2, 0, 0, @material.PBR_HAS_ENV)

  let thin = pbr_props()
  s6_pbr_check(
    "pbr_s6_thin_matrix",
    thin,
    2,
    @material.MSH_HAS_THIN_INSTANCES,
    0,
    0,
  )
  let thin_color = pbr_props()
  s6_pbr_check(
    "pbr_s6_thin_color",
    thin_color,
    2,
    @material.MSH_HAS_THIN_INSTANCES | @material.MSH_HAS_INSTANCE_COLOR,
    0,
    0,
  )
  let thin_tan = pbr_props()
  thin_tan.normal_texture = Some(dummy_texture())
  s6_pbr_check(
    "pbr_s6_thin_tangent_cotangent",
    thin_tan,
    2,
    @material.MSH_HAS_THIN_INSTANCES | @material.MSH_HAS_TANGENTS,
    0,
    0,
  )

  let ns = pbr_props()
  ns.normal_texture = Some(dummy_texture())
  ns.normal_texture_scale = 0.5
  s6_pbr_check("pbr_s6_normal_scale_only", ns, 2, 0, 0, 0)

  let occ_strength = pbr_props()
  occ_strength.orm_texture = Some(dummy_texture())
  occ_strength.occlusion_strength = 0.4
  s6_pbr_check("pbr_s6_occlusion_strength", occ_strength, 2, 0, 0, 0)
  s6_pbr_check(
    "pbr_s6_occlusion_strength_ibl",
    occ_strength,
    2,
    0,
    0,
    @material.PBR_HAS_ENV,
  )

  let occ_uv2 = pbr_props()
  occ_uv2.occlusion_strength = 0.5
  occ_uv2.occlusion_tex_coord = 1
  occ_uv2._uv2_mask = Some(32)
  let occ_strength_uv0_mr_uv2 = pbr_props()
  occ_strength_uv0_mr_uv2.occlusion_texture = Some(dummy_texture())
  occ_strength_uv0_mr_uv2.occlusion_tex_coord = 0
  occ_strength_uv0_mr_uv2.occlusion_strength = 0.6
  occ_strength_uv0_mr_uv2._uv2_mask = Some(2)
  s6_pbr_check(
    "pbr_s6_occlusion_strength_uv0_mr_uv2",
    occ_strength_uv0_mr_uv2,
    2,
    @material.MSH_HAS_UV2,
    2,
    0,
  )

  s6_pbr_check(
    "pbr_s6_occlusion_strength_uv2",
    occ_uv2,
    2,
    @material.MSH_HAS_UV2,
    32,
    0,
  )

  let occ_uv2_tx = pbr_props()
  occ_uv2_tx.occlusion_tex_coord = 1
  occ_uv2_tx._uv2_mask = Some(32)
  let _ = @material.enable_material_uv_transform(
    @material.Material::Pbr(occ_uv2_tx),
  )
  s6_pbr_check(
    "pbr_s6_uv2_occlusion_tx",
    occ_uv2_tx,
    2,
    @material.MSH_HAS_UV2,
    32,
    0,
  )

  let occ_strength_uv2_tx = pbr_props()
  occ_strength_uv2_tx.occlusion_strength = 0.55
  occ_strength_uv2_tx.occlusion_tex_coord = 1
  occ_strength_uv2_tx._uv2_mask = Some(32)
  let _ = @material.enable_material_uv_transform(
    @material.Material::Pbr(occ_strength_uv2_tx),
  )
  s6_pbr_check(
    "pbr_s6_occlusion_strength_uv2_tx",
    occ_strength_uv2_tx,
    2,
    @material.MSH_HAS_UV2,
    32,
    0,
  )
  let occ_split = pbr_props()
  occ_split.occlusion_texture = Some(dummy_texture())
  occ_split.occlusion_tex_coord = 0
  occ_split.occlusion_strength = 0.6
  let _ = @material.enable_material_uv_transform(
    @material.Material::Pbr(occ_split),
  )
  s6_pbr_check("pbr_s6_occlusion_strength_split", occ_split, 2, 0, 0, 0)
  assert_consumed_s6_ids("pbr_s6_")
}

///|
test "S6 Standard thin-instance goldens match upstream byte-for-byte" {
  let matrix = @material.compose_standard_shader(
    0,
    mesh_features=@material.MSH_HAS_THIN_INSTANCES,
  )
  assert_material_golden("std_thin_matrix", matrix)
  let color = @material.compose_standard_shader(
    0,
    mesh_features=@material.MSH_HAS_THIN_INSTANCES |
      @material.MSH_HAS_INSTANCE_COLOR,
  )
  assert_material_golden("std_thin_color", color)
  assert_consumed_s6_ids("std_thin_")
}
