// Black-box tests for the pure gpu contract value types, generated enum tables,
// feature bits, and descriptor constructors.

///|
test "generated enum tables round-trip every value" {
  let bad = "not-a-webgpu-value"
  for v in @gpu.all_address_modes() {
    assert_eq(@gpu.AddressMode::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.AddressMode::of_string(bad) is None)
  for v in @gpu.all_blend_factors() {
    assert_eq(@gpu.BlendFactor::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.BlendFactor::of_string(bad) is None)
  for v in @gpu.all_blend_operations() {
    assert_eq(@gpu.BlendOperation::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.BlendOperation::of_string(bad) is None)
  for v in @gpu.all_buffer_binding_types() {
    assert_eq(@gpu.BufferBindingType::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.BufferBindingType::of_string(bad) is None)
  for v in @gpu.all_canvas_alpha_modes() {
    assert_eq(@gpu.CanvasAlphaMode::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.CanvasAlphaMode::of_string(bad) is None)
  for v in @gpu.all_compare_functions() {
    assert_eq(@gpu.CompareFunction::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.CompareFunction::of_string(bad) is None)
  for v in @gpu.all_compilation_message_kinds() {
    assert_eq(@gpu.CompilationMessageKind::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.CompilationMessageKind::of_string(bad) is None)
  for v in @gpu.all_cull_modes() {
    assert_eq(@gpu.CullMode::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.CullMode::of_string(bad) is None)
  for v in @gpu.all_filter_modes() {
    assert_eq(@gpu.FilterMode::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.FilterMode::of_string(bad) is None)
  for v in @gpu.all_front_faces() {
    assert_eq(@gpu.FrontFace::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.FrontFace::of_string(bad) is None)
  for v in @gpu.all_index_formats() {
    assert_eq(@gpu.IndexFormat::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.IndexFormat::of_string(bad) is None)
  for v in @gpu.all_load_ops() {
    assert_eq(@gpu.LoadOp::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.LoadOp::of_string(bad) is None)
  for v in @gpu.all_mipmap_filter_modes() {
    assert_eq(@gpu.MipmapFilterMode::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.MipmapFilterMode::of_string(bad) is None)
  for v in @gpu.all_power_preferences() {
    assert_eq(@gpu.PowerPreference::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.PowerPreference::of_string(bad) is None)
  for v in @gpu.all_primitive_topologys() {
    assert_eq(@gpu.PrimitiveTopology::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.PrimitiveTopology::of_string(bad) is None)
  for v in @gpu.all_query_types() {
    assert_eq(@gpu.QueryType::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.QueryType::of_string(bad) is None)
  for v in @gpu.all_sampler_binding_types() {
    assert_eq(@gpu.SamplerBindingType::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.SamplerBindingType::of_string(bad) is None)
  for v in @gpu.all_stencil_operations() {
    assert_eq(@gpu.StencilOperation::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.StencilOperation::of_string(bad) is None)
  for v in @gpu.all_storage_texture_accesss() {
    assert_eq(@gpu.StorageTextureAccess::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.StorageTextureAccess::of_string(bad) is None)
  for v in @gpu.all_store_ops() {
    assert_eq(@gpu.StoreOp::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.StoreOp::of_string(bad) is None)
  for v in @gpu.all_texture_aspects() {
    assert_eq(@gpu.TextureAspect::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.TextureAspect::of_string(bad) is None)
  for v in @gpu.all_texture_dimensions() {
    assert_eq(@gpu.TextureDimension::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.TextureDimension::of_string(bad) is None)
  for v in @gpu.all_texture_formats() {
    assert_eq(@gpu.TextureFormat::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.TextureFormat::of_string(bad) is None)
  for v in @gpu.all_texture_sample_types() {
    assert_eq(@gpu.TextureSampleType::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.TextureSampleType::of_string(bad) is None)
  for v in @gpu.all_texture_view_dimensions() {
    assert_eq(@gpu.TextureViewDimension::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.TextureViewDimension::of_string(bad) is None)
  for v in @gpu.all_vertex_formats() {
    assert_eq(@gpu.VertexFormat::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.VertexFormat::of_string(bad) is None)
  for v in @gpu.all_vertex_step_modes() {
    assert_eq(@gpu.VertexStepMode::of_string(v.to_string()), Some(v))
  }
  assert_true(@gpu.VertexStepMode::of_string(bad) is None)
}

///|
test "flag constants and feature bits" {
  assert_eq(@gpu.BUFFER_USAGE_MAP_READ, 0x0001)
  assert_eq(@gpu.BUFFER_USAGE_COPY_DST, 0x0008)
  assert_eq(@gpu.TEXTURE_USAGE_COPY_SRC, 0x01)
  assert_eq(@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT, 0x10)
  assert_eq(@gpu.TEXTURE_USAGE_TRANSIENT_ATTACHMENT, 0x20)
  assert_eq(@gpu.SHADER_STAGE_VERTEX, 0x01)
  assert_eq(@gpu.SHADER_STAGE_FRAGMENT, 0x02)
  assert_eq(@gpu.SHADER_STAGE_COMPUTE, 0x04)
  assert_eq(@gpu.MAP_MODE_READ, 0x01)
  assert_eq(@gpu.COLOR_WRITE_ALL, 0xf)
  let empty = @gpu.GpuFeatures::empty()
  assert_true(empty.is_empty())
  assert_false(empty.has(@gpu.FEATURE_TIMESTAMP_QUERY))
  assert_false(empty.has(0L))
  let both = @gpu.GpuFeatures::from_bits(
    @gpu.FEATURE_TIMESTAMP_QUERY | @gpu.FEATURE_SHADER_F16,
  )
  assert_true(both.has(@gpu.FEATURE_TIMESTAMP_QUERY))
  assert_true(both.has(@gpu.FEATURE_SHADER_F16))
  assert_false(both.has(@gpu.FEATURE_SUBGROUPS))
  assert_eq(both.bits(), 1280L)
  assert_false(both.is_empty())
}

///|
test "errors and resource kind names" {
  let e = @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, "bad")
  assert_eq(e.kind, @gpu.GpuErrorKind::Validation)
  assert_eq(e.message, "bad")
  assert_eq(e.to_string(), "validation: bad")
  assert_eq(@gpu.GpuErrorKind::Validation.to_string(), "validation")
  assert_eq(@gpu.GpuErrorKind::OutOfMemory.to_string(), "out-of-memory")
  assert_eq(@gpu.GpuErrorKind::Internal.to_string(), "internal")
  assert_eq(@gpu.GpuErrorKind::DeviceLost.to_string(), "device-lost")
  assert_eq(@gpu.GpuErrorKind::Pipeline.to_string(), "pipeline")
  assert_eq(@gpu.GpuErrorKind::Unsupported.to_string(), "unsupported")
  assert_eq(@gpu.GpuErrorKind::Unknown.to_string(), "unknown")
  assert_eq(@gpu.ResourceKind::Adapter.to_string(), "adapter")
  assert_eq(@gpu.ResourceKind::TextureView.to_string(), "texture_view")
  assert_eq(@gpu.ResourceKind::Sampler.to_string(), "sampler")
  assert_eq(@gpu.ResourceKind::ShaderModule.to_string(), "shader_module")
  assert_eq(@gpu.ResourceKind::BindGroupLayout.to_string(), "bind_group_layout")
  assert_eq(@gpu.ResourceKind::BindGroup.to_string(), "bind_group")
  assert_eq(@gpu.ResourceKind::PipelineLayout.to_string(), "pipeline_layout")
  assert_eq(@gpu.ResourceKind::RenderPipeline.to_string(), "render_pipeline")
  assert_eq(@gpu.ResourceKind::ComputePipeline.to_string(), "compute_pipeline")
  assert_eq(@gpu.ResourceKind::CommandBuffer.to_string(), "command_buffer")
}

///|
test "default limits" {
  let limits = @gpu.GpuLimits::default()
  assert_eq(limits.max_texture_dimension2d, 8192L)
  assert_eq(limits.max_bind_groups, 4L)
  assert_eq(limits.max_buffer_size, 268435456L)
  assert_eq(limits.max_compute_workgroup_size_z, 64L)
  assert_eq(limits.max_immediate_size, 0L)
}

///|
test "descriptor constructors and defaults" {
  let extent = @gpu.Extent3D::new(2, 3)
  assert_eq(extent.width, 2)
  assert_eq(extent.height, 3)
  assert_eq(extent.depth_or_array_layers, 1)
  let extent3 = @gpu.Extent3D::new(2, 3, depth_or_array_layers=4)
  assert_eq(extent3.depth_or_array_layers, 4)
  let origin = @gpu.Origin3D::new()
  assert_eq(origin.x, 0)
  let origin2 = @gpu.Origin3D::new(x=1, y=2, z=3)
  assert_eq(origin2.z, 3)
  let color = @gpu.Color::new(1.0, 0.5, 0.25)
  assert_eq(color.a, 1.0)
  let color2 = @gpu.Color::new(1.0, 0.5, 0.25, a=0.5)
  assert_eq(color2.a, 0.5)
  let rao = @gpu.RequestAdapterOptions::default()
  assert_true(rao.power_preference is None)
  assert_false(rao.force_fallback_adapter)
  let rdd = @gpu.RequestDeviceDescriptor::default()
  assert_true(rdd.required_features.is_empty())
  let bd = @gpu.BufferDescriptor::new(16L, @gpu.BUFFER_USAGE_UNIFORM)
  assert_eq(bd.label, "")
  assert_false(bd.mapped_at_creation)
  let bd2 = @gpu.BufferDescriptor::new(
    16L,
    @gpu.BUFFER_USAGE_UNIFORM,
    label="b",
    mapped_at_creation=true,
  )
  assert_true(bd2.mapped_at_creation)
  let td = @gpu.TextureDescriptor::new(
    extent,
    @gpu.TextureFormat::Rgba8Unorm,
    @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
  )
  assert_eq(td.mip_level_count, 1)
  assert_eq(td.sample_count, 1)
  assert_eq(td.dimension, @gpu.TextureDimension::D2D)
  assert_eq(td.view_formats.length(), 0)
  let tvd = @gpu.TextureViewDescriptor::default()
  assert_true(tvd.format is None)
  assert_eq(tvd.aspect, @gpu.TextureAspect::All)
  let sd = @gpu.SamplerDescriptor::default()
  assert_eq(sd.address_mode_u, @gpu.AddressMode::ClampToEdge)
  assert_eq(sd.lod_max_clamp, 32.0)
  let smd = @gpu.ShaderModuleDescriptor::new("wgsl", label="s")
  assert_eq(smd.code, "wgsl")
  let bbl = @gpu.BufferBindingLayout::default()
  assert_false(bbl.has_dynamic_offset)
  let sbl = @gpu.SamplerBindingLayout::default()
  assert_eq(sbl.type_, @gpu.SamplerBindingType::Filtering)
  let tbl = @gpu.TextureBindingLayout::default()
  assert_false(tbl.multisampled)
  let bgl = @gpu.BindGroupLayoutDescriptor::new([])
  assert_eq(bgl.label, "")
  let cts = @gpu.ColorTargetState::new(@gpu.TextureFormat::Rgba8Unorm)
  assert_eq(cts.write_mask, @gpu.COLOR_WRITE_ALL)
  assert_true(cts.blend is None)
  let ps = @gpu.PrimitiveState::default()
  assert_eq(ps.topology, @gpu.PrimitiveTopology::TriangleList)
  assert_eq(ps.front_face, @gpu.FrontFace::Ccw)
  let sfs = @gpu.StencilFaceState::default()
  assert_eq(sfs.compare, @gpu.CompareFunction::Always)
  let dss = @gpu.DepthStencilState::new(@gpu.TextureFormat::Depth24Plus)
  assert_false(dss.depth_write_enabled)
  let ms = @gpu.MultisampleState::default()
  assert_eq(ms.count, 1)
  let ced = @gpu.CommandEncoderDescriptor::default()
  assert_eq(ced.label, "")
  let cpd = @gpu.ComputePassDescriptor::default()
  assert_eq(cpd.label, "")
  let bc = @gpu.BlendComponent::default()
  assert_eq(bc.operation, @gpu.BlendOperation::Add)
  let bs = @gpu.BlendState::default()
  assert_eq(bs.color.src_factor, @gpu.BlendFactor::One)
}
