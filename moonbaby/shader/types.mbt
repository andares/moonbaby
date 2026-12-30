// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/shader/fragment-types.ts, src/shader/ubo-layout.ts.

///|
/// Scalar / vector / matrix / fixed-array types allowed in a UBO field.
/// The `ArrayVec4U32` variant models `array<vec4<u32>, N>`.
pub(all) enum WgslScalarType {
  F32
  U32
  I32
  Vec2F32
  Vec3F32
  Vec4F32
  Vec4U32
  Mat4x4F32
  ArrayVec4U32(Int32)
}

///|
pub fn WgslScalarType::wgsl_name(self : WgslScalarType) -> String {
  match self {
    F32 => "f32"
    U32 => "u32"
    I32 => "i32"
    Vec2F32 => "vec2<f32>"
    Vec3F32 => "vec3<f32>"
    Vec4F32 => "vec4<f32>"
    Vec4U32 => "vec4<u32>"
    Mat4x4F32 => "mat4x4<f32>"
    ArrayVec4U32(n) => "array<vec4<u32>, " + n.to_string() + ">"
  }
}

///|
/// One field in a UBO struct.
pub(all) struct UboField {
  name : String
  type_ : WgslScalarType
}

///|
pub fn UboField::new(name : String, type_ : WgslScalarType) -> UboField {
  { name, type_, }
}

///|
/// Computed byte layout for a UBO struct.
pub(all) struct UboSpec {
  total_bytes : Int32
  offsets : Map[String, Int32]
  struct_body : String
}

///|
/// One vertex input attribute fed by a vertex buffer layout.
pub(all) struct VertexAttribute {
  name : String
  wgsl_type : String
  gpu_format : @gpu.VertexFormat
  array_stride : Int64
  step_mode : @gpu.VertexStepMode?
  buffer_group : String?
  offset : Int64?
}

///|
pub fn VertexAttribute::new(
  name : String,
  wgsl_type : String,
  gpu_format : @gpu.VertexFormat,
  array_stride : Int64,
  step_mode? : @gpu.VertexStepMode,
  buffer_group? : String,
  offset? : Int64,
) -> VertexAttribute {
  {
    name,
    wgsl_type,
    gpu_format,
    array_stride,
    step_mode,
    buffer_group,
    offset,
  }
}

///|
/// One vertex-to-fragment varying.
pub(all) struct Varying {
  name : String
  type_ : String
}

///|
pub fn Varying::new(name : String, type_ : String) -> Varying {
  { name, type_, }
}

///|
/// One `@builtin` vertex function parameter supplied by a fragment.
pub(all) struct VertexBuiltin {
  name : String
  builtin : String
  type_ : String
}

///|
pub fn VertexBuiltin::new(
  name : String,
  builtin : String,
  type_ : String,
) -> VertexBuiltin {
  { name, builtin, type_, }
}

///|
/// Which bind group a fragment binding lands in (`mesh` = group 1, `shadow` = group 2).
#derive(Eq, Debug)
pub(all) enum BindingGroup {
  Mesh
  Shadow
}

///|
pub(all) enum SamplerBindingKind {
  Sampler
  SamplerNonFiltering
  SamplerComparison
}

///|
/// What kind of GPU resource a binding declaration describes.
pub(all) enum BindingKind {
  UniformBuffer
  ReadOnlyStorageBuffer
  /// WGSL texture type (e.g. `texture_2d<f32>`) + optional sample type override.
  Texture(String, String?)
  Sampler(SamplerBindingKind)
  /// WGSL access ("read" | "write" | "read_write"), GPU access enum, GPU format and
  /// the WGSL format spelling.
  StorageTexture(String, @gpu.StorageTextureAccess, @gpu.TextureFormat, String)
}

///|
/// One bind-group entry contributed by a template or fragment.
pub(all) struct BindingDecl {
  name : String
  kind : BindingKind
  group : BindingGroup?
  visibility : Int32
}

///|
pub fn BindingDecl::new(
  name : String,
  kind : BindingKind,
  visibility : Int32,
  group? : BindingGroup,
) -> BindingDecl {
  { name, kind, group, visibility, }
}

///|
/// Convenience constructor for a group-1 uniform buffer binding.
pub fn BindingDecl::uniform_buffer(
  name : String,
  visibility : Int32,
) -> BindingDecl {
  BindingDecl::new(name, UniformBuffer, visibility)
}

///|
/// Convenience constructor for a group-1 `texture_2d<f32>` binding.
pub fn BindingDecl::texture_2d(
  name : String,
  visibility : Int32,
) -> BindingDecl {
  BindingDecl::new(name, Texture("texture_2d<f32>", None), visibility)
}

///|
/// Convenience constructor for a group-1 filtering sampler binding.
pub fn BindingDecl::sampler(name : String, visibility : Int32) -> BindingDecl {
  BindingDecl::new(name, Sampler(Sampler), visibility)
}

///|
/// One shader fragment: WGSL snippets, bindings, UBO fields and pipeline data.
pub(all) struct ShaderFragment {
  id : String
  mut alpha_blend : Bool?
  mut dependencies : Array[String]?
  mut vertex_attributes : Array[VertexAttribute]?
  mut varyings : Array[Varying]?
  mut vertex_bindings : Array[BindingDecl]?
  mut vertex_slots : Map[String, String]?
  mut pipeline_vertex_buffers : ((Int32) -> (
    Array[@gpu.VertexBufferLayout],
    Int32,
  ))?
  mut vertex_builtins : Array[VertexBuiltin]?
  mut vertex_helper_functions : String?
  mut ubo_fields : Array[UboField]?
  mut bindings : Array[BindingDecl]?
  mut helper_functions : String?
  mut fragment_slots : Map[String, String]?
  mut post_compose : ((ComposedShader) -> ComposedShader)?
}

///|
pub fn ShaderFragment::new(id : String) -> ShaderFragment {
  {
    id,
    alpha_blend: None,
    dependencies: None,
    vertex_attributes: None,
    varyings: None,
    vertex_bindings: None,
    vertex_slots: None,
    pipeline_vertex_buffers: None,
    vertex_builtins: None,
    vertex_helper_functions: None,
    ubo_fields: None,
    bindings: None,
    helper_functions: None,
    fragment_slots: None,
    post_compose: None,
  }
}

///|
/// A single-entry slot map for fragments that contribute exactly one snippet.
pub fn single_slot(slot : String, code : String) -> Map[String, String] {
  let map : Map[String, String] = Map([])
  map.set(slot, code)
  map
}

///|
/// One material-family shader template with slot markers.
pub(all) struct ShaderTemplate {
  vertex_template : String
  fragment_template : String
  base_mesh_ubo_fields : Array[UboField]
  base_material_ubo_fields : Array[UboField]
  base_vertex_attributes : Array[VertexAttribute]
  base_varyings : Array[Varying]
  base_bindings : Array[BindingDecl]
  base_vertex_bindings : Array[BindingDecl]
}

///|
pub fn ShaderTemplate::new(
  vertex_template : String,
  fragment_template : String,
  base_mesh_ubo_fields : Array[UboField],
  base_vertex_attributes : Array[VertexAttribute],
  base_varyings : Array[Varying],
  base_material_ubo_fields? : Array[UboField],
  base_bindings? : Array[BindingDecl],
  base_vertex_bindings? : Array[BindingDecl],
) -> ShaderTemplate {
  {
    vertex_template,
    fragment_template,
    base_mesh_ubo_fields,
    base_material_ubo_fields: base_material_ubo_fields.unwrap_or([]),
    base_vertex_attributes,
    base_varyings,
    base_bindings: base_bindings.unwrap_or([]),
    base_vertex_bindings: base_vertex_bindings.unwrap_or([]),
  }
}

///|
/// Result of composing a template and its fragments.
pub(all) struct ComposedShader {
  vertex_wgsl : String
  fragment_wgsl : String
  mesh_bgl_descriptor : @gpu.BindGroupLayoutDescriptor
  shadow_bgl_descriptor : @gpu.BindGroupLayoutDescriptor?
  vertex_buffer_layouts : Array[@gpu.VertexBufferLayout]
  vertex_buffer_attributes : Array[Array[String]]
  mesh_ubo_spec : UboSpec
  material_ubo_spec : UboSpec?
  fragment_key : String
  mut prim : @gpu.PrimitiveState?
}

///|
/// Returns a copy of `self` with a patched fragment WGSL source.
pub fn ComposedShader::with_fragment_wgsl(
  self : ComposedShader,
  fragment_wgsl : String,
) -> ComposedShader {
  {
    vertex_wgsl: self.vertex_wgsl,
    fragment_wgsl,
    mesh_bgl_descriptor: self.mesh_bgl_descriptor,
    shadow_bgl_descriptor: self.shadow_bgl_descriptor,
    vertex_buffer_layouts: self.vertex_buffer_layouts,
    vertex_buffer_attributes: self.vertex_buffer_attributes,
    mesh_ubo_spec: self.mesh_ubo_spec,
    material_ubo_spec: self.material_ubo_spec,
    fragment_key: self.fragment_key,
    prim: self.prim,
  }
}

///|
/// Composer failure kinds (upstream throws empty `Error` for duplicate ids,
/// missing dependencies and dependency cycles).
pub suberror ShaderError {
  DuplicateFragment(String)
  MissingDependency(String)
  CyclicDependency
}

///|
pub fn ShaderError::message(self : ShaderError) -> String {
  match self {
    DuplicateFragment(id) => "Duplicate shader fragment id: " + id
    MissingDependency(id) => "Missing shader fragment dependency: " + id
    CyclicDependency => "Cyclic shader fragment dependency"
  }
}

///|
/// Golden snapshot of one composed shader (upstream byte-exact WGSL plus
/// canonical layout descriptions).
pub(all) struct ShaderGolden {
  id : String
  vertex_wgsl : String
  fragment_wgsl : String
  fragment_key : String
  mesh_bgl : String
  shadow_bgl : String
  vertex_layouts : String
  mesh_ubo_total : Int32
  mesh_ubo_body : String
  mesh_ubo_offsets : String
  material_ubo_present : Bool
  material_ubo_total : Int32
  material_ubo_body : String
  material_ubo_offsets : String
}

///|
pub(all) struct UboGolden {
  id : String
  total : Int32
  body : String
  offsets : String
}

///|
/// Builds a slot map from key/value pairs.
pub fn slot_map(entries : Array[(String, String)]) -> Map[String, String] {
  let map : Map[String, String] = Map([])
  for pair in entries {
    map.set(pair.0, pair.1)
  }
  map
}
