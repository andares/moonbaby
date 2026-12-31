// Consumption tests for the pinned S7 shadow goldens.

///|
fn sg_find(id : String) -> @material.ShadowGolden {
  for g in @material.shadow_goldens {
    if g.id == id {
      return g
    }
  }
  abort("missing shadow golden: " + id)
}

///|
fn sg_binding_kind(kind : @shader.BindingKind) -> String {
  match kind {
    UniformBuffer => "uniform-buffer"
    Texture(ty, sample) => "texture:" + ty + ":" + sample.unwrap_or("")
    Sampler(k) =>
      match k {
        Sampler => "sampler:sampler"
        SamplerNonFiltering => "sampler:sampler_non_filtering"
        SamplerComparison => "sampler:sampler_comparison"
      }
    ReadOnlyStorageBuffer => "read-only-storage"
    StorageTexture(_, _, _, _) => "storage-texture"
  }
}

///|
fn sg_serialize(fragment : @shader.ShaderFragment) -> String {
  let varyings = StringBuilder()
  let vs = fragment.varyings.unwrap()
  for i, v in vs {
    if i > 0 {
      let _ = varyings.write_string(",")
    }
    let _ = varyings.write_string(v.name + ":" + v.type_)
  }
  let bindings = StringBuilder()
  let bs = fragment.bindings.unwrap()
  for i, b in bs {
    if i > 0 {
      let _ = bindings.write_string(";")
    }
    let group = match b.group {
      Some(Shadow) => "shadow"
      Some(Mesh) => "mesh"
      None => ""
    }
    let _ = bindings.write_string(
      b.name +
      "|" +
      sg_binding_kind(b.kind) +
      "|" +
      group +
      "|" +
      b.visibility.to_string(),
    )
  }
  let fslot = match fragment.fragment_slots {
    Some(m) =>
      match m.get("AD") {
        Some(v) => v
        None => m.get("AS").unwrap_or("")
      }
    None => ""
  }
  "varyings=" +
  varyings.to_string() +
  "\nbindings=" +
  bindings.to_string() +
  "\nhelpers=" +
  fragment.helper_functions.unwrap_or("") +
  "\nvertexHelpers=" +
  fragment.vertex_helper_functions.unwrap_or("") +
  "\nvslot=" +
  fragment.vertex_slots.unwrap().get("VB").unwrap_or("") +
  "\nfslot=" +
  fslot
}

///|
test "shadow receiver fragments and variant keys match pinned goldens" {
  let std_pcf = @material.create_shadow_fragment(
    "std-shadow",
    [@material.ShadowSlot::new(0, @material.SHADOW_PCF)],
    false,
  )
  assert_eq(sg_serialize(std_pcf), sg_find("receiver_pcf_std").text)
  let std_esm = @material.create_shadow_fragment(
    "std-shadow",
    [@material.ShadowSlot::new(0, @material.SHADOW_ESM)],
    false,
  )
  assert_eq(sg_serialize(std_esm), sg_find("receiver_esm_std").text)
  let std_omni = @material.create_shadow_fragment(
    "std-shadow",
    [@material.ShadowSlot::new(1, @material.SHADOW_OMNI)],
    false,
  )
  assert_eq(sg_serialize(std_omni), sg_find("receiver_omni_std").text)
  let pbr_pcf = @material.create_shadow_fragment(
    "pbr-shadow",
    [@material.ShadowSlot::new(0, @material.SHADOW_PCF)],
    true,
  )
  assert_eq(sg_serialize(pbr_pcf), sg_find("receiver_pcf_pbr").text)
  let pbr_esm = @material.create_shadow_fragment(
    "pbr-shadow",
    [@material.ShadowSlot::new(0, @material.SHADOW_ESM)],
    true,
  )
  assert_eq(sg_serialize(pbr_esm), sg_find("receiver_esm_pbr").text)
  let pbr_omni = @material.create_shadow_fragment(
    "pbr-shadow",
    [@material.ShadowSlot::new(1, @material.SHADOW_OMNI)],
    true,
  )
  assert_eq(sg_serialize(pbr_omni), sg_find("receiver_omni_pbr").text)
  let multi = @material.create_shadow_fragment(
    "std-shadow",
    [
      @material.ShadowSlot::new(0, @material.SHADOW_PCF),
      @material.ShadowSlot::new(1, @material.SHADOW_ESM),
    ],
    false,
  )
  assert_eq(sg_serialize(multi), sg_find("receiver_multi_std").text)
  assert_eq(
    @material.shadow_variant_key([
      @material.ShadowSlot::new(0, @material.SHADOW_ESM),
      @material.ShadowSlot::new(1, @material.SHADOW_PCF),
      @material.ShadowSlot::new(3, @material.SHADOW_OMNI),
    ]),
    sg_find("shadow_variant_key").text,
  )
}

///|
test "soft transparent and ESM depth fragments match pinned goldens" {
  let pbr_soft = @material.pbr_soft_transparent_shadow_fragment()
  let pbr_at = pbr_soft.fragment_slots.unwrap().get("AT").unwrap()
  assert_eq(pbr_at, sg_find("soft_dither_pbr").text)
  assert_eq(pbr_at, sg_find("pbr_soft_fragment").text)
  let std_diff = @material.standard_soft_transparent_shadow_fragment(true)
  let std_diff_at = std_diff.fragment_slots.unwrap().get("AT").unwrap()
  assert_eq(std_diff_at, sg_find("soft_dither_std_diffuse").text)
  assert_eq(std_diff_at, sg_find("std_soft_fragment").text)
  let std_alpha = @material.standard_soft_transparent_shadow_fragment(false)
  assert_eq(
    std_alpha.fragment_slots.unwrap().get("AT").unwrap(),
    sg_find("soft_dither_std_alpha").text,
  )
  let std_esm = @material.compose_standard_shader(
    @material.STD_ESM_SHADOW_OUTPUT,
  )
  assert_true(
    std_esm.fragment_wgsl.contains(sg_find("std_esm_depth_code").text),
  )
  let pbr_esm = @material.compose_pbr_shader(
    0,
    @material.PBR2_ESM_SHADOW_OUTPUT,
    0,
    "",
  )
  assert_true(
    pbr_esm.fragment_wgsl.contains(sg_find("pbr_esm_depth_code").text),
  )
}

///|
test "standard no-color/ESM/soft caster shaders match pinned goldens" {
  let nc = @material.compose_standard_shader(@material.STD_NO_COLOR_OUTPUT)
  assert_eq(nc.fragment_wgsl, sg_find("std_caster_nc_fragment").text)
  assert_eq(nc.vertex_wgsl, sg_find("std_caster_nc_vertex").text)
  let esm = @material.compose_standard_shader(@material.STD_ESM_SHADOW_OUTPUT)
  assert_eq(esm.fragment_wgsl, sg_find("std_caster_esm_fragment").text)
  let soft = @material.compose_standard_shader(
    @material.STD_NO_COLOR_OUTPUT | @material.STD_HAS_DIFFUSE_TEXTURE,
    soft_transparent=true,
  )
  assert_eq(soft.fragment_wgsl, sg_find("std_caster_soft_fragment").text)
  let mnc = @material.compose_standard_shader(
    @material.STD_NO_COLOR_OUTPUT,
    mesh_features=@material.MSH_HAS_MORPH_TARGETS,
  )
  assert_eq(mnc.vertex_wgsl, sg_find("std_caster_morph_nc_vertex").text)
  let psk = @material.compose_pbr_shader(
    0,
    @material.PBR2_NO_COLOR_OUTPUT,
    0,
    "",
    mesh_features=@material.MSH_HAS_SKELETON | @material.MSH_HAS_SKELETON_8,
  )
  assert_eq(psk.vertex_wgsl, sg_find("pbr_caster_sk8_nc_vertex").text)
}

///|
test "every shadow golden entry is consumed exactly once" {
  let consumed : Array[String] = []
  for g in @material.shadow_goldens {
    let known = [
      "receiver_pcf_std", "receiver_esm_std", "receiver_omni_std", "receiver_pcf_pbr",
      "receiver_esm_pbr", "receiver_omni_pbr", "receiver_multi_std", "shadow_variant_key",
      "soft_dither_pbr", "soft_dither_std_diffuse", "soft_dither_std_alpha", "std_soft_fragment",
      "pbr_soft_fragment", "std_esm_depth_code", "pbr_esm_depth_code", "std_caster_nc_fragment",
      "std_caster_nc_vertex", "std_caster_esm_fragment", "std_caster_soft_fragment",
      "std_caster_morph_nc_vertex", "pbr_caster_sk8_nc_vertex",
    ]
    let core_known = [
      "esm_default", "esm_params_ubo", "esm_receiver_ubo", "esm_blur_kernel1", "esm_blur_kernel5",
      "pcf_directional_default", "pcf_directional_params_ubo", "pcf_directional_receiver_ubo",
      "pcf_spot_default", "pcf_spot_params_ubo", "spot_matrix", "spot_view", "pcf_point_default",
      "pcf_point_params_ubo", "pcf_point_receiver_ubo", "omni_matrices", "dir_light_view",
      "dir_fit_viewproj", "dir_fit_view", "s8_bounds_morph_only", "s8_bounds_skeleton_only",
      "s8_bounds_morph_then_skeleton", "s8_bounds_fallback_no_providers", "s8_bounds_unused_bone_excluded",
    ]
    if known.contains(g.id) || core_known.contains(g.id) {
      if consumed.contains(g.id) {
        abort("duplicate shadow golden id: " + g.id)
      }
      consumed.push(g.id)
    } else {
      abort("unconsumed shadow golden: " + g.id)
    }
  }
  assert_eq(consumed.length(), @material.shadow_goldens.length())
}
