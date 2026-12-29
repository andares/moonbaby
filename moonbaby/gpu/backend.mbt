// The backend seam: every GPU operation the contract exposes is dispatched
// through this trait. Backends receive plain MoonBit ids and data; JS objects,
// DOM handles and promises never cross this boundary.

///|
/// A rendering backend implementing the WebGPU-shaped gpu contract.
///
/// Implemented by `andares/moonbaby/gpu/js` (browser WebGPU) and
/// `andares/moonbaby/gpu/mock` (recording mock); future native backends
/// (Vulkan/Metal/D3D12 via wgpu-native or equivalent) implement the same trait.
///
/// Historically (S0) a handle id is an `Int` allocated by the backend; `0` is
/// reserved for "none". Async operations report through callbacks and never
/// expose promises or JS exceptions.
pub(open) trait GpuBackend {
  // --- instance / adapter ---

  ///|
  /// Name of the backend ("js", "mock", "native", ...).
  fn backend_name(Self) -> String

  ///|
  fn request_adapter(
    Self,
    options : RequestAdapterOptions,
    on_done : (Int32?) -> Unit,
    on_error : (GpuError) -> Unit,
  ) -> Unit

  ///|
  fn preferred_canvas_format(Self) -> TextureFormat

  ///|
  /// Enabled `wgslLanguageFeatures` names (`Gpu::wgsl_language_features`).
  fn wgsl_language_features(Self) -> Array[String]

  ///|
  fn adapter_request_device(
    Self,
    adapter : Int32,
    descriptor : RequestDeviceDescriptor?,
    on_done : (Int32?) -> Unit,
    on_error : (GpuError) -> Unit,
  ) -> Unit

  ///|
  fn adapter_features(Self, adapter : Int32) -> GpuFeatures

  ///|
  fn adapter_limits(Self, adapter : Int32) -> GpuLimits

  ///|
  fn adapter_info(Self, adapter : Int32) -> GpuAdapterInfo

  ///|
  /// Releases a non-destroyable handle (idempotent no-op for the second call).
  fn resource_release(Self, kind : ResourceKind, id : Int32) -> Unit

  // --- device ---

  ///|
  fn device_queue(Self, device : Int32) -> Int32

  ///|
  fn device_features(Self, device : Int32) -> GpuFeatures

  ///|
  fn device_limits(Self, device : Int32) -> GpuLimits

  ///|
  fn device_create_buffer(Self, device : Int32, descriptor : BufferDescriptor) -> Int32

  ///|
  fn device_create_texture(Self, device : Int32, descriptor : TextureDescriptor) -> Int32

  ///|
  fn device_create_sampler(
    Self,
    device : Int32,
    descriptor : SamplerDescriptor?,
  ) -> Int32

  ///|
  fn device_create_shader_module(
    Self,
    device : Int32,
    descriptor : ShaderModuleDescriptor,
  ) -> Int32

  ///|
  fn device_create_bind_group_layout(
    Self,
    device : Int32,
    descriptor : BindGroupLayoutDescriptor,
  ) -> Int32

  ///|
  fn device_create_bind_group(
    Self,
    device : Int32,
    descriptor : BindGroupDescriptor,
  ) -> Int32

  ///|
  fn device_create_pipeline_layout(
    Self,
    device : Int32,
    descriptor : PipelineLayoutDescriptor,
  ) -> Int32

  ///|
  fn device_create_render_pipeline(
    Self,
    device : Int32,
    descriptor : RenderPipelineDescriptor,
  ) -> Int32

  ///|
  fn device_create_compute_pipeline(
    Self,
    device : Int32,
    descriptor : ComputePipelineDescriptor,
  ) -> Int32

  ///|
  fn device_create_command_encoder(
    Self,
    device : Int32,
    descriptor : CommandEncoderDescriptor?,
  ) -> Int32

  ///|
  fn device_create_query_set(
    Self,
    device : Int32,
    descriptor : QuerySetDescriptor,
  ) -> Int32

  ///|
  fn device_adapter_info(Self, device : Int32) -> GpuAdapterInfo

  ///|
  fn device_destroy(Self, device : Int32) -> Unit

  ///|
  fn device_lost(Self, device : Int32, on_done : (DeviceLostInfo) -> Unit) -> Unit

  ///|
  fn device_set_uncaptured_error_handler(
    Self,
    device : Int32,
    handler : (GpuError) -> Unit,
  ) -> Unit

  ///|
  fn device_push_error_scope(Self, device : Int32, filter : ErrorFilter) -> Unit

  ///|
  fn device_pop_error_scope(
    Self,
    device : Int32,
    on_done : (GpuError?) -> Unit,
    on_error : (GpuError) -> Unit,
  ) -> Unit

  ///|
  fn device_import_external_texture(
    Self,
    device : Int32,
    descriptor : ExternalTextureDescriptor,
  ) -> Int32

  ///|
  fn device_create_render_pipeline_async(
    Self,
    device : Int32,
    descriptor : RenderPipelineDescriptor,
    on_done : (Int32?) -> Unit,
    on_error : (GpuError) -> Unit,
  ) -> Unit

  ///|
  fn device_create_compute_pipeline_async(
    Self,
    device : Int32,
    descriptor : ComputePipelineDescriptor,
    on_done : (Int32?) -> Unit,
    on_error : (GpuError) -> Unit,
  ) -> Unit

  ///|
  fn device_create_render_bundle_encoder(
    Self,
    device : Int32,
    descriptor : RenderBundleEncoderDescriptor,
  ) -> Int32

  // --- queue ---

  ///|
  fn queue_submit(Self, queue : Int32, command_buffers : Array[Int32]) -> Unit

  ///|
  fn queue_write_buffer(
    Self,
    queue : Int32,
    buffer : Int32,
    buffer_offset : Int64,
    data : Bytes,
    data_offset : Int64?,
    size : Int64?,
  ) -> Unit

  ///|
  fn queue_write_texture(
    Self,
    queue : Int32,
    destination : TexelCopyTextureInfo,
    data : Bytes,
    data_layout : TexelCopyBufferLayout,
    size : Extent3D,
  ) -> Unit

  ///|
  fn queue_on_submitted_work_done(
    Self,
    queue : Int32,
    on_done : () -> Unit,
    on_error : (GpuError) -> Unit,
  ) -> Unit

  ///|
  fn queue_copy_external_image_to_texture(
    Self,
    queue : Int32,
    source : CopyExternalImageSourceInfo,
    destination : CopyExternalImageDestInfo,
    copy_size : Extent3D,
  ) -> Unit

  // --- buffers ---

  ///|
  fn buffer_map_async(
    Self,
    buffer : Int32,
    mode : Int32,
    offset : Int64?,
    size : Int64?,
    on_done : () -> Unit,
    on_error : (GpuError) -> Unit,
  ) -> Unit

  ///|
  fn buffer_get_mapped_range(
    Self,
    buffer : Int32,
    offset : Int64?,
    size : Int64?,
  ) -> Bytes

  ///|
  fn buffer_unmap(Self, buffer : Int32) -> Unit

  ///|
  fn buffer_destroy(Self, buffer : Int32) -> Unit

  ///|
  fn buffer_map_state(Self, buffer : Int32) -> BufferMapState

  ///|
  fn buffer_size(Self, buffer : Int32) -> Int64

  ///|
  fn buffer_usage(Self, buffer : Int32) -> Int32

  // --- textures / samplers / shader modules ---

  ///|
  fn texture_create_view(
    Self,
    texture : Int32,
    descriptor : TextureViewDescriptor?,
  ) -> Int32

  ///|
  fn texture_destroy(Self, texture : Int32) -> Unit

  ///|
  fn texture_width(Self, texture : Int32) -> Int32

  ///|
  fn texture_height(Self, texture : Int32) -> Int32

  ///|
  fn texture_depth_or_array_layers(Self, texture : Int32) -> Int32

  ///|
  fn texture_mip_level_count(Self, texture : Int32) -> Int32

  ///|
  fn texture_sample_count(Self, texture : Int32) -> Int32

  ///|
  fn texture_dimension(Self, texture : Int32) -> TextureDimension

  ///|
  fn texture_format(Self, texture : Int32) -> TextureFormat

  ///|
  fn texture_usage(Self, texture : Int32) -> Int32

  ///|
  fn texture_binding_view_dimension(Self, texture : Int32) -> TextureViewDimension?

  ///|
  fn shader_module_get_compilation_info(
    Self,
    shader_module : Int32,
    on_done : (Array[CompilationMessage]) -> Unit,
    on_error : (GpuError) -> Unit,
  ) -> Unit

  // --- bind groups / pipelines / query sets ---

  ///|
  fn query_set_destroy(Self, query_set : Int32) -> Unit

  ///|
  fn query_set_type(Self, query_set : Int32) -> QueryType

  ///|
  fn query_set_count(Self, query_set : Int32) -> Int32

  ///|
  fn render_pipeline_get_bind_group_layout(
    Self,
    pipeline : Int32,
    index : Int32,
  ) -> Int32

  ///|
  fn compute_pipeline_get_bind_group_layout(
    Self,
    pipeline : Int32,
    index : Int32,
  ) -> Int32

  // --- command encoder ---

  ///|
  fn command_encoder_begin_render_pass(
    Self,
    encoder : Int32,
    descriptor : RenderPassDescriptor,
  ) -> Int32

  ///|
  fn command_encoder_begin_compute_pass(
    Self,
    encoder : Int32,
    descriptor : ComputePassDescriptor?,
  ) -> Int32

  ///|
  fn command_encoder_copy_buffer_to_buffer(
    Self,
    encoder : Int32,
    source : Int32,
    source_offset : Int64,
    destination : Int32,
    destination_offset : Int64,
    size : Int64?,
  ) -> Unit

  ///|
  fn command_encoder_copy_buffer_to_texture(
    Self,
    encoder : Int32,
    source : TexelCopyBufferInfo,
    destination : TexelCopyTextureInfo,
    copy_size : Extent3D,
  ) -> Unit

  ///|
  fn command_encoder_copy_texture_to_buffer(
    Self,
    encoder : Int32,
    source : TexelCopyTextureInfo,
    destination : TexelCopyBufferInfo,
    copy_size : Extent3D,
  ) -> Unit

  ///|
  fn command_encoder_copy_texture_to_texture(
    Self,
    encoder : Int32,
    source : TexelCopyTextureInfo,
    destination : TexelCopyTextureInfo,
    copy_size : Extent3D,
  ) -> Unit

  ///|
  fn command_encoder_clear_buffer(
    Self,
    encoder : Int32,
    buffer : Int32,
    offset : Int64?,
    size : Int64?,
  ) -> Unit

  ///|
  fn command_encoder_resolve_query_set(
    Self,
    encoder : Int32,
    query_set : Int32,
    first_query : Int32,
    query_count : Int32,
    destination : Int32,
    destination_offset : Int64,
  ) -> Unit

  ///|
  fn command_encoder_push_debug_group(Self, encoder : Int32, label : String) -> Unit

  ///|
  fn command_encoder_pop_debug_group(Self, encoder : Int32) -> Unit

  ///|
  fn command_encoder_insert_debug_marker(Self, encoder : Int32, marker : String) -> Unit

  ///|
  fn command_encoder_finish(
    Self,
    encoder : Int32,
    descriptor : CommandBufferDescriptor?,
  ) -> Int32

  // --- render pass ---

  ///|
  fn render_pass_set_pipeline(Self, pass : Int32, pipeline : Int32) -> Unit

  ///|
  fn render_pass_set_bind_group(
    Self,
    pass : Int32,
    index : Int32,
    bind_group : Int32?,
    dynamic_offsets : Array[Int32]?,
    dynamic_offsets_data_start : Int64?,
    dynamic_offsets_data_length : Int32?,
  ) -> Unit

  ///|
  fn render_pass_set_vertex_buffer(
    Self,
    pass : Int32,
    slot : Int32,
    buffer : Int32?,
    offset : Int64?,
    size : Int64?,
  ) -> Unit

  ///|
  fn render_pass_set_index_buffer(
    Self,
    pass : Int32,
    buffer : Int32,
    index_format : IndexFormat,
    offset : Int64?,
    size : Int64?,
  ) -> Unit

  ///|
  fn render_pass_draw(
    Self,
    pass : Int32,
    vertex_count : Int32,
    instance_count : Int32?,
    first_vertex : Int32?,
    first_instance : Int32?,
  ) -> Unit

  ///|
  fn render_pass_draw_indexed(
    Self,
    pass : Int32,
    index_count : Int32,
    instance_count : Int32?,
    first_index : Int32?,
    base_vertex : Int32?,
    first_instance : Int32?,
  ) -> Unit

  ///|
  fn render_pass_set_viewport(
    Self,
    pass : Int32,
    x : Double,
    y : Double,
    width : Double,
    height : Double,
    min_depth : Double,
    max_depth : Double,
  ) -> Unit

  ///|
  fn render_pass_set_scissor_rect(
    Self,
    pass : Int32,
    x : Int32,
    y : Int32,
    width : Int32,
    height : Int32,
  ) -> Unit

  ///|
  fn render_pass_set_blend_constant(Self, pass : Int32, color : Color) -> Unit

  ///|
  fn render_pass_set_stencil_reference(Self, pass : Int32, reference : Int32) -> Unit

  ///|
  fn render_pass_begin_occlusion_query(Self, pass : Int32, query_index : Int32) -> Unit

  ///|
  fn render_pass_end_occlusion_query(Self, pass : Int32) -> Unit

  ///|
  fn render_pass_execute_bundles(Self, pass : Int32, bundles : Array[Int32]) -> Unit

  ///|
  fn render_pass_draw_indirect(
    Self,
    pass : Int32,
    indirect_buffer : Int32,
    indirect_offset : Int64,
  ) -> Unit

  ///|
  fn render_pass_draw_indexed_indirect(
    Self,
    pass : Int32,
    indirect_buffer : Int32,
    indirect_offset : Int64,
  ) -> Unit

  ///|
  fn render_pass_set_immediates(
    Self,
    pass : Int32,
    range_start : Int32,
    data : Bytes,
    data_offset : Int64?,
    data_size : Int64?,
  ) -> Unit

  ///|
  fn render_pass_push_debug_group(Self, pass : Int32, label : String) -> Unit

  ///|
  fn render_pass_pop_debug_group(Self, pass : Int32) -> Unit

  ///|
  fn render_pass_insert_debug_marker(Self, pass : Int32, marker : String) -> Unit

  ///|
  fn render_pass_end(Self, pass : Int32) -> Unit

  // --- compute pass ---

  ///|
  fn compute_pass_set_pipeline(Self, pass : Int32, pipeline : Int32) -> Unit

  ///|
  fn compute_pass_set_bind_group(
    Self,
    pass : Int32,
    index : Int32,
    bind_group : Int32?,
    dynamic_offsets : Array[Int32]?,
    dynamic_offsets_data_start : Int64?,
    dynamic_offsets_data_length : Int32?,
  ) -> Unit

  ///|
  fn compute_pass_dispatch_workgroups(
    Self,
    pass : Int32,
    x : Int32,
    y : Int32?,
    z : Int32?,
  ) -> Unit

  ///|
  fn compute_pass_dispatch_workgroups_indirect(
    Self,
    pass : Int32,
    indirect_buffer : Int32,
    indirect_offset : Int64,
  ) -> Unit

  ///|
  fn compute_pass_set_immediates(
    Self,
    pass : Int32,
    range_start : Int32,
    data : Bytes,
    data_offset : Int64?,
    data_size : Int64?,
  ) -> Unit

  ///|
  fn compute_pass_push_debug_group(Self, pass : Int32, label : String) -> Unit

  ///|
  fn compute_pass_pop_debug_group(Self, pass : Int32) -> Unit

  ///|
  fn compute_pass_insert_debug_marker(Self, pass : Int32, marker : String) -> Unit

  ///|
  fn compute_pass_end(Self, pass : Int32) -> Unit

  // --- render bundle encoder ---

  ///|
  fn render_bundle_encoder_set_pipeline(Self, encoder : Int32, pipeline : Int32) -> Unit

  ///|
  fn render_bundle_encoder_set_bind_group(
    Self,
    encoder : Int32,
    index : Int32,
    bind_group : Int32?,
    dynamic_offsets : Array[Int32]?,
    dynamic_offsets_data_start : Int64?,
    dynamic_offsets_data_length : Int32?,
  ) -> Unit

  ///|
  fn render_bundle_encoder_set_immediates(
    Self,
    encoder : Int32,
    range_start : Int32,
    data : Bytes,
    data_offset : Int64?,
    data_size : Int64?,
  ) -> Unit

  ///|
  fn render_bundle_encoder_set_index_buffer(
    Self,
    encoder : Int32,
    buffer : Int32,
    index_format : IndexFormat,
    offset : Int64?,
    size : Int64?,
  ) -> Unit

  ///|
  fn render_bundle_encoder_set_vertex_buffer(
    Self,
    encoder : Int32,
    slot : Int32,
    buffer : Int32?,
    offset : Int64?,
    size : Int64?,
  ) -> Unit

  ///|
  fn render_bundle_encoder_draw(
    Self,
    encoder : Int32,
    vertex_count : Int32,
    instance_count : Int32?,
    first_vertex : Int32?,
    first_instance : Int32?,
  ) -> Unit

  ///|
  fn render_bundle_encoder_draw_indexed(
    Self,
    encoder : Int32,
    index_count : Int32,
    instance_count : Int32?,
    first_index : Int32?,
    base_vertex : Int32?,
    first_instance : Int32?,
  ) -> Unit

  ///|
  fn render_bundle_encoder_draw_indirect(
    Self,
    encoder : Int32,
    indirect_buffer : Int32,
    indirect_offset : Int64,
  ) -> Unit

  ///|
  fn render_bundle_encoder_draw_indexed_indirect(
    Self,
    encoder : Int32,
    indirect_buffer : Int32,
    indirect_offset : Int64,
  ) -> Unit

  ///|
  fn render_bundle_encoder_push_debug_group(
    Self,
    encoder : Int32,
    label : String,
  ) -> Unit

  ///|
  fn render_bundle_encoder_pop_debug_group(Self, encoder : Int32) -> Unit

  ///|
  fn render_bundle_encoder_insert_debug_marker(
    Self,
    encoder : Int32,
    marker : String,
  ) -> Unit

  ///|
  fn render_bundle_encoder_finish(
    Self,
    encoder : Int32,
    descriptor : RenderBundleDescriptor?,
  ) -> Int32

  // --- surface ---

  ///|
  fn surface_configure(Self, surface : Int32, config : SurfaceConfiguration) -> Unit

  ///|
  fn surface_unconfigure(Self, surface : Int32) -> Unit

  ///|
  fn surface_get_current_texture(Self, surface : Int32) -> Int32

  ///|
  fn surface_present(Self, surface : Int32) -> Unit

  ///|
  fn surface_capabilities(Self, surface : Int32) -> SurfaceCapabilities

  ///|
  fn surface_get_configuration(Self, surface : Int32) -> SurfaceConfigurationInfo?
}
