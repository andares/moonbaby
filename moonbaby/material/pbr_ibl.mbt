// IBL fragment and Standard cube-reflection fragment (opt-in).
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/material/pbr/fragments/ibl-fragment.ts
// src/material/standard/fragments/std-cube-reflection-fragment.ts.

///|
/// Creates upstream's `ibl` shader fragment. When `has_normal_map` is true,
/// the environment horizon occlusion term uses `N_geom` and `N`; otherwise it
/// is `1.0`. The BA slot adds environment radiance into alpha-blend luminance.
pub fn pbr_ibl_fragment(has_normal_map : Bool) -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("ibl")
  fragment.bindings = Some([
    @shader.BindingDecl::texture_2d("brdfLUT", 2),
    @shader.BindingDecl::sampler("brdfSampler_", 2),
    @shader.BindingDecl::new(
      "iblTexture",
      @shader.Texture("texture_cube<f32>", None),
      2,
    ),
    @shader.BindingDecl::sampler("iblSampler", 2),
  ])
  fragment.helper_functions = Some(ibl_helpers_wgsl)
  let slots = @shader.single_slot(
    "AI",
    if has_normal_map {
      ibl_ai_with_normal_wgsl
    } else {
      ibl_ai_no_normal_wgsl
    },
  )
  slots.set("BA", ibl_ba_wgsl)
  fragment.fragment_slots = Some(slots)
  fragment
}

///|
/// Creates upstream's `std-cube-reflection` fragment (`stdCubeReflectionExt`):
/// samples the material cube along the reflected view vector scaled by
/// `mat.rLvl` (`reflection_level`) and adds it to `reflectionColor`.
pub fn standard_cube_reflection_fragment() -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("std-cube-reflection")
  fragment.bindings = Some([
    @shader.BindingDecl::new(
      "cRT",
      @shader.Texture("texture_cube<f32>", None),
      2,
    ),
    @shader.BindingDecl::sampler("cRS", 2),
  ])
  fragment.fragment_slots = Some(
    @shader.single_slot("AD", std_cube_reflection_ad_wgsl),
  )
  fragment
}
