// Browser WebGPU backend implementing the pure MoonBit gpu contract.
// JS objects live behind the resource table; only contract types escape.

///|
/// The JS backend: owns the handle table (id -> JS object), resource
/// ownership, error scopes and dispatches every contract operation through
/// `js_invoke` / promise bridging.
struct ErrorScope {
  filter : @gpu.ErrorFilter
  errors : Array[@gpu.GpuError]
}

///|
pub struct JsBackend {
  resources : Map[Int32, @mjs.JsValue]
  owners : Map[Int32, Int32]
  device_queues : Map[Int32, Int32]
  error_scopes : Map[Int32, Array[ErrorScope]]
  uncaptured_handlers : Map[Int32, (@gpu.GpuError) -> Unit]
  uncaptured_listeners : Map[Int32, @mjs.JsValue]
  surface_devices : Map[Int32, Int32]
  surface_textures : Map[Int32, Int32]
  next_id : Ref[Int32]
}

///|
pub fn JsBackend::new() -> JsBackend {
  {
    resources: Map([]),
    owners: Map([]),
    device_queues: Map([]),
    error_scopes: Map([]),
    uncaptured_handlers: Map([]),
    uncaptured_listeners: Map([]),
    surface_devices: Map([]),
    surface_textures: Map([]),
    next_id: { val: 1, },
  }
}

///|
/// Registers a JS object and returns its handle id. A nullish result (failed
/// or absent call) registers nothing and yields `0` (invalid handle).
fn JsBackend::register(self : JsBackend, value : @mjs.JsValue) -> Int32 {
  if value.is_nullish() {
    0
  } else {
    let id = self.next_id.val
    self.next_id.val = id + 1
    self.resources.set(id, value)
    id
  }
}

///|
fn JsBackend::register_owned(
  self : JsBackend,
  device : Int32,
  value : @mjs.JsValue,
) -> Int32 {
  let id = self.register(value)
  if id != 0 {
    self.owners.set(id, device)
  }
  id
}

///|
fn JsBackend::register_device(self : JsBackend, value : @mjs.JsValue) -> Int32 {
  let id = self.register(value)
  self.owners.set(id, id)
  id
}

///|
fn JsBackend::lookup(self : JsBackend, id : Int32) -> @mjs.JsValue {
  self.resources.get(id).unwrap_or(@mjs.JsValue::undefined())
}

///|
fn JsBackend::owner_of(self : JsBackend, id : Int32) -> Int32 {
  self.owners.get(id).unwrap_or(0)
}

///|
fn JsBackend::release_id(self : JsBackend, id : Int32) -> Unit {
  self.resources.remove(id)
  self.owners.remove(id)
}

///|
fn JsBackend::take_pending_error(self : JsBackend) -> @gpu.GpuError? {
  let _ = self
  let v = js_take_pending_error()
  if v.is_nullish() {
    None
  } else {
    Some(error_from_js(v))
  }
}

///|
fn JsBackend::deliver_uncaptured(
  self : JsBackend,
  device : Int32,
  err : @gpu.GpuError,
) -> Unit {
  match self.uncaptured_handlers.get(device) {
    Some(handler) => handler(err)
    None => ()
  }
}

///|
fn error_filter_matches(
  filter : @gpu.ErrorFilter,
  kind : @gpu.GpuErrorKind,
) -> Bool {
  match filter {
    Validation => kind == @gpu.GpuErrorKind::Validation
    OutOfMemory => kind == @gpu.GpuErrorKind::OutOfMemory
    Internal => kind == @gpu.GpuErrorKind::Internal
  }
}

///|
/// Routes a synchronous error to the innermost error scope whose filter
/// matches, or to its uncaptured-error handler when no scope accepts it.
fn JsBackend::dispatch_error(
  self : JsBackend,
  context_id : Int32,
  err : @gpu.GpuError,
) -> Unit {
  let device = self.owner_of(context_id)
  match self.error_scopes.get(device) {
    Some(stack) => {
      let mut captured = false
      for i in 0..<stack.length() {
        let scope = stack[stack.length() - 1 - i]
        if !captured && error_filter_matches(scope.filter, err.kind) {
          // WebGPU reports the first captured error from popErrorScope;
          // subsequent matching errors are still captured but need not grow
          // an unbounded per-scope array.
          if scope.errors.length() == 0 {
            scope.errors.push(err)
          }
          captured = true
        }
      }
      if !captured {
        self.deliver_uncaptured(device, err)
      }
    }
    None => self.deliver_uncaptured(device, err)
  }
}

///|
fn JsBackend::invoke(
  self : JsBackend,
  context_id : Int32,
  obj : @mjs.JsValue,
  name : String,
  args : FixedArray[@mjs.JsValue],
) -> @mjs.JsValue {
  let result = js_invoke(obj, name, args)
  match self.take_pending_error() {
    Some(err) => {
      self.dispatch_error(context_id, err)
      @mjs.JsValue::undefined()
    }
    None => result
  }
}

///|
fn JsBackend::get_prop(
  self : JsBackend,
  context_id : Int32,
  obj : @mjs.JsValue,
  key : String,
) -> @mjs.JsValue {
  let result = js_prop(obj, key)
  match self.take_pending_error() {
    Some(err) => {
      self.dispatch_error(context_id, err)
      @mjs.JsValue::undefined()
    }
    None => result
  }
}

///|
fn JsBackend::promise_then(
  self : JsBackend,
  promise : @mjs.JsValue,
  on_ok : (@mjs.JsValue) -> Unit,
  on_err : (@gpu.GpuError) -> Unit,
) -> Unit {
  match self.take_pending_error() {
    Some(err) => on_err(err)
    None => js_promise_then(promise, on_ok, fn(e) { on_err(error_from_js(e)) })
  }
}

///|
fn JsBackend::push_scope(
  self : JsBackend,
  device : Int32,
  filter : @gpu.ErrorFilter,
) -> Unit {
  match self.error_scopes.get(device) {
    Some(stack) => stack.push({ filter, errors: [], })
    None => {
      let stack : Array[ErrorScope] = [{ filter, errors: [], }]
      self.error_scopes.set(device, stack)
    }
  }
}

///|
fn JsBackend::pop_scope_errors(
  self : JsBackend,
  device : Int32,
) -> Array[@gpu.GpuError] {
  match self.error_scopes.get(device) {
    Some(stack) =>
      match stack.pop() {
        Some(scope) => scope.errors
        None => []
      }
    None => []
  }
}

///|
fn opt_i32_js(v : Int32?) -> @mjs.JsValue {
  opt_js(map_opt(v, @mjs.JsValue::from_int))
}

///|
fn bind_group_arg(self : JsBackend, id : Int32?) -> @mjs.JsValue {
  match id {
    Some(id) => self.lookup(id)
    None => @mjs.JsValue::null()
  }
}

///|
fn offsets_arg(offsets : Array[Int32]?, data_overload : Bool) -> @mjs.JsValue {
  match offsets {
    Some(list) =>
      if data_overload {
        js_uint32_array(FixedArray::makei(list.length(), fn(i) { list[i] }))
      } else {
        js_array_of(list, @mjs.JsValue::from_int)
      }
    None => @mjs.JsValue::undefined()
  }
}

///|
fn bind_group_args(
  self : JsBackend,
  index : Int32,
  bind_group : Int32?,
  dynamic_offsets : Array[Int32]?,
  dynamic_offsets_data_start : Int64?,
  dynamic_offsets_data_length : Int32?,
) -> FixedArray[@mjs.JsValue] {
  let data_overload = opt_is_some(dynamic_offsets_data_start) ||
    opt_is_some(dynamic_offsets_data_length)
  let offsets = offsets_arg(dynamic_offsets, data_overload)
  if data_overload {
    [
      @mjs.JsValue::from_int(index),
      bind_group_arg(self, bind_group),
      offsets,
      opt_i64_js(dynamic_offsets_data_start),
      opt_i32_js(dynamic_offsets_data_length),
    ]
  } else {
    [@mjs.JsValue::from_int(index), bind_group_arg(self, bind_group), offsets]
  }
}

///|
fn map_state_from_js(v : @mjs.JsValue) -> @gpu.BufferMapState {
  match @gpu.BufferMapState::of_string(v.as_string()) {
    Some(s) => s
    None => @gpu.BufferMapState::Unmapped
  }
}

///|
fn query_type_from_js(v : @mjs.JsValue) -> @gpu.QueryType {
  match @gpu.QueryType::of_string(v.as_string()) {
    Some(t) => t
    None => @gpu.QueryType::Timestamp
  }
}

///|
fn texture_dimension_from_js(v : @mjs.JsValue) -> @gpu.TextureDimension {
  match @gpu.TextureDimension::of_string(v.as_string()) {
    Some(d) => d
    None => @gpu.TextureDimension::D2D
  }
}

///|
fn texture_format_from_js(v : @mjs.JsValue) -> @gpu.TextureFormat {
  match @gpu.TextureFormat::of_string(v.as_string()) {
    Some(f) => f
    None => @gpu.TextureFormat::Rgba8Unorm
  }
}

///|
fn opt_texture_view_dimension_from_js(
  v : @mjs.JsValue,
) -> @gpu.TextureViewDimension? {
  if v.is_nullish() {
    None
  } else {
    Some(
      match @gpu.TextureViewDimension::of_string(v.as_string()) {
        Some(d) => d
        None => @gpu.TextureViewDimension::D2D
      },
    )
  }
}

///|
impl @gpu.GpuBackend for JsBackend with fn backend_name(_self) {
  "js"
}

///|
impl @gpu.GpuBackend for JsBackend with fn request_adapter(
  self,
  options,
  on_done,
  on_error,
) {
  let promise = js_invoke(raw_navigator_gpu(), "requestAdapter", [
    js_request_adapter_options(options),
  ])
  self.promise_then(
    promise,
    fn(v) {
      if v.is_nullish() {
        on_done(None)
      } else {
        on_done(Some(self.register(v)))
      }
    },
    on_error,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn preferred_canvas_format(self) {
  let raw = self.invoke(0, raw_navigator_gpu(), "getPreferredCanvasFormat", [])
  @gpu.TextureFormat::of_string(raw.as_string()).unwrap_or(
    @gpu.TextureFormat::Bgra8Unorm,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn wgsl_language_features(self) {
  let value = self.get_prop(0, raw_navigator_gpu(), "wgslLanguageFeatures")
  names_from_csv(js_collect_names(value))
}

///|
impl @gpu.GpuBackend for JsBackend with fn adapter_request_device(
  self,
  adapter,
  descriptor,
  on_done,
  on_error,
) {
  let desc = opt_js(map_opt(descriptor, js_request_device_descriptor))
  let promise = js_invoke(self.lookup(adapter), "requestDevice", [desc])
  self.promise_then(
    promise,
    fn(v) {
      if v.is_nullish() {
        on_done(None)
      } else {
        on_done(Some(self.register_device(v)))
      }
    },
    on_error,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn adapter_features(self, adapter) {
  features_from_js(self.get_prop(adapter, self.lookup(adapter), "features"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn adapter_limits(self, adapter) {
  limits_from_js(self.get_prop(adapter, self.lookup(adapter), "limits"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn adapter_info(self, adapter) {
  adapter_info_from_js(self.get_prop(adapter, self.lookup(adapter), "info"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn resource_release(self, kind, id) {
  match kind {
    Surface => {
      let _ = self.invoke(id, self.lookup(id), "unconfigure", [])
      match self.surface_textures.remove_and_get(id) {
        Some(tex) => self.release_id(tex)
        None => ()
      }
      self.surface_devices.remove(id)
      self.release_id(id)
    }
    _ => self.release_id(id)
  }
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_queue(self, device) {
  match self.device_queues.get(device) {
    Some(queue) => queue
    None => {
      let queue = self.register_owned(
        device,
        self.get_prop(device, self.lookup(device), "queue"),
      )
      self.device_queues.set(device, queue)
      queue
    }
  }
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_features(self, device) {
  features_from_js(self.get_prop(device, self.lookup(device), "features"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_limits(self, device) {
  limits_from_js(self.get_prop(device, self.lookup(device), "limits"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_adapter_info(self, device) {
  adapter_info_from_js(
    self.get_prop(device, self.lookup(device), "adapterInfo"),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_buffer(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createBuffer", [
      js_buffer_descriptor(descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_texture(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createTexture", [
      js_texture_descriptor(descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_sampler(
  self,
  device,
  descriptor,
) {
  let desc = opt_js(map_opt(descriptor, js_sampler_descriptor))
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createSampler", [desc]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_shader_module(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createShaderModule", [
      js_shader_module_descriptor(self, descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_bind_group_layout(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createBindGroupLayout", [
      js_bind_group_layout_descriptor(descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_bind_group(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createBindGroup", [
      js_bind_group_descriptor(self, descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_pipeline_layout(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createPipelineLayout", [
      js_pipeline_layout_descriptor(self, descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_render_pipeline(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createRenderPipeline", [
      js_render_pipeline_descriptor(self, descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_compute_pipeline(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createComputePipeline", [
      js_compute_pipeline_descriptor(self, descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_render_pipeline_async(
  self,
  device,
  descriptor,
  on_done,
  on_error,
) {
  let promise = js_invoke(self.lookup(device), "createRenderPipelineAsync", [
    js_render_pipeline_descriptor(self, descriptor),
  ])
  self.promise_then(
    promise,
    fn(v) {
      if v.is_nullish() {
        on_done(None)
      } else {
        on_done(Some(self.register_owned(device, v)))
      }
    },
    on_error,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_compute_pipeline_async(
  self,
  device,
  descriptor,
  on_done,
  on_error,
) {
  let promise = js_invoke(self.lookup(device), "createComputePipelineAsync", [
    js_compute_pipeline_descriptor(self, descriptor),
  ])
  self.promise_then(
    promise,
    fn(v) {
      if v.is_nullish() {
        on_done(None)
      } else {
        on_done(Some(self.register_owned(device, v)))
      }
    },
    on_error,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_command_encoder(
  self,
  device,
  descriptor,
) {
  let desc = opt_js(map_opt(descriptor, js_command_encoder_descriptor))
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createCommandEncoder", [desc]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_render_bundle_encoder(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createRenderBundleEncoder", [
      js_render_bundle_encoder_descriptor(descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_query_set(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "createQuerySet", [
      js_query_set_descriptor(descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_import_external_texture(
  self,
  device,
  descriptor,
) {
  self.register_owned(
    device,
    self.invoke(device, self.lookup(device), "importExternalTexture", [
      js_external_texture_descriptor(self, descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_destroy(self, device) {
  let _ = self.invoke(device, self.lookup(device), "destroy", [])
  match self.device_queues.remove_and_get(device) {
    Some(queue) => self.release_id(queue)
    None => ()
  }
  self.error_scopes.remove(device)
  match self.uncaptured_listeners.remove_and_get(device) {
    Some(listener) => js_remove_uncaptured_error(self.lookup(device), listener)
    None => ()
  }
  self.uncaptured_handlers.remove(device)
  let to_release : Array[Int32] = []
  for entry in self.owners {
    let id = entry.0
    let owner = entry.1
    if owner == device && id != device {
      to_release.push(id)
    }
  }
  for id in to_release {
    self.release_id(id)
  }
  for entry in self.surface_devices.to_array() {
    if entry.1 == device {
      self.surface_devices.remove(entry.0)
    }
  }
  self.release_id(device)
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_lost(self, device, on_done) {
  let promise = self.get_prop(device, self.lookup(device), "lost")
  js_promise_then(
    promise,
    fn(info) { on_done(device_lost_info_from_js(info)) },
    fn(e) {
      on_done(@gpu.DeviceLostInfo::{
        reason: @gpu.DeviceLostReason::Unknown,
        message: js_error_message(e),
      })
    },
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_set_uncaptured_error_handler(
  self,
  device,
  handler,
) {
  match self.uncaptured_listeners.remove_and_get(device) {
    Some(listener) => js_remove_uncaptured_error(self.lookup(device), listener)
    None => ()
  }
  self.uncaptured_handlers.set(device, handler)
  let listener = js_on_uncaptured_error(self.lookup(device), fn(e) {
    handler(error_from_js(e))
  })
  self.uncaptured_listeners.set(device, listener)
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_push_error_scope(
  self,
  device,
  filter,
) {
  let _ = self.invoke(device, self.lookup(device), "pushErrorScope", [
    @mjs.JsValue::from_string(filter.to_string()),
  ])
  self.push_scope(device, filter)
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_pop_error_scope(
  self,
  device,
  on_done,
  on_error,
) {
  let promise = js_invoke(self.lookup(device), "popErrorScope", [])
  match self.take_pending_error() {
    Some(err) => {
      let _ = self.pop_scope_errors(device)
      on_error(err)
    }
    None =>
      js_promise_then(
        promise,
        fn(v) {
          let scoped_errors = self.pop_scope_errors(device)
          if scoped_errors.length() > 0 {
            on_done(Some(scoped_errors[0]))
          } else if v.is_nullish() {
            on_done(None)
          } else {
            on_done(Some(error_from_js(v)))
          }
        },
        fn(e) {
          let _ = self.pop_scope_errors(device)
          on_error(error_from_js(e))
        },
      )
  }
}

///|
impl @gpu.GpuBackend for JsBackend with fn queue_submit(
  self,
  queue,
  command_buffers,
) {
  let buffers = js_array_of(command_buffers, fn(id) { self.lookup(id) })
  let _ = self.invoke(queue, self.lookup(queue), "submit", [buffers])
}

///|
impl @gpu.GpuBackend for JsBackend with fn queue_write_buffer(
  self,
  queue,
  buffer,
  buffer_offset,
  data,
  data_offset,
  size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(buffer),
    int64_to_js(buffer_offset),
    @mjs.JsValue::from_bytes(data),
    opt_i64_js(data_offset),
    opt_i64_js(size),
  ]
  let _ = self.invoke(queue, self.lookup(queue), "writeBuffer", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn queue_write_texture(
  self,
  queue,
  destination,
  data,
  data_layout,
  size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    js_texel_copy_texture_info(self, destination),
    @mjs.JsValue::from_bytes(data),
    js_texel_copy_buffer_layout(data_layout),
    js_extent3d(size),
  ]
  let _ = self.invoke(queue, self.lookup(queue), "writeTexture", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn queue_on_submitted_work_done(
  self,
  queue,
  on_done,
  on_error,
) {
  let promise = js_invoke(self.lookup(queue), "onSubmittedWorkDone", [])
  self.promise_then(promise, fn(_v) { on_done() }, on_error)
}

///|
impl @gpu.GpuBackend for JsBackend with fn queue_copy_external_image_to_texture(
  self,
  queue,
  source,
  destination,
  copy_size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    js_copy_external_image_source_info(self, source),
    js_copy_external_image_dest_info(self, destination),
    js_extent3d(copy_size),
  ]
  let _ = self.invoke(
    queue,
    self.lookup(queue),
    "copyExternalImageToTexture",
    args,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_map_async(
  self,
  buffer,
  mode,
  offset,
  size,
  on_done,
  on_error,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(mode),
    opt_i64_js(offset),
    opt_i64_js(size),
  ]
  let promise = js_invoke(self.lookup(buffer), "mapAsync", args)
  self.promise_then(promise, fn(_v) { on_done() }, on_error)
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_get_mapped_range(
  self,
  buffer,
  offset,
  size,
) {
  let bytes = js_get_mapped_range(
    self.lookup(buffer),
    opt_is_some(offset),
    opt_i64_value(offset),
    opt_is_some(size),
    opt_i64_value(size),
  )
  match self.take_pending_error() {
    Some(err) => self.dispatch_error(buffer, err)
    None => ()
  }
  bytes
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_unmap(self, buffer) {
  let _ = self.invoke(buffer, self.lookup(buffer), "unmap", [])
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_destroy(self, buffer) {
  let _ = self.invoke(buffer, self.lookup(buffer), "destroy", [])
  self.release_id(buffer)
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_map_state(self, buffer) {
  map_state_from_js(self.get_prop(buffer, self.lookup(buffer), "mapState"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_size(self, buffer) {
  self.get_prop(buffer, self.lookup(buffer), "size").as_double().to_int64()
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_usage(self, buffer) {
  self.get_prop(buffer, self.lookup(buffer), "usage").as_int()
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_create_view(
  self,
  texture,
  descriptor,
) {
  let desc = opt_js(map_opt(descriptor, js_texture_view_descriptor))
  self.register_owned(
    self.owner_of(texture),
    self.invoke(texture, self.lookup(texture), "createView", [desc]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_destroy(self, texture) {
  let _ = self.invoke(texture, self.lookup(texture), "destroy", [])
  self.release_id(texture)
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_width(self, texture) {
  self.get_prop(texture, self.lookup(texture), "width").as_int()
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_height(self, texture) {
  self.get_prop(texture, self.lookup(texture), "height").as_int()
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_depth_or_array_layers(
  self,
  texture,
) {
  self.get_prop(texture, self.lookup(texture), "depthOrArrayLayers").as_int()
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_mip_level_count(
  self,
  texture,
) {
  self.get_prop(texture, self.lookup(texture), "mipLevelCount").as_int()
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_sample_count(self, texture) {
  self.get_prop(texture, self.lookup(texture), "sampleCount").as_int()
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_dimension(self, texture) {
  texture_dimension_from_js(
    self.get_prop(texture, self.lookup(texture), "dimension"),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_format(self, texture) {
  texture_format_from_js(self.get_prop(texture, self.lookup(texture), "format"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_usage(self, texture) {
  self.get_prop(texture, self.lookup(texture), "usage").as_int()
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_binding_view_dimension(
  self,
  texture,
) {
  opt_texture_view_dimension_from_js(
    self.get_prop(texture, self.lookup(texture), "textureBindingViewDimension"),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn shader_module_get_compilation_info(
  self,
  shader_module,
  on_done,
  on_error,
) {
  let promise = js_invoke(self.lookup(shader_module), "getCompilationInfo", [])
  self.promise_then(
    promise,
    fn(info) {
      let list = js_prop(info, "messages")
      let count = js_seq_len(list)
      let messages : Array[@gpu.CompilationMessage] = []
      for i in 0..<count {
        let m = js_seq_get(list, i)
        let kind = @gpu.CompilationMessageKind::of_string(
          js_prop(m, "type").as_string(),
        ).unwrap_or(@gpu.CompilationMessageKind::Error)
        messages.push(@gpu.CompilationMessage::{
          message: js_prop(m, "message").as_string(),
          kind,
          line_num: js_prop(m, "lineNum").as_int(),
          line_pos: js_prop(m, "linePos").as_int(),
          offset: js_prop(m, "offset").as_int(),
          length: js_prop(m, "length").as_int(),
        })
      }
      on_done(messages)
    },
    on_error,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn query_set_destroy(self, query_set) {
  let _ = self.invoke(query_set, self.lookup(query_set), "destroy", [])
  self.release_id(query_set)
}

///|
impl @gpu.GpuBackend for JsBackend with fn query_set_type(self, query_set) {
  query_type_from_js(self.get_prop(query_set, self.lookup(query_set), "type"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn query_set_count(self, query_set) {
  self.get_prop(query_set, self.lookup(query_set), "count").as_int()
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pipeline_get_bind_group_layout(
  self,
  pipeline,
  index,
) {
  self.register_owned(
    self.owner_of(pipeline),
    self.invoke(pipeline, self.lookup(pipeline), "getBindGroupLayout", [
      @mjs.JsValue::from_int(index),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pipeline_get_bind_group_layout(
  self,
  pipeline,
  index,
) {
  self.register_owned(
    self.owner_of(pipeline),
    self.invoke(pipeline, self.lookup(pipeline), "getBindGroupLayout", [
      @mjs.JsValue::from_int(index),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_begin_render_pass(
  self,
  encoder,
  descriptor,
) {
  self.register_owned(
    self.owner_of(encoder),
    self.invoke(encoder, self.lookup(encoder), "beginRenderPass", [
      js_render_pass_descriptor(self, descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_begin_compute_pass(
  self,
  encoder,
  descriptor,
) {
  let desc = opt_js(
    map_opt(descriptor, fn(d) { js_compute_pass_descriptor(self, d) }),
  )
  self.register_owned(
    self.owner_of(encoder),
    self.invoke(encoder, self.lookup(encoder), "beginComputePass", [desc]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_copy_buffer_to_buffer(
  self,
  encoder,
  source,
  source_offset,
  destination,
  destination_offset,
  size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(source),
    int64_to_js(source_offset),
    self.lookup(destination),
    int64_to_js(destination_offset),
    int64_to_js(size),
  ]
  let _ = self.invoke(encoder, self.lookup(encoder), "copyBufferToBuffer", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_copy_buffer_to_texture(
  self,
  encoder,
  source,
  destination,
  copy_size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    js_texel_copy_buffer_info(self, source),
    js_texel_copy_texture_info(self, destination),
    js_extent3d(copy_size),
  ]
  let _ = self.invoke(
    encoder,
    self.lookup(encoder),
    "copyBufferToTexture",
    args,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_copy_texture_to_buffer(
  self,
  encoder,
  source,
  destination,
  copy_size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    js_texel_copy_texture_info(self, source),
    js_texel_copy_buffer_info(self, destination),
    js_extent3d(copy_size),
  ]
  let _ = self.invoke(
    encoder,
    self.lookup(encoder),
    "copyTextureToBuffer",
    args,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_copy_texture_to_texture(
  self,
  encoder,
  source,
  destination,
  copy_size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    js_texel_copy_texture_info(self, source),
    js_texel_copy_texture_info(self, destination),
    js_extent3d(copy_size),
  ]
  let _ = self.invoke(
    encoder,
    self.lookup(encoder),
    "copyTextureToTexture",
    args,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_clear_buffer(
  self,
  encoder,
  buffer,
  offset,
  size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(buffer),
    opt_i64_js(offset),
    opt_i64_js(size),
  ]
  let _ = self.invoke(encoder, self.lookup(encoder), "clearBuffer", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_resolve_query_set(
  self,
  encoder,
  query_set,
  first_query,
  query_count,
  destination,
  destination_offset,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(query_set),
    @mjs.JsValue::from_int(first_query),
    @mjs.JsValue::from_int(query_count),
    self.lookup(destination),
    int64_to_js(destination_offset),
  ]
  let _ = self.invoke(encoder, self.lookup(encoder), "resolveQuerySet", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_push_debug_group(
  self,
  encoder,
  label,
) {
  let _ = self.invoke(encoder, self.lookup(encoder), "pushDebugGroup", [
    @mjs.JsValue::from_string(label),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_pop_debug_group(
  self,
  encoder,
) {
  let _ = self.invoke(encoder, self.lookup(encoder), "popDebugGroup", [])
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_insert_debug_marker(
  self,
  encoder,
  marker,
) {
  let _ = self.invoke(encoder, self.lookup(encoder), "insertDebugMarker", [
    @mjs.JsValue::from_string(marker),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_finish(self, encoder) {
  let owner = self.owner_of(encoder)
  let command_buffer = self.register_owned(
    owner,
    self.invoke(encoder, self.lookup(encoder), "finish", []),
  )
  self.release_id(encoder)
  command_buffer
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_pipeline(
  self,
  pass,
  pipeline,
) {
  let _ = self.invoke(pass, self.lookup(pass), "setPipeline", [
    self.lookup(pipeline),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_bind_group(
  self,
  pass,
  index,
  bind_group,
  dynamic_offsets,
  dynamic_offsets_data_start,
  dynamic_offsets_data_length,
) {
  let args = bind_group_args(
    self, index, bind_group, dynamic_offsets, dynamic_offsets_data_start, dynamic_offsets_data_length,
  )
  let _ = self.invoke(pass, self.lookup(pass), "setBindGroup", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_vertex_buffer(
  self,
  pass,
  slot,
  buffer,
  offset,
  size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(slot),
    self.lookup(buffer),
    opt_i64_js(offset),
    opt_i64_js(size),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "setVertexBuffer", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_index_buffer(
  self,
  pass,
  buffer,
  index_format,
  offset,
  size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(buffer),
    @mjs.JsValue::from_string(index_format.to_string()),
    opt_i64_js(offset),
    opt_i64_js(size),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "setIndexBuffer", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_draw(
  self,
  pass,
  vertex_count,
  instance_count,
  first_vertex,
  first_instance,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(vertex_count),
    opt_i32_js(instance_count),
    opt_i32_js(first_vertex),
    opt_i32_js(first_instance),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "draw", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_draw_indexed(
  self,
  pass,
  index_count,
  instance_count,
  first_index,
  base_vertex,
  first_instance,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(index_count),
    opt_i32_js(instance_count),
    opt_i32_js(first_index),
    opt_i32_js(base_vertex),
    opt_i32_js(first_instance),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "drawIndexed", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_draw_indirect(
  self,
  pass,
  indirect_buffer,
  indirect_offset,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(indirect_buffer),
    int64_to_js(indirect_offset),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "drawIndirect", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_draw_indexed_indirect(
  self,
  pass,
  indirect_buffer,
  indirect_offset,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(indirect_buffer),
    int64_to_js(indirect_offset),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "drawIndexedIndirect", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_viewport(
  self,
  pass,
  x,
  y,
  width,
  height,
  min_depth,
  max_depth,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_double(x),
    @mjs.JsValue::from_double(y),
    @mjs.JsValue::from_double(width),
    @mjs.JsValue::from_double(height),
    @mjs.JsValue::from_double(min_depth),
    @mjs.JsValue::from_double(max_depth),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "setViewport", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_scissor_rect(
  self,
  pass,
  x,
  y,
  width,
  height,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(x),
    @mjs.JsValue::from_int(y),
    @mjs.JsValue::from_int(width),
    @mjs.JsValue::from_int(height),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "setScissorRect", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_blend_constant(
  self,
  pass,
  color,
) {
  let _ = self.invoke(pass, self.lookup(pass), "setBlendConstant", [
    js_color(color),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_stencil_reference(
  self,
  pass,
  reference,
) {
  let _ = self.invoke(pass, self.lookup(pass), "setStencilReference", [
    @mjs.JsValue::from_int(reference),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_begin_occlusion_query(
  self,
  pass,
  query_index,
) {
  let _ = self.invoke(pass, self.lookup(pass), "beginOcclusionQuery", [
    @mjs.JsValue::from_int(query_index),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_end_occlusion_query(
  self,
  pass,
) {
  let _ = self.invoke(pass, self.lookup(pass), "endOcclusionQuery", [])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_execute_bundles(
  self,
  pass,
  bundles,
) {
  let raw = js_array_of(bundles, fn(id) { self.lookup(id) })
  let _ = self.invoke(pass, self.lookup(pass), "executeBundles", [raw])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_immediates(
  self,
  pass,
  range_start,
  data,
  data_offset,
  data_size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(range_start),
    @mjs.JsValue::from_bytes(data),
    opt_i64_js(data_offset),
    opt_i64_js(data_size),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "setImmediates", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_push_debug_group(
  self,
  pass,
  label,
) {
  let _ = self.invoke(pass, self.lookup(pass), "pushDebugGroup", [
    @mjs.JsValue::from_string(label),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_pop_debug_group(
  self,
  pass,
) {
  let _ = self.invoke(pass, self.lookup(pass), "popDebugGroup", [])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_insert_debug_marker(
  self,
  pass,
  marker,
) {
  let _ = self.invoke(pass, self.lookup(pass), "insertDebugMarker", [
    @mjs.JsValue::from_string(marker),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_end(self, pass) {
  let _ = self.invoke(pass, self.lookup(pass), "end", [])
  self.release_id(pass)
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_set_pipeline(
  self,
  pass,
  pipeline,
) {
  let _ = self.invoke(pass, self.lookup(pass), "setPipeline", [
    self.lookup(pipeline),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_set_bind_group(
  self,
  pass,
  index,
  bind_group,
  dynamic_offsets,
  dynamic_offsets_data_start,
  dynamic_offsets_data_length,
) {
  let args = bind_group_args(
    self, index, bind_group, dynamic_offsets, dynamic_offsets_data_start, dynamic_offsets_data_length,
  )
  let _ = self.invoke(pass, self.lookup(pass), "setBindGroup", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_dispatch_workgroups(
  self,
  pass,
  x,
  y,
  z,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(x),
    opt_i32_js(y),
    opt_i32_js(z),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "dispatchWorkgroups", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_dispatch_workgroups_indirect(
  self,
  pass,
  indirect_buffer,
  indirect_offset,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(indirect_buffer),
    int64_to_js(indirect_offset),
  ]
  let _ = self.invoke(
    pass,
    self.lookup(pass),
    "dispatchWorkgroupsIndirect",
    args,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_set_immediates(
  self,
  pass,
  range_start,
  data,
  data_offset,
  data_size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(range_start),
    @mjs.JsValue::from_bytes(data),
    opt_i64_js(data_offset),
    opt_i64_js(data_size),
  ]
  let _ = self.invoke(pass, self.lookup(pass), "setImmediates", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_push_debug_group(
  self,
  pass,
  label,
) {
  let _ = self.invoke(pass, self.lookup(pass), "pushDebugGroup", [
    @mjs.JsValue::from_string(label),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_pop_debug_group(
  self,
  pass,
) {
  let _ = self.invoke(pass, self.lookup(pass), "popDebugGroup", [])
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_insert_debug_marker(
  self,
  pass,
  marker,
) {
  let _ = self.invoke(pass, self.lookup(pass), "insertDebugMarker", [
    @mjs.JsValue::from_string(marker),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_end(self, pass) {
  let _ = self.invoke(pass, self.lookup(pass), "end", [])
  self.release_id(pass)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_set_pipeline(
  self,
  encoder,
  pipeline,
) {
  let _ = self.invoke(encoder, self.lookup(encoder), "setPipeline", [
    self.lookup(pipeline),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_set_bind_group(
  self,
  encoder,
  index,
  bind_group,
  dynamic_offsets,
  dynamic_offsets_data_start,
  dynamic_offsets_data_length,
) {
  let args = bind_group_args(
    self, index, bind_group, dynamic_offsets, dynamic_offsets_data_start, dynamic_offsets_data_length,
  )
  let _ = self.invoke(encoder, self.lookup(encoder), "setBindGroup", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_set_immediates(
  self,
  encoder,
  range_start,
  data,
  data_offset,
  data_size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(range_start),
    @mjs.JsValue::from_bytes(data),
    opt_i64_js(data_offset),
    opt_i64_js(data_size),
  ]
  let _ = self.invoke(encoder, self.lookup(encoder), "setImmediates", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_set_index_buffer(
  self,
  encoder,
  buffer,
  index_format,
  offset,
  size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(buffer),
    @mjs.JsValue::from_string(index_format.to_string()),
    opt_i64_js(offset),
    opt_i64_js(size),
  ]
  let _ = self.invoke(encoder, self.lookup(encoder), "setIndexBuffer", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_set_vertex_buffer(
  self,
  encoder,
  slot,
  buffer,
  offset,
  size,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(slot),
    self.lookup(buffer),
    opt_i64_js(offset),
    opt_i64_js(size),
  ]
  let _ = self.invoke(encoder, self.lookup(encoder), "setVertexBuffer", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_draw(
  self,
  encoder,
  vertex_count,
  instance_count,
  first_vertex,
  first_instance,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(vertex_count),
    opt_i32_js(instance_count),
    opt_i32_js(first_vertex),
    opt_i32_js(first_instance),
  ]
  let _ = self.invoke(encoder, self.lookup(encoder), "draw", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_draw_indexed(
  self,
  encoder,
  index_count,
  instance_count,
  first_index,
  base_vertex,
  first_instance,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(index_count),
    opt_i32_js(instance_count),
    opt_i32_js(first_index),
    opt_i32_js(base_vertex),
    opt_i32_js(first_instance),
  ]
  let _ = self.invoke(encoder, self.lookup(encoder), "drawIndexed", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_draw_indirect(
  self,
  encoder,
  indirect_buffer,
  indirect_offset,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(indirect_buffer),
    int64_to_js(indirect_offset),
  ]
  let _ = self.invoke(encoder, self.lookup(encoder), "drawIndirect", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_draw_indexed_indirect(
  self,
  encoder,
  indirect_buffer,
  indirect_offset,
) {
  let args : FixedArray[@mjs.JsValue] = [
    self.lookup(indirect_buffer),
    int64_to_js(indirect_offset),
  ]
  let _ = self.invoke(
    encoder,
    self.lookup(encoder),
    "drawIndexedIndirect",
    args,
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_push_debug_group(
  self,
  encoder,
  label,
) {
  let _ = self.invoke(encoder, self.lookup(encoder), "pushDebugGroup", [
    @mjs.JsValue::from_string(label),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_pop_debug_group(
  self,
  encoder,
) {
  let _ = self.invoke(encoder, self.lookup(encoder), "popDebugGroup", [])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_insert_debug_marker(
  self,
  encoder,
  marker,
) {
  let _ = self.invoke(encoder, self.lookup(encoder), "insertDebugMarker", [
    @mjs.JsValue::from_string(marker),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_bundle_encoder_finish(
  self,
  encoder,
  descriptor,
) {
  let owner = self.owner_of(encoder)
  let desc = opt_js(map_opt(descriptor, js_render_bundle_descriptor))
  let bundle = self.register_owned(
    owner,
    self.invoke(encoder, self.lookup(encoder), "finish", [desc]),
  )
  self.release_id(encoder)
  bundle
}

///|
impl @gpu.GpuBackend for JsBackend with fn surface_configure(
  self,
  surface,
  config,
) {
  let _ = self.invoke(surface, self.lookup(surface), "configure", [
    js_surface_configuration(self, config),
  ])
  self.surface_devices.set(surface, config.device.id)
}

///|
impl @gpu.GpuBackend for JsBackend with fn surface_unconfigure(self, surface) {
  let _ = self.invoke(surface, self.lookup(surface), "unconfigure", [])
  match self.surface_textures.remove_and_get(surface) {
    Some(tex) => self.release_id(tex)
    None => ()
  }
  self.surface_devices.remove(surface)
}

///|
impl @gpu.GpuBackend for JsBackend with fn surface_get_current_texture(
  self,
  surface,
) {
  let device = self.surface_devices.get(surface).unwrap_or(0)
  let texture = self.invoke(
    surface,
    self.lookup(surface),
    "getCurrentTexture",
    [],
  )
  let id = self.register_owned(device, texture)
  match self.surface_textures.remove_and_get(surface) {
    Some(previous) => self.release_id(previous)
    None => ()
  }
  if id != 0 {
    self.surface_textures.set(surface, id)
  }
  id
}

///|
impl @gpu.GpuBackend for JsBackend with fn surface_present(_self, surface) {
  let _ = surface
}

///|
impl @gpu.GpuBackend for JsBackend with fn surface_capabilities(self, surface) {
  let _ = self
  let _ = surface
  @gpu.SurfaceCapabilities::{
    alpha_modes: [
      @gpu.CanvasAlphaMode::Opaque,
      @gpu.CanvasAlphaMode::Premultiplied,
    ],
  }
}

///|
impl @gpu.GpuBackend for JsBackend with fn surface_get_configuration(
  self,
  surface,
) {
  let config = self.invoke(surface, self.lookup(surface), "getConfiguration", [])
  let device = self.surface_devices.get(surface).unwrap_or(0)
  surface_config_info_from_js(config, device)
}

// --- browser entry points ---

///|
let shared_js_backend : JsBackend = JsBackend::new()

///|
/// The browser's `navigator.gpu` wrapped as a contract `Gpu`, or `None` when
/// WebGPU is unavailable (Node, insecure context).
pub fn navigator_gpu() -> @gpu.Gpu? {
  let v = raw_navigator_gpu()
  if v.is_nullish() {
    None
  } else {
    Some(@gpu.Gpu::from_backend(shared_js_backend))
  }
}

///|
/// `canvas.getContext("webgpu")` wrapped as a contract `Surface`, or `None`
/// when the context cannot be created.
pub fn canvas_context(canvas : @mjs.JsValue) -> @gpu.Surface? {
  let ctx = raw_canvas_context(canvas)
  if ctx.is_nullish() {
    None
  } else {
    Some(
      @gpu.Surface::from_backend(
        shared_js_backend,
        shared_js_backend.register(ctx),
      ),
    )
  }
}

///|
/// Registers an external image source (video frame / canvas / image bitmap)
/// with the shared JS backend.
pub fn external_image(source : @mjs.JsValue) -> @gpu.ExternalImageSource {
  @gpu.ExternalImageSource::from_backend(
    shared_js_backend,
    shared_js_backend.register(source),
  )
}
