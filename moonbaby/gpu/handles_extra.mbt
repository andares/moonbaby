// Additional contract handles and operations covering the rest of the
// WebGPU-shaped API: error scopes, device loss, external textures, render
// bundles, debug markers, indirect draws, immediates, and state queries.

///|
/// An opaque external image source (video frame / canvas / image bitmap)
/// registered by a backend. Used by `importExternalTexture` and
/// `copyExternalImageToTexture`.
pub struct ExternalImageSource {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct ExternalTexture {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct RenderBundleEncoder {
  backend : &GpuBackend
  id : Int32
}

///|
pub struct RenderBundle {
  backend : &GpuBackend
  id : Int32
}

///|
/// Wraps a backend external-image id as an `ExternalImageSource` handle.
pub fn ExternalImageSource::from_backend(
  backend : &GpuBackend,
  id : Int32,
) -> ExternalImageSource {
  { backend, id, }
}

///|
fn render_pipeline_option(
  backend : &GpuBackend,
  id : Int32?,
) -> RenderPipeline? {
  match id {
    Some(id) => Some(RenderPipeline::{ backend, id, })
    None => None
  }
}

///|
fn compute_pipeline_option(
  backend : &GpuBackend,
  id : Int32?,
) -> ComputePipeline? {
  match id {
    Some(id) => Some(ComputePipeline::{ backend, id, })
    None => None
  }
}

// --- Gpu ---

///|
/// Enabled WGSL language feature names (`gpu.wgslLanguageFeatures`).
pub fn Gpu::wgsl_language_features(self : Gpu) -> Array[String] {
  self.backend.wgsl_language_features()
}

// --- Adapter ---

///|
/// Adapter identification (`adapter.info`).
pub fn Adapter::info(self : Adapter) -> GpuAdapterInfo {
  self.backend.adapter_info(self.id)
}

// --- Device ---

///|
/// Device adapter identification (`device.adapterInfo`).
pub fn Device::adapter_info(self : Device) -> GpuAdapterInfo {
  self.backend.device_adapter_info(self.id)
}

///|
/// Subscribes to device loss (`device.lost`).
pub fn Device::lost(self : Device, on_done~ : (DeviceLostInfo) -> Unit) -> Unit {
  self.backend.device_lost(self.id, on_done)
}

///|
/// Registers the uncaptured-error handler (`device.onuncapturederror`).
/// Synchronous WebGPU exceptions that are not caught by an error scope are
/// routed here instead of escaping as JS exceptions.
pub fn Device::on_uncaptured_error(
  self : Device,
  handler : (GpuError) -> Unit,
) -> Unit {
  self.backend.device_set_uncaptured_error_handler(self.id, handler)
}

///|
/// Pushes an error scope (`device.pushErrorScope`).
pub fn Device::push_error_scope(self : Device, filter : ErrorFilter) -> Unit {
  self.backend.device_push_error_scope(self.id, filter)
}

///|
/// Pops the most recent error scope (`device.popErrorScope`). `on_done(None)`
/// when no error was captured.
pub fn Device::pop_error_scope(
  self : Device,
  on_done~ : (GpuError?) -> Unit,
  on_error? : (GpuError) -> Unit,
) -> Unit {
  self.backend.device_pop_error_scope(
    self.id,
    on_done,
    error_callback(on_error),
  )
}

///|
/// Imports an external texture (`device.importExternalTexture`).
pub fn Device::import_external_texture(
  self : Device,
  descriptor : ExternalTextureDescriptor,
) -> ExternalTexture {
  ExternalTexture::{
    backend: self.backend,
    id: self.backend.device_import_external_texture(self.id, descriptor),
  }
}

///|
/// Asynchronously creates a render pipeline
/// (`device.createRenderPipelineAsync`).
pub fn Device::create_render_pipeline_async(
  self : Device,
  descriptor : RenderPipelineDescriptor,
  on_done~ : (RenderPipeline?) -> Unit,
  on_error? : (GpuError) -> Unit,
) -> Unit {
  self.backend.device_create_render_pipeline_async(
    self.id,
    descriptor,
    fn(id) { on_done(render_pipeline_option(self.backend, id)) },
    error_callback(on_error),
  )
}

///|
/// Asynchronously creates a compute pipeline
/// (`device.createComputePipelineAsync`).
pub fn Device::create_compute_pipeline_async(
  self : Device,
  descriptor : ComputePipelineDescriptor,
  on_done~ : (ComputePipeline?) -> Unit,
  on_error? : (GpuError) -> Unit,
) -> Unit {
  self.backend.device_create_compute_pipeline_async(
    self.id,
    descriptor,
    fn(id) { on_done(compute_pipeline_option(self.backend, id)) },
    error_callback(on_error),
  )
}

///|
/// Creates a render bundle encoder (`device.createRenderBundleEncoder`).
pub fn Device::create_render_bundle_encoder(
  self : Device,
  descriptor : RenderBundleEncoderDescriptor,
) -> RenderBundleEncoder {
  RenderBundleEncoder::{
    backend: self.backend,
    id: self.backend.device_create_render_bundle_encoder(self.id, descriptor),
  }
}

// --- Queue ---

///|
/// Copies an external image into a texture
/// (`queue.copyExternalImageToTexture`).
pub fn Queue::copy_external_image_to_texture(
  self : Queue,
  source : CopyExternalImageSourceInfo,
  destination : CopyExternalImageDestInfo,
  copy_size : Extent3D,
) -> Unit {
  self.backend.queue_copy_external_image_to_texture(
    self.id,
    source,
    destination,
    copy_size,
  )
}

// --- Buffer state ---

///|
pub fn Buffer::map_state(self : Buffer) -> BufferMapState {
  self.backend.buffer_map_state(self.id)
}

///|
pub fn Buffer::size(self : Buffer) -> Int64 {
  self.backend.buffer_size(self.id)
}

///|
pub fn Buffer::usage(self : Buffer) -> Int32 {
  self.backend.buffer_usage(self.id)
}

// --- Texture state ---

///|
pub fn Texture::width(self : Texture) -> Int32 {
  self.backend.texture_width(self.id)
}

///|
pub fn Texture::height(self : Texture) -> Int32 {
  self.backend.texture_height(self.id)
}

///|
pub fn Texture::depth_or_array_layers(self : Texture) -> Int32 {
  self.backend.texture_depth_or_array_layers(self.id)
}

///|
pub fn Texture::mip_level_count(self : Texture) -> Int32 {
  self.backend.texture_mip_level_count(self.id)
}

///|
pub fn Texture::sample_count(self : Texture) -> Int32 {
  self.backend.texture_sample_count(self.id)
}

///|
pub fn Texture::dimension(self : Texture) -> TextureDimension {
  self.backend.texture_dimension(self.id)
}

///|
pub fn Texture::format(self : Texture) -> TextureFormat {
  self.backend.texture_format(self.id)
}

///|
pub fn Texture::usage(self : Texture) -> Int32 {
  self.backend.texture_usage(self.id)
}

///|
pub fn Texture::texture_binding_view_dimension(
  self : Texture,
) -> TextureViewDimension? {
  self.backend.texture_binding_view_dimension(self.id)
}

// --- QuerySet / pipelines ---

///|
pub fn QuerySet::type_(self : QuerySet) -> QueryType {
  self.backend.query_set_type(self.id)
}

///|
pub fn QuerySet::count(self : QuerySet) -> Int32 {
  self.backend.query_set_count(self.id)
}

///|
pub fn RenderPipeline::get_bind_group_layout(
  self : RenderPipeline,
  index : Int32,
) -> BindGroupLayout {
  BindGroupLayout::{
    backend: self.backend,
    id: self.backend.render_pipeline_get_bind_group_layout(self.id, index),
  }
}

///|
pub fn ComputePipeline::get_bind_group_layout(
  self : ComputePipeline,
  index : Int32,
) -> BindGroupLayout {
  BindGroupLayout::{
    backend: self.backend,
    id: self.backend.compute_pipeline_get_bind_group_layout(self.id, index),
  }
}

// --- ExternalTexture / RenderBundle release ---

///|
pub fn ExternalTexture::release(self : ExternalTexture) -> Unit {
  self.backend.resource_release(ResourceKind::ExternalTexture, self.id)
}

///|
/// Releases the wrapper handle for a registered external image source.
pub fn ExternalImageSource::release(self : ExternalImageSource) -> Unit {
  self.backend.resource_release(ResourceKind::ExternalImageSource, self.id)
}

///|
pub fn RenderBundle::release(self : RenderBundle) -> Unit {
  self.backend.resource_release(ResourceKind::RenderBundle, self.id)
}

// --- CommandEncoder additions ---

///|
pub fn CommandEncoder::resolve_query_set(
  self : CommandEncoder,
  query_set : QuerySet,
  first_query : Int32,
  query_count : Int32,
  destination : Buffer,
  destination_offset : Int64,
) -> Unit {
  self.backend.command_encoder_resolve_query_set(
    self.id,
    query_set.id,
    first_query,
    query_count,
    destination.id,
    destination_offset,
  )
}

///|
pub fn CommandEncoder::push_debug_group(
  self : CommandEncoder,
  label : String,
) -> Unit {
  self.backend.command_encoder_push_debug_group(self.id, label)
}

///|
pub fn CommandEncoder::pop_debug_group(self : CommandEncoder) -> Unit {
  self.backend.command_encoder_pop_debug_group(self.id)
}

///|
pub fn CommandEncoder::insert_debug_marker(
  self : CommandEncoder,
  marker : String,
) -> Unit {
  self.backend.command_encoder_insert_debug_marker(self.id, marker)
}

///|
pub fn CommandEncoder::release(self : CommandEncoder) -> Unit {
  self.backend.resource_release(ResourceKind::CommandEncoder, self.id)
}

// --- RenderPassEncoder additions ---

///|
pub fn RenderPassEncoder::set_blend_constant(
  self : RenderPassEncoder,
  color : Color,
) -> Unit {
  self.backend.render_pass_set_blend_constant(self.id, color)
}

///|
pub fn RenderPassEncoder::set_stencil_reference(
  self : RenderPassEncoder,
  reference : Int32,
) -> Unit {
  self.backend.render_pass_set_stencil_reference(self.id, reference)
}

///|
pub fn RenderPassEncoder::begin_occlusion_query(
  self : RenderPassEncoder,
  query_index : Int32,
) -> Unit {
  self.backend.render_pass_begin_occlusion_query(self.id, query_index)
}

///|
pub fn RenderPassEncoder::end_occlusion_query(self : RenderPassEncoder) -> Unit {
  self.backend.render_pass_end_occlusion_query(self.id)
}

///|
pub fn RenderPassEncoder::execute_bundles(
  self : RenderPassEncoder,
  bundles : Array[RenderBundle],
) -> Unit {
  let ids : Array[Int32] = []
  for bundle in bundles {
    ids.push(bundle.id)
  }
  self.backend.render_pass_execute_bundles(self.id, ids)
}

///|
pub fn RenderPassEncoder::draw_indirect(
  self : RenderPassEncoder,
  indirect_buffer : Buffer,
  indirect_offset : Int64,
) -> Unit {
  self.backend.render_pass_draw_indirect(
    self.id,
    indirect_buffer.id,
    indirect_offset,
  )
}

///|
pub fn RenderPassEncoder::draw_indexed_indirect(
  self : RenderPassEncoder,
  indirect_buffer : Buffer,
  indirect_offset : Int64,
) -> Unit {
  self.backend.render_pass_draw_indexed_indirect(
    self.id,
    indirect_buffer.id,
    indirect_offset,
  )
}

///|
pub fn RenderPassEncoder::set_immediates(
  self : RenderPassEncoder,
  range_start : Int32,
  data : Bytes,
  data_offset? : Int64,
  data_size? : Int64,
) -> Unit {
  self.backend.render_pass_set_immediates(
    self.id,
    range_start,
    data,
    data_offset,
    data_size,
  )
}

///|
pub fn RenderPassEncoder::push_debug_group(
  self : RenderPassEncoder,
  label : String,
) -> Unit {
  self.backend.render_pass_push_debug_group(self.id, label)
}

///|
pub fn RenderPassEncoder::pop_debug_group(self : RenderPassEncoder) -> Unit {
  self.backend.render_pass_pop_debug_group(self.id)
}

///|
pub fn RenderPassEncoder::insert_debug_marker(
  self : RenderPassEncoder,
  marker : String,
) -> Unit {
  self.backend.render_pass_insert_debug_marker(self.id, marker)
}

///|
pub fn RenderPassEncoder::release(self : RenderPassEncoder) -> Unit {
  self.backend.resource_release(ResourceKind::RenderPassEncoder, self.id)
}

// --- ComputePassEncoder additions ---

///|
pub fn ComputePassEncoder::dispatch_workgroups_indirect(
  self : ComputePassEncoder,
  indirect_buffer : Buffer,
  indirect_offset : Int64,
) -> Unit {
  self.backend.compute_pass_dispatch_workgroups_indirect(
    self.id,
    indirect_buffer.id,
    indirect_offset,
  )
}

///|
pub fn ComputePassEncoder::set_immediates(
  self : ComputePassEncoder,
  range_start : Int32,
  data : Bytes,
  data_offset? : Int64,
  data_size? : Int64,
) -> Unit {
  self.backend.compute_pass_set_immediates(
    self.id,
    range_start,
    data,
    data_offset,
    data_size,
  )
}

///|
pub fn ComputePassEncoder::push_debug_group(
  self : ComputePassEncoder,
  label : String,
) -> Unit {
  self.backend.compute_pass_push_debug_group(self.id, label)
}

///|
pub fn ComputePassEncoder::pop_debug_group(self : ComputePassEncoder) -> Unit {
  self.backend.compute_pass_pop_debug_group(self.id)
}

///|
pub fn ComputePassEncoder::insert_debug_marker(
  self : ComputePassEncoder,
  marker : String,
) -> Unit {
  self.backend.compute_pass_insert_debug_marker(self.id, marker)
}

///|
pub fn ComputePassEncoder::release(self : ComputePassEncoder) -> Unit {
  self.backend.resource_release(ResourceKind::ComputePassEncoder, self.id)
}

// --- RenderBundleEncoder ---

///|
pub fn RenderBundleEncoder::set_pipeline(
  self : RenderBundleEncoder,
  pipeline : RenderPipeline,
) -> Unit {
  self.backend.render_bundle_encoder_set_pipeline(self.id, pipeline.id)
}

///|
pub fn RenderBundleEncoder::set_bind_group(
  self : RenderBundleEncoder,
  index : Int32,
  bind_group : BindGroup?,
  dynamic_offsets? : Array[Int32],
  dynamic_offsets_data_start? : Int64,
  dynamic_offsets_data_length? : Int32,
) -> Unit {
  self.backend.render_bundle_encoder_set_bind_group(
    self.id,
    index,
    bind_group_id(bind_group),
    dynamic_offsets,
    dynamic_offsets_data_start,
    dynamic_offsets_data_length,
  )
}

///|
pub fn RenderBundleEncoder::set_immediates(
  self : RenderBundleEncoder,
  range_start : Int32,
  data : Bytes,
  data_offset? : Int64,
  data_size? : Int64,
) -> Unit {
  self.backend.render_bundle_encoder_set_immediates(
    self.id,
    range_start,
    data,
    data_offset,
    data_size,
  )
}

///|
pub fn RenderBundleEncoder::set_index_buffer(
  self : RenderBundleEncoder,
  buffer : Buffer,
  index_format : IndexFormat,
  offset? : Int64,
  size? : Int64,
) -> Unit {
  self.backend.render_bundle_encoder_set_index_buffer(
    self.id,
    buffer.id,
    index_format,
    offset,
    size,
  )
}

///|
pub fn RenderBundleEncoder::set_vertex_buffer(
  self : RenderBundleEncoder,
  slot : Int32,
  buffer : Buffer?,
  offset? : Int64,
  size? : Int64,
) -> Unit {
  self.backend.render_bundle_encoder_set_vertex_buffer(
    self.id,
    slot,
    buffer_id(buffer),
    offset,
    size,
  )
}

///|
pub fn RenderBundleEncoder::draw(
  self : RenderBundleEncoder,
  vertex_count : Int32,
  instance_count? : Int32,
  first_vertex? : Int32,
  first_instance? : Int32,
) -> Unit {
  self.backend.render_bundle_encoder_draw(
    self.id,
    vertex_count,
    instance_count,
    first_vertex,
    first_instance,
  )
}

///|
pub fn RenderBundleEncoder::draw_indexed(
  self : RenderBundleEncoder,
  index_count : Int32,
  instance_count? : Int32,
  first_index? : Int32,
  base_vertex? : Int32,
  first_instance? : Int32,
) -> Unit {
  self.backend.render_bundle_encoder_draw_indexed(
    self.id,
    index_count,
    instance_count,
    first_index,
    base_vertex,
    first_instance,
  )
}

///|
pub fn RenderBundleEncoder::draw_indirect(
  self : RenderBundleEncoder,
  indirect_buffer : Buffer,
  indirect_offset : Int64,
) -> Unit {
  self.backend.render_bundle_encoder_draw_indirect(
    self.id,
    indirect_buffer.id,
    indirect_offset,
  )
}

///|
pub fn RenderBundleEncoder::draw_indexed_indirect(
  self : RenderBundleEncoder,
  indirect_buffer : Buffer,
  indirect_offset : Int64,
) -> Unit {
  self.backend.render_bundle_encoder_draw_indexed_indirect(
    self.id,
    indirect_buffer.id,
    indirect_offset,
  )
}

///|
pub fn RenderBundleEncoder::push_debug_group(
  self : RenderBundleEncoder,
  label : String,
) -> Unit {
  self.backend.render_bundle_encoder_push_debug_group(self.id, label)
}

///|
pub fn RenderBundleEncoder::pop_debug_group(self : RenderBundleEncoder) -> Unit {
  self.backend.render_bundle_encoder_pop_debug_group(self.id)
}

///|
pub fn RenderBundleEncoder::insert_debug_marker(
  self : RenderBundleEncoder,
  marker : String,
) -> Unit {
  self.backend.render_bundle_encoder_insert_debug_marker(self.id, marker)
}

///|
pub fn RenderBundleEncoder::finish(
  self : RenderBundleEncoder,
  descriptor? : RenderBundleDescriptor,
) -> RenderBundle {
  RenderBundle::{
    backend: self.backend,
    id: self.backend.render_bundle_encoder_finish(self.id, descriptor),
  }
}

///|
pub fn RenderBundleEncoder::release(self : RenderBundleEncoder) -> Unit {
  self.backend.resource_release(ResourceKind::RenderBundleEncoder, self.id)
}

// --- Surface additions ---

///|
/// Reads back the current surface configuration
/// (`canvas.getConfiguration()`), or `None` when unconfigured.
pub fn Surface::get_configuration(self : Surface) -> SurfaceConfiguration? {
  match self.backend.surface_get_configuration(self.id) {
    Some(info) =>
      Some(SurfaceConfiguration::{
        device: Device::{ backend: self.backend, id: info.device_id, },
        format: info.format,
        usage: info.usage,
        alpha_mode: info.alpha_mode,
        view_formats: info.view_formats,
        color_space: Some(info.color_space),
        tone_mapping: info.tone_mapping,
      })
    None => None
  }
}

///|
/// Releases the wrapper handle for a surface (idempotent). The JS backend
/// unconfigures the canvas context and releases its tracked current texture;
/// other backends release their corresponding surface state.
pub fn Surface::release(self : Surface) -> Unit {
  self.backend.resource_release(ResourceKind::Surface, self.id)
}
