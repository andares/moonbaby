// Contract handles and their operations. Handles are pure MoonBit values that
// carry a backend reference and a backend-allocated id; no JS/DOM type ever
// appears in the public surface.

///|
/// The entry point: wraps a backend instance.
pub struct Gpu {
  backend : &GpuBackend
}

///|
pub struct Adapter {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct Device {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct Queue {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct Buffer {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct Texture {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct TextureView {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct Sampler {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct ShaderModule {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct BindGroupLayout {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct BindGroup {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct PipelineLayout {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct RenderPipeline {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct ComputePipeline {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct CommandEncoder {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct RenderPassEncoder {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct ComputePassEncoder {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct CommandBuffer {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct QuerySet {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct Surface {
  backend : &GpuBackend
  id : Int32
}

// --- shared helpers ---

///|
fn error_callback(cb : ((GpuError) -> Unit)?) -> (GpuError) -> Unit {
  match cb {
    Some(f) => f
    None => fn(_e) { () }
  }
}

///|
fn options_or_default(
  options : RequestAdapterOptions?,
) -> RequestAdapterOptions {
  match options {
    Some(o) => o
    None => RequestAdapterOptions::default()
  }
}

///|
fn adapter_option(backend : &GpuBackend, id : Int32?) -> Adapter? {
  match id {
    Some(id) => Some(Adapter::{ backend, id, })
    None => None
  }
}

///|
fn device_option(backend : &GpuBackend, id : Int32?) -> Device? {
  match id {
    Some(id) => Some(Device::{ backend, id, })
    None => None
  }
}

///|
fn bind_group_id(group : BindGroup?) -> Int32? {
  match group {
    Some(g) => Some(g.id)
    None => None
  }
}

///|
fn buffer_id(buffer : Buffer?) -> Int32? {
  match buffer {
    Some(b) => Some(b.id)
    None => None
  }
}

// --- Gpu ---

///|
/// Wraps a backend as the contract's root `Gpu` handle.
pub fn Gpu::from_backend(backend : &GpuBackend) -> Gpu {
  { backend, }
}

///|
/// The backend's name ("js", "mock", ...).
pub fn Gpu::backend_name(self : Gpu) -> String {
  self.backend.backend_name()
}

///|
/// Requests an adapter. `on_done(None)` when the backend provides none.
pub fn Gpu::request_adapter(
  self : Gpu,
  options? : RequestAdapterOptions,
  on_done~ : (Adapter?) -> Unit,
  on_error? : (GpuError) -> Unit,
) -> Unit {
  self.backend.request_adapter(
    options_or_default(options),
    fn(id) { on_done(adapter_option(self.backend, id)) },
    error_callback(on_error),
  )
}

///|
/// The preferred canvas texture format (`gpu.getPreferredCanvasFormat()`).
pub fn Gpu::preferred_canvas_format(self : Gpu) -> TextureFormat {
  self.backend.preferred_canvas_format()
}

// --- Adapter ---

///|
/// Requests a device from this adapter. `on_done(None)` when none is given.
pub fn Adapter::request_device(
  self : Adapter,
  descriptor? : RequestDeviceDescriptor,
  on_done~ : (Device?) -> Unit,
  on_error? : (GpuError) -> Unit,
) -> Unit {
  self.backend.adapter_request_device(
    self.id,
    descriptor,
    fn(id) { on_done(device_option(self.backend, id)) },
    error_callback(on_error),
  )
}

///|
pub fn Adapter::features(self : Adapter) -> GpuFeatures {
  self.backend.adapter_features(self.id)
}

///|
pub fn Adapter::limits(self : Adapter) -> GpuLimits {
  self.backend.adapter_limits(self.id)
}

///|
pub fn Adapter::release(self : Adapter) -> Unit {
  self.backend.resource_release(ResourceKind::Adapter, self.id)
}

// --- Device ---

///|
pub fn Device::queue(self : Device) -> Queue {
  Queue::{ backend: self.backend, id: self.backend.device_queue(self.id), }
}

///|
pub fn Device::features(self : Device) -> GpuFeatures {
  self.backend.device_features(self.id)
}

///|
pub fn Device::limits(self : Device) -> GpuLimits {
  self.backend.device_limits(self.id)
}

///|
pub fn Device::create_buffer(
  self : Device,
  descriptor : BufferDescriptor,
) -> Buffer {
  Buffer::{
    backend: self.backend,
    id: self.backend.device_create_buffer(self.id, descriptor),
  }
}

///|
pub fn Device::create_texture(
  self : Device,
  descriptor : TextureDescriptor,
) -> Texture {
  Texture::{
    backend: self.backend,
    id: self.backend.device_create_texture(self.id, descriptor),
  }
}

///|
pub fn Device::create_sampler(
  self : Device,
  descriptor? : SamplerDescriptor,
) -> Sampler {
  Sampler::{
    backend: self.backend,
    id: self.backend.device_create_sampler(self.id, descriptor),
  }
}

///|
pub fn Device::create_shader_module(
  self : Device,
  descriptor : ShaderModuleDescriptor,
) -> ShaderModule {
  ShaderModule::{
    backend: self.backend,
    id: self.backend.device_create_shader_module(self.id, descriptor),
  }
}

///|
pub fn Device::create_bind_group_layout(
  self : Device,
  descriptor : BindGroupLayoutDescriptor,
) -> BindGroupLayout {
  BindGroupLayout::{
    backend: self.backend,
    id: self.backend.device_create_bind_group_layout(self.id, descriptor),
  }
}

///|
pub fn Device::create_bind_group(
  self : Device,
  descriptor : BindGroupDescriptor,
) -> BindGroup {
  BindGroup::{
    backend: self.backend,
    id: self.backend.device_create_bind_group(self.id, descriptor),
  }
}

///|
pub fn Device::create_pipeline_layout(
  self : Device,
  descriptor : PipelineLayoutDescriptor,
) -> PipelineLayout {
  PipelineLayout::{
    backend: self.backend,
    id: self.backend.device_create_pipeline_layout(self.id, descriptor),
  }
}

///|
pub fn Device::create_render_pipeline(
  self : Device,
  descriptor : RenderPipelineDescriptor,
) -> RenderPipeline {
  RenderPipeline::{
    backend: self.backend,
    id: self.backend.device_create_render_pipeline(self.id, descriptor),
  }
}

///|
pub fn Device::create_compute_pipeline(
  self : Device,
  descriptor : ComputePipelineDescriptor,
) -> ComputePipeline {
  ComputePipeline::{
    backend: self.backend,
    id: self.backend.device_create_compute_pipeline(self.id, descriptor),
  }
}

///|
pub fn Device::create_command_encoder(
  self : Device,
  descriptor? : CommandEncoderDescriptor,
) -> CommandEncoder {
  CommandEncoder::{
    backend: self.backend,
    id: self.backend.device_create_command_encoder(self.id, descriptor),
  }
}

///|
pub fn Device::create_query_set(
  self : Device,
  descriptor : QuerySetDescriptor,
) -> QuerySet {
  QuerySet::{
    backend: self.backend,
    id: self.backend.device_create_query_set(self.id, descriptor),
  }
}

///|
pub fn Device::destroy(self : Device) -> Unit {
  self.backend.device_destroy(self.id)
}

// --- Queue ---

///|
pub fn Queue::submit(
  self : Queue,
  command_buffers : Array[CommandBuffer],
) -> Unit {
  let ids : Array[Int32] = []
  for buffer in command_buffers {
    ids.push(buffer.id)
  }
  self.backend.queue_submit(self.id, ids)
}

///|
pub fn Queue::write_buffer(
  self : Queue,
  buffer : Buffer,
  buffer_offset : Int64,
  data : Bytes,
  data_offset? : Int64,
  size? : Int64,
) -> Unit {
  self.backend.queue_write_buffer(
    self.id,
    buffer.id,
    buffer_offset,
    data,
    data_offset,
    size,
  )
}

///|
pub fn Queue::write_texture(
  self : Queue,
  destination : TexelCopyTextureInfo,
  data : Bytes,
  data_layout : TexelCopyBufferLayout,
  size : Extent3D,
) -> Unit {
  self.backend.queue_write_texture(
    self.id,
    destination,
    data,
    data_layout,
    size,
  )
}

///|
pub fn Queue::on_submitted_work_done(
  self : Queue,
  on_done~ : () -> Unit,
  on_error? : (GpuError) -> Unit,
) -> Unit {
  self.backend.queue_on_submitted_work_done(
    self.id,
    on_done,
    error_callback(on_error),
  )
}

// --- Buffer ---

///|
pub fn Buffer::map_async(
  self : Buffer,
  mode : Int32,
  on_done~ : () -> Unit,
  on_error? : (GpuError) -> Unit,
  offset? : Int64,
  size? : Int64,
) -> Unit {
  self.backend.buffer_map_async(
    self.id,
    mode,
    offset,
    size,
    on_done,
    error_callback(on_error),
  )
}

///|
/// Maps the buffer for reading (`MAP_MODE_READ`).
pub fn Buffer::map_async_read(
  self : Buffer,
  on_done~ : () -> Unit,
  on_error? : (GpuError) -> Unit,
) -> Unit {
  self.backend.buffer_map_async(
    self.id,
    MAP_MODE_READ,
    None,
    None,
    on_done,
    error_callback(on_error),
  )
}

///|
pub fn Buffer::get_mapped_range(
  self : Buffer,
  offset? : Int64,
  size? : Int64,
) -> Bytes {
  self.backend.buffer_get_mapped_range(self.id, offset, size)
}

///|
pub fn Buffer::unmap(self : Buffer) -> Unit {
  self.backend.buffer_unmap(self.id)
}

///|
pub fn Buffer::destroy(self : Buffer) -> Unit {
  self.backend.buffer_destroy(self.id)
}

// --- Texture / TextureView / Sampler / ShaderModule ---

///|
pub fn Texture::create_view(
  self : Texture,
  descriptor? : TextureViewDescriptor,
) -> TextureView {
  TextureView::{
    backend: self.backend,
    id: self.backend.texture_create_view(self.id, descriptor),
  }
}

///|
pub fn Texture::destroy(self : Texture) -> Unit {
  self.backend.texture_destroy(self.id)
}

///|
pub fn TextureView::release(self : TextureView) -> Unit {
  self.backend.resource_release(ResourceKind::TextureView, self.id)
}

///|
pub fn Sampler::release(self : Sampler) -> Unit {
  self.backend.resource_release(ResourceKind::Sampler, self.id)
}

///|
pub fn ShaderModule::get_compilation_info(
  self : ShaderModule,
  on_done~ : (Array[CompilationMessage]) -> Unit,
  on_error? : (GpuError) -> Unit,
) -> Unit {
  self.backend.shader_module_get_compilation_info(
    self.id,
    on_done,
    error_callback(on_error),
  )
}

///|
pub fn ShaderModule::release(self : ShaderModule) -> Unit {
  self.backend.resource_release(ResourceKind::ShaderModule, self.id)
}

// --- Bind groups / pipelines / query sets ---

///|
pub fn BindGroupLayout::release(self : BindGroupLayout) -> Unit {
  self.backend.resource_release(ResourceKind::BindGroupLayout, self.id)
}

///|
pub fn BindGroup::release(self : BindGroup) -> Unit {
  self.backend.resource_release(ResourceKind::BindGroup, self.id)
}

///|
pub fn PipelineLayout::release(self : PipelineLayout) -> Unit {
  self.backend.resource_release(ResourceKind::PipelineLayout, self.id)
}

///|
pub fn RenderPipeline::release(self : RenderPipeline) -> Unit {
  self.backend.resource_release(ResourceKind::RenderPipeline, self.id)
}

///|
pub fn ComputePipeline::release(self : ComputePipeline) -> Unit {
  self.backend.resource_release(ResourceKind::ComputePipeline, self.id)
}

///|
pub fn QuerySet::destroy(self : QuerySet) -> Unit {
  self.backend.query_set_destroy(self.id)
}

// --- CommandEncoder ---

///|
pub fn CommandEncoder::begin_render_pass(
  self : CommandEncoder,
  descriptor : RenderPassDescriptor,
) -> RenderPassEncoder {
  RenderPassEncoder::{
    backend: self.backend,
    id: self.backend.command_encoder_begin_render_pass(self.id, descriptor),
  }
}

///|
pub fn CommandEncoder::begin_compute_pass(
  self : CommandEncoder,
  descriptor? : ComputePassDescriptor,
) -> ComputePassEncoder {
  ComputePassEncoder::{
    backend: self.backend,
    id: self.backend.command_encoder_begin_compute_pass(self.id, descriptor),
  }
}

///|
/// Copies `size` bytes (or to the end of `source` when omitted) between
/// buffers. WebGPU's three-argument shorthand is this region form with
/// `source_offset = 0L` and `destination_offset = 0L`.
pub fn CommandEncoder::copy_buffer_to_buffer(
  self : CommandEncoder,
  source : Buffer,
  source_offset : Int64,
  destination : Buffer,
  destination_offset : Int64,
  size? : Int64,
) -> Unit {
  self.backend.command_encoder_copy_buffer_to_buffer(
    self.id,
    source.id,
    source_offset,
    destination.id,
    destination_offset,
    size,
  )
}

///|
pub fn CommandEncoder::copy_buffer_to_texture(
  self : CommandEncoder,
  source : TexelCopyBufferInfo,
  destination : TexelCopyTextureInfo,
  copy_size : Extent3D,
) -> Unit {
  self.backend.command_encoder_copy_buffer_to_texture(
    self.id,
    source,
    destination,
    copy_size,
  )
}

///|
pub fn CommandEncoder::copy_texture_to_buffer(
  self : CommandEncoder,
  source : TexelCopyTextureInfo,
  destination : TexelCopyBufferInfo,
  copy_size : Extent3D,
) -> Unit {
  self.backend.command_encoder_copy_texture_to_buffer(
    self.id,
    source,
    destination,
    copy_size,
  )
}

///|
pub fn CommandEncoder::copy_texture_to_texture(
  self : CommandEncoder,
  source : TexelCopyTextureInfo,
  destination : TexelCopyTextureInfo,
  copy_size : Extent3D,
) -> Unit {
  self.backend.command_encoder_copy_texture_to_texture(
    self.id,
    source,
    destination,
    copy_size,
  )
}

///|
pub fn CommandEncoder::clear_buffer(
  self : CommandEncoder,
  buffer : Buffer,
  offset? : Int64,
  size? : Int64,
) -> Unit {
  self.backend.command_encoder_clear_buffer(self.id, buffer.id, offset, size)
}

///|
pub fn CommandEncoder::finish(
  self : CommandEncoder,
  descriptor? : CommandBufferDescriptor,
) -> CommandBuffer {
  CommandBuffer::{
    backend: self.backend,
    id: self.backend.command_encoder_finish(self.id, descriptor),
  }
}

///|
pub fn CommandBuffer::release(self : CommandBuffer) -> Unit {
  self.backend.resource_release(ResourceKind::CommandBuffer, self.id)
}

// --- RenderPassEncoder ---

///|
pub fn RenderPassEncoder::set_pipeline(
  self : RenderPassEncoder,
  pipeline : RenderPipeline,
) -> Unit {
  self.backend.render_pass_set_pipeline(self.id, pipeline.id)
}

///|
pub fn RenderPassEncoder::set_bind_group(
  self : RenderPassEncoder,
  index : Int32,
  bind_group : BindGroup?,
  dynamic_offsets? : Array[Int32],
  dynamic_offsets_data_start? : Int64,
  dynamic_offsets_data_length? : Int32,
) -> Unit {
  self.backend.render_pass_set_bind_group(
    self.id,
    index,
    bind_group_id(bind_group),
    dynamic_offsets,
    dynamic_offsets_data_start,
    dynamic_offsets_data_length,
  )
}

///|
/// Sets (or unbinds with `None`) the vertex buffer bound to `slot`.
pub fn RenderPassEncoder::set_vertex_buffer(
  self : RenderPassEncoder,
  slot : Int32,
  buffer : Buffer?,
  offset? : Int64,
  size? : Int64,
) -> Unit {
  self.backend.render_pass_set_vertex_buffer(
    self.id,
    slot,
    buffer_id(buffer),
    offset,
    size,
  )
}

///|
pub fn RenderPassEncoder::set_index_buffer(
  self : RenderPassEncoder,
  buffer : Buffer,
  index_format : IndexFormat,
  offset? : Int64,
  size? : Int64,
) -> Unit {
  self.backend.render_pass_set_index_buffer(
    self.id,
    buffer.id,
    index_format,
    offset,
    size,
  )
}

///|
pub fn RenderPassEncoder::draw(
  self : RenderPassEncoder,
  vertex_count : Int32,
  instance_count? : Int32,
  first_vertex? : Int32,
  first_instance? : Int32,
) -> Unit {
  self.backend.render_pass_draw(
    self.id,
    vertex_count,
    instance_count,
    first_vertex,
    first_instance,
  )
}

///|
pub fn RenderPassEncoder::draw_indexed(
  self : RenderPassEncoder,
  index_count : Int32,
  instance_count? : Int32,
  first_index? : Int32,
  base_vertex? : Int32,
  first_instance? : Int32,
) -> Unit {
  self.backend.render_pass_draw_indexed(
    self.id,
    index_count,
    instance_count,
    first_index,
    base_vertex,
    first_instance,
  )
}

///|
pub fn RenderPassEncoder::set_viewport(
  self : RenderPassEncoder,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  min_depth : Double,
  max_depth : Double,
) -> Unit {
  self.backend.render_pass_set_viewport(
    self.id,
    x,
    y,
    width,
    height,
    min_depth,
    max_depth,
  )
}

///|
pub fn RenderPassEncoder::set_scissor_rect(
  self : RenderPassEncoder,
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
) -> Unit {
  self.backend.render_pass_set_scissor_rect(self.id, x, y, width, height)
}

///|
pub fn RenderPassEncoder::end(self : RenderPassEncoder) -> Unit {
  self.backend.render_pass_end(self.id)
}

// --- ComputePassEncoder ---

///|
pub fn ComputePassEncoder::set_pipeline(
  self : ComputePassEncoder,
  pipeline : ComputePipeline,
) -> Unit {
  self.backend.compute_pass_set_pipeline(self.id, pipeline.id)
}

///|
pub fn ComputePassEncoder::set_bind_group(
  self : ComputePassEncoder,
  index : Int32,
  bind_group : BindGroup?,
  dynamic_offsets? : Array[Int32],
  dynamic_offsets_data_start? : Int64,
  dynamic_offsets_data_length? : Int32,
) -> Unit {
  self.backend.compute_pass_set_bind_group(
    self.id,
    index,
    bind_group_id(bind_group),
    dynamic_offsets,
    dynamic_offsets_data_start,
    dynamic_offsets_data_length,
  )
}

///|
pub fn ComputePassEncoder::dispatch_workgroups(
  self : ComputePassEncoder,
  x : Int32,
  y? : Int32,
  z? : Int32,
) -> Unit {
  self.backend.compute_pass_dispatch_workgroups(self.id, x, y, z)
}

///|
pub fn ComputePassEncoder::end(self : ComputePassEncoder) -> Unit {
  self.backend.compute_pass_end(self.id)
}

// --- Surface ---

///|
/// Wraps a backend surface id (e.g. a WebGPU canvas context registered by the
/// JS backend) as a contract `Surface` handle.
pub fn Surface::from_backend(backend : &GpuBackend, id : Int32) -> Surface {
  { backend, id, }
}

///|
pub fn Surface::configure(
  self : Surface,
  config : SurfaceConfiguration,
) -> Unit {
  self.backend.surface_configure(self.id, config)
}

///|
pub fn Surface::unconfigure(self : Surface) -> Unit {
  self.backend.surface_unconfigure(self.id)
}

///|
pub fn Surface::get_current_texture(self : Surface) -> Texture {
  Texture::{
    backend: self.backend,
    id: self.backend.surface_get_current_texture(self.id),
  }
}

///|
/// Presents the current surface texture. On WebGPU (JS backend) presentation
/// is implicit when the command buffer is submitted, so this is a no-op.
pub fn Surface::present(self : Surface) -> Unit {
  self.backend.surface_present(self.id)
}

///|
pub fn Surface::capabilities(self : Surface) -> SurfaceCapabilities {
  self.backend.surface_capabilities(self.id)
}
