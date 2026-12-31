// Shared morph-target WGSL (ported from pinned upstream
// src/shader/fragments/morph-fragment-core.ts / lib/shader/fragments/morph-fragment-core.js).
// Upstream declares uniform placeholders and patches them to
// `var<storage,read>` via `post_compose` so the emitted WGSL differs from the
// native `<storage, read>` emitter; port the exact upstream patch to keep the
// composed WGSL and BGL byte/field-identical to pinned 1.48.0.

///|
pub let morph_helpers : String = "struct morphUniforms{count:u32,vertexCount:u32,_p0:u32,_p1:u32,weights:array<f32>,}struct morphDeltasUniforms{d:array<f32>,}"

///|
pub let morph_pre_skinning : String = "var morphedPos=position;var morphedNorm=normal;for(var i=0u;i<morph.count;i=i+1u){let w=morph.weights[i];let b=(i*morph.vertexCount+vertexIndex)*6u;morphedPos=morphedPos+w*vec3<f32>(morphDeltas.d[b],morphDeltas.d[b+1u],morphDeltas.d[b+2u]);morphedNorm=morphedNorm+w*vec3<f32>(morphDeltas.d[b+3u],morphDeltas.d[b+4u],morphDeltas.d[b+5u]);}"

///|
fn morph_replace_once(
  s : String,
  old : String,
  replacement : String,
) -> String? {
  match s.find(old) {
    Some(idx) => {
      let start = s.exact_view(start=0, end=idx).to_owned()
      let tail_start = idx + old.length()
      let tail = s.exact_view(start=tail_start, end=s.length()).to_owned()
      Some(start + replacement + tail)
    }
    None => None
  }
}

///|
/// Exact port of upstream `patchMorphStorage`: rewrites the two
/// `var<uniform>` placeholders to `var<storage,read>` and flips their mesh BGL
/// entries to `read-only-storage`. Returns None unless exactly two rewrites occur.
fn morph_patch_storage_impl(
  shader : @shader.ComposedShader,
) -> @shader.ComposedShader? {
  let names = ["morphDeltas", "morph"]
  let mut vs = shader.vertex_wgsl
  let mut rewrites = 0
  let morph_bindings : Array[Int32] = []
  for entry in shader.mesh_bgl_descriptor.entries {
    for name in names {
      let prefix = "@group(1)@binding(" +
        entry.binding.to_string() +
        ")var<uniform> "
      let needle = prefix + name + ":"
      let replacement = "@group(1)@binding(" +
        entry.binding.to_string() +
        ")var<storage,read> " +
        name +
        ":"
      match morph_replace_once(vs, needle, replacement) {
        Some(next) => {
          vs = next
          rewrites += 1
          morph_bindings.push(entry.binding)
        }
        None => ()
      }
    }
  }
  if rewrites != 2 {
    return None
  }
  let entries : Array[@gpu.BindGroupLayoutEntry] = []
  for entry in shader.mesh_bgl_descriptor.entries {
    let mut is_morph = false
    for b in morph_bindings {
      if b == entry.binding {
        is_morph = true
      }
    }
    if is_morph {
      entries.push(@gpu.BindGroupLayoutEntry::{
        binding: entry.binding,
        visibility: entry.visibility,
        resource: @gpu.BindGroupLayoutEntryResource::Buffer(@gpu.BufferBindingLayout::{
          type_: @gpu.BufferBindingType::ReadOnlyStorage,
          has_dynamic_offset: false,
          min_binding_size: 0L,
        }),
      })
    } else {
      entries.push(entry)
    }
  }
  Some(@shader.ComposedShader::{
    vertex_wgsl: vs,
    fragment_wgsl: shader.fragment_wgsl,
    mesh_bgl_descriptor: @gpu.BindGroupLayoutDescriptor::new(
      entries,
      label=shader.mesh_bgl_descriptor.label,
    ),
    shadow_bgl_descriptor: shader.shadow_bgl_descriptor,
    vertex_buffer_layouts: shader.vertex_buffer_layouts,
    vertex_buffer_attributes: shader.vertex_buffer_attributes,
    mesh_ubo_spec: shader.mesh_ubo_spec,
    material_ubo_spec: shader.material_ubo_spec,
    fragment_key: shader.fragment_key,
    prim: shader.prim,
  })
}

///|
fn patch_morph_storage(
  shader : @shader.ComposedShader,
) -> @shader.ComposedShader {
  // `create_morph_fragment` always declares both uniform placeholders and our
  // composer always emits their uniform declarations, so unwrap holds (Option
  // unwrap's panic branch lives in stdlib; None return is tested directly).
  morph_patch_storage_impl(shader).unwrap()
}

///|
pub fn create_morph_fragment() -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("morph")
  fragment.vertex_builtins = Some([
    @shader.VertexBuiltin::new("vertexIndex", "vertex_index", "u32"),
  ])
  fragment.vertex_helper_functions = Some(morph_helpers)
  let placeholder = fn(name : String) {
    @shader.BindingDecl::new(
      name,
      @shader.BindingKind::UniformBuffer,
      @gpu.SHADER_STAGE_VERTEX,
    )
  }
  fragment.vertex_bindings = Some([
    placeholder("morphDeltas"),
    placeholder("morph"),
  ])
  fragment.vertex_slots = Some(@shader.single_slot("VR", morph_pre_skinning))
  fragment.post_compose = Some(patch_morph_storage)
  fragment
}
