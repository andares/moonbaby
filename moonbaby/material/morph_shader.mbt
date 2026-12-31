// Shared morph-target WGSL (ported verbatim from pinned upstream
// src/shader/fragments/morph-fragment-core.ts). The local composer already
// supports read-only storage bindings directly, so no post-compose rewrite
// hack is required.

///|
pub let morph_helpers : String = "struct morphUniforms {\ncount: u32,\nvertexCount: u32,\n_p0: u32,\n_p1: u32,\nweights: array<f32>,\n}\nstruct morphDeltasUniforms {\nd: array<f32>,\n}"

///|
pub let morph_pre_skinning : String = "var morphedPos = position;\nvar morphedNorm = normal;\nfor (var i = 0u; i < morph.count; i = i + 1u) {\n  let w = morph.weights[i];\n  let b = (i * morph.vertexCount + vertexIndex) * 6u;\n  morphedPos = morphedPos + w * vec3<f32>(morphDeltas.d[b], morphDeltas.d[b + 1u], morphDeltas.d[b + 2u]);\n  morphedNorm = morphedNorm + w * vec3<f32>(morphDeltas.d[b + 3u], morphDeltas.d[b + 4u], morphDeltas.d[b + 5u]);\n}"

///|
pub fn create_morph_fragment() -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("morph")
  fragment.vertex_builtins = Some([
    @shader.VertexBuiltin::new("vertexIndex", "vertex_index", "u32"),
  ])
  fragment.vertex_helper_functions = Some(morph_helpers)
  let binding = fn(name : String) {
    @shader.BindingDecl::new(
      name,
      @shader.BindingKind::ReadOnlyStorageBuffer,
      @gpu.SHADER_STAGE_VERTEX,
    )
  }
  fragment.vertex_bindings = Some([binding("morphDeltas"), binding("morph")])
  fragment.vertex_slots = Some(@shader.single_slot("VR", morph_pre_skinning))
  fragment
}
