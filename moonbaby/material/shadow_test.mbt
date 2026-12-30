// Shadow receiver/caster shader fragment tests (S7).

///|
test "shadow variant key covers empty, esm, pcf, omni and multiple slots" {
  assert_eq(@material.shadow_variant_key([]), "")
  assert_eq(
    @material.shadow_variant_key([
      @material.ShadowSlot::new(0, @material.SHADOW_ESM),
    ]),
    "0e",
  )
  assert_eq(
    @material.shadow_variant_key([
      @material.ShadowSlot::new(3, @material.SHADOW_PCF),
      @material.ShadowSlot::new(1, @material.SHADOW_OMNI),
      @material.ShadowSlot::new(2, @material.SHADOW_ESM),
    ]),
    "3p,1o,2e",
  )
}

///|
test "shadow fragment generates PCF, ESM and OMNI receiver bindings" {
  let pcf = @material.create_shadow_fragment(
    "f-pcf",
    [@material.ShadowSlot::new(0, @material.SHADOW_PCF)],
    false,
  )
  assert_true(pcf.bindings.unwrap().length() == 3)
  assert_true(pcf.helper_functions.unwrap().contains("fn computeShadowPCF_0("))
  assert_true(
    pcf.fragment_slots.unwrap().get("AD").unwrap().contains("shadowFactors[0]="),
  )
  let esm = @material.create_shadow_fragment(
    "f-esm",
    [
      @material.ShadowSlot::new(0, @material.SHADOW_ESM),
      @material.ShadowSlot::new(1, @material.SHADOW_ESM),
    ],
    true,
  )
  let esm_helpers = esm.helper_functions.unwrap()
  assert_true(esm_helpers.contains("computeShadowESM_0"))
  assert_true(esm_helpers.contains("computeShadowESM_1"))
  assert_true(esm.helper_functions.unwrap().contains("\n"))
  assert_true(esm.vertex_slots.unwrap().get("VB").unwrap().contains("\n"))
  assert_true(
    esm.fragment_slots.unwrap().get("AS").unwrap().contains("shadowFactors[1]="),
  )
  let omni = @material.create_shadow_fragment(
    "f-omni",
    [@material.ShadowSlot::new(2, @material.SHADOW_OMNI)],
    true,
  )
  let omni_helper = omni.helper_functions.unwrap()
  assert_true(omni_helper.contains("computeShadowOmni_2"))
  assert_true(omni_helper.contains("textureSampleCompareLevel(shadowTex_2"))
  assert_true(omni.bindings.unwrap().length() == 3)
}

///|
test "standard and pbr composition consume shadow slots and soft transparent" {
  let std_receiver = @material.compose_standard_shader(0, shadow_slots=[
    @material.ShadowSlot::new(0, @material.SHADOW_PCF),
    @material.ShadowSlot::new(1, @material.SHADOW_ESM),
    @material.ShadowSlot::new(2, @material.SHADOW_OMNI),
  ])
  assert_true(std_receiver.fragment_wgsl.contains("computeShadowPCF_0"))
  assert_true(std_receiver.fragment_wgsl.contains("computeShadowESM_1"))
  assert_true(std_receiver.fragment_wgsl.contains("computeShadowOmni_2"))
  assert_true(std_receiver.shadow_bgl_descriptor is Some(_))

  let std_no_color = @material.compose_standard_shader(
    @material.STD_NO_COLOR_OUTPUT,
    soft_transparent=true,
  )
  assert_true(std_no_color.fragment_wgsl.contains("discard;"))
  assert_true(std_no_color.fragment_wgsl.contains("alpha*64.0"))
  let std_esm = @material.compose_standard_shader(
    @material.STD_ESM_SHADOW_OUTPUT,
    soft_transparent=true,
  )
  assert_true(std_esm.fragment_wgsl.contains("depthMetricSM"))
  assert_true(std_esm.fragment_wgsl.contains("shadowParams"))
  let std_esm_alpha = @material.compose_standard_shader(
    @material.STD_HAS_DIFFUSE_TEXTURE | @material.STD_ESM_SHADOW_OUTPUT,
    soft_transparent=true,
  )
  assert_true(std_esm_alpha.fragment_wgsl.contains("_ds.a"))
  let std_esm_plain = @material.compose_standard_shader(
    @material.STD_ESM_SHADOW_OUTPUT,
  )
  assert_true(!std_esm_plain.fragment_wgsl.contains("_sp"))

  let pbr_receiver = @material.compose_pbr_shader(0, 0, 2, "", shadow_slots=[
    @material.ShadowSlot::new(0, @material.SHADOW_OMNI),
  ])
  assert_true(pbr_receiver.fragment_wgsl.contains("computeShadowOmni_0"))
  assert_true(pbr_receiver.shadow_bgl_descriptor is Some(_))
  let pbr_no_color = @material.compose_pbr_shader(
    0,
    @material.PBR2_NO_COLOR_OUTPUT,
    0,
    "",
    soft_transparent=true,
  )
  assert_true(
    pbr_no_color.fragment_wgsl.contains("alpha*material.materialAlpha"),
  )
  let pbr_esm = @material.compose_pbr_shader(
    0,
    @material.PBR2_ESM_SHADOW_OUTPUT,
    0,
    "",
    soft_transparent=true,
  )
  assert_true(pbr_esm.fragment_wgsl.contains("depthMetricSM"))
  let pbr_esm_plain = @material.compose_pbr_shader(
    0,
    @material.PBR2_ESM_SHADOW_OUTPUT,
    0,
    "",
  )
  assert_true(!pbr_esm_plain.fragment_wgsl.contains("_sp"))
}

///|
test "caster material override chains resolve terminal material and detect cycles" {
  let a = @material.Material::Standard(@material.create_standard_material())
  let b = @material.Material::Pbr(@material.create_pbr_material())
  let c = @material.Material::Standard(@material.create_standard_material())
  assert_true(
    @material.materials_equal(@material.resolve_shadow_caster_material(a), a),
  )
  @material.assign_shadow_caster_material(a, Some(b))
  @material.assign_shadow_caster_material(b, Some(c))
  assert_true(
    @material.materials_equal(@material.resolve_shadow_caster_material(a), c),
  )
  @material.assign_shadow_caster_material(c, Some(a))
  assert_true(@material.shadow_caster_material_cycles(a, Some(a)))
  assert_true(@material.shadow_caster_material_cycles(a, Some(b)))
  assert_true(!@material.shadow_caster_material_cycles(a, None))
  @material.assign_shadow_caster_material(c, None)
  let d = @material.Material::Standard(@material.create_standard_material())
  assert_true(!@material.shadow_caster_material_cycles(d, Some(a)))
  // Standard branch of unresolved chain and PBR branch of assignment.
  @material.assign_shadow_caster_material(c, None)
  assert_true(
    @material.materials_equal(@material.resolve_shadow_caster_material(c), c),
  )
  let p = @material.Material::Pbr(@material.create_pbr_material())
  @material.assign_shadow_caster_material(p, Some(a))
  assert_true(
    @material.materials_equal(@material.resolve_shadow_caster_material(p), c),
  )
}

///|
test "pbr double sided no color caster keeps front_facing entry point" {
  let props = @material.create_pbr_material()
  props.double_sided = true
  let feats = @material.pbr_material_features(props)
  let shader = @material.compose_pbr_shader(
    feats.features,
    feats.features2 | @material.PBR2_NO_COLOR_OUTPUT,
    0,
    "",
  )
  assert_true(
    shader.fragment_wgsl.contains(
      "@fragment fn main(input:FragmentInput,@builtin(front_facing)frontFacing:bool){",
    ),
  )
}

///|
test "soft transparent fragment factories carry dither code" {
  let pbr = @material.pbr_soft_transparent_shadow_fragment()
  assert_true(
    pbr.fragment_slots.unwrap().get("AT").unwrap().contains("discard;"),
  )
  let std_a = @material.standard_soft_transparent_shadow_fragment(true)
  assert_true(
    std_a.fragment_slots.unwrap().get("AT").unwrap().contains("alpha*_ds.a"),
  )
  let std_b = @material.standard_soft_transparent_shadow_fragment(false)
  assert_true(
    std_b.fragment_slots.unwrap().get("AT").unwrap().contains("alpha*64.0"),
  )
  let sp = @material.create_pbr_material()
  @material.set_pbr_soft_transparent_shadow(sp)
  assert_true(sp._soft_transparent_shadow)
  let ss = @material.create_standard_material()
  @material.set_standard_soft_transparent_shadow(ss)
  assert_true(ss._soft_transparent_shadow)
}
