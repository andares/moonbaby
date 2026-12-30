// S6 material UBO / shader edge-branch tests for features not covered by the
// upstream byte-for-byte golden cases.

///|
test "double-sided flat normal, uv2 emissive and unlit UBO branches" {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  let tex = try! @texture.create_texture_2d_from_pixels(
    device.val.unwrap(),
    None,
    1,
    1,
  )

  // Double-sided + flat normal emits the N flip.
  let flat = @material.create_pbr_material()
  flat.double_sided = true
  let flat_feats = @material.pbr_material_features(flat)
  let flat_shader = @material.compose_pbr_shader(
    flat_feats.features,
    flat_feats.features2,
    2,
    "",
    mesh_features=@material.MSH_FLAT_NORMAL,
  )
  assert_true(flat_shader.fragment_wgsl.contains("if(!frontFacing){N=-N;}"))

  // Emissive color with UV2 mask bit 8 and no UV transform samples input.uv2.
  let em = @material.create_pbr_material()
  em.emissive_texture = Some(tex)
  em._uv2_mask = Some(8)
  @material.set_pbr_emissive(em, @math.Color3::{ r: 1.0, g: 0.5, b: 0.25, })
  let em_feats = @material.pbr_material_features(em)
  let em_shader = @material.compose_pbr_shader(
    em_feats.features,
    em_feats.features2,
    2,
    "",
    mesh_features=@material.MSH_HAS_UV2,
    uv2_mask=8,
  )
  assert_true(em_shader.fragment_wgsl.contains("emissiveSampler,input.uv2)"))

  // Unlit UBO defaults to white, then honors explicit unlitColor.
  let unlit = @material.create_pbr_material()
  @material.set_pbr_unlit(unlit)
  let unlit_feats = @material.pbr_material_features(unlit)
  let unlit_shader = @material.compose_pbr_shader(
    unlit_feats.features,
    unlit_feats.features2,
    2,
    "",
  )
  let spec = unlit_shader.material_ubo_spec.unwrap()
  let data = @material.write_pbr_material_data(
    unlit,
    spec.total_bytes,
    spec.offsets,
  )
  let idx = spec.offsets.get("unlitColor").unwrap() / 4
  assert_eq(data[idx], 1.0)
  assert_eq(data[idx + 1], 1.0)
  assert_eq(data[idx + 2], 1.0)
  @material.set_pbr_unlit(unlit, unlit_color={ r: 0.5, g: 0.25, b: 0.125, })
  let unlit_feats2 = @material.pbr_material_features(unlit)
  let unlit_shader2 = @material.compose_pbr_shader(
    unlit_feats2.features,
    unlit_feats2.features2,
    2,
    "",
  )
  let spec2 = unlit_shader2.material_ubo_spec.unwrap()
  let data2 = @material.write_pbr_material_data(
    unlit,
    spec2.total_bytes,
    spec2.offsets,
  )
  let idx2 = spec2.offsets.get("unlitColor").unwrap() / 4
  assert_eq(data2[idx2], 0.5)
  assert_eq(data2[idx2 + 1], 0.25)
  assert_eq(data2[idx2 + 2], 0.125)
}

///|
fn dummy_tex_for_extra() -> @texture.Texture2D {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  try! @texture.create_texture_2d_from_pixels(device.val.unwrap(), None, 1, 1)
}

///|
test "PBR UBO writes occlusionStrength for reflectance fragment slice" {
  let props = @material.create_pbr_material()
  props.occlusion_strength = 0.35
  props.orm_texture = Some(dummy_tex_for_extra())
  let feats = @material.pbr_material_features(props)
  let shader = @material.compose_pbr_shader(
    feats.features,
    feats.features2,
    2,
    "",
  )
  let spec = shader.material_ubo_spec.unwrap()
  let data = @material.write_pbr_material_data(
    props,
    spec.total_bytes,
    spec.offsets,
  )
  let off = spec.offsets.get("occlusionStrength").unwrap() / 4
  assert_eq(data[off], 0.35)
  assert_eq(data[off + 1], 1.0)
  assert_eq(data[off + 2], 1.0)
  assert_eq(data[off + 4], 1.0)
  assert_eq(data[off + 5], 1.0)
  assert_eq(data[off + 6], 1.0)

  // Zero strength with manual UV2 occlusion mask clears occlusion sampling.
  let props0 = @material.create_pbr_material()
  props0.occlusion_strength = 0.0
  props0.occlusion_texture = Some(dummy_tex_for_extra())
  props0.occlusion_tex_coord = 0
  props0._uv2_mask = Some(32)
  let f0 = @material.pbr_material_features(props0)
  assert_eq(f0.features & @material.PBR_HAS_OCCLUSION, 0)
  assert_eq(f0.features2 & @material.PBR2_OCCL_UV_SPLIT, 0)
  let s0 = @material.compose_pbr_shader(
    f0.features,
    f0.features2,
    2,
    "",
    mesh_features=@material.MSH_HAS_UV2,
    uv2_mask=32,
  )
  assert_true(s0.fragment_wgsl.contains("var occlusion=1.0;"))
  assert_false(s0.fragment_wgsl.contains("var occlusionTexture:"))
}
