// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/render-shader/render-draw-task.ts, src/material/standard/standard-pipeline.ts.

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
/// Per-mesh GPU state owned by a render task.
struct MeshDraw {
  mesh : Mesh
  world_ubo : @gpu.Buffer
  material_ubo : @gpu.Buffer
  mut bind_group : @gpu.BindGroup
  mut sig : String
  mut texture : @texture.Texture2D?
}

///|
/// The task's shared GPU state, created when the task is recorded.
struct TaskGpu {
  group0_layout : @gpu.BindGroupLayout
  group1_layout : @gpu.BindGroupLayout
  pipeline_layout : @gpu.PipelineLayout
  shaders : Array[(String, @gpu.ShaderModule)]
  scene_ubo : @gpu.Buffer
  lights_ubo : @gpu.Buffer
  scene_bind_group : @gpu.BindGroup
  white_texture : @texture.Texture2D
}

///|
/// A scene-bound task that renders the scene's meshes into its target. The
/// task owns its depth attachment; meshes without a material are skipped.
pub struct RenderTask {
  id : Int32
  config : RenderTaskConfig
  engine : EngineContext
  scene : SceneContext
  mut enabled : Bool
  explicit_meshes : Array[Mesh]
  priv draws : Array[MeshDraw]
  priv mut signature : String
  priv depth_rt : RenderTarget
  priv mut gpu : TaskGpu?
  priv pipelines : Array[(String, @gpu.RenderPipeline)]
}

///|
/// Creates a render task for `scene`. The task owns its depth attachment (S2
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
    draws: [],
    signature: "",
    depth_rt,
    gpu: None,
    pipelines: [],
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
  let group1_layout = device.create_bind_group_layout(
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
          visibility: @gpu.SHADER_STAGE_VERTEX | @gpu.SHADER_STAGE_FRAGMENT,
          resource: @gpu.BindGroupLayoutEntryResource::Buffer(
            @gpu.BufferBindingLayout::default(),
          ),
        },
        @gpu.BindGroupLayoutEntry::{
          binding: 2,
          visibility: @gpu.SHADER_STAGE_FRAGMENT,
          resource: @gpu.BindGroupLayoutEntryResource::Texture(
            @gpu.TextureBindingLayout::default(),
          ),
        },
        @gpu.BindGroupLayoutEntry::{
          binding: 3,
          visibility: @gpu.SHADER_STAGE_FRAGMENT,
          resource: @gpu.BindGroupLayoutEntryResource::Sampler(
            @gpu.SamplerBindingLayout::default(),
          ),
        },
      ],
      label="mesh-material",
    ),
  )
  let pipeline_layout = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new(
      [Some(group0_layout), Some(group1_layout)],
      label="standard",
    ),
  )
  let scene_ubo = uniform_buffer(device, 80L, "scene-ubo")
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
    group1_layout,
    pipeline_layout,
    shaders: [],
    scene_ubo,
    lights_ubo,
    scene_bind_group,
    white_texture,
  }
  self.gpu = Some(gpu)
  gpu
}

///|
/// The meshes this task draws: its explicit list plus the scene's meshes
/// (auto-mirror), without duplicates, hidden or disposed meshes.
fn RenderTask::effective_meshes(self : RenderTask) -> Array[Mesh] {
  let meshes : Array[Mesh] = []
  let seen : Array[Int32] = []
  for mesh in self.explicit_meshes {
    if !mesh.disposed && mesh.visible() && !seen.contains(mesh.id) {
      seen.push(mesh.id)
      meshes.push(mesh)
    }
  }
  for mesh in self.scene.meshes {
    if !mesh.disposed && mesh.visible() && !seen.contains(mesh.id) {
      seen.push(mesh.id)
      meshes.push(mesh)
    }
  }
  meshes
}

///|
fn mesh_signature(meshes : Array[Mesh]) -> String {
  let mut out = ""
  for mesh in meshes {
    out = out + mesh.id.to_string() + ","
  }
  out
}

///|
fn same_texture(a : @texture.Texture2D?, b : @texture.Texture2D?) -> Bool {
  match (a, b) {
    (Some(x), Some(y)) => physical_equal(x, y)
    _ => true
  }
}

///|
/// Whether a mesh's material renders with the diffuse-texture shader variant
/// (a texture is set and the mesh carries UVs).
fn material_textured(
  props : @material.StandardMaterialProps,
  mesh : Mesh,
) -> Bool {
  match (props.diffuse_texture, mesh.gpu.uvs) {
    (Some(_), Some(_)) => true
    _ => false
  }
}

///|
/// Build-group rebuild signature: the material's build-time fields plus
/// whether the texture variant is active. A change rebuilds the mesh's bind
/// group and switches pipeline variants.
fn material_signature(
  props : @material.StandardMaterialProps,
  mesh : Mesh,
) -> String {
  let textured = material_textured(props, mesh)
  let transform = uv_transform(props)
  (if textured { "tex" } else { "plain" }) +
  ":" +
  transform.m00.to_string() +
  "," +
  transform.m01.to_string() +
  "," +
  transform.m10.to_string() +
  "," +
  transform.m11.to_string() +
  "," +
  transform.tx.to_string() +
  "," +
  transform.ty.to_string()
}

///|
fn mesh_bind_group(
  device : @gpu.Device,
  gpu : TaskGpu,
  world_ubo : @gpu.Buffer,
  material_ubo : @gpu.Buffer,
  texture : @texture.Texture2D?,
  label : String,
) -> @gpu.BindGroup {
  let (view, sampler) = match texture {
    Some(t) => (t.view, t.sampler)
    None => (gpu.white_texture.view, gpu.white_texture.sampler)
  }
  device.create_bind_group(@gpu.BindGroupDescriptor::{
    label,
    layout: gpu.group1_layout,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(world_ubo),
        ),
      },
      @gpu.BindGroupEntry::{
        binding: 1,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(material_ubo),
        ),
      },
      @gpu.BindGroupEntry::{
        binding: 2,
        resource: @gpu.BindingResource::TextureView(view),
      },
      @gpu.BindGroupEntry::{
        binding: 3,
        resource: @gpu.BindingResource::Sampler(sampler),
      },
    ],
  })
}

///|
fn RenderTask::rebuild_draws(
  self : RenderTask,
  gpu : TaskGpu,
  meshes : Array[Mesh],
) -> Unit {
  for draw in self.draws {
    draw.bind_group.release()
    draw.world_ubo.destroy()
    draw.material_ubo.destroy()
  }
  self.draws.clear()
  let device = self.engine.device
  for mesh in meshes {
    let world_ubo = uniform_buffer(
      device,
      80L + ((max_lights() + 3) / 4).to_int64() * 16L,
      mesh.name() + "-world-ubo",
    )
    let material_ubo = uniform_buffer(
      device,
      96L,
      mesh.name() + "-material-ubo",
    )
    let bind_group = mesh_bind_group(
      device,
      gpu,
      world_ubo,
      material_ubo,
      None,
      mesh.name() + "-bind-group",
    )
    self.draws.push(MeshDraw::{
      mesh,
      world_ubo,
      material_ubo,
      bind_group,
      sig: "",
      texture: None,
    })
  }
  self.signature = mesh_signature(meshes)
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
/// Returns the mesh's UV buffer. Skipped for coverage: `textured` requires
/// `mesh.gpu.uvs` to be `Some`, so the `None` arm is unreachable.
#coverage.skip
fn require_uvs(buffer : @gpu.Buffer?) -> @gpu.Buffer {
  buffer.unwrap()
}

///|
fn RenderTask::shader_for(
  self : RenderTask,
  gpu : TaskGpu,
  disable_lighting : Bool,
  textured : Bool,
) -> @gpu.ShaderModule {
  let key = (if disable_lighting { "unlit" } else { "lit" }) +
    (if textured { "-tex" } else { "-plain" }) +
    "-" +
    max_lights().to_string()
  for entry in gpu.shaders {
    if entry.0 == key {
      return entry.1
    }
  }
  let shader_module = self.engine.device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(
      standard_wgsl(disable_lighting, textured, max_lights()),
      label="standard-" + key,
    ),
  )
  gpu.shaders.push((key, shader_module))
  shader_module
}

///|
fn RenderTask::pipeline_for(
  self : RenderTask,
  gpu : TaskGpu,
  disable_lighting : Bool,
  back_face_culling : Bool,
  textured : Bool,
  format : @gpu.TextureFormat,
  samples : Int32,
) -> @gpu.RenderPipeline {
  let key = (if disable_lighting { "unlit" } else { "lit" }) +
    (if back_face_culling { "-cull" } else { "-nocull" }) +
    (if textured { "-tex" } else { "-plain" }) +
    "-" +
    format.to_string() +
    "-" +
    samples.to_string()
  for entry in self.pipelines {
    if entry.0 == key {
      return entry.1
    }
  }
  let device = self.engine.device
  let shader_module = self.shader_for(gpu, disable_lighting, textured)
  let positions_layout = @gpu.VertexBufferLayout::{
    array_stride: 12L,
    step_mode: @gpu.VertexStepMode::Vertex,
    attributes: [
      @gpu.VertexAttribute::{
        format: @gpu.VertexFormat::Float32X3,
        offset: 0L,
        shader_location: 0,
      },
    ],
  }
  let normals_layout = @gpu.VertexBufferLayout::{
    array_stride: 12L,
    step_mode: @gpu.VertexStepMode::Vertex,
    attributes: [
      @gpu.VertexAttribute::{
        format: @gpu.VertexFormat::Float32X3,
        offset: 0L,
        shader_location: 1,
      },
    ],
  }
  let uvs_layout = @gpu.VertexBufferLayout::{
    array_stride: 8L,
    step_mode: @gpu.VertexStepMode::Vertex,
    attributes: [
      @gpu.VertexAttribute::{
        format: @gpu.VertexFormat::Float32X2,
        offset: 0L,
        shader_location: 2,
      },
    ],
  }
  let buffers = if textured {
    [Some(positions_layout), Some(normals_layout), Some(uvs_layout)]
  } else {
    [Some(positions_layout), Some(normals_layout)]
  }
  let pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "standard-" + key,
    layout: Some(gpu.pipeline_layout),
    vertex: @gpu.VertexState::{
      shader_module,
      entry_point: Some("vs_main"),
      buffers,
      constants: [],
    },
    primitive: @gpu.PrimitiveState::{
      topology: @gpu.PrimitiveTopology::TriangleList,
      strip_index_format: None,
      front_face: @gpu.FrontFace::Ccw,
      cull_mode: if back_face_culling {
        @gpu.CullMode::Back
      } else {
        @gpu.CullMode::None
      },
      unclipped_depth: false,
    },
    depth_stencil: Some(
      @gpu.DepthStencilState::new(
        @gpu.TextureFormat::Depth24Plus,
        depth_write_enabled=true,
        depth_compare=@gpu.CompareFunction::GreaterEqual,
      ),
    ),
    multisample: @gpu.MultisampleState::{
      count: samples,
      mask: 0xffffffff,
      alpha_to_coverage_enabled: false,
    },
    fragment: Some(@gpu.FragmentState::{
      shader_module,
      entry_point: Some("fs_main"),
      targets: [Some(@gpu.ColorTargetState::new(format))],
      constants: [],
    }),
  })
  self.pipelines.push((key, pipeline))
  pipeline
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
  let meshes = self.effective_meshes()
  if self.signature != mesh_signature(meshes) {
    self.rebuild_draws(gpu, meshes)
  }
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
        get_camera_position(cam),
      )
      write_lights_ubo(queue, gpu.lights_ubo, self.scene.lights)
      pass.set_bind_group(0, Some(gpu.scene_bind_group))
      for draw in self.draws {
        match draw.mesh.material {
          None => ()
          Some(material) => {
            let props = match material {
              @material.Material::Standard(props) => props
            }
            write_mesh_ubo(
              queue,
              draw.world_ubo,
              draw.mesh.world_matrix(),
              self.scene.lights.length(),
            )
            write_material_ubo(queue, draw.material_ubo, props)
            let textured = material_textured(props, draw.mesh)
            let sig = material_signature(props, draw.mesh)
            let effective_texture = if textured {
              props.diffuse_texture
            } else {
              None
            }
            let texture_changed = if draw.sig == sig {
              !same_texture(draw.texture, effective_texture)
            } else {
              true
            }
            if draw.sig != sig || texture_changed {
              draw.bind_group.release()
              draw.bind_group = mesh_bind_group(
                self.engine.device,
                gpu,
                draw.world_ubo,
                draw.material_ubo,
                effective_texture,
                draw.mesh.name() + "-bind-group",
              )
              draw.sig = sig
              draw.texture = effective_texture
            }
            let pipeline = self.pipeline_for(
              gpu,
              props.disable_lighting,
              props.back_face_culling,
              textured,
              format,
              samples,
            )
            pass.set_pipeline(pipeline)
            pass.set_bind_group(1, Some(draw.bind_group))
            pass.set_vertex_buffer(0, Some(draw.mesh.gpu.positions))
            pass.set_vertex_buffer(1, Some(draw.mesh.gpu.normals))
            if textured {
              pass.set_vertex_buffer(2, Some(require_uvs(draw.mesh.gpu.uvs)))
            }
            pass.set_index_buffer(
              draw.mesh.gpu.indices,
              @gpu.IndexFormat::Uint32,
            )
            pass.draw_indexed(draw.mesh.gpu.index_count)
            draws += 1
          }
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
    draw.bind_group.release()
    draw.world_ubo.destroy()
    draw.material_ubo.destroy()
  }
  self.draws.clear()
  self.signature = ""
  for entry in self.pipelines {
    entry.1.release()
  }
  self.pipelines.clear()
  match self.gpu {
    Some(gpu) => {
      for entry in gpu.shaders {
        entry.1.release()
      }
      gpu.shaders.clear()
      gpu.scene_bind_group.release()
      gpu.scene_ubo.destroy()
      gpu.lights_ubo.destroy()
      let _ = @texture.release_texture(gpu.white_texture)
      gpu.pipeline_layout.release()
      gpu.group0_layout.release()
      gpu.group1_layout.release()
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
  let _ = self.record_resources()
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
