// Shared skeletal skinning WGSL (ported verbatim from pinned upstream
// src/shader/fragments/skeleton-fragment.ts).

///|
pub let skeleton_helpers : String = "fn readMatrixFromRawSampler(smp: texture_2d<f32>, index: f32) -> mat4x4<f32> {let offset = i32(index) * 4;let m0 = textureLoad(smp, vec2<i32>(offset + 0, 0), 0);let m1 = textureLoad(smp, vec2<i32>(offset + 1, 0), 0);let m2 = textureLoad(smp, vec2<i32>(offset + 2, 0), 0);let m3 = textureLoad(smp, vec2<i32>(offset + 3, 0), 0);return mat4x4f(m0, m1, m2, m3);}"

///|
fn skeleton_skinning_code(has8 : Bool) -> String {
  let base = "var influence: mat4x4<f32> = readMatrixFromRawSampler(boneSampler, f32(joints[0])) * weights[0];\ninfluence = influence + readMatrixFromRawSampler(boneSampler, f32(joints[1])) * weights[1];\ninfluence = influence + readMatrixFromRawSampler(boneSampler, f32(joints[2])) * weights[2];\ninfluence = influence + readMatrixFromRawSampler(boneSampler, f32(joints[3])) * weights[3];"
  let extended = if has8 {
    base +
    "\ninfluence = influence + readMatrixFromRawSampler(boneSampler, f32(joints1[0])) * weights1[0];\ninfluence = influence + readMatrixFromRawSampler(boneSampler, f32(joints1[1])) * weights1[1];\ninfluence = influence + readMatrixFromRawSampler(boneSampler, f32(joints1[2])) * weights1[2];\ninfluence = influence + readMatrixFromRawSampler(boneSampler, f32(joints1[3])) * weights1[3];"
  } else {
    base
  }
  extended + "\nfinalWorld = mesh.world * influence;"
}

///|
pub fn create_skeleton_fragment(
  has8 : Bool,
  standard : Bool,
) -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new(
    if standard {
      "std-skeleton"
    } else {
      "skeleton"
    },
  )
  let attrs : Array[@shader.VertexAttribute] = [
    @shader.VertexAttribute::new(
      "joints",
      "vec4<u32>",
      @gpu.VertexFormat::Uint32X4,
      16L,
    ),
    @shader.VertexAttribute::new(
      "weights",
      "vec4<f32>",
      @gpu.VertexFormat::Float32X4,
      16L,
    ),
  ]
  if has8 {
    attrs.push(
      @shader.VertexAttribute::new(
        "joints1",
        "vec4<u32>",
        @gpu.VertexFormat::Uint32X4,
        16L,
      ),
    )
    attrs.push(
      @shader.VertexAttribute::new(
        "weights1",
        "vec4<f32>",
        @gpu.VertexFormat::Float32X4,
        16L,
      ),
    )
  }
  fragment.vertex_attributes = Some(attrs)
  let bone_binding = @shader.BindingDecl::new(
    "boneSampler",
    @shader.BindingKind::Texture("texture_2d<f32>", Some("unfilterable-float")),
    @gpu.SHADER_STAGE_VERTEX,
  )
  if standard {
    fragment.bindings = Some([bone_binding])
  } else {
    fragment.vertex_bindings = Some([bone_binding])
  }
  fragment.vertex_helper_functions = Some(skeleton_helpers)
  fragment.vertex_slots = Some(
    @shader.single_slot("VW", skeleton_skinning_code(has8)),
  )
  fragment
}

///|
let standard_skeleton_enabled : Ref[Bool] = Ref::{ val: false, }

///|
/// Process-wide opt-in enabling the Standard skeleton fragment.
pub fn enable_standard_skeleton() -> Unit {
  standard_skeleton_enabled.val = true
}

///|
pub fn standard_skeleton_is_enabled() -> Bool {
  standard_skeleton_enabled.val
}
