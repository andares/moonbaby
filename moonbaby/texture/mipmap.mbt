// GPU mipmap chain generation via render-pass blit (mirrors upstream
// src/texture/generate-mipmaps.ts and mip-count.ts).

///|
/// Full mip chain length for a `width × height` texture:
/// `floor(log2(max(width, height))) + 1`.
pub fn mip_level_count(width : Int32, height : Int32) -> Int32 {
  let max_dim = if width > height { width } else { height }
  let mut levels = 1
  let mut size = max_dim
  while size > 1 {
    size = size / 2
    levels += 1
  }
  levels
}

///|
let mip_blit_wgsl : String =
  #|@group(0) @binding(0) var t: texture_2d<f32>;
  #|@group(0) @binding(1) var s: sampler;
  #|struct V { @builtin(position) p: vec4<f32>, @location(0) u: vec2<f32>, }
  #|@vertex fn vs(@builtin(vertex_index) i: u32) -> V {
  #|  let p = array<vec2<f32>, 3>(vec2<f32>(-1.0, -1.0), vec2<f32>(3.0, -1.0), vec2<f32>(-1.0, 3.0))[i];
  #|  return V(vec4<f32>(p, 0.0, 1.0), p * vec2<f32>(0.5, -0.5) + 0.5);
  #|}
  #|@fragment fn fs(v: V) -> @location(0) vec4<f32> {
  #|  return textureSample(t, s, v.u);
  #|}

///|
/// Generates the full mip chain of `texture` in place with a fullscreen blit
/// from each level into the next. The texture must have been created with
/// `TEXTURE_USAGE_RENDER_ATTACHMENT` and `mip_level_count > 1`; otherwise this
/// is a no-op.
pub fn generate_mipmaps(
  device : @gpu.Device,
  texture : @gpu.Texture,
  format : @gpu.TextureFormat,
  face? : Int32,
) -> Unit {
  let levels = texture.mip_level_count()
  if levels <= 1 {
    return
  }
  let queue = device.queue()
  let shader_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(mip_blit_wgsl, label="mipmap-blit"),
  )
  let bind_group_layout = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new(
      [
        @gpu.BindGroupLayoutEntry::{
          binding: 0,
          visibility: @gpu.SHADER_STAGE_FRAGMENT,
          resource: @gpu.BindGroupLayoutEntryResource::Texture(
            @gpu.TextureBindingLayout::default(),
          ),
        },
        @gpu.BindGroupLayoutEntry::{
          binding: 1,
          visibility: @gpu.SHADER_STAGE_FRAGMENT,
          resource: @gpu.BindGroupLayoutEntryResource::Sampler(
            @gpu.SamplerBindingLayout::default(),
          ),
        },
      ],
      label="mipmap-blit",
    ),
  )
  let pipeline_layout = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new(
      [Some(bind_group_layout)],
      label="mipmap-blit",
    ),
  )
  let pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "mipmap-blit",
    layout: Some(pipeline_layout),
    vertex: @gpu.VertexState::{
      shader_module,
      entry_point: Some("vs"),
      buffers: [],
      constants: [],
    },
    primitive: @gpu.PrimitiveState::default(),
    depth_stencil: None,
    multisample: @gpu.MultisampleState::default(),
    fragment: Some(@gpu.FragmentState::{
      shader_module,
      entry_point: Some("fs"),
      targets: [Some(@gpu.ColorTargetState::new(format))],
      constants: [],
    }),
  })
  let sampler = get_or_create_sampler(device, descriptor=@gpu.SamplerDescriptor::{
    label: "mipmap-blit",
    address_mode_u: @gpu.AddressMode::ClampToEdge,
    address_mode_v: @gpu.AddressMode::ClampToEdge,
    address_mode_w: @gpu.AddressMode::ClampToEdge,
    mag_filter: @gpu.FilterMode::Linear,
    min_filter: @gpu.FilterMode::Linear,
    mipmap_filter: @gpu.MipmapFilterMode::Linear,
    lod_min_clamp: 0.0,
    lod_max_clamp: 32.0,
    max_anisotropy: 1,
    compare: None,
  })
  let encoder = device.create_command_encoder()
  let views : Array[@gpu.TextureView] = []
  let bind_groups : Array[@gpu.BindGroup] = []
  let view_dim = match face {
    Some(_) => Some(@gpu.TextureViewDimension::D2D)
    None => None
  }
  let base_layer = face.unwrap_or(0)
  let layer_count = match face {
    Some(_) => Some(1)
    None => None
  }
  for mip in 1..<levels {
    let src_view = texture.create_view(descriptor=@gpu.TextureViewDescriptor::{
      label: "mipmap-blit-src",
      format: None,
      dimension: view_dim,
      aspect: @gpu.TextureAspect::All,
      base_mip_level: mip - 1,
      mip_level_count: Some(1),
      base_array_layer: base_layer,
      array_layer_count: layer_count,
      usage: None,
      swizzle: None,
    })
    let dst_view = texture.create_view(descriptor=@gpu.TextureViewDescriptor::{
      label: "mipmap-blit-dst",
      format: None,
      dimension: view_dim,
      aspect: @gpu.TextureAspect::All,
      base_mip_level: mip,
      mip_level_count: Some(1),
      base_array_layer: base_layer,
      array_layer_count: layer_count,
      usage: None,
      swizzle: None,
    })
    views.push(src_view)
    views.push(dst_view)
    let bind_group = device.create_bind_group(@gpu.BindGroupDescriptor::{
      label: "mipmap-blit",
      layout: bind_group_layout,
      entries: [
        @gpu.BindGroupEntry::{
          binding: 0,
          resource: @gpu.BindingResource::TextureView(src_view),
        },
        @gpu.BindGroupEntry::{
          binding: 1,
          resource: @gpu.BindingResource::Sampler(sampler),
        },
      ],
    })
    bind_groups.push(bind_group)
    let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
      label: "mipmap-blit",
      color_attachments: [
        Some(@gpu.RenderPassColorAttachment::{
          view: dst_view,
          resolve_target: None,
          clear_value: @gpu.Color::new(0.0, 0.0, 0.0, a=0.0),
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
    pass.set_pipeline(pipeline)
    pass.set_bind_group(0, Some(bind_group))
    pass.draw(3)
    pass.end()
  }
  let command_buffer = encoder.finish()
  queue.submit([command_buffer])
  command_buffer.release()
  encoder.release()
  for bind_group in bind_groups {
    bind_group.release()
  }
  for view in views {
    view.release()
  }
  pipeline.release()
  pipeline_layout.release()
  bind_group_layout.release()
  shader_module.release()
}
