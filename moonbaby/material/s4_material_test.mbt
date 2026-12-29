// Tests for the S4 material props, feature bits, UBO writers and helpers.

///|
fn near(a : Double, b : Double) -> Bool {
  (a - b).abs() < 1.0e-9
}

///|
fn dummy_tex() -> @texture.Texture2D {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  try! @texture.create_texture_2d_from_pixels(device.val.unwrap(), None, 1, 1)
}

///|
test "material guards, family, dirty version, equality and accessors" {
  let std_props = @material.create_standard_material()
  let std_mat = @material.Material::Standard(std_props)
  let pbr_props = @material.create_pbr_material()
  let pbr_mat = @material.Material::Pbr(pbr_props)
  assert_true(@material.is_standard_material(std_mat))
  assert_false(@material.is_pbr_material(std_mat))
  assert_true(@material.is_pbr_material(pbr_mat))
  assert_false(@material.is_standard_material(pbr_mat))
  assert_eq(@material.get_material_family(std_mat), Some("standard"))
  assert_eq(@material.get_material_family(pbr_mat), Some("pbr"))
  assert_true(@material.materials_equal(std_mat, std_mat))
  assert_true(@material.materials_equal(pbr_mat, pbr_mat))
  assert_false(@material.materials_equal(std_mat, pbr_mat))
  assert_false(
    @material.materials_equal(
      std_mat,
      @material.Material::Standard(@material.create_standard_material()),
    ),
  )
  assert_eq(@material.material_ubo_version(std_mat), 0)
  assert_eq(@material.material_ubo_version(pbr_mat), 0)
  @material.mark_material_ubo_dirty(std_mat)
  @material.mark_material_ubo_dirty(pbr_mat)
  @material.mark_material_ubo_dirty(pbr_mat)
  assert_eq(@material.material_ubo_version(std_mat), 1)
  assert_eq(@material.material_ubo_version(pbr_mat), 2)
  let _ = @material.material_features(std_mat)
  let _ = @material.material_features(pbr_mat)
  @material.invalidate_material_features(std_mat)
  @material.invalidate_material_features(pbr_mat)
  assert_true(std_props._render_features is None)
  assert_true(pbr_props._render_features is None)
  assert_false(@material.has_material_uv_transform(std_mat))
  assert_false(@material.has_material_uv_transform(pbr_mat))
  assert_true(@material.enable_material_uv_transform(std_mat))
  assert_true(@material.enable_material_uv_transform(pbr_mat))
  assert_true(@material.has_material_uv_transform(std_mat))
  assert_true(@material.has_material_uv_transform(pbr_mat))
  let _ = @material.material_features(std_mat)
  let _ = @material.material_features(pbr_mat)
  assert_false(@material.enable_material_uv_transform(std_mat))
  assert_false(@material.enable_material_uv_transform(pbr_mat))
  assert_true(@material.as_standard_material(std_mat) is Some(_))
  assert_true(@material.as_standard_material(pbr_mat) is None)
  assert_true(@material.as_pbr_material(pbr_mat) is Some(_))
  assert_true(@material.as_pbr_material(std_mat) is None)
  let feats = @material.MaterialRenderFeatures::new(7)
  assert_eq(feats.features, 7)
  assert_eq(feats.features2, 0)
}

///|
test "PBR factory copies overrides and resets internal state" {
  let defaults = @material.create_pbr_material()
  assert_eq(defaults.normal_texture_scale, 1.0)
  assert_eq(defaults.double_sided, false)
  assert_eq(defaults.alpha, 1.0)
  assert_eq(defaults.alpha_blend, false)
  assert_eq(defaults.environment_intensity, 1.0)
  assert_eq(defaults.direct_intensity, 1.0)
  assert_eq(defaults.use_physical_light_falloff, true)
  assert_eq(defaults.reflectance, 0.04)
  assert_eq(defaults.metallic_factor, 1.0)
  assert_eq(defaults.roughness_factor, 1.0)
  assert_true(defaults.base_color_texture is None)
  assert_true(defaults.base_color_factor is None)
  assert_true(defaults.normal_texture is None)
  assert_true(defaults.orm_texture is None)
  assert_true(defaults.emissive_texture is None)
  assert_true(@material.get_pbr_emissive_color(defaults) is None)
  assert_true(@material.get_pbr_alpha_cutoff(defaults) is None)

  let tex = dummy_tex()
  let source = @material.PbrMaterialProps::new(
    base_color_texture=tex,
    base_color_factor=@math.Color4::{ r: 0.1, g: 0.2, b: 0.3, a: 0.4, },
    normal_texture=tex,
    normal_texture_scale=2.0,
    orm_texture=tex,
    emissive_texture=tex,
    double_sided=true,
    alpha=0.75,
    alpha_blend=true,
    environment_intensity=0.5,
    direct_intensity=1.5,
    use_physical_light_falloff=false,
    reflectance=0.2,
    metallic_factor=0.6,
    roughness_factor=0.7,
  )
  @material.set_pbr_emissive(source, { r: 0.9, g: 0.8, b: 0.7, })
  @material.set_pbr_alpha_cutoff(source, 0.25)
  assert_eq(@material.get_pbr_emissive_color(source).unwrap().r, 0.9)
  assert_eq(@material.get_pbr_alpha_cutoff(source), Some(0.25))
  let copied = @material.create_pbr_material(props=source)
  assert_eq(copied.normal_texture_scale, 2.0)
  assert_eq(copied.double_sided, true)
  assert_eq(copied.alpha, 0.75)
  assert_eq(copied.alpha_blend, true)
  assert_eq(copied.environment_intensity, 0.5)
  assert_eq(copied.direct_intensity, 1.5)
  assert_eq(copied.use_physical_light_falloff, false)
  assert_eq(copied.reflectance, 0.2)
  assert_eq(copied.metallic_factor, 0.6)
  assert_eq(copied.roughness_factor, 0.7)
  assert_true(copied.base_color_texture is Some(_))
  assert_true(copied.orm_texture is Some(_))
  assert_true(copied.emissive_texture is Some(_))
  assert_true(copied.base_color_factor is Some(_))
  assert_eq(@material.get_pbr_emissive_color(copied).unwrap().b, 0.7)
  assert_eq(@material.get_pbr_alpha_cutoff(copied), Some(0.25))
}

///|
test "Standard feature bits cover all S4 flags and cache" {
  let props = @material.create_standard_material()
  let f0 = @material.standard_material_features(props)
  assert_eq(f0.features, 0)
  assert_eq(f0.features2, 0)
  props.diffuse_texture = Some(dummy_tex())
  props.back_face_culling = false
  props.disable_lighting = true
  props.alpha = 0.5
  props._has_uv_tx = true
  // Cached until invalidated.
  assert_eq(@material.standard_material_features(props).features, 0)
  @material.invalidate_material_features(@material.Material::Standard(props))
  let f1 = @material.standard_material_features(props)
  let expected = @material.STD_HAS_DIFFUSE_TEXTURE |
    @material.STD_DOUBLE_SIDED |
    @material.STD_DISABLE_LIGHTING |
    @material.STD_MATERIAL_ALPHA_BLEND |
    @material.STD_HAS_UV_TRANSFORM
  assert_eq(f1.features, expected)
  assert_eq(@material.standard_material_features(props).features, expected)
}

///|
test "PBR feature bits cover all S4 flags and cache" {
  let props = @material.create_pbr_material()
  let f0 = @material.pbr_material_features(props)
  assert_eq(f0.features, @material.PBR_HAS_OCCLUSION)
  assert_eq(f0.features2, 0)
  props.emissive_texture = Some(dummy_tex())
  props.normal_texture = Some(dummy_tex())
  props.double_sided = true
  props.alpha = 0.5
  props.alpha_blend = true
  @material.set_pbr_emissive(props, { r: 1.0, g: 0.5, b: 0.25, })
  @material.set_pbr_alpha_cutoff(props, 0.4)
  props._has_uv_tx = true
  props.base_color_factor = Some({ r: 1.0, g: 1.0, b: 1.0, a: 1.0, })
  assert_eq(
    @material.pbr_material_features(props).features,
    @material.PBR_HAS_OCCLUSION,
  )
  @material.invalidate_material_features(@material.Material::Pbr(props))
  let f1 = @material.pbr_material_features(props)
  let expected = @material.PBR_HAS_OCCLUSION |
    @material.PBR_HAS_EMISSIVE |
    @material.PBR_HAS_NORMAL_MAP |
    @material.PBR_HAS_DOUBLE_SIDED |
    @material.PBR_HAS_ALPHA_BLEND |
    @material.PBR_HAS_EMISSIVE_COLOR |
    @material.PBR_HAS_ALPHA_TEST
  assert_eq(f1.features, expected)
  assert_eq(
    f1.features2,
    @material.PBR2_HAS_UV_TRANSFORM | @material.PBR2_HAS_BASE_COLOR_FACTOR,
  )
  // Auto alpha blend without alphaBlend flag, disabled once cutoff > 0.
  let auto = @material.create_pbr_material()
  auto.alpha = 0.5
  assert_true(
    (
      @material.pbr_material_features(auto).features &
      @material.PBR_HAS_ALPHA_BLEND
    ) !=
    0,
  )
  auto._alpha_cut_off = Some(0.5)
  auto._render_features = None
  assert_true(
    (
      @material.pbr_material_features(auto).features &
      @material.PBR_HAS_ALPHA_BLEND
    ) ==
    0,
  )
}

///|
test "Standard UBO writers follow upstream layouts" {
  let props = @material.create_standard_material()
  props.diffuse_color = { r: 0.1, g: 0.2, b: 0.3, }
  props.specular_color = { r: 0.4, g: 0.5, b: 0.6, }
  props.emissive_color = { r: 0.7, g: 0.8, b: 0.9, }
  props.ambient_color = { r: 0.11, g: 0.12, b: 0.13, }
  props.alpha = 0.75
  props.specular_power = 12.0
  props.alpha_cut_off = 0.25
  let floats = @material.write_std_material_data(props)
  assert_eq(floats.length(), 24)
  assert_true(near(floats[0], 0.1))
  assert_true(near(floats[3], 0.75))
  assert_true(near(floats[7], 12.0))
  assert_true(near(floats[8], 0.7))
  assert_true(near(floats[11], 1.0))
  assert_true(near(floats[12], 0.11))
  assert_true(near(floats[15], 0.0))
  assert_true(near(floats[19], 0.25))
  assert_true(near(floats[21], 1.0))
  props.diffuse_texture = Some(dummy_tex())
  assert_true(near(@material.write_std_material_data(props)[15], 1.0))

  // Shared UV transform data (uv_offset stays default 0 here).
  props.uv_scale = (2.0, 3.0)
  let uv = @material.write_standard_uv_transform_data(props)
  assert_eq(uv.length(), 4)
  assert_true(near(uv[0], 2.0))
  assert_true(near(uv[1], 3.0))
  assert_true(near(uv[2], 0.0))
  assert_true(near(uv[3], 0.0))
  props.diffuse_texture.unwrap().invert_y = Some(true)
  let inverted = @material.write_standard_uv_transform_data(props)
  assert_true(near(inverted[1], -3.0))
  assert_true(near(inverted[3], 3.0))
  props.diffuse_texture = None
  assert_true(near(@material.write_standard_uv_transform_data(props)[1], 3.0))

  // Per-texture channels: diffuse channel transform, rotation, flip and
  // legacy lightmap channel.
  let chan_props = @material.create_standard_material()
  chan_props.uv_scale = (4.0, 5.0)
  chan_props.uv_offset = (0.1, 0.2)
  let tex = @texture.clone_texture_2d(
    dummy_tex(),
    u_scale=2.0,
    v_scale=3.0,
    u_offset=0.25,
    v_offset=0.5,
    u_ang=0.0,
  )
  chan_props.diffuse_texture = Some(tex)
  let channels = @material.write_standard_uv_transform_channels(chan_props)
  assert_eq(channels.length(), 56)
  assert_true(near(channels[0], 8.0))
  assert_true(near(channels[3], 15.0))
  assert_true(near(channels[4], 0.45))
  assert_true(near(channels[5], 1.1))
  // Channel 1 (emissive, absent texture) keeps the material scale.
  assert_true(near(channels[8], 4.0))
  assert_true(near(channels[11], 5.0))
  // Channel 5 (lightmap) stays identity when no lightmap texture exists;
  // upstream's legacy flip requires an actual lightmap with uAng == PI.
  assert_true(near(channels[40], 4.0))
  assert_true(near(channels[43], 5.0))
  assert_true(near(channels[45], 0.2))
  // Rotation + invertY.
  tex.u_ang = Some(@cmath.PI / 2.0)
  tex.invert_y = Some(true)
  let rotated = @material.write_standard_uv_transform_channels(chan_props)
  assert_true(near(rotated[0], 0.0))
  assert_true(near(rotated[1], 15.0))
  assert_true(near(rotated[2], 8.0))
  assert_true(near(rotated[3], 0.0))
  assert_true(near(rotated[4], 0.85))
  assert_true(near(rotated[5], 0.7))
  // No diffuse texture exercises the default texture branch.
  chan_props.diffuse_texture = None
  let plain = @material.write_standard_uv_transform_channels(chan_props)
  assert_true(near(plain[0], 4.0))
  assert_true(near(plain[3], 5.0))

  // Global uv_offset opt-in.
  @material.enable_standard_uv_offset()
  let offset_props = @material.create_standard_material()
  offset_props.uv_scale = (2.0, 3.0)
  offset_props.uv_offset = (0.5, 0.25)
  let with_offset = @material.write_standard_uv_transform_data(offset_props)
  assert_true(near(with_offset[2], 0.5))
  assert_true(near(with_offset[3], 0.25))
}

///|
test "PBR UBO writer writes base and extension slices" {
  let props = @material.create_pbr_material()
  props.environment_intensity = 0.5
  props.direct_intensity = 1.5
  props.reflectance = 0.2
  props.alpha = 0.8
  props.base_color_factor = Some({ r: 0.1, g: 0.2, b: 0.3, a: 0.4, })
  props.metallic_factor = 0.6
  props.roughness_factor = 0.7
  props.normal_texture_scale = 2.0
  props.use_physical_light_falloff = false
  @material.set_pbr_emissive(props, { r: 0.9, g: 0.8, b: 0.7, })
  @material.set_pbr_alpha_cutoff(props, 0.25)
  let base_tex = @texture.clone_texture_2d(
    dummy_tex(),
    u_scale=2.0,
    v_scale=3.0,
    u_offset=0.1,
    v_offset=0.2,
  )
  props.base_color_texture = Some(base_tex)
  props.normal_texture = Some(dummy_tex())
  props.orm_texture = None
  props.emissive_texture = Some(dummy_tex())
  let fields : Array[@shader.UboField] = [
    @shader.UboField::new("environmentIntensity", @shader.F32),
    @shader.UboField::new("directIntensity", @shader.F32),
    @shader.UboField::new("reflectance", @shader.F32),
    @shader.UboField::new("materialAlpha", @shader.F32),
    @shader.UboField::new("baseColorFactor", @shader.Vec4F32),
    @shader.UboField::new("metallicFactor", @shader.F32),
    @shader.UboField::new("roughnessFactor", @shader.F32),
    @shader.UboField::new("normalScale", @shader.F32),
    @shader.UboField::new("lightFalloffMode", @shader.F32),
    @shader.UboField::new("emissiveColor", @shader.Vec3F32),
    @shader.UboField::new("_emissiveColorPad", @shader.F32),
    @shader.UboField::new("alphaCutOff", @shader.F32),
    @shader.UboField::new("baseColorUVm", @shader.Vec4F32),
    @shader.UboField::new("baseColorUVt", @shader.Vec4F32),
    @shader.UboField::new("normalUVm", @shader.Vec4F32),
    @shader.UboField::new("normalUVt", @shader.Vec4F32),
    @shader.UboField::new("ormUVm", @shader.Vec4F32),
    @shader.UboField::new("ormUVt", @shader.Vec4F32),
    @shader.UboField::new("emissiveUVm", @shader.Vec4F32),
    @shader.UboField::new("emissiveUVt", @shader.Vec4F32),
  ]
  let layout = @shader.compute_ubo_layout(fields)
  let data = @material.write_pbr_material_data(
    props,
    layout.total_bytes,
    layout.offsets,
  )
  let at = fn(name : String) { layout.offsets.get(name).unwrap() / 4 }
  assert_true(near(data[at("environmentIntensity")], 0.5))
  assert_true(near(data[at("directIntensity")], 1.5))
  assert_true(near(data[at("reflectance")], 0.2))
  assert_true(near(data[at("materialAlpha")], 0.8))
  assert_true(near(data[at("baseColorFactor")], 0.1))
  assert_true(near(data[at("baseColorFactor") + 3], 0.4))
  assert_true(near(data[at("metallicFactor")], 0.6))
  assert_true(near(data[at("roughnessFactor")], 0.7))
  assert_true(near(data[at("normalScale")], 2.0))
  assert_true(near(data[at("lightFalloffMode")], 0.0))
  assert_true(near(data[at("emissiveColor")], 0.9))
  assert_true(near(data[at("emissiveColor") + 2], 0.7))
  assert_true(near(data[at("alphaCutOff")], 0.25))
  // baseColor texture scale/offset (angle 0).
  let bc = at("baseColorUVm")
  let bt = at("baseColorUVt")
  assert_true(near(data[bc], 2.0))
  assert_true(near(data[bc + 3], 3.0))
  assert_true(near(data[bt], 0.1))
  assert_true(near(data[bt + 1], 0.2))
  // Normal texture has default identity transform.
  assert_true(near(data[at("normalUVm")], 1.0))
  assert_true(near(data[at("normalUVm") + 3], 1.0))
  // ORM texture absent: identity transform is still written.
  assert_true(near(data[at("ormUVm")], 1.0))
  assert_true(near(data[at("emissiveUVm")], 1.0))

  // Rotated texture transform.
  base_tex.u_ang = Some(@cmath.PI / 2.0)
  let rotated = @material.write_pbr_material_data(
    props,
    layout.total_bytes,
    layout.offsets,
  )
  assert_true(near(rotated[bc], 0.0))
  assert_true(near(rotated[bc + 1], 3.0))
  assert_true(near(rotated[bc + 2], -2.0))
  assert_true(near(rotated[bc + 3], 0.0))

  // Minimal offsets + defaults: missing keys are skipped and default factor /
  // emissive / falloff branches run.
  let minimal_fields : Array[@shader.UboField] = [
    @shader.UboField::new("environmentIntensity", @shader.F32),
    @shader.UboField::new("directIntensity", @shader.F32),
    @shader.UboField::new("reflectance", @shader.F32),
    @shader.UboField::new("materialAlpha", @shader.F32),
    @shader.UboField::new("metallicFactor", @shader.F32),
    @shader.UboField::new("roughnessFactor", @shader.F32),
    @shader.UboField::new("normalScale", @shader.F32),
    @shader.UboField::new("lightFalloffMode", @shader.F32),
  ]
  let minimal = @shader.compute_ubo_layout(minimal_fields)
  let plain = @material.create_pbr_material()
  let minimal_data = @material.write_pbr_material_data(
    plain,
    minimal.total_bytes,
    minimal.offsets,
  )
  assert_eq(minimal_data.length(), 8)
  assert_true(near(minimal_data[0], 1.0))
  assert_true(near(minimal_data[7], 1.0))
  // Emissive color set without a matching UBO offset is ignored.
  let no_offset_fields : Array[@shader.UboField] = [
    @shader.UboField::new("baseColorFactor", @shader.Vec4F32),
  ]
  let no_offset = @shader.compute_ubo_layout(no_offset_fields)
  let defaulted = @material.write_pbr_material_data(
    plain,
    no_offset.total_bytes,
    no_offset.offsets,
  )
  assert_true(near(defaulted[0], 1.0))
  assert_true(near(defaulted[3], 1.0))
  @material.set_pbr_emissive(plain, { r: 1.0, g: 1.0, b: 1.0, })
  @material.set_pbr_alpha_cutoff(plain, 0.5)
  let _ = @material.write_pbr_material_data(
    plain,
    no_offset.total_bytes,
    no_offset.offsets,
  )
}

///|
test "Shader helper edge branches" {
  assert_eq(@material.pbr_replace_all("abc", "", "x"), "abc")
  assert_eq(@material.pbr_replace_all("ababa", "a", "x"), "xbxbx")
  let plain = @material.standard_uv_transform_fragment(0)
  assert_true(plain.vertex_slots is None)
  let with_diffuse = @material.standard_uv_transform_fragment(
    @material.STD_HAS_DIFFUSE_TEXTURE,
  )
  assert_true(with_diffuse.vertex_slots is Some(_))
  // Standard composer without explicit fragments.
  let composed = @material.compose_standard_shader(0)
  assert_eq(composed.fragment_key, "")
  // PBR composer for no-light / no-feature path (occlusion branch false).
  let pbr = @material.compose_pbr_shader(0, 0, 0, "")
  assert_true(pbr.fragment_wgsl.find("var occlusion=1.0;") != None)
  // Unknown single-light type falls back to the point-light block.
  let pointish = @material.compose_pbr_shader(0, 0, 1, "unknown")
  assert_true(pointish.fragment_wgsl.find("let lightDist2=dot") != None)
}
