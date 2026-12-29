// Resource table, feature/limit mapping and the two browser entry points.

///|
fn int64_to_js(v : Int64) -> @mjs.JsValue {
  @mjs.JsValue::from_double(v.to_double())
}

///|
fn[A, B] map_opt(v : A?, f : (A) -> B) -> B? {
  match v {
    Some(x) => Some(f(x))
    None => None
  }
}

///|
fn opt_js(v : @mjs.JsValue?) -> @mjs.JsValue {
  match v {
    Some(x) => x
    None => @mjs.JsValue::undefined()
  }
}

///|
fn opt_i64_js(v : Int64?) -> @mjs.JsValue {
  opt_js(map_opt(v, int64_to_js))
}

///|
fn opt_offsets_js(values : Array[Int32]?) -> @mjs.JsValue {
  opt_js(
    map_opt(values, fn(l : Array[Int32]) {
      js_array_of(l, @mjs.JsValue::from_int)
    }),
  )
}

///|
fn u32_offsets_js(values : Array[Int32]?) -> @mjs.JsValue {
  let list = values.unwrap_or([])
  js_uint32_array(FixedArray::makei(list.length(), fn(i) { list[i] }))
}

///|
fn[T] opt_is_some(v : T?) -> Bool {
  match v {
    Some(_) => true
    None => false
  }
}

///|
fn opt_i64_value(v : Int64?) -> Int64 {
  match v {
    Some(x) => x
    None => 0L
  }
}

///|
fn names_from_csv(text : String) -> Array[String] {
  let out : Array[String] = []
  if text != "" {
    for part in text.split(",") {
      out.push(part.to_owned())
    }
  }
  out
}

///|
fn features_from_js(value : @mjs.JsValue) -> @gpu.GpuFeatures {
  let mut bits = 0L
  for part in names_from_csv(js_collect_names(value)) {
    bits = bits | @gpu.feature_bits_of_name(part)
  }
  @gpu.GpuFeatures::from_bits(bits)
}

///|
fn opt_int_prop(obj : @mjs.JsValue, key : String) -> Int32? {
  let v = js_prop(obj, key)
  if v.is_nullish() {
    None
  } else {
    Some(v.as_int())
  }
}

///|
fn adapter_info_from_js(v : @mjs.JsValue) -> @gpu.GpuAdapterInfo {
  @gpu.GpuAdapterInfo::{
    vendor: js_prop(v, "vendor").as_string(),
    architecture: js_prop(v, "architecture").as_string(),
    device: js_prop(v, "device").as_string(),
    description: js_prop(v, "description").as_string(),
    subgroup_min_size: opt_int_prop(v, "subgroupMinSize"),
    subgroup_max_size: opt_int_prop(v, "subgroupMaxSize"),
    is_fallback_adapter: js_prop(v, "isFallbackAdapter").as_bool(),
  }
}

///|
fn device_lost_info_from_js(v : @mjs.JsValue) -> @gpu.DeviceLostInfo {
  let raw_reason = js_prop(v, "reason").as_string()
  let reason = match @gpu.DeviceLostReason::of_string(raw_reason) {
    Some(r) => r
    None => @gpu.DeviceLostReason::Unknown
  }
  @gpu.DeviceLostInfo::{ reason, message: js_prop(v, "message").as_string(), }
}

///|
fn texture_formats_from_js(v : @mjs.JsValue) -> Array[@gpu.TextureFormat] {
  let out : Array[@gpu.TextureFormat] = []
  let count = js_seq_len(v)
  for i in 0..<count {
    let raw = js_seq_get(v, i).as_string()
    match @gpu.TextureFormat::of_string(raw) {
      Some(f) => out.push(f)
      None => ()
    }
  }
  out
}

///|
fn surface_config_info_from_js(
  v : @mjs.JsValue,
  device_id : Int32,
) -> @gpu.SurfaceConfigurationInfo? {
  if v.is_nullish() {
    None
  } else {
    let format = match
      @gpu.TextureFormat::of_string(js_prop(v, "format").as_string()) {
      Some(f) => f
      None => @gpu.TextureFormat::Bgra8Unorm
    }
    let alpha_mode = match
      @gpu.CanvasAlphaMode::of_string(js_prop(v, "alphaMode").as_string()) {
      Some(m) => m
      None => @gpu.CanvasAlphaMode::Premultiplied
    }
    let color_space = match
      @gpu.ColorSpace::of_string(js_prop(v, "colorSpace").as_string()) {
      Some(cs) => cs
      None => @gpu.ColorSpace::Srgb
    }
    let tone_mapping = match
      @gpu.CanvasToneMappingMode::of_string(
        js_prop(js_prop(v, "toneMapping"), "mode").as_string(),
      ) {
      Some(tm) => Some(tm)
      None => None
    }
    Some(@gpu.SurfaceConfigurationInfo::{
      device_id,
      format,
      usage: js_prop(v, "usage").as_int(),
      alpha_mode,
      view_formats: texture_formats_from_js(js_prop(v, "viewFormats")),
      color_space,
      tone_mapping,
    })
  }
}

///|
fn read_opt_limit(obj : @mjs.JsValue, key : String) -> Int64? {
  let v = js_prop(obj, key)
  if v.is_nullish() {
    None
  } else {
    Some(v.as_double().to_int64())
  }
}

///|
fn[T] js_array_of(items : Array[T], f : (T) -> @mjs.JsValue) -> @mjs.JsValue {
  let fixed = FixedArray::makei(items.length(), fn(i) { f(items[i]) })
  @mjs.JsValue::from_fixed_array(fixed)
}

///|
fn set_str(o : @mjs.JsValue, key : String, v : String) -> Unit {
  @mjs.JsValue::set(o, key, @mjs.JsValue::from_string(v))
}

///|
fn set_i32(o : @mjs.JsValue, key : String, v : Int32) -> Unit {
  @mjs.JsValue::set(o, key, @mjs.JsValue::from_int(v))
}

///|
/// Unsigned 32-bit value (`GPUSize32` / `GPUFlagsConstant` / `GPUSampleMask` /
/// `GPUStencilValue`) emitted without a negative JS sign extension, so
/// defaults such as `0xffffffff` reach WebIDL `unsigned long` as 4294967295.
fn set_u32(o : @mjs.JsValue, key : String, v : Int32) -> Unit {
  @mjs.JsValue::set(
    o,
    key,
    @mjs.JsValue::from_double((v.to_int64() & 0xffffffffL).to_double()),
  )
}

///|
fn set_i64(o : @mjs.JsValue, key : String, v : Int64) -> Unit {
  @mjs.JsValue::set(o, key, int64_to_js(v))
}

///|
fn set_f64(o : @mjs.JsValue, key : String, v : Double) -> Unit {
  @mjs.JsValue::set(o, key, @mjs.JsValue::from_double(v))
}

///|
fn set_bool(o : @mjs.JsValue, key : String, v : Bool) -> Unit {
  @mjs.JsValue::set(o, key, @mjs.JsValue::from_bool(v))
}

///|
fn set_val(o : @mjs.JsValue, key : String, v : @mjs.JsValue) -> Unit {
  @mjs.JsValue::set(o, key, v)
}

///|
fn set_if_some(o : @mjs.JsValue, key : String, v : @mjs.JsValue?) -> Unit {
  match v {
    Some(x) => @mjs.JsValue::set(o, key, x)
    None => ()
  }
}

///|
/// Builds a JS array preserving nullable slots as `null` (`None` -> `null`).
fn[T] js_nullable_array(
  items : Array[T?],
  f : (T) -> @mjs.JsValue,
) -> @mjs.JsValue {
  let fixed = FixedArray::makei(items.length(), fn(i) {
    match items[i] {
      Some(x) => f(x)
      None => @mjs.JsValue::null()
    }
  })
  @mjs.JsValue::from_fixed_array(fixed)
}

///|
fn read_limit(obj : @mjs.JsValue, key : String) -> Int64 {
  js_prop(obj, key).as_double().to_int64()
}

///|
fn limits_from_js(v : @mjs.JsValue) -> @gpu.GpuLimits {
  {
    max_texture_dimension1d: read_limit(v, "maxTextureDimension1D"),
    max_texture_dimension2d: read_limit(v, "maxTextureDimension2D"),
    max_texture_dimension3d: read_limit(v, "maxTextureDimension3D"),
    max_texture_array_layers: read_limit(v, "maxTextureArrayLayers"),
    max_bind_groups: read_limit(v, "maxBindGroups"),
    max_bind_groups_plus_vertex_buffers: read_limit(
      v, "maxBindGroupsPlusVertexBuffers",
    ),
    max_bindings_per_bind_group: read_limit(v, "maxBindingsPerBindGroup"),
    max_dynamic_uniform_buffers_per_pipeline_layout: read_limit(
      v, "maxDynamicUniformBuffersPerPipelineLayout",
    ),
    max_dynamic_storage_buffers_per_pipeline_layout: read_limit(
      v, "maxDynamicStorageBuffersPerPipelineLayout",
    ),
    max_sampled_textures_per_shader_stage: read_limit(
      v, "maxSampledTexturesPerShaderStage",
    ),
    max_samplers_per_shader_stage: read_limit(v, "maxSamplersPerShaderStage"),
    max_storage_buffers_per_shader_stage: read_limit(
      v, "maxStorageBuffersPerShaderStage",
    ),
    max_storage_textures_per_shader_stage: read_limit(
      v, "maxStorageTexturesPerShaderStage",
    ),
    max_uniform_buffers_per_shader_stage: read_limit(
      v, "maxUniformBuffersPerShaderStage",
    ),
    max_uniform_buffer_binding_size: read_limit(
      v, "maxUniformBufferBindingSize",
    ),
    max_storage_buffer_binding_size: read_limit(
      v, "maxStorageBufferBindingSize",
    ),
    min_uniform_buffer_offset_alignment: read_limit(
      v, "minUniformBufferOffsetAlignment",
    ),
    min_storage_buffer_offset_alignment: read_limit(
      v, "minStorageBufferOffsetAlignment",
    ),
    max_vertex_buffers: read_limit(v, "maxVertexBuffers"),
    max_buffer_size: read_limit(v, "maxBufferSize"),
    max_vertex_attributes: read_limit(v, "maxVertexAttributes"),
    max_vertex_buffer_array_stride: read_limit(v, "maxVertexBufferArrayStride"),
    max_inter_stage_shader_variables: read_limit(
      v, "maxInterStageShaderVariables",
    ),
    max_color_attachments: read_limit(v, "maxColorAttachments"),
    max_color_attachment_bytes_per_sample: read_limit(
      v, "maxColorAttachmentBytesPerSample",
    ),
    max_compute_workgroup_storage_size: read_limit(
      v, "maxComputeWorkgroupStorageSize",
    ),
    max_compute_invocations_per_workgroup: read_limit(
      v, "maxComputeInvocationsPerWorkgroup",
    ),
    max_compute_workgroup_size_x: read_limit(v, "maxComputeWorkgroupSizeX"),
    max_compute_workgroup_size_y: read_limit(v, "maxComputeWorkgroupSizeY"),
    max_compute_workgroup_size_z: read_limit(v, "maxComputeWorkgroupSizeZ"),
    max_compute_workgroups_per_dimension: read_limit(
      v, "maxComputeWorkgroupsPerDimension",
    ),
    max_immediate_size: read_limit(v, "maxImmediateSize"),
    max_storage_buffers_in_vertex_stage: read_opt_limit(
      v, "maxStorageBuffersInVertexStage",
    ),
    max_storage_buffers_in_fragment_stage: read_opt_limit(
      v, "maxStorageBuffersInFragmentStage",
    ),
    max_storage_textures_in_vertex_stage: read_opt_limit(
      v, "maxStorageTexturesInVertexStage",
    ),
    max_storage_textures_in_fragment_stage: read_opt_limit(
      v, "maxStorageTexturesInFragmentStage",
    ),
  }
}
