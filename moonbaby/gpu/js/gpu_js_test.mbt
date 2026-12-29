// Node-side integration tests for the JS backend: a fake `navigator.gpu`
// records every WebGPU call; promises resolve/reject synchronously.

///|
extern "js" fn fake_install() -> Unit =
  #|() => {
  #|  const calls = [];
  #|  globalThis.__mbCalls = calls;
  #|  globalThis.__mbAdapterMode = 'adapter';
  #|  globalThis.__mbDeviceMode = 'device';
  #|  globalThis.__mbMapMode = 'resolve';
  #|  globalThis.__mbFormatMode = 'ok';
  #|  globalThis.__mbMessageMode = 'ok';
  #|  globalThis.__mbWorkDoneMode = 'resolve';
  #|  const resolveWith = (v) => ({ then(cb, err) { cb(v); return { then(_a, err2) { if (err2) err2('chain'); } }; }, catch(_cb) {} });
  #|  const rejectWith = (e) => ({ then(_cb, errCb) { if (errCb) errCb(e); }, catch(cb) { cb(e); } });
  #|  const queue = {
  #|    submit(bufs) { calls.push('submit:' + bufs.length); },
  #|    writeBuffer(_b, offset, data, dataOffset, size) {
  #|      calls.push('writeBuffer:' + offset + ':' + data.length + ':' + (dataOffset === undefined ? 'u' : dataOffset) + ':' + (size === undefined ? 'u' : size));
  #|    },
  #|    writeTexture(_d, data, _l, size) { calls.push('writeTexture:' + size.width + 'x' + size.height + ':' + data.length); },
  #|    onSubmittedWorkDone() { calls.push('onSubmittedWorkDone'); if (globalThis.__mbWorkDoneMode === 'reject') return rejectWith('work failed'); return resolveWith(undefined); },
  #|  };
  #|  const makePass = () => ({
  #|    setPipeline() { calls.push('pass.setPipeline'); },
  #|    setBindGroup(index, group, offsets) {
  #|      calls.push('pass.setBindGroup:' + index + ':' + (group === null ? 'null' : (group === undefined ? 'u' : 'g')) + ':' + (offsets === undefined ? 'u' : offsets.length));
  #|    },
  #|    setVertexBuffer(slot) { calls.push('pass.setVertexBuffer:' + slot); },
  #|    setIndexBuffer(_b, format) { calls.push('pass.setIndexBuffer:' + format); },
  #|    draw(count, instance) { calls.push('draw:' + count + ':' + (instance === undefined ? 'u' : instance)); },
  #|    drawIndexed(count) { calls.push('drawIndexed:' + count); },
  #|    setViewport() { calls.push('setViewport'); },
  #|    setScissorRect() { calls.push('setScissorRect'); },
  #|    end() { calls.push('pass.end'); },
  #|  });
  #|  const makeComputePass = () => ({
  #|    setPipeline() { calls.push('compute.setPipeline'); },
  #|    setBindGroup(index, group, offsets) {
  #|      calls.push('compute.setBindGroup:' + index + ':' + (group === null ? 'null' : 'g') + ':' + (offsets === undefined ? 'u' : offsets.length));
  #|    },
  #|    dispatchWorkgroups(x, y) { calls.push('dispatch:' + x + ':' + (y === undefined ? 'u' : y)); },
  #|    end() { calls.push('compute.end'); },
  #|  });
  #|  const makeEncoder = () => ({
  #|    beginRenderPass(desc) {
  #|      const load = desc.colorAttachments.length > 0 ? desc.colorAttachments[0].loadOp : 'none';
  #|      calls.push('beginRenderPass:' + desc.colorAttachments.length + ':' + (desc.depthStencilAttachment ? 'depth' : 'nodepth') + ':' + load);
  #|      return makePass();
  #|    },
  #|    beginComputePass(desc) { calls.push('beginComputePass:' + (desc ? desc.label : 'u')); return makeComputePass(); },
  #|    copyBufferToBuffer() { calls.push('copyBufferToBuffer'); },
  #|    copyBufferToTexture() { calls.push('copyBufferToTexture'); },
  #|    copyTextureToBuffer() { calls.push('copyTextureToBuffer'); },
  #|    copyTextureToTexture() { calls.push('copyTextureToTexture'); },
  #|    clearBuffer(_b, offset, size) { calls.push('clearBuffer:' + (offset === undefined ? 'u' : offset) + ':' + (size === undefined ? 'u' : size)); },
  #|    finish() { calls.push('finish'); return { kind: 'command-buffer' }; },
  #|  });
  #|  const makeBuffer = () => ({
  #|    mapAsync(mode, offset, size) {
  #|      calls.push('mapAsync:' + mode + ':' + (offset === undefined ? 'u' : offset) + ':' + (size === undefined ? 'u' : size));
  #|      if (globalThis.__mbMapMode === 'reject') return rejectWith('map failed');
  #|      return resolveWith(undefined);
  #|    },
  #|    getMappedRange(offset, size) {
  #|      calls.push('getMappedRange:' + (offset === undefined ? 'u' : offset) + ':' + (size === undefined ? 'u' : size));
  #|      return new Uint8Array([51, 102, 153, 255]).buffer;
  #|    },
  #|    unmap() { calls.push('unmap'); },
  #|    destroy() { calls.push('buffer.destroy'); },
  #|  });
  #|  const fakeDevice = {
  #|    features: new Set(['timestamp-query']),
  #|    limits: { maxTextureDimension2D: 16384, maxBindGroups: 4 },
  #|    queue,
  #|    createBuffer(desc) { calls.push('createBuffer:' + desc.size + ':' + desc.usage + ':' + desc.mappedAtCreation); return makeBuffer(); },
  #|    createTexture(desc) {
  #|      calls.push('createTexture:' + desc.size.width + 'x' + desc.size.height + ':' + desc.format + ':' + desc.usage);
  #|      return { createView(desc) { calls.push('createView:' + (desc ? desc.format + ':' + desc.dimension + ':' + desc.baseMipLevel : 'u')); return { kind: 'view' }; }, destroy() { calls.push('texture.destroy'); } };
  #|    },
  #|    createSampler(desc) { calls.push('createSampler:' + (desc ? desc.addressModeU + ':' + desc.maxAnisotropy : 'u')); return { kind: 'sampler' }; },
  #|    createShaderModule(desc) { calls.push('createShaderModule:' + desc.code.length + ':' + desc.label); return { getCompilationInfo() { calls.push('getCompilationInfo'); const mode = globalThis.__mbMessageMode; if (mode === 'reject') return rejectWith('compile failed'); const messages = mode === 'bad'
  #|      ? [{ message: 'odd', type: 'not-a-kind', lineNum: 2, linePos: 3, offset: 4, length: 5 }]
  #|      : [{ message: 'ok', type: 'warning', lineNum: 1, linePos: 7, offset: 0, length: 3 }]; return resolveWith({ messages }); } }; },
  #|    createBindGroupLayout(desc) {
  #|      const kinds = desc.entries.map((e) => ['buffer', 'sampler', 'texture', 'storageTexture', 'externalTexture'].filter((k) => e[k] !== undefined));
  #|      calls.push('createBindGroupLayout:' + desc.entries.length + ':' + kinds.map((k) => k.join('+')).join(','));
  #|      return { kind: 'bgl' };
  #|    },
  #|    createBindGroup(desc) {
  #|      const resources = desc.entries.map((e) => e.resource && e.resource.buffer !== undefined
  #|        ? 'buffer:size-' + (e.resource.size === undefined ? 'u' : e.resource.size)
  #|        : (e.resource && e.resource.kind) || 'unknown');
  #|      calls.push('createBindGroup:' + desc.entries.length + ':' + resources.join(','));
  #|      return { kind: 'bg' };
  #|    },
  #|    createPipelineLayout(desc) { calls.push('createPipelineLayout:' + desc.bindGroupLayouts.length); return { kind: 'pl' }; },
  #|    createRenderPipeline(desc) { calls.push('createRenderPipeline:' + (desc.depthStencil ? 'depth' : 'nodepth') + ':' + (desc.fragment ? desc.fragment.targets.length : 'nofrag')); return { kind: 'rp' }; },
  #|    createComputePipeline(desc) { calls.push('createComputePipeline:' + desc.compute.entryPoint + ':top-' + (desc.entryPoint === undefined ? 'u' : 'bad')); return { kind: 'cp' }; },
  #|    createCommandEncoder(desc) { calls.push('createCommandEncoder:' + (desc ? desc.label : 'u')); return makeEncoder(); },
  #|    createQuerySet(desc) { calls.push('createQuerySet:' + desc.type + ':' + desc.count); return { destroy() { calls.push('queryset.destroy'); } }; },
  #|    destroy() { calls.push('device.destroy'); },
  #|  };
  #|  const fakeAdapter = {
  #|    features: new Set(['timestamp-query', 'float32-filterable']),
  #|    limits: { maxTextureDimension2D: 16384, maxBindGroups: 4 },
  #|    requestDevice(desc) {
  #|      calls.push('requestDevice:' + (desc ? desc.label + ':' + desc.requiredFeatures.length : 'u'));
  #|      const m = globalThis.__mbDeviceMode;
  #|      if (m === 'null') return resolveWith(null);
  #|      if (m === 'reject') return rejectWith('device failed');
  #|      return resolveWith(fakeDevice);
  #|    },
  #|  };
  #|  const fakeGpu = {
  #|    getPreferredCanvasFormat() { calls.push('getPreferredCanvasFormat'); return globalThis.__mbFormatMode === 'bad' ? 'not-a-format' : 'bgra8unorm'; },
  #|    requestAdapter(opts) {
  #|      calls.push('requestAdapter:' + (opts ? String(opts.forceFallbackAdapter) : 'u'));
  #|      const m = globalThis.__mbAdapterMode;
  #|      if (m === 'null') return resolveWith(null);
  #|      if (m === 'reject') return rejectWith('adapter failed');
  #|      return resolveWith(fakeAdapter);
  #|    },
  #|  };
  #|  const fakeCtx = {
  #|    configure(cfg) { calls.push('configure:' + cfg.format + ':' + cfg.alphaMode + ':' + cfg.usage); },
  #|    unconfigure() { calls.push('unconfigure'); },
  #|    getCurrentTexture() { calls.push('getCurrentTexture'); return { createView() { calls.push('canvas.createView'); return {}; } }; },
  #|  };
  #|  globalThis.__mbCanvas = { getContext(kind) { calls.push('getContext:' + kind); return fakeCtx; } };
  #|  globalThis.__mbNullCanvas = { getContext(kind) { calls.push('nullCanvas.getContext:' + kind); return null; } };
  #|  Object.defineProperty(globalThis, 'navigator', { value: { gpu: fakeGpu }, configurable: true });
  #|}

///|
extern "js" fn fake_clear_navigator() -> Unit = "() => { Object.defineProperty(globalThis, 'navigator', { value: {}, configurable: true }); }"

///|
extern "js" fn fake_canvas() -> @mjs.JsValue = "() => globalThis.__mbCanvas"

///|
extern "js" fn fake_null_canvas() -> @mjs.JsValue = "() => globalThis.__mbNullCanvas"

///|
extern "js" fn fake_calls() -> String = "() => globalThis.__mbCalls.join('|')"

///|
extern "js" fn fake_count(token : String) -> Int32 = "(t) => globalThis.__mbCalls.filter((line) => line.startsWith(t)).length"

///|
extern "js" fn fake_set_mode(key : String, mode : String) -> Unit = "(k, m) => { globalThis[k] = m; }"

///|
test "navigator_gpu is None without WebGPU" {
  fake_clear_navigator()
  assert_true(@js.navigator_gpu() is None)
}

///|
test "canvas context null and surface surface operations" {
  fake_install()
  assert_true(@js.canvas_context(fake_null_canvas()) is None)
  let surface = @js.canvas_context(fake_canvas()).unwrap()
  let caps = surface.capabilities()
  assert_eq(caps.alpha_modes.length(), 2)
  let gpu = @js.navigator_gpu().unwrap()
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  gpu.request_adapter(on_done=fn(adapter) {
    adapter
    .unwrap()
    .request_device(on_done=fn(device) {
      device_ref.val = device
      let device = device.unwrap()
      let config = @gpu.SurfaceConfiguration::new(
        device,
        gpu.preferred_canvas_format(),
      )
      surface.configure(config)
      let tex = surface.get_current_texture()
      let _ = tex.create_view()
      surface.present()
      surface.unconfigure()
      // Also exercise destroying a device for which no queue handle was made.
      device.destroy()
    })
  })
  let log = fake_calls()
  assert_true(log.contains("getContext:webgpu"))
  assert_true(log.contains("configure:bgra8unorm:premultiplied:16"))
  assert_true(log.contains("getCurrentTexture"))
  assert_true(log.contains("canvas.createView"))
  assert_true(log.contains("unconfigure"))
  fake_clear_navigator()
}

///|
test "preferred canvas format falls back on unknown format" {
  fake_install()
  fake_set_mode("__mbFormatMode", "bad")
  let gpu = @js.navigator_gpu().unwrap()
  let fmt = gpu.preferred_canvas_format()
  assert_eq(fmt.to_string(), "bgra8unorm")
  fake_clear_navigator()
}

///|
test "full contract flow through the js backend" {
  fake_install()
  let gpu = @js.navigator_gpu().unwrap()
  assert_eq(gpu.backend_name(), "js")
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  let _ = gpu.request_adapter(
    options=@gpu.RequestAdapterOptions::{
      power_preference: Some(@gpu.PowerPreference::HighPerformance),
      force_fallback_adapter: false,
    },
    on_done=fn(a) { adapter_ref.val = a },
  )
  let adapter = adapter_ref.val.unwrap()
  assert_true(adapter.features().has(@gpu.FEATURE_TIMESTAMP_QUERY))
  assert_false(adapter.features().has(@gpu.FEATURE_SHADER_F16))
  assert_true(adapter.limits().max_texture_dimension2d == 16384L)
  let _ = adapter.request_device(
    descriptor=@gpu.RequestDeviceDescriptor::{
      label: "dev",
      required_features: @gpu.GpuFeatures::from_bits(
        @gpu.FEATURE_TIMESTAMP_QUERY,
      ),
      required_limits: @gpu.GpuLimits::default(),
    },
    on_done=fn(d) { device_ref.val = d },
  )
  let device = device_ref.val.unwrap()
  assert_true(device.features().has(@gpu.FEATURE_TIMESTAMP_QUERY))
  assert_true(device.limits().max_bind_groups == 4L)
  let queue = device.queue()
  let queue_again = device.queue()
  assert_eq(queue.id, queue_again.id)
  // resources
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      256L,
      @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
      mapped_at_creation=true,
    ),
  )
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(1, 1),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
      view_formats=[@gpu.TextureFormat::Rgba8Unorm],
    ),
  )
  let view_default = texture.create_view()
  let view_desc = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(2, 2),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
    ),
  )
  let view_full = view_desc.create_view(descriptor=@gpu.TextureViewDescriptor::{
    label: "view",
    format: Some(@gpu.TextureFormat::Rgba8Unorm),
    dimension: Some(@gpu.TextureViewDimension::D2D),
    aspect: @gpu.TextureAspect::All,
    base_mip_level: 0,
    mip_level_count: Some(1),
    base_array_layer: 0,
    array_layer_count: Some(1),
  })
  let sampler = device.create_sampler(descriptor=@gpu.SamplerDescriptor::{
    label: "s",
    address_mode_u: @gpu.AddressMode::Repeat,
    address_mode_v: @gpu.AddressMode::ClampToEdge,
    address_mode_w: @gpu.AddressMode::MirrorRepeat,
    mag_filter: @gpu.FilterMode::Linear,
    min_filter: @gpu.FilterMode::Linear,
    mipmap_filter: @gpu.MipmapFilterMode::Linear,
    lod_min_clamp: 0.0,
    lod_max_clamp: 16.0,
    max_anisotropy: 4,
  })
  let _ = device.create_sampler()
  let shader = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new("@vertex fn vs() {}", label="sh"),
  )
  let reported : Ref[Array[@gpu.CompilationMessage]] = { val: [], }
  shader.get_compilation_info(on_done=fn(msgs) { reported.val = msgs })
  assert_eq(reported.val.length(), 1)
  assert_eq(reported.val[0].kind, @gpu.CompilationMessageKind::Warning)
  assert_eq(reported.val[0].line_num, 1)
  // bad message kind falls back to Error
  fake_set_mode("__mbMessageMode", "bad")
  let reported_bad : Ref[Array[@gpu.CompilationMessage]] = { val: [], }
  shader.get_compilation_info(on_done=fn(msgs) { reported_bad.val = msgs })
  assert_eq(reported_bad.val[0].kind, @gpu.CompilationMessageKind::Error)
  fake_set_mode("__mbMessageMode", "ok")
  // Each bind group layout entry has exactly one resource kind.
  let bgl = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new([
      @gpu.BindGroupLayoutEntry::{
        binding: 0,
        visibility: @gpu.SHADER_STAGE_VERTEX,
        buffer: Some(@gpu.BufferBindingLayout::default()),
        sampler: None,
        texture: None,
        storage_texture: None,
      },
      @gpu.BindGroupLayoutEntry::{
        binding: 1,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        buffer: None,
        sampler: Some(@gpu.SamplerBindingLayout::default()),
        texture: None,
        storage_texture: None,
      },
      @gpu.BindGroupLayoutEntry::{
        binding: 2,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        buffer: None,
        sampler: None,
        texture: Some(@gpu.TextureBindingLayout::default()),
        storage_texture: None,
      },
      @gpu.BindGroupLayoutEntry::{
        binding: 3,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        buffer: None,
        sampler: None,
        texture: None,
        storage_texture: Some(@gpu.StorageTextureBindingLayout::{
          access: @gpu.StorageTextureAccess::WriteOnly,
          format: @gpu.TextureFormat::Rgba8Unorm,
          view_dimension: @gpu.TextureViewDimension::D2D,
        }),
      },
    ]),
  )
  let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "bg",
    layout: bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        buffer: Some(@gpu.BufferBinding::new(buffer)),
        sampler: None,
        texture_view: None,
      },
      @gpu.BindGroupEntry::{
        binding: 1,
        buffer: None,
        sampler: Some(sampler),
        texture_view: None,
      },
      @gpu.BindGroupEntry::{
        binding: 2,
        buffer: None,
        sampler: None,
        texture_view: Some(view_default),
      },
    ],
  })
  let pl = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new([bgl]),
  )
  let bg_explicit_size = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "bg-explicit-size",
    layout: bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        buffer: Some(@gpu.BufferBinding::new(buffer, size=16L)),
        sampler: None,
        texture_view: None,
      },
    ],
  })
  let render_pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "rp",
    layout: Some(pl),
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: "vs",
      buffers: [
        @gpu.VertexBufferLayout::{
          array_stride: 32L,
          step_mode: @gpu.VertexStepMode::Vertex,
          attributes: [
            @gpu.VertexAttribute::{
              format: @gpu.VertexFormat::Float32X3,
              offset: 0L,
              shader_location: 0,
            },
          ],
        },
      ],
    },
    primitive: @gpu.PrimitiveState::{
      topology: @gpu.PrimitiveTopology::TriangleList,
      strip_index_format: Some(@gpu.IndexFormat::Uint16),
      front_face: @gpu.FrontFace::Ccw,
      cull_mode: @gpu.CullMode::Back,
      unclipped_depth: false,
    },
    depth_stencil: Some(
      @gpu.DepthStencilState::new(@gpu.TextureFormat::Depth24Plus),
    ),
    multisample: @gpu.MultisampleState::default(),
    fragment: Some(@gpu.FragmentState::{
      shader_module: shader,
      entry_point: "fs",
      targets: [
        Some(
          @gpu.ColorTargetState::new(
            @gpu.TextureFormat::Bgra8Unorm,
            blend=@gpu.BlendState::default(),
          ),
        ),
        None,
      ],
    }),
  })
  let minimal_pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "rp2",
    layout: None,
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: "vs",
      buffers: [],
    },
    primitive: @gpu.PrimitiveState::default(),
    depth_stencil: None,
    multisample: @gpu.MultisampleState::default(),
    fragment: None,
  })
  let compute_pipeline = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
    label: "cp",
    layout: Some(pl),
    shader_module: shader,
    entry_point: "cs",
  })
  let query_set = device.create_query_set(@gpu.QuerySetDescriptor::{
    label: "q",
    type_: @gpu.QueryType::Timestamp,
    count: 2,
  })
  // encoding
  let encoder = device.create_command_encoder(descriptor=@gpu.CommandEncoderDescriptor::{
    label: "enc",
  })
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "pass",
    color_attachments: [
      @gpu.RenderPassColorAttachment::{
        view: view_default,
        resolve_target: Some(view_full),
        clear_value: @gpu.Color::new(0.2, 0.4, 0.6),
        load_op: @gpu.LoadOp::Clear,
        store_op: @gpu.StoreOp::Store,
      },
    ],
    depth_stencil_attachment: Some(@gpu.RenderPassDepthStencilAttachment::{
      view: view_default,
      depth_clear_value: 1.0,
      depth_load_op: @gpu.LoadOp::Clear,
      depth_store_op: @gpu.StoreOp::Store,
      depth_read_only: false,
      stencil_clear_value: 0,
      stencil_load_op: @gpu.LoadOp::Load,
      stencil_store_op: @gpu.StoreOp::Discard,
      stencil_read_only: true,
    }),
  })
  pass.set_pipeline(render_pipeline)
  pass.set_bind_group(0, Some(bg))
  pass.set_bind_group(1, None)
  pass.set_bind_group(2, Some(bg), dynamic_offsets=[0, 16])
  pass.set_vertex_buffer(0, buffer)
  pass.set_vertex_buffer(1, buffer, offset=8L, size=64L)
  pass.set_index_buffer(buffer, @gpu.IndexFormat::Uint16)
  pass.set_index_buffer(buffer, @gpu.IndexFormat::Uint32, offset=4L, size=16L)
  pass.draw(3)
  pass.draw(6, instance_count=2)
  pass.draw_indexed(6)
  pass.draw_indexed(
    9,
    instance_count=1,
    first_index=0,
    base_vertex=0,
    first_instance=0,
  )
  pass.set_viewport(0.0, 0.0, 1.0, 1.0, 0.0, 1.0)
  pass.set_scissor_rect(0, 0, 1, 1)
  pass.end()
  // A finished pass is removed from the JS resource table; later accidental
  // use is a defined no-op rather than retaining and invoking the JS pass.
  pass.set_pipeline(render_pipeline)
  let cpass = encoder.begin_compute_pass(
    descriptor=@gpu.ComputePassDescriptor::default(),
  )
  cpass.set_pipeline(compute_pipeline)
  cpass.set_bind_group(0, Some(bg))
  cpass.set_bind_group(1, None)
  cpass.dispatch_workgroups(4)
  cpass.dispatch_workgroups(4, y=2, z=1)
  cpass.end()
  cpass.set_pipeline(compute_pipeline)
  let cpass_default = encoder.begin_compute_pass()
  cpass_default.end()
  encoder.copy_buffer_to_buffer(buffer, 0L, buffer, 256L, 16L)
  let copy_buffer = @gpu.TexelCopyBufferInfo::{
    buffer,
    offset: 0L,
    bytes_per_row: Some(256),
    rows_per_image: Some(1),
  }
  let copy_buffer_no_layout = @gpu.TexelCopyBufferInfo::{
    buffer,
    offset: 0L,
    bytes_per_row: None,
    rows_per_image: None,
  }
  let copy_texture = @gpu.TexelCopyTextureInfo::{
    texture,
    mip_level: 0,
    origin: @gpu.Origin3D::new(),
    aspect: @gpu.TextureAspect::All,
  }
  encoder.copy_buffer_to_texture(
    copy_buffer,
    copy_texture,
    @gpu.Extent3D::new(1, 1),
  )
  encoder.copy_texture_to_buffer(
    copy_texture,
    copy_buffer_no_layout,
    @gpu.Extent3D::new(1, 1),
  )
  encoder.copy_texture_to_texture(
    copy_texture,
    copy_texture,
    @gpu.Extent3D::new(1, 1),
  )
  encoder.clear_buffer(buffer)
  encoder.clear_buffer(buffer, offset=0L, size=16L)
  let command_buffer = encoder.finish()
  encoder.clear_buffer(buffer)
  queue.submit([command_buffer])
  queue.write_buffer(buffer, 0L, b"\x01\x02")
  queue.write_buffer(buffer, 16L, b"\x03", data_offset=0L, size=1L)
  queue.write_texture(
    copy_texture,
    b"\x01",
    @gpu.TexelCopyBufferLayout::{
      offset: 0L,
      bytes_per_row: Some(256),
      rows_per_image: Some(1),
    },
    @gpu.Extent3D::new(1, 1),
  )
  queue.write_texture(
    copy_texture,
    b"\x02",
    @gpu.TexelCopyBufferLayout::{
      offset: 0L,
      bytes_per_row: None,
      rows_per_image: None,
    },
    @gpu.Extent3D::new(1, 1),
  )
  let done : Ref[Bool] = { val: false, }
  queue.on_submitted_work_done(on_done=fn() { done.val = true })
  assert_true(done.val)
  fake_set_mode("__mbWorkDoneMode", "reject")
  let work_error : Ref[@gpu.GpuError?] = { val: None, }
  queue.on_submitted_work_done(on_done=fn() { done.val = false }, on_error=fn(
    e,
  ) {
    work_error.val = Some(e)
  })
  assert_eq(work_error.val.unwrap().message, "work failed")
  fake_set_mode("__mbWorkDoneMode", "resolve")
  // readback
  let mapped : Ref[Bool] = { val: false, }
  buffer.map_async_read(on_done=fn() { mapped.val = true })
  assert_true(mapped.val)
  buffer.map_async(@gpu.MAP_MODE_READ, on_done=fn() {  }, offset=0L, size=256L)
  let bytes_all = buffer.get_mapped_range()
  assert_eq(bytes_all[0].to_int(), 51)
  let bytes_partial = buffer.get_mapped_range(offset=0L, size=4L)
  assert_eq(bytes_partial[3].to_int(), 255)
  let _ = buffer.get_mapped_range(size=4L)
  buffer.unmap()
  // release/destroy
  buffer.destroy()
  assert_eq(buffer.get_mapped_range().length(), 0)
  texture.destroy()
  view_full.release()
  sampler.release()
  shader.release()
  bgl.release()
  bg.release()
  bg_explicit_size.release()
  pl.release()
  render_pipeline.release()
  compute_pipeline.release()
  minimal_pipeline.release()
  command_buffer.release()
  query_set.destroy()
  device.destroy()
  // use-after-release produces a defined error, not a JS throw
  let released_error : Ref[@gpu.GpuError?] = { val: None, }
  let released_ok : Ref[Bool] = { val: false, }
  shader.get_compilation_info(on_done=fn(_) { released_ok.val = true }, on_error=fn(
    e,
  ) {
    released_error.val = Some(e)
  })
  assert_false(released_ok.val)
  assert_true(released_error.val is Some(_))
  assert_eq(released_error.val.unwrap().kind, @gpu.GpuErrorKind::Unknown)
  let log = fake_calls()
  assert_true(log.contains("requestAdapter:false"))
  assert_true(log.contains("requestDevice:dev:1"))
  assert_true(log.contains("createBuffer:256:9:true"))
  assert_true(log.contains("createTexture:1x1:rgba8unorm:17"))
  assert_true(log.contains("createShaderModule:"))
  assert_true(
    log.contains(
      "createBindGroupLayout:4:buffer,sampler,texture,storageTexture",
    ),
  )
  assert_true(log.contains("createBindGroup:3:buffer:size-u,sampler,view"))
  assert_true(log.contains("createBindGroup:1:buffer:size-16"))
  assert_true(log.contains("createPipelineLayout:1"))
  assert_true(log.contains("createRenderPipeline:depth:2"))
  assert_true(log.contains("createComputePipeline:cs:top-u"))
  assert_true(log.contains("beginRenderPass:1:depth:clear"))
  assert_true(log.contains("pass.setBindGroup:0:g:u"))
  assert_true(log.contains("pass.setBindGroup:1:null:u"))
  assert_true(log.contains("pass.setBindGroup:2:g:2"))
  assert_true(log.contains("draw:3:u"))
  assert_true(log.contains("drawIndexed:6"))
  assert_true(log.contains("setViewport"))
  assert_true(log.contains("setScissorRect"))
  assert_true(log.contains("beginComputePass:"))
  assert_true(log.contains("compute.setBindGroup:1:null:u"))
  assert_true(log.contains("dispatch:4:u"))
  assert_true(log.contains("copyBufferToBuffer"))
  assert_true(log.contains("copyBufferToTexture"))
  assert_true(log.contains("copyTextureToBuffer"))
  assert_true(log.contains("copyTextureToTexture"))
  assert_true(log.contains("clearBuffer:u:u"))
  assert_true(log.contains("clearBuffer:0:16"))
  assert_true(log.contains("submit:1"))
  assert_true(log.contains("writeBuffer:16:1:0:1"))
  assert_true(log.contains("writeTexture:1x1:1"))
  assert_true(log.contains("onSubmittedWorkDone"))
  assert_true(log.contains("mapAsync:1:u:u"))
  assert_true(log.contains("getMappedRange:u:u"))
  assert_true(log.contains("getMappedRange:0:4"))
  assert_true(log.contains("unmap"))
  assert_true(log.contains("buffer.destroy"))
  assert_true(log.contains("texture.destroy"))
  assert_true(log.contains("queryset.destroy"))
  assert_true(log.contains("device.destroy"))
  assert_eq(fake_count("pass.setPipeline"), 1)
  assert_eq(fake_count("compute.setPipeline"), 1)
  assert_eq(fake_count("clearBuffer"), 2)
  assert_eq(fake_count("getMappedRange"), 3)
  fake_clear_navigator()
}

///|
test "error and null paths" {
  fake_install()
  // null adapter
  fake_set_mode("__mbAdapterMode", "null")
  let gpu = @js.navigator_gpu().unwrap()
  let saw_none : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(a) { saw_none.val = a is None })
  assert_true(saw_none.val)
  // rejected adapter: on_error is called with the mapped error
  fake_set_mode("__mbAdapterMode", "reject")
  let adapter_error : Ref[@gpu.GpuError?] = { val: None, }
  let resolved : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(_) { resolved.val = true }, on_error=fn(e) {
    adapter_error.val = Some(e)
  })
  assert_false(resolved.val)
  assert_eq(adapter_error.val.unwrap().message, "adapter failed")
  // null device (no descriptor)
  fake_set_mode("__mbAdapterMode", "adapter")
  fake_set_mode("__mbDeviceMode", "null")
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let adapter = adapter_ref.val.unwrap()
  let device_none : Ref[Bool] = { val: false, }
  adapter.request_device(on_done=fn(d) { device_none.val = d is None })
  assert_true(device_none.val)
  // rejected device
  fake_set_mode("__mbDeviceMode", "reject")
  let device_error : Ref[@gpu.GpuError?] = { val: None, }
  let device_ok : Ref[Bool] = { val: false, }
  adapter.request_device(on_done=fn(_) { device_ok.val = true }, on_error=fn(
    e,
  ) {
    device_error.val = Some(e)
  })
  assert_false(device_ok.val)
  assert_eq(device_error.val.unwrap().message, "device failed")
  // rejected mapAsync
  fake_set_mode("__mbDeviceMode", "device")
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter.request_device(on_done=fn(d) { device_ref.val = d })
  let device = device_ref.val.unwrap()
  let buf = device.create_buffer(
    @gpu.BufferDescriptor::new(256L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  fake_set_mode("__mbMapMode", "reject")
  let mapped : Ref[Bool] = { val: false, }
  let map_error : Ref[@gpu.GpuError?] = { val: None, }
  buf.map_async_read(on_done=fn() { mapped.val = true }, on_error=fn(e) {
    map_error.val = Some(e)
  })
  assert_false(mapped.val)
  assert_eq(map_error.val.unwrap().message, "map failed")
  fake_set_mode("__mbMapMode", "resolve")
  buf.map_async_read(on_done=fn() { mapped.val = true })
  assert_true(mapped.val)
  // shader compilation rejection
  let shader = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new("x"),
  )
  fake_set_mode("__mbMessageMode", "reject")
  let compile_error : Ref[@gpu.GpuError?] = { val: None, }
  let compile_ok : Ref[Bool] = { val: false, }
  shader.get_compilation_info(on_done=fn(_) { compile_ok.val = true }, on_error=fn(
    e,
  ) {
    compile_error.val = Some(e)
  })
  assert_false(compile_ok.val)
  assert_eq(compile_error.val.unwrap().message, "compile failed")
  fake_clear_navigator()
}

///|
test "generated webgpu schema and feature tables" {
  let interfaces = @js.webgpu_interfaces()
  assert_true(interfaces.length() > 100)
  let found_device : Ref[Bool] = { val: false, }
  let found_create_buffer : Ref[Bool] = { val: false, }
  for it in interfaces {
    if it.name == "GPUDevice" {
      found_device.val = true
      for m in it.methods {
        if m == "createBuffer" {
          found_create_buffer.val = true
        }
      }
    }
  }
  assert_true(found_device.val)
  assert_true(found_create_buffer.val)
  let names = @gpu.all_feature_names()
  assert_true(names.length() > 20)
  let mut bits = 0L
  for i in 0..<names.length() {
    let one = 1L << i
    bits = bits | one
    assert_eq(@gpu.feature_bits_of_name(names[i]), one)
  }
  assert_eq(@gpu.feature_bits_of_name("nope"), 0L)
  assert_eq(@gpu.feature_names_of_bits(bits).length(), names.length())
  assert_eq(@gpu.feature_names_of_bits(0L).length(), 0)
}
