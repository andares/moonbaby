// Pure MoonBit recording mock backend for the gpu contract: records every
// backend call as an ordered "op(details)" log line and supports injecting
// return/failure outcomes. Runs on js and wasm-gc without any GPU/browser.

///|
/// Injectable outcome for async mock operations.
///
/// `Missing` makes optional-return operations (request_adapter /
/// request_device) report "none"; `Error(msg)` reports a `GpuError` through
/// `on_error`; `Ok` reports success.
#derive(Eq, Debug)
pub(all) enum MockOutcome {
  Ok
  Missing
  Error(String)
}

///|
pub struct MockBackend {
  log_lines : Array[String]
  next_id : Ref[Int32]
  adapter_outcome : Ref[MockOutcome]
  device_outcome : Ref[MockOutcome]
  map_outcome : Ref[MockOutcome]
  work_done_outcome : Ref[MockOutcome]
  compile_outcome : Ref[MockOutcome]
  mapped_bytes : Ref[Bytes]
  features : Ref[@gpu.GpuFeatures]
  limits : Ref[@gpu.GpuLimits]
  messages : Ref[Array[@gpu.CompilationMessage]]
}

///|
pub fn MockBackend::new() -> MockBackend {
  {
    log_lines: [],
    next_id: { val: 1, },
    adapter_outcome: { val: MockOutcome::Ok, },
    device_outcome: { val: MockOutcome::Ok, },
    map_outcome: { val: MockOutcome::Ok, },
    work_done_outcome: { val: MockOutcome::Ok, },
    compile_outcome: { val: MockOutcome::Ok, },
    mapped_bytes: { val: b"\x33\x66\x99\xff", },
    features: {
      val: @gpu.GpuFeatures::from_bits(@gpu.FEATURE_TIMESTAMP_QUERY),
    },
    limits: { val: @gpu.GpuLimits::default(), },
    messages: { val: [], },
  }
}

///|
fn MockBackend::record(self : MockBackend, line : String) -> Unit {
  self.log_lines.push(line)
}

///|
fn MockBackend::alloc(self : MockBackend) -> Int32 {
  let id = self.next_id.val
  self.next_id.val = id + 1
  id
}

///|
/// The recorded calls joined by `|`, in order.
pub fn MockBackend::log(self : MockBackend) -> String {
  let mut out = ""
  for line in self.log_lines {
    out += line + "|"
  }
  out
}

///|
/// Number of recorded calls.
pub fn MockBackend::call_count(self : MockBackend) -> Int32 {
  self.log_lines.length()
}

///|
/// Wrap this mock as a contract `Gpu` handle.
pub fn MockBackend::gpu(self : MockBackend) -> @gpu.Gpu {
  @gpu.Gpu::from_backend(self as &@gpu.GpuBackend)
}

///|
/// Create a contract `Surface` handle backed by this mock.
pub fn MockBackend::surface(self : MockBackend) -> @gpu.Surface {
  @gpu.Surface::from_backend(self as &@gpu.GpuBackend, self.alloc())
}

///|
pub fn MockBackend::set_request_adapter(
  self : MockBackend,
  outcome : MockOutcome,
) -> Unit {
  self.adapter_outcome.val = outcome
}

///|
pub fn MockBackend::set_request_device(
  self : MockBackend,
  outcome : MockOutcome,
) -> Unit {
  self.device_outcome.val = outcome
}

///|
pub fn MockBackend::set_map_async(
  self : MockBackend,
  outcome : MockOutcome,
) -> Unit {
  self.map_outcome.val = outcome
}

///|
pub fn MockBackend::set_on_submitted_work_done(
  self : MockBackend,
  outcome : MockOutcome,
) -> Unit {
  self.work_done_outcome.val = outcome
}

///|
pub fn MockBackend::set_compilation_info(
  self : MockBackend,
  outcome : MockOutcome,
) -> Unit {
  self.compile_outcome.val = outcome
}

///|
pub fn MockBackend::set_mapped_bytes(self : MockBackend, bytes : Bytes) -> Unit {
  self.mapped_bytes.val = bytes
}

///|
pub fn MockBackend::set_features(
  self : MockBackend,
  features : @gpu.GpuFeatures,
) -> Unit {
  self.features.val = features
}

///|
pub fn MockBackend::set_limits(
  self : MockBackend,
  limits : @gpu.GpuLimits,
) -> Unit {
  self.limits.val = limits
}

///|
pub fn MockBackend::set_compilation_messages(
  self : MockBackend,
  messages : Array[@gpu.CompilationMessage],
) -> Unit {
  self.messages.val = messages
}

///|
fn MockBackend::outcome_error(
  _self : MockBackend,
  outcome : MockOutcome,
  on_error : (@gpu.GpuError) -> Unit,
) -> Bool {
  match outcome {
    Error(msg) => {
      on_error(@gpu.GpuError::new(@gpu.GpuErrorKind::Unknown, msg))
      true
    }
    _ => false
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn backend_name(_self) {
  "mock"
}

///|
impl @gpu.GpuBackend for MockBackend with fn request_adapter(
  self,
  options,
  on_done,
  on_error,
) {
  self.record(
    "request_adapter(power=" +
    (match options.power_preference {
      Some(p) => p.to_string()
      None => "none"
    }) +
    ",fallback=" +
    options.force_fallback_adapter.to_string() +
    ")",
  )
  match self.adapter_outcome.val {
    Ok => on_done(Some(self.alloc()))
    Missing => on_done(None)
    Error(msg) => on_error(@gpu.GpuError::new(@gpu.GpuErrorKind::Unknown, msg))
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn preferred_canvas_format(self) {
  self.record("preferred_canvas_format")
  @gpu.TextureFormat::Bgra8Unorm
}

///|
impl @gpu.GpuBackend for MockBackend with fn adapter_request_device(
  self,
  _adapter,
  descriptor,
  on_done,
  on_error,
) {
  match descriptor {
    Some(d) =>
      self.record(
        "adapter_request_device(label=" +
        d.label +
        ",features=" +
        d.required_features.bits().to_string() +
        ")",
      )
    None => self.record("adapter_request_device(label=,features=-)")
  }
  match self.device_outcome.val {
    Ok => on_done(Some(self.alloc()))
    Missing => on_done(None)
    Error(msg) => on_error(@gpu.GpuError::new(@gpu.GpuErrorKind::Unknown, msg))
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn adapter_features(self, _adapter) {
  self.record("adapter_features")
  self.features.val
}

///|
impl @gpu.GpuBackend for MockBackend with fn adapter_limits(self, _adapter) {
  self.record("adapter_limits")
  self.limits.val
}

///|
impl @gpu.GpuBackend for MockBackend with fn resource_release(self, kind, id) {
  self.record(
    "resource_release(kind=" + kind.to_string() + ",id=" + id.to_string() + ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_queue(self, _device) {
  self.record("device_queue")
  self.alloc()
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_features(self, _device) {
  self.record("device_features")
  self.features.val
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_limits(self, _device) {
  self.record("device_limits")
  self.limits.val
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_buffer(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_buffer(size=" +
    descriptor.size.to_string() +
    ",usage=" +
    descriptor.usage.to_string() +
    ",mapped=" +
    descriptor.mapped_at_creation.to_string() +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_texture(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_texture(" +
    descriptor.size.width.to_string() +
    "x" +
    descriptor.size.height.to_string() +
    "," +
    descriptor.format.to_string() +
    ",usage=" +
    descriptor.usage.to_string() +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_sampler(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  match descriptor {
    Some(d) =>
      self.record(
        "create_sampler(address=" +
        d.address_mode_u.to_string() +
        ",anisotropy=" +
        d.max_anisotropy.to_string() +
        ")",
      )
    None => self.record("create_sampler(default)")
  }
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_shader_module(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_shader_module(label=" +
    descriptor.label +
    ",code_len=" +
    descriptor.code.length().to_string() +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_bind_group_layout(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_bind_group_layout(entries=" +
    descriptor.entries.length().to_string() +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_bind_group(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_bind_group(label=" +
    descriptor.label +
    ",entries=" +
    descriptor.entries.length().to_string() +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_pipeline_layout(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_pipeline_layout(layouts=" +
    descriptor.bind_group_layouts.length().to_string() +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_render_pipeline(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_render_pipeline(label=" +
    descriptor.label +
    ",layout=" +
    (match descriptor.layout {
      Some(_) => "explicit"
      None => "auto"
    }) +
    ",depth=" +
    (match descriptor.depth_stencil {
      Some(_) => "yes"
      None => "no"
    }) +
    ",fragment=" +
    (match descriptor.fragment {
      Some(_) => "yes"
      None => "no"
    }) +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_compute_pipeline(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_compute_pipeline(label=" +
    descriptor.label +
    ",entry=" +
    descriptor.entry_point +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_command_encoder(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  match descriptor {
    Some(d) => self.record("create_command_encoder(label=" + d.label + ")")
    None => self.record("create_command_encoder(default)")
  }
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_query_set(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_query_set(type=" +
    descriptor.type_.to_string() +
    ",count=" +
    descriptor.count.to_string() +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_destroy(self, _device) {
  self.record("device_destroy")
}

///|
impl @gpu.GpuBackend for MockBackend with fn queue_submit(
  self,
  _queue,
  command_buffers,
) {
  self.record(
    "queue_submit(count=" + command_buffers.length().to_string() + ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn queue_write_buffer(
  self,
  _queue,
  _buffer,
  buffer_offset,
  data,
  data_offset,
  size,
) {
  self.record(
    "queue_write_buffer(offset=" +
    buffer_offset.to_string() +
    ",data=" +
    data.length().to_string() +
    ",data_offset=" +
    (match data_offset {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ",size=" +
    (match size {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn queue_write_texture(
  self,
  _queue,
  destination,
  data,
  _data_layout,
  size,
) {
  self.record(
    "queue_write_texture(" +
    size.width.to_string() +
    "x" +
    size.height.to_string() +
    ",data=" +
    data.length().to_string() +
    ",aspect=" +
    destination.aspect.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn queue_on_submitted_work_done(
  self,
  _queue,
  on_done,
  on_error,
) {
  self.record("queue_on_submitted_work_done")
  if !self.outcome_error(self.work_done_outcome.val, on_error) {
    on_done()
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_map_async(
  self,
  _buffer,
  mode,
  offset,
  size,
  on_done,
  on_error,
) {
  self.record(
    "buffer_map_async(mode=" +
    mode.to_string() +
    ",offset=" +
    (match offset {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ",size=" +
    (match size {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ")",
  )
  if !self.outcome_error(self.map_outcome.val, on_error) {
    on_done()
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_get_mapped_range(
  self,
  _buffer,
  offset,
  size,
) {
  self.record(
    "buffer_get_mapped_range(offset=" +
    (match offset {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ",size=" +
    (match size {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ")",
  )
  self.mapped_bytes.val
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_unmap(self, _buffer) {
  self.record("buffer_unmap")
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_destroy(self, _buffer) {
  self.record("buffer_destroy")
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_create_view(
  self,
  _texture,
  descriptor,
) {
  let id = self.alloc()
  match descriptor {
    Some(d) =>
      self.record(
        "texture_create_view(label=" +
        d.label +
        ",base_mip=" +
        d.base_mip_level.to_string() +
        ")",
      )
    None => self.record("texture_create_view(default)")
  }
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_destroy(self, _texture) {
  self.record("texture_destroy")
}

///|
impl @gpu.GpuBackend for MockBackend with fn shader_module_get_compilation_info(
  self,
  _shader_module,
  on_done,
  on_error,
) {
  self.record("shader_module_get_compilation_info")
  if !self.outcome_error(self.compile_outcome.val, on_error) {
    on_done(self.messages.val)
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn query_set_destroy(self, _query_set) {
  self.record("query_set_destroy")
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_begin_render_pass(
  self,
  _encoder,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "begin_render_pass(label=" +
    descriptor.label +
    ",colors=" +
    descriptor.color_attachments.length().to_string() +
    ",load=" +
    (if descriptor.color_attachments.length() > 0 {
      descriptor.color_attachments[0].load_op.to_string()
    } else {
      "none"
    }) +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_begin_compute_pass(
  self,
  _encoder,
  descriptor,
) {
  let id = self.alloc()
  match descriptor {
    Some(d) => self.record("begin_compute_pass(label=" + d.label + ")")
    None => self.record("begin_compute_pass(default)")
  }
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_copy_buffer_to_buffer(
  self,
  _encoder,
  _source,
  source_offset,
  _destination,
  destination_offset,
  size,
) {
  self.record(
    "copy_buffer_to_buffer(src=" +
    source_offset.to_string() +
    ",dst=" +
    destination_offset.to_string() +
    ",size=" +
    size.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_copy_buffer_to_texture(
  self,
  _encoder,
  _source,
  _destination,
  copy_size,
) {
  self.record(
    "copy_buffer_to_texture(" +
    copy_size.width.to_string() +
    "x" +
    copy_size.height.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_copy_texture_to_buffer(
  self,
  _encoder,
  source,
  _destination,
  copy_size,
) {
  self.record(
    "copy_texture_to_buffer(" +
    copy_size.width.to_string() +
    "x" +
    copy_size.height.to_string() +
    ",aspect=" +
    source.aspect.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_copy_texture_to_texture(
  self,
  _encoder,
  _source,
  _destination,
  copy_size,
) {
  self.record(
    "copy_texture_to_texture(" +
    copy_size.width.to_string() +
    "x" +
    copy_size.height.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_clear_buffer(
  self,
  _encoder,
  _buffer,
  offset,
  size,
) {
  self.record(
    "clear_buffer(offset=" +
    (match offset {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ",size=" +
    (match size {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_finish(
  self,
  _encoder,
) {
  let id = self.alloc()
  self.record("command_encoder_finish")
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_set_pipeline(
  self,
  _pass,
  _pipeline,
) {
  self.record("render_pass_set_pipeline")
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_set_bind_group(
  self,
  _pass,
  index,
  bind_group,
  dynamic_offsets,
) {
  self.record(
    "render_pass_set_bind_group(index=" +
    index.to_string() +
    ",bound=" +
    (match bind_group {
      Some(_) => "yes"
      None => "no"
    }) +
    ",offsets=" +
    (match dynamic_offsets {
      Some(list) => list.length().to_string()
      None => "none"
    }) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_set_vertex_buffer(
  self,
  _pass,
  slot,
  _buffer,
  offset,
  size,
) {
  self.record(
    "render_pass_set_vertex_buffer(slot=" +
    slot.to_string() +
    ",offset=" +
    (match offset {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ",size=" +
    (match size {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_set_index_buffer(
  self,
  _pass,
  _buffer,
  index_format,
  offset,
  _size,
) {
  self.record(
    "render_pass_set_index_buffer(format=" +
    index_format.to_string() +
    ",offset=" +
    (match offset {
      Some(v) => v.to_string()
      None => "none"
    }) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_draw(
  self,
  _pass,
  vertex_count,
  instance_count,
  first_vertex,
  _first_instance,
) {
  self.record(
    "render_pass_draw(vertices=" +
    vertex_count.to_string() +
    ",instances=" +
    (match instance_count {
      Some(v) => v.to_string()
      None => "1"
    }) +
    ",first=" +
    (match first_vertex {
      Some(v) => v.to_string()
      None => "0"
    }) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_draw_indexed(
  self,
  _pass,
  index_count,
  instance_count,
  first_index,
  base_vertex,
  first_instance,
) {
  self.record(
    "render_pass_draw_indexed(indices=" +
    index_count.to_string() +
    ",instances=" +
    (match instance_count {
      Some(v) => v.to_string()
      None => "1"
    }) +
    ",first_index=" +
    (match first_index {
      Some(v) => v.to_string()
      None => "0"
    }) +
    ",base=" +
    (match base_vertex {
      Some(v) => v.to_string()
      None => "0"
    }) +
    ",first_instance=" +
    (match first_instance {
      Some(v) => v.to_string()
      None => "0"
    }) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_set_viewport(
  self,
  _pass,
  x,
  y,
  width,
  height,
  _min_depth,
  _max_depth,
) {
  self.record(
    "render_pass_set_viewport(" +
    x.to_string() +
    "," +
    y.to_string() +
    "," +
    width.to_string() +
    "," +
    height.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_set_scissor_rect(
  self,
  _pass,
  x,
  y,
  width,
  height,
) {
  self.record(
    "render_pass_set_scissor_rect(" +
    x.to_string() +
    "," +
    y.to_string() +
    "," +
    width.to_string() +
    "," +
    height.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_end(self, _pass) {
  self.record("render_pass_end")
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pass_set_pipeline(
  self,
  _pass,
  _pipeline,
) {
  self.record("compute_pass_set_pipeline")
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pass_set_bind_group(
  self,
  _pass,
  index,
  bind_group,
  dynamic_offsets,
) {
  self.record(
    "compute_pass_set_bind_group(index=" +
    index.to_string() +
    ",bound=" +
    (match bind_group {
      Some(_) => "yes"
      None => "no"
    }) +
    ",offsets=" +
    (match dynamic_offsets {
      Some(list) => list.length().to_string()
      None => "none"
    }) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pass_dispatch_workgroups(
  self,
  _pass,
  x,
  y,
  z,
) {
  self.record(
    "compute_pass_dispatch_workgroups(" +
    x.to_string() +
    "," +
    (match y {
      Some(v) => v.to_string()
      None => "1"
    }) +
    "," +
    (match z {
      Some(v) => v.to_string()
      None => "1"
    }) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pass_end(self, _pass) {
  self.record("compute_pass_end")
}

///|
impl @gpu.GpuBackend for MockBackend with fn surface_configure(
  self,
  _surface,
  config,
) {
  self.record(
    "surface_configure(format=" +
    config.format.to_string() +
    ",usage=" +
    config.usage.to_string() +
    ",alpha=" +
    config.alpha_mode.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn surface_unconfigure(self, _surface) {
  self.record("surface_unconfigure")
}

///|
impl @gpu.GpuBackend for MockBackend with fn surface_get_current_texture(
  self,
  _surface,
) {
  let id = self.alloc()
  self.record("surface_get_current_texture")
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn surface_present(self, _surface) {
  self.record("surface_present")
}

///|
impl @gpu.GpuBackend for MockBackend with fn surface_capabilities(
  self,
  _surface,
) {
  self.record("surface_capabilities")
  @gpu.SurfaceCapabilities::{
    alpha_modes: [
      @gpu.CanvasAlphaMode::Opaque,
      @gpu.CanvasAlphaMode::Premultiplied,
    ],
  }
}
