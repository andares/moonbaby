// Flag constants, error/capability/limit types and small helpers for the
// pure MoonBit WebGPU-shaped gpu contract (js + wasm-gc).

// --- buffer usage flags (GPUBufferUsage) ---

///|
pub const BUFFER_USAGE_MAP_READ : Int32 = 0x0001

///|
pub const BUFFER_USAGE_MAP_WRITE : Int32 = 0x0002

///|
pub const BUFFER_USAGE_COPY_SRC : Int32 = 0x0004

///|
pub const BUFFER_USAGE_COPY_DST : Int32 = 0x0008

///|
pub const BUFFER_USAGE_INDEX : Int32 = 0x0010

///|
pub const BUFFER_USAGE_VERTEX : Int32 = 0x0020

///|
pub const BUFFER_USAGE_UNIFORM : Int32 = 0x0040

///|
pub const BUFFER_USAGE_STORAGE : Int32 = 0x0080

///|
pub const BUFFER_USAGE_INDIRECT : Int32 = 0x0100

///|
pub const BUFFER_USAGE_QUERY_RESOLVE : Int32 = 0x0200

// --- texture usage flags (GPUTextureUsage) ---

///|
pub const TEXTURE_USAGE_COPY_SRC : Int32 = 0x01

///|
pub const TEXTURE_USAGE_COPY_DST : Int32 = 0x02

///|
pub const TEXTURE_USAGE_TEXTURE_BINDING : Int32 = 0x04

///|
pub const TEXTURE_USAGE_STORAGE_BINDING : Int32 = 0x08

///|
pub const TEXTURE_USAGE_RENDER_ATTACHMENT : Int32 = 0x10

///|
pub const TEXTURE_USAGE_TRANSIENT_ATTACHMENT : Int32 = 0x20

// --- shader stage / map mode / color write flags ---

///|
pub const SHADER_STAGE_VERTEX : Int32 = 0x01

///|
pub const SHADER_STAGE_FRAGMENT : Int32 = 0x02

///|
pub const SHADER_STAGE_COMPUTE : Int32 = 0x04

///|
pub const MAP_MODE_READ : Int32 = 0x01

///|
pub const MAP_MODE_WRITE : Int32 = 0x02

///|
pub const COLOR_WRITE_RED : Int32 = 0x1

///|
pub const COLOR_WRITE_GREEN : Int32 = 0x2

///|
pub const COLOR_WRITE_BLUE : Int32 = 0x4

///|
pub const COLOR_WRITE_ALPHA : Int32 = 0x8

///|
pub const COLOR_WRITE_ALL : Int32 = 0xf

// --- errors ---

///|
/// Error categories the gpu contract exposes to upper layers.
#derive(Eq, Debug)
pub(all) enum GpuErrorKind {
  Validation
  OutOfMemory
  Internal
  DeviceLost
  Pipeline
  Unsupported
  Released
  Unknown
}

///|
pub fn GpuErrorKind::to_string(self : GpuErrorKind) -> String {
  match self {
    Validation => "validation"
    OutOfMemory => "out-of-memory"
    Internal => "internal"
    DeviceLost => "device-lost"
    Pipeline => "pipeline"
    Unsupported => "unsupported"
    Released => "released"
    Unknown => "unknown"
  }
}

///|
/// Maps `GPUDevice.lost` / device lost callback results.
#derive(Eq, Debug)
pub(all) struct DeviceLostInfo {
  reason : DeviceLostReason
  message : String
}

///|
/// Adapter identification (`GPUAdapter.info` / `GPUDevice.adapterInfo`).
#derive(Eq, Debug)
pub(all) struct GpuAdapterInfo {
  vendor : String
  architecture : String
  device : String
  description : String
  subgroup_min_size : Int32?
  subgroup_max_size : Int32?
  is_fallback_adapter : Bool
}

///|
/// Color space for canvas configuration and external texture imports
/// (`PredefinedColorSpace`: `"srgb"` / `"display-p3"`).
#derive(Eq, Debug)
pub(all) enum ColorSpace {
  Srgb
  DisplayP3
}

///|
pub fn ColorSpace::to_string(self : ColorSpace) -> String {
  match self {
    Srgb => "srgb"
    DisplayP3 => "display-p3"
  }
}

///|
pub fn ColorSpace::of_string(s : String) -> ColorSpace? {
  match s {
    "srgb" => Some(Srgb)
    "display-p3" => Some(DisplayP3)
    _ => None
  }
}

///|
/// A backend-neutral GPU error mapped from JS exceptions / promise rejections
/// (or injected by the mock backend).
#derive(Eq, Debug)
pub(all) struct GpuError {
  kind : GpuErrorKind
  message : String
}

///|
pub fn GpuError::new(kind : GpuErrorKind, message : String) -> GpuError {
  { kind, message, }
}

///|
pub fn GpuError::to_string(self : GpuError) -> String {
  self.kind.to_string() + ": " + self.message
}

// --- feature bits ---

///|
/// A set of WebGPU feature bits (bit positions come from the generated
/// `FEATURE_*` constants).
#derive(Eq, Debug)
pub(all) struct GpuFeatures {
  bits : Int64
}

///|
pub fn GpuFeatures::empty() -> GpuFeatures {
  { bits: 0L, }
}

///|
pub fn GpuFeatures::from_bits(bits : Int64) -> GpuFeatures {
  { bits, }
}

///|
pub fn GpuFeatures::bits(self : GpuFeatures) -> Int64 {
  self.bits
}

///|
/// Whether `feature` (a `FEATURE_*` bit mask) is enabled. A zero mask never
/// counts as enabled.
pub fn GpuFeatures::has(self : GpuFeatures, feature : Int64) -> Bool {
  feature != 0L && (self.bits & feature) == feature
}

///|
pub fn GpuFeatures::is_empty(self : GpuFeatures) -> Bool {
  self.bits == 0L
}

// --- limits ---

///|
/// WebGPU adapter/device limits in a backend-neutral struct.
#derive(Eq, Debug)
pub(all) struct GpuLimits {
  max_texture_dimension1d : Int64
  max_texture_dimension2d : Int64
  max_texture_dimension3d : Int64
  max_texture_array_layers : Int64
  max_bind_groups : Int64
  max_bind_groups_plus_vertex_buffers : Int64
  max_bindings_per_bind_group : Int64
  max_dynamic_uniform_buffers_per_pipeline_layout : Int64
  max_dynamic_storage_buffers_per_pipeline_layout : Int64
  max_sampled_textures_per_shader_stage : Int64
  max_samplers_per_shader_stage : Int64
  max_storage_buffers_per_shader_stage : Int64
  max_storage_textures_per_shader_stage : Int64
  max_uniform_buffers_per_shader_stage : Int64
  max_uniform_buffer_binding_size : Int64
  max_storage_buffer_binding_size : Int64
  min_uniform_buffer_offset_alignment : Int64
  min_storage_buffer_offset_alignment : Int64
  max_vertex_buffers : Int64
  max_buffer_size : Int64
  max_vertex_attributes : Int64
  max_vertex_buffer_array_stride : Int64
  max_inter_stage_shader_variables : Int64
  max_color_attachments : Int64
  max_color_attachment_bytes_per_sample : Int64
  max_compute_workgroup_storage_size : Int64
  max_compute_invocations_per_workgroup : Int64
  max_compute_workgroup_size_x : Int64
  max_compute_workgroup_size_y : Int64
  max_compute_workgroup_size_z : Int64
  max_compute_workgroups_per_dimension : Int64
  max_immediate_size : Int64
  max_storage_buffers_in_vertex_stage : Int64?
  max_storage_buffers_in_fragment_stage : Int64?
  max_storage_textures_in_vertex_stage : Int64?
  max_storage_textures_in_fragment_stage : Int64?
}

///|
/// The WebGPU default limits (used by the mock backend and as a baseline for
/// tests).
pub fn GpuLimits::default() -> GpuLimits {
  {
    max_texture_dimension1d: 8192L,
    max_texture_dimension2d: 8192L,
    max_texture_dimension3d: 2048L,
    max_texture_array_layers: 256L,
    max_bind_groups: 4L,
    max_bind_groups_plus_vertex_buffers: 24L,
    max_bindings_per_bind_group: 1000L,
    max_dynamic_uniform_buffers_per_pipeline_layout: 8L,
    max_dynamic_storage_buffers_per_pipeline_layout: 4L,
    max_sampled_textures_per_shader_stage: 16L,
    max_samplers_per_shader_stage: 16L,
    max_storage_buffers_per_shader_stage: 8L,
    max_storage_textures_per_shader_stage: 4L,
    max_uniform_buffers_per_shader_stage: 12L,
    max_uniform_buffer_binding_size: 65536L,
    max_storage_buffer_binding_size: 134217728L,
    min_uniform_buffer_offset_alignment: 256L,
    min_storage_buffer_offset_alignment: 256L,
    max_vertex_buffers: 8L,
    max_buffer_size: 268435456L,
    max_vertex_attributes: 16L,
    max_vertex_buffer_array_stride: 2048L,
    max_inter_stage_shader_variables: 16L,
    max_color_attachments: 8L,
    max_color_attachment_bytes_per_sample: 32L,
    max_compute_workgroup_storage_size: 16384L,
    max_compute_invocations_per_workgroup: 256L,
    max_compute_workgroup_size_x: 256L,
    max_compute_workgroup_size_y: 256L,
    max_compute_workgroup_size_z: 64L,
    max_compute_workgroups_per_dimension: 65535L,
    max_immediate_size: 0L,
    max_storage_buffers_in_vertex_stage: None,
    max_storage_buffers_in_fragment_stage: None,
    max_storage_textures_in_vertex_stage: None,
    max_storage_textures_in_fragment_stage: None,
  }
}

// --- shader compilation info (WGSL only) ---

///|
/// One message produced by WGSL compilation.
#derive(Eq, Debug)
pub(all) struct CompilationMessage {
  message : String
  kind : CompilationMessageKind
  line_num : Int32
  line_pos : Int32
  offset : Int32
  length : Int32
}

// --- surface capabilities ---

///|
#derive(Eq, Debug)
pub(all) struct SurfaceCapabilities {
  alpha_modes : Array[CanvasAlphaMode]
}

// --- resource kinds for release() ---

///|
/// Handle kinds accepted by `GpuBackend::resource_release`.
#derive(Eq, Debug)
pub(all) enum ResourceKind {
  Adapter
  TextureView
  Sampler
  ShaderModule
  BindGroupLayout
  BindGroup
  PipelineLayout
  RenderPipeline
  ComputePipeline
  CommandBuffer
  CommandEncoder
  RenderPassEncoder
  ComputePassEncoder
  RenderBundleEncoder
  RenderBundle
  ExternalTexture
  ExternalImageSource
  Surface
}

///|
pub fn ResourceKind::to_string(self : ResourceKind) -> String {
  match self {
    Adapter => "adapter"
    TextureView => "texture_view"
    Sampler => "sampler"
    ShaderModule => "shader_module"
    BindGroupLayout => "bind_group_layout"
    BindGroup => "bind_group"
    PipelineLayout => "pipeline_layout"
    RenderPipeline => "render_pipeline"
    ComputePipeline => "compute_pipeline"
    CommandBuffer => "command_buffer"
    CommandEncoder => "command_encoder"
    RenderPassEncoder => "render_pass_encoder"
    ComputePassEncoder => "compute_pass_encoder"
    RenderBundleEncoder => "render_bundle_encoder"
    RenderBundle => "render_bundle"
    ExternalTexture => "external_texture"
    ExternalImageSource => "external_image_source"
    Surface => "surface"
  }
}
