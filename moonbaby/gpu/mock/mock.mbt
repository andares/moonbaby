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
  map_payloads : Ref[Array[Bytes]]
  features : Ref[@gpu.GpuFeatures]
  limits : Ref[@gpu.GpuLimits]
  messages : Ref[Array[@gpu.CompilationMessage]]
  released : Map[Int32, Bool]
  pipeline_outcome : Ref[MockOutcome]
  error_scope_outcome : Ref[MockOutcome]
  pop_error_hook : Ref[(() -> Unit)?]
  lost_info : Ref[@gpu.DeviceLostInfo]
  uncaptured_handlers : Map[Int32, (@gpu.GpuError) -> Unit]
  surface_configs : Map[Int32, @gpu.SurfaceConfigurationInfo]
  wgsl_features : Ref[Array[String]]
  buffer_descriptors : Map[Int32, @gpu.BufferDescriptor]
  buffer_states : Map[Int32, @gpu.BufferMapState]
  texture_descriptors : Map[Int32, @gpu.TextureDescriptor]
  write_buffer_payloads : Array[Bytes]
  write_texture_payloads : Array[Bytes]
  query_set_descriptors : Map[Int32, @gpu.QuerySetDescriptor]
  surface_width : Ref[Int32]
  surface_height : Ref[Int32]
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
    map_payloads: { val: [], },
    features: {
      val: @gpu.GpuFeatures::from_bits(@gpu.FEATURE_TIMESTAMP_QUERY),
    },
    limits: { val: @gpu.GpuLimits::default(), },
    messages: { val: [], },
    released: Map([]),
    pipeline_outcome: { val: MockOutcome::Ok, },
    error_scope_outcome: { val: MockOutcome::Ok, },
    pop_error_hook: { val: None, },
    lost_info: {
      val: @gpu.DeviceLostInfo::{
        reason: @gpu.DeviceLostReason::Destroyed,
        message: "device lost",
      },
    },
    uncaptured_handlers: Map([]),
    surface_configs: Map([]),
    wgsl_features: { val: [], },
    buffer_descriptors: Map([]),
    buffer_states: Map([]),
    texture_descriptors: Map([]),
    write_buffer_payloads: [],
    write_texture_payloads: [],
    query_set_descriptors: Map([]),
    surface_width: { val: 4, },
    surface_height: { val: 4, },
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
fn MockBackend::mark_released(self : MockBackend, id : Int32) -> Unit {
  self.released.set(id, true)
}

///|
/// Number of handles the mock has observed released/destroyed/finished.
pub fn MockBackend::released_count(self : MockBackend) -> Int32 {
  self.released.length()
}

///|
/// Payloads passed to `queue.writeBuffer` in call order (test observability
/// for UBO byte comparison against goldens).
pub fn MockBackend::buffer_write_payloads(self : MockBackend) -> Array[Bytes] {
  self.write_buffer_payloads
}

///|
/// Payloads passed to `queue.writeTexture` in call order. The same reusable
/// upload Bytes view appears by identity on subsequent uploads.
pub fn MockBackend::texture_write_payloads(self : MockBackend) -> Array[Bytes] {
  self.write_texture_payloads
}

///|
/// Sets the injectable outcome for `createRenderPipelineAsync` /
/// `createComputePipelineAsync`.
pub fn MockBackend::set_pipeline_outcome(
  self : MockBackend,
  outcome : MockOutcome,
) -> Unit {
  self.pipeline_outcome.val = outcome
}

///|
/// Sets the injectable outcome for `popErrorScope`: `Ok` -> no error,
/// `Missing` -> a captured validation error, `Error(msg)` -> rejection.
pub fn MockBackend::set_pop_error_scope(
  self : MockBackend,
  outcome : MockOutcome,
) -> Unit {
  self.error_scope_outcome.val = outcome
}

///|
/// Installs a synchronous hook run before each `popErrorScope` outcome, used
/// to exercise lifecycle changes between GPU submission and scope completion.
pub fn MockBackend::set_pop_error_hook(
  self : MockBackend,
  hook : (() -> Unit)?,
) -> Unit {
  self.pop_error_hook.val = hook
}

///|
/// Sets the info reported through `device.lost`.
pub fn MockBackend::set_lost_info(
  self : MockBackend,
  info : @gpu.DeviceLostInfo,
) -> Unit {
  self.lost_info.val = info
}

///|
/// Sets the names returned by `wgslLanguageFeatures()`.
pub fn MockBackend::set_wgsl_language_features(
  self : MockBackend,
  names : Array[String],
) -> Unit {
  self.wgsl_features.val = names
}

///|
/// Sets the swapchain texture size reported by `getCurrentTexture`.
pub fn MockBackend::set_surface_size(
  self : MockBackend,
  width : Int32,
  height : Int32,
) -> Unit {
  self.surface_width.val = width
  self.surface_height.val = height
}

///|
/// Invokes every registered uncaptured-error handler.
pub fn MockBackend::trigger_uncaptured_error(
  self : MockBackend,
  error : @gpu.GpuError,
) -> Unit {
  self.uncaptured_handlers.each(fn(_device, handler) { handler(error) })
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
/// Create a contract `ExternalImageSource` handle backed by this mock.
pub fn MockBackend::external_image_source(
  self : MockBackend,
) -> @gpu.ExternalImageSource {
  @gpu.ExternalImageSource::from_backend(self as &@gpu.GpuBackend, self.alloc())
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
/// Queue per-map payloads consumed in order by `buffer_get_mapped_range`.
pub fn MockBackend::set_map_payloads(
  self : MockBackend,
  payloads : Array[Bytes],
) -> Unit {
  self.map_payloads.val = payloads.copy()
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
fn mock_opt_i64(v : Int64?) -> String {
  match v {
    Some(x) => x.to_string()
    None => "none"
  }
}

///|
fn mock_opt_str(v : String?) -> String {
  match v {
    Some(x) => x
    None => "none"
  }
}

///|
fn mock_opt_i32(v : Int32?) -> String {
  match v {
    Some(x) => x.to_string()
    None => "none"
  }
}

///|
fn mock_bound(group : Int32?) -> String {
  match group {
    Some(_) => "yes"
    None => "no"
  }
}

///|
fn mock_offsets(offsets : Array[Int32]?) -> String {
  match offsets {
    Some(list) => list.length().to_string()
    None => "none"
  }
}

///|
fn mock_color_space(cs : @gpu.ColorSpace?) -> @gpu.ColorSpace {
  match cs {
    Some(c) => c
    None => @gpu.ColorSpace::Srgb
  }
}

///|
fn MockBackend::resolve_pipeline_outcome(
  self : MockBackend,
  on_done : (Int32?) -> Unit,
  on_error : (@gpu.GpuError) -> Unit,
) -> Unit {
  match self.pipeline_outcome.val {
    Ok => on_done(Some(self.alloc()))
    Missing => on_done(None)
    Error(msg) => on_error(@gpu.GpuError::new(@gpu.GpuErrorKind::Unknown, msg))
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
impl @gpu.GpuBackend for MockBackend with fn wgsl_language_features(self) {
  self.record("wgsl_language_features")
  self.wgsl_features.val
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
        ",limits=" +
        (match d.required_limits {
          Some(_) => "set"
          None => "default"
        }) +
        ")",
      )
    None => self.record("adapter_request_device(label=,features=-,limits=-)")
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
impl @gpu.GpuBackend for MockBackend with fn adapter_info(self, _adapter) {
  self.record("adapter_info")
  @gpu.GpuAdapterInfo::{
    vendor: "mock",
    architecture: "mock",
    device: "mock",
    description: "",
    subgroup_min_size: None,
    subgroup_max_size: None,
    is_fallback_adapter: false,
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn resource_release(self, kind, id) {
  self.record(
    "resource_release(kind=" + kind.to_string() + ",id=" + id.to_string() + ")",
  )
  self.mark_released(id)
  if kind == @gpu.ResourceKind::Surface {
    self.surface_configs.remove(id)
  }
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
  self.buffer_descriptors.set(id, descriptor)
  self.buffer_states.set(
    id,
    if descriptor.mapped_at_creation {
      @gpu.BufferMapState::Mapped
    } else {
      @gpu.BufferMapState::Unmapped
    },
  )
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
  self.texture_descriptors.set(id, descriptor)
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
    mock_opt_str(descriptor.entry_point) +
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
  self.query_set_descriptors.set(id, descriptor)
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
impl @gpu.GpuBackend for MockBackend with fn device_destroy(self, device) {
  self.record("device_destroy")
  self.mark_released(device)
  self.uncaptured_handlers.remove(device)
  for entry in self.surface_configs.to_array() {
    if entry.1.device_id == device {
      self.surface_configs.remove(entry.0)
    }
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_adapter_info(self, _device) {
  self.record("device_adapter_info")
  @gpu.GpuAdapterInfo::{
    vendor: "mock",
    architecture: "mock",
    device: "mock",
    description: "",
    subgroup_min_size: None,
    subgroup_max_size: None,
    is_fallback_adapter: false,
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_lost(self, _device, on_done) {
  self.record("device_lost")
  on_done(self.lost_info.val)
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_set_uncaptured_error_handler(
  self,
  device,
  handler,
) {
  self.record("device_set_uncaptured_error_handler")
  self.uncaptured_handlers.set(device, handler)
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_push_error_scope(
  self,
  _device,
  filter,
) {
  self.record("device_push_error_scope(filter=" + filter.to_string() + ")")
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_pop_error_scope(
  self,
  _device,
  on_done,
  on_error,
) {
  self.record("device_pop_error_scope")
  match self.pop_error_hook.val {
    Some(hook) => hook()
    None => ()
  }
  match self.error_scope_outcome.val {
    Ok => on_done(None)
    Missing =>
      on_done(
        Some(
          @gpu.GpuError::new(
            @gpu.GpuErrorKind::Validation,
            "injected error scope error",
          ),
        ),
      )
    Error(msg) => on_error(@gpu.GpuError::new(@gpu.GpuErrorKind::Unknown, msg))
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_import_external_texture(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "import_external_texture(label=" +
    descriptor.label +
    ",source=" +
    descriptor.source.id.to_string() +
    ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_render_pipeline_async(
  self,
  _device,
  descriptor,
  on_done,
  on_error,
) {
  self.record("create_render_pipeline_async(label=" + descriptor.label + ")")
  self.resolve_pipeline_outcome(on_done, on_error)
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_compute_pipeline_async(
  self,
  _device,
  descriptor,
  on_done,
  on_error,
) {
  self.record("create_compute_pipeline_async(label=" + descriptor.label + ")")
  self.resolve_pipeline_outcome(on_done, on_error)
}

///|
impl @gpu.GpuBackend for MockBackend with fn device_create_render_bundle_encoder(
  self,
  _device,
  descriptor,
) {
  let id = self.alloc()
  self.record(
    "create_render_bundle_encoder(label=" +
    descriptor.label +
    ",colors=" +
    descriptor.color_formats.length().to_string() +
    ")",
  )
  id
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
  self.write_buffer_payloads.push(data)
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
  self.write_texture_payloads.push(data)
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
impl @gpu.GpuBackend for MockBackend with fn queue_copy_external_image_to_texture(
  self,
  _queue,
  source,
  destination,
  copy_size,
) {
  self.record(
    "queue_copy_external_image_to_texture(source=" +
    source.source.id.to_string() +
    ",flip=" +
    source.flip_y.to_string() +
    ",dest=" +
    destination.texture.id.to_string() +
    ",size=" +
    copy_size.width.to_string() +
    "x" +
    copy_size.height.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_map_async(
  self,
  buffer,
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
    self.buffer_states.set(buffer, @gpu.BufferMapState::Mapped)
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
  let payloads = self.map_payloads.val
  if payloads.length() > 0 {
    payloads.remove(0)
  } else {
    self.mapped_bytes.val
  }
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_unmap(self, buffer) {
  self.record("buffer_unmap")
  self.buffer_states.set(buffer, @gpu.BufferMapState::Unmapped)
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_destroy(self, buffer) {
  self.record("buffer_destroy")
  self.mark_released(buffer)
  self.buffer_states.set(buffer, @gpu.BufferMapState::Unmapped)
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_map_state(self, buffer) {
  self.record("buffer_map_state")
  self.buffer_states.get(buffer).unwrap_or(@gpu.BufferMapState::Unmapped)
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_size(self, buffer) {
  self.record("buffer_size")
  self.buffer_descriptors
  .get(buffer)
  .unwrap_or(@gpu.BufferDescriptor::new(0L, 0)).size
}

///|
impl @gpu.GpuBackend for MockBackend with fn buffer_usage(self, buffer) {
  self.record("buffer_usage")
  self.buffer_descriptors
  .get(buffer)
  .unwrap_or(@gpu.BufferDescriptor::new(0L, 0)).usage
}

///|
fn MockBackend::texture_descriptor(
  self : MockBackend,
  texture : Int32,
) -> @gpu.TextureDescriptor {
  self.texture_descriptors
  .get(texture)
  .unwrap_or(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(0, 0),
      @gpu.TextureFormat::Rgba8Unorm,
      0,
    ),
  )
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
impl @gpu.GpuBackend for MockBackend with fn texture_destroy(self, texture) {
  self.record("texture_destroy")
  self.mark_released(texture)
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_width(self, texture) {
  self.record("texture_width")
  self.texture_descriptor(texture).size.width
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_height(self, texture) {
  self.record("texture_height")
  self.texture_descriptor(texture).size.height
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_depth_or_array_layers(
  self,
  texture,
) {
  self.record("texture_depth_or_array_layers")
  self.texture_descriptor(texture).size.depth_or_array_layers
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_mip_level_count(
  self,
  texture,
) {
  self.record("texture_mip_level_count")
  self.texture_descriptor(texture).mip_level_count
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_sample_count(self, texture) {
  self.record("texture_sample_count")
  self.texture_descriptor(texture).sample_count
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_dimension(self, texture) {
  self.record("texture_dimension")
  self.texture_descriptor(texture).dimension
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_format(self, texture) {
  self.record("texture_format")
  self.texture_descriptor(texture).format
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_usage(self, texture) {
  self.record("texture_usage")
  self.texture_descriptor(texture).usage
}

///|
impl @gpu.GpuBackend for MockBackend with fn texture_binding_view_dimension(
  self,
  texture,
) {
  self.record("texture_binding_view_dimension")
  self.texture_descriptor(texture).texture_binding_view_dimension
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
impl @gpu.GpuBackend for MockBackend with fn query_set_destroy(self, query_set) {
  self.record("query_set_destroy")
  self.mark_released(query_set)
}

///|
impl @gpu.GpuBackend for MockBackend with fn query_set_type(self, query_set) {
  self.record("query_set_type")
  self.query_set_descriptors
  .get(query_set)
  .unwrap_or(@gpu.QuerySetDescriptor::{
    label: "",
    type_: @gpu.QueryType::Timestamp,
    count: 0,
  }).type_
}

///|
impl @gpu.GpuBackend for MockBackend with fn query_set_count(self, query_set) {
  self.record("query_set_count")
  self.query_set_descriptors
  .get(query_set)
  .unwrap_or(@gpu.QuerySetDescriptor::{
    label: "",
    type_: @gpu.QueryType::Timestamp,
    count: 0,
  }).count
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pipeline_get_bind_group_layout(
  self,
  _pipeline,
  index,
) {
  let id = self.alloc()
  self.record(
    "render_pipeline_get_bind_group_layout(index=" + index.to_string() + ")",
  )
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pipeline_get_bind_group_layout(
  self,
  _pipeline,
  index,
) {
  let id = self.alloc()
  self.record(
    "compute_pipeline_get_bind_group_layout(index=" + index.to_string() + ")",
  )
  id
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
    (match descriptor.color_attachments.get(0) {
      Some(Some(a)) => a.load_op.to_string()
      Some(None) => "null"
      None => "none"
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
    mock_opt_i64(size) +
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
  encoder,
  descriptor,
) {
  let id = self.alloc()
  match descriptor {
    Some(d) => self.record("command_encoder_finish(label=" + d.label + ")")
    None => self.record("command_encoder_finish")
  }
  self.mark_released(encoder)
  id
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_resolve_query_set(
  self,
  _encoder,
  query_set,
  first_query,
  query_count,
  destination,
  destination_offset,
) {
  self.record(
    "resolve_query_set(query=" +
    query_set.to_string() +
    ",first=" +
    first_query.to_string() +
    ",count=" +
    query_count.to_string() +
    ",dest=" +
    destination.to_string() +
    ",offset=" +
    destination_offset.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_push_debug_group(
  self,
  _encoder,
  label,
) {
  self.record("encoder_push_debug_group(label=" + label + ")")
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_pop_debug_group(
  self,
  _encoder,
) {
  self.record("encoder_pop_debug_group")
}

///|
impl @gpu.GpuBackend for MockBackend with fn command_encoder_insert_debug_marker(
  self,
  _encoder,
  marker,
) {
  self.record("encoder_insert_debug_marker(marker=" + marker + ")")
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
  dynamic_offsets_data_start,
  dynamic_offsets_data_length,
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
    ",start=" +
    mock_opt_i64(dynamic_offsets_data_start) +
    ",length=" +
    mock_opt_i32(dynamic_offsets_data_length) +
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
impl @gpu.GpuBackend for MockBackend with fn render_pass_set_blend_constant(
  self,
  _pass,
  color,
) {
  self.record(
    "render_pass_set_blend_constant(" +
    color.r.to_string() +
    "," +
    color.g.to_string() +
    "," +
    color.b.to_string() +
    "," +
    color.a.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_set_stencil_reference(
  self,
  _pass,
  reference,
) {
  self.record(
    "render_pass_set_stencil_reference(" + reference.to_string() + ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_begin_occlusion_query(
  self,
  _pass,
  query_index,
) {
  self.record(
    "render_pass_begin_occlusion_query(" + query_index.to_string() + ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_end_occlusion_query(
  self,
  _pass,
) {
  self.record("render_pass_end_occlusion_query")
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_execute_bundles(
  self,
  _pass,
  bundles,
) {
  self.record(
    "render_pass_execute_bundles(count=" + bundles.length().to_string() + ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_draw_indirect(
  self,
  _pass,
  indirect_buffer,
  indirect_offset,
) {
  self.record(
    "render_pass_draw_indirect(buffer=" +
    indirect_buffer.to_string() +
    ",offset=" +
    indirect_offset.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_draw_indexed_indirect(
  self,
  _pass,
  indirect_buffer,
  indirect_offset,
) {
  self.record(
    "render_pass_draw_indexed_indirect(buffer=" +
    indirect_buffer.to_string() +
    ",offset=" +
    indirect_offset.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_set_immediates(
  self,
  _pass,
  range_start,
  data,
  data_offset,
  data_size,
) {
  self.record(
    "render_pass_set_immediates(start=" +
    range_start.to_string() +
    ",len=" +
    data.length().to_string() +
    ",offset=" +
    mock_opt_i64(data_offset) +
    ",size=" +
    mock_opt_i64(data_size) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_push_debug_group(
  self,
  _pass,
  label,
) {
  self.record("render_pass_push_debug_group(label=" + label + ")")
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_pop_debug_group(
  self,
  _pass,
) {
  self.record("render_pass_pop_debug_group")
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_insert_debug_marker(
  self,
  _pass,
  marker,
) {
  self.record("render_pass_insert_debug_marker(marker=" + marker + ")")
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_pass_end(self, pass) {
  self.record("render_pass_end")
  self.mark_released(pass)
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
  dynamic_offsets_data_start,
  dynamic_offsets_data_length,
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
    ",start=" +
    mock_opt_i64(dynamic_offsets_data_start) +
    ",length=" +
    mock_opt_i32(dynamic_offsets_data_length) +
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
impl @gpu.GpuBackend for MockBackend with fn compute_pass_dispatch_workgroups_indirect(
  self,
  _pass,
  indirect_buffer,
  indirect_offset,
) {
  self.record(
    "compute_pass_dispatch_workgroups_indirect(buffer=" +
    indirect_buffer.to_string() +
    ",offset=" +
    indirect_offset.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pass_set_immediates(
  self,
  _pass,
  range_start,
  data,
  data_offset,
  data_size,
) {
  self.record(
    "compute_pass_set_immediates(start=" +
    range_start.to_string() +
    ",len=" +
    data.length().to_string() +
    ",offset=" +
    mock_opt_i64(data_offset) +
    ",size=" +
    mock_opt_i64(data_size) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pass_push_debug_group(
  self,
  _pass,
  label,
) {
  self.record("compute_pass_push_debug_group(label=" + label + ")")
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pass_pop_debug_group(
  self,
  _pass,
) {
  self.record("compute_pass_pop_debug_group")
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pass_insert_debug_marker(
  self,
  _pass,
  marker,
) {
  self.record("compute_pass_insert_debug_marker(marker=" + marker + ")")
}

///|
impl @gpu.GpuBackend for MockBackend with fn compute_pass_end(self, pass) {
  self.record("compute_pass_end")
  self.mark_released(pass)
}

///|
impl @gpu.GpuBackend for MockBackend with fn surface_configure(
  self,
  surface,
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
  self.surface_configs.set(surface, @gpu.SurfaceConfigurationInfo::{
    device_id: config.device.id,
    format: config.format,
    usage: config.usage,
    alpha_mode: config.alpha_mode,
    view_formats: config.view_formats,
    color_space: mock_color_space(config.color_space),
    tone_mapping: config.tone_mapping,
  })
}

///|
impl @gpu.GpuBackend for MockBackend with fn surface_unconfigure(self, surface) {
  self.record("surface_unconfigure")
  self.surface_configs.remove(surface)
}

///|
impl @gpu.GpuBackend for MockBackend with fn surface_get_current_texture(
  self,
  surface,
) {
  let id = self.alloc()
  self.record("surface_get_current_texture")
  let config = self.surface_configs.get(surface)
  self.texture_descriptors.set(
    id,
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(self.surface_width.val, self.surface_height.val),
      match config {
        Some(info) => info.format
        None => @gpu.TextureFormat::Rgba8Unorm
      },
      match config {
        Some(info) => info.usage
        None => @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT
      },
      label="swapchain",
    ),
  )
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

///|
impl @gpu.GpuBackend for MockBackend with fn surface_get_configuration(
  self,
  surface,
) {
  self.record("surface_get_configuration")
  self.surface_configs.get(surface)
}

// --- render bundle encoder ---

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_set_pipeline(
  self,
  _encoder,
  _pipeline,
) {
  self.record("bundle_encoder_set_pipeline")
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_set_bind_group(
  self,
  _encoder,
  index,
  bind_group,
  dynamic_offsets,
  dynamic_offsets_data_start,
  dynamic_offsets_data_length,
) {
  self.record(
    "bundle_encoder_set_bind_group(index=" +
    index.to_string() +
    ",bound=" +
    mock_bound(bind_group) +
    ",offsets=" +
    mock_offsets(dynamic_offsets) +
    ",start=" +
    mock_opt_i64(dynamic_offsets_data_start) +
    ",length=" +
    mock_opt_i32(dynamic_offsets_data_length) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_set_immediates(
  self,
  _encoder,
  range_start,
  data,
  data_offset,
  data_size,
) {
  self.record(
    "bundle_encoder_set_immediates(start=" +
    range_start.to_string() +
    ",len=" +
    data.length().to_string() +
    ",offset=" +
    mock_opt_i64(data_offset) +
    ",size=" +
    mock_opt_i64(data_size) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_set_index_buffer(
  self,
  _encoder,
  _buffer,
  index_format,
  offset,
  size,
) {
  self.record(
    "bundle_encoder_set_index_buffer(format=" +
    index_format.to_string() +
    ",offset=" +
    mock_opt_i64(offset) +
    ",size=" +
    mock_opt_i64(size) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_set_vertex_buffer(
  self,
  _encoder,
  slot,
  _buffer,
  offset,
  size,
) {
  self.record(
    "bundle_encoder_set_vertex_buffer(slot=" +
    slot.to_string() +
    ",offset=" +
    mock_opt_i64(offset) +
    ",size=" +
    mock_opt_i64(size) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_draw(
  self,
  _encoder,
  vertex_count,
  instance_count,
  first_vertex,
  first_instance,
) {
  self.record(
    "bundle_encoder_draw(vertices=" +
    vertex_count.to_string() +
    ",instances=" +
    mock_opt_i32(instance_count) +
    ",first=" +
    mock_opt_i32(first_vertex) +
    ",first_instance=" +
    mock_opt_i32(first_instance) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_draw_indexed(
  self,
  _encoder,
  index_count,
  instance_count,
  first_index,
  base_vertex,
  first_instance,
) {
  self.record(
    "bundle_encoder_draw_indexed(indices=" +
    index_count.to_string() +
    ",instances=" +
    mock_opt_i32(instance_count) +
    ",first_index=" +
    mock_opt_i32(first_index) +
    ",base=" +
    mock_opt_i32(base_vertex) +
    ",first_instance=" +
    mock_opt_i32(first_instance) +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_draw_indirect(
  self,
  _encoder,
  indirect_buffer,
  indirect_offset,
) {
  self.record(
    "bundle_encoder_draw_indirect(buffer=" +
    indirect_buffer.to_string() +
    ",offset=" +
    indirect_offset.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_draw_indexed_indirect(
  self,
  _encoder,
  indirect_buffer,
  indirect_offset,
) {
  self.record(
    "bundle_encoder_draw_indexed_indirect(buffer=" +
    indirect_buffer.to_string() +
    ",offset=" +
    indirect_offset.to_string() +
    ")",
  )
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_push_debug_group(
  self,
  _encoder,
  label,
) {
  self.record("bundle_encoder_push_debug_group(label=" + label + ")")
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_pop_debug_group(
  self,
  _encoder,
) {
  self.record("bundle_encoder_pop_debug_group")
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_insert_debug_marker(
  self,
  _encoder,
  marker,
) {
  self.record("bundle_encoder_insert_debug_marker(marker=" + marker + ")")
}

///|
impl @gpu.GpuBackend for MockBackend with fn render_bundle_encoder_finish(
  self,
  encoder,
  _descriptor,
) {
  let id = self.alloc()
  self.record("render_bundle_encoder_finish")
  self.mark_released(encoder)
  id
}
