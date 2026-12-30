// S5 IBL, tone-mapping and Standard cube reflection shader goldens.

///|
let s5_consumed : Array[String] = []

///|
fn s5_check_consumed(expected_ids : Array[String]) -> Unit raise {
  for id in expected_ids {
    let mut n = 0
    for got in s5_consumed {
      if got == id {
        n += 1
      }
    }
    assert_eq(n, 1, msg="golden consumed count for " + id)
  }
}

///|
fn s5_find_golden(id : String) -> @shader.ShaderGolden {
  for entry in @material.material_shader_goldens {
    if entry.id == id {
      return entry
    }
  }
  abort("missing s5 material golden: " + id)
}

///|
fn s5_assert_golden(
  id : String,
  composed : @shader.ComposedShader,
) -> Unit raise {
  s5_consumed.push(id)
  let actual = @shader.golden_of_composed(id, composed)
  let expected = s5_find_golden(id)
  assert_eq(actual.vertex_wgsl, expected.vertex_wgsl, msg=id + " vertex")
  assert_eq(actual.fragment_wgsl, expected.fragment_wgsl, msg=id + " fragment")
  assert_eq(
    actual.fragment_key,
    expected.fragment_key,
    msg=id + " fragment_key",
  )
  assert_eq(actual.mesh_bgl, expected.mesh_bgl, msg=id + " bgl")
  assert_eq(actual.vertex_layouts, expected.vertex_layouts, msg=id + " vb")
  assert_eq(actual.mesh_ubo_total, expected.mesh_ubo_total)
  assert_eq(actual.material_ubo_total, expected.material_ubo_total)
  assert_eq(actual.material_ubo_offsets, expected.material_ubo_offsets)
}

///|
fn std_s5(features : Int32, uv_tx : Bool) -> @shader.ComposedShader {
  if uv_tx {
    @material.compose_standard_shader(features, fragments=[
      @material.standard_uv_transform_fragment(features),
    ])
  } else {
    @material.compose_standard_shader(features)
  }
}

///|
test "Standard cube reflection shader goldens match upstream byte-for-byte" {
  let c = @material.STD_HAS_CUBE_REFLECTION
  let d = @material.STD_HAS_DIFFUSE_TEXTURE
  let uv = @material.STD_HAS_UV_TRANSFORM
  s5_assert_golden("std_cube_only", std_s5(c, false))
  s5_assert_golden("std_cube_diffuse", std_s5(c | d, false))
  s5_assert_golden("std_cube_uvtx_only", std_s5(c | uv, true))
  s5_assert_golden("std_cube_diffuse_uvtx", std_s5(c | d | uv, true))
  s5_assert_golden(
    "std_cube_unlit",
    std_s5(c | @material.STD_DISABLE_LIGHTING, false),
  )
  // Explicit fragments=Some([]) branch also works.
  let empty_frags : Array[@shader.ShaderFragment] = []
  let direct = @material.compose_standard_shader(c, fragments=empty_frags)
  assert_eq(direct.fragment_key, s5_find_golden("std_cube_only").fragment_key)
  s5_check_consumed([
    "std_cube_only", "std_cube_diffuse", "std_cube_uvtx_only", "std_cube_diffuse_uvtx",
    "std_cube_unlit",
  ])
}

///|
fn pbr_ibl_run(
  id : String,
  props : @material.PbrMaterialProps,
  light_mode : Int32,
  single_type : String,
  scene_features : Int32,
) -> Unit raise {
  let features = @material.pbr_material_features(props)
  let composed = @material.compose_pbr_shader(
    features.features,
    features.features2,
    light_mode,
    single_type,
    scene_features~,
  )
  s5_assert_golden(id, composed)
}

///|
test "PBR IBL and tone mapping shader goldens match upstream byte-for-byte" {
  let env = @material.PBR_HAS_ENV
  let tm = @material.PBR_HAS_TONEMAP
  pbr_ibl_run("pbr_ibl_nolight", s5_pbr_props(), 0, "", env)

  pbr_ibl_run("pbr_ibl_multi", s5_pbr_props(), 2, "", env)
  pbr_ibl_run("pbr_ibl_directional", s5_pbr_props(), 1, "directional", env)

  let norm = s5_pbr_props()
  norm.normal_texture = Some(s5_dummy_texture())
  pbr_ibl_run("pbr_ibl_normal", norm, 2, "", env)

  let norm_em = s5_pbr_props()
  norm_em.normal_texture = Some(s5_dummy_texture())
  norm_em.emissive_texture = Some(s5_dummy_texture())
  @material.set_pbr_emissive(norm_em, { r: 0.25, g: 0.5, b: 0.75, })
  pbr_ibl_run("pbr_ibl_normal_emissive", norm_em, 2, "", env)

  let ab = s5_pbr_props()
  ab.alpha = 0.5
  ab.alpha_blend = true
  pbr_ibl_run("pbr_ibl_alpha_blend", ab, 2, "", env)

  let aa = s5_pbr_props()
  aa.alpha = 0.4
  pbr_ibl_run("pbr_ibl_alpha_auto", aa, 2, "", env)

  let cut = s5_pbr_props()
  @material.set_pbr_alpha_cutoff(cut, 0.5)
  pbr_ibl_run("pbr_ibl_alpha_test", cut, 2, "", env)

  let uv = s5_pbr_props()
  uv.base_color_texture = Some(s5_dummy_texture())
  ignore(@material.enable_material_uv_transform(@material.Material::Pbr(uv)))
  pbr_ibl_run("pbr_ibl_uv_transform", uv, 2, "", env)

  let ds = s5_pbr_props()
  ds.double_sided = true
  pbr_ibl_run("pbr_ibl_double_sided", ds, 2, "", env)

  pbr_ibl_run("pbr_tonemap_only_no_ibl", s5_pbr_props(), 2, "", tm)
  pbr_ibl_run("pbr_ibl_tonemap", s5_pbr_props(), 2, "", env | tm)

  let ab_tm = s5_pbr_props()
  ab_tm.alpha = 0.5
  ab_tm.alpha_blend = true
  pbr_ibl_run("pbr_ibl_tonemap_alpha_blend", ab_tm, 2, "", env | tm)

  let comb = s5_pbr_props()
  comb.alpha = 0.8
  comb.alpha_blend = true
  comb.double_sided = true
  comb.base_color_factor = Some({ r: 0.9, g: 0.8, b: 0.7, a: 1.0, })
  comb.base_color_texture = Some(s5_dummy_texture())
  comb.orm_texture = Some(s5_dummy_texture())
  comb.normal_texture = Some(s5_dummy_texture())
  comb.emissive_texture = Some(s5_dummy_texture())
  @material.set_pbr_emissive(comb, { r: 0.25, g: 0.5, b: 0.75, })
  @material.set_pbr_alpha_cutoff(comb, 0.3)
  ignore(@material.enable_material_uv_transform(@material.Material::Pbr(comb)))
  pbr_ibl_run("pbr_ibl_tonemap_combined", comb, 2, "", env | tm)
  let f20 = @material.pbr_material_features(s5_pbr_props())
  let c20 = @material.compose_pbr_shader(
    f20.features,
    f20.features2,
    2,
    "",
    max_lights=20,
    scene_features=env,
  )
  s5_assert_golden("pbr_ibl_lights20", c20)
  s5_check_consumed([
    "pbr_ibl_nolight", "pbr_ibl_multi", "pbr_ibl_directional", "pbr_ibl_normal",
    "pbr_ibl_normal_emissive", "pbr_ibl_alpha_blend", "pbr_ibl_alpha_auto", "pbr_ibl_alpha_test",
    "pbr_ibl_uv_transform", "pbr_ibl_double_sided", "pbr_tonemap_only_no_ibl", "pbr_ibl_tonemap",
    "pbr_ibl_tonemap_alpha_blend", "pbr_ibl_tonemap_combined", "pbr_ibl_lights20",
  ])
}

///|
test "Standard cube reflection setter, getter and reflection_level UBO" {
  let props = @material.create_standard_material()
  assert_true(@material.get_standard_reflection_cube_texture(props) is None)
  let d0 = @material.write_std_material_data(props)
  assert_eq(d0[20], 1.0)
  props.reflection_level = 0.6
  assert_eq(@material.write_std_material_data(props)[20], 0.6)
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  let dev = device.val.unwrap()
  let src = dev.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(4, 4, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
    ),
  )
  let cube = @texture.cube_texture_from_parts(
    src,
    src.create_view(),
    @texture.get_trilinear_sampler(dev),
    4,
    4,
    1,
    @gpu.TextureFormat::Rgba8Unorm,
    @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
  )
  @material.set_standard_reflection_cube_texture(props, cube~)
  assert_true(@material.get_standard_reflection_cube_texture(props) is Some(_))
  assert_true(
    (
      @material.standard_material_features(props).features &
      @material.STD_HAS_CUBE_REFLECTION
    ) !=
    0,
  )
  @material.set_standard_reflection_cube_texture(props)
  assert_true(@material.get_standard_reflection_cube_texture(props) is None)
}

///|
fn s5_pbr_props() -> @material.PbrMaterialProps {
  @material.create_pbr_material()
}

///|
fn s5_dummy_texture() -> @texture.Texture2D {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  try! @texture.create_texture_2d_from_pixels(device.val.unwrap(), None, 1, 1)
}
