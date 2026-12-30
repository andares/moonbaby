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
pub(all) struct Origin2D {
  x : Int32
  y : Int32
}

///|
pub fn Origin2D::new(x~ : Int32 = 0, y~ : Int32 = 0) -> Origin2D {
  { x, y, }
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
  feature_level : String?
  xr_compatible : Bool
}

///|
pub fn RequestAdapterOptions::default() -> RequestAdapterOptions {
  {
    power_preference: None,
    force_fallback_adapter: false,
    feature_level: None,
    xr_compatible: false,
  }
}

///|
pub(all) struct RequestDeviceDescriptor {
  label : String
  required_features : GpuFeatures
  /// `None` omits `requiredLimits` from `adapter.requestDevice()` (browser
  /// default limits); `Some(limits)` requests that structured limit set.
  required_limits : GpuLimits?
  default_queue_label : String?
}

///|
pub fn RequestDeviceDescriptor::default() -> RequestDeviceDescriptor {
  {
    label: "",
    required_features: GpuFeatures::empty(),
    required_limits: None,
    default_queue_label: None,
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
  texture_binding_view_dimension : TextureViewDimension?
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
  texture_binding_view_dimension? : TextureViewDimension,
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
    texture_binding_view_dimension,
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
  usage : Int32?
  swizzle : String?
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
    usage: None,
    swizzle: None,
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
  compare : CompareFunction?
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
    compare: None,
  }
}

// --- shader modules / bind groups / pipelines ---

///|
pub(all) struct ShaderModuleCompilationHint {
  entry_point : String
  layout : PipelineLayout?
}

///|
pub(all) struct ShaderModuleDescriptor {
  label : String
  code : String
  compilation_hints : Array[ShaderModuleCompilationHint]
}

///|
pub fn ShaderModuleDescriptor::new(
  code : String,
  label~ : String = "",
  compilation_hints~ : Array[ShaderModuleCompilationHint] = [],
) -> ShaderModuleDescriptor {
  { label, code, compilation_hints, }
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

///|
/// The single resource kind described by a bind group layout entry.
/// WebGPU requires exactly one of these kinds per entry; the enum makes
/// invalid combinations unrepresentable.
pub(all) enum BindGroupLayoutEntryResource {
  Buffer(BufferBindingLayout)
  Sampler(SamplerBindingLayout)
  Texture(TextureBindingLayout)
  StorageTexture(StorageTextureBindingLayout)
  ExternalTexture
}

///|
pub(all) struct BindGroupLayoutEntry {
  binding : Int32
  visibility : Int32
  resource : BindGroupLayoutEntryResource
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
/// The single resource bound by a bind group entry. WebGPU requires exactly
/// one resource per entry; the enum makes invalid combinations unrepresentable.
pub(all) enum BindingResource {
  Buffer(BufferBinding)
  Sampler(Sampler)
  TextureView(TextureView)
  ExternalTexture(ExternalTexture)
}

///|
pub(all) struct BindGroupEntry {
  binding : Int32
  resource : BindingResource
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
  bind_group_layouts : Array[BindGroupLayout?]
  immediate_size : Int32?
}

///|
pub fn PipelineLayoutDescriptor::new(
  bind_group_layouts : Array[BindGroupLayout?],
  label~ : String = "",
  immediate_size? : Int32,
) -> PipelineLayoutDescriptor {
  { label, bind_group_layouts, immediate_size, }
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
/// One pipeline-overridable shader constant value.
pub(all) struct ConstantEntry {
  key : String
  value : Double
}

///|
pub(all) struct VertexState {
  shader_module : ShaderModule
  entry_point : String?
  buffers : Array[VertexBufferLayout?]
  constants : Array[ConstantEntry]
}

///|
pub(all) struct FragmentState {
  shader_module : ShaderModule
  entry_point : String?
  targets : Array[ColorTargetState?]
  constants : Array[ConstantEntry]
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
  entry_point : String?
  constants : Array[ConstantEntry]
}

// --- command encoding ---

///|
pub(all) struct CommandBufferDescriptor {
  label : String
}

///|
pub fn CommandBufferDescriptor::default() -> CommandBufferDescriptor {
  { label: "", }
}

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
  depth_slice : Int32?
}

///|
pub(all) struct RenderPassDepthStencilAttachment {
  view : TextureView
  depth_clear_value : Double?
  depth_load_op : LoadOp?
  depth_store_op : StoreOp?
  depth_read_only : Bool
  stencil_clear_value : Int32?
  stencil_load_op : LoadOp?
  stencil_store_op : StoreOp?
  stencil_read_only : Bool
}

///|

///|
/// GPU timestamp write locations shared by render and compute passes.
pub(all) struct PassTimestampWrites {
  query_set : QuerySet
  beginning_of_pass_write_index : Int32?
  end_of_pass_write_index : Int32?
}

///|
pub(all) struct RenderPassDescriptor {
  label : String
  color_attachments : Array[RenderPassColorAttachment?]
  depth_stencil_attachment : RenderPassDepthStencilAttachment?
  occlusion_query_set : QuerySet?
  timestamp_writes : PassTimestampWrites?
  max_draw_count : Int64?
}

///|
pub(all) struct ComputePassDescriptor {
  label : String
  timestamp_writes : PassTimestampWrites?
}

///|
pub fn ComputePassDescriptor::default() -> ComputePassDescriptor {
  { label: "", timestamp_writes: None, }
}

///|
/// `GPUExternalTextureDescriptor`: imports an external image (video/frame) as a
/// GPU external texture.
pub(all) struct ExternalTextureDescriptor {
  label : String
  source : ExternalImageSource
  color_space : ColorSpace?
}

///|
/// `GPURenderBundleEncoderDescriptor`.
pub(all) struct RenderBundleEncoderDescriptor {
  label : String
  color_formats : Array[TextureFormat?]
  depth_stencil_format : TextureFormat?
  sample_count : Int32
  depth_read_only : Bool
  stencil_read_only : Bool
}

///|
pub fn RenderBundleEncoderDescriptor::new(
  color_formats : Array[TextureFormat?],
  label~ : String = "",
  depth_stencil_format~ : TextureFormat? = None,
  sample_count~ : Int32 = 1,
  depth_read_only~ : Bool = false,
  stencil_read_only~ : Bool = false,
) -> RenderBundleEncoderDescriptor {
  {
    label,
    color_formats,
    depth_stencil_format,
    sample_count,
    depth_read_only,
    stencil_read_only,
  }
}

///|
pub(all) struct RenderBundleDescriptor {
  label : String
}

///|
pub fn RenderBundleDescriptor::default() -> RenderBundleDescriptor {
  { label: "", }
}

///|
/// `GPUCopyExternalImageSourceInfo`.
pub(all) struct CopyExternalImageSourceInfo {
  source : ExternalImageSource
  origin : Origin2D?
  flip_y : Bool
}

///|
/// `GPUCopyExternalImageDestInfo`.
pub(all) struct CopyExternalImageDestInfo {
  texture : Texture
  mip_level : Int32
  origin : Origin3D
  aspect : TextureAspect
  color_space : ColorSpace?
  premultiplied_alpha : Bool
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
  view_formats : Array[TextureFormat]
  color_space : ColorSpace?
  tone_mapping : CanvasToneMappingMode?
}

///|
pub fn SurfaceConfiguration::new(
  device : Device,
  format : TextureFormat,
  usage~ : Int32 = TEXTURE_USAGE_RENDER_ATTACHMENT,
  alpha_mode~ : CanvasAlphaMode = CanvasAlphaMode::Premultiplied,
  view_formats~ : Array[TextureFormat] = [],
  color_space? : ColorSpace,
  tone_mapping? : CanvasToneMappingMode,
) -> SurfaceConfiguration {
  {
    device,
    format,
    usage,
    alpha_mode,
    view_formats,
    color_space,
    tone_mapping,
  }
}

///|
/// Backend-returned surface configuration. `device_id` is resolved to a
/// contract `Device` handle by `Surface::get_configuration`.
pub(all) struct SurfaceConfigurationInfo {
  device_id : Int32
  format : TextureFormat
  usage : Int32
  alpha_mode : CanvasAlphaMode
  view_formats : Array[TextureFormat]
  color_space : ColorSpace
  tone_mapping : CanvasToneMappingMode?
}
