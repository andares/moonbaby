// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/render-shader/render-draw-task.ts, src/material/standard/standard-renderable.ts,
// src/material/pbr/pbr-renderable.ts, src/material/standard/standard-pipeline.ts,
// src/material/pbr/pbr-pipeline.ts (S4 direct-lighting subset).

///|
/// Configuration for `create_render_task`: render target, clear state and an
/// optional camera override.
pub(all) struct RenderTaskConfig {
  name : String
  rt : RenderTarget
  rst : RenderTarget?
  clr_color : @gpu.Color?
  clr : Bool?
  depth_clear : Bool?
  cam : Camera?
}

///|
/// One created material pipeline variant (composed shader + GPU layouts and
/// modules), shared by every mesh using the same feature/light key.
priv struct VariantGpu {
  key : String
  kind : Int32
  composed : @shader.ComposedShader
  group1_layout : @gpu.BindGroupLayout
  vertex_module : @gpu.ShaderModule
  fragment_module : @gpu.ShaderModule
  pipeline_layout : @gpu.PipelineLayout
  pipelines : Array[(String, @gpu.RenderPipeline)]
}

///|
/// Per-renderable GPU state owned by a render task.
priv struct MeshDraw {
  renderable_id : Int32
  order : Int32
  seq : Int32
  mesh : Mesh
  material : @material.Material
  variant : VariantGpu
  variant_key : String
  features : Int32
  features2 : Int32
  mesh_features : Int32
  transparent : Bool
  double_sided : Bool
  generation : Int32
  world_ubo : @gpu.Buffer
  material_ubo : @gpu.Buffer
  up_ubo : @gpu.Buffer?
  uv_tx_ubo : @gpu.Buffer?
  bind_group : @gpu.BindGroup
  textures : Array[@texture.Texture2D]
  mut last_ubo_version : Int32
}

///|
/// The task's shared GPU state, created when the task is recorded.
priv struct TaskGpu {
  group0_layout : @gpu.BindGroupLayout
  scene_ubo : @gpu.Buffer
  lights_ubo : @gpu.Buffer
  scene_bind_group : @gpu.BindGroup
  white_texture : @texture.Texture2D
  variants : Array[VariantGpu]
}

///|
/// A scene-bound task that renders the scene's renderables into its target.
/// The task owns its depth attachment; meshes without a material are skipped.
pub struct RenderTask {
  id : Int32
  config : RenderTaskConfig
  engine : EngineContext
  scene : SceneContext
  mut enabled : Bool
  explicit_meshes : Array[Mesh]
  priv mut explicit_renderables : Array[Renderable]
  mut next_explicit_seq : Int32
  priv draws : Array[MeshDraw]
  priv bg_draws : Array[BackgroundDraw]
  priv depth_rt : RenderTarget
  priv mut gpu : TaskGpu?
}

///|
/// Creates a render task for `scene`. The task owns its depth attachment (S4
/// has no external depth input) and, for multisampled targets, resolves into
/// `config.rst`.
pub fn create_render_task(
  config : RenderTaskConfig,
  engine : EngineContext,
  scene : SceneContext,
) -> RenderTask {
  let depth_rt = create_render_target(RenderTargetDescriptor::{
    lbl: Some(config.name + "-depth"),
    format: None,
    d_format: Some(@gpu.TextureFormat::Depth24Plus),
    depth_clear_value: Some(0.0),
    depth_compare: Some(@gpu.CompareFunction::GreaterEqual),
    samples: config.rt.descriptor.samples,
    size: config.rt.size,
  })
  {
    id: next_entity_id(),
    config,
    engine,
    scene,
    enabled: true,
    explicit_meshes: [],
    explicit_renderables: [],
    next_explicit_seq: 0,
    draws: [],
    bg_draws: [],
    depth_rt,
    gpu: None,
  }
}

///|
/// App-driven execute gate: when false the pass is skipped entirely.
pub fn RenderTask::set_enabled(self : RenderTask, enabled : Bool) -> Unit {
  self.enabled = enabled
}

///|
/// Adds a mesh to the task's explicit render list (rendered in addition to the
/// scene's meshes).
pub fn add_mesh_to_task(task : RenderTask, mesh : Mesh) -> Unit {
  task.explicit_meshes.push(mesh)
}

///|
/// Adds meshes in order to the task's explicit render list.
pub fn add_meshes_to_task(task : RenderTask, meshes : Array[Mesh]) -> Unit {
  for mesh in meshes {
    task.explicit_meshes.push(mesh)
  }
}

///|
fn uniform_buffer(
  device : @gpu.Device,
  size : Int64,
  label : String,
) -> @gpu.Buffer {
  device.create_buffer(
    @gpu.BufferDescriptor::new(
      size,
      @gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
}

///|
fn RenderTask::record_resources(self : RenderTask) -> TaskGpu {
  match self.gpu {
    Some(gpu) => return gpu
    None => ()
  }
  let device = self.engine.device
  let group0_layout = device.create_bind_group_layout(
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
          resource: @gpu.BindGroupLayoutEntryResource::Buffer(
            @gpu.BufferBindingLayout::default(),
          ),
        },
      ],
      label="scene-lights",
    ),
  )
  let scene_ubo = uniform_buffer(device, 368L, "scene-ubo")
  let lights_ubo = uniform_buffer(
    device,
    16L + max_lights().to_int64() * 64L,
    "lights-ubo",
  )
  let scene_bind_group = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "scene-lights",
    layout: group0_layout,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(scene_ubo),
        ),
      },
      @gpu.BindGroupEntry::{
        binding: 1,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(lights_ubo),
        ),
      },
    ],
  })
  let white_texture = try! @texture.create_texture_2d_from_pixels(
    device,
    Some(b"\xff\xff\xff\xff"),
    1,
    1,
  )
  let gpu = TaskGpu::{
    group0_layout,
    scene_ubo,
    lights_ubo,
    scene_bind_group,
    white_texture,
    variants: [],
  }
  self.gpu = Some(gpu)
  gpu
}

///|
fn find_renderable(renderables : Array[Renderable], id : Int32) -> Renderable? {
  for r in renderables {
    if r.id == id {
      return Some(r)
    }
  }
  None
}

///|
fn find_draw(draws : Array[MeshDraw], renderable_id : Int32) -> MeshDraw? {
  for draw in draws {
    if draw.renderable_id == renderable_id {
      return Some(draw)
    }
  }
  None
}

///|
fn RenderTask::effective_renderables(self : RenderTask) -> Array[Renderable] {
  self.scene.sync_renderables()
  let counter = Ref::{ val: self.next_explicit_seq, }
  let explicit = sync_renderable_list(
    self.explicit_renderables,
    self.explicit_meshes,
    counter,
  )
  self.next_explicit_seq = counter.val
  self.explicit_renderables.clear()
  for r in explicit {
    self.explicit_renderables.push(r)
  }
  let all : Array[Renderable] = []
  for r in self.scene.renderables {
    all.push(r)
  }
  for r in self.explicit_renderables {
    let mut duplicate = false
    for s in self.scene.renderables {
      if s.mesh.id == r.mesh.id {
        duplicate = true
      }
    }
    if !duplicate {
      all.push(r)
    }
  }
  all.sort_by(renderable_order_compare)
  all
}

///|
fn with_mesh_packing(
  composed : @shader.ComposedShader,
  mesh : Mesh,
) -> @shader.ComposedShader {
  let layouts : Array[@gpu.VertexBufferLayout] = []
  for i, layout in composed.vertex_buffer_layouts {
    let first = composed.vertex_buffer_attributes[i][0]
    let packing = match first {
      "position" => mesh.gpu.position_packing
      "normal" => mesh.gpu.normal_packing
      "uv" => mesh.gpu.uv_packing
      "tangent" => mesh.gpu.tangent_packing
      "uv2" => mesh.gpu.uvs2_packing
      "color" => mesh.gpu.colors_packing
      _ => None
    }
    match packing {
      Some(p) => {
        let attrs : Array[@gpu.VertexAttribute] = []
        for attr in layout.attributes {
          attrs.push(attr)
        }
        attrs[0] = @gpu.VertexAttribute::{
          format: attrs[0].format,
          offset: p.offset,
          shader_location: attrs[0].shader_location,
        }
        layouts.push(@gpu.VertexBufferLayout::{
          array_stride: p.stride,
          step_mode: layout.step_mode,
          attributes: attrs,
        })
      }
      None => layouts.push(layout)
    }
  }
  @shader.ComposedShader::{
    vertex_wgsl: composed.vertex_wgsl,
    fragment_wgsl: composed.fragment_wgsl,
    mesh_bgl_descriptor: composed.mesh_bgl_descriptor,
    shadow_bgl_descriptor: composed.shadow_bgl_descriptor,
    vertex_buffer_layouts: layouts,
    vertex_buffer_attributes: composed.vertex_buffer_attributes,
    mesh_ubo_spec: composed.mesh_ubo_spec,
    material_ubo_spec: composed.material_ubo_spec,
    fragment_key: composed.fragment_key,
    prim: composed.prim,
  }
}

///|
fn RenderTask::ensure_variant(
  self : RenderTask,
  gpu : TaskGpu,
  renderable : Renderable,
  light_mode : Int32,
  single_light_type : String,
) -> VariantGpu {
  let max = max_lights()
  let scene_features = self.scene.pbr_scene_features()
  let key = variant_key(
    renderable.kind,
    renderable.features,
    renderable.features2,
    renderable.mesh_features,
    renderable.uv2_mask,
    packing_key(renderable.mesh),
    light_mode,
    single_light_type,
    max,
    scene_features,
  )
  for variant in gpu.variants {
    if variant.key == key {
      return variant
    }
  }
  let composed = if renderable.kind == RENDERABLE_PBR {
    @material.compose_pbr_shader(
      renderable.features,
      renderable.features2,
      light_mode,
      single_light_type,
      mesh_features=renderable.mesh_features,
      uv2_mask=renderable.uv2_mask,
      scene_features~,
    )
  } else {
    let fragments = if (renderable.features & @material.STD_HAS_UV_TRANSFORM) !=
      0 {
      [@material.standard_uv_transform_fragment(renderable.features)]
    } else {
      []
    }
    @material.compose_standard_shader(
      renderable.features,
      fragments~,
      mesh_features=renderable.mesh_features,
    )
  }
  let composed = with_mesh_packing(composed, renderable.mesh)
  let device = self.engine.device
  let group1_layout = device.create_bind_group_layout(
    composed.mesh_bgl_descriptor,
  )
  let vertex_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(composed.vertex_wgsl, label=key + "-vs"),
  )
  let fragment_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(composed.fragment_wgsl, label=key + "-fs"),
  )
  let pipeline_layout = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new(
      [Some(gpu.group0_layout), Some(group1_layout)],
      label="layout-" + key,
    ),
  )
  let variant = VariantGpu::{
    key,
    kind: renderable.kind,
    composed,
    group1_layout,
    vertex_module,
    fragment_module,
    pipeline_layout,
    pipelines: [],
  }
  gpu.variants.push(variant)
  variant
}

///|
fn topology_cull_mode(topo_index : Int32, double_sided : Bool) -> @gpu.CullMode {
  if topo_index == 1 || topo_index == 2 || topo_index == 3 || double_sided {
    @gpu.CullMode::None
  } else {
    @gpu.CullMode::Back
  }
}

///|
fn RenderTask::pipeline_for(
  self : RenderTask,
  variant : VariantGpu,
  format : @gpu.TextureFormat,
  samples : Int32,
  transparent : Bool,
  double_sided : Bool,
  mesh_features : Int32,
) -> @gpu.RenderPipeline {
  let target_key = format.to_string() +
    ":" +
    samples.to_string() +
    ":" +
    (if transparent { "blend" } else { "opaque" }) +
    ":" +
    (if double_sided { "double" } else { "cull" }) +
    ":" +
    mesh_features.to_string()
  let topo_index = (mesh_features >> @material.MSH_TOPOLOGY_SHIFT) & 7
  let topology = match topo_index {
    1 => @gpu.PrimitiveTopology::PointList
    2 => @gpu.PrimitiveTopology::LineList
    3 => @gpu.PrimitiveTopology::LineStrip
    4 => @gpu.PrimitiveTopology::TriangleStrip
    _ => @gpu.PrimitiveTopology::TriangleList
  }
  let strip_format = if topo_index == 3 || topo_index == 4 {
    Some(
      if (mesh_features & @material.MSH_INDEX_U32) != 0 {
        @gpu.IndexFormat::Uint32
      } else {
        @gpu.IndexFormat::Uint16
      },
    )
  } else {
    None
  }
  let cull_mode = topology_cull_mode(topo_index, double_sided)
  let front_face = if (mesh_features & @material.MSH_REVERSE_WINDING) != 0 {
    @gpu.FrontFace::Cw
  } else {
    @gpu.FrontFace::Ccw
  }
  for entry in variant.pipelines {
    if entry.0 == target_key {
      return entry.1
    }
  }
  let device = self.engine.device
  let vertex_buffers : Array[@gpu.VertexBufferLayout?] = []
  for layout in variant.composed.vertex_buffer_layouts {
    vertex_buffers.push(Some(layout))
  }
  let blend = if transparent {
    let alpha_blend = if variant.kind == RENDERABLE_PBR {
      @gpu.BlendComponent::{
        src_factor: @gpu.BlendFactor::One,
        dst_factor: @gpu.BlendFactor::One,
        operation: @gpu.BlendOperation::Add,
      }
    } else {
      @gpu.BlendComponent::{
        src_factor: @gpu.BlendFactor::One,
        dst_factor: @gpu.BlendFactor::OneMinusSrcAlpha,
        operation: @gpu.BlendOperation::Add,
      }
    }
    Some(@gpu.BlendState::{
      color: @gpu.BlendComponent::{
        src_factor: @gpu.BlendFactor::SrcAlpha,
        dst_factor: @gpu.BlendFactor::OneMinusSrcAlpha,
        operation: @gpu.BlendOperation::Add,
      },
      alpha: alpha_blend,
    })
  } else {
    None
  }
  let pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "pipeline-" + variant.key + "-" + target_key,
    layout: Some(variant.pipeline_layout),
    vertex: @gpu.VertexState::{
      shader_module: variant.vertex_module,
      entry_point: Some("main"),
      buffers: vertex_buffers,
      constants: [],
    },
    primitive: @gpu.PrimitiveState::{
      topology,
      strip_index_format: strip_format,
      front_face,
      cull_mode,
      unclipped_depth: false,
    },
    depth_stencil: Some(
      @gpu.DepthStencilState::new(
        @gpu.TextureFormat::Depth24Plus,
        depth_write_enabled=!transparent,
        depth_compare=@gpu.CompareFunction::GreaterEqual,
      ),
    ),
    multisample: @gpu.MultisampleState::{
      count: samples,
      mask: 0xffffffff,
      alpha_to_coverage_enabled: false,
    },
    fragment: Some(@gpu.FragmentState::{
      shader_module: variant.fragment_module,
      entry_point: Some("main"),
      targets: [
        Some(@gpu.ColorTargetState::{
          format,
          blend,
          write_mask: @gpu.COLOR_WRITE_ALL,
        }),
      ],
      constants: [],
    }),
  })
  variant.pipelines.push((target_key, pipeline))
  pipeline
}

///|
fn write_material_ubo_values(
  material : @material.Material,
  composed : @shader.ComposedShader,
  buffer : @gpu.Buffer,
  queue : @gpu.Queue,
) -> Unit {
  match material {
    @material.Material::Standard(props) =>
      queue.write_buffer(
        buffer,
        0L,
        f32_bytes(@material.write_std_material_data(props)),
      )
    @material.Material::Pbr(props) => {
      let spec = composed.material_ubo_spec.unwrap()
      queue.write_buffer(
        buffer,
        0L,
        f32_bytes(
          @material.write_pbr_material_data(
            props,
            spec.total_bytes,
            spec.offsets,
          ),
        ),
      )
    }
  }
}

///|
fn texture_pair(
  texture : @texture.Texture2D?,
  fallback : @texture.Texture2D,
) -> (@gpu.TextureView, @gpu.Sampler) {
  match texture {
    Some(tex) => (tex.view, tex.sampler)
    None => (fallback.view, fallback.sampler)
  }
}

///|
fn RenderTask::create_draw(
  self : RenderTask,
  gpu : TaskGpu,
  renderable : Renderable,
  light_mode : Int32,
  single_light_type : String,
) -> MeshDraw {
  let device = self.engine.device
  let queue = device.queue()
  let max = max_lights()
  let variant = self.ensure_variant(
    gpu, renderable, light_mode, single_light_type,
  )
  let format = self.config.rt.descriptor.format.unwrap_or(
    self.scene.surface.format,
  )
  let samples = self.config.rt.descriptor.samples
  let double_sided = if renderable.kind == RENDERABLE_PBR {
    (renderable.features & @material.PBR_HAS_DOUBLE_SIDED) != 0
  } else {
    (renderable.features & @material.STD_DOUBLE_SIDED) != 0
  }
  let _ = self.pipeline_for(
    variant,
    format,
    samples,
    renderable.transparent,
    double_sided,
    renderable.mesh_features,
  )
  let mesh_name = renderable.mesh.name()
  let world_ubo = uniform_buffer(
    device,
    80L + ((max + 3) / 4).to_int64() * 16L,
    mesh_name + "-world-ubo",
  )
  let material_size = if renderable.kind == RENDERABLE_PBR {
    variant.composed.material_ubo_spec.unwrap().total_bytes
  } else {
    96
  }
  let material_ubo = uniform_buffer(
    device,
    material_size.to_int64(),
    mesh_name + "-material-ubo",
  )
  let mut up : @gpu.Buffer? = None
  let mut uv_tx : @gpu.Buffer? = None
  let textures : Array[@texture.Texture2D] = []
  match renderable.material {
    @material.Material::Standard(props) => {
      if (renderable.features & @material.STD_NEEDS_UV) != 0 {
        let buffer = uniform_buffer(device, 16L, mesh_name + "-up-ubo")
        queue.write_buffer(
          buffer,
          0L,
          f32_bytes(@material.write_standard_uv_transform_data(props)),
        )
        up = Some(buffer)
      }
      if (renderable.features & @material.STD_HAS_UV_TRANSFORM) != 0 {
        let buffer = uniform_buffer(device, 224L, mesh_name + "-uvtx-ubo")
        queue.write_buffer(
          buffer,
          0L,
          f32_bytes(@material.write_standard_uv_transform_channels(props)),
        )
        uv_tx = Some(buffer)
      }
      if (renderable.features & @material.STD_HAS_DIFFUSE_TEXTURE) != 0 {
        match props.diffuse_texture {
          Some(texture) => {
            @texture.acquire_texture(texture)
            textures.push(texture)
          }
          None => ()
        }
      }
    }
    @material.Material::Pbr(props) => {
      let collect : Array[@texture.Texture2D?] = [
        props.base_color_texture,
        props.orm_texture,
        props.normal_texture,
        props.emissive_texture,
        props.occlusion_texture,
      ]
      for item in collect {
        match item {
          Some(texture) => {
            @texture.acquire_texture(texture)
            textures.push(texture)
          }
          None => ()
        }
      }
    }
  }
  write_material_ubo_values(
    renderable.material,
    variant.composed,
    material_ubo,
    queue,
  )
  let entries : Array[@gpu.BindGroupEntry] = []
  entries.push(@gpu.BindGroupEntry::{
    binding: 0,
    resource: @gpu.BindingResource::Buffer(@gpu.BufferBinding::new(world_ubo)),
  })
  let mut binding = 1
  if renderable.kind == RENDERABLE_PBR {
    entries.push(@gpu.BindGroupEntry::{
      binding: 1,
      resource: @gpu.BindingResource::Buffer(
        @gpu.BufferBinding::new(material_ubo),
      ),
    })
    binding = 2
    let props = @material.as_pbr_material(renderable.material).unwrap()
    let (base_view, base_sampler) = texture_pair(
      props.base_color_texture,
      gpu.white_texture,
    )
    entries.push(@gpu.BindGroupEntry::{
      binding,
      resource: @gpu.BindingResource::TextureView(base_view),
    })
    binding += 1
    entries.push(@gpu.BindGroupEntry::{
      binding,
      resource: @gpu.BindingResource::Sampler(base_sampler),
    })
    binding += 1
    if (renderable.features & @material.PBR_HAS_NORMAL_MAP) != 0 {
      let (view, sampler) = texture_pair(
        props.normal_texture,
        gpu.white_texture,
      )
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::TextureView(view),
      })
      binding += 1
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::Sampler(sampler),
      })
      binding += 1
    }
    let (orm_view, orm_sampler) = texture_pair(
      props.orm_texture,
      gpu.white_texture,
    )
    entries.push(@gpu.BindGroupEntry::{
      binding,
      resource: @gpu.BindingResource::TextureView(orm_view),
    })
    binding += 1
    entries.push(@gpu.BindGroupEntry::{
      binding,
      resource: @gpu.BindingResource::Sampler(orm_sampler),
    })
    binding += 1
    let has_occlusion = (renderable.features & @material.PBR_HAS_OCCLUSION) != 0
    let occlusion_uv2 = (renderable.mesh_features & @material.MSH_HAS_UV2) != 0 &&
      (renderable.uv2_mask & 32) != 0
    let occlusion_split = (renderable.features2 & @material.PBR2_OCCL_UV_SPLIT) !=
      0
    if has_occlusion && (occlusion_uv2 || occlusion_split) {
      let (view, sampler) = texture_pair(
        props.occlusion_texture,
        gpu.white_texture,
      )
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::TextureView(view),
      })
      binding += 1
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::Sampler(sampler),
      })
      binding += 1
    }
    if (renderable.features & @material.PBR_HAS_EMISSIVE) != 0 {
      let (view, sampler) = texture_pair(
        props.emissive_texture,
        gpu.white_texture,
      )
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::TextureView(view),
      })
      binding += 1
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::Sampler(sampler),
      })
      binding += 1
    }
    if (self.scene.pbr_scene_features() & @material.PBR_HAS_ENV) != 0 {
      let env = self.scene.environment.unwrap()
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::TextureView(env.brdf_lut_view),
      })
      binding += 1
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::Sampler(env.brdf_sampler),
      })
      binding += 1
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::TextureView(env.specular_cube_view),
      })
      binding += 1
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::Sampler(env.cube_sampler),
      })
      binding += 1
    }
  } else {
    entries.push(@gpu.BindGroupEntry::{
      binding,
      resource: @gpu.BindingResource::Buffer(
        @gpu.BufferBinding::new(material_ubo),
      ),
    })
    binding += 1
    if (renderable.features & @material.STD_HAS_DIFFUSE_TEXTURE) != 0 {
      let props = @material.as_standard_material(renderable.material).unwrap()
      let (view, sampler) = texture_pair(
        props.diffuse_texture,
        gpu.white_texture,
      )
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::TextureView(view),
      })
      binding += 1
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::Sampler(sampler),
      })
      binding += 1
    }
    match up {
      Some(buffer) => {
        entries.push(@gpu.BindGroupEntry::{
          binding,
          resource: @gpu.BindingResource::Buffer(
            @gpu.BufferBinding::new(buffer),
          ),
        })
        binding += 1
      }
      None => ()
    }
    // The Standard UV-transform fragment is appended after the template's
    // base bindings by the composer (mesh, mat, diffuse, up, stdUvTx), and
    // "std-cube-reflection" sorts after "0-std-uv-transform" by fragment id.
    match uv_tx {
      Some(buffer) => {
        entries.push(@gpu.BindGroupEntry::{
          binding,
          resource: @gpu.BindingResource::Buffer(
            @gpu.BufferBinding::new(buffer),
          ),
        })
        binding += 1
      }
      None => ()
    }
    if (renderable.features & @material.STD_HAS_CUBE_REFLECTION) != 0 {
      match
        @material.get_standard_reflection_cube_texture(
          @material.as_standard_material(renderable.material).unwrap(),
        ) {
        Some(cube) => {
          entries.push(@gpu.BindGroupEntry::{
            binding,
            resource: @gpu.BindingResource::TextureView(cube.view),
          })
          binding += 1
          entries.push(@gpu.BindGroupEntry::{
            binding,
            resource: @gpu.BindingResource::Sampler(cube.sampler),
          })
          binding += 1
        }
        None => ()
      }
    }
  }
  let _ = binding
  let bind_group = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: mesh_name + "-bind-group",
    layout: variant.group1_layout,
    entries,
  })
  MeshDraw::{
    renderable_id: renderable.id,
    order: renderable.order,
    seq: renderable.seq,
    mesh: renderable.mesh,
    material: renderable.material,
    variant,
    variant_key: variant.key,
    features: renderable.features,
    features2: renderable.features2,
    mesh_features: renderable.mesh_features,
    transparent: renderable.transparent,
    double_sided,
    generation: renderable.generation,
    world_ubo,
    material_ubo,
    up_ubo: up,
    uv_tx_ubo: uv_tx,
    bind_group,
    textures,
    last_ubo_version: @material.material_ubo_version(renderable.material),
  }
}

///|
fn RenderTask::release_draw(self : RenderTask, draw : MeshDraw) -> Unit {
  let _ = self
  draw.bind_group.release()
  draw.world_ubo.destroy()
  draw.material_ubo.destroy()
  match draw.up_ubo {
    Some(buffer) => buffer.destroy()
    None => ()
  }
  match draw.uv_tx_ubo {
    Some(buffer) => buffer.destroy()
    None => ()
  }
  for texture in draw.textures {
    let _ = @texture.release_texture(texture)
  }
}

///|
fn RenderTask::sync_draws(self : RenderTask, gpu : TaskGpu) -> Unit {
  let renderables = self.effective_renderables()
  let (light_mode, single_type) = light_config(self.scene)
  let max = max_lights()
  let kept : Array[MeshDraw] = []
  for draw in self.draws {
    match find_renderable(renderables, draw.renderable_id) {
      Some(renderable) =>
        if variant_key(
            renderable.kind,
            renderable.features,
            renderable.features2,
            renderable.mesh_features,
            renderable.uv2_mask,
            packing_key(renderable.mesh),
            light_mode,
            single_type,
            max,
            self.scene.pbr_scene_features(),
          ) ==
          draw.variant_key &&
          draw.generation == renderable.generation &&
          @material.materials_equal(draw.material, renderable.material) {
          kept.push(draw)
        } else {
          self.release_draw(draw)
        }
      None => self.release_draw(draw)
    }
  }
  let ordered : Array[MeshDraw] = []
  for renderable in renderables {
    match find_draw(kept, renderable.id) {
      Some(draw) => ordered.push(draw)
      None => {
        let draw = self.create_draw(gpu, renderable, light_mode, single_type)
        ordered.push(draw)
      }
    }
  }
  self.draws.clear()
  for draw in ordered {
    self.draws.push(draw)
  }
}

///|
fn RenderTask::ensure_attachments(
  self : RenderTask,
  width : Int32,
  height : Int32,
) -> Unit {
  let device = self.engine.device
  let rt = self.config.rt
  if !rt.eager && (!rt.built || rt.width != width || rt.height != height) {
    build_render_target(rt, device, width, height)
  }
  match self.config.rst {
    Some(rst) =>
      if !rst.eager &&
        (!rst.built || rst.width != width || rst.height != height) {
        build_render_target(rst, device, width, height)
      }
    None => ()
  }
  let depth = self.depth_rt
  if !depth.built || depth.width != width || depth.height != height {
    build_render_target(depth, device, width, height)
  }
}

///|
/// Returns the freshly built depth view. Skipped for coverage: `depth_rt` is
/// always constructed with `d_format = Some(Depth24Plus)` and built at a
/// positive size immediately before this call, so `None` is unreachable.
#coverage.skip
fn require_depth_view(view : @gpu.TextureView?) -> @gpu.TextureView {
  view.unwrap()
}

///|
fn RenderTask::execute_frame(self : RenderTask) -> Int32 {
  if !self.enabled {
    return 0
  }
  let gpu = self.record_resources()
  let encoder = match self.engine.current_encoder {
    Some(encoder) => encoder
    None => return 0
  }
  let (width, height) = self.config.rt.resolve_size()
  if width <= 0 || height <= 0 {
    return 0
  }
  self.ensure_attachments(width, height)
  let color_view = match self.config.rt.color_view {
    Some(view) => view
    None => return 0
  }
  let depth_view = require_depth_view(self.depth_rt.depth_view)
  let resolve_view = match self.config.rst {
    Some(rst) => rst.color_view
    None => None
  }
  let clear = self.config.clr.unwrap_or(true)
  let depth_clear = self.config.depth_clear.unwrap_or(true)
  let clear_value = match self.config.clr_color {
    Some(color) => color
    None => self.scene.clear_color
  }
  self.sync_draws(gpu)
  self.sync_background_draws(gpu)
  let queue = self.engine.device.queue()
  let camera = match self.config.cam {
    Some(camera) => Some(camera)
    None => self.scene.camera
  }
  let format = self.config.rt.descriptor.format.unwrap_or(
    self.scene.surface.format,
  )
  let samples = self.config.rt.descriptor.samples
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: self.config.name,
    color_attachments: [
      Some(@gpu.RenderPassColorAttachment::{
        view: color_view,
        resolve_target: resolve_view,
        clear_value,
        load_op: if clear {
          @gpu.LoadOp::Clear
        } else {
          @gpu.LoadOp::Load
        },
        store_op: @gpu.StoreOp::Store,
        depth_slice: None,
      }),
    ],
    depth_stencil_attachment: Some(@gpu.RenderPassDepthStencilAttachment::{
      view: depth_view,
      depth_clear_value: Some(0.0),
      depth_load_op: Some(
        if depth_clear {
          @gpu.LoadOp::Clear
        } else {
          @gpu.LoadOp::Load
        },
      ),
      depth_store_op: Some(@gpu.StoreOp::Store),
      depth_read_only: false,
      stencil_clear_value: None,
      stencil_load_op: None,
      stencil_store_op: None,
      stencil_read_only: false,
    }),
    occlusion_query_set: None,
    timestamp_writes: None,
    max_draw_count: None,
  })
  let mut draws = 0
  match camera {
    None => ()
    Some(cam) => {
      let aspect = width.to_double() / height.to_double()
      write_scene_ubo(
        queue,
        gpu.scene_ubo,
        get_view_projection_matrix(cam, aspect),
        get_view_matrix(cam),
        get_camera_position(cam),
        self.scene.surface.width,
        self.scene.surface.height,
        self.scene,
      )
      write_lights_ubo(queue, gpu.lights_ubo, self.scene.lights)
      pass.set_bind_group(0, Some(gpu.scene_bind_group))
      let plan = self.build_draw_plan()
      for item in plan {
        if item.is_bg {
          self.execute_background_draw(pass, item.index, format, samples)
          draws += 1
        } else {
          let draw = self.draws[item.index]
          let mesh = draw.mesh
          if !mesh.visible() || mesh.disposed {
            continue
          }
          write_mesh_ubo(
            queue,
            draw.world_ubo,
            mesh.world_matrix(),
            self.scene.lights.length(),
          )
          let version = @material.material_ubo_version(draw.material)
          if version != draw.last_ubo_version {
            write_material_ubo_values(
              draw.material,
              draw.variant.composed,
              draw.material_ubo,
              queue,
            )
            draw.last_ubo_version = version
          }
          let pipeline = self.pipeline_for(
            draw.variant,
            format,
            samples,
            draw.transparent,
            draw.double_sided,
            draw.mesh_features,
          )
          pass.set_pipeline(pipeline)
          pass.set_bind_group(1, Some(draw.bind_group))
          let has_instance_color = (
              draw.mesh_features & @material.MSH_HAS_INSTANCE_COLOR
            ) !=
            0
          let draw_args = match mesh.thin_instances {
            Some(ti) =>
              sync_thin_instance_for_draw(
                self.engine,
                ti,
                has_instance_color,
                mesh,
              )
            None => None
          }
          for slot, names in draw.variant.composed.vertex_buffer_attributes {
            let first = names[0]
            if first == "position" {
              pass.set_vertex_buffer(slot, Some(mesh.gpu.positions))
            } else if first == "normal" {
              pass.set_vertex_buffer(slot, Some(mesh.gpu.normals))
            } else if first == "uv" {
              pass.set_vertex_buffer(slot, Some(mesh.gpu.uvs))
            } else if first == "tangent" {
              pass.set_vertex_buffer(slot, Some(mesh.gpu.tangents.unwrap()))
            } else if first == "uv2" {
              pass.set_vertex_buffer(slot, Some(mesh.gpu.uvs2.unwrap()))
            } else if first == "color" {
              pass.set_vertex_buffer(slot, Some(mesh.gpu.colors.unwrap()))
            } else if first == "world0" {
              let ti = mesh.thin_instances.unwrap()
              pass.set_vertex_buffer(slot, Some(ti.gpu_buffer.unwrap()))
            } else if first == "instanceColor" {
              let ti = mesh.thin_instances.unwrap()
              pass.set_vertex_buffer(slot, Some(ti.color_gpu_buffer.unwrap()))
            }
          }
          pass.set_index_buffer(mesh.gpu.indices, mesh.gpu.index_format)
          match mesh.thin_instances {
            Some(ti) =>
              match draw_args {
                Some(args) => pass.draw_indexed_indirect(args, 0L)
                None =>
                  pass.draw_indexed(
                    mesh.gpu.index_count,
                    instance_count=ti.count,
                  )
              }
            None => pass.draw_indexed(mesh.gpu.index_count)
          }
          draws += 1
        }
      }
    }
  }
  pass.end()
  draws
}

///|
fn RenderTask::dispose_resources(self : RenderTask) -> Unit {
  for draw in self.draws {
    self.release_draw(draw)
  }
  self.draws.clear()
  for d in self.bg_draws {
    release_background_draw(d)
  }
  self.bg_draws.clear()
  self.explicit_renderables.clear()
  match self.gpu {
    Some(gpu) => {
      for variant in gpu.variants {
        for entry in variant.pipelines {
          entry.1.release()
        }
        variant.pipelines.clear()
        variant.pipeline_layout.release()
        variant.group1_layout.release()
        variant.vertex_module.release()
        variant.fragment_module.release()
      }
      gpu.variants.clear()
      gpu.scene_bind_group.release()
      gpu.scene_ubo.destroy()
      gpu.lights_ubo.destroy()
      let _ = @texture.release_texture(gpu.white_texture)
      gpu.group0_layout.release()
    }
    None => ()
  }
  self.gpu = None
  dispose_render_target(Some(self.depth_rt))
  dispose_render_target(Some(self.config.rt))
  match self.config.rst {
    Some(rst) => dispose_render_target(Some(rst))
    None => ()
  }
}

///|
pub impl Task for RenderTask with fn task_id(self) -> Int32 {
  self.id
}

///|
pub impl Task for RenderTask with fn name(self) -> String {
  self.config.name
}

///|
pub impl Task for RenderTask with fn engine(self) -> EngineContext {
  self.engine
}

///|
pub impl Task for RenderTask with fn scene(self) -> SceneContext? {
  Some(self.scene)
}

///|
pub impl Task for RenderTask with fn record(self) -> Unit {
  let gpu = self.record_resources()
  self.sync_draws(gpu)
  self.sync_background_draws(gpu)
}

///|
pub impl Task for RenderTask with fn execute(self) -> Int32? {
  Some(self.execute_frame())
}

///|
pub impl Task for RenderTask with fn dispose(self) -> Unit {
  self.dispose_resources()
}

///|
pub extend RenderTask with Task::{
  task_id,
  name,
  engine,
  scene,
  record,
  execute,
  dispose,
}
