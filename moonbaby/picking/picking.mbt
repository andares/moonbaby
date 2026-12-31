// Core GPU picker implementation (basic + exact primitive-index detail).

///|
priv struct PickRange {
  base : Int32
  count : Int32
  mesh : @core.Mesh
  thin : Bool
  thin_version : Int32
  world : @math.Mat4
  cpu_positions : FixedArray[Double]?
  cpu_normals : FixedArray[Double]?
  cpu_indices : FixedArray[Int32]?
  bone_snapshot : FixedArray[Double]?
  morph_weights_snapshot : FixedArray[Double]?
  skeleton_snapshot : @core.SkeletonData?
  morph_snapshot : @core.MorphTargetData?
}

///|
priv struct PickExecution {
  picker : GpuPicker
  request : PickRequest
  detailed : Bool
  camera_position : (Double, Double, Double)
  ranges : Array[PickRange]
  vp : @math.Mat4
  width : Int32
  height : Int32
  sample_x : Double
  sample_y : Double
  temp_buffers : Array[@gpu.Buffer]
  temp_views : Array[@gpu.TextureView]
  mut stage : Int32
  mut color_bytes : Bytes?
  mut depth_bytes : Bytes?
  mut detail_bytes : Bytes?
}

///|
fn picking_error(msg : String) -> @core.MoonbabyError {
  @core.MoonbabyError::gpu(
    @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, msg),
  )
}

///|
pub fn create_gpu_picker(scene : @core.SceneContext) -> GpuPicker {
  {
    scene,
    detailed: false,
    targets: None,
    scene_layout: None,
    regular_layout: None,
    thin_layout: None,
    deform_layouts: Map([]),
    scene_ubo: None,
    scene_bg: None,
    pipelines: [],
    disposed: false,
    busy: false,
    pending: [],
    pending_dispose: false,
  }
}

///|
pub fn enable_detailed_picking(picker : GpuPicker) -> Unit {
  let device = picker.scene.surface.engine.device
  picker.detailed = device.features().has(@gpu.FEATURE_PRIMITIVE_INDEX)
}

///|
fn picker_ensure_scene_resources(picker : GpuPicker) -> Unit {
  match picker.scene_layout {
    Some(_) => ()
    None => {
      let device = picker.scene.surface.engine.device
      let layout = device.create_bind_group_layout(
        @gpu.BindGroupLayoutDescriptor::new(
          [
            @gpu.BindGroupLayoutEntry::{
              binding: 0,
              visibility: @gpu.SHADER_STAGE_VERTEX | @gpu.SHADER_STAGE_FRAGMENT,
              resource: @gpu.BindGroupLayoutEntryResource::Buffer(
                @gpu.BufferBindingLayout::default(),
              ),
            },
          ],
          label="pick-scene-bgl",
        ),
      )
      let scene_ubo = device.create_buffer(
        @gpu.BufferDescriptor::new(
          80L,
          @gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
          label="pick-scene-ubo",
        ),
      )
      let scene_bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
        label: "pick-scene-bg",
        layout,
        entries: [
          @gpu.BindGroupEntry::{
            binding: 0,
            resource: @gpu.BindingResource::Buffer(
              @gpu.BufferBinding::new(scene_ubo),
            ),
          },
        ],
      })
      picker.scene_layout = Some(layout)
      picker.scene_ubo = Some(scene_ubo)
      picker.scene_bg = Some(scene_bg)
    }
  }
}

///|
fn picker_ensure_mesh_layouts(picker : GpuPicker) -> Unit {
  match picker.regular_layout {
    Some(_) => ()
    None => {
      let device = picker.scene.surface.engine.device
      let regular = device.create_bind_group_layout(
        @gpu.BindGroupLayoutDescriptor::new(
          [
            @gpu.BindGroupLayoutEntry::{
              binding: 0,
              visibility: @gpu.SHADER_STAGE_VERTEX | @gpu.SHADER_STAGE_FRAGMENT,
              resource: @gpu.BindGroupLayoutEntryResource::Buffer(
                @gpu.BufferBindingLayout::default(),
              ),
            },
          ],
          label="pick-mesh-bgl",
        ),
      )
      let thin = device.create_bind_group_layout(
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
              visibility: @gpu.SHADER_STAGE_VERTEX,
              resource: @gpu.BindGroupLayoutEntryResource::Buffer(@gpu.BufferBindingLayout::{
                type_: @gpu.BufferBindingType::ReadOnlyStorage,
                has_dynamic_offset: false,
                min_binding_size: 0L,
              }),
            },
          ],
          label="pick-ti-mesh-bgl",
        ),
      )
      picker.regular_layout = Some(regular)
      picker.thin_layout = Some(thin)
    }
  }
}

///|
fn picker_ensure_targets(picker : GpuPicker) -> PickTargets {
  match picker.targets {
    Some(t) => t
    None => {
      let device = picker.scene.surface.engine.device
      let color_tex = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(1, 1),
          @gpu.TextureFormat::Rgba8Unorm,
          @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
          label="pick-color",
        ),
      )
      let depth_color_tex = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(1, 1),
          @gpu.TextureFormat::R32Float,
          @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
          label="pick-depth-color",
        ),
      )
      let depth_tex = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(1, 1),
          @gpu.TextureFormat::Depth24Plus,
          @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
          label="pick-depth",
        ),
      )
      let staging_usage = @gpu.BUFFER_USAGE_MAP_READ |
        @gpu.BUFFER_USAGE_COPY_DST
      let color_staging = device.create_buffer(
        @gpu.BufferDescriptor::new(
          256L,
          staging_usage,
          label="pick-color-staging",
        ),
      )
      let depth_staging = device.create_buffer(
        @gpu.BufferDescriptor::new(
          256L,
          staging_usage,
          label="pick-depth-staging",
        ),
      )
      let targets = PickTargets::{
        color_texture: color_tex,
        color_view: color_tex.create_view(),
        depth_color_texture: depth_color_tex,
        depth_color_view: depth_color_tex.create_view(),
        depth_texture: depth_tex,
        depth_view: depth_tex.create_view(),
        color_staging,
        depth_staging,
        detail_texture: None,
        detail_view: None,
        detail_staging: None,
      }
      picker.targets = Some(targets)
      targets
    }
  }
}

///|
fn ensure_detail_target(picker : GpuPicker, targets : PickTargets) -> Unit {
  match targets.detail_texture {
    Some(_) => ()
    None => {
      let device = picker.scene.surface.engine.device
      let texture = device.create_texture(
        @gpu.TextureDescriptor::new(
          @gpu.Extent3D::new(1, 1),
          @gpu.TextureFormat::Rgba32Uint,
          @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
          label="pick-detail",
        ),
      )
      let staging = device.create_buffer(
        @gpu.BufferDescriptor::new(
          256L,
          @gpu.BUFFER_USAGE_MAP_READ | @gpu.BUFFER_USAGE_COPY_DST,
          label="pick-detail-staging",
        ),
      )
      targets.detail_texture = Some(texture)
      targets.detail_view = Some(texture.create_view())
      targets.detail_staging = Some(staging)
    }
  }
}

///|
fn picker_deform_layout(
  picker : GpuPicker,
  thin : Bool,
  morph : Bool,
  skeleton : Bool,
) -> @gpu.BindGroupLayout {
  let key = (if thin { "ti" } else { "reg" }) +
    (if morph { ":m" } else { "" }) +
    (if skeleton { ":s" } else { "" })
  match picker.deform_layouts.get(key) {
    Some(layout) => layout
    None => {
      let device = picker.scene.surface.engine.device
      let entries : Array[@gpu.BindGroupLayoutEntry] = [
        @gpu.BindGroupLayoutEntry::{
          binding: 0,
          visibility: @gpu.SHADER_STAGE_VERTEX | @gpu.SHADER_STAGE_FRAGMENT,
          resource: @gpu.BindGroupLayoutEntryResource::Buffer(
            @gpu.BufferBindingLayout::default(),
          ),
        },
      ]
      let mut binding = 1
      if thin {
        entries.push(@gpu.BindGroupLayoutEntry::{
          binding,
          visibility: @gpu.SHADER_STAGE_VERTEX,
          resource: @gpu.BindGroupLayoutEntryResource::Buffer(@gpu.BufferBindingLayout::{
            type_: @gpu.BufferBindingType::ReadOnlyStorage,
            has_dynamic_offset: false,
            min_binding_size: 0L,
          }),
        })
        binding += 1
      }
      if morph {
        for _ in 0..<2 {
          entries.push(@gpu.BindGroupLayoutEntry::{
            binding,
            visibility: @gpu.SHADER_STAGE_VERTEX,
            resource: @gpu.BindGroupLayoutEntryResource::Buffer(@gpu.BufferBindingLayout::{
              type_: @gpu.BufferBindingType::ReadOnlyStorage,
              has_dynamic_offset: false,
              min_binding_size: 0L,
            }),
          })
          binding += 1
        }
      }
      if skeleton {
        entries.push(@gpu.BindGroupLayoutEntry::{
          binding,
          visibility: @gpu.SHADER_STAGE_VERTEX,
          resource: @gpu.BindGroupLayoutEntryResource::Texture(@gpu.TextureBindingLayout::{
            sample_type: @gpu.TextureSampleType::UnfilterableFloat,
            view_dimension: @gpu.TextureViewDimension::D2D,
            multisampled: false,
          }),
        })
        binding += 1
      }
      let _ = binding
      let layout = device.create_bind_group_layout(
        @gpu.BindGroupLayoutDescriptor::new(entries, label="pick-deform-" + key),
      )
      picker.deform_layouts.set(key, layout)
      layout
    }
  }
}

///|
fn picker_pipeline(
  picker : GpuPicker,
  thin : Bool,
  detailed : Bool,
  stride : Int64,
  offset : Int64,
  morph : Bool,
  skeleton : Bool,
  has8 : Bool,
) -> @gpu.RenderPipeline {
  let key = (if thin { "ti" } else { "reg" }) +
    (if detailed { ":d" } else { ":b" }) +
    ":" +
    stride.to_string() +
    ":" +
    offset.to_string() +
    (if morph { ":m" } else { "" }) +
    (if skeleton { ":s" } else { "" }) +
    (if has8 { ":8" } else { "" })
  for entry in picker.pipelines {
    if entry.0 == key {
      return entry.1
    }
  }
  let device = picker.scene.surface.engine.device
  let source = if !morph && !skeleton {
    picking_shader_source(thin, detailed)
  } else {
    picking_shader_source_features(thin, detailed, morph, skeleton, has8)
  }
  let shader_mod = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(source, label="picking-" + key),
  )
  let mesh_layout = if morph || skeleton {
    picker_deform_layout(picker, thin, morph, skeleton)
  } else if thin {
    picker.thin_layout.unwrap()
  } else {
    picker.regular_layout.unwrap()
  }
  let layout = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new(
      [Some(picker.scene_layout.unwrap()), Some(mesh_layout)],
      label="picking-layout-" + key,
    ),
  )
  let vertex_layouts : Array[@gpu.VertexBufferLayout?] = [
    Some(@gpu.VertexBufferLayout::{
      array_stride: stride,
      step_mode: @gpu.VertexStepMode::Vertex,
      attributes: [
        @gpu.VertexAttribute::{
          format: @gpu.VertexFormat::Float32X3,
          offset,
          shader_location: 0,
        },
      ],
    }),
  ]
  if skeleton {
    vertex_layouts.push(
      Some(@gpu.VertexBufferLayout::{
        array_stride: 16L,
        step_mode: @gpu.VertexStepMode::Vertex,
        attributes: [
          @gpu.VertexAttribute::{
            format: @gpu.VertexFormat::Uint32X4,
            offset: 0L,
            shader_location: 1,
          },
        ],
      }),
    )
    vertex_layouts.push(
      Some(@gpu.VertexBufferLayout::{
        array_stride: 16L,
        step_mode: @gpu.VertexStepMode::Vertex,
        attributes: [
          @gpu.VertexAttribute::{
            format: @gpu.VertexFormat::Float32X4,
            offset: 0L,
            shader_location: 2,
          },
        ],
      }),
    )
    if has8 {
      vertex_layouts.push(
        Some(@gpu.VertexBufferLayout::{
          array_stride: 16L,
          step_mode: @gpu.VertexStepMode::Vertex,
          attributes: [
            @gpu.VertexAttribute::{
              format: @gpu.VertexFormat::Uint32X4,
              offset: 0L,
              shader_location: 3,
            },
          ],
        }),
      )
      vertex_layouts.push(
        Some(@gpu.VertexBufferLayout::{
          array_stride: 16L,
          step_mode: @gpu.VertexStepMode::Vertex,
          attributes: [
            @gpu.VertexAttribute::{
              format: @gpu.VertexFormat::Float32X4,
              offset: 0L,
              shader_location: 4,
            },
          ],
        }),
      )
    }
  }
  let targets : Array[@gpu.ColorTargetState?] = [
    Some(@gpu.ColorTargetState::{
      format: @gpu.TextureFormat::Rgba8Unorm,
      blend: None,
      write_mask: @gpu.COLOR_WRITE_ALL,
    }),
    Some(@gpu.ColorTargetState::{
      format: @gpu.TextureFormat::R32Float,
      blend: None,
      write_mask: @gpu.COLOR_WRITE_ALL,
    }),
  ]
  if detailed {
    targets.push(
      Some(@gpu.ColorTargetState::{
        format: @gpu.TextureFormat::Rgba32Uint,
        blend: None,
        write_mask: @gpu.COLOR_WRITE_ALL,
      }),
    )
  }
  let pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "picking-" + key,
    layout: Some(layout),
    vertex: @gpu.VertexState::{
      shader_module: shader_mod,
      entry_point: Some("vs"),
      buffers: vertex_layouts,
      constants: [],
    },
    primitive: @gpu.PrimitiveState::{
      topology: @gpu.PrimitiveTopology::TriangleList,
      strip_index_format: None,
      front_face: @gpu.FrontFace::Ccw,
      cull_mode: @gpu.CullMode::None,
      unclipped_depth: false,
    },
    depth_stencil: Some(
      @gpu.DepthStencilState::new(
        @gpu.TextureFormat::Depth24Plus,
        depth_write_enabled=true,
        depth_compare=@gpu.CompareFunction::Greater,
      ),
    ),
    multisample: @gpu.MultisampleState::{
      count: 1,
      mask: 0xffffffff,
      alpha_to_coverage_enabled: false,
    },
    fragment: Some(@gpu.FragmentState::{
      shader_module: shader_mod,
      entry_point: Some("fs"),
      targets,
      constants: [],
    }),
  })
  layout.release()
  shader_mod.release()
  picker.pipelines.push((key, pipeline))
  pipeline
}

///|
fn copy_mat4(m : @math.Mat4) -> @math.Mat4 {
  let out = @math.create_identity_mat4()
  for i in 0..<16 {
    out[i] = m[i]
  }
  out
}

///|
fn copy_deform_array(values : FixedArray[Double]) -> FixedArray[Double] {
  let out = FixedArray::make(values.length(), 0.0)
  for i = 0; i < values.length(); i = i + 1 {
    out[i] = values[i]
  }
  out
}

///|
fn first_ignore_for_mesh(
  options : PickOptions?,
  mesh : @core.Mesh,
) -> PickIgnore? {
  match options {
    Some(opts) =>
      match opts.ignore {
        Some(list) => {
          for entry in list {
            if entry.mesh.entity_id == mesh.entity_id {
              return Some(entry)
            }
          }
          None
        }
        None => None
      }
    None => None
  }
}

///|

///|
fn write_pick_world(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  world : @math.Mat4,
  pick_id : Int32,
  excluded_start : Int32,
  excluded_count : Int32,
) -> Unit {
  let words = FixedArray::make(20, 0)
  let wrapped = @buffer.Buffer::Buffer(capacity=80)
  for i in 0..<16 {
    wrapped.write_float_le(@float.Float::from_double(world[i]))
  }
  wrapped.write_uint_le(pick_id.reinterpret_as_uint())
  wrapped.write_uint_le(excluded_start.reinterpret_as_uint())
  wrapped.write_uint_le(excluded_count.reinterpret_as_uint())
  wrapped.write_uint_le(0)
  queue.write_buffer(buffer, 0L, wrapped.to_bytes())
  let _ = words
}

///|
fn write_pick_scene(
  queue : @gpu.Queue,
  buffer : @gpu.Buffer,
  pick_vp : FixedArray[Double],
  fragment_x : Double,
  fragment_y : Double,
) -> Unit {
  let bytes = @buffer.Buffer::Buffer(capacity=80)
  for i in 0..<16 {
    bytes.write_float_le(@float.Float::from_double(pick_vp[i]))
  }
  bytes.write_float_le(@float.Float::from_double(fragment_x))
  bytes.write_float_le(@float.Float::from_double(fragment_y))
  bytes.write_float_le(@float.Float::from_double(0.0))
  bytes.write_float_le(@float.Float::from_double(0.0))
  queue.write_buffer(buffer, 0L, bytes.to_bytes())
}

///|
fn compute_pick_vp(
  out : FixedArray[Double],
  vp : @math.Mat4,
  sample_x : Double,
  sample_y : Double,
  w : Int32,
  h : Int32,
) -> Unit {
  let ndc_x = 2.0 * sample_x / w.to_double() - 1.0
  let ndc_y = 1.0 - 2.0 * sample_y / h.to_double()
  for c in 0..<4 {
    let base = c * 4
    let w3 = vp[base + 3]
    out[base] = w.to_double() * (vp[base] - ndc_x * w3)
    out[base + 1] = h.to_double() * (vp[base + 1] - ndc_y * w3)
    out[base + 2] = vp[base + 2]
    out[base + 3] = w3
  }
}

///|
fn read_u32_le(data : Bytes, offset : Int32) -> Int64 {
  data[offset].to_int().to_int64() |
  (data[offset + 1].to_int().to_int64() << 8) |
  (data[offset + 2].to_int().to_int64() << 16) |
  (data[offset + 3].to_int().to_int64() << 24)
}

///|
fn read_f32_le(data : Bytes, offset : Int32) -> Double {
  let raw = read_u32_le(data, offset)
  @float.Float::reinterpret_from_uint(raw.reinterpret_as_uint64().to_uint()).to_double()
}

///|
fn copy_mapped_buffer(buffer : @gpu.Buffer) -> Bytes {
  let mapped = buffer.get_mapped_range()
  let out = @buffer.Buffer::Buffer(capacity=mapped.length())
  let mut i = 0
  while i < mapped.length() {
    out.write_byte(mapped[i])
    i += 1
  }
  buffer.unmap()
  out.to_bytes()
}

///|
fn picking_read_stage(exec : PickExecution) -> Unit {
  let picker = exec.picker
  let scene = picker.scene
  let engine = scene.surface.engine
  if engine.disposed {
    finish_pick_request(
      exec,
      None,
      Some(picking_error("pickAsync: engine is disposed")),
    )
    return
  }
  let targets = picker.targets.unwrap()
  match exec.stage {
    0 =>
      if exec.color_bytes is None {
        targets.color_staging.map_async_read(
          on_done=fn() {
            exec.color_bytes = Some(copy_mapped_buffer(targets.color_staging))
            exec.stage = 1
            picking_read_stage(exec)
          },
          on_error=fn(err) {
            finish_pick_request(exec, None, Some(@core.MoonbabyError::gpu(err)))
          },
        )
        return
      }
    1 =>
      if exec.depth_bytes is None {
        targets.depth_staging.map_async_read(
          on_done=fn() {
            exec.depth_bytes = Some(copy_mapped_buffer(targets.depth_staging))
            exec.stage = 2
            picking_read_stage(exec)
          },
          on_error=fn(err) {
            finish_pick_request(exec, None, Some(@core.MoonbabyError::gpu(err)))
          },
        )
        return
      }
    _ => {
      if exec.detailed && exec.detail_bytes is None {
        let staging = targets.detail_staging.unwrap()
        staging.map_async_read(
          on_done=fn() {
            exec.detail_bytes = Some(copy_mapped_buffer(staging))
            resolve_pick_execution(exec)
          },
          on_error=fn(err) {
            finish_pick_request(exec, None, Some(@core.MoonbabyError::gpu(err)))
          },
        )
        return
      }
      resolve_pick_execution(exec)
    }
  }
}

///|
fn finish_pick_request(
  exec : PickExecution,
  result : PickingInfo?,
  error : @core.MoonbabyError?,
) -> Unit {
  let picker = exec.picker
  let scene = picker.scene
  for buffer in exec.temp_buffers {
    buffer.destroy()
  }
  exec.temp_buffers.clear()
  for view in exec.temp_views {
    view.release()
  }
  exec.temp_views.clear()
  picker.busy = false
  let req = exec.request
  if picker.disposed {
    (req.on_error)(picking_error("pickAsync: picker was disposed"))
    if picker.pending_dispose {
      picker.pending_dispose = false
      release_picker_resources(picker)
    }
    return
  }
  if scene.disposed || scene.surface.engine.disposed {
    (req.on_error)(picking_error("pickAsync: scene or engine is disposed"))
    start_next_pick(picker)
    return
  }
  match error {
    Some(err) => (req.on_error)(err)
    None =>
      match result {
        Some(info) => (req.on_done)(info)
        None => (req.on_error)(picking_error("pickAsync: missing result"))
      }
  }
  start_next_pick(picker)
}

///|
fn start_next_pick(picker : GpuPicker) -> Unit {
  if picker.busy || picker.pending.length() == 0 || picker.disposed {
    return
  }
  let req = picker.pending.remove(0)
  picker.busy = true
  execute_pick(picker, req)
}

///|
pub fn pick_async_pixels(
  picker : GpuPicker,
  x : Double,
  y : Double,
  options? : PickOptions,
  viewport_width? : Int32,
  viewport_height? : Int32,
  on_done~ : (PickingInfo) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if picker.disposed {
    on_error(picking_error("pickAsync: picker was disposed"))
    return
  }
  picker.pending.push(PickRequest::{
    x,
    y,
    options,
    width: viewport_width,
    height: viewport_height,
    on_done,
    on_error,
  })
  start_next_pick(picker)
}

///|
fn execute_pick(picker : GpuPicker, req : PickRequest) -> Unit {
  let scene = picker.scene
  let engine = scene.surface.engine
  if scene.disposed || engine.disposed {
    finish_failed(
      picker,
      req,
      picking_error("pickAsync: scene or engine is disposed"),
    )
    return
  }
  let camera = match scene.camera {
    Some(c) => c
    None => {
      finish_success(picker, req, empty_picking_info())
      return
    }
  }
  let detailed = picker.detailed
  let camera_position = @core.get_camera_position(camera)
  let width = req.width.unwrap_or(scene.surface.width)
  let height = req.height.unwrap_or(scene.surface.height)
  if width <= 0 ||
    height <= 0 ||
    req.x < 0.0 ||
    req.y < 0.0 ||
    req.x >= width.to_double() ||
    req.y >= height.to_double() {
    finish_success(picker, req, empty_picking_info())
    return
  }
  let aspect = width.to_double() / height.to_double()
  let vp = @core.get_view_projection_matrix(camera, aspect)
  let px = req.x.to_int()
  let py = req.y.to_int()
  // Candidate collection and ID assignment.
  let ranges : Array[PickRange] = []
  let candidates : Array[(PickRange, PickIgnore?)] = []
  let mut next_id = 1
  let mut unsupported : String? = None
  for mesh in scene.meshes {
    if mesh.disposed || !mesh.pickable() {
      continue
    }
    let filter_ok = match req.options {
      Some(opts) =>
        match opts.filter {
          Some(f) => f(mesh)
          None => true
        }
      None => true
    }
    if !filter_ok {
      continue
    }
    let ignore = first_ignore_for_mesh(req.options, mesh)
    match ignore {
      Some(entry) =>
        if entry.thin_instance_index is None &&
          entry.thin_instance_range is None {
          continue
        }
      None => ()
    }
    if mesh.topology_mode() != 0 {
      unsupported = Some(
        "pickAsync: Unsupported non-triangle-list topology for mesh " +
        mesh.name(),
      )
      break
    }
    let thin = mesh.thin_instances is Some(_)
    let count = match mesh.thin_instances {
      Some(ti) => {
        let c = if ti.count < ti.matrices.length() / 16 {
          ti.count
        } else {
          ti.matrices.length() / 16
        }
        if c < 0 {
          0
        } else {
          c
        }
      }
      None => 1
    }
    if thin && count == 0 {
      continue
    }
    let base = next_id
    next_id += count
    let skeleton_snapshot = mesh.skeleton
    let morph_snapshot = mesh.morph_targets
    let bone_snapshot = match skeleton_snapshot {
      Some(skeleton) => Some(copy_deform_array(skeleton.bone_matrices))
      None => None
    }
    let morph_weights_snapshot = match morph_snapshot {
      Some(morph) => Some(copy_deform_array(morph.weights))
      None => None
    }
    let (cpu_pos, cpu_norm, cpu_idx) = if detailed {
      (mesh.cpu_positions(), mesh.cpu_normals(), Some(mesh.cpu_indices()))
    } else {
      (None, None, None)
    }
    let range = PickRange::{
      base,
      count,
      mesh,
      thin,
      thin_version: match mesh.thin_instances {
        Some(ti) => ti.version
        None => 0
      },
      world: copy_mat4(mesh.world_matrix()),
      cpu_positions: cpu_pos,
      cpu_normals: cpu_norm,
      cpu_indices: cpu_idx,
      bone_snapshot,
      morph_weights_snapshot,
      skeleton_snapshot,
      morph_snapshot,
    }
    ranges.push(range)
    candidates.push((range, ignore))
  }
  match unsupported {
    Some(msg) => {
      finish_failed(picker, req, picking_error(msg))
      return
    }
    None => ()
  }
  if ranges.length() == 0 {
    finish_success(picker, req, empty_picking_info())
    return
  }
  picker_ensure_scene_resources(picker)
  picker_ensure_mesh_layouts(picker)
  let targets = picker_ensure_targets(picker)
  if detailed {
    ensure_detail_target(picker, targets)
  }
  let device = engine.device
  let queue = device.queue()
  let pick_vp = FixedArray::make(20, 0.0)
  compute_pick_vp(pick_vp, vp, req.x, req.y, width, height)
  pick_vp[16] = px.to_double() + 0.5
  pick_vp[17] = py.to_double() + 0.5
  write_pick_scene(
    queue,
    picker.scene_ubo.unwrap(),
    pick_vp,
    pick_vp[16],
    pick_vp[17],
  )
  let temp_buffers : Array[@gpu.Buffer] = []
  let temp_views : Array[@gpu.TextureView] = []
  let encoder = device.create_command_encoder(descriptor=@gpu.CommandEncoderDescriptor::{
    label: "pick",
  })
  let attachments : Array[@gpu.RenderPassColorAttachment?] = [
    Some(@gpu.RenderPassColorAttachment::{
      view: targets.color_view,
      resolve_target: None,
      clear_value: @gpu.Color::new(0.0, 0.0, 0.0, a=0.0),
      load_op: @gpu.LoadOp::Clear,
      store_op: @gpu.StoreOp::Store,
      depth_slice: None,
    }),
    Some(@gpu.RenderPassColorAttachment::{
      view: targets.depth_color_view,
      resolve_target: None,
      clear_value: @gpu.Color::new(1.0, 0.0, 0.0, a=0.0),
      load_op: @gpu.LoadOp::Clear,
      store_op: @gpu.StoreOp::Store,
      depth_slice: None,
    }),
  ]
  if detailed {
    attachments.push(
      Some(@gpu.RenderPassColorAttachment::{
        view: targets.detail_view.unwrap(),
        resolve_target: None,
        clear_value: @gpu.Color::new(1.0, 0.0, 0.0, a=0.0),
        load_op: @gpu.LoadOp::Clear,
        store_op: @gpu.StoreOp::Store,
        depth_slice: None,
      }),
    )
  }
  let pass = encoder.begin_render_pass(@gpu.RenderPassDescriptor::{
    label: "pick",
    color_attachments: attachments,
    depth_stencil_attachment: Some(@gpu.RenderPassDepthStencilAttachment::{
      view: targets.depth_view,
      depth_clear_value: Some(0.0),
      depth_load_op: Some(@gpu.LoadOp::Clear),
      depth_store_op: Some(@gpu.StoreOp::Discard),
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
  let mut drew = false
  for pair in candidates {
    let range = pair.0
    let mesh = range.mesh
    let (ignored_start, ignored_count) = if range.thin {
      match pair.1 {
        Some(entry) =>
          match entry.thin_instance_range {
            Some(r) =>
              (
                if r.start < 0 {
                  0
                } else {
                  r.start
                },
                if r.count < 0 {
                  0
                } else {
                  r.count
                },
              )
            None => {
              let i = entry.thin_instance_index.unwrap_or(-1)
              (if i < 0 { 0 } else { i }, if i < 0 { 0 } else { 1 })
            }
          }
        None => (0, 0)
      }
    } else {
      (0, 0)
    }
    let ubo = device.create_buffer(
      @gpu.BufferDescriptor::new(
        80L,
        @gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
        label="pick-mesh-ubo",
      ),
    )
    temp_buffers.push(ubo)
    write_pick_world(
      queue,
      ubo,
      range.world,
      range.base,
      ignored_start,
      ignored_count,
    )
    let stride = match mesh.gpu.position_packing {
      Some(p) => p.stride
      None => 12L
    }
    let offset = match mesh.gpu.position_packing {
      Some(p) => p.offset
      None => 0L
    }
    let has_morph = mesh.morph_targets is Some(_)
    let has_skeleton = mesh.skeleton is Some(_)
    let has8 = match mesh.skeleton {
      Some(skeleton) => skeleton.has_eight_influences()
      None => false
    }
    let pipeline = picker_pipeline(
      picker,
      range.thin,
      detailed,
      stride,
      offset,
      has_morph,
      has_skeleton,
      has8,
    )
    let bg_entries : Array[@gpu.BindGroupEntry] = [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::Buffer(@gpu.BufferBinding::new(ubo)),
      },
    ]
    let mut next_binding = 1
    if range.thin {
      let mat_buffer = @core.ensure_thin_instance_gpu(mesh).unwrap()
      bg_entries.push(@gpu.BindGroupEntry::{
        binding: next_binding,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(mat_buffer),
        ),
      })
      next_binding += 1
    }
    if has_morph {
      let morph = mesh.morph_targets.unwrap()
      bg_entries.push(@gpu.BindGroupEntry::{
        binding: next_binding,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(morph.deltas_buffer),
        ),
      })
      next_binding += 1
      bg_entries.push(@gpu.BindGroupEntry::{
        binding: next_binding,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(morph.weights_buffer),
        ),
      })
      next_binding += 1
    }
    if has_skeleton {
      let skeleton = mesh.skeleton.unwrap()
      let bone_view = skeleton.bone_texture.create_view()
      temp_views.push(bone_view)
      bg_entries.push(@gpu.BindGroupEntry::{
        binding: next_binding,
        resource: @gpu.BindingResource::TextureView(bone_view),
      })
      next_binding += 1
    }
    let mesh_layout = if has_morph || has_skeleton {
      picker_deform_layout(picker, range.thin, has_morph, has_skeleton)
    } else if range.thin {
      picker.thin_layout.unwrap()
    } else {
      picker.regular_layout.unwrap()
    }
    let bg_label = if range.thin && !has_morph && !has_skeleton {
      "pick-ti-mesh-bg"
    } else {
      "pick-mesh-bg"
    }
    let mesh_bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
      label: bg_label,
      layout: mesh_layout,
      entries: bg_entries,
    })
    let _ = next_binding
    pass.set_pipeline(pipeline)
    pass.set_bind_group(0, Some(picker.scene_bg.unwrap()))
    pass.set_bind_group(1, Some(mesh_bg))
    pass.set_vertex_buffer(0, Some(mesh.gpu.positions))
    if has_skeleton {
      let skeleton = mesh.skeleton.unwrap()
      pass.set_vertex_buffer(1, Some(skeleton.joints_buffer))
      pass.set_vertex_buffer(2, Some(skeleton.weights_buffer))
      if has8 {
        pass.set_vertex_buffer(3, Some(skeleton.joints1_buffer.unwrap()))
        pass.set_vertex_buffer(4, Some(skeleton.weights1_buffer.unwrap()))
      }
    }
    pass.set_index_buffer(mesh.gpu.indices, mesh.gpu.index_format)
    pass.draw_indexed(mesh.gpu.index_count, instance_count=range.count)
    mesh_bg.release()
    drew = true
  }
  pass.end()
  let _ = drew
  encoder.copy_texture_to_buffer(
    @gpu.TexelCopyTextureInfo::{
      texture: targets.color_texture,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
    },
    @gpu.TexelCopyBufferInfo::{
      buffer: targets.color_staging,
      offset: 0L,
      bytes_per_row: Some(256),
      rows_per_image: Some(1),
    },
    @gpu.Extent3D::new(1, 1),
  )
  encoder.copy_texture_to_buffer(
    @gpu.TexelCopyTextureInfo::{
      texture: targets.depth_color_texture,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
    },
    @gpu.TexelCopyBufferInfo::{
      buffer: targets.depth_staging,
      offset: 0L,
      bytes_per_row: Some(256),
      rows_per_image: Some(1),
    },
    @gpu.Extent3D::new(1, 1),
  )
  if detailed {
    encoder.copy_texture_to_buffer(
      @gpu.TexelCopyTextureInfo::{
        texture: targets.detail_texture.unwrap(),
        mip_level: 0,
        origin: @gpu.Origin3D::new(),
        aspect: @gpu.TextureAspect::All,
      },
      @gpu.TexelCopyBufferInfo::{
        buffer: targets.detail_staging.unwrap(),
        offset: 0L,
        bytes_per_row: Some(256),
        rows_per_image: Some(1),
      },
      @gpu.Extent3D::new(1, 1),
    )
  }
  let command_buffer = encoder.finish()
  queue.submit([command_buffer])
  command_buffer.release()
  encoder.release()
  let exec = PickExecution::{
    picker,
    request: req,
    detailed,
    camera_position: (camera_position.x, camera_position.y, camera_position.z),
    ranges,
    vp,
    width,
    height,
    sample_x: req.x,
    sample_y: req.y,
    temp_buffers,
    temp_views,
    stage: 0,
    color_bytes: None,
    depth_bytes: None,
    detail_bytes: None,
  }
  picking_read_stage(exec)
}

///|
fn finish_success(
  picker : GpuPicker,
  req : PickRequest,
  info : PickingInfo,
) -> Unit {
  let exec = PickExecution::{
    picker,
    request: req,
    detailed: picker.detailed,
    camera_position: (0.0, 0.0, 0.0),
    ranges: [],
    vp: @math.create_identity_mat4(),
    width: 0,
    height: 0,
    sample_x: 0.0,
    sample_y: 0.0,
    temp_buffers: [],
    temp_views: [],
    stage: 3,
    color_bytes: None,
    depth_bytes: None,
    detail_bytes: None,
  }
  finish_pick_request(exec, Some(info), None)
}

///|
fn finish_failed(
  picker : GpuPicker,
  req : PickRequest,
  err : @core.MoonbabyError,
) -> Unit {
  let exec = PickExecution::{
    picker,
    request: req,
    detailed: picker.detailed,
    camera_position: (0.0, 0.0, 0.0),
    ranges: [],
    vp: @math.create_identity_mat4(),
    width: 0,
    height: 0,
    sample_x: 0.0,
    sample_y: 0.0,
    temp_buffers: [],
    temp_views: [],
    stage: 3,
    color_bytes: None,
    depth_bytes: None,
    detail_bytes: None,
  }
  finish_pick_request(exec, None, Some(err))
}

///|
fn normalize3(x : Double, y : Double, z : Double) -> @math.Vec3 {
  let len = @cmath.hypot(@cmath.hypot(x, y), z)
  if len <= 1.0e-10 {
    @math.Vec3::{ x: 0.0, y: 1.0, z: 0.0, }
  } else {
    @math.Vec3::{ x: x / len, y: y / len, z: z / len, }
  }
}

///|
fn transform_normal(world : @math.Mat4, n : @math.Vec3) -> @math.Vec3 {
  normalize3(
    world[0] * n.x + world[4] * n.y + world[8] * n.z,
    world[1] * n.x + world[5] * n.y + world[9] * n.z,
    world[2] * n.x + world[6] * n.y + world[10] * n.z,
  )
}

///|
fn clamp_tiny(value : Double) -> Double {
  if value > -1.0e-12 && value < 1.0e-12 {
    0.0
  } else {
    value
  }
}

///|
fn detailed_world_matrix(
  base : @math.Mat4,
  mesh : @core.Mesh,
  thin_index : Int32,
) -> @math.Mat4 {
  match mesh.thin_instances {
    Some(ti) =>
      if thin_index >= 0 && (thin_index + 1) * 16 <= ti.matrices.length() {
        let offset = thin_index * 16
        let inst = @math.create_identity_mat4()
        inst[0] = ti.matrices[offset]
        inst[1] = ti.matrices[offset + 1]
        inst[2] = ti.matrices[offset + 2]
        inst[3] = 0.0
        inst[4] = ti.matrices[offset + 4]
        inst[5] = ti.matrices[offset + 5]
        inst[6] = ti.matrices[offset + 6]
        inst[7] = 0.0
        inst[8] = ti.matrices[offset + 8]
        inst[9] = ti.matrices[offset + 9]
        inst[10] = ti.matrices[offset + 10]
        inst[11] = 0.0
        inst[12] = ti.matrices[offset + 12]
        inst[13] = ti.matrices[offset + 13]
        inst[14] = ti.matrices[offset + 14]
        inst[15] = 1.0
        @math.multiply_mat4(base, inst)
      } else {
        base
      }
    None => base
  }
}

///|
fn resolve_pick_execution(exec : PickExecution) -> Unit {
  let color = exec.color_bytes.unwrap()
  let depth_data = exec.depth_bytes.unwrap()
  if color.length() < 3 || depth_data.length() < 4 {
    finish_pick_request(
      exec,
      None,
      Some(picking_error("pickAsync: readback buffer is too small")),
    )
    return
  }
  let pick_id = color[0].to_int() * 65536 +
    color[1].to_int() * 256 +
    color[2].to_int()
  if pick_id == 0 {
    finish_pick_request(exec, Some(empty_picking_info()), None)
    return
  }
  let depth = read_f32_le(depth_data, 0)
  let mut hit_range : PickRange? = None
  for range in exec.ranges {
    if pick_id >= range.base && pick_id < range.base + range.count {
      hit_range = Some(range)
    }
  }
  let range = match hit_range {
    Some(r) => r
    None => {
      finish_pick_request(exec, Some(empty_picking_info()), None)
      return
    }
  }
  let info = empty_picking_info()
  info.hit = true
  info.picked_mesh = Some(range.mesh)
  info.thin_instance_index = if range.thin { pick_id - range.base } else { -1 }
  let inv_vp = @math.invert_mat4(exec.vp)
  match inv_vp {
    Some(inv) => {
      let ndc_x = 2.0 * exec.sample_x / exec.width.to_double() - 1.0
      let ndc_y = 1.0 - 2.0 * exec.sample_y / exec.height.to_double()
      let wx = inv[0] * ndc_x + inv[4] * ndc_y + inv[8] * depth + inv[12]
      let wy = inv[1] * ndc_x + inv[5] * ndc_y + inv[9] * depth + inv[13]
      let wz = inv[2] * ndc_x + inv[6] * ndc_y + inv[10] * depth + inv[14]
      let ww = inv[3] * ndc_x + inv[7] * ndc_y + inv[11] * depth + inv[15]
      let inv_w = if ww == 0.0 { 1.0 } else { 1.0 / ww }
      let point = @math.Vec3::{ x: wx * inv_w, y: wy * inv_w, z: wz * inv_w, }
      info.picked_point = Some(point)
      let pick_ray = if exec.detailed {
        @math.create_picking_ray(
          exec.sample_x,
          exec.sample_y,
          exec.vp,
          exec.width.to_double(),
          exec.height.to_double(),
        )
      } else {
        None
      }
      let origin = match pick_ray {
        Some(ray) => {
          let d = ray.origin
          (d.0, d.1, d.2)
        }
        None => exec.camera_position
      }
      let dx = point.x - origin.0
      let dy = point.y - origin.1
      let dz = point.z - origin.2
      info.distance = @cmath.hypot(@cmath.hypot(dx, dy), dz)
      if exec.detailed {
        info.ray = pick_ray
        resolve_detailed_info(exec, range, pick_id, info)
      }
    }
    None => ()
  }
  finish_pick_request(exec, Some(info), None)
}

///|
fn pick_snapshot_deformed_position(
  range : PickRange,
  vertex_index : Int32,
  out : FixedArray[Double],
) -> Bool {
  let positions = match range.cpu_positions {
    Some(p) => p
    None => return false
  }
  if vertex_index < 0 || vertex_index * 3 + 2 >= positions.length() {
    return false
  }
  let mut x = positions[vertex_index * 3]
  let mut y = positions[vertex_index * 3 + 1]
  let mut z = positions[vertex_index * 3 + 2]
  match (range.morph_snapshot, range.morph_weights_snapshot) {
    (Some(morph), Some(weights)) =>
      for t = 0; t < morph.targets.length() && t < weights.length(); t = t + 1 {
        let target = morph.targets[t]
        let o = vertex_index * 3
        if o + 2 < target.positions.length() {
          x = x + weights[t] * target.positions[o]
          y = y + weights[t] * target.positions[o + 1]
          z = z + weights[t] * target.positions[o + 2]
        }
      }
    _ => ()
  }
  match (range.skeleton_snapshot, range.bone_snapshot) {
    (Some(skeleton), Some(bones)) => {
      let mut ox = 0.0
      let mut oy = 0.0
      let mut oz = 0.0
      for i = 0; i < 4; i = i + 1 {
        let idx = vertex_index * 4 + i
        if idx < skeleton.joints.length() && idx < skeleton.weights.length() {
          let joint = skeleton.joints[idx]
          if joint >= 0 && joint < skeleton.bone_count {
            let base = joint * 16
            if base + 16 <= bones.length() {
              let w = skeleton.weights[idx]
              ox = ox +
                w *
                (
                  bones[base] * x +
                  bones[base + 4] * y +
                  bones[base + 8] * z +
                  bones[base + 12]
                )
              oy = oy +
                w *
                (
                  bones[base + 1] * x +
                  bones[base + 5] * y +
                  bones[base + 9] * z +
                  bones[base + 13]
                )
              oz = oz +
                w *
                (
                  bones[base + 2] * x +
                  bones[base + 6] * y +
                  bones[base + 10] * z +
                  bones[base + 14]
                )
            }
          }
        }
      }
      match (skeleton.joints1, skeleton.weights1) {
        (Some(joints1), Some(weights1)) =>
          for i = 0; i < 4; i = i + 1 {
            let idx = vertex_index * 4 + i
            if idx < joints1.length() && idx < weights1.length() {
              let joint = joints1[idx]
              if joint >= 0 && joint < skeleton.bone_count {
                let base = joint * 16
                if base + 16 <= bones.length() {
                  let w = weights1[idx]
                  ox = ox +
                    w *
                    (
                      bones[base] * x +
                      bones[base + 4] * y +
                      bones[base + 8] * z +
                      bones[base + 12]
                    )
                  oy = oy +
                    w *
                    (
                      bones[base + 1] * x +
                      bones[base + 5] * y +
                      bones[base + 9] * z +
                      bones[base + 13]
                    )
                  oz = oz +
                    w *
                    (
                      bones[base + 2] * x +
                      bones[base + 6] * y +
                      bones[base + 10] * z +
                      bones[base + 14]
                    )
                }
              }
            }
          }
        _ => ()
      }
      x = ox
      y = oy
      z = oz
    }
    _ => ()
  }
  out[0] = x
  out[1] = y
  out[2] = z
  true
}

///|
fn resolve_detailed_info(
  exec : PickExecution,
  range : PickRange,
  pick_id : Int32,
  info : PickingInfo,
) -> Unit {
  let _ = pick_id
  let detail_bytes = match exec.detail_bytes {
    Some(b) => b
    None => return
  }
  if detail_bytes.length() < 16 {
    return
  }
  let prim_raw = read_u32_le(detail_bytes, 0)
  if prim_raw == 0xffffffffL {
    return
  }
  let primitive_index = prim_raw.to_int()
  let local_point = @math.Vec3::{
    x: read_f32_le(detail_bytes, 4),
    y: read_f32_le(detail_bytes, 8),
    z: read_f32_le(detail_bytes, 12),
  }
  // Snapshot stability for thin instances.
  if range.thin {
    match range.mesh.thin_instances {
      Some(ti) => if ti.version != range.thin_version { return }
      None => return
    }
  }
  let positions = match range.cpu_positions {
    Some(p) => p
    None => return
  }
  let indices = match range.cpu_indices {
    Some(i) => i
    None => return
  }
  info.face_id = primitive_index
  if primitive_index < 0 || primitive_index * 3 + 2 >= indices.length() {
    return
  }
  let i0 = indices[primitive_index * 3]
  let i1 = indices[primitive_index * 3 + 1]
  let i2 = indices[primitive_index * 3 + 2]
  if i0 * 3 + 2 >= positions.length() ||
    i1 * 3 + 2 >= positions.length() ||
    i2 * 3 + 2 >= positions.length() {
    return
  }
  let o0 = i0 * 3
  let o1 = i1 * 3
  let o2 = i2 * 3
  let ax = positions[o0]
  let ay = positions[o0 + 1]
  let az = positions[o0 + 2]
  let e0x = positions[o1] - ax
  let e0y = positions[o1 + 1] - ay
  let e0z = positions[o1 + 2] - az
  let e1x = positions[o2] - ax
  let e1y = positions[o2 + 1] - ay
  let e1z = positions[o2 + 2] - az
  let px = local_point.x - ax
  let py = local_point.y - ay
  let pz = local_point.z - az
  let d00 = e0x * e0x + e0y * e0y + e0z * e0z
  let d01 = e0x * e1x + e0y * e1y + e0z * e1z
  let d11 = e1x * e1x + e1y * e1y + e1z * e1z
  let d20 = px * e0x + py * e0y + pz * e0z
  let d21 = px * e1x + py * e1y + pz * e1z
  let denom = d00 * d11 - d01 * d01
  if denom > -2.220446049250313e-16 && denom < 2.220446049250313e-16 {
    return
  }
  let vertex1_weight = (d11 * d20 - d01 * d21) / denom
  let vertex2_weight = (d00 * d21 - d01 * d20) / denom
  info.bu = clamp_tiny(1.0 - vertex1_weight - vertex2_weight)
  info.bv = clamp_tiny(vertex1_weight)
  let world = detailed_world_matrix(
    range.world,
    range.mesh,
    info.thin_instance_index,
  )
  if range.cpu_normals is Some(_) {
    let normals = range.cpu_normals.unwrap()
    if i0 * 3 + 2 < normals.length() &&
      i1 * 3 + 2 < normals.length() &&
      i2 * 3 + 2 < normals.length() {
      let bu = info.bu
      let bv = info.bv
      let bw = 1.0 - bu - bv
      let mut local_normal = normalize3(
        bu * normals[i0 * 3] + bv * normals[i1 * 3] + bw * normals[i2 * 3],
        bu * normals[i0 * 3 + 1] +
        bv * normals[i1 * 3 + 1] +
        bw * normals[i2 * 3 + 1],
        bu * normals[i0 * 3 + 2] +
        bv * normals[i1 * 3 + 2] +
        bw * normals[i2 * 3 + 2],
      )
      let mut world_normal = transform_normal(world, local_normal)
      match info.ray {
        Some(ray) => {
          let dir = ray.direction
          let dot = world_normal.x * dir.0 +
            world_normal.y * dir.1 +
            world_normal.z * dir.2
          if dot > 0.0 {
            local_normal = @math.Vec3::{
              x: -local_normal.x,
              y: -local_normal.y,
              z: -local_normal.z,
            }
            world_normal = @math.Vec3::{
              x: -world_normal.x,
              y: -world_normal.y,
              z: -world_normal.z,
            }
          }
        }
        None => ()
      }
      info.picked_normal = Some(local_normal)
      info.picked_normal_world = Some(world_normal)
    }
  }
  let mut face_e0x = e0x
  let mut face_e0y = e0y
  let mut face_e0z = e0z
  let mut face_e1x = e1x
  let mut face_e1y = e1y
  let mut face_e1z = e1z
  let d0 = FixedArray::make(3, 0.0)
  let d1 = FixedArray::make(3, 0.0)
  let d2 = FixedArray::make(3, 0.0)
  if pick_snapshot_deformed_position(range, i0, d0) &&
    pick_snapshot_deformed_position(range, i1, d1) &&
    pick_snapshot_deformed_position(range, i2, d2) {
    face_e0x = d1[0] - d0[0]
    face_e0y = d1[1] - d0[1]
    face_e0z = d1[2] - d0[2]
    face_e1x = d2[0] - d0[0]
    face_e1y = d2[1] - d0[1]
    face_e1z = d2[2] - d0[2]
  }
  let mut local_face = normalize3(
    face_e0y * face_e1z - face_e0z * face_e1y,
    face_e0z * face_e1x - face_e0x * face_e1z,
    face_e0x * face_e1y - face_e0y * face_e1x,
  )
  let mut world_face = transform_normal(world, local_face)
  match info.ray {
    Some(ray) => {
      let dir = ray.direction
      let dot = world_face.x * dir.0 +
        world_face.y * dir.1 +
        world_face.z * dir.2
      if dot > 0.0 {
        local_face = @math.Vec3::{
          x: -local_face.x,
          y: -local_face.y,
          z: -local_face.z,
        }
        world_face = @math.Vec3::{
          x: -world_face.x,
          y: -world_face.y,
          z: -world_face.z,
        }
      }
    }
    None => ()
  }
  info.picked_face_normal = Some(local_face)
  info.picked_face_normal_world = Some(world_face)
}

///|
fn picked_face_has_area(mesh : @core.Mesh, face : Int32) -> Bool {
  if face < 0 {
    return false
  }
  let positions = match mesh.cpu_positions() {
    Some(v) => v
    None => return false
  }
  let indices = mesh.cpu_indices()
  if face * 3 + 2 >= indices.length() {
    return false
  }
  let i0 = indices[face * 3]
  let i1 = indices[face * 3 + 1]
  let i2 = indices[face * 3 + 2]
  if i0 < 0 || i1 < 0 || i2 < 0 {
    return false
  }
  if i0 * 3 + 2 >= positions.length() ||
    i1 * 3 + 2 >= positions.length() ||
    i2 * 3 + 2 >= positions.length() {
    return false
  }
  let o0 = i0 * 3
  let o1 = i1 * 3
  let o2 = i2 * 3
  let e0x = positions[o1] - positions[o0]
  let e0y = positions[o1 + 1] - positions[o0 + 1]
  let e0z = positions[o1 + 2] - positions[o0 + 2]
  let e1x = positions[o2] - positions[o0]
  let e1y = positions[o2 + 1] - positions[o0 + 1]
  let e1z = positions[o2 + 2] - positions[o0 + 2]
  let d00 = e0x * e0x + e0y * e0y + e0z * e0z
  let d01 = e0x * e1x + e0y * e1y + e0z * e1z
  let d11 = e1x * e1x + e1y * e1y + e1z * e1z
  let denom = d00 * d11 - d01 * d01
  denom < -2.220446049250313e-16 || denom > 2.220446049250313e-16
}

///|
pub fn get_picked_normal(
  info : PickingInfo,
  use_world_coordinates? : Bool,
) -> @math.Vec3? {
  let use_world = use_world_coordinates.unwrap_or(false)
  if use_world {
    match info.picked_normal_world {
      Some(v) => return Some(v)
      None => ()
    }
  } else {
    match info.picked_normal {
      Some(v) => return Some(v)
      None => ()
    }
  }
  let mesh = match info.picked_mesh {
    Some(m) => m
    None => return None
  }
  if info.face_id < 0 || !picked_face_has_area(mesh, info.face_id) {
    return None
  }
  let normals = match mesh.cpu_normals() {
    Some(v) => v
    None => return None
  }
  let indices = mesh.cpu_indices()
  let face = info.face_id
  let i0 = indices[face * 3]
  let i1 = indices[face * 3 + 1]
  let i2 = indices[face * 3 + 2]
  if i0 * 3 + 2 >= normals.length() ||
    i1 * 3 + 2 >= normals.length() ||
    i2 * 3 + 2 >= normals.length() {
    return None
  }
  let bw = 1.0 - info.bu - info.bv
  let local_normal_default = normalize3(
    info.bu * normals[i0 * 3] + info.bv * normals[i1 * 3] + bw * normals[i2 * 3],
    info.bu * normals[i0 * 3 + 1] +
    info.bv * normals[i1 * 3 + 1] +
    bw * normals[i2 * 3 + 1],
    info.bu * normals[i0 * 3 + 2] +
    info.bv * normals[i1 * 3 + 2] +
    bw * normals[i2 * 3 + 2],
  )
  let world = transform_normal(mesh.world_matrix(), local_normal_default)
  let mut flip = false
  match info.ray {
    Some(ray) => {
      let dir = ray.direction
      flip = world.x * dir.0 + world.y * dir.1 + world.z * dir.2 > 0.0
    }
    None => ()
  }
  if use_world {
    Some(
      if flip {
        @math.Vec3::{ x: -world.x, y: -world.y, z: -world.z, }
      } else {
        world
      },
    )
  } else {
    Some(
      if flip {
        @math.Vec3::{
          x: -local_normal_default.x,
          y: -local_normal_default.y,
          z: -local_normal_default.z,
        }
      } else {
        local_normal_default
      },
    )
  }
}

///|
pub fn get_picked_uv(info : PickingInfo) -> @math.Vec2? {
  let mesh = match info.picked_mesh {
    Some(m) => m
    None => return None
  }
  if info.face_id < 0 || !picked_face_has_area(mesh, info.face_id) {
    return None
  }
  let uvs = match mesh.cpu_uvs() {
    Some(v) => v
    None => return None
  }
  let indices = mesh.cpu_indices()
  let face = info.face_id
  let i0 = indices[face * 3]
  let i1 = indices[face * 3 + 1]
  let i2 = indices[face * 3 + 2]
  if i0 * 2 + 1 >= uvs.length() ||
    i1 * 2 + 1 >= uvs.length() ||
    i2 * 2 + 1 >= uvs.length() {
    return None
  }
  let bw = 1.0 - info.bu - info.bv
  Some(@math.Vec2::{
    x: info.bu * uvs[i0 * 2] + info.bv * uvs[i1 * 2] + bw * uvs[i2 * 2],
    y: info.bu * uvs[i0 * 2 + 1] +
    info.bv * uvs[i1 * 2 + 1] +
    bw * uvs[i2 * 2 + 1],
  })
}

///|
fn release_picker_resources(picker : GpuPicker) -> Unit {
  match picker.targets {
    Some(t) => {
      t.color_view.release()
      t.color_texture.destroy()
      t.depth_color_view.release()
      t.depth_color_texture.destroy()
      t.depth_view.release()
      t.depth_texture.destroy()
      t.color_staging.destroy()
      t.depth_staging.destroy()
      match t.detail_view {
        Some(v) => v.release()
        None => ()
      }
      match t.detail_texture {
        Some(tex) => tex.destroy()
        None => ()
      }
      match t.detail_staging {
        Some(b) => b.destroy()
        None => ()
      }
      picker.targets = None
    }
    None => ()
  }
  match picker.scene_bg {
    Some(bg) => bg.release()
    None => ()
  }
  match picker.scene_ubo {
    Some(b) => b.destroy()
    None => ()
  }
  match picker.scene_layout {
    Some(l) => l.release()
    None => ()
  }
  match picker.regular_layout {
    Some(l) => l.release()
    None => ()
  }
  match picker.thin_layout {
    Some(l) => l.release()
    None => ()
  }
  child_pipelines(picker)
}

///|
fn child_pipelines(picker : GpuPicker) -> Unit {
  for entry in picker.pipelines {
    entry.1.release()
  }
  picker.pipelines.clear()
  picker.scene_bg = None
  picker.scene_ubo = None
  picker.scene_layout = None
  picker.regular_layout = None
  picker.thin_layout = None
}

///|
pub fn dispose_picker(picker : GpuPicker) -> Unit {
  if picker.disposed {
    return
  }
  picker.disposed = true
  let pending = picker.pending.copy()
  picker.pending.clear()
  for req in pending {
    (req.on_error)(picking_error("pickAsync: picker was disposed"))
  }
  if picker.busy {
    picker.pending_dispose = true
  } else {
    release_picker_resources(picker)
  }
}
