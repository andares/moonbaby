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
      entry.id.has_prefix("pbr_tonemap_")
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
