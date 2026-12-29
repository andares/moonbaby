// Canonical string descriptions used to compare composed layouts against the
// pinned upstream golden data (field-by-field structural comparison).

///|
fn join_strings(items : Array[String], separator : String) -> String {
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
pub fn describe_offsets(offsets : Map[String, Int32]) -> String {
  let keys : Array[String] = []
  for key, _ in offsets {
    keys.push(key)
  }
  keys.sort_by(fn(a, b) { lex_compare(a, b) })
  let parts : Array[String] = []
  for key in keys {
    parts.push(key + "=" + offsets.get(key).unwrap().to_string())
  }
  join_strings(parts, ",")
}

///|
pub fn describe_bgl(descriptor : @gpu.BindGroupLayoutDescriptor) -> String {
  let entries : Array[String] = []
  for entry in descriptor.entries {
    let parts : Array[String] = [
      "binding=" + entry.binding.to_string(),
      "visibility=" + entry.visibility.to_string(),
    ]
    match entry.resource {
      Buffer(layout) => parts.push("buffer=" + layout.type_.to_string())
      Texture(layout) =>
        parts.push(
          "texture=" +
          layout.sample_type.to_string() +
          "," +
          layout.view_dimension.to_string(),
        )
      Sampler(layout) => parts.push("sampler=" + layout.type_.to_string())
      StorageTexture(layout) =>
        parts.push(
          "storageTexture=" +
          layout.access.to_string() +
          "," +
          layout.format.to_string(),
        )
      ExternalTexture => parts.push("externalTexture")
    }
    entries.push(join_strings(parts, "|"))
  }
  join_strings(entries, ";")
}

///|
pub fn describe_vertex_layouts(
  layouts : Array[@gpu.VertexBufferLayout],
) -> String {
  let parts : Array[String] = []
  for layout in layouts {
    let attrs : Array[String] = []
    for attr in layout.attributes {
      attrs.push(
        attr.shader_location.to_string() +
        ":" +
        attr.offset.to_string() +
        ":" +
        attr.format.to_string(),
      )
    }
    parts.push(
      "stride=" +
      layout.array_stride.to_string() +
      "|step=" +
      layout.step_mode.to_string() +
      "|attrs=" +
      join_strings(attrs, ","),
    )
  }
  join_strings(parts, ";")
}

///|
pub fn golden_of_composed(
  id : String,
  composed : ComposedShader,
) -> ShaderGolden {
  let shadow = match composed.shadow_bgl_descriptor {
    Some(desc) => describe_bgl(desc)
    None => ""
  }
  let (mat_present, mat_total, mat_body, mat_offsets) = match
    composed.material_ubo_spec {
    Some(spec) =>
      (true, spec.total_bytes, spec.struct_body, describe_offsets(spec.offsets))
    None => (false, 0, "", "")
  }
  {
    id,
    vertex_wgsl: composed.vertex_wgsl,
    fragment_wgsl: composed.fragment_wgsl,
    fragment_key: composed.fragment_key,
    mesh_bgl: describe_bgl(composed.mesh_bgl_descriptor),
    shadow_bgl: shadow,
    vertex_layouts: describe_vertex_layouts(composed.vertex_buffer_layouts),
    mesh_ubo_total: composed.mesh_ubo_spec.total_bytes,
    mesh_ubo_body: composed.mesh_ubo_spec.struct_body,
    mesh_ubo_offsets: describe_offsets(composed.mesh_ubo_spec.offsets),
    material_ubo_present: mat_present,
    material_ubo_total: mat_total,
    material_ubo_body: mat_body,
    material_ubo_offsets: mat_offsets,
  }
}

///|
pub fn golden_of_ubo(id : String, spec : UboSpec) -> UboGolden {
  {
    id,
    total: spec.total_bytes,
    body: spec.struct_body,
    offsets: describe_offsets(spec.offsets),
  }
}
