// Browser WebGPU backend implementing the pure MoonBit gpu contract.
// JS objects live behind the resource table; only contract types escape.

///|
/// The JS backend: owns the handle table (id -> JS object) and dispatches
/// every contract operation through `js_invoke` / promise bridging.
pub struct JsBackend {
  resources : Map[Int32, @mjs.JsValue]
  device_queues : Map[Int32, Int32]
  next_id : Ref[Int32]
}

///|
pub fn JsBackend::new() -> JsBackend {
  { resources: Map([]), device_queues: Map([]), next_id: { val: 1, }, }
}

///|
fn JsBackend::register(self : JsBackend, value : @mjs.JsValue) -> Int32 {
  let id = self.next_id.val
  self.next_id.val = id + 1
  self.resources.set(id, value)
  id
}

///|
fn JsBackend::lookup(self : JsBackend, id : Int32) -> @mjs.JsValue {
  self.resources.get(id).unwrap_or(@mjs.JsValue::undefined())
}

///|
fn JsBackend::release_id(self : JsBackend, id : Int32) -> Unit {
  self.resources.remove(id)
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
fn offsets_arg(offsets : Array[Int32]?) -> @mjs.JsValue {
  match offsets {
    Some(list) => js_array_of(list, @mjs.JsValue::from_int)
    None => @mjs.JsValue::undefined()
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
  js_promise_then(
    promise,
    fn(v) {
      if v.is_nullish() {
        on_done(None)
      } else {
        on_done(Some(self.register(v)))
      }
    },
    fn(e) { on_error(error_from_js(e)) },
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn preferred_canvas_format(_self) {
  let raw = js_invoke(raw_navigator_gpu(), "getPreferredCanvasFormat", [])
  @gpu.TextureFormat::of_string(raw.as_string()).unwrap_or(
    @gpu.TextureFormat::Bgra8Unorm,
  )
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
  js_promise_then(
    promise,
    fn(v) {
      if v.is_nullish() {
        on_done(None)
      } else {
        on_done(Some(self.register(v)))
      }
    },
    fn(e) { on_error(error_from_js(e)) },
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn adapter_features(self, adapter) {
  features_from_js(js_prop(self.lookup(adapter), "features"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn adapter_limits(self, adapter) {
  limits_from_js(js_prop(self.lookup(adapter), "limits"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn resource_release(self, kind, id) {
  let _ = kind
  self.release_id(id)
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_queue(self, device) {
  match self.device_queues.get(device) {
    Some(queue) => queue
    None => {
      let queue = self.register(js_prop(self.lookup(device), "queue"))
      self.device_queues.set(device, queue)
      queue
    }
  }
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_features(self, device) {
  features_from_js(js_prop(self.lookup(device), "features"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_limits(self, device) {
  limits_from_js(js_prop(self.lookup(device), "limits"))
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_buffer(
  self,
  device,
  descriptor,
) {
  self.register(
    js_invoke(self.lookup(device), "createBuffer", [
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
  self.register(
    js_invoke(self.lookup(device), "createTexture", [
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
  self.register(js_invoke(self.lookup(device), "createSampler", [desc]))
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_shader_module(
  self,
  device,
  descriptor,
) {
  self.register(
    js_invoke(self.lookup(device), "createShaderModule", [
      js_shader_module_descriptor(descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_bind_group_layout(
  self,
  device,
  descriptor,
) {
  self.register(
    js_invoke(self.lookup(device), "createBindGroupLayout", [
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
  self.register(
    js_invoke(self.lookup(device), "createBindGroup", [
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
  self.register(
    js_invoke(self.lookup(device), "createPipelineLayout", [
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
  self.register(
    js_invoke(self.lookup(device), "createRenderPipeline", [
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
  self.register(
    js_invoke(self.lookup(device), "createComputePipeline", [
      js_compute_pipeline_descriptor(self, descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_command_encoder(
  self,
  device,
  descriptor,
) {
  let desc = opt_js(map_opt(descriptor, js_command_encoder_descriptor))
  self.register(js_invoke(self.lookup(device), "createCommandEncoder", [desc]))
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_create_query_set(
  self,
  device,
  descriptor,
) {
  self.register(
    js_invoke(self.lookup(device), "createQuerySet", [
      js_query_set_descriptor(descriptor),
    ]),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn device_destroy(self, device) {
  let _ = js_invoke(self.lookup(device), "destroy", [])
  match self.device_queues.remove_and_get(device) {
    Some(queue) => self.release_id(queue)
    None => ()
  }
  self.release_id(device)
}

///|
impl @gpu.GpuBackend for JsBackend with fn queue_submit(
  self,
  queue,
  command_buffers,
) {
  let buffers = js_array_of(command_buffers, fn(id) { self.lookup(id) })
  let _ = js_invoke(self.lookup(queue), "submit", [buffers])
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
  let _ = js_invoke(self.lookup(queue), "writeBuffer", args)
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
  let _ = js_invoke(self.lookup(queue), "writeTexture", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn queue_on_submitted_work_done(
  self,
  queue,
  on_done,
  on_error,
) {
  let promise = js_invoke(self.lookup(queue), "onSubmittedWorkDone", [])
  js_promise_then(promise, fn(_v) { on_done() }, fn(e) {
    on_error(error_from_js(e))
  })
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
  js_promise_then(promise, fn(_v) { on_done() }, fn(e) {
    on_error(error_from_js(e))
  })
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_get_mapped_range(
  self,
  buffer,
  offset,
  size,
) {
  js_get_mapped_range(
    self.lookup(buffer),
    opt_is_some(offset),
    opt_i64_value(offset),
    opt_is_some(size),
    opt_i64_value(size),
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_unmap(self, buffer) {
  let _ = js_invoke(self.lookup(buffer), "unmap", [])
}

///|
impl @gpu.GpuBackend for JsBackend with fn buffer_destroy(self, buffer) {
  let _ = js_invoke(self.lookup(buffer), "destroy", [])
  self.release_id(buffer)
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_create_view(
  self,
  texture,
  descriptor,
) {
  let desc = opt_js(map_opt(descriptor, js_texture_view_descriptor))
  self.register(js_invoke(self.lookup(texture), "createView", [desc]))
}

///|
impl @gpu.GpuBackend for JsBackend with fn texture_destroy(self, texture) {
  let _ = js_invoke(self.lookup(texture), "destroy", [])
  self.release_id(texture)
}

///|
impl @gpu.GpuBackend for JsBackend with fn shader_module_get_compilation_info(
  self,
  shader_module,
  on_done,
  on_error,
) {
  let promise = js_invoke(self.lookup(shader_module), "getCompilationInfo", [])
  js_promise_then(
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
    fn(e) { on_error(error_from_js(e)) },
  )
}

///|
impl @gpu.GpuBackend for JsBackend with fn query_set_destroy(self, query_set) {
  let _ = js_invoke(self.lookup(query_set), "destroy", [])
  self.release_id(query_set)
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_begin_render_pass(
  self,
  encoder,
  descriptor,
) {
  self.register(
    js_invoke(self.lookup(encoder), "beginRenderPass", [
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
  let desc = opt_js(map_opt(descriptor, js_compute_pass_descriptor))
  self.register(js_invoke(self.lookup(encoder), "beginComputePass", [desc]))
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
  let _ = js_invoke(self.lookup(encoder), "copyBufferToBuffer", args)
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
  let _ = js_invoke(self.lookup(encoder), "copyBufferToTexture", args)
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
  let _ = js_invoke(self.lookup(encoder), "copyTextureToBuffer", args)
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
  let _ = js_invoke(self.lookup(encoder), "copyTextureToTexture", args)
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
  let _ = js_invoke(self.lookup(encoder), "clearBuffer", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn command_encoder_finish(self, encoder) {
  let command_buffer = self.register(
    js_invoke(self.lookup(encoder), "finish", []),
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
  let _ = js_invoke(self.lookup(pass), "setPipeline", [self.lookup(pipeline)])
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_set_bind_group(
  self,
  pass,
  index,
  bind_group,
  dynamic_offsets,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(index),
    bind_group_arg(self, bind_group),
    offsets_arg(dynamic_offsets),
  ]
  let _ = js_invoke(self.lookup(pass), "setBindGroup", args)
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
  let _ = js_invoke(self.lookup(pass), "setVertexBuffer", args)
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
  let _ = js_invoke(self.lookup(pass), "setIndexBuffer", args)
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
  let _ = js_invoke(self.lookup(pass), "draw", args)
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
  let _ = js_invoke(self.lookup(pass), "drawIndexed", args)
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
  let _ = js_invoke(self.lookup(pass), "setViewport", args)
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
  let _ = js_invoke(self.lookup(pass), "setScissorRect", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn render_pass_end(self, pass) {
  let _ = js_invoke(self.lookup(pass), "end", [])
  self.release_id(pass)
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_set_pipeline(
  self,
  pass,
  pipeline,
) {
  let _ = js_invoke(self.lookup(pass), "setPipeline", [self.lookup(pipeline)])
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_set_bind_group(
  self,
  pass,
  index,
  bind_group,
  dynamic_offsets,
) {
  let args : FixedArray[@mjs.JsValue] = [
    @mjs.JsValue::from_int(index),
    bind_group_arg(self, bind_group),
    offsets_arg(dynamic_offsets),
  ]
  let _ = js_invoke(self.lookup(pass), "setBindGroup", args)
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
  let _ = js_invoke(self.lookup(pass), "dispatchWorkgroups", args)
}

///|
impl @gpu.GpuBackend for JsBackend with fn compute_pass_end(self, pass) {
  let _ = js_invoke(self.lookup(pass), "end", [])
  self.release_id(pass)
}

///|
impl @gpu.GpuBackend for JsBackend with fn surface_configure(
  self,
  surface,
  config,
) {
  let _ = js_invoke(self.lookup(surface), "configure", [
    js_surface_configuration(self, config),
  ])
}

///|
impl @gpu.GpuBackend for JsBackend with fn surface_unconfigure(self, surface) {
  let _ = js_invoke(self.lookup(surface), "unconfigure", [])
}

///|
impl @gpu.GpuBackend for JsBackend with fn surface_get_current_texture(
  self,
  surface,
) {
  self.register(js_invoke(self.lookup(surface), "getCurrentTexture", []))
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
