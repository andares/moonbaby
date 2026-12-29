// Descriptor conversion: pure MoonBit contract descriptors -> WebGPU JS object
// literals. All optional fields are handled through shared helpers so the
// branch surface stays small.

///|
fn js_origin3d(origin : @gpu.Origin3D) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_i32(o, "x", origin.x)
  set_i32(o, "y", origin.y)
  set_i32(o, "z", origin.z)
  o
}

///|
fn js_extent3d(size : @gpu.Extent3D) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_i32(o, "width", size.width)
  set_i32(o, "height", size.height)
  set_i32(o, "depthOrArrayLayers", size.depth_or_array_layers)
  o
}

///|
fn js_color(color : @gpu.Color) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_f64(o, "r", color.r)
  set_f64(o, "g", color.g)
  set_f64(o, "b", color.b)
  set_f64(o, "a", color.a)
  o
}

///|
fn js_request_adapter_options(
  options : @gpu.RequestAdapterOptions,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_if_some(
    o,
    "powerPreference",
    map_opt(options.power_preference, fn(e : @gpu.PowerPreference) {
      @mjs.JsValue::from_string(e.to_string())
    }),
  )
  set_if_some(
    o,
    "featureLevel",
    map_opt(options.feature_level, @mjs.JsValue::from_string),
  )
  set_bool(o, "forceFallbackAdapter", options.force_fallback_adapter)
  set_bool(o, "xrCompatible", options.xr_compatible)
  o
}

///|
fn js_limits(limits : @gpu.GpuLimits) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_i64(o, "maxTextureDimension1D", limits.max_texture_dimension1d)
  set_i64(o, "maxTextureDimension2D", limits.max_texture_dimension2d)
  set_i64(o, "maxTextureDimension3D", limits.max_texture_dimension3d)
  set_i64(o, "maxTextureArrayLayers", limits.max_texture_array_layers)
  set_i64(o, "maxBindGroups", limits.max_bind_groups)
  set_i64(
    o,
    "maxBindGroupsPlusVertexBuffers",
    limits.max_bind_groups_plus_vertex_buffers,
  )
  set_i64(o, "maxBindingsPerBindGroup", limits.max_bindings_per_bind_group)
  set_i64(
    o,
    "maxDynamicUniformBuffersPerPipelineLayout",
    limits.max_dynamic_uniform_buffers_per_pipeline_layout,
  )
  set_i64(
    o,
    "maxDynamicStorageBuffersPerPipelineLayout",
    limits.max_dynamic_storage_buffers_per_pipeline_layout,
  )
  set_i64(
    o,
    "maxSampledTexturesPerShaderStage",
    limits.max_sampled_textures_per_shader_stage,
  )
  set_i64(o, "maxSamplersPerShaderStage", limits.max_samplers_per_shader_stage)
  set_i64(
    o,
    "maxStorageBuffersPerShaderStage",
    limits.max_storage_buffers_per_shader_stage,
  )
  set_i64(
    o,
    "maxStorageTexturesPerShaderStage",
    limits.max_storage_textures_per_shader_stage,
  )
  set_i64(
    o,
    "maxUniformBuffersPerShaderStage",
    limits.max_uniform_buffers_per_shader_stage,
  )
  set_i64(
    o,
    "maxUniformBufferBindingSize",
    limits.max_uniform_buffer_binding_size,
  )
  set_i64(
    o,
    "maxStorageBufferBindingSize",
    limits.max_storage_buffer_binding_size,
  )
  set_i64(
    o,
    "minUniformBufferOffsetAlignment",
    limits.min_uniform_buffer_offset_alignment,
  )
  set_i64(
    o,
    "minStorageBufferOffsetAlignment",
    limits.min_storage_buffer_offset_alignment,
  )
  set_i64(o, "maxVertexBuffers", limits.max_vertex_buffers)
  set_i64(o, "maxBufferSize", limits.max_buffer_size)
  set_i64(o, "maxVertexAttributes", limits.max_vertex_attributes)
  set_i64(
    o,
    "maxVertexBufferArrayStride",
    limits.max_vertex_buffer_array_stride,
  )
  set_i64(
    o,
    "maxInterStageShaderVariables",
    limits.max_inter_stage_shader_variables,
  )
  set_i64(o, "maxColorAttachments", limits.max_color_attachments)
  set_i64(
    o,
    "maxColorAttachmentBytesPerSample",
    limits.max_color_attachment_bytes_per_sample,
  )
  set_i64(
    o,
    "maxComputeWorkgroupStorageSize",
    limits.max_compute_workgroup_storage_size,
  )
  set_i64(
    o,
    "maxComputeInvocationsPerWorkgroup",
    limits.max_compute_invocations_per_workgroup,
  )
  set_i64(o, "maxComputeWorkgroupSizeX", limits.max_compute_workgroup_size_x)
  set_i64(o, "maxComputeWorkgroupSizeY", limits.max_compute_workgroup_size_y)
  set_i64(o, "maxComputeWorkgroupSizeZ", limits.max_compute_workgroup_size_z)
  set_i64(
    o,
    "maxComputeWorkgroupsPerDimension",
    limits.max_compute_workgroups_per_dimension,
  )
  set_i64(o, "maxImmediateSize", limits.max_immediate_size)
  set_if_some(
    o,
    "maxStorageBuffersInVertexStage",
    map_opt(limits.max_storage_buffers_in_vertex_stage, int64_to_js),
  )
  set_if_some(
    o,
    "maxStorageBuffersInFragmentStage",
    map_opt(limits.max_storage_buffers_in_fragment_stage, int64_to_js),
  )
  set_if_some(
    o,
    "maxStorageTexturesInVertexStage",
    map_opt(limits.max_storage_textures_in_vertex_stage, int64_to_js),
  )
  set_if_some(
    o,
    "maxStorageTexturesInFragmentStage",
    map_opt(limits.max_storage_textures_in_fragment_stage, int64_to_js),
  )
  o
}

///|
fn js_request_device_descriptor(
  d : @gpu.RequestDeviceDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_val(
    o,
    "requiredFeatures",
    js_array_of(
      @gpu.feature_names_of_bits(d.required_features.bits()),
      @mjs.JsValue::from_string,
    ),
  )
  set_val(o, "requiredLimits", js_limits(d.required_limits))
  set_if_some(
    o,
    "defaultQueue",
    map_opt(d.default_queue_label, fn(label : String) {
      let q = @mjs.JsValue::object()
      set_str(q, "label", label)
      q
    }),
  )
  o
}

///|
fn js_buffer_descriptor(d : @gpu.BufferDescriptor) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_i64(o, "size", d.size)
  set_i32(o, "usage", d.usage)
  set_bool(o, "mappedAtCreation", d.mapped_at_creation)
  o
}

///|
fn js_texel_copy_buffer_layout(l : @gpu.TexelCopyBufferLayout) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_i64(o, "offset", l.offset)
  set_if_some(
    o,
    "bytesPerRow",
    map_opt(l.bytes_per_row, @mjs.JsValue::from_int),
  )
  set_if_some(
    o,
    "rowsPerImage",
    map_opt(l.rows_per_image, @mjs.JsValue::from_int),
  )
  o
}

///|
fn js_texture_descriptor(d : @gpu.TextureDescriptor) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_val(o, "size", js_extent3d(d.size))
  set_str(o, "format", d.format.to_string())
  set_i32(o, "usage", d.usage)
  set_i32(o, "mipLevelCount", d.mip_level_count)
  set_i32(o, "sampleCount", d.sample_count)
  set_str(o, "dimension", d.dimension.to_string())
  set_val(
    o,
    "viewFormats",
    js_array_of(d.view_formats, fn(f : @gpu.TextureFormat) {
      @mjs.JsValue::from_string(f.to_string())
    }),
  )
  set_if_some(
    o,
    "textureBindingViewDimension",
    map_opt(d.texture_binding_view_dimension, fn(
      v : @gpu.TextureViewDimension,
    ) {
      @mjs.JsValue::from_string(v.to_string())
    }),
  )
  o
}

///|
fn js_texture_view_descriptor(d : @gpu.TextureViewDescriptor) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_if_some(
    o,
    "format",
    map_opt(d.format, fn(f : @gpu.TextureFormat) {
      @mjs.JsValue::from_string(f.to_string())
    }),
  )
  set_if_some(
    o,
    "dimension",
    map_opt(d.dimension, fn(v : @gpu.TextureViewDimension) {
      @mjs.JsValue::from_string(v.to_string())
    }),
  )
  set_str(o, "aspect", d.aspect.to_string())
  set_i32(o, "baseMipLevel", d.base_mip_level)
  set_if_some(
    o,
    "mipLevelCount",
    map_opt(d.mip_level_count, @mjs.JsValue::from_int),
  )
  set_i32(o, "baseArrayLayer", d.base_array_layer)
  set_if_some(
    o,
    "arrayLayerCount",
    map_opt(d.array_layer_count, @mjs.JsValue::from_int),
  )
  set_if_some(o, "usage", map_opt(d.usage, @mjs.JsValue::from_int))
  set_if_some(o, "swizzle", map_opt(d.swizzle, @mjs.JsValue::from_string))
  o
}

///|
fn js_sampler_descriptor(d : @gpu.SamplerDescriptor) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_str(o, "addressModeU", d.address_mode_u.to_string())
  set_str(o, "addressModeV", d.address_mode_v.to_string())
  set_str(o, "addressModeW", d.address_mode_w.to_string())
  set_str(o, "magFilter", d.mag_filter.to_string())
  set_str(o, "minFilter", d.min_filter.to_string())
  set_str(o, "mipmapFilter", d.mipmap_filter.to_string())
  set_f64(o, "lodMinClamp", d.lod_min_clamp)
  set_f64(o, "lodMaxClamp", d.lod_max_clamp)
  set_i32(o, "maxAnisotropy", d.max_anisotropy)
  set_if_some(
    o,
    "compare",
    map_opt(d.compare, fn(c : @gpu.CompareFunction) {
      @mjs.JsValue::from_string(c.to_string())
    }),
  )
  o
}

///|
fn js_compilation_hint(
  self : JsBackend,
  h : @gpu.ShaderModuleCompilationHint,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "entryPoint", h.entry_point)
  set_if_some(
    o,
    "layout",
    map_opt(h.layout, fn(l : @gpu.PipelineLayout) { self.lookup(l.id) }),
  )
  o
}

///|
fn js_shader_module_descriptor(
  self : JsBackend,
  d : @gpu.ShaderModuleDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_str(o, "code", d.code)
  set_val(
    o,
    "compilationHints",
    js_array_of(d.compilation_hints, fn(h) { js_compilation_hint(self, h) }),
  )
  o
}

///|
fn js_buffer_binding_layout(l : @gpu.BufferBindingLayout) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "type", l.type_.to_string())
  set_bool(o, "hasDynamicOffset", l.has_dynamic_offset)
  set_i64(o, "minBindingSize", l.min_binding_size)
  o
}

///|
fn js_sampler_binding_layout(l : @gpu.SamplerBindingLayout) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "type", l.type_.to_string())
  o
}

///|
fn js_texture_binding_layout(l : @gpu.TextureBindingLayout) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "sampleType", l.sample_type.to_string())
  set_str(o, "viewDimension", l.view_dimension.to_string())
  set_bool(o, "multisampled", l.multisampled)
  o
}

///|
fn js_storage_texture_binding_layout(
  l : @gpu.StorageTextureBindingLayout,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "access", l.access.to_string())
  set_str(o, "format", l.format.to_string())
  set_str(o, "viewDimension", l.view_dimension.to_string())
  o
}

///|
fn js_bind_group_layout_entry(e : @gpu.BindGroupLayoutEntry) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_i32(o, "binding", e.binding)
  set_i32(o, "visibility", e.visibility)
  match e.resource {
    Buffer(layout) => set_val(o, "buffer", js_buffer_binding_layout(layout))
    Sampler(layout) => set_val(o, "sampler", js_sampler_binding_layout(layout))
    Texture(layout) => set_val(o, "texture", js_texture_binding_layout(layout))
    StorageTexture(layout) =>
      set_val(o, "storageTexture", js_storage_texture_binding_layout(layout))
    ExternalTexture => set_val(o, "externalTexture", @mjs.JsValue::object())
  }
  o
}

///|
fn js_bind_group_layout_descriptor(
  d : @gpu.BindGroupLayoutDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_val(o, "entries", js_array_of(d.entries, js_bind_group_layout_entry))
  o
}

///|
fn js_buffer_binding(
  self : JsBackend,
  binding : @gpu.BufferBinding,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "buffer", self.lookup(binding.buffer.id))
  set_i64(o, "offset", binding.offset)
  set_if_some(o, "size", map_opt(binding.size, int64_to_js))
  o
}

///|
fn js_bind_group_entry(
  self : JsBackend,
  e : @gpu.BindGroupEntry,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_i32(o, "binding", e.binding)
  match e.resource {
    Buffer(binding) => set_val(o, "resource", js_buffer_binding(self, binding))
    Sampler(sampler) => set_val(o, "resource", self.lookup(sampler.id))
    TextureView(view) => set_val(o, "resource", self.lookup(view.id))
    ExternalTexture(texture) => set_val(o, "resource", self.lookup(texture.id))
  }
  o
}

///|
fn js_bind_group_descriptor(
  self : JsBackend,
  d : @gpu.BindGroupDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_val(o, "layout", self.lookup(d.layout.id))
  set_val(
    o,
    "entries",
    js_array_of(d.entries, fn(e) { js_bind_group_entry(self, e) }),
  )
  o
}

///|
fn js_pipeline_layout_descriptor(
  self : JsBackend,
  d : @gpu.PipelineLayoutDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_val(
    o,
    "bindGroupLayouts",
    js_array_of(d.bind_group_layouts, fn(l : @gpu.BindGroupLayout) {
      self.lookup(l.id)
    }),
  )
  set_if_some(
    o,
    "immediateSize",
    map_opt(d.immediate_size, @mjs.JsValue::from_int),
  )
  o
}

///|
fn js_blend_component(c : @gpu.BlendComponent) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "srcFactor", c.src_factor.to_string())
  set_str(o, "dstFactor", c.dst_factor.to_string())
  set_str(o, "operation", c.operation.to_string())
  o
}

///|
fn js_blend_state(s : @gpu.BlendState) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "color", js_blend_component(s.color))
  set_val(o, "alpha", js_blend_component(s.alpha))
  o
}

///|
fn js_color_target_state(t : @gpu.ColorTargetState) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "format", t.format.to_string())
  set_if_some(o, "blend", map_opt(t.blend, js_blend_state))
  set_i32(o, "writeMask", t.write_mask)
  o
}

///|
fn js_vertex_attribute(a : @gpu.VertexAttribute) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "format", a.format.to_string())
  set_i64(o, "offset", a.offset)
  set_i32(o, "shaderLocation", a.shader_location)
  o
}

///|
fn js_vertex_buffer_layout(l : @gpu.VertexBufferLayout) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_i64(o, "arrayStride", l.array_stride)
  set_str(o, "stepMode", l.step_mode.to_string())
  set_val(o, "attributes", js_array_of(l.attributes, js_vertex_attribute))
  o
}

///|
fn js_constants(constants : Array[@gpu.ConstantEntry]) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  for c in constants {
    set_f64(o, c.key, c.value)
  }
  o
}

///|
fn js_programmable_stage(
  self : JsBackend,
  shader_module : @gpu.ShaderModule,
  entry_point : String,
  constants : Array[@gpu.ConstantEntry],
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "module", self.lookup(shader_module.id))
  set_str(o, "entryPoint", entry_point)
  set_val(o, "constants", js_constants(constants))
  o
}

///|
fn js_vertex_state(self : JsBackend, v : @gpu.VertexState) -> @mjs.JsValue {
  let o = js_programmable_stage(
    self,
    v.shader_module,
    v.entry_point,
    v.constants,
  )
  set_val(o, "buffers", js_array_of(v.buffers, js_vertex_buffer_layout))
  o
}

///|
fn js_fragment_state(self : JsBackend, f : @gpu.FragmentState) -> @mjs.JsValue {
  let o = js_programmable_stage(
    self,
    f.shader_module,
    f.entry_point,
    f.constants,
  )
  set_val(
    o,
    "targets",
    js_array_of(f.targets, fn(t : @gpu.ColorTargetState?) {
      match t {
        Some(target) => js_color_target_state(target)
        None => @mjs.JsValue::null()
      }
    }),
  )
  o
}

///|
fn js_primitive_state(p : @gpu.PrimitiveState) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "topology", p.topology.to_string())
  set_if_some(
    o,
    "stripIndexFormat",
    map_opt(p.strip_index_format, fn(v : @gpu.IndexFormat) {
      @mjs.JsValue::from_string(v.to_string())
    }),
  )
  set_str(o, "frontFace", p.front_face.to_string())
  set_str(o, "cullMode", p.cull_mode.to_string())
  set_bool(o, "unclippedDepth", p.unclipped_depth)
  o
}

///|
fn js_stencil_face_state(s : @gpu.StencilFaceState) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "compare", s.compare.to_string())
  set_str(o, "failOp", s.fail_op.to_string())
  set_str(o, "depthFailOp", s.depth_fail_op.to_string())
  set_str(o, "passOp", s.pass_op.to_string())
  o
}

///|
fn js_depth_stencil_state(s : @gpu.DepthStencilState) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "format", s.format.to_string())
  set_bool(o, "depthWriteEnabled", s.depth_write_enabled)
  set_str(o, "depthCompare", s.depth_compare.to_string())
  set_val(o, "stencilFront", js_stencil_face_state(s.stencil_front))
  set_val(o, "stencilBack", js_stencil_face_state(s.stencil_back))
  set_i32(o, "stencilReadMask", s.stencil_read_mask)
  set_i32(o, "stencilWriteMask", s.stencil_write_mask)
  set_i32(o, "depthBias", s.depth_bias)
  set_f64(o, "depthBiasSlopeScale", s.depth_bias_slope_scale)
  set_f64(o, "depthBiasClamp", s.depth_bias_clamp)
  o
}

///|
fn js_multisample_state(m : @gpu.MultisampleState) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_i32(o, "count", m.count)
  set_i32(o, "mask", m.mask)
  set_bool(o, "alphaToCoverageEnabled", m.alpha_to_coverage_enabled)
  o
}

///|
fn js_render_pipeline_descriptor(
  self : JsBackend,
  d : @gpu.RenderPipelineDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_if_some(
    o,
    "layout",
    map_opt(d.layout, fn(l : @gpu.PipelineLayout) { self.lookup(l.id) }),
  )
  set_val(o, "vertex", js_vertex_state(self, d.vertex))
  set_val(o, "primitive", js_primitive_state(d.primitive))
  set_if_some(
    o,
    "depthStencil",
    map_opt(d.depth_stencil, js_depth_stencil_state),
  )
  set_val(o, "multisample", js_multisample_state(d.multisample))
  set_if_some(
    o,
    "fragment",
    map_opt(d.fragment, fn(f) { js_fragment_state(self, f) }),
  )
  o
}

///|
fn js_compute_pipeline_descriptor(
  self : JsBackend,
  d : @gpu.ComputePipelineDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_if_some(
    o,
    "layout",
    map_opt(d.layout, fn(l : @gpu.PipelineLayout) { self.lookup(l.id) }),
  )
  set_val(
    o,
    "compute",
    js_programmable_stage(self, d.shader_module, d.entry_point, d.constants),
  )
  o
}

///|
fn js_command_encoder_descriptor(
  d : @gpu.CommandEncoderDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  o
}

///|
fn js_render_pass_color_attachment(
  self : JsBackend,
  a : @gpu.RenderPassColorAttachment,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "view", self.lookup(a.view.id))
  set_if_some(
    o,
    "resolveTarget",
    map_opt(a.resolve_target, fn(v : @gpu.TextureView) { self.lookup(v.id) }),
  )
  set_val(o, "clearValue", js_color(a.clear_value))
  set_str(o, "loadOp", a.load_op.to_string())
  set_str(o, "storeOp", a.store_op.to_string())
  set_if_some(o, "depthSlice", map_opt(a.depth_slice, @mjs.JsValue::from_int))
  o
}

///|
fn js_render_pass_depth_stencil_attachment(
  self : JsBackend,
  a : @gpu.RenderPassDepthStencilAttachment,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "view", self.lookup(a.view.id))
  set_f64(o, "depthClearValue", a.depth_clear_value)
  set_str(o, "depthLoadOp", a.depth_load_op.to_string())
  set_str(o, "depthStoreOp", a.depth_store_op.to_string())
  set_bool(o, "depthReadOnly", a.depth_read_only)
  set_i32(o, "stencilClearValue", a.stencil_clear_value)
  set_str(o, "stencilLoadOp", a.stencil_load_op.to_string())
  set_str(o, "stencilStoreOp", a.stencil_store_op.to_string())
  set_bool(o, "stencilReadOnly", a.stencil_read_only)
  o
}

///|
fn js_pass_timestamp_writes(
  self : JsBackend,
  tw : @gpu.PassTimestampWrites,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "querySet", self.lookup(tw.query_set.id))
  set_if_some(
    o,
    "beginningOfPassWriteIndex",
    map_opt(tw.beginning_of_pass_write_index, @mjs.JsValue::from_int),
  )
  set_if_some(
    o,
    "endOfPassWriteIndex",
    map_opt(tw.end_of_pass_write_index, @mjs.JsValue::from_int),
  )
  o
}

///|
fn js_render_pass_descriptor(
  self : JsBackend,
  d : @gpu.RenderPassDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_val(
    o,
    "colorAttachments",
    js_array_of(d.color_attachments, fn(a) {
      js_render_pass_color_attachment(self, a)
    }),
  )
  set_if_some(
    o,
    "depthStencilAttachment",
    map_opt(d.depth_stencil_attachment, fn(a) {
      js_render_pass_depth_stencil_attachment(self, a)
    }),
  )
  set_if_some(
    o,
    "occlusionQuerySet",
    map_opt(d.occlusion_query_set, fn(q : @gpu.QuerySet) { self.lookup(q.id) }),
  )
  set_if_some(
    o,
    "timestampWrites",
    map_opt(d.timestamp_writes, fn(tw) { js_pass_timestamp_writes(self, tw) }),
  )
  set_if_some(o, "maxDrawCount", map_opt(d.max_draw_count, int64_to_js))
  o
}

///|
fn js_compute_pass_descriptor(
  self : JsBackend,
  d : @gpu.ComputePassDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_if_some(
    o,
    "timestampWrites",
    map_opt(d.timestamp_writes, fn(tw) { js_pass_timestamp_writes(self, tw) }),
  )
  o
}

///|
fn js_query_set_descriptor(d : @gpu.QuerySetDescriptor) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_str(o, "type", d.type_.to_string())
  set_i32(o, "count", d.count)
  o
}

///|
fn js_texel_copy_buffer_info(
  self : JsBackend,
  i : @gpu.TexelCopyBufferInfo,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "buffer", self.lookup(i.buffer.id))
  set_i64(o, "offset", i.offset)
  set_if_some(
    o,
    "bytesPerRow",
    map_opt(i.bytes_per_row, @mjs.JsValue::from_int),
  )
  set_if_some(
    o,
    "rowsPerImage",
    map_opt(i.rows_per_image, @mjs.JsValue::from_int),
  )
  o
}

///|
fn js_texel_copy_texture_info(
  self : JsBackend,
  i : @gpu.TexelCopyTextureInfo,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "texture", self.lookup(i.texture.id))
  set_i32(o, "mipLevel", i.mip_level)
  set_val(o, "origin", js_origin3d(i.origin))
  set_str(o, "aspect", i.aspect.to_string())
  o
}

///|
fn js_surface_configuration(
  self : JsBackend,
  c : @gpu.SurfaceConfiguration,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "device", self.lookup(c.device.id))
  set_str(o, "format", c.format.to_string())
  set_i32(o, "usage", c.usage)
  set_str(o, "alphaMode", c.alpha_mode.to_string())
  set_val(
    o,
    "viewFormats",
    js_array_of(c.view_formats, fn(f : @gpu.TextureFormat) {
      @mjs.JsValue::from_string(f.to_string())
    }),
  )
  set_if_some(
    o,
    "colorSpace",
    map_opt(c.color_space, fn(cs) { @mjs.JsValue::from_string(cs.to_string()) }),
  )
  set_if_some(
    o,
    "toneMapping",
    map_opt(c.tone_mapping, fn(mode) {
      let tm = @mjs.JsValue::object()
      set_str(tm, "mode", mode.to_string())
      tm
    }),
  )
  o
}

///|
fn js_external_texture_descriptor(
  self : JsBackend,
  d : @gpu.ExternalTextureDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_val(o, "source", self.lookup(d.source.id))
  set_if_some(
    o,
    "colorSpace",
    map_opt(d.color_space, fn(cs) { @mjs.JsValue::from_string(cs.to_string()) }),
  )
  o
}

///|
fn js_render_bundle_encoder_descriptor(
  d : @gpu.RenderBundleEncoderDescriptor,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  set_val(
    o,
    "colorFormats",
    js_array_of(d.color_formats, fn(f : @gpu.TextureFormat) {
      @mjs.JsValue::from_string(f.to_string())
    }),
  )
  set_if_some(
    o,
    "depthStencilFormat",
    map_opt(d.depth_stencil_format, fn(f : @gpu.TextureFormat) {
      @mjs.JsValue::from_string(f.to_string())
    }),
  )
  set_i32(o, "sampleCount", d.sample_count)
  set_bool(o, "depthReadOnly", d.depth_read_only)
  set_bool(o, "stencilReadOnly", d.stencil_read_only)
  o
}

///|
fn js_render_bundle_descriptor(d : @gpu.RenderBundleDescriptor) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_str(o, "label", d.label)
  o
}

///|
fn js_copy_external_image_source_info(
  self : JsBackend,
  info : @gpu.CopyExternalImageSourceInfo,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "source", self.lookup(info.source.id))
  set_if_some(
    o,
    "origin",
    map_opt(info.origin, fn(origin : @gpu.Origin2D) {
      let p = @mjs.JsValue::object()
      set_i32(p, "x", origin.x)
      set_i32(p, "y", origin.y)
      p
    }),
  )
  set_bool(o, "flipY", info.flip_y)
  o
}

///|
fn js_copy_external_image_dest_info(
  self : JsBackend,
  info : @gpu.CopyExternalImageDestInfo,
) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  set_val(o, "texture", self.lookup(info.texture.id))
  set_i32(o, "mipLevel", info.mip_level)
  set_val(o, "origin", js_origin3d(info.origin))
  set_str(o, "aspect", info.aspect.to_string())
  set_if_some(
    o,
    "colorSpace",
    map_opt(info.color_space, fn(cs) {
      @mjs.JsValue::from_string(cs.to_string())
    }),
  )
  set_bool(o, "premultipliedAlpha", info.premultiplied_alpha)
  o
}
