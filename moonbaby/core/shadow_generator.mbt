// Shadow generators (non-CSM): configuration, resources and public factories.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/shadow/{shadow-generator,shadow-base,esm-directional-shadow-generator,
// pcf-directional-shadow-generator,pcf-spotlight-shadow-generator,
// pcf-point-light-shadow-generator}.ts

///|
/// Internal shadow technique discriminator.
#derive(Eq)
pub(all) enum ShadowKind {
  Esm
  Pcf
  Omni
}

///|
pub(all) enum PcfFilteringQuality {
  Low
  Medium
  High
}

///|
fn PcfFilteringQuality::kernel_size(self : PcfFilteringQuality) -> Int32 {
  match self {
    Low => 1
    Medium => 3
    High => 5
  }
}

///|
pub(all) struct EsmDirectionalShadowGeneratorConfig {
  map_size : Int32?
  depth_scale : Double?
  bias : Double?
  blur_kernel : Double?
  blur_scale : Double?
  darkness : Double?
  frustum_edge_falloff : Double?
  ortho_min_z : Double?
  ortho_max_z : Double?
  force_refresh_every_frame : Bool?
}

///|
pub fn EsmDirectionalShadowGeneratorConfig::new(
  map_size? : Int32,
  depth_scale? : Double,
  bias? : Double,
  blur_kernel? : Double,
  blur_scale? : Double,
  darkness? : Double,
  frustum_edge_falloff? : Double,
  ortho_min_z? : Double,
  ortho_max_z? : Double,
  force_refresh_every_frame? : Bool,
) -> EsmDirectionalShadowGeneratorConfig {
  {
    map_size,
    depth_scale,
    bias,
    blur_kernel,
    blur_scale,
    darkness,
    frustum_edge_falloff,
    ortho_min_z,
    ortho_max_z,
    force_refresh_every_frame,
  }
}

///|
pub(all) struct PcfDirectionalShadowGeneratorConfig {
  map_size : Int32?
  bias : Double?
  darkness : Double?
  normal_bias : Double?
  ortho_min_z : Double?
  ortho_max_z : Double?
  force_refresh_every_frame : Bool?
}

///|
pub fn PcfDirectionalShadowGeneratorConfig::new(
  map_size? : Int32,
  bias? : Double,
  darkness? : Double,
  normal_bias? : Double,
  ortho_min_z? : Double,
  ortho_max_z? : Double,
  force_refresh_every_frame? : Bool,
) -> PcfDirectionalShadowGeneratorConfig {
  {
    map_size,
    bias,
    darkness,
    normal_bias,
    ortho_min_z,
    ortho_max_z,
    force_refresh_every_frame,
  }
}

///|
pub(all) struct PcfSpotlightShadowGeneratorConfig {
  map_size : Int32?
  bias : Double?
  darkness : Double?
  normal_bias : Double?
  near : Double?
  far : Double?
  force_refresh_every_frame : Bool?
}

///|
pub fn PcfSpotlightShadowGeneratorConfig::new(
  map_size? : Int32,
  bias? : Double,
  darkness? : Double,
  normal_bias? : Double,
  near? : Double,
  far? : Double,
  force_refresh_every_frame? : Bool,
) -> PcfSpotlightShadowGeneratorConfig {
  {
    map_size,
    bias,
    darkness,
    normal_bias,
    near,
    far,
    force_refresh_every_frame,
  }
}

///|
pub(all) struct PcfPointLightShadowGeneratorConfig {
  map_size : Int32?
  bias : Double?
  darkness : Double?
  filtering_quality : PcfFilteringQuality?
  near : Double?
  far : Double?
  force_refresh_every_frame : Bool?
}

///|
pub fn PcfPointLightShadowGeneratorConfig::new(
  map_size? : Int32,
  bias? : Double,
  darkness? : Double,
  filtering_quality? : PcfFilteringQuality,
  near? : Double,
  far? : Double,
  force_refresh_every_frame? : Bool,
) -> PcfPointLightShadowGeneratorConfig {
  {
    map_size,
    bias,
    darkness,
    filtering_quality,
    near,
    far,
    force_refresh_every_frame,
  }
}

///|
/// Runtime state of a directional/spot/point shadow generator.
pub struct ShadowGenerator {
  id : Int32
  kind : ShadowKind
  engine : EngineContext
  light : Light
  mut map_size : Int32
  mut bias : Double
  mut darkness : Double
  mut depth_scale : Double
  mut blur_kernel : Double
  mut blur_scale : Double
  mut frustum_edge_falloff : Double
  mut ortho_min_z : Double
  mut ortho_max_z : Double
  mut near : Double
  mut far : Double
  mut force_refresh_every_frame : Bool
  mut skeleton_shadows_enabled : Bool
  mut morph_target_shadows_enabled : Bool
  mut filtering_quality : PcfFilteringQuality
  mut enabled : Bool
  mut depth_texture : @gpu.Texture?
  mut depth_view : @gpu.TextureView?
  mut depth_sampler : @gpu.Sampler?
  mut shadow_params_ubo : @gpu.Buffer?
  mut shadow_ubo : @gpu.Buffer?
  mut light_matrix : FixedArray[Double]
  mut depth_values : FixedArray[Double]
  mut shadows_info : FixedArray[Double]
  mut version : Int32
  mut casters : Array[Mesh]
  mut caster_generation : Int32
  mut ready : Bool
  mut failed : Bool
  mut last_error : MoonbabyError?
  mut ready_waiters : Array[(Int32, () -> Unit, (MoonbabyError) -> Unit)]
  mut task_version : Int32
  // ESM resources
  mut esm_texture : @gpu.Texture?
  mut esm_view : @gpu.TextureView?
  mut esm_depth_texture : @gpu.Texture?
  mut esm_depth_view : @gpu.TextureView?
  mut blur_h_texture : @gpu.Texture?
  mut blur_h_view : @gpu.TextureView?
  mut blur_v_texture : @gpu.Texture?
  mut blur_v_view : @gpu.TextureView?
  mut blur_sampler : @gpu.Sampler?
  mut blur_h_ubo : @gpu.Buffer?
  mut blur_v_ubo : @gpu.Buffer?
  mut blur_bgl : @gpu.BindGroupLayout?
  mut blur_pipeline_layout : @gpu.PipelineLayout?
  mut blur_pipeline : @gpu.RenderPipeline?
  mut blur_h_bg : @gpu.BindGroup?
  mut blur_v_bg : @gpu.BindGroup?
  // Omni face views and matrices
  mut omni_face_views : Array[@gpu.TextureView]
  mut omni_face_projections : FixedArray[Double]
  mut omni_light_views : FixedArray[Double]
  // Serialized last-render dirty tracking
  mut last_caster_version : Int32
  mut last_light_version : Int32
  mut last_visibility_version : Int32
  mut needs_render : Bool
  mut resources_disposed : Bool
  mut task_state : ShadowGeneratorTaskState?
}

///|
fn shadow_sampler_descriptor(compare : Bool) -> @gpu.SamplerDescriptor {
  {
    label: if compare {
      "shadow-compare"
    } else {
      "shadow-linear"
    },
    address_mode_u: @gpu.AddressMode::ClampToEdge,
    address_mode_v: @gpu.AddressMode::ClampToEdge,
    address_mode_w: @gpu.AddressMode::ClampToEdge,
    mag_filter: @gpu.FilterMode::Linear,
    min_filter: @gpu.FilterMode::Linear,
    mipmap_filter: @gpu.MipmapFilterMode::Nearest,
    lod_min_clamp: 0.0,
    lod_max_clamp: 32.0,
    max_anisotropy: 1,
    compare: if compare {
      Some(@gpu.CompareFunction::Less)
    } else {
      None
    },
  }
}

///|
fn shadow_uniform_buffer(
  device : @gpu.Device,
  bytes : Int32,
  label : String,
) -> @gpu.Buffer {
  device.create_buffer(
    @gpu.BufferDescriptor::new(
      bytes.to_int64(),
      @gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
}

///|
fn write_shadow_params_ubo(sg : ShadowGenerator) -> Unit {
  let data = FixedArray::make(8, 0.0)
  data[0] = sg.bias
  data[2] = if sg.kind == Omni || sg.kind == Pcf {
    1.0 / sg.map_size.to_double()
  } else {
    sg.depth_scale
  }
  data[5] = 1.0
  let buffer = @buffer.Buffer::Buffer(capacity=32)
  for v in data {
    buffer.write_float_le(@float.Float::from_double(v))
  }
  sg.engine.device
  .queue()
  .write_buffer(sg.shadow_params_ubo.unwrap(), 0L, buffer.to_bytes())
}

///|
fn write_shadow_ubo(sg : ShadowGenerator) -> Unit {
  let data = FixedArray::make(24, 0.0)
  for i in 0..<16 {
    data[i] = sg.light_matrix[i]
  }
  data[16] = sg.depth_values[0]
  data[17] = sg.depth_values[1]
  data[20] = sg.shadows_info[0]
  data[21] = sg.shadows_info[1]
  data[22] = sg.shadows_info[2]
  data[23] = sg.shadows_info[3]
  let buffer = @buffer.Buffer::Buffer(capacity=96)
  for v in data {
    buffer.write_float_le(@float.Float::from_double(v))
  }
  sg.engine.device
  .queue()
  .write_buffer(sg.shadow_ubo.unwrap(), 0L, buffer.to_bytes())
}

///|
fn shadow_texture_dimension(kind : ShadowKind) -> @gpu.TextureFormat {
  match kind {
    Esm => @gpu.TextureFormat::Rgba16Float
    _ => @gpu.TextureFormat::Depth32Float
  }
}

///|
fn create_shadow_texture_view(
  texture : @gpu.Texture,
  kind : ShadowKind,
) -> @gpu.TextureView {
  match kind {
    Omni =>
      texture.create_view(descriptor=@gpu.TextureViewDescriptor::{
        label: "shadow-depth-array",
        format: None,
        dimension: Some(@gpu.TextureViewDimension::D2DArray),
        aspect: @gpu.TextureAspect::All,
        base_mip_level: 0,
        mip_level_count: None,
        base_array_layer: 0,
        array_layer_count: None,
        usage: None,
        swizzle: None,
      })
    _ => texture.create_view()
  }
}

///|
fn init_shadow_generator_resources(sg : ShadowGenerator) -> Unit {
  let device = sg.engine.device
  let queue = device.queue()
  let size = sg.map_size
  let depth_usage = @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT |
    @gpu.TEXTURE_USAGE_TEXTURE_BINDING
  let depth_tex = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(
        size,
        size,
        depth_or_array_layers=if sg.kind == Omni { 6 } else { 1 },
      ),
      @gpu.TextureFormat::Depth32Float,
      depth_usage,
      label="shadow-pcf-depth",
    ),
  )
  sg.shadow_params_ubo = Some(
    shadow_uniform_buffer(device, 32, "shadow-params"),
  )
  sg.shadow_ubo = Some(shadow_uniform_buffer(device, 96, "shadow-receiver"))
  match sg.kind {
    Pcf => {
      sg.depth_texture = Some(depth_tex)
      sg.depth_view = Some(create_shadow_texture_view(depth_tex, Pcf))
      sg.depth_sampler = Some(
        device.create_sampler(descriptor=shadow_sampler_descriptor(true)),
      )
    }
    Omni => {
      sg.depth_texture = Some(depth_tex)
      sg.depth_view = Some(create_shadow_texture_view(depth_tex, Omni))
      let views : Array[@gpu.TextureView] = []
      for face in 0..<6 {
        views.push(
          depth_tex.create_view(descriptor=@gpu.TextureViewDescriptor::{
            label: "shadow-omni-face",
            format: None,
            dimension: Some(@gpu.TextureViewDimension::D2D),
            aspect: @gpu.TextureAspect::All,
            base_mip_level: 0,
            mip_level_count: None,
            base_array_layer: face,
            array_layer_count: Some(1),
            usage: None,
            swizzle: None,
          }),
        )
      }
      sg.omni_face_views = views
      sg.depth_sampler = Some(
        device.create_sampler(descriptor=shadow_sampler_descriptor(true)),
      )
    }
    Esm => {
      let color_usage = @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT |
        @gpu.TEXTURE_USAGE_TEXTURE_BINDING
      let esm = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(size, size),
          @gpu.TextureFormat::Rgba16Float,
          color_usage,
          label="shadow-esm",
        ),
      )
      sg.esm_texture = Some(esm)
      sg.esm_view = Some(esm.create_view())
      sg.esm_depth_texture = Some(depth_tex)
      sg.esm_depth_view = Some(depth_tex.create_view())
      // Upstream keeps blurSize fractional for the texel delta even though
      // the actual GPU texture extent is an integer.
      let blur_extent = size.to_double() / sg.blur_scale
      let raw_blur_size = blur_extent.to_int()
      let blur_size = if raw_blur_size < 1 { 1 } else { raw_blur_size }
      let blur_h = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(blur_size, blur_size),
          @gpu.TextureFormat::Rgba16Float,
          color_usage,
          label="shadow-esm-blur-h",
        ),
      )
      let blur_v = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(blur_size, blur_size),
          @gpu.TextureFormat::Rgba16Float,
          color_usage,
          label="shadow-esm-blur-v",
        ),
      )
      sg.blur_h_texture = Some(blur_h)
      sg.blur_h_view = Some(blur_h.create_view())
      sg.blur_v_texture = Some(blur_v)
      sg.blur_v_view = Some(blur_v.create_view())
      sg.depth_texture = Some(blur_v)
      sg.depth_view = Some(sg.blur_v_view.unwrap())
      let sampler = @texture.get_or_create_sampler(
        device,
        descriptor=shadow_sampler_descriptor(false),
      )
      sg.depth_sampler = Some(sampler)
      sg.blur_sampler = Some(sampler)
      let bgl = device.create_bind_group_layout(
        @gpu.BindGroupLayoutDescriptor::new(
          [
            @gpu.BindGroupLayoutEntry::{
              binding: 0,
              visibility: @gpu.SHADER_STAGE_VERTEX | @gpu.SHADER_STAGE_FRAGMENT,
              resource: @gpu.BindGroupLayoutEntryResource::Buffer(
                @gpu.BufferBindingLayout::default(),
              ),
            },
            @gpu.BindGroupLayoutEntry::{
              binding: 1,
              visibility: @gpu.SHADER_STAGE_FRAGMENT,
              resource: @gpu.BindGroupLayoutEntryResource::Texture(@gpu.TextureBindingLayout::{
                sample_type: @gpu.TextureSampleType::Float,
                view_dimension: @gpu.TextureViewDimension::D2D,
                multisampled: false,
              }),
            },
            @gpu.BindGroupLayoutEntry::{
              binding: 2,
              visibility: @gpu.SHADER_STAGE_FRAGMENT,
              resource: @gpu.BindGroupLayoutEntryResource::Sampler(@gpu.SamplerBindingLayout::{
                type_: @gpu.SamplerBindingType::Filtering,
              }),
            },
          ],
          label="shadow-blur",
        ),
      )
      let layout = device.create_pipeline_layout(
        @gpu.PipelineLayoutDescriptor::new([Some(bgl)], label="shadow-blur"),
      )
      let vs = device.create_shader_module(
        @gpu.ShaderModuleDescriptor::new(
          shadow_blur_vertex_wgsl,
          label="shadow-blur-vs",
        ),
      )
      let fs = device.create_shader_module(
        @gpu.ShaderModuleDescriptor::new(
          shadow_blur_fragment_wgsl(sg.blur_kernel),
          label="shadow-blur-fs",
        ),
      )
      let pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
        label: "shadow-blur",
        layout: Some(layout),
        vertex: @gpu.VertexState::{
          shader_module: vs,
          entry_point: Some("main"),
          buffers: [],
          constants: [],
        },
        primitive: @gpu.PrimitiveState::{
          topology: @gpu.PrimitiveTopology::TriangleList,
          strip_index_format: None,
          front_face: @gpu.FrontFace::Ccw,
          cull_mode: @gpu.CullMode::None,
          unclipped_depth: false,
        },
        depth_stencil: None,
        multisample: @gpu.MultisampleState::{
          count: 1,
          mask: 0xffffffff,
          alpha_to_coverage_enabled: false,
        },
        fragment: Some(@gpu.FragmentState::{
          shader_module: fs,
          entry_point: Some("main"),
          targets: [
            Some(@gpu.ColorTargetState::{
              format: @gpu.TextureFormat::Rgba16Float,
              blend: None,
              write_mask: @gpu.COLOR_WRITE_ALL,
            }),
          ],
          constants: [],
        }),
      })
      vs.release()
      fs.release()
      sg.blur_bgl = Some(bgl)
      sg.blur_pipeline_layout = Some(layout)
      sg.blur_pipeline = Some(pipeline)
      let h_ubo = shadow_uniform_buffer(device, 16, "shadow-blur-h")
      let v_ubo = shadow_uniform_buffer(device, 16, "shadow-blur-v")
      let h_data = FixedArray::make(4, 0.0)
      h_data[0] = 1.0 / blur_extent
      let v_data = FixedArray::make(4, 0.0)
      v_data[1] = 1.0 / blur_extent
      let h_bytes = @buffer.Buffer::Buffer(capacity=16)
      for v in h_data {
        h_bytes.write_float_le(@float.Float::from_double(v))
      }
      let v_bytes = @buffer.Buffer::Buffer(capacity=16)
      for v in v_data {
        v_bytes.write_float_le(@float.Float::from_double(v))
      }
      queue.write_buffer(h_ubo, 0L, h_bytes.to_bytes())
      queue.write_buffer(v_ubo, 0L, v_bytes.to_bytes())
      sg.blur_h_ubo = Some(h_ubo)
      sg.blur_v_ubo = Some(v_ubo)
      sg.blur_h_bg = Some(
        device.create_bind_group(@gpu.BindGroupDescriptor::{
          label: "shadow-blur-h",
          layout: bgl,
          entries: [
            @gpu.BindGroupEntry::{
              binding: 0,
              resource: @gpu.BindingResource::Buffer(
                @gpu.BufferBinding::new(h_ubo),
              ),
            },
            @gpu.BindGroupEntry::{
              binding: 1,
              resource: @gpu.BindingResource::TextureView(sg.esm_view.unwrap()),
            },
            @gpu.BindGroupEntry::{
              binding: 2,
              resource: @gpu.BindingResource::Sampler(sampler),
            },
          ],
        }),
      )
      sg.blur_v_bg = Some(
        device.create_bind_group(@gpu.BindGroupDescriptor::{
          label: "shadow-blur-v",
          layout: bgl,
          entries: [
            @gpu.BindGroupEntry::{
              binding: 0,
              resource: @gpu.BindingResource::Buffer(
                @gpu.BufferBinding::new(v_ubo),
              ),
            },
            @gpu.BindGroupEntry::{
              binding: 1,
              resource: @gpu.BindingResource::TextureView(
                sg.blur_h_view.unwrap(),
              ),
            },
            @gpu.BindGroupEntry::{
              binding: 2,
              resource: @gpu.BindingResource::Sampler(sampler),
            },
          ],
        }),
      )
    }
  }
  let _ = shadow_texture_dimension
  write_shadow_params_ubo(sg)
  write_shadow_ubo(sg)
}

///|
pub fn create_esm_directional_shadow_generator(
  engine : EngineContext,
  light : DirectionalLight,
  cfg? : EsmDirectionalShadowGeneratorConfig,
) -> ShadowGenerator {
  let c = match cfg {
    Some(v) => v
    None => EsmDirectionalShadowGeneratorConfig::new()
  }
  let sg = ShadowGenerator::{
    id: next_entity_id(),
    kind: Esm,
    engine,
    light: Light::Directional(light),
    map_size: c.map_size.unwrap_or(1024),
    bias: c.bias.unwrap_or(0.00005),
    darkness: c.darkness.unwrap_or(0.0),
    depth_scale: c.depth_scale.unwrap_or(50.0),
    blur_kernel: c.blur_kernel.unwrap_or(1.0),
    blur_scale: c.blur_scale.unwrap_or(2.0),
    frustum_edge_falloff: c.frustum_edge_falloff.unwrap_or(0.0),
    ortho_min_z: c.ortho_min_z.unwrap_or(1.0),
    ortho_max_z: c.ortho_max_z.unwrap_or(10000.0),
    near: 1.0,
    far: 10000.0,
    force_refresh_every_frame: c.force_refresh_every_frame.unwrap_or(false),
    filtering_quality: High,
    enabled: true,
    depth_texture: None,
    depth_view: None,
    depth_sampler: None,
    shadow_params_ubo: None,
    shadow_ubo: None,
    light_matrix: FixedArray::make(16, 0.0),
    depth_values: FixedArray::make(4, 0.0),
    shadows_info: FixedArray::make(4, 0.0),
    version: 0,
    casters: [],
    caster_generation: 0,
    ready: true,
    failed: false,
    last_error: None,
    ready_waiters: [],
    task_version: 0,
    esm_texture: None,
    esm_view: None,
    esm_depth_texture: None,
    esm_depth_view: None,
    blur_h_texture: None,
    blur_h_view: None,
    blur_v_texture: None,
    blur_v_view: None,
    blur_sampler: None,
    blur_h_ubo: None,
    blur_v_ubo: None,
    blur_bgl: None,
    blur_pipeline_layout: None,
    blur_pipeline: None,
    blur_h_bg: None,
    blur_v_bg: None,
    omni_face_views: [],
    omni_face_projections: FixedArray::make(16, 0.0),
    omni_light_views: FixedArray::make(16, 0.0),
    last_caster_version: -1,
    last_light_version: -1,
    last_visibility_version: -1,
    skeleton_shadows_enabled: false,
    morph_target_shadows_enabled: false,
    needs_render: true,
    resources_disposed: false,
    task_state: None,
  }
  sg.depth_values[0] = 0.0
  sg.depth_values[1] = 1.0
  sg.shadows_info[0] = sg.darkness
  sg.shadows_info[1] = 0.0
  sg.shadows_info[2] = sg.depth_scale
  sg.shadows_info[3] = sg.frustum_edge_falloff
  init_shadow_generator_resources(sg)
  sg
}

///|
pub fn create_pcf_directional_shadow_generator(
  engine : EngineContext,
  light : DirectionalLight,
  cfg? : PcfDirectionalShadowGeneratorConfig,
) -> ShadowGenerator {
  let c = match cfg {
    Some(v) => v
    None => PcfDirectionalShadowGeneratorConfig::new()
  }
  let sg = make_pcf_generator(
    engine,
    Light::Directional(light),
    c.map_size.unwrap_or(1024),
    c.bias.unwrap_or(0.00005),
    c.darkness.unwrap_or(0.0),
    c.ortho_min_z.unwrap_or(1.0),
    c.ortho_max_z.unwrap_or(10000.0),
    c.force_refresh_every_frame.unwrap_or(false),
  )
  sg
}

///|
pub fn create_pcf_spotlight_shadow_generator(
  engine : EngineContext,
  light : SpotLight,
  cfg? : PcfSpotlightShadowGeneratorConfig,
) -> ShadowGenerator {
  let c = match cfg {
    Some(v) => v
    None => PcfSpotlightShadowGeneratorConfig::new()
  }
  let far_default = if light.range >= 1.7976931348623157e308 {
    10000.0
  } else {
    light.range
  }
  let near_value = c.near.unwrap_or(1.0)
  let far_value = c.far.unwrap_or(far_default)
  let sg = make_pcf_generator(
    engine,
    Light::Spot(light),
    c.map_size.unwrap_or(512),
    c.bias.unwrap_or(0.00005),
    c.darkness.unwrap_or(0.0),
    near_value,
    far_value,
    c.force_refresh_every_frame.unwrap_or(false),
  )
  sg.near = near_value
  sg.far = far_value
  sg.depth_values[0] = 0.0
  sg.depth_values[1] = sg.far
  write_shadow_ubo(sg)
  sg
}

///|
pub fn create_pcf_point_light_shadow_generator(
  engine : EngineContext,
  light : PointLight,
  cfg? : PcfPointLightShadowGeneratorConfig,
) -> ShadowGenerator {
  let c = match cfg {
    Some(v) => v
    None => PcfPointLightShadowGeneratorConfig::new()
  }
  let far_default = if light.range >= 1.7976931348623157e308 {
    10000.0
  } else {
    light.range
  }
  let quality = c.filtering_quality.unwrap_or(High)
  let sg = ShadowGenerator::{
    id: next_entity_id(),
    kind: Omni,
    engine,
    light: Light::Point(light),
    map_size: c.map_size.unwrap_or(512),
    bias: c.bias.unwrap_or(0.00005),
    darkness: c.darkness.unwrap_or(0.0),
    depth_scale: 1.0,
    blur_kernel: 1.0,
    blur_scale: 1.0,
    frustum_edge_falloff: 0.0,
    ortho_min_z: 1.0,
    ortho_max_z: 10000.0,
    near: c.near.unwrap_or(1.0),
    far: c.far.unwrap_or(far_default),
    force_refresh_every_frame: c.force_refresh_every_frame.unwrap_or(false),
    filtering_quality: quality,
    enabled: true,
    depth_texture: None,
    depth_view: None,
    depth_sampler: None,
    shadow_params_ubo: None,
    shadow_ubo: None,
    light_matrix: FixedArray::make(16, 0.0),
    depth_values: FixedArray::make(4, 0.0),
    shadows_info: FixedArray::make(4, 0.0),
    version: 0,
    casters: [],
    caster_generation: 0,
    ready: true,
    failed: false,
    last_error: None,
    ready_waiters: [],
    task_version: 0,
    esm_texture: None,
    esm_view: None,
    esm_depth_texture: None,
    esm_depth_view: None,
    blur_h_texture: None,
    blur_h_view: None,
    blur_v_texture: None,
    blur_v_view: None,
    blur_sampler: None,
    blur_h_ubo: None,
    blur_v_ubo: None,
    blur_bgl: None,
    blur_pipeline_layout: None,
    blur_pipeline: None,
    blur_h_bg: None,
    blur_v_bg: None,
    omni_face_views: [],
    omni_face_projections: FixedArray::make(16, 0.0),
    omni_light_views: FixedArray::make(16, 0.0),
    last_caster_version: -1,
    last_light_version: -1,
    last_visibility_version: -1,
    skeleton_shadows_enabled: false,
    morph_target_shadows_enabled: false,
    needs_render: true,
    resources_disposed: false,
    task_state: None,
  }
  let kernel = sg.filtering_quality.kernel_size()
  let focal = (sg.map_size - (kernel + 1)).to_double() / sg.map_size.to_double()
  sg.depth_values[0] = sg.far / (sg.far - sg.near) - sg.bias * 0.5
  sg.depth_values[1] = -(sg.far * sg.near) / (sg.far - sg.near)
  sg.shadows_info[0] = sg.darkness
  sg.shadows_info[1] = sg.map_size.to_double()
  sg.shadows_info[2] = kernel.to_double()
  sg.shadows_info[3] = 0.5 * focal
  init_shadow_generator_resources(sg)
  sg
}

///|
fn make_pcf_generator(
  engine : EngineContext,
  light : Light,
  map_size : Int32,
  bias : Double,
  darkness : Double,
  ortho_min_z : Double,
  ortho_max_z : Double,
  force_refresh : Bool,
) -> ShadowGenerator {
  let sg = ShadowGenerator::{
    id: next_entity_id(),
    kind: Pcf,
    engine,
    light,
    map_size,
    bias,
    darkness,
    depth_scale: 1.0,
    blur_kernel: 1.0,
    blur_scale: 1.0,
    frustum_edge_falloff: 0.0,
    ortho_min_z,
    ortho_max_z,
    near: 1.0,
    far: 10000.0,
    force_refresh_every_frame: force_refresh,
    filtering_quality: High,
    enabled: true,
    depth_texture: None,
    depth_view: None,
    depth_sampler: None,
    shadow_params_ubo: None,
    shadow_ubo: None,
    light_matrix: FixedArray::make(16, 0.0),
    depth_values: FixedArray::make(4, 0.0),
    shadows_info: FixedArray::make(4, 0.0),
    version: 0,
    casters: [],
    caster_generation: 0,
    ready: true,
    failed: false,
    last_error: None,
    ready_waiters: [],
    task_version: 0,
    esm_texture: None,
    esm_view: None,
    esm_depth_texture: None,
    esm_depth_view: None,
    blur_h_texture: None,
    blur_h_view: None,
    blur_v_texture: None,
    blur_v_view: None,
    blur_sampler: None,
    blur_h_ubo: None,
    blur_v_ubo: None,
    blur_bgl: None,
    blur_pipeline_layout: None,
    blur_pipeline: None,
    blur_h_bg: None,
    blur_v_bg: None,
    omni_face_views: [],
    omni_face_projections: FixedArray::make(16, 0.0),
    omni_light_views: FixedArray::make(16, 0.0),
    last_caster_version: -1,
    last_light_version: -1,
    last_visibility_version: -1,
    skeleton_shadows_enabled: false,
    morph_target_shadows_enabled: false,
    needs_render: true,
    resources_disposed: false,
    task_state: None,
  }
  sg.depth_values[0] = 0.0
  sg.depth_values[1] = 1.0
  sg.shadows_info[0] = darkness
  sg.shadows_info[1] = map_size.to_double()
  sg.shadows_info[2] = 1.0 / map_size.to_double()
  sg.shadows_info[3] = 0.0
  init_shadow_generator_resources(sg)
  sg
}

///|
/// Registers the scene-owned caster set for a generator.
pub fn set_shadow_task_caster_meshes(
  shadow_generator : ShadowGenerator,
  caster_meshes : Array[Mesh],
) -> Unit {
  // The upstream caster collection is set-like. Preserve first-seen order
  // while preventing duplicate draws and duplicate retirement of one packet.
  let unique : Array[Mesh] = []
  let seen : Array[Int32] = []
  for mesh in caster_meshes {
    if !seen.contains(mesh.entity_id) {
      seen.push(mesh.entity_id)
      unique.push(mesh)
    }
  }
  shadow_generator.casters = unique
  shadow_generator.caster_generation = shadow_generator.caster_generation + 1
  shadow_generator.needs_render = true
  shadow_generator.ready = true
  shadow_generator.failed = false
  shadow_generator.last_error = None
  settle_ready_waiters(shadow_generator)
}

///|
fn settle_ready_waiters(sg : ShadowGenerator) -> Unit {
  let waiters = sg.ready_waiters.copy()
  sg.ready_waiters.clear()
  for waiter in waiters {
    match sg.last_error {
      Some(err) => (waiter.2)(err)
      None => (waiter.1)()
    }
  }
}

///|
pub fn is_shadow_generator_ready(shadow_generator : ShadowGenerator) -> Bool {
  shadow_generator.ready
}

///|
pub fn when_shadow_generator_ready(
  shadow_generator : ShadowGenerator,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  if shadow_generator.ready && !shadow_generator.failed {
    on_done()
    return
  }
  if shadow_generator.failed {
    on_error(shadow_generator.last_error.unwrap())
    return
  }
  shadow_generator.ready_waiters.push(
    (shadow_generator.caster_generation, on_done, on_error),
  )
}

///|
pub fn set_shadow_generator_enabled(
  generator : ShadowGenerator,
  enabled : Bool,
) -> Unit {
  generator.enabled = enabled
  generator.needs_render = true
  if !enabled {
    generator.shadows_info[0] = 1.0
    write_shadow_ubo(generator)
  } else {
    generator.shadows_info[0] = generator.darkness
    write_shadow_ubo(generator)
  }
}

///|
pub fn shadow_generator_shadow_type(generator : ShadowGenerator) -> String {
  match generator.kind {
    Esm => "esm"
    Pcf => "pcf"
    Omni => "omni"
  }
}

///|
pub fn set_shadow_caster_material(
  material : @material.Material,
  caster_material : @material.Material?,
) -> Unit raise MoonbabyError {
  if @material.shadow_caster_material_cycles(material, caster_material) {
    raise MoonbabyError::gpu(
      @gpu.GpuError::new(
        @gpu.GpuErrorKind::Validation,
        "setShadowCasterMaterial: the caster chain must not cycle back to the source material",
      ),
    )
  }
  @material.assign_shadow_caster_material(material, caster_material)
}

///|
pub fn set_pbr_soft_transparent_shadow(
  props : @material.PbrMaterialProps,
) -> Unit {
  @material.set_pbr_soft_transparent_shadow(props)
}

///|
pub fn set_standard_soft_transparent_shadow(
  props : @material.StandardMaterialProps,
) -> Unit {
  @material.set_standard_soft_transparent_shadow(props)
}

///|
fn ShadowGenerator::resources_disposed_cleanup(
  self : ShadowGenerator,
) -> () -> Unit {
  let engine = self.engine
  let depth_texture = self.depth_texture
  let depth_view = self.depth_view
  let depth_sampler = self.depth_sampler
  let kind = self.kind
  let omni_views = self.omni_face_views.copy()
  let esm_texture = self.esm_texture
  let esm_view = self.esm_view
  let esm_depth_texture = self.esm_depth_texture
  let esm_depth_view = self.esm_depth_view
  let blur_h_texture = self.blur_h_texture
  let blur_h_view = self.blur_h_view
  let blur_v_texture = self.blur_v_texture
  let blur_v_view = self.blur_v_view
  let blur_bgl = self.blur_bgl
  let blur_layout = self.blur_pipeline_layout
  let blur_pipeline = self.blur_pipeline
  let blur_h_bg = self.blur_h_bg
  let blur_v_bg = self.blur_v_bg
  let blur_h_ubo = self.blur_h_ubo
  let blur_v_ubo = self.blur_v_ubo
  let params = self.shadow_params_ubo
  let receiver = self.shadow_ubo
  let cleanup = fn() {
    match blur_pipeline {
      Some(p) => p.release()
      None => ()
    }
    match blur_h_bg {
      Some(b) => b.release()
      None => ()
    }
    match blur_v_bg {
      Some(b) => b.release()
      None => ()
    }
    match blur_layout {
      Some(l) => l.release()
      None => ()
    }
    match blur_bgl {
      Some(l) => l.release()
      None => ()
    }
    match blur_h_ubo {
      Some(b) => b.destroy()
      None => ()
    }
    match blur_v_ubo {
      Some(b) => b.destroy()
      None => ()
    }
    match params {
      Some(b) => b.destroy()
      None => ()
    }
    match receiver {
      Some(b) => b.destroy()
      None => ()
    }
    for v in omni_views {
      v.release()
    }
    match depth_sampler {
      Some(sampler) =>
        match kind {
          // ESM uses the device-wide pooled sampler, released with the pool.
          Esm => ()
          _ => sampler.release()
        }
      None => ()
    }
    match depth_view {
      Some(v) =>
        match kind {
          Esm => ()
          _ => v.release()
        }
      None => ()
    }
    match depth_texture {
      Some(t) =>
        match kind {
          // blur_v_texture is the sole owner of ESM's receiver texture.
          Esm => ()
          _ => t.destroy()
        }
      None => ()
    }
    match esm_view {
      Some(v) => v.release()
      None => ()
    }
    match esm_texture {
      Some(t) => t.destroy()
      None => ()
    }
    match esm_depth_view {
      Some(v) => v.release()
      None => ()
    }
    match esm_depth_texture {
      Some(t) => t.destroy()
      None => ()
    }
    match blur_h_view {
      Some(v) => v.release()
      None => ()
    }
    match blur_h_texture {
      Some(t) => t.destroy()
      None => ()
    }
    match blur_v_view {
      Some(v) => v.release()
      None => ()
    }
    match blur_v_texture {
      Some(t) => t.destroy()
      None => ()
    }
    let _ = engine
  }
  cleanup
}

///|
pub fn ShadowGenerator::dispose_resources(self : ShadowGenerator) -> Unit {
  if self.resources_disposed &&
    self.task_state is None &&
    self.depth_texture is None {
    return
  }
  match self.task_state {
    Some(state) => {
      dispose_shadow_generator_task_state(self.engine, state)
      self.task_state = None
    }
    None => ()
  }
  let cleanup = self.resources_disposed_cleanup()
  retire_gpu_resource(self.engine, cleanup)
  self.depth_texture = None
  self.depth_view = None
  self.depth_sampler = None
  self.blur_sampler = None
  self.shadow_params_ubo = None
  self.shadow_ubo = None
  self.esm_texture = None
  self.esm_view = None
  self.esm_depth_texture = None
  self.esm_depth_view = None
  self.blur_h_texture = None
  self.blur_h_view = None
  self.blur_v_texture = None
  self.blur_v_view = None
  self.blur_bgl = None
  self.blur_pipeline_layout = None
  self.blur_pipeline = None
  self.blur_h_bg = None
  self.blur_v_bg = None
  self.blur_h_ubo = None
  self.blur_v_ubo = None
  self.omni_face_views = []
}

///|
/// Enables conservative skeleton-transformed bounds and deformation-version
/// refit tracking for this shadow generator.
pub fn enable_skeleton_shadows(generator : ShadowGenerator) -> Unit {
  generator.skeleton_shadows_enabled = true
  generator.needs_render = true
  generator.caster_generation = generator.caster_generation + 1
}

///|
/// Enables morph-expanded bounds and deformation-version refit tracking for
/// this shadow generator.
pub fn enable_morph_target_shadows(generator : ShadowGenerator) -> Unit {
  generator.morph_target_shadows_enabled = true
  generator.needs_render = true
  generator.caster_generation = generator.caster_generation + 1
}
