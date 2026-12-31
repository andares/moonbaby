// Shadow caster render path: no-color / ESM material views over source or
// terminal caster materials, preserving vertex features and soft transparency.

///|
pub struct CasterVariant {
  key : String
  composed : @shader.ComposedShader
  group1_layout : @gpu.BindGroupLayout
  vertex_module : @gpu.ShaderModule
  fragment_module : @gpu.ShaderModule
  pipeline_layout : @gpu.PipelineLayout
  pipelines : Array[(String, @gpu.RenderPipeline)]
}

///|
pub struct CasterDraw {
  mesh : Mesh
  mesh_id : Int32
  terminal_material : @material.Material
  features : Int32
  features2 : Int32
  soft_transparent : Bool
  mesh_features : Int32
  variant_key : String
  variant : CasterVariant
  world_ubo : @gpu.Buffer
  material_ubo : @gpu.Buffer
  up_ubo : @gpu.Buffer?
  uv_tx_ubo : @gpu.Buffer?
  bind_group : @gpu.BindGroup
  textures : Array[@texture.Texture2D]
  skeleton_bone_view : @gpu.TextureView?
  mut last_ubo_version : Int32
}

///|
pub struct ShadowGeneratorTaskState {
  group0_layout : @gpu.BindGroupLayout
  scene_ubos : Array[@gpu.Buffer]
  lights_ubo : @gpu.Buffer
  scene_bgs : Array[@gpu.BindGroup]
  white_texture : @texture.Texture2D
  variants : Array[CasterVariant]
  draws : Array[CasterDraw]
  mut last_scene_matrices : Array[@math.Mat4]
}

///|
fn shadow_uniform_buffer_size(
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
fn create_shadow_generator_task_state(
  engine : EngineContext,
  sg : ShadowGenerator,
) -> ShadowGeneratorTaskState {
  let device = engine.device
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
      label="shadow-group0",
    ),
  )
  let count = if sg.kind == Omni { 6 } else { 1 }
  let scene_ubos : Array[@gpu.Buffer] = []
  let scene_bgs : Array[@gpu.BindGroup] = []
  let lights_ubo = shadow_uniform_buffer_size(
    device,
    16 + max_lights() * 64,
    "shadow-lights",
  )
  for _ in 0..<count {
    let scene_ubo = shadow_uniform_buffer_size(device, 368, "shadow-scene")
    scene_ubos.push(scene_ubo)
    scene_bgs.push(
      device.create_bind_group(@gpu.BindGroupDescriptor::{
        label: "shadow-scene-bg",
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
      }),
    )
  }
  let white = try! @texture.create_texture_2d_from_pixels(
    device,
    Some(b"\xff\xff\xff\xff"),
    1,
    1,
  )
  ShadowGeneratorTaskState::{
    group0_layout,
    scene_ubos,
    lights_ubo,
    scene_bgs,
    white_texture: white,
    variants: [],
    draws: [],
    last_scene_matrices: [],
  }
}

///|
fn shadow_material_features(
  material : @material.Material,
  esm : Bool,
) -> (Int32, Int32) {
  match material {
    @material.Material::Standard(props) => {
      let base = @material.standard_material_features(props)
      let f = if esm {
        (base.features & (@material.STD_MATERIAL_ALPHA_BLEND ^ -1)) |
        @material.STD_ESM_SHADOW_OUTPUT
      } else {
        base.features | @material.STD_NO_COLOR_OUTPUT
      }
      (f, base.features2)
    }
    @material.Material::Pbr(props) => {
      let base = @material.pbr_material_features(props)
      let f = base.features &
        ((@material.PBR_HAS_ALPHA_BLEND | @material.PBR_HAS_NORMAL_MAP) ^ -1)
      let f2 = if esm {
        base.features2 | @material.PBR2_ESM_SHADOW_OUTPUT
      } else {
        base.features2 | @material.PBR2_NO_COLOR_OUTPUT
      }
      (f, f2)
    }
  }
}

///|
fn shadow_soft_transparent(material : @material.Material) -> Bool {
  match material {
    @material.Material::Standard(props) => props._soft_transparent_shadow
    @material.Material::Pbr(props) => props._soft_transparent_shadow
  }
}

///|
fn shadow_uv2_mask(material : @material.Material) -> Int32 {
  match material {
    @material.Material::Pbr(props) => @material.pbr_uv2_mask(props)
    _ => 0
  }
}

///|
fn shadow_caster_variant_key(
  material : @material.Material,
  features : Int32,
  features2 : Int32,
  mesh : Mesh,
  mesh_features : Int32,
  esm : Bool,
  soft : Bool,
  uv2_mask : Int32,
) -> String {
  let family = match material {
    @material.Material::Standard(_) => "std"
    @material.Material::Pbr(_) => "pbr"
  }
  family +
  (if family == "std" &&
    (mesh_features & @material.MSH_HAS_SKELETON) != 0 &&
    @material.standard_skeleton_is_enabled() {
    ":stdsk"
  } else {
    ""
  }) +
  (if esm { ":esm" } else { ":nc" }) +
  ":" +
  features.to_string() +
  ":" +
  features2.to_string() +
  ":" +
  mesh_features.to_string() +
  ":" +
  packing_key(mesh) +
  ":" +
  uv2_mask.to_string() +
  (if soft { ":soft" } else { "" })
}

///|
fn shadow_variant_compose(
  material : @material.Material,
  mesh : Mesh,
  features : Int32,
  features2 : Int32,
  mesh_features : Int32,
  uv2_mask : Int32,
  soft : Bool,
) -> @shader.ComposedShader {
  let composed = match material {
    @material.Material::Standard(_) => {
      let fragments = if (features & @material.STD_HAS_UV_TRANSFORM) != 0 {
        [@material.standard_uv_transform_fragment(features)]
      } else {
        []
      }
      @material.compose_standard_shader(
        features,
        fragments~,
        mesh_features~,
        soft_transparent=soft,
      )
    }
    @material.Material::Pbr(_) =>
      @material.compose_pbr_shader(
        features,
        features2,
        0,
        "",
        mesh_features~,
        uv2_mask~,
        soft_transparent=soft,
      )
  }
  with_mesh_packing(composed, mesh)
}

///|
fn caster_pipeline_for(
  engine : EngineContext,
  state : ShadowGeneratorTaskState,
  draw : CasterDraw,
  variant : CasterVariant,
) -> @gpu.RenderPipeline {
  let esm_target = (draw.features & @material.STD_ESM_SHADOW_OUTPUT) != 0 ||
    (draw.features2 & @material.PBR2_ESM_SHADOW_OUTPUT) != 0
  let target_key = (if esm_target { "esm" } else { "none" }) +
    ":" +
    draw.mesh_features.to_string()
  for entry in variant.pipelines {
    if entry.0 == target_key {
      return entry.1
    }
  }
  let esm = esm_target
  let topo_index = (draw.mesh_features >> @material.MSH_TOPOLOGY_SHIFT) & 7
  let topology = match topo_index {
    1 => @gpu.PrimitiveTopology::PointList
    2 => @gpu.PrimitiveTopology::LineList
    3 => @gpu.PrimitiveTopology::LineStrip
    4 => @gpu.PrimitiveTopology::TriangleStrip
    _ => @gpu.PrimitiveTopology::TriangleList
  }
  let strip_format = if topo_index == 3 || topo_index == 4 {
    Some(
      if (draw.mesh_features & @material.MSH_INDEX_U32) != 0 {
        @gpu.IndexFormat::Uint32
      } else {
        @gpu.IndexFormat::Uint16
      },
    )
  } else {
    None
  }
  let double_sided = match draw.terminal_material {
    @material.Material::Standard(_) =>
      (draw.features & @material.STD_DOUBLE_SIDED) != 0
    @material.Material::Pbr(_) =>
      (draw.features & @material.PBR_HAS_DOUBLE_SIDED) != 0
  }
  let cull_mode = topology_cull_mode(topo_index, double_sided)
  let front_face = if (draw.mesh_features & @material.MSH_REVERSE_WINDING) != 0 {
    @gpu.FrontFace::Cw
  } else {
    @gpu.FrontFace::Ccw
  }
  let vertex_buffers : Array[@gpu.VertexBufferLayout?] = []
  for layout in variant.composed.vertex_buffer_layouts {
    vertex_buffers.push(Some(layout))
  }
  let targets : Array[@gpu.ColorTargetState?] = if esm {
    [
      Some(@gpu.ColorTargetState::{
        format: @gpu.TextureFormat::Rgba16Float,
        blend: None,
        write_mask: @gpu.COLOR_WRITE_ALL,
      }),
    ]
  } else {
    []
  }
  let pipeline = engine.device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "shadow-caster-" + variant.key,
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
        @gpu.TextureFormat::Depth32Float,
        depth_write_enabled=true,
        depth_compare=@gpu.CompareFunction::LessEqual,
      ),
    ),
    multisample: @gpu.MultisampleState::{
      count: 1,
      mask: 0xffffffff,
      alpha_to_coverage_enabled: false,
    },
    fragment: Some(@gpu.FragmentState::{
      shader_module: variant.fragment_module,
      entry_point: Some("main"),
      targets,
      constants: [],
    }),
  })
  let _ = state
  variant.pipelines.push((target_key, pipeline))
  pipeline
}

///|
fn find_shadow_variant(
  state : ShadowGeneratorTaskState,
  key : String,
) -> CasterVariant? {
  for variant in state.variants {
    if variant.key == key {
      return Some(variant)
    }
  }
  None
}

///|
fn shadow_texture_pair(
  texture : @texture.Texture2D?,
  fallback : @texture.Texture2D,
) -> (@gpu.TextureView, @gpu.Sampler) {
  match texture {
    Some(tex) => (tex.view, tex.sampler)
    None => (fallback.view, fallback.sampler)
  }
}

///|
fn create_shadow_variant(
  engine : EngineContext,
  state : ShadowGeneratorTaskState,
  material : @material.Material,
  mesh : Mesh,
  features : Int32,
  features2 : Int32,
  mesh_features : Int32,
  uv2_mask : Int32,
  esm : Bool,
  soft : Bool,
) -> CasterVariant {
  let key = shadow_caster_variant_key(
    material, features, features2, mesh, mesh_features, esm, soft, uv2_mask,
  )
  let composed = shadow_variant_compose(
    material, mesh, features, features2, mesh_features, uv2_mask, soft,
  )
  let device = engine.device
  let group1_layout = device.create_bind_group_layout(
    composed.mesh_bgl_descriptor,
  )
  let vertex_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(
      composed.vertex_wgsl,
      label="shadow-vs-" + key,
    ),
  )
  let fragment_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(
      composed.fragment_wgsl,
      label="shadow-fs-" + key,
    ),
  )
  let pipeline_layout = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new(
      [Some(state.group0_layout), Some(group1_layout)],
      label="shadow-layout-" + key,
    ),
  )
  let variant = CasterVariant::{
    key,
    composed,
    group1_layout,
    vertex_module,
    fragment_module,
    pipeline_layout,
    pipelines: [],
  }
  state.variants.push(variant)
  variant
}

///|
fn create_shadow_caster_draw(
  engine : EngineContext,
  sg : ShadowGenerator,
  state : ShadowGeneratorTaskState,
  mesh : Mesh,
) -> CasterDraw? {
  let source_material = match mesh.material {
    Some(m) => m
    None => return None
  }
  let terminal = @material.resolve_shadow_caster_material(source_material)
  let esm = sg.kind == Esm
  let (features, features2) = shadow_material_features(terminal, esm)
  let soft = shadow_soft_transparent(terminal)
  let mesh_features = mesh_features_of(mesh) &
    (@material.MSH_RECEIVE_SHADOWS ^ -1)
  let uv2_mask = shadow_uv2_mask(terminal)
  let key = shadow_caster_variant_key(
    terminal, features, features2, mesh, mesh_features, esm, soft, uv2_mask,
  )
  let variant = match find_shadow_variant(state, key) {
    Some(v) => v
    None =>
      create_shadow_variant(
        engine, state, terminal, mesh, features, features2, mesh_features, uv2_mask,
        esm, soft,
      )
  }
  let device = engine.device
  let queue = device.queue()
  let max = max_lights()
  let world_ubo = shadow_uniform_buffer_size(
    device,
    80 + (max + 3) / 4 * 16,
    mesh.name() + "-shadow-world",
  )
  let material_bytes = match terminal {
    @material.Material::Pbr(_) =>
      variant.composed.material_ubo_spec.unwrap().total_bytes
    _ => 96
  }
  let material_ubo = shadow_uniform_buffer_size(
    device,
    material_bytes,
    mesh.name() + "-shadow-material",
  )
  let mut up : @gpu.Buffer? = None
  let mut uv_tx : @gpu.Buffer? = None
  let textures : Array[@texture.Texture2D] = []
  match terminal {
    @material.Material::Standard(props) => {
      if (features & @material.STD_NEEDS_UV) != 0 {
        let buffer = shadow_uniform_buffer_size(
          device,
          16,
          mesh.name() + "-shadow-up",
        )
        let data = @material.write_standard_uv_transform_data(props)
        let bytes = @buffer.Buffer::Buffer(capacity=16)
        for v in data {
          bytes.write_float_le(@float.Float::from_double(v))
        }
        queue.write_buffer(buffer, 0L, bytes.to_bytes())
        up = Some(buffer)
      }
      if (features & @material.STD_HAS_UV_TRANSFORM) != 0 {
        let buffer = shadow_uniform_buffer_size(
          device,
          224,
          mesh.name() + "-shadow-uvtx",
        )
        let data = @material.write_standard_uv_transform_channels(props)
        let bytes = @buffer.Buffer::Buffer(capacity=224)
        for v in data {
          bytes.write_float_le(@float.Float::from_double(v))
        }
        queue.write_buffer(buffer, 0L, bytes.to_bytes())
        uv_tx = Some(buffer)
      }
      if (features & @material.STD_HAS_DIFFUSE_TEXTURE) != 0 {
        match props.diffuse_texture {
          Some(tex) => {
            @texture.acquire_texture(tex)
            textures.push(tex)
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
          Some(tex) => {
            @texture.acquire_texture(tex)
            textures.push(tex)
          }
          None => ()
        }
      }
    }
  }
  write_material_ubo_values(terminal, variant.composed, material_ubo, queue)
  let entries : Array[@gpu.BindGroupEntry] = []
  entries.push(@gpu.BindGroupEntry::{
    binding: 0,
    resource: @gpu.BindingResource::Buffer(@gpu.BufferBinding::new(world_ubo)),
  })
  let mut binding = 1
  let skeleton_bone_view = match mesh.skeleton {
    Some(skeleton) =>
      skeleton_bone_view_if_enabled(
        skeleton,
        mesh_features,
        match terminal {
          @material.Material::Pbr(_) => true
          @material.Material::Standard(_) =>
            @material.standard_skeleton_is_enabled()
        },
      )
    None => None
  }
  let morph_buffers = match mesh.morph_targets {
    // mesh_features_of always sets MSH_HAS_MORPH_TARGETS when morph targets exist.
    Some(morph) => Some((morph.deltas_buffer, morph.weights_buffer))
    None => None
  }
  match terminal {
    @material.Material::Pbr(props) => {
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(material_ubo),
        ),
      })
      binding += 1
      match morph_buffers {
        Some((deltas, weights)) => {
          entries.push(@gpu.BindGroupEntry::{
            binding,
            resource: @gpu.BindingResource::Buffer(
              @gpu.BufferBinding::new(deltas),
            ),
          })
          binding += 1
          entries.push(@gpu.BindGroupEntry::{
            binding,
            resource: @gpu.BindingResource::Buffer(
              @gpu.BufferBinding::new(weights),
            ),
          })
          binding += 1
        }
        None => ()
      }
      match skeleton_bone_view {
        Some(view) => {
          entries.push(@gpu.BindGroupEntry::{
            binding,
            resource: @gpu.BindingResource::TextureView(view),
          })
          binding += 1
        }
        None => ()
      }
      let (base_view, base_sampler) = shadow_texture_pair(
        props.base_color_texture,
        state.white_texture,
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
      let (orm_view, orm_sampler) = shadow_texture_pair(
        props.orm_texture,
        state.white_texture,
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
      let occlusion_uv2 = (mesh_features & @material.MSH_HAS_UV2) != 0 &&
        (uv2_mask & 32) != 0
      let occlusion_split = (features2 & @material.PBR2_OCCL_UV_SPLIT) != 0
      if (features & @material.PBR_HAS_OCCLUSION) != 0 &&
        (occlusion_uv2 || occlusion_split) {
        let (view, sampler) = shadow_texture_pair(
          props.occlusion_texture,
          state.white_texture,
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
      if (features & @material.PBR_HAS_EMISSIVE) != 0 {
        let (view, sampler) = shadow_texture_pair(
          props.emissive_texture,
          state.white_texture,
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
      if esm {
        entries.push(@gpu.BindGroupEntry::{
          binding,
          resource: @gpu.BindingResource::Buffer(
            @gpu.BufferBinding::new(sg.shadow_params_ubo.unwrap()),
          ),
        })
      }
    }
    @material.Material::Standard(props) => {
      match morph_buffers {
        Some((deltas, weights)) => {
          entries.push(@gpu.BindGroupEntry::{
            binding,
            resource: @gpu.BindingResource::Buffer(
              @gpu.BufferBinding::new(deltas),
            ),
          })
          binding += 1
          entries.push(@gpu.BindGroupEntry::{
            binding,
            resource: @gpu.BindingResource::Buffer(
              @gpu.BufferBinding::new(weights),
            ),
          })
          binding += 1
        }
        None => ()
      }
      entries.push(@gpu.BindGroupEntry::{
        binding,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(material_ubo),
        ),
      })
      binding += 1
      if (features & @material.STD_HAS_DIFFUSE_TEXTURE) != 0 {
        let (view, sampler) = shadow_texture_pair(
          props.diffuse_texture,
          state.white_texture,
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
      if esm {
        entries.push(@gpu.BindGroupEntry::{
          binding,
          resource: @gpu.BindingResource::Buffer(
            @gpu.BufferBinding::new(sg.shadow_params_ubo.unwrap()),
          ),
        })
        binding += 1
      }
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
      if (features & @material.STD_HAS_CUBE_REFLECTION) != 0 {
        match @material.get_standard_reflection_cube_texture(props) {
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
      match skeleton_bone_view {
        Some(view) => {
          entries.push(@gpu.BindGroupEntry::{
            binding,
            resource: @gpu.BindingResource::TextureView(view),
          })
          binding += 1
        }
        None => ()
      }
    }
  }
  let _ = binding
  let bind_group = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: mesh.name() + "-shadow-bg",
    layout: variant.group1_layout,
    entries,
  })
  Some(CasterDraw::{
    mesh,
    mesh_id: mesh.entity_id,
    terminal_material: terminal,
    features,
    features2,
    soft_transparent: soft,
    mesh_features,
    variant_key: variant.key,
    variant,
    world_ubo,
    material_ubo,
    up_ubo: up,
    uv_tx_ubo: uv_tx,
    bind_group,
    textures,
    skeleton_bone_view,
    last_ubo_version: @material.material_ubo_version(terminal),
  })
}

///|
fn retire_caster_draw(engine : EngineContext, draw : CasterDraw) -> Unit {
  let bind_group = draw.bind_group
  let world_ubo = draw.world_ubo
  let material_ubo = draw.material_ubo
  let up_ubo = draw.up_ubo
  let uv_tx_ubo = draw.uv_tx_ubo
  let textures = draw.textures.copy()
  let skeleton_bone_view = draw.skeleton_bone_view
  retire_gpu_resource(engine, fn() {
    match skeleton_bone_view {
      Some(view) => view.release()
      None => ()
    }
    bind_group.release()
    world_ubo.destroy()
    material_ubo.destroy()
    match up_ubo {
      Some(b) => b.destroy()
      None => ()
    }
    match uv_tx_ubo {
      Some(b) => b.destroy()
      None => ()
    }
    for texture in textures {
      let _ = @texture.release_texture(texture)
    }
  })
}

///|
fn dispose_shadow_generator_task_state(
  engine : EngineContext,
  state : ShadowGeneratorTaskState,
) -> Unit {
  for draw in state.draws {
    retire_caster_draw(engine, draw)
  }
  let variants = state.variants.copy()
  let group0 = state.group0_layout
  let scene_ubos = state.scene_ubos.copy()
  let lights_ubo = state.lights_ubo
  let scene_bgs = state.scene_bgs.copy()
  let white = state.white_texture
  retire_gpu_resource(engine, fn() {
    for bg in scene_bgs {
      bg.release()
    }
    for ubos in scene_ubos {
      ubos.destroy()
    }
    lights_ubo.destroy()
    for variant in variants {
      for entry in variant.pipelines {
        entry.1.release()
      }
      variant.pipeline_layout.release()
      variant.group1_layout.release()
      variant.vertex_module.release()
      variant.fragment_module.release()
    }
    group0.release()
    let _ = @texture.release_texture(white)
  })
}

///|
fn ensure_shadow_caster_draws(
  engine : EngineContext,
  sg : ShadowGenerator,
  state : ShadowGeneratorTaskState,
) -> Bool {
  let casters = sg.casters
  let kept : Array[CasterDraw] = []
  let stale : Array[CasterDraw] = []
  let mut any_new = false
  for draw in state.draws {
    let mut still = false
    for mesh in casters {
      if mesh.entity_id == draw.mesh_id && !mesh.disposed {
        match mesh.material {
          Some(m) => {
            let terminal = @material.resolve_shadow_caster_material(m)
            let esm = sg.kind == Esm
            let (features, features2) = shadow_material_features(terminal, esm)
            let soft = shadow_soft_transparent(terminal)
            let mesh_features = mesh_features_of(mesh) &
              (@material.MSH_RECEIVE_SHADOWS ^ -1)
            let uv2_mask = shadow_uv2_mask(terminal)
            let key = shadow_caster_variant_key(
              terminal, features, features2, mesh, mesh_features, esm, soft, uv2_mask,
            )
            if key == draw.variant_key &&
              @material.materials_equal(terminal, draw.terminal_material) {
              still = true
            }
          }
          None => ()
        }
      }
    }
    if still {
      kept.push(draw)
    } else {
      stale.push(draw)
      any_new = true
    }
  }
  let next : Array[CasterDraw] = []
  for mesh in casters {
    if mesh.disposed {
      continue
    }
    let mut found : CasterDraw? = None
    for draw in kept {
      if draw.mesh_id == mesh.entity_id {
        found = Some(draw)
      }
    }
    match found {
      Some(d) => next.push(d)
      None => {
        any_new = true
        match create_shadow_caster_draw(engine, sg, state, mesh) {
          Some(d) => next.push(d)
          None => ()
        }
      }
    }
  }
  state.draws.clear()
  for d in next {
    state.draws.push(d)
  }
  // Make all replacement bind groups/texture references before queueing the
  // old packets for fence-gated destruction.
  for draw in stale {
    retire_caster_draw(engine, draw)
  }
  any_new
}

///|
fn write_shadow_scene_matrix(
  engine : EngineContext,
  buffer : @gpu.Buffer,
  matrix : @math.Mat4,
) -> Unit {
  let out = @buffer.Buffer::Buffer(capacity=368)
  for i in 0..<16 {
    out.write_float_le(@float.Float::from_double(matrix[i]))
  }
  for _ in 0..<76 {
    out.write_float_le(@float.Float::from_double(0.0))
  }
  engine.device.queue().write_buffer(buffer, 0L, out.to_bytes())
}

///|
fn draw_shadow_casters(
  engine : EngineContext,
  sg : ShadowGenerator,
  state : ShadowGeneratorTaskState,
  encoder : @gpu.CommandEncoder,
  scene_bg : @gpu.BindGroup,
  esm : Bool,
  color_view : @gpu.TextureView?,
  depth_view : @gpu.TextureView,
) -> Int32 {
  let clear_value = @gpu.Color::new(0.0, 0.0, 0.0, a=0.0)
  let color_attachments : Array[@gpu.RenderPassColorAttachment?] = match
    color_view {
    Some(view) =>
      [
        Some(@gpu.RenderPassColorAttachment::{
          view,
          resolve_target: None,
          clear_value,
          load_op: @gpu.LoadOp::Clear,
          store_op: @gpu.StoreOp::Store,
          depth_slice: None,
        }),
      ]
    None => []
  }
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "shadow-caster",
    color_attachments,
    depth_stencil_attachment: Some(@gpu.RenderPassDepthStencilAttachment::{
      view: depth_view,
      depth_clear_value: Some(1.0),
      depth_load_op: Some(@gpu.LoadOp::Clear),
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
  pass.set_bind_group(0, Some(scene_bg))
  let mut draws = 0
  let queue = engine.device.queue()
  let _ = sg
  for draw in state.draws {
    let mesh = draw.mesh
    if mesh.disposed || !mesh.visible() {
      continue
    }
    write_mesh_ubo(queue, draw.world_ubo, mesh.world_matrix(), [])
    let version = @material.material_ubo_version(draw.terminal_material)
    if version != draw.last_ubo_version {
      write_material_ubo_values(
        draw.terminal_material,
        draw.variant.composed,
        draw.material_ubo,
        queue,
      )
      draw.last_ubo_version = version
    }
    let pipeline = caster_pipeline_for(engine, state, draw, draw.variant)
    pass.set_pipeline(pipeline)
    pass.set_bind_group(1, Some(draw.bind_group))
    let has_color = (draw.mesh_features & @material.MSH_HAS_INSTANCE_COLOR) != 0
    let draw_args = match mesh.thin_instances {
      Some(ti) => sync_thin_instance_for_draw(engine, ti, has_color, mesh)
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
      } else if first == "uv2" {
        pass.set_vertex_buffer(slot, Some(mesh.gpu.uvs2.unwrap()))
      } else if first == "color" {
        pass.set_vertex_buffer(slot, Some(mesh.gpu.colors.unwrap()))
      } else if first == "joints" {
        pass.set_vertex_buffer(slot, Some(mesh.skeleton.unwrap().joints_buffer))
      } else if first == "weights" {
        pass.set_vertex_buffer(
          slot,
          Some(mesh.skeleton.unwrap().weights_buffer),
        )
      } else if first == "joints1" {
        pass.set_vertex_buffer(
          slot,
          Some(mesh.skeleton.unwrap().joints1_buffer.unwrap()),
        )
      } else if first == "weights1" {
        pass.set_vertex_buffer(
          slot,
          Some(mesh.skeleton.unwrap().weights1_buffer.unwrap()),
        )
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
            pass.draw_indexed(mesh.gpu.index_count, instance_count=ti.count)
        }
      None => pass.draw_indexed(mesh.gpu.index_count)
    }
    draws += 1
  }
  pass.end()
  let _ = esm
  draws
}

///|
fn render_shadow_blur_pass(
  encoder : @gpu.CommandEncoder,
  pipeline : @gpu.RenderPipeline,
  target_view : @gpu.TextureView,
  bg : @gpu.BindGroup,
) -> Unit {
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "shadow-blur",
    color_attachments: [
      Some(@gpu.RenderPassColorAttachment::{
        view: target_view,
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
  pass.set_bind_group(0, Some(bg))
  pass.draw(3)
  pass.end()
}

///|
pub fn render_shadow_generator(
  engine : EngineContext,
  sg : ShadowGenerator,
) -> Int32 {
  if !sg.enabled {
    return 0
  }
  // An empty caster set still renders its clear pass (and ESM blur) when
  // dirty; otherwise receivers would keep sampling the previous shadow map.
  let encoder = match engine.current_encoder {
    Some(e) => e
    None => return 0
  }
  let state = match sg.task_state {
    Some(s) => s
    None => {
      let created = create_shadow_generator_task_state(engine, sg)
      sg.task_state = Some(created)
      created
    }
  }
  let caster_changed = ensure_shadow_caster_draws(engine, sg, state)
  let caster_version = shadow_caster_version_with_deform(
    sg.casters,
    sg.morph_target_shadows_enabled,
    sg.skeleton_shadows_enabled,
  )
  if !caster_changed && !shadow_light_matrix_dirty(sg, caster_version) {
    return 0
  }
  match sg.kind {
    Omni => {
      let kernel = sg.filtering_quality.kernel_size()
      let focal = (sg.map_size - (kernel + 1)).to_double() /
        sg.map_size.to_double()
      let (lm, views, projs) = shadow_write_omni_matrices(
        sg.light,
        sg.near,
        sg.far,
        focal,
      )
      for i in 0..<16 {
        sg.light_matrix[i] = lm[i]
      }
      sg.omni_light_views = views
      sg.omni_face_projections = projs
      sg.depth_values[0] = sg.far / (sg.far - sg.near) - sg.bias * 0.5
      sg.depth_values[1] = -(sg.far * sg.near) / (sg.far - sg.near)
      sg.shadows_info[1] = sg.map_size.to_double()
      sg.shadows_info[2] = kernel.to_double()
      sg.shadows_info[3] = 0.5 * focal
    }
    Pcf => {
      let (view, vp) = match sg.light {
        Light::Spot(_) => shadow_compute_spot_matrix(sg.light, sg.near, sg.far)
        _ =>
          if sg.morph_target_shadows_enabled || sg.skeleton_shadows_enabled {
            shadow_compute_directional_matrix_expanded(
              sg.light,
              sg.casters,
              sg.ortho_min_z,
              sg.ortho_max_z,
              sg.morph_target_shadows_enabled,
              sg.skeleton_shadows_enabled,
            )
          } else {
            shadow_compute_directional_matrix(
              sg.light,
              sg.casters,
              sg.ortho_min_z,
              sg.ortho_max_z,
            )
          }
      }
      let _ = view
      for i in 0..<16 {
        sg.light_matrix[i] = vp[i]
      }
    }
    Esm => {
      let (_view, vp) = if sg.morph_target_shadows_enabled ||
        sg.skeleton_shadows_enabled {
        shadow_compute_directional_matrix_expanded(
          sg.light,
          sg.casters,
          sg.ortho_min_z,
          sg.ortho_max_z,
          sg.morph_target_shadows_enabled,
          sg.skeleton_shadows_enabled,
        )
      } else {
        shadow_compute_directional_matrix(
          sg.light,
          sg.casters,
          sg.ortho_min_z,
          sg.ortho_max_z,
        )
      }
      for i in 0..<16 {
        sg.light_matrix[i] = vp[i]
      }
    }
  }
  sg.needs_render = false
  sg.version = sg.version + 1
  write_shadow_params_ubo(sg)
  write_shadow_ubo(sg)
  let mut draws = 0
  match sg.kind {
    Omni =>
      for face in 0..<6 {
        let f = face * 16
        let vp = @math.create_identity_mat4()
        for i in 0..<16 {
          vp[i] = sg.omni_face_projections[f + i]
        }
        write_shadow_scene_matrix(engine, state.scene_ubos[face], vp)
        draws += draw_shadow_casters(
          engine,
          sg,
          state,
          encoder,
          state.scene_bgs[face],
          false,
          None,
          sg.omni_face_views[face],
        )
      }
    Pcf => {
      let raw = @math.create_identity_mat4()
      for i in 0..<16 {
        raw[i] = sg.light_matrix[i]
      }
      let use_bias = match sg.light {
        Light::Point(_) => false
        _ => true
      }
      let biased = if use_bias {
        shadow_bias_view_projection(raw, sg.bias)
      } else {
        raw
      }
      write_shadow_scene_matrix(engine, state.scene_ubos[0], biased)
      draws += draw_shadow_casters(
        engine,
        sg,
        state,
        encoder,
        state.scene_bgs[0],
        false,
        None,
        sg.depth_view.unwrap(),
      )
    }
    Esm => {
      let vp = @math.create_identity_mat4()
      for i in 0..<16 {
        vp[i] = sg.light_matrix[i]
      }
      write_shadow_scene_matrix(engine, state.scene_ubos[0], vp)
      draws += draw_shadow_casters(
        engine,
        sg,
        state,
        encoder,
        state.scene_bgs[0],
        true,
        sg.esm_view,
        sg.esm_depth_view.unwrap(),
      )
      render_shadow_blur_pass(
        encoder,
        sg.blur_pipeline.unwrap(),
        sg.blur_h_view.unwrap(),
        sg.blur_h_bg.unwrap(),
      )
      render_shadow_blur_pass(
        encoder,
        sg.blur_pipeline.unwrap(),
        sg.blur_v_view.unwrap(),
        sg.blur_v_bg.unwrap(),
      )
      draws += 2
    }
  }
  sg.last_caster_version = caster_version
  sg.last_light_version = sg.light.light_version()
  sg.last_visibility_version = shadow_light_visibility_version(sg.light)
  draws
}
