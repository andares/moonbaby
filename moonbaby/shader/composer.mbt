// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/shader/shader-composer.ts,
// src/shader/read-only-storage-binding.ts.

///|
let vertex_sections : Array[String] = [
  "/*SU*/", "/*MU*/", "/*VI*/", "/*VO*/", "/*VD*/", "/*VP*/", "/*VH*/",
]

///|
let fragment_sections : Array[String] = [
  "/*SU*/", "/*MU*/", "/*FI*/", "/*HF*/", "/*FB*/",
]

///|
const STAGE_VERTEX : Int32 = 1

///|
const STAGE_FRAGMENT : Int32 = 2

///|
fn slice_string(s : String, start : Int32, end : Int32) -> String {
  if start >= end {
    ""
  } else {
    s.exact_view(start~, end~).to_owned()
  }
}

///|
/// UTF-16 code-unit lexicographic comparison (same ordering as JS `<` / `sort`).
pub fn lex_compare(a : String, b : String) -> Int32 {
  let na = a.length()
  let nb = b.length()
  let n = if na < nb { na } else { nb }
  for i in 0..<n {
    let ca = a.at(i).to_int()
    let cb = b.at(i).to_int()
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
  }
  if na == nb {
    0
  } else if na < nb {
    -1
  } else {
    1
  }
}

///|
fn replace_first(s : String, old : String, new : String) -> String {
  match s.find(old) {
    Some(i) => {
      let end = i + old.length()
      slice_string(s, 0, i) + new + slice_string(s, end, s.length())
    }
    None => s
  }
}

///|
fn replace_sections(
  template : String,
  markers : Array[String],
  sections : Array[String],
) -> String {
  let mut out = template
  for i in 0..<markers.length() {
    out = replace_first(out, markers[i], sections[i])
  }
  out
}

///|
fn is_slot_code_unit(c : Int32) -> Bool {
  (c >= 65 && c <= 90) || (c >= 48 && c <= 57) || c == 95
}

///|
/// Replaces `/*SLOT*/` markers with the contributions of the sorted fragments
/// (joined by `\n`). Mirrors upstream `injectSlots` + `SLOT_RE` exactly.
fn inject_slots(
  template : String,
  sorted : Array[ShaderFragment],
  vertex : Bool,
) -> String {
  let mut out = ""
  let n = template.length()
  let mut i = 0
  while i < n {
    let c0 = template.at(i).to_int()
    if c0 == 47 && i + 1 < n && template.at(i + 1).to_int() == 42 {
      let mut j = i + 2
      let mut valid = true
      while j < n {
        let cj = template.at(j).to_int()
        if cj == 42 && j + 1 < n && template.at(j + 1).to_int() == 47 {
          break
        }
        if !is_slot_code_unit(cj) {
          valid = false
        }
        j += 1
      }
      let closed = j + 1 < n &&
        template.at(j).to_int() == 42 &&
        template.at(j + 1).to_int() == 47
      if valid && j > i + 2 && closed {
        let name = slice_string(template, i + 2, j)
        let parts : Array[String] = []
        for f in sorted {
          let code = if vertex && f.vertex_slots != None {
            f.vertex_slots.unwrap().get(name)
          } else if !vertex && f.fragment_slots != None {
            f.fragment_slots.unwrap().get(name)
          } else {
            None
          }
          match code {
            Some(value) => if value.length() > 0 { parts.push(value) }
            None => ()
          }
        }
        out += join_with(parts, "\n")
        i = j + 2
        continue
      }
    }
    out += slice_string(template, i, i + 1)
    i += 1
  }
  out
}

///|
fn join_with(items : Array[String], separator : String) -> String {
  let mut out = ""
  for i, item in items {
    if i > 0 {
      out += separator
    }
    out += item
  }
  out
}

///|
fn topo_sort(
  fragments : Array[ShaderFragment],
) -> Array[ShaderFragment] raise ShaderError {
  let index : Map[String, Int32] = Map([])
  let n = fragments.length()
  for i in 0..<n {
    let id = fragments[i].id
    if index.contains(id) {
      raise ShaderError::DuplicateFragment(id)
    }
    index.set(id, i)
  }
  let remaining : Array[Int32] = []
  let dependents : Array[Array[String]] = []
  for _ in 0..<n {
    remaining.push(0)
    dependents.push([])
  }
  for f in fragments {
    let deps = match f.dependencies {
      Some(list) => list
      None => []
    }
    let idx = index.get(f.id).unwrap()
    remaining[idx] = deps.length()
    for d in deps {
      match index.get(d) {
        Some(dep_idx) => dependents[dep_idx].push(f.id)
        None => raise ShaderError::MissingDependency(d)
      }
    }
  }
  let queue : Array[String] = []
  for i in 0..<n {
    if remaining[i] == 0 {
      queue.push(fragments[i].id)
    }
  }
  queue.sort_by(fn(a, b) { lex_compare(a, b) })
  let out : Array[ShaderFragment] = []
  let mut qi = 0
  while qi < queue.length() {
    let id = queue[qi]
    qi += 1
    let idx = index.get(id).unwrap()
    out.push(fragments[idx])
    for d in dependents[idx] {
      let d_idx = index.get(d).unwrap()
      remaining[d_idx] -= 1
      if remaining[d_idx] == 0 {
        let mut insert_at = qi
        while insert_at < queue.length() && lex_compare(queue[insert_at], d) < 0 {
          insert_at += 1
        }
        queue.insert(insert_at, d)
      }
    }
  }
  if out.length() != n {
    raise ShaderError::CyclicDependency
  }
  out
}

///|
fn dedup_vertex_attributes(
  base : Array[VertexAttribute],
  extra : Array[VertexAttribute],
) -> Array[VertexAttribute] {
  let seen : Map[String, Bool] = Map([])
  let out : Array[VertexAttribute] = []
  for attr in base {
    if !seen.contains(attr.name) {
      seen.set(attr.name, true)
      out.push(attr)
    }
  }
  for attr in extra {
    if !seen.contains(attr.name) {
      seen.set(attr.name, true)
      out.push(attr)
    }
  }
  out
}

///|
fn dedup_varyings(
  base : Array[Varying],
  extra : Array[Varying],
) -> Array[Varying] {
  let seen : Map[String, Bool] = Map([])
  let out : Array[Varying] = []
  for v in base {
    if !seen.contains(v.name) {
      seen.set(v.name, true)
      out.push(v)
    }
  }
  for v in extra {
    if !seen.contains(v.name) {
      seen.set(v.name, true)
      out.push(v)
    }
  }
  out
}

///|
fn binding_entry_for(
  binding : BindingDecl,
  index : Int32,
) -> @gpu.BindGroupLayoutEntry {
  let resource = match binding.kind {
    UniformBuffer =>
      @gpu.BindGroupLayoutEntryResource::Buffer(
        @gpu.BufferBindingLayout::default(),
      )
    ReadOnlyStorageBuffer =>
      @gpu.BindGroupLayoutEntryResource::Buffer(@gpu.BufferBindingLayout::{
        type_: @gpu.BufferBindingType::ReadOnlyStorage,
        has_dynamic_offset: false,
        min_binding_size: 0L,
      })
    Texture(texture_type, sample_type) => {
      let sample = match sample_type {
        Some(s) =>
          @gpu.TextureSampleType::of_string(s).unwrap_or(
            @gpu.TextureSampleType::Float,
          )
        None =>
          if texture_type == "texture_depth_2d" {
            @gpu.TextureSampleType::Depth
          } else if texture_type == "texture_2d<u32>" {
            @gpu.TextureSampleType::Uint
          } else {
            @gpu.TextureSampleType::Float
          }
      }
      let dimension = if contains_texture_type(texture_type, "array") {
        @gpu.TextureViewDimension::D2DArray
      } else if contains_texture_type(texture_type, "cube") {
        @gpu.TextureViewDimension::Cube
      } else {
        @gpu.TextureViewDimension::D2D
      }
      @gpu.BindGroupLayoutEntryResource::Texture(@gpu.TextureBindingLayout::{
        sample_type: sample,
        view_dimension: dimension,
        multisampled: false,
      })
    }
    Sampler(kind) => {
      let sampler_type = match kind {
        Sampler => @gpu.SamplerBindingType::Filtering
        SamplerNonFiltering => @gpu.SamplerBindingType::NonFiltering
        SamplerComparison => @gpu.SamplerBindingType::Comparison
      }
      @gpu.BindGroupLayoutEntryResource::Sampler(@gpu.SamplerBindingLayout::{
        type_: sampler_type,
      })
    }
    StorageTexture(_, gpu_access, format, _) =>
      @gpu.BindGroupLayoutEntryResource::StorageTexture(@gpu.StorageTextureBindingLayout::{
        access: gpu_access,
        format,
        view_dimension: @gpu.TextureViewDimension::D2D,
      })
  }
  { binding: index, visibility: binding.visibility, resource, }
}

///|
fn contains_texture_type(texture_type : String, needle : String) -> Bool {
  texture_type.find(needle) != None
}

///|
fn binding_wgsl(binding : BindingDecl, group : Int32, index : Int32) -> String {
  let (qualifier, declaration_type) = match binding.kind {
    UniformBuffer => ("<uniform>", binding.name + "Uniforms")
    ReadOnlyStorageBuffer => ("<storage, read>", binding.name + "Uniforms")
    Texture(texture_type, _) => ("", texture_type)
    Sampler(kind) =>
      match kind {
        Sampler => ("", "sampler")
        SamplerNonFiltering => ("", "sampler")
        SamplerComparison => ("", "sampler_comparison")
      }
    StorageTexture(access, _, _, format) =>
      ("", "texture_storage_2d<" + format + "," + access + ">")
  }
  "@group(" +
  group.to_string() +
  ")@binding(" +
  index.to_string() +
  ")var" +
  qualifier +
  " " +
  binding.name +
  ":" +
  declaration_type +
  ";"
}

///|
/// Composes a template and its fragments into final vertex/fragment WGSL,
/// bind-group layout descriptors, vertex buffer layouts and UBO specs.
pub fn compose_shader(
  template : ShaderTemplate,
  fragments : Array[ShaderFragment],
) -> ComposedShader raise ShaderError {
  let sorted = topo_sort(fragments)
  let frag_attrs : Array[VertexAttribute] = []
  let frag_varyings : Array[Varying] = []
  let helpers : Array[String] = []
  let v_helpers : Array[String] = []
  let v_builtins : Array[String] = []
  for f in sorted {
    match f.vertex_attributes {
      Some(list) =>
        for a in list {
          frag_attrs.push(a)
        }
      None => ()
    }
    match f.varyings {
      Some(list) =>
        for v in list {
          frag_varyings.push(v)
        }
      None => ()
    }
    match f.helper_functions {
      Some(code) => helpers.push(code)
      None => ()
    }
    match f.vertex_helper_functions {
      Some(code) => v_helpers.push(code)
      None => ()
    }
    match f.vertex_builtins {
      Some(list) =>
        for b in list {
          v_builtins.push(
            "@builtin(" + b.builtin + ")" + b.name + ":" + b.type_ + ",",
          )
        }
      None => ()
    }
  }
  let all_attrs = dedup_vertex_attributes(
    template.base_vertex_attributes,
    frag_attrs,
  )
  let input_lines : Array[String] = []
  let vertex_buffer_layouts : Array[@gpu.VertexBufferLayout] = []
  let vertex_buffer_attributes : Array[Array[String]] = []
  let groups : Map[String, @gpu.VertexBufferLayout] = Map([])
  let group_names : Map[String, Array[String]] = Map([])
  let group_order : Array[String] = []
  for i, a in all_attrs {
    input_lines.push(
      "@location(" + i.to_string() + ")" + a.name + ":" + a.wgsl_type + ",",
    )
    let layout = match a.buffer_group {
      Some(group) =>
        match groups.get(group) {
          Some(existing) => existing
          None => {
            let created = @gpu.VertexBufferLayout::{
              array_stride: a.array_stride,
              step_mode: a.step_mode.unwrap_or(@gpu.VertexStepMode::Vertex),
              attributes: [],
            }
            groups.set(group, created)
            let names : Array[String] = []
            group_names.set(group, names)
            group_order.push(group)
            created
          }
        }
      None => {
        let created = @gpu.VertexBufferLayout::{
          array_stride: a.array_stride,
          step_mode: a.step_mode.unwrap_or(@gpu.VertexStepMode::Vertex),
          attributes: [],
        }
        vertex_buffer_layouts.push(created)
        vertex_buffer_attributes.push([a.name])
        created
      }
    }
    match a.buffer_group {
      Some(group) => group_names.get(group).unwrap().push(a.name)
      None => ()
    }
    layout.attributes.push(@gpu.VertexAttribute::{
      format: a.gpu_format,
      offset: a.offset.unwrap_or(0L),
      shader_location: i,
    })
  }
  for group in group_order {
    vertex_buffer_layouts.push(groups.get(group).unwrap())
    vertex_buffer_attributes.push(group_names.get(group).unwrap())
  }
  let mut next_loc = all_attrs.length()
  for f in sorted {
    match f.pipeline_vertex_buffers {
      Some(callback) => {
        let (buffers, next) = callback(next_loc)
        for buffer in buffers {
          vertex_buffer_layouts.push(buffer)
          let names : Array[String] = []
          for attr in buffer.attributes {
            names.push("ext_" + attr.shader_location.to_string())
          }
          vertex_buffer_attributes.push(names)
        }
        next_loc = next
      }
      None => ()
    }
  }
  let all_varyings = dedup_varyings(template.base_varyings, frag_varyings)
  let vary_parts : Array[String] = []
  for i, v in all_varyings {
    vary_parts.push(
      "@location(" + i.to_string() + ")" + v.name + ":" + v.type_ + ",",
    )
  }
  let vary_body = "@builtin(position)clipPos:vec4f," +
    join_with(vary_parts, "\n")
  let has_material_ubo = template.base_material_ubo_fields.length() > 0
  let mesh_fields : Array[UboField] = []
  for field in template.base_mesh_ubo_fields {
    mesh_fields.push(field)
  }
  let material_fields : Array[UboField] = []
  if has_material_ubo {
    for field in template.base_material_ubo_fields {
      material_fields.push(field)
    }
  }
  for f in sorted {
    match f.ubo_fields {
      Some(fields) =>
        if fields.length() > 0 {
          if has_material_ubo {
            for field in fields {
              material_fields.push(field)
            }
          } else {
            for field in fields {
              mesh_fields.push(field)
            }
          }
        }
      None => ()
    }
  }
  let mesh_ubo_spec = compute_ubo_layout(mesh_fields)
  let material_ubo_spec = if has_material_ubo {
    Some(compute_ubo_layout(material_fields))
  } else {
    None
  }
  let mesh_bgl : Array[@gpu.BindGroupLayoutEntry] = [
    {
      binding: 0,
      visibility: STAGE_VERTEX | STAGE_FRAGMENT,
      resource: @gpu.BindGroupLayoutEntryResource::Buffer(
        @gpu.BufferBindingLayout::default(),
      ),
    },
  ]
  if has_material_ubo {
    mesh_bgl.push({
      binding: 1,
      visibility: STAGE_FRAGMENT,
      resource: @gpu.BindGroupLayoutEntryResource::Buffer(
        @gpu.BufferBindingLayout::default(),
      ),
    })
  }
  let shadow_bgl : Array[@gpu.BindGroupLayoutEntry] = []
  let v_decls : Array[String] = []
  let f_decls : Array[String] = []
  let mb = if has_material_ubo { 2 } else { 1 }
  let sb = 0
  fn add_binding(
    binding : BindingDecl,
    mesh_bgl : Array[@gpu.BindGroupLayoutEntry],
    shadow_bgl : Array[@gpu.BindGroupLayoutEntry],
    v_decls : Array[String],
    f_decls : Array[String],
    mb : Ref[Int32],
    sb : Ref[Int32],
  ) -> Unit {
    let is_shadow = binding.group == Some(Shadow)
    let b = if is_shadow { sb.val + 1 } else { mb.val + 1 }
    if is_shadow {
      sb.val = b
    } else {
      mb.val = b
    }
    let g = if is_shadow { 2 } else { 1 }
    let entry = binding_entry_for(binding, b - 1)
    if is_shadow {
      shadow_bgl.push(entry)
    } else {
      mesh_bgl.push(entry)
    }
    let w = binding_wgsl(binding, g, b - 1)
    if (binding.visibility & STAGE_VERTEX) != 0 {
      v_decls.push(w)
    }
    if (binding.visibility & STAGE_FRAGMENT) != 0 {
      f_decls.push(w)
    }
  }
  let mb_ref = Ref::{ val: mb, }
  let sb_ref = Ref::{ val: sb, }
  for d in template.base_vertex_bindings {
    add_binding(d, mesh_bgl, shadow_bgl, v_decls, f_decls, mb_ref, sb_ref)
  }
  for f in sorted {
    match f.vertex_bindings {
      Some(bindings) =>
        for d in bindings {
          add_binding(d, mesh_bgl, shadow_bgl, v_decls, f_decls, mb_ref, sb_ref)
        }
      None => ()
    }
  }
  for d in template.base_bindings {
    add_binding(d, mesh_bgl, shadow_bgl, v_decls, f_decls, mb_ref, sb_ref)
  }
  let groups_order : Array[BindingGroup] = [Mesh, Shadow]
  for group in groups_order {
    for f in sorted {
      match f.bindings {
        Some(bindings) =>
          for d in bindings {
            let decl_group = d.group.unwrap_or(Mesh)
            if decl_group == group {
              add_binding(
                d, mesh_bgl, shadow_bgl, v_decls, f_decls, mb_ref, sb_ref,
              )
            }
          }
        None => ()
      }
    }
  }
  let _ = mb
  let _ = sb
  let fragment_ids : Array[String] = []
  for f in sorted {
    fragment_ids.push(f.id)
  }
  let fragment_key = join_with(fragment_ids, "|")
  let vertex_inputs = join_with(input_lines, "\n")
  let v_params = if v_builtins.length() > 0 {
    join_with(v_builtins, "\n") + "\n" + vertex_inputs
  } else {
    vertex_inputs
  }
  let mesh_struct = "struct MeshUniforms{" + mesh_ubo_spec.struct_body + "}"
  let material_struct = match material_ubo_spec {
    Some(spec) =>
      "struct MaterialUniforms{" +
      spec.struct_body +
      "}@group(1)@binding(1)var<uniform>material:MaterialUniforms;"
    None => ""
  }
  let mut vertex_wgsl = replace_sections(
    template.vertex_template,
    vertex_sections,
    [
      scene_ubo_wgsl,
      mesh_struct,
      "struct VertexInput{" + vertex_inputs + "}",
      "struct VertexOutput{" + vary_body + "}",
      join_with(v_decls, "\n"),
      v_params,
      join_with(v_helpers, "\n"),
    ],
  )
  vertex_wgsl = inject_slots(vertex_wgsl, sorted, true)
  let mut fragment_wgsl = replace_sections(
    template.fragment_template,
    fragment_sections,
    [
      scene_ubo_wgsl,
      mesh_struct + material_struct,
      "struct FragmentInput{" + vary_body + "}",
      join_with(helpers, "\n"),
      join_with(f_decls, "\n"),
    ],
  )
  fragment_wgsl = inject_slots(fragment_wgsl, sorted, false)
  {
    vertex_wgsl,
    fragment_wgsl,
    mesh_bgl_descriptor: @gpu.BindGroupLayoutDescriptor::new(mesh_bgl),
    shadow_bgl_descriptor: if shadow_bgl.length() > 0 {
      Some(@gpu.BindGroupLayoutDescriptor::new(shadow_bgl))
    } else {
      None
    },
    vertex_buffer_layouts,
    vertex_buffer_attributes,
    mesh_ubo_spec,
    material_ubo_spec,
    fragment_key,
    prim: None,
  }
}

///|
/// Applies the optional post-compose patches of the sorted fragments.
pub fn apply_post_compose(
  shader : ComposedShader,
  fragments : Array[ShaderFragment],
) -> ComposedShader {
  let mut out = shader
  for f in fragments {
    match f.post_compose {
      Some(patch) => out = patch(out)
      None => ()
    }
  }
  out
}
