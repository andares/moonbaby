// Tests for the recording mock backend and (through it) the pure gpu contract
// API. The mock runs the whole clear/readback and pipeline call surface with
// no browser/GPU.

///|
test "mock snapshot and S0 clear/readback call sequence" {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  assert_eq(gpu.backend_name(), "mock")
  let _ = gpu.preferred_canvas_format()
  assert_eq(mock.log(), "preferred_canvas_format|")
  let fresh = @mock.MockBackend::new()
  let gpu2 = fresh.gpu()
  assert_eq(gpu2.preferred_canvas_format().to_string(), "bgra8unorm")
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let adapter = adapter_ref.val.unwrap()
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter.request_device(on_done=fn(d) { device_ref.val = d })
  let device = device_ref.val.unwrap()
  let surface = mock.surface()
  surface.configure(
    @gpu.SurfaceConfiguration::new(device, gpu.preferred_canvas_format()),
  )
  let canvas_view = surface.get_current_texture().create_view()
  let encoder = device.create_command_encoder()
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "clear",
    color_attachments: [
      Some(@gpu.RenderPassColorAttachment::{
        view: canvas_view,
        resolve_target: None,
        clear_value: @gpu.Color::new(0.2, 0.4, 0.6),
        load_op: @gpu.LoadOp::Clear,
        store_op: @gpu.StoreOp::Store,
        depth_slice: None,
      }),
    ],
    depth_stencil_attachment: None,
    occlusion_query_set: None,
    timestamp_writes: None,
    max_draw_count: None,
  })
  pass.end()
  device.queue().submit([encoder.finish()])
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(1, 1),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
    ),
  )
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      256L,
      @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
    ),
  )
  let encoder2 = device.create_command_encoder()
  let pass2 = encoder2.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "clear-tex",
    color_attachments: [
      Some(@gpu.RenderPassColorAttachment::{
        view: texture.create_view(),
        resolve_target: None,
        clear_value: @gpu.Color::new(0.2, 0.4, 0.6),
        load_op: @gpu.LoadOp::Clear,
        store_op: @gpu.StoreOp::Store,
        depth_slice: None,
      }),
    ],
    depth_stencil_attachment: None,
    occlusion_query_set: None,
    timestamp_writes: None,
    max_draw_count: None,
  })
  pass2.end()
  let copy_info_buf = @gpu.TexelCopyBufferInfo::{
    buffer,
    offset: 0L,
    bytes_per_row: Some(256),
    rows_per_image: Some(1),
  }
  let copy_info_tex = @gpu.TexelCopyTextureInfo::{
    texture,
    mip_level: 0,
    origin: @gpu.Origin3D::new(),
    aspect: @gpu.TextureAspect::All,
  }
  encoder2.copy_texture_to_buffer(
    copy_info_tex,
    copy_info_buf,
    @gpu.Extent3D::new(1, 1),
  )
  device.queue().submit([encoder2.finish()])
  let pixels : Ref[Bytes] = { val: b"", }
  buffer.map_async_read(on_done=fn() { pixels.val = buffer.get_mapped_range() })
  assert_eq(pixels.val[0].to_int(), 51)
  assert_eq(pixels.val[1].to_int(), 102)
  assert_eq(pixels.val[2].to_int(), 153)
  assert_eq(pixels.val[3].to_int(), 255)
  buffer.unmap()
  let log = mock.log()
  assert_true(log.contains("request_adapter(power=none,fallback=false)|"))
  assert_true(
    log.contains("adapter_request_device(label=,features=-,limits=-)|"),
  )
  assert_true(
    log.contains(
      "surface_configure(format=bgra8unorm,usage=16,alpha=premultiplied)|",
    ),
  )
  assert_true(log.contains("surface_get_current_texture|"))
  assert_true(log.contains("texture_create_view(default)|"))
  assert_true(
    log.contains("begin_render_pass(label=clear,colors=1,load=clear)|"),
  )
  assert_true(log.contains("render_pass_end|"))
  assert_true(log.contains("command_encoder_finish|"))
  assert_true(log.contains("queue_submit(count=1)|"))
  assert_true(log.contains("create_texture(1x1,rgba8unorm,usage=17)|"))
  assert_true(log.contains("create_buffer(size=256,usage=9,mapped=false)|"))
  assert_true(log.contains("copy_texture_to_buffer(1x1,aspect=all)|"))
  assert_true(log.contains("buffer_map_async(mode=1,offset=none,size=none)|"))
  assert_true(log.contains("buffer_get_mapped_range(offset=none,size=none)|"))
  assert_true(log.contains("buffer_unmap|"))
}

///|
test "mock accepts a depth-only render pass" {
  let mock = @mock.MockBackend::new()
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  mock
  .gpu()
  .request_adapter(on_done=fn(adapter) {
    adapter
    .unwrap()
    .request_device(on_done=fn(device) { device_ref.val = device })
  })
  let device = device_ref.val.unwrap()
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(4, 4),
      @gpu.TextureFormat::Depth24Plus,
      @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
    ),
  )
  let encoder = device.create_command_encoder()
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "depth-only",
    color_attachments: [],
    depth_stencil_attachment: Some(@gpu.RenderPassDepthStencilAttachment::{
      view: texture.create_view(),
      depth_clear_value: Some(1.0),
      depth_load_op: Some(@gpu.LoadOp::Clear),
      depth_store_op: Some(@gpu.StoreOp::Store),
      depth_read_only: false,
      stencil_clear_value: Some(0),
      stencil_load_op: Some(@gpu.LoadOp::Clear),
      stencil_store_op: Some(@gpu.StoreOp::Discard),
      stencil_read_only: true,
    }),
    occlusion_query_set: None,
    timestamp_writes: None,
    max_draw_count: None,
  })
  pass.end()
  let _ = encoder.finish()
  assert_true(
    mock
    .log()
    .contains("begin_render_pass(label=depth-only,colors=0,load=none)|"),
  )
}

///|
test "contract operations through mock cover the full API" {
  let mock = @mock.MockBackend::new()
  mock.set_features(@gpu.GpuFeatures::from_bits(@gpu.FEATURE_TIMESTAMP_QUERY))
  let copied_limits = @gpu.GpuLimits::default()
  mock.set_limits(copied_limits)
  mock.set_mapped_bytes(b"\x01\x02\x03\x04")
  mock.set_compilation_messages([
    @gpu.CompilationMessage::{
      message: "warn",
      kind: @gpu.CompilationMessageKind::Warning,
      line_num: 1,
      line_pos: 2,
      offset: 3,
      length: 4,
    },
  ])
  let gpu = mock.gpu()
  // adapter: options Some/None, outcomes Missing/Error/Ok
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(
    options=@gpu.RequestAdapterOptions::{
      power_preference: Some(@gpu.PowerPreference::HighPerformance),
      force_fallback_adapter: true,
      feature_level: Some("core"),
      xr_compatible: false,
    },
    on_done=fn(a) { adapter_ref.val = a },
  )
  let adapter = adapter_ref.val.unwrap()
  assert_true(adapter.features().has(@gpu.FEATURE_TIMESTAMP_QUERY))
  assert_eq(adapter.limits().max_bind_groups, 4L)
  let err : Ref[@gpu.GpuError?] = { val: None, }
  mock.set_request_adapter(@mock.MockOutcome::Missing)
  let missing_adapter : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(a) { missing_adapter.val = a is None })
  assert_true(missing_adapter.val)
  // an error with no on_error callback is silently ignored (no-op callback)
  mock.set_request_adapter(@mock.MockOutcome::Error("ignored"))
  gpu.request_adapter(on_done=fn(_) {  })
  mock.set_request_adapter(@mock.MockOutcome::Error("adapter boom"))
  let rejected : Ref[Bool] = { val: false, }
  gpu.request_adapter(on_done=fn(_) { rejected.val = true }, on_error=fn(e) {
    err.val = Some(e)
  })
  assert_false(rejected.val)
  assert_eq(err.val.unwrap().message, "adapter boom")
  mock.set_request_adapter(@mock.MockOutcome::Ok)
  // device: descriptor Some/None, outcomes Missing/Error/Ok
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter.request_device(
    descriptor=@gpu.RequestDeviceDescriptor::{
      label: "dev",
      required_features: @gpu.GpuFeatures::from_bits(
        @gpu.FEATURE_TIMESTAMP_QUERY,
      ),
      required_limits: Some(@gpu.GpuLimits::default()),
      default_queue_label: Some("q"),
    },
    on_done=fn(d) { device_ref.val = d },
  )
  let device = device_ref.val.unwrap()
  assert_true(device.features().has(@gpu.FEATURE_TIMESTAMP_QUERY))
  assert_eq(device.limits().max_bind_groups, 4L)
  mock.set_request_device(@mock.MockOutcome::Missing)
  let missing_device : Ref[Bool] = { val: false, }
  adapter.request_device(on_done=fn(d) { missing_device.val = d is None })
  assert_true(missing_device.val)
  mock.set_request_device(@mock.MockOutcome::Error("device boom"))
  let dev_err : Ref[@gpu.GpuError?] = { val: None, }
  adapter.request_device(on_done=fn(_) { rejected.val = true }, on_error=fn(e) {
    dev_err.val = Some(e)
  })
  assert_eq(dev_err.val.unwrap().message, "device boom")
  mock.set_request_device(@mock.MockOutcome::Ok)
  adapter.release()
  // resources
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      128L,
      @gpu.BUFFER_USAGE_MAP_READ,
      label="b",
      mapped_at_creation=true,
    ),
  )
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(4, 4),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_COPY_SRC,
      label="t",
    ),
  )
  let sampler = device.create_sampler(descriptor=@gpu.SamplerDescriptor::{
    label: "s",
    address_mode_u: @gpu.AddressMode::Repeat,
    address_mode_v: @gpu.AddressMode::ClampToEdge,
    address_mode_w: @gpu.AddressMode::MirrorRepeat,
    mag_filter: @gpu.FilterMode::Linear,
    min_filter: @gpu.FilterMode::Linear,
    mipmap_filter: @gpu.MipmapFilterMode::Nearest,
    lod_min_clamp: 0.0,
    lod_max_clamp: 8.0,
    max_anisotropy: 2,
    compare: Some(@gpu.CompareFunction::Less),
  })
  let _default_sampler = device.create_sampler()
  let shader = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new("fn main() {}", label="sh"),
  )
  let bgl = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new([
      @gpu.BindGroupLayoutEntry::{
        binding: 0,
        visibility: @gpu.SHADER_STAGE_VERTEX,
        resource: @gpu.BindGroupLayoutEntryResource::Buffer(
          @gpu.BufferBindingLayout::default(),
        ),
      },
    ]),
  )
  let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "bg",
    layout: bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::Buffer(@gpu.BufferBinding::new(buffer)),
      },
      @gpu.BindGroupEntry::{
        binding: 1,
        resource: @gpu.BindingResource::Sampler(sampler),
      },
      @gpu.BindGroupEntry::{
        binding: 2,
        resource: @gpu.BindingResource::TextureView(texture.create_view()),
      },
    ],
  })
  let pl = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new([Some(bgl)], label="pl"),
  )
  let rp = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "rp",
    layout: Some(pl),
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: Some("vs"),
      buffers: [],
      constants: [],
    },
    primitive: @gpu.PrimitiveState::default(),
    depth_stencil: Some(
      @gpu.DepthStencilState::new(@gpu.TextureFormat::Depth24Plus),
    ),
    multisample: @gpu.MultisampleState::default(),
    fragment: Some(@gpu.FragmentState::{
      shader_module: shader,
      entry_point: Some("fs"),
      targets: [],
      constants: [],
    }),
  })
  let rp2 = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "rp2",
    layout: None,
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: Some("vs"),
      buffers: [],
      constants: [],
    },
    primitive: @gpu.PrimitiveState::default(),
    depth_stencil: None,
    multisample: @gpu.MultisampleState::default(),
    fragment: None,
  })
  let cp = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
    label: "cp",
    layout: Some(pl),
    shader_module: shader,
    entry_point: Some("cs"),
    constants: [],
  })
  let cp2 = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
    label: "cp2",
    layout: None,
    shader_module: shader,
    entry_point: Some("cs"),
    constants: [],
  })
  let qs = device.create_query_set(@gpu.QuerySetDescriptor::{
    label: "q",
    type_: @gpu.QueryType::Timestamp,
    count: 2,
  })
  // buffers
  let mapped : Ref[Bool] = { val: false, }
  buffer.map_async_read(on_done=fn() { mapped.val = true })
  assert_true(mapped.val)
  buffer.map_async(@gpu.MAP_MODE_READ, on_done=fn() {  }, offset=0L, size=16L)
  mock.set_map_async(@mock.MockOutcome::Error("map boom"))
  let map_err : Ref[@gpu.GpuError?] = { val: None, }
  buffer.map_async_read(on_done=fn() {  }, on_error=fn(e) {
    map_err.val = Some(e)
  })
  assert_eq(map_err.val.unwrap().message, "map boom")
  mock.set_map_async(@mock.MockOutcome::Ok)
  let bytes = buffer.get_mapped_range(offset=0L, size=4L)
  assert_eq(bytes.length(), 4)
  let _all = buffer.get_mapped_range()
  buffer.unmap()
  buffer.destroy()
  // texture views & shader info
  let _view_default = texture.create_view()
  let _view_full = texture.create_view(
    descriptor=@gpu.TextureViewDescriptor::default(),
  )
  texture.destroy()
  let messages_ref : Ref[Array[@gpu.CompilationMessage]] = { val: [], }
  shader.get_compilation_info(on_done=fn(m) { messages_ref.val = m })
  assert_eq(messages_ref.val.length(), 1)
  assert_eq(messages_ref.val[0].kind, @gpu.CompilationMessageKind::Warning)
  mock.set_compilation_info(@mock.MockOutcome::Error("compile boom"))
  let compile_err : Ref[@gpu.GpuError?] = { val: None, }
  shader.get_compilation_info(on_done=fn(_) {  }, on_error=fn(e) {
    compile_err.val = Some(e)
  })
  assert_eq(compile_err.val.unwrap().message, "compile boom")
  mock.set_compilation_info(@mock.MockOutcome::Ok)
  // releases of every non-destroyable handle kind
  sampler.release()
  shader.release()
  bgl.release()
  bg.release()
  pl.release()
  rp.release()
  rp2.release()
  cp.release()
  cp2.release()
  qs.destroy()
  // command encoding: both descriptor forms and full pass commands
  let encoder = device.create_command_encoder(descriptor=@gpu.CommandEncoderDescriptor::{
    label: "enc",
  })
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "p",
    color_attachments: [
      Some(@gpu.RenderPassColorAttachment::{
        view: _view_default,
        resolve_target: Some(_view_full),
        clear_value: @gpu.Color::new(0.0, 0.0, 0.0),
        load_op: @gpu.LoadOp::Load,
        store_op: @gpu.StoreOp::Store,
        depth_slice: None,
      }),
    ],
    depth_stencil_attachment: Some(@gpu.RenderPassDepthStencilAttachment::{
      view: _view_full,
      depth_clear_value: Some(1.0),
      depth_load_op: Some(@gpu.LoadOp::Clear),
      depth_store_op: Some(@gpu.StoreOp::Discard),
      depth_read_only: true,
      stencil_clear_value: Some(0),
      stencil_load_op: Some(@gpu.LoadOp::Clear),
      stencil_store_op: Some(@gpu.StoreOp::Discard),
      stencil_read_only: true,
    }),
    occlusion_query_set: None,
    timestamp_writes: None,
    max_draw_count: None,
  })
  pass.set_pipeline(rp)
  pass.set_bind_group(0, Some(bg))
  pass.set_bind_group(1, None)
  pass.set_bind_group(2, Some(bg), dynamic_offsets=[0, 16])
  pass.set_vertex_buffer(0, Some(buffer))
  pass.set_vertex_buffer(2, None)
  pass.set_vertex_buffer(1, Some(buffer), offset=8L, size=64L)
  pass.set_index_buffer(buffer, @gpu.IndexFormat::Uint16)
  pass.set_index_buffer(buffer, @gpu.IndexFormat::Uint32, offset=4L, size=12L)
  pass.draw(3)
  pass.draw(9, instance_count=2, first_vertex=1, first_instance=0)
  pass.draw_indexed(6)
  pass.draw_indexed(
    6,
    instance_count=1,
    first_index=2,
    base_vertex=1,
    first_instance=0,
  )
  pass.set_viewport(0.0, 0.0, 8.0, 8.0, 0.0, 1.0)
  pass.set_scissor_rect(0, 0, 8, 8)
  pass.end()
  let cpass = encoder.begin_compute_pass(descriptor=@gpu.ComputePassDescriptor::{
    label: "c",
    timestamp_writes: None,
  })
  cpass.set_pipeline(cp)
  cpass.set_bind_group(0, Some(bg))
  cpass.set_bind_group(1, None, dynamic_offsets=[8])
  cpass.dispatch_workgroups(4)
  cpass.dispatch_workgroups(4, y=2, z=2)
  cpass.end()
  let cpass2 = encoder.begin_compute_pass()
  cpass2.end()
  encoder.copy_buffer_to_buffer(buffer, 0L, buffer, 16L)
  encoder.copy_buffer_to_buffer(buffer, 0L, buffer, 16L, size=8L)
  let buf_info = @gpu.TexelCopyBufferInfo::{
    buffer,
    offset: 0L,
    bytes_per_row: Some(256),
    rows_per_image: Some(1),
  }
  let buf_info_bare = @gpu.TexelCopyBufferInfo::{
    buffer,
    offset: 0L,
    bytes_per_row: None,
    rows_per_image: None,
  }
  let tex_info = @gpu.TexelCopyTextureInfo::{
    texture,
    mip_level: 0,
    origin: @gpu.Origin3D::new(),
    aspect: @gpu.TextureAspect::All,
  }
  encoder.copy_buffer_to_texture(buf_info, tex_info, @gpu.Extent3D::new(1, 1))
  encoder.copy_texture_to_buffer(
    tex_info,
    buf_info_bare,
    @gpu.Extent3D::new(1, 1),
  )
  encoder.copy_texture_to_texture(tex_info, tex_info, @gpu.Extent3D::new(1, 1))
  encoder.clear_buffer(buffer)
  encoder.clear_buffer(buffer, offset=0L, size=8L)
  let cb = encoder.finish()
  let queue = device.queue()
  queue.submit([cb])
  queue.write_buffer(buffer, 0L, b"\x01\x02")
  queue.write_buffer(buffer, 8L, b"\x03", data_offset=0L, size=1L)
  queue.write_texture(
    tex_info,
    b"\x01",
    @gpu.TexelCopyBufferLayout::{
      offset: 0L,
      bytes_per_row: Some(256),
      rows_per_image: Some(1),
    },
    @gpu.Extent3D::new(1, 1),
  )
  queue.write_texture(
    tex_info,
    b"\x01",
    @gpu.TexelCopyBufferLayout::{
      offset: 0L,
      bytes_per_row: None,
      rows_per_image: None,
    },
    @gpu.Extent3D::new(1, 1),
  )
  let work_done : Ref[Bool] = { val: false, }
  queue.on_submitted_work_done(on_done=fn() { work_done.val = true })
  assert_true(work_done.val)
  mock.set_on_submitted_work_done(@mock.MockOutcome::Error("work boom"))
  let work_err : Ref[@gpu.GpuError?] = { val: None, }
  queue.on_submitted_work_done(on_done=fn() {  }, on_error=fn(e) {
    work_err.val = Some(e)
  })
  assert_eq(work_err.val.unwrap().message, "work boom")
  mock.set_on_submitted_work_done(@mock.MockOutcome::Ok)
  cb.release()
  // surface operations
  let surface = mock.surface()
  surface.configure(
    @gpu.SurfaceConfiguration::new(device, @gpu.TextureFormat::Bgra8Unorm),
  )
  surface.unconfigure()
  let _ = surface.get_current_texture()
  surface.present()
  let caps = surface.capabilities()
  assert_eq(caps.alpha_modes.length(), 2)
  device.destroy()
  let log = mock.log()
  assert_true(
    log.contains("request_adapter(power=high-performance,fallback=true)|"),
  )
  assert_true(
    log.contains("adapter_request_device(label=dev,features=256,limits=set)|"),
  )
  assert_true(log.contains("create_buffer(size=128,usage=1,mapped=true)|"))
  assert_true(log.contains("create_texture(4x4,rgba8unorm,usage=1)|"))
  assert_true(log.contains("create_sampler(address=repeat,anisotropy=2)|"))
  assert_true(log.contains("create_sampler(default)|"))
  assert_true(log.contains("create_shader_module(label=sh,code_len=12)|"))
  assert_true(log.contains("create_bind_group_layout(entries=1)|"))
  assert_true(log.contains("create_bind_group(label=bg,entries=3)|"))
  assert_true(log.contains("create_pipeline_layout(layouts=1)|"))
  assert_true(
    log.contains(
      "create_render_pipeline(label=rp,layout=explicit,depth=yes,fragment=yes)|",
    ),
  )
  assert_true(
    log.contains(
      "create_render_pipeline(label=rp2,layout=auto,depth=no,fragment=no)|",
    ),
  )
  assert_true(log.contains("create_compute_pipeline(label=cp,entry=cs)|"))
  assert_true(log.contains("create_compute_pipeline(label=cp2,entry=cs)|"))
  assert_true(log.contains("create_query_set(type=timestamp,count=2)|"))
  assert_true(log.contains("create_command_encoder(label=enc)|"))
  assert_true(log.contains("resource_release(kind=adapter,"))
  assert_true(log.contains("resource_release(kind=sampler,"))
  assert_true(log.contains("resource_release(kind=shader_module,"))
  assert_true(log.contains("resource_release(kind=bind_group_layout,"))
  assert_true(log.contains("resource_release(kind=bind_group,"))
  assert_true(log.contains("resource_release(kind=pipeline_layout,"))
  assert_true(log.contains("resource_release(kind=render_pipeline,"))
  assert_true(log.contains("resource_release(kind=compute_pipeline,"))
  assert_true(log.contains("resource_release(kind=command_buffer,"))
  assert_true(log.contains("query_set_destroy|"))
  assert_true(log.contains("begin_render_pass(label=p,colors=1,load=load)|"))
  assert_true(log.contains("render_pass_set_pipeline|"))
  assert_true(
    log.contains(
      "render_pass_set_bind_group(index=0,bound=yes,offsets=none,start=none,length=none)|",
    ),
  )
  assert_true(
    log.contains(
      "render_pass_set_bind_group(index=1,bound=no,offsets=none,start=none,length=none)|",
    ),
  )
  assert_true(
    log.contains(
      "render_pass_set_bind_group(index=2,bound=yes,offsets=2,start=none,length=none)|",
    ),
  )
  assert_true(
    log.contains("render_pass_set_vertex_buffer(slot=1,offset=8,size=64)|"),
  )
  assert_true(
    log.contains("render_pass_set_index_buffer(format=uint32,offset=4)|"),
  )
  assert_true(log.contains("render_pass_draw(vertices=9,instances=2,first=1)|"))
  assert_true(
    log.contains(
      "render_pass_draw_indexed(indices=6,instances=1,first_index=2,base=1,first_instance=0)|",
    ),
  )
  assert_true(log.contains("render_pass_set_viewport(0,0,8,8)|"))
  assert_true(log.contains("render_pass_set_scissor_rect(0,0,8,8)|"))
  assert_true(log.contains("render_pass_end|"))
  assert_true(log.contains("begin_compute_pass(label=c)|"))
  assert_true(log.contains("begin_compute_pass(default)|"))
  assert_true(log.contains("compute_pass_set_pipeline|"))
  assert_true(
    log.contains(
      "compute_pass_set_bind_group(index=1,bound=no,offsets=1,start=none,length=none)|",
    ),
  )
  assert_true(log.contains("compute_pass_dispatch_workgroups(4,2,2)|"))
  assert_true(log.contains("compute_pass_end|"))
  assert_true(log.contains("copy_buffer_to_buffer(src=0,dst=16,size=8)|"))
  assert_true(log.contains("copy_buffer_to_texture(1x1)|"))
  assert_true(log.contains("copy_texture_to_buffer(1x1,aspect=all)|"))
  assert_true(log.contains("copy_texture_to_texture(1x1)|"))
  assert_true(log.contains("clear_buffer(offset=none,size=none)|"))
  assert_true(log.contains("clear_buffer(offset=0,size=8)|"))
  assert_true(log.contains("command_encoder_finish|"))
  assert_true(log.contains("queue_submit(count=1)|"))
  assert_true(
    log.contains("queue_write_buffer(offset=8,data=1,data_offset=0,size=1)|"),
  )
  assert_true(log.contains("queue_write_texture(1x1,data=1,aspect=all)|"))
  assert_true(log.contains("queue_on_submitted_work_done|"))
  assert_true(
    log.contains(
      "surface_configure(format=bgra8unorm,usage=16,alpha=premultiplied)|",
    ),
  )
  assert_true(log.contains("surface_unconfigure|"))
  assert_true(log.contains("surface_get_current_texture|"))
  assert_true(log.contains("surface_present|"))
  assert_true(log.contains("surface_capabilities|"))
  assert_true(log.contains("device_destroy|"))
  assert_true(mock.call_count() > 50)
}

///|
test "contract extensions through mock" {
  let mock = @mock.MockBackend::new()
  mock.set_wgsl_language_features(["uniform_buffer_standard_layout"])
  mock.set_lost_info(@gpu.DeviceLostInfo::{
    reason: @gpu.DeviceLostReason::Unknown,
    message: "custom lost",
  })
  let gpu = mock.gpu()
  assert_eq(gpu.wgsl_language_features().length(), 1)
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let adapter = adapter_ref.val.unwrap()
  assert_eq(adapter.info().vendor, "mock")
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter.request_device(on_done=fn(d) { device_ref.val = d })
  let device = device_ref.val.unwrap()
  assert_eq(device.adapter_info().vendor, "mock")
  // device loss and uncaptured errors
  let lost : Ref[@gpu.DeviceLostInfo?] = { val: None, }
  device.lost(on_done=fn(info) { lost.val = Some(info) })
  assert_eq(lost.val.unwrap().message, "custom lost")
  let uncaptured : Ref[@gpu.GpuError?] = { val: None, }
  device.on_uncaptured_error(fn(e) { uncaptured.val = Some(e) })
  mock.trigger_uncaptured_error(
    @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, "uncaptured boom"),
  )
  assert_eq(uncaptured.val.unwrap().message, "uncaptured boom")
  // error scopes: all injected outcomes
  device.push_error_scope(@gpu.ErrorFilter::Validation)
  let pop_ok : Ref[Bool] = { val: false, }
  device.pop_error_scope(on_done=fn(e) { pop_ok.val = e is None })
  assert_true(pop_ok.val)
  mock.set_pop_error_scope(@mock.MockOutcome::Missing)
  let pop_some : Ref[@gpu.GpuError?] = { val: None, }
  device.pop_error_scope(on_done=fn(e) { pop_some.val = e })
  assert_eq(pop_some.val.unwrap().kind, @gpu.GpuErrorKind::Validation)
  mock.set_pop_error_scope(@mock.MockOutcome::Error("pop fail"))
  let pop_err : Ref[@gpu.GpuError?] = { val: None, }
  device.pop_error_scope(on_done=fn(_) {  }, on_error=fn(e) {
    pop_err.val = Some(e)
  })
  assert_eq(pop_err.val.unwrap().message, "pop fail")
  mock.set_pop_error_scope(@mock.MockOutcome::Ok)
  // resources
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(64L, @gpu.BUFFER_USAGE_MAP_READ),
  )
  assert_eq(buffer.map_state(), @gpu.BufferMapState::Unmapped)
  assert_eq(buffer.size(), 64L)
  assert_eq(buffer.usage(), @gpu.BUFFER_USAGE_MAP_READ)
  buffer.map_async_read(on_done=fn() {  })
  assert_eq(buffer.map_state(), @gpu.BufferMapState::Mapped)
  buffer.unmap()
  assert_eq(buffer.map_state(), @gpu.BufferMapState::Unmapped)
  let pre_mapped = device.create_buffer(
    @gpu.BufferDescriptor::new(
      32L,
      @gpu.BUFFER_USAGE_MAP_WRITE,
      mapped_at_creation=true,
    ),
  )
  assert_eq(pre_mapped.map_state(), @gpu.BufferMapState::Mapped)
  pre_mapped.destroy()
  assert_eq(pre_mapped.map_state(), @gpu.BufferMapState::Unmapped)
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(2, 3, depth_or_array_layers=4),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_COPY_SRC | @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
      mip_level_count=5,
      dimension=@gpu.TextureDimension::D3D,
      texture_binding_view_dimension=@gpu.TextureViewDimension::D3D,
    ),
  )
  assert_eq(texture.width(), 2)
  assert_eq(texture.height(), 3)
  assert_eq(texture.depth_or_array_layers(), 4)
  assert_eq(texture.mip_level_count(), 5)
  assert_eq(texture.sample_count(), 1)
  assert_eq(texture.dimension(), @gpu.TextureDimension::D3D)
  assert_eq(texture.format(), @gpu.TextureFormat::Rgba8Unorm)
  assert_eq(
    texture.usage(),
    @gpu.TEXTURE_USAGE_COPY_SRC | @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
  )
  assert_eq(
    texture.texture_binding_view_dimension(),
    Some(@gpu.TextureViewDimension::D3D),
  )
  let shader = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new("x"),
  )
  let bgl = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new([]),
  )
  let pl = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new([Some(bgl)], immediate_size=16),
  )
  let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "bg",
    layout: bgl,
    entries: [],
  })
  let rp = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "rp",
    layout: Some(pl),
    vertex: @gpu.VertexState::{
      shader_module: shader,
      entry_point: Some("vs"),
      buffers: [],
      constants: [],
    },
    primitive: @gpu.PrimitiveState::default(),
    depth_stencil: None,
    multisample: @gpu.MultisampleState::default(),
    fragment: None,
  })
  let cp = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
    label: "cp",
    layout: Some(pl),
    shader_module: shader,
    entry_point: Some("cs"),
    constants: [],
  })
  let rp_layout = rp.get_bind_group_layout(0)
  let cp_layout = cp.get_bind_group_layout(1)
  assert_true(
    mock.log().contains("render_pipeline_get_bind_group_layout(index=0)|"),
  )
  assert_true(
    mock.log().contains("compute_pipeline_get_bind_group_layout(index=1)|"),
  )
  // async pipelines: Ok / Missing / Error
  let render_async : Ref[@gpu.RenderPipeline?] = { val: None, }
  device.create_render_pipeline_async(
    @gpu.RenderPipelineDescriptor::{
      label: "rpa",
      layout: None,
      vertex: @gpu.VertexState::{
        shader_module: shader,
        entry_point: Some("vs"),
        buffers: [],
        constants: [],
      },
      primitive: @gpu.PrimitiveState::default(),
      depth_stencil: None,
      multisample: @gpu.MultisampleState::default(),
      fragment: None,
    },
    on_done=fn(p) { render_async.val = p },
  )
  assert_true(render_async.val is Some(_))
  mock.set_pipeline_outcome(@mock.MockOutcome::Missing)
  let render_none : Ref[Bool] = { val: false, }
  device.create_render_pipeline_async(
    @gpu.RenderPipelineDescriptor::{
      label: "rpa2",
      layout: None,
      vertex: @gpu.VertexState::{
        shader_module: shader,
        entry_point: Some("vs"),
        buffers: [],
        constants: [],
      },
      primitive: @gpu.PrimitiveState::default(),
      depth_stencil: None,
      multisample: @gpu.MultisampleState::default(),
      fragment: None,
    },
    on_done=fn(p) { render_none.val = p is None },
  )
  assert_true(render_none.val)
  mock.set_pipeline_outcome(@mock.MockOutcome::Ok)
  let compute_async : Ref[@gpu.ComputePipeline?] = { val: None, }
  device.create_compute_pipeline_async(
    @gpu.ComputePipelineDescriptor::{
      label: "cpa",
      layout: None,
      shader_module: shader,
      entry_point: Some("cs"),
      constants: [],
    },
    on_done=fn(p) { compute_async.val = p },
  )
  assert_true(compute_async.val is Some(_))
  mock.set_pipeline_outcome(@mock.MockOutcome::Missing)
  let compute_none : Ref[Bool] = { val: false, }
  device.create_compute_pipeline_async(
    @gpu.ComputePipelineDescriptor::{
      label: "cpa2",
      layout: None,
      shader_module: shader,
      entry_point: Some("cs"),
      constants: [],
    },
    on_done=fn(p) { compute_none.val = p is None },
  )
  assert_true(compute_none.val)
  mock.set_pipeline_outcome(@mock.MockOutcome::Error("pipe fail"))
  let pipe_err : Ref[@gpu.GpuError?] = { val: None, }
  device.create_render_pipeline_async(
    @gpu.RenderPipelineDescriptor::{
      label: "rpa3",
      layout: None,
      vertex: @gpu.VertexState::{
        shader_module: shader,
        entry_point: Some("vs"),
        buffers: [],
        constants: [],
      },
      primitive: @gpu.PrimitiveState::default(),
      depth_stencil: None,
      multisample: @gpu.MultisampleState::default(),
      fragment: None,
    },
    on_done=fn(_) {  },
    on_error=fn(e) { pipe_err.val = Some(e) },
  )
  assert_eq(pipe_err.val.unwrap().message, "pipe fail")
  mock.set_pipeline_outcome(@mock.MockOutcome::Ok)
  // external texture + copy + bind group external resource
  let ext_src = mock.external_image_source()
  let ext_tex = device.import_external_texture(@gpu.ExternalTextureDescriptor::{
    label: "ext",
    source: ext_src,
    color_space: Some(@gpu.ColorSpace::Srgb),
  })
  let bg_ext = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "bg-ext",
    layout: bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::ExternalTexture(ext_tex),
      },
    ],
  })
  let queue = device.queue()
  queue.copy_external_image_to_texture(
    @gpu.CopyExternalImageSourceInfo::{
      source: ext_src,
      origin: Some(@gpu.Origin2D::new(x=1, y=2)),
      flip_y: false,
    },
    @gpu.CopyExternalImageDestInfo::{
      texture,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
      color_space: Some(@gpu.ColorSpace::DisplayP3),
      premultiplied_alpha: true,
    },
    @gpu.Extent3D::new(2, 2),
  )
  assert_true(
    mock.log().contains("queue_copy_external_image_to_texture(source="),
  )
  // query set state + encoder additions
  let qs = device.create_query_set(@gpu.QuerySetDescriptor::{
    label: "q",
    type_: @gpu.QueryType::Timestamp,
    count: 4,
  })
  assert_eq(qs.type_(), @gpu.QueryType::Timestamp)
  assert_eq(qs.count(), 4)
  let occlusion_qs = device.create_query_set(@gpu.QuerySetDescriptor::{
    label: "oq",
    type_: @gpu.QueryType::Occlusion,
    count: 2,
  })
  assert_eq(occlusion_qs.type_(), @gpu.QueryType::Occlusion)
  assert_eq(occlusion_qs.count(), 2)
  let encoder = device.create_command_encoder()
  encoder.resolve_query_set(qs, 0, 2, buffer, 8L)
  encoder.push_debug_group("g")
  encoder.insert_debug_marker("m")
  encoder.pop_debug_group()
  // render bundle encoder all ops
  let bundle_encoder = device.create_render_bundle_encoder(
    @gpu.RenderBundleEncoderDescriptor::new(
      [Some(@gpu.TextureFormat::Rgba8Unorm)],
      label="bundle",
      depth_stencil_format=Some(@gpu.TextureFormat::Depth24Plus),
      sample_count=1,
      depth_read_only=true,
      stencil_read_only=false,
    ),
  )
  bundle_encoder.set_pipeline(rp)
  bundle_encoder.set_bind_group(0, Some(bg), dynamic_offsets=[0, 8])
  bundle_encoder.set_bind_group(1, None)
  bundle_encoder.set_bind_group(
    2,
    Some(bg),
    dynamic_offsets=[0, 16, 32],
    dynamic_offsets_data_start=1L,
    dynamic_offsets_data_length=1,
  )
  bundle_encoder.set_immediates(0, b"\x01\x02")
  bundle_encoder.set_immediates(0, b"\x01\x02", data_offset=1L, data_size=1L)
  bundle_encoder.set_index_buffer(buffer, @gpu.IndexFormat::Uint16)
  bundle_encoder.set_index_buffer(
    buffer,
    @gpu.IndexFormat::Uint32,
    offset=4L,
    size=8L,
  )
  bundle_encoder.set_vertex_buffer(0, Some(buffer))
  bundle_encoder.set_vertex_buffer(2, None)
  bundle_encoder.set_vertex_buffer(1, Some(buffer), offset=8L, size=16L)
  bundle_encoder.draw(3)
  bundle_encoder.draw(6, instance_count=2, first_vertex=1, first_instance=2)
  bundle_encoder.draw_indexed(6)
  bundle_encoder.draw_indexed(
    6,
    instance_count=1,
    first_index=0,
    base_vertex=0,
    first_instance=0,
  )
  bundle_encoder.draw_indirect(buffer, 16L)
  bundle_encoder.draw_indexed_indirect(buffer, 24L)
  bundle_encoder.push_debug_group("bg")
  bundle_encoder.insert_debug_marker("bm")
  bundle_encoder.pop_debug_group()
  let bundle = bundle_encoder.finish(
    descriptor=@gpu.RenderBundleDescriptor::default(),
  )
  let bundle_encoder2 = device.create_render_bundle_encoder(
    @gpu.RenderBundleEncoderDescriptor::new([]),
  )
  let _bundle2 = bundle_encoder2.finish()
  // render pass additions with optional fields populated
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "extras",
    color_attachments: [],
    depth_stencil_attachment: None,
    occlusion_query_set: Some(qs),
    timestamp_writes: Some(@gpu.PassTimestampWrites::{
      query_set: qs,
      beginning_of_pass_write_index: Some(0),
      end_of_pass_write_index: Some(1),
    }),
    max_draw_count: Some(100L),
  })
  pass.set_bind_group(
    0,
    Some(bg),
    dynamic_offsets=[0, 16, 32, 64],
    dynamic_offsets_data_start=1L,
    dynamic_offsets_data_length=2,
  )
  pass.set_blend_constant(@gpu.Color::new(0.1, 0.2, 0.3, a=0.4))
  pass.set_stencil_reference(7)
  pass.begin_occlusion_query(0)
  pass.end_occlusion_query()
  pass.execute_bundles([bundle])
  pass.draw_indirect(buffer, 16L)
  pass.draw_indexed_indirect(buffer, 24L)
  pass.set_immediates(0, b"\x03")
  pass.set_immediates(0, b"\x03\x04", data_offset=1L, data_size=1L)
  pass.push_debug_group("pg")
  pass.insert_debug_marker("pm")
  pass.pop_debug_group()
  pass.end()
  // compute pass additions
  let cpass = encoder.begin_compute_pass(descriptor=@gpu.ComputePassDescriptor::{
    label: "compute-extras",
    timestamp_writes: Some(@gpu.PassTimestampWrites::{
      query_set: qs,
      beginning_of_pass_write_index: None,
      end_of_pass_write_index: Some(1),
    }),
  })
  cpass.set_bind_group(
    0,
    Some(bg),
    dynamic_offsets=[0, 16],
    dynamic_offsets_data_start=0L,
    dynamic_offsets_data_length=2,
  )
  cpass.dispatch_workgroups_indirect(buffer, 16L)
  cpass.set_immediates(0, b"\x04")
  cpass.set_immediates(0, b"\x04\x05", data_offset=1L, data_size=1L)
  cpass.push_debug_group("cg")
  cpass.insert_debug_marker("cm")
  cpass.pop_debug_group()
  cpass.end()
  let _cmd = encoder.finish()
  encoder.release()
  // surface state
  let surface = mock.surface()
  assert_true(surface.get_configuration() is None)
  surface.configure(
    @gpu.SurfaceConfiguration::new(
      device,
      @gpu.TextureFormat::Bgra8Unorm,
      view_formats=[@gpu.TextureFormat::Rgba8Unorm],
      color_space=@gpu.ColorSpace::DisplayP3,
      tone_mapping=@gpu.CanvasToneMappingMode::Extended,
    ),
  )
  let cfg = surface.get_configuration().unwrap()
  assert_eq(cfg.format, @gpu.TextureFormat::Bgra8Unorm)
  assert_eq(cfg.color_space, Some(@gpu.ColorSpace::DisplayP3))
  assert_eq(cfg.tone_mapping, Some(@gpu.CanvasToneMappingMode::Extended))
  assert_eq(cfg.view_formats.length(), 1)
  surface.configure(
    @gpu.SurfaceConfiguration::new(device, @gpu.TextureFormat::Rgba8Unorm),
  )
  assert_eq(
    surface.get_configuration().unwrap().color_space,
    Some(@gpu.ColorSpace::Srgb),
  )
  surface.unconfigure()
  assert_true(surface.get_configuration() is None)
  surface.configure(
    @gpu.SurfaceConfiguration::new(device, @gpu.TextureFormat::Bgra8Unorm),
  )
  surface.release()
  assert_true(surface.get_configuration() is None)
  let surface2 = mock.surface()
  surface2.release()
  // Configurations are isolated per surface, and releasing one surface does
  // not clear another surface's configuration.
  let independent_a = mock.surface()
  let independent_b = mock.surface()
  independent_a.configure(
    @gpu.SurfaceConfiguration::new(device, @gpu.TextureFormat::Bgra8Unorm),
  )
  independent_b.configure(
    @gpu.SurfaceConfiguration::new(device, @gpu.TextureFormat::Rgba8Unorm),
  )
  assert_eq(
    independent_a.get_configuration().unwrap().format,
    @gpu.TextureFormat::Bgra8Unorm,
  )
  assert_eq(
    independent_b.get_configuration().unwrap().format,
    @gpu.TextureFormat::Rgba8Unorm,
  )
  independent_a.release()
  assert_eq(
    independent_b.get_configuration().unwrap().format,
    @gpu.TextureFormat::Rgba8Unorm,
  )
  // Device teardown clears only that device's surfaces and handlers.
  let before = mock.released_count()
  device.destroy()
  assert_true(mock.released_count() == before + 1)
  assert_true(independent_b.get_configuration() is None)
  uncaptured.val = None
  mock.trigger_uncaptured_error(
    @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, "after destroy"),
  )
  assert_true(uncaptured.val is None)
  // teardown and released tracking
  ext_src.release()
  ext_tex.release()
  bg_ext.release()
  bundle.release()
  rp_layout.release()
  cp_layout.release()
  let log = mock.log()
  assert_true(log.contains("wgsl_language_features|"))
  assert_true(log.contains("device_lost|"))
  assert_true(log.contains("device_push_error_scope(filter=validation)|"))
  assert_true(log.contains("device_pop_error_scope|"))
  assert_true(log.contains("import_external_texture(label=ext,source="))
  assert_true(log.contains("render_bundle_encoder|") == false)
  assert_true(
    log.contains("create_render_bundle_encoder(label=bundle,colors=1)|"),
  )
  assert_true(log.contains("bundle_encoder_set_pipeline|"))
  assert_true(
    log.contains(
      "render_pass_set_bind_group(index=0,bound=yes,offsets=4,start=1,length=2)|",
    ),
  )
  assert_true(
    log.contains(
      "compute_pass_set_bind_group(index=0,bound=yes,offsets=2,start=0,length=2)|",
    ),
  )
  assert_true(
    log.contains(
      "bundle_encoder_set_bind_group(index=2,bound=yes,offsets=3,start=1,length=1)|",
    ),
  )
  assert_true(
    log.contains("render_pass_set_immediates(start=0,len=2,offset=1,size=1)|"),
  )
  assert_true(
    log.contains("compute_pass_set_immediates(start=0,len=2,offset=1,size=1)|"),
  )
  assert_true(
    log.contains(
      "bundle_encoder_set_immediates(start=0,len=2,offset=1,size=1)|",
    ),
  )
  assert_true(
    log.contains(
      "bundle_encoder_draw(vertices=6,instances=2,first=1,first_instance=2)|",
    ),
  )
  assert_true(log.contains("bundle_encoder_finish|"))
  assert_true(log.contains("resolve_query_set(query="))
  assert_true(log.contains("encoder_push_debug_group(label=g)|"))
  assert_true(log.contains("render_pass_set_blend_constant(0.1,0.2,0.3,0.4)|"))
  assert_true(log.contains("render_pass_draw_indirect(buffer="))
  assert_true(log.contains("compute_pass_dispatch_workgroups_indirect(buffer="))
  assert_true(log.contains("surface_get_configuration|"))
}

///|
test "mock records optional copy size, finish label and nullable color slots" {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter_ref.val.unwrap().request_device(on_done=fn(d) { device_ref.val = d })
  let device = device_ref.val.unwrap()
  let tex = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(4, 4),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_COPY_SRC,
    ),
  )
  let view = tex.create_view()
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(128L, @gpu.BUFFER_USAGE_COPY_SRC),
  )
  let encoder = device.create_command_encoder()
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "nullable",
    color_attachments: [
      None,
      Some(@gpu.RenderPassColorAttachment::{
        view,
        resolve_target: None,
        clear_value: @gpu.Color::new(0.0, 0.0, 0.0),
        load_op: @gpu.LoadOp::Clear,
        store_op: @gpu.StoreOp::Store,
        depth_slice: None,
      }),
    ],
    depth_stencil_attachment: None,
    occlusion_query_set: None,
    timestamp_writes: None,
    max_draw_count: None,
  })
  pass.set_vertex_buffer(0, None)
  pass.end()
  encoder.copy_buffer_to_buffer(buffer, 0L, buffer, 64L)
  encoder.copy_buffer_to_buffer(buffer, 0L, buffer, 64L, size=32L)
  let _cb0 = encoder.finish()
  let _cb1 = encoder.finish(descriptor=@gpu.CommandBufferDescriptor::{
    label: "cmd-labeled",
  })
  let _cp_none_entry = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
    label: "cp-none-entry",
    layout: None,
    shader_module: device.create_shader_module(
      @gpu.ShaderModuleDescriptor::new("wgsl"),
    ),
    entry_point: None,
    constants: [],
  })
  let log = mock.log()
  assert_true(log.contains("entry=none"))
  assert_true(
    log.contains("begin_render_pass(label=nullable,colors=2,load=null)|"),
  )
  assert_true(log.contains("copy_buffer_to_buffer(src=0,dst=64,size=none)|"))
  assert_true(log.contains("copy_buffer_to_buffer(src=0,dst=64,size=32)|"))
  assert_true(log.contains("command_encoder_finish|"))
  assert_true(log.contains("command_encoder_finish(label=cmd-labeled)|"))
}

///|
test "mock swapchain texture reports the configured size and format" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(320, 240)
  let surface = mock.surface()
  let unconfigured = surface.get_current_texture()
  assert_eq(unconfigured.width(), 320)
  assert_eq(unconfigured.height(), 240)
  assert_eq(unconfigured.format().to_string(), "rgba8unorm")
  assert_eq(unconfigured.usage(), @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT)
  let gpu = mock.gpu()
  let adapter_ref : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter_ref.val = a })
  let device_ref : Ref[@gpu.Device?] = { val: None, }
  adapter_ref.val.unwrap().request_device(on_done=fn(d) { device_ref.val = d })
  let device = device_ref.val.unwrap()
  surface.configure(
    @gpu.SurfaceConfiguration::new(
      device,
      @gpu.TextureFormat::Bgra8Unorm,
      usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
    ),
  )
  let configured = surface.get_current_texture()
  assert_eq(configured.format().to_string(), "bgra8unorm")
  assert_eq(
    configured.usage(),
    @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
  )
  assert_true(mock.log().contains("surface_get_current_texture|"))
}

///|
test "MockBackend records buffer write payloads" {
  let mock = @mock.MockBackend::new()
  let gpu = mock.gpu()
  let adapter : Ref[@gpu.Adapter?] = { val: None, }
  gpu.request_adapter(on_done=fn(a) { adapter.val = a })
  let device : Ref[@gpu.Device?] = { val: None, }
  adapter.val.unwrap().request_device(on_done=fn(d) { device.val = d })
  let dev = device.val.unwrap()
  let buf = dev.create_buffer(
    @gpu.BufferDescriptor::new(
      4L,
      @gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
    ),
  )
  dev.queue().write_buffer(buf, 0L, b"\x01\x02\x03\x04")
  let payloads = mock.buffer_write_payloads()
  assert_eq(payloads.length(), 1)
  assert_eq(payloads[0], b"\x01\x02\x03\x04")
}
