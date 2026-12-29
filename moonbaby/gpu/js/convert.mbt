// Handwritten field-level helpers called by the generated WebGPU descriptor
// converters (generated_webgpu_descriptors.mbt). Full descriptor and pipeline
// stage objects are generated; only closed resource enums and small JS wrapper
// shapes remain here.

///|
fn js_constants(constants : Array[@gpu.ConstantEntry]) -> @mjs.JsValue {
  let o = @mjs.JsValue::object()
  for c in constants {
    set_f64(o, c.key, c.value)
  }
  o
}

///|
fn set_bind_group_layout_resource_fields(
  o : @mjs.JsValue,
  resource : @gpu.BindGroupLayoutEntryResource,
) -> Unit {
  match resource {
    Buffer(layout) => set_val(o, "buffer", js_buffer_binding_layout(layout))
    Sampler(layout) => set_val(o, "sampler", js_sampler_binding_layout(layout))
    Texture(layout) => set_val(o, "texture", js_texture_binding_layout(layout))
    StorageTexture(layout) =>
      set_val(o, "storageTexture", js_storage_texture_binding_layout(layout))
    ExternalTexture => set_val(o, "externalTexture", @mjs.JsValue::object())
  }
}

///|
fn js_binding_resource(
  self : JsBackend,
  resource : @gpu.BindingResource,
) -> @mjs.JsValue {
  match resource {
    Buffer(binding) => js_buffer_binding(self, binding)
    Sampler(sampler) => self.lookup(sampler.id)
    TextureView(view) => self.lookup(view.id)
    ExternalTexture(texture) => self.lookup(texture.id)
  }
}

///|
fn opt_queue_descriptor(label : String?) -> @mjs.JsValue? {
  map_opt(label, fn(l : String) {
    let q = @mjs.JsValue::object()
    set_str(q, "label", l)
    q
  })
}

///|
fn opt_tone_mapping_object(mode : @gpu.CanvasToneMappingMode?) -> @mjs.JsValue? {
  map_opt(mode, fn(m : @gpu.CanvasToneMappingMode) {
    let tm = @mjs.JsValue::object()
    set_str(tm, "mode", m.to_string())
    tm
  })
}
