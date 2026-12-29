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
fn features_from_js(value : @mjs.JsValue) -> @gpu.GpuFeatures {
  let text = js_collect_names(value)
  let mut bits = 0L
  for part in text.split(",") {
    bits = bits | @gpu.feature_bits_of_name(part.to_owned())
  }
  @gpu.GpuFeatures::from_bits(bits)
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
  }
}
