// Pure MoonBit descriptors for the gpu contract. All fields are plain data;
// the JS backend converts them to WebGPU JS object literals at the boundary.

// --- shared geometry / color ---

///|
pub(all) struct Extent3D {
  width : Int32
  height : Int32
  depth_or_array_layers : Int32
}

///|
pub fn Extent3D::new(
  width : Int32,
  height : Int32,
  depth_or_array_layers~ : Int32 = 1,
) -> Extent3D {
  { width, height, depth_or_array_layers, }
}

///|
pub(all) struct Origin3D {
  x : Int32
  y : Int32
  z : Int32
}

///|
pub fn Origin3D::new(
  x~ : Int32 = 0,
  y~ : Int32 = 0,
  z~ : Int32 = 0,
) -> Origin3D {
  { x, y, z, }
}

///|
pub(all) struct Color {
  r : Double
  g : Double
  b : Double
  a : Double
}

///|
pub fn Color::new(
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Color {
  { r, g, b, a, }
}

// --- adapter / device ---

///|
pub(all) struct RequestAdapterOptions {
  power_preference : PowerPreference?
  force_fallback_adapter : Bool
}

///|
pub fn RequestAdapterOptions::default() -> RequestAdapterOptions {
  { power_preference: None, force_fallback_adapter: false, }
}

///|
pub(all) struct RequestDeviceDescriptor {
  label : String
  required_features : GpuFeatures
  required_limits : GpuLimits
}

///|
pub fn RequestDeviceDescriptor::default() -> RequestDeviceDescriptor {
  {
    label: "",
    required_features: GpuFeatures::empty(),
    required_limits: GpuLimits::default(),
  }
}

// --- buffers / textures / samplers ---

///|
pub(all) struct BufferDescriptor {
  label : String
  size : Int64
  usage : Int32
  mapped_at_creation : Bool
}

///|
pub fn BufferDescriptor::new(
  size : Int64,
  usage : Int32,
  label~ : String = "",
  mapped_at_creation~ : Bool = false,
) -> BufferDescriptor {
  { label, size, usage, mapped_at_creation, }
}

///|
pub(all) struct TextureDescriptor {
  label : String
  size : Extent3D
  format : TextureFormat
  usage : Int32
  mip_level_count : Int32
  sample_count : Int32
  dimension : TextureDimension
  view_formats : Array[TextureFormat]
}

///|
pub fn TextureDescriptor::new(
  size : Extent3D,
  format : TextureFormat,
  usage : Int32,
  label~ : String = "",
  mip_level_count~ : Int32 = 1,
  sample_count~ : Int32 = 1,
  dimension~ : TextureDimension = TextureDimension::D2D,
  view_formats~ : Array[TextureFormat] = [],
) -> TextureDescriptor {
  {
    label,
    size,
    format,
    usage,
    mip_level_count,
    sample_count,
    dimension,
    view_formats,
  }
}

///|
pub(all) struct TextureViewDescriptor {
  label : String
  format : TextureFormat?
  dimension : TextureViewDimension?
  aspect : TextureAspect
  base_mip_level : Int32
  mip_level_count : Int32?
  base_array_layer : Int32
  array_layer_count : Int32?
}

///|
pub fn TextureViewDescriptor::default() -> TextureViewDescriptor {
  {
    label: "",
    format: None,
    dimension: None,
    aspect: TextureAspect::All,
    base_mip_level: 0,
    mip_level_count: None,
    base_array_layer: 0,
    array_layer_count: None,
  }
}

///|
pub(all) struct SamplerDescriptor {
  label : String
  address_mode_u : AddressMode
  address_mode_v : AddressMode
  address_mode_w : AddressMode
  mag_filter : FilterMode
  min_filter : FilterMode
  mipmap_filter : MipmapFilterMode
  lod_min_clamp : Double
  lod_max_clamp : Double
  max_anisotropy : Int32
}

///|
pub fn SamplerDescriptor::default() -> SamplerDescriptor {
  {
    label: "",
    address_mode_u: AddressMode::ClampToEdge,
    address_mode_v: AddressMode::ClampToEdge,
    address_mode_w: AddressMode::ClampToEdge,
    mag_filter: FilterMode::Nearest,
    min_filter: FilterMode::Nearest,
    mipmap_filter: MipmapFilterMode::Nearest,
    lod_min_clamp: 0.0,
    lod_max_clamp: 32.0,
    max_anisotropy: 1,
  }
}

// --- shader modules / bind groups / pipelines ---

///|
pub(all) struct ShaderModuleDescriptor {
  label : String
  code : String
}

///|
pub fn ShaderModuleDescriptor::new(
  code : String,
  label~ : String = "",
) -> ShaderModuleDescriptor {
  { label, code, }
}

///|
pub(all) struct BufferBindingLayout {
  type_ : BufferBindingType
  has_dynamic_offset : Bool
  min_binding_size : Int64
}

///|
pub fn BufferBindingLayout::default() -> BufferBindingLayout {
  {
    type_: BufferBindingType::Uniform,
    has_dynamic_offset: false,
    min_binding_size: 0L,
  }
}

///|
pub(all) struct SamplerBindingLayout {
  type_ : SamplerBindingType
}

///|
pub fn SamplerBindingLayout::default() -> SamplerBindingLayout {
  { type_: SamplerBindingType::Filtering, }
}

///|
pub(all) struct TextureBindingLayout {
  sample_type : TextureSampleType
  view_dimension : TextureViewDimension
  multisampled : Bool
}

///|
pub fn TextureBindingLayout::default() -> TextureBindingLayout {
  {
    sample_type: TextureSampleType::Float,
    view_dimension: TextureViewDimension::D2D,
    multisampled: false,
  }
}

///|
pub(all) struct StorageTextureBindingLayout {
  access : StorageTextureAccess
  format : TextureFormat
  view_dimension : TextureViewDimension
}

///|
pub(all) struct BindGroupLayoutEntry {
  binding : Int32
  visibility : Int32
  buffer : BufferBindingLayout?
  sampler : SamplerBindingLayout?
  texture : TextureBindingLayout?
  storage_texture : StorageTextureBindingLayout?
}

///|
pub(all) struct BindGroupLayoutDescriptor {
  label : String
  entries : Array[BindGroupLayoutEntry]
}

///|
pub fn BindGroupLayoutDescriptor::new(
  entries : Array[BindGroupLayoutEntry],
  label~ : String = "",
) -> BindGroupLayoutDescriptor {
  { label, entries, }
}

///|
pub(all) struct BufferBinding {
  buffer : Buffer
  offset : Int64
  size : Int64?
}

///|
/// Creates a buffer binding. With no `size`, WebGPU binds from `offset` to the
/// end of the buffer.
pub fn BufferBinding::new(
  buffer : Buffer,
  offset~ : Int64 = 0L,
  size? : Int64,
) -> BufferBinding {
  { buffer, offset, size, }
}

///|
pub(all) struct BindGroupEntry {
  binding : Int32
  buffer : BufferBinding?
  sampler : Sampler?
  texture_view : TextureView?
}

///|
pub(all) struct BindGroupDescriptor {
  label : String
  layout : BindGroupLayout
  entries : Array[BindGroupEntry]
}

///|
pub(all) struct PipelineLayoutDescriptor {
  label : String
  bind_group_layouts : Array[BindGroupLayout]
}

///|
pub fn PipelineLayoutDescriptor::new(
  bind_group_layouts : Array[BindGroupLayout],
  label~ : String = "",
) -> PipelineLayoutDescriptor {
  { label, bind_group_layouts, }
}

///|
pub(all) struct BlendComponent {
  src_factor : BlendFactor
  dst_factor : BlendFactor
  operation : BlendOperation
}

///|
pub fn BlendComponent::default() -> BlendComponent {
  {
    src_factor: BlendFactor::One,
    dst_factor: BlendFactor::Zero,
    operation: BlendOperation::Add,
  }
}

///|
pub(all) struct BlendState {
  color : BlendComponent
  alpha : BlendComponent
}

///|
pub fn BlendState::default() -> BlendState {
  { color: BlendComponent::default(), alpha: BlendComponent::default(), }
}

///|
pub(all) struct ColorTargetState {
  format : TextureFormat
  blend : BlendState?
  write_mask : Int32
}

///|
pub fn ColorTargetState::new(
  format : TextureFormat,
  blend? : BlendState,
  write_mask~ : Int32 = COLOR_WRITE_ALL,
) -> ColorTargetState {
  { format, blend, write_mask, }
}

///|
pub(all) struct VertexAttribute {
  format : VertexFormat
  offset : Int64
  shader_location : Int32
}

///|
pub(all) struct VertexBufferLayout {
  array_stride : Int64
  step_mode : VertexStepMode
  attributes : Array[VertexAttribute]
}

///|
pub(all) struct VertexState {
  shader_module : ShaderModule
  entry_point : String
  buffers : Array[VertexBufferLayout]
}

///|
pub(all) struct FragmentState {
  shader_module : ShaderModule
  entry_point : String
  targets : Array[ColorTargetState?]
}

///|
pub(all) struct PrimitiveState {
  topology : PrimitiveTopology
  strip_index_format : IndexFormat?
  front_face : FrontFace
  cull_mode : CullMode
  unclipped_depth : Bool
}

///|
pub fn PrimitiveState::default() -> PrimitiveState {
  {
    topology: PrimitiveTopology::TriangleList,
    strip_index_format: None,
    front_face: FrontFace::Ccw,
    cull_mode: CullMode::None,
    unclipped_depth: false,
  }
}

///|
pub(all) struct StencilFaceState {
  compare : CompareFunction
  fail_op : StencilOperation
  depth_fail_op : StencilOperation
  pass_op : StencilOperation
}

///|
pub fn StencilFaceState::default() -> StencilFaceState {
  {
    compare: CompareFunction::Always,
    fail_op: StencilOperation::Keep,
    depth_fail_op: StencilOperation::Keep,
    pass_op: StencilOperation::Keep,
  }
}

///|
pub(all) struct DepthStencilState {
  format : TextureFormat
  depth_write_enabled : Bool
  depth_compare : CompareFunction
  stencil_front : StencilFaceState
  stencil_back : StencilFaceState
  stencil_read_mask : Int32
  stencil_write_mask : Int32
  depth_bias : Int32
  depth_bias_slope_scale : Double
  depth_bias_clamp : Double
}

///|
pub fn DepthStencilState::new(
  format : TextureFormat,
  depth_write_enabled~ : Bool = false,
  depth_compare~ : CompareFunction = CompareFunction::Always,
) -> DepthStencilState {
  {
    format,
    depth_write_enabled,
    depth_compare,
    stencil_front: StencilFaceState::default(),
    stencil_back: StencilFaceState::default(),
    stencil_read_mask: 0xffffffff,
    stencil_write_mask: 0xffffffff,
    depth_bias: 0,
    depth_bias_slope_scale: 0.0,
    depth_bias_clamp: 0.0,
  }
}

///|
pub(all) struct MultisampleState {
  count : Int32
  mask : Int32
  alpha_to_coverage_enabled : Bool
}

///|
pub fn MultisampleState::default() -> MultisampleState {
  { count: 1, mask: 0xffffffff, alpha_to_coverage_enabled: false, }
}

///|
pub(all) struct RenderPipelineDescriptor {
  label : String
  layout : PipelineLayout?
  vertex : VertexState
  primitive : PrimitiveState
  depth_stencil : DepthStencilState?
  multisample : MultisampleState
  fragment : FragmentState?
}

///|
pub(all) struct ComputePipelineDescriptor {
  label : String
  layout : PipelineLayout?
  shader_module : ShaderModule
  entry_point : String
}

// --- command encoding ---

///|
pub(all) struct CommandEncoderDescriptor {
  label : String
}

///|
pub fn CommandEncoderDescriptor::default() -> CommandEncoderDescriptor {
  { label: "", }
}

///|
pub(all) struct RenderPassColorAttachment {
  view : TextureView
  resolve_target : TextureView?
  clear_value : Color
  load_op : LoadOp
  store_op : StoreOp
}

///|
pub(all) struct RenderPassDepthStencilAttachment {
  view : TextureView
  depth_clear_value : Double
  depth_load_op : LoadOp
  depth_store_op : StoreOp
  depth_read_only : Bool
  stencil_clear_value : Int32
  stencil_load_op : LoadOp
  stencil_store_op : StoreOp
  stencil_read_only : Bool
}

///|
pub(all) struct RenderPassDescriptor {
  label : String
  color_attachments : Array[RenderPassColorAttachment]
  depth_stencil_attachment : RenderPassDepthStencilAttachment?
}

///|
pub(all) struct ComputePassDescriptor {
  label : String
}

///|
pub fn ComputePassDescriptor::default() -> ComputePassDescriptor {
  { label: "", }
}

///|
pub(all) struct QuerySetDescriptor {
  label : String
  type_ : QueryType
  count : Int32
}

///|
/// Offset/layout of texel data inside a buffer (`GPUTexelCopyBufferLayout`).
pub(all) struct TexelCopyBufferLayout {
  offset : Int64
  bytes_per_row : Int32?
  rows_per_image : Int32?
}

///|
/// A buffer plus texel layout (`GPUTexelCopyBufferInfo`).
pub(all) struct TexelCopyBufferInfo {
  buffer : Buffer
  offset : Int64
  bytes_per_row : Int32?
  rows_per_image : Int32?
}

///|
pub(all) struct TexelCopyTextureInfo {
  texture : Texture
  mip_level : Int32
  origin : Origin3D
  aspect : TextureAspect
}

// --- surface ---

///|
pub(all) struct SurfaceConfiguration {
  device : Device
  format : TextureFormat
  usage : Int32
  alpha_mode : CanvasAlphaMode
}

///|
pub fn SurfaceConfiguration::new(
  device : Device,
  format : TextureFormat,
  usage~ : Int32 = TEXTURE_USAGE_RENDER_ATTACHMENT,
  alpha_mode~ : CanvasAlphaMode = CanvasAlphaMode::Premultiplied,
) -> SurfaceConfiguration {
  { device, format, usage, alpha_mode, }
}
