// Environment & cube skybox background renderables.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/material/pbr/scene-size.ts, src/material/pbr/background-solid-skybox.ts,
// src/material/pbr/background-hdr-skybox.ts,
// src/material/pbr/cubemap-skybox-material.ts,
// src/material/pbr/environment-skybox-shader-composer.ts,
// src/material/pbr/fragments/environment-rotation-fragment.ts,
// src/material/pbr/fragments/environment-blur-fragment.ts,
// src/material/standard/skybox-cubemap.ts, src/loader-skybox/load-skybox.ts.

///|
#derive(Eq)
priv enum BackgroundKind {
  SolidSkybox
  HdrSkybox
  CubeMapSkybox
}

///|
priv struct BackgroundItem {
  id : Int32
  seq : Int32
  kind : BackgroundKind
  order : Int32
  ubo_floats : FixedArray[Double]
  cube_view : @gpu.TextureView?
  cube_sampler : @gpu.Sampler?
  pos_bytes : Bytes
  norm_bytes : Bytes?
  idx_bytes : Bytes
  index_count : Int32
  index_format : @gpu.IndexFormat
  frag_wgsl : String
}

///|
fn u16_le_bytes(values : FixedArray[Int32]) -> Bytes {
  let b = @buffer.Buffer::Buffer(capacity=values.length() * 2)
  for v in values {
    b.write_uint_le(v.reinterpret_as_uint())
  }
  let raw = b.to_bytes()
  Bytes::makei(values.length() * 2, fn(i) { raw[i / 2 * 4 + i % 2] })
}

///|
fn u32_le_bytes(values : Array[Int32]) -> Bytes {
  let b = @buffer.Buffer::Buffer(capacity=values.length() * 4)
  for v in values {
    b.write_uint_le(v.reinterpret_as_uint())
  }
  b.to_bytes()
}

///|
fn skybox_box_geometry(
  half_size : Double,
) -> (FixedArray[Double], FixedArray[Int32]) {
  let s = half_size
  let positions : FixedArray[Double] = FixedArray::from_array([
    -s,
    -s,
    -s,
    s,
    -s,
    -s,
    -s,
    s,
    -s,
    s,
    s,
    -s,
    -s,
    -s,
    s,
    s,
    -s,
    s,
    -s,
    s,
    s,
    s,
    s,
    s,
  ])
  let indices : FixedArray[Int32] = FixedArray::from_array([
    6, 4, 5, 7, 6, 5, 0, 2, 3, 1, 0, 3, 5, 1, 3, 7, 5, 3, 0, 4, 6, 2, 0, 6, 3, 2,
    6, 7, 3, 6, 0, 1, 5, 4, 0, 5,
  ])
  (positions, indices)
}

///|
fn identity_translated_world(root : @math.Vec3) -> @math.Mat4 {
  @math.create_translation_mat4(root.x, root.y, root.z)
}

///|
fn SceneContext::next_bg_seq(self : SceneContext) -> Int32 {
  let s = self.next_background_seq
  self.next_background_seq = s + 1
  s
}

///|
/// Adds the environment default solid-color skybox renderable (order 0).
pub fn SceneContext::add_solid_skybox_background(
  self : SceneContext,
  sky_half_size : Double,
  root_position : @math.Vec3,
  primary_color : @math.Vec3,
) -> Unit {
  let world = identity_translated_world(root_position)
  let cc = self.clear_color
  let ubo : FixedArray[Double] = FixedArray::make(24, 0.0)
  for i in 0..<16 {
    ubo[i] = world[i]
  }
  ubo[16] = primary_color.x
  ubo[17] = primary_color.y
  ubo[18] = primary_color.z
  ubo[20] = cc.r
  ubo[21] = cc.g
  ubo[22] = cc.b
  let (pos, idx) = skybox_box_geometry(sky_half_size)
  self.backgrounds.push({
    id: next_entity_id(),
    seq: self.next_bg_seq(),
    kind: BackgroundKind::SolidSkybox,
    order: 0,
    ubo_floats: ubo,
    cube_view: None,
    cube_sampler: None,
    pos_bytes: f32_bytes(pos),
    norm_bytes: None,
    idx_bytes: u16_le_bytes(idx),
    index_count: idx.length(),
    index_format: @gpu.IndexFormat::Uint16,
    frag_wgsl: bg_solid_frag_wgsl,
  })
}

///|
/// Adds the environment HDR cubemap skybox renderable (order 0). Exposure and
/// contrast are snapshotted at build time into the skybox UBO, matching
/// upstream deferred-builder semantics.
pub fn SceneContext::add_hdr_skybox_background(
  self : SceneContext,
  env : @texture.EnvironmentTextures,
  sky_half_size : Double,
  root_position : @math.Vec3,
  primary_color : @math.Vec3,
) -> Unit {
  let world = identity_translated_world(root_position)
  let cc = self.clear_color
  let ubo : FixedArray[Double] = FixedArray::make(28, 0.0)
  for i in 0..<16 {
    ubo[i] = world[i]
  }
  ubo[16] = primary_color.x
  ubo[17] = primary_color.y
  ubo[18] = primary_color.z
  ubo[20] = cc.r
  ubo[21] = cc.g
  ubo[22] = cc.b
  ubo[24] = self.image_processing.exposure
  ubo[25] = self.image_processing.contrast
  let (pos, idx) = skybox_box_geometry(sky_half_size)
  self.backgrounds.push({
    id: next_entity_id(),
    seq: self.next_bg_seq(),
    kind: BackgroundKind::HdrSkybox,
    order: 0,
    ubo_floats: ubo,
    cube_view: Some(env.specular_cube_view),
    cube_sampler: Some(env.cube_sampler),
    pos_bytes: f32_bytes(pos),
    norm_bytes: None,
    idx_bytes: u16_le_bytes(idx),
    index_count: idx.length(),
    index_format: @gpu.IndexFormat::Uint16,
    frag_wgsl: self.compose_skybox_fragment(bg_hdr_frag_wgsl, "hdr"),
  })
}

///|
/// Internal cross-package helper backing `loadSkybox` (upstream
/// `load-skybox.ts`): registers an order-0 Standard cubemap skybox with
/// `createBoxData(size)` positions/normals and an identity world matrix.
pub fn add_cube_skybox_background(
  scene : SceneContext,
  cube : @texture.CubeTexture,
  size : Double,
) -> Unit {
  let box = @mesh.create_box_data(options=@mesh.BoxOptions::new(size~))
  let idx32 : Array[Int32] = []
  for v in box.indices {
    idx32.push(v)
  }
  scene.backgrounds.push({
    id: next_entity_id(),
    seq: scene.next_bg_seq(),
    kind: BackgroundKind::CubeMapSkybox,
    order: 0,
    ubo_floats: @math.create_identity_mat4(),
    cube_view: Some(cube.view),
    cube_sampler: Some(cube.sampler),
    pos_bytes: f32_bytes(box.positions),
    norm_bytes: Some(f32_bytes(box.normals)),
    idx_bytes: u32_le_bytes(idx32),
    index_count: box.index_count,
    index_format: @gpu.IndexFormat::Uint32,
    frag_wgsl: bg_std_cube_frag_wgsl,
  })
}

///|
fn SceneContext::clear_backgrounds(self : SceneContext) -> Unit {
  self.backgrounds.clear()
}

///|
/// Pure skybox fragment patcher matching upstream
/// `composeSkyboxFragment` + environment skybox shader composer:
/// - With no rotation/blur patches registered, returns `fragment` unchanged.
/// - For `kind == "hdr"`, prepends `scene_ubo_wgsl` when patches exist.
/// - Slot 0 (rotation) then slot 1 (blur) string rewrites on the cubemap sample.
pub fn SceneContext::compose_skybox_fragment(
  self : SceneContext,
  fragment : String,
  kind : String,
) -> String {
  let has_rot = self.skybox_rotation_patch != 0
  let has_blur = self.skybox_blur_patch
  if !has_rot && !has_blur {
    return fragment
  }
  let mut out = if kind == "hdr" {
    @shader.scene_ubo_wgsl + fragment
  } else {
    fragment
  }
  if has_rot {
    let angle = if self.skybox_rotation_patch == 1 {
      "scene.envRotationY"
    } else {
      "f32(" + self.skybox_fixed_rotation.to_string() + ")"
    }
    out = rewrite_skybox_rotation(out, angle)
  }
  if has_blur {
    let lod_tail = if kind == "dds" {
      "0.8"
    } else {
      "scene.vImageInfos.z+scene._envPad2"
    }
    out = rewrite_skybox_blur(out, lod_tail)
  }
  out
}

///|
fn is_ident_start(c : Int32) -> Bool {
  (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95
}

///|
fn is_ident_char(c : Int32) -> Bool {
  is_ident_start(c) || (c >= 48 && c <= 57)
}

///|
fn sub_str(s : String, start : Int32, end : Int32) -> String {
  s.exact_view(start~, end~).to_owned()
}

///|
/// Mirrors upstream `_rotateSkyboxDirection`: finds
/// `var <dir> = normalize(<obj>.positionUVW);` in the shader (whitespace
/// tolerant, matching upstream regex) and injects rotation right after it.
fn rewrite_skybox_rotation(fragment : String, angle_expr : String) -> String {
  let n = fragment.length()
  let mut i = 0
  let mut found : (Int32, String)? = None
  while i < n && found is None {
    if fragment.at(i) == 'v' &&
      i + 4 < n &&
      sub_str(fragment, i, i + 4) == "var " {
      let mut j = i + 4
      while j < n && fragment.at(j).to_int() <= 32 {
        j += 1
      }
      let name_start = j
      if j < n && is_ident_start(fragment.at(j).to_int()) {
        j += 1
        while j < n && is_ident_char(fragment.at(j).to_int()) {
          j += 1
        }
        let dir_name = sub_str(fragment, name_start, j)
        while j < n && fragment.at(j).to_int() <= 32 {
          j += 1
        }
        if j < n && fragment.at(j) == '=' {
          j += 1
          while j < n && fragment.at(j).to_int() <= 32 {
            j += 1
          }
          if sub_str(fragment, j, if j + 10 <= n { j + 10 } else { n }) ==
            "normalize(" {
            j += 10
            let arg_start = j
            while j < n && is_ident_char(fragment.at(j).to_int()) {
              j += 1
            }
            let arg = sub_str(fragment, arg_start, j)
            if sub_str(fragment, j, if j + 14 <= n { j + 14 } else { n }) ==
              ".positionUVW);" {
              let end = j + 14
              let _ = arg
              found = Some((end, dir_name))
            }
          }
        }
      }
    }
    if found is None {
      i += 1
    }
  }
  match found {
    None => fragment
    Some((end, dir)) => {
      let rot = "let _erc=cos(" +
        angle_expr +
        ");let _ers=sin(" +
        angle_expr +
        ");" +
        dir +
        "=vec3f(" +
        dir +
        ".x*_erc+" +
        dir +
        ".z*_ers," +
        dir +
        ".y,-" +
        dir +
        ".x*_ers+" +
        dir +
        ".z*_erc);"
      sub_str(fragment, 0, end) +
      rot +
      sub_str(fragment, end, fragment.length())
    }
  }
}

///|
/// Mirrors upstream `environment-blur-fragment.ts` `_apply` on the HDR sample:
/// `textureSampleLevel(<cube>, <smp>, <dir>, 0.0).rgb` -> fractional LOD.
fn rewrite_skybox_blur(fragment : String, lod_tail : String) -> String {
  match fragment.find("textureSampleLevel(") {
    None => fragment
    Some(idx) => {
      let call_start = idx + "textureSampleLevel(".length()
      let mut j = call_start
      let n = fragment.length()
      while j < n && fragment.at(j).to_int() <= 32 {
        j += 1
      }
      let c_start = j
      while j < n && fragment.at(j) != ',' {
        j += 1
      }
      let cubemap = sub_str(fragment, c_start, j).trim().to_owned()
      j += 1
      while j < n && fragment.at(j).to_int() <= 32 {
        j += 1
      }
      let s_start = j
      while j < n && fragment.at(j) != ',' {
        j += 1
      }
      let sampler = sub_str(fragment, s_start, j).trim().to_owned()
      j += 1
      while j < n && fragment.at(j).to_int() <= 32 {
        j += 1
      }
      let d_start = j
      while j < n && fragment.at(j) != ',' {
        j += 1
      }
      let dir = sub_str(fragment, d_start, j).trim().to_owned()
      j += 1
      while j < n && fragment.at(j).to_int() <= 32 {
        j += 1
      }
      // Match upstream `0(?:\.0?)?\s*\)\.rgb` after the comma.
      let mut k = j
      if k < n && fragment.at(k) == '0' {
        k += 1
        if k < n && fragment.at(k) == '.' {
          k += 1
          if k < n && fragment.at(k) == '0' {
            k += 1
          }
        }
      }
      while k < n && fragment.at(k).to_int() <= 32 {
        k += 1
      }
      if sub_str(fragment, k, if k + 5 <= n { k + 5 } else { n }) != ").rgb" {
        return fragment
      }
      let tail_end = k + 5
      let lod = "clamp(scene._envPad1*log2(f32(textureDimensions(" +
        cubemap +
        ").x))*" +
        lod_tail +
        ",0.0,f32(textureNumLevels(" +
        cubemap +
        ")-1))"
      let repl = "textureSampleLevel(" +
        cubemap +
        "," +
        sampler +
        "," +
        dir +
        ",0.0+(" +
        lod +
        ")).rgb"
      sub_str(fragment, 0, idx) + repl + sub_str(fragment, tail_end, n)
    }
  }
}

///|
/// Computes ground/skybox size and root position from scene world AABB
/// (upstream `computeSceneSize`). Returns `(groundSize, skyboxSize, root)`.
pub fn compute_scene_environment_size(
  scene : SceneContext,
  user_skybox_size? : Double,
) -> (Double, Double, @math.Vec3) {
  let mut min_x = @double.infinity
  let mut min_y = @double.infinity
  let mut min_z = @double.infinity
  let mut max_x = @double.neg_infinity
  let mut max_y = @double.neg_infinity
  let mut max_z = @double.neg_infinity
  for m in scene.meshes {
    match (m.bound_min, m.bound_max) {
      (Some(bmin), Some(bmax)) => {
        let world = m.world_matrix()
        let center = [
          (bmin.0 + bmax.0) * 0.5,
          (bmin.1 + bmax.1) * 0.5,
          (bmin.2 + bmax.2) * 0.5,
        ]
        let extent = [
          (bmax.0 - bmin.0) * 0.5,
          (bmax.1 - bmin.1) * 0.5,
          (bmax.2 - bmin.2) * 0.5,
        ]
        for row in 0..<3 {
          let mut tc = world[12 + row]
          let mut tr = 0.0
          for col in 0..<3 {
            let coeff = world[col * 4 + row]
            tc += coeff * center[col]
            tr += coeff.abs() * extent[col]
          }
          let lo = tc - tr
          let hi = tc + tr
          if row == 0 {
            if lo < min_x {
              min_x = lo
            }
            if hi > max_x {
              max_x = hi
            }
          } else if row == 1 {
            if lo < min_y {
              min_y = lo
            }
            if hi > max_y {
              max_y = hi
            }
          } else {
            if lo < min_z {
              min_z = lo
            }
            if hi > max_z {
              max_z = hi
            }
          }
        }
      }
      _ => ()
    }
  }
  let sky_default = user_skybox_size.unwrap_or(20.0)
  if !min_x.is_finite() {
    return (15.0, sky_default, { x: 0.0, y: 0.0, z: 0.0, })
  }
  let dx = max_x - min_x
  let dy = max_y - min_y
  let dz = max_z - min_z
  let diag = (dx * dx + dy * dy + dz * dz).sqrt()
  let mut ground_size = 15.0
  let mut sky_size = sky_default
  match scene.camera {
    Some(cam) =>
      match cam.upper_radius_limit {
        Some(ul) =>
          if ul != 0.0 {
            ground_size = ul * 2.0
            sky_size = ground_size
          }
        None => ()
      }
    None => ()
  }
  if diag > ground_size {
    ground_size = diag * 2.0
    sky_size = ground_size
  }
  ground_size *= 1.1
  sky_size *= 1.5
  let root : @math.Vec3 = {
    x: min_x + dx * 0.5,
    y: min_y - 0.00001,
    z: min_z + dz * 0.5,
  }
  (ground_size, sky_size, root)
}

// ── GPU background draws owned by RenderTask ─────────────────────────────────

///|
priv struct BackgroundDraw {
  background_id : Int32
  kind : BackgroundKind
  pos_buffer : @gpu.Buffer
  norm_buffer : @gpu.Buffer?
  index_buffer : @gpu.Buffer
  index_count : Int32
  index_format : @gpu.IndexFormat
  ubo : @gpu.Buffer
  bind_group : @gpu.BindGroup
  group1_layout : @gpu.BindGroupLayout
  pipeline_layout : @gpu.PipelineLayout
  vert_module : @gpu.ShaderModule
  frag_module : @gpu.ShaderModule
  pipelines : Array[(String, @gpu.RenderPipeline)]
}

///|
fn uniform_buf_bg(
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
fn upload_vertex_buf(
  device : @gpu.Device,
  data : Bytes,
  label : String,
) -> @gpu.Buffer {
  let buf = device.create_buffer(
    @gpu.BufferDescriptor::new(
      data.length().to_int64(),
      @gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
  device.queue().write_buffer(buf, 0L, data)
  buf
}

///|
fn bg_pipeline_for(
  device : @gpu.Device,
  draw : BackgroundDraw,
  format : @gpu.TextureFormat,
  samples : Int32,
) -> @gpu.RenderPipeline {
  let key = format.to_string() + ":" + samples.to_string()
  for entry in draw.pipelines {
    if entry.0 == key {
      return entry.1
    }
  }
  let depth_write = draw.kind == BackgroundKind::CubeMapSkybox
  let cull = if draw.kind == BackgroundKind::CubeMapSkybox {
    @gpu.CullMode::None
  } else {
    @gpu.CullMode::Back
  }
  let buffers : Array[@gpu.VertexBufferLayout?] = [
    Some(@gpu.VertexBufferLayout::{
      array_stride: 12L,
      step_mode: @gpu.VertexStepMode::Vertex,
      attributes: [
        @gpu.VertexAttribute::{
          format: @gpu.VertexFormat::Float32X3,
          offset: 0L,
          shader_location: 0,
        },
      ],
    }),
  ]
  if draw.norm_buffer is Some(_) {
    buffers.push(
      Some(@gpu.VertexBufferLayout::{
        array_stride: 12L,
        step_mode: @gpu.VertexStepMode::Vertex,
        attributes: [
          @gpu.VertexAttribute::{
            format: @gpu.VertexFormat::Float32X3,
            offset: 0L,
            shader_location: 1,
          },
        ],
      }),
    )
  }
  let pipeline = device.create_render_pipeline(@gpu.RenderPipelineDescriptor::{
    label: "skybox-pipeline-" + key,
    layout: Some(draw.pipeline_layout),
    vertex: @gpu.VertexState::{
      shader_module: draw.vert_module,
      entry_point: Some("main"),
      buffers,
      constants: [],
    },
    primitive: @gpu.PrimitiveState::{
      topology: @gpu.PrimitiveTopology::TriangleList,
      strip_index_format: None,
      front_face: @gpu.FrontFace::Ccw,
      cull_mode: cull,
      unclipped_depth: false,
    },
    depth_stencil: Some(
      @gpu.DepthStencilState::new(
        @gpu.TextureFormat::Depth24Plus,
        depth_write_enabled=depth_write,
        depth_compare=@gpu.CompareFunction::GreaterEqual,
      ),
    ),
    multisample: @gpu.MultisampleState::{
      count: samples,
      mask: 0xffffffff,
      alpha_to_coverage_enabled: false,
    },
    fragment: Some(@gpu.FragmentState::{
      shader_module: draw.frag_module,
      entry_point: Some("main"),
      targets: [Some(@gpu.ColorTargetState::new(format))],
      constants: [],
    }),
  })
  draw.pipelines.push((key, pipeline))
  pipeline
}

///|
fn RenderTask::create_background_draw(
  self : RenderTask,
  gpu : TaskGpu,
  item : BackgroundItem,
) -> BackgroundDraw {
  let device = self.engine.device
  let group0_layout = gpu.group0_layout
  let entries_bgl : Array[@gpu.BindGroupLayoutEntry] = [
    {
      binding: 0,
      visibility: @gpu.SHADER_STAGE_VERTEX | @gpu.SHADER_STAGE_FRAGMENT,
      resource: @gpu.BindGroupLayoutEntryResource::Buffer(
        @gpu.BufferBindingLayout::default(),
      ),
    },
  ]
  let vert_code = match item.kind {
    BackgroundKind::SolidSkybox => bg_solid_vert_wgsl
    BackgroundKind::HdrSkybox => bg_hdr_vert_wgsl
    BackgroundKind::CubeMapSkybox => bg_std_cube_vert_wgsl
  }
  if item.kind != BackgroundKind::SolidSkybox {
    entries_bgl.push({
      binding: 1,
      visibility: @gpu.SHADER_STAGE_FRAGMENT,
      resource: @gpu.BindGroupLayoutEntryResource::Texture(@gpu.TextureBindingLayout::{
        sample_type: @gpu.TextureSampleType::Float,
        view_dimension: @gpu.TextureViewDimension::Cube,
        multisampled: false,
      }),
    })
    entries_bgl.push({
      binding: 2,
      visibility: @gpu.SHADER_STAGE_FRAGMENT,
      resource: @gpu.BindGroupLayoutEntryResource::Sampler(@gpu.SamplerBindingLayout::{
        type_: @gpu.SamplerBindingType::Filtering,
      }),
    })
  }
  let group1_layout = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new(entries_bgl, label="skybox-mesh-bgl"),
  )
  let ubo = uniform_buf_bg(
    device,
    (item.ubo_floats.length() * 4).to_int64(),
    "skybox-ubo",
  )
  device.queue().write_buffer(ubo, 0L, f32_bytes(item.ubo_floats))
  let entries_bg : Array[@gpu.BindGroupEntry] = [
    {
      binding: 0,
      resource: @gpu.BindingResource::Buffer(@gpu.BufferBinding::new(ubo)),
    },
  ]
  if item.kind != BackgroundKind::SolidSkybox {
    entries_bg.push({
      binding: 1,
      resource: @gpu.BindingResource::TextureView(item.cube_view.unwrap()),
    })
    entries_bg.push({
      binding: 2,
      resource: @gpu.BindingResource::Sampler(item.cube_sampler.unwrap()),
    })
  }
  let bind_group = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "skybox-mesh-bg",
    layout: group1_layout,
    entries: entries_bg,
  })
  let pipeline_layout = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new(
      [Some(group0_layout), Some(group1_layout)],
      label="skybox-layout",
    ),
  )
  let vert_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(vert_code, label="skybox-vert"),
  )
  let frag_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(item.frag_wgsl, label="skybox-frag"),
  )
  let pos_buffer = upload_vertex_buf(device, item.pos_bytes, "skybox-pos")
  let norm_buffer = match item.norm_bytes {
    Some(nb) => Some(upload_vertex_buf(device, nb, "skybox-norm"))
    None => None
  }
  let index_buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      item.idx_bytes.length().to_int64(),
      @gpu.BUFFER_USAGE_INDEX | @gpu.BUFFER_USAGE_COPY_DST,
      label="skybox-idx",
    ),
  )
  device.queue().write_buffer(index_buffer, 0L, item.idx_bytes)
  let draw = BackgroundDraw::{
    background_id: item.id,
    kind: item.kind,
    pos_buffer,
    norm_buffer,
    index_buffer,
    index_count: item.index_count,
    index_format: item.index_format,
    ubo,
    bind_group,
    group1_layout,
    pipeline_layout,
    vert_module,
    frag_module,
    pipelines: [],
  }
  let format = self.config.rt.descriptor.format.unwrap_or(
    self.scene.surface.format,
  )
  let _ = bg_pipeline_for(
    device,
    draw,
    format,
    self.config.rt.descriptor.samples,
  )
  draw
}

///|
fn release_background_draw(draw : BackgroundDraw) -> Unit {
  for entry in draw.pipelines {
    entry.1.release()
  }
  draw.pipelines.clear()
  draw.bind_group.release()
  draw.group1_layout.release()
  draw.pipeline_layout.release()
  draw.vert_module.release()
  draw.frag_module.release()
  draw.pos_buffer.destroy()
  match draw.norm_buffer {
    Some(nb) => nb.destroy()
    None => ()
  }
  draw.index_buffer.destroy()
  draw.ubo.destroy()
}

///|
fn RenderTask::sync_background_draws(self : RenderTask, gpu : TaskGpu) -> Unit {
  let existing = self.bg_draws
  let kept : Array[BackgroundDraw] = []
  let next : Array[BackgroundDraw] = []
  for item in self.scene.backgrounds {
    let mut found : BackgroundDraw? = None
    for d in existing {
      if d.background_id == item.id {
        found = Some(d)
      }
    }
    match found {
      Some(d) => {
        kept.push(d)
        next.push(d)
      }
      None => next.push(self.create_background_draw(gpu, item))
    }
  }
  for d in existing {
    let mut still = false
    for k in kept {
      if k.background_id == d.background_id {
        still = true
      }
    }
    if !still {
      release_background_draw(d)
    }
  }
  self.bg_draws.clear()
  for d in next {
    self.bg_draws.push(d)
  }
}

///|
fn draw_background_item(
  pass : @gpu.RenderPassEncoder,
  draw : BackgroundDraw,
) -> Unit {
  pass.set_bind_group(1, Some(draw.bind_group))
  pass.set_vertex_buffer(0, Some(draw.pos_buffer))
  match draw.norm_buffer {
    Some(nb) => pass.set_vertex_buffer(1, Some(nb))
    None => ()
  }
  pass.set_index_buffer(draw.index_buffer, draw.index_format)
  pass.draw_indexed(draw.index_count)
}

///|
priv struct DrawPlanEntry {
  order : Int32
  seq : Int32
  is_bg : Bool
  index : Int32
}

///|
fn draw_plan_compare(a : DrawPlanEntry, b : DrawPlanEntry) -> Int32 {
  if a.order != b.order {
    a.order - b.order
  } else {
    a.seq - b.seq
  }
}

///|
fn RenderTask::build_draw_plan(self : RenderTask) -> Array[DrawPlanEntry] {
  let plan : Array[DrawPlanEntry] = []
  for bg in self.scene.backgrounds {
    for i in 0..<self.bg_draws.length() {
      if self.bg_draws[i].background_id == bg.id {
        plan.push({ order: bg.order, seq: bg.seq, is_bg: true, index: i, })
      }
    }
  }
  for i, draw in self.draws {
    plan.push({ order: draw.order, seq: draw.seq, is_bg: false, index: i, })
  }
  plan.sort_by(draw_plan_compare)
  plan
}

///|
fn RenderTask::execute_background_draw(
  self : RenderTask,
  pass : @gpu.RenderPassEncoder,
  bg_index : Int32,
  format : @gpu.TextureFormat,
  samples : Int32,
) -> Unit {
  let draw = self.bg_draws[bg_index]
  let device = self.engine.device
  let pipeline = bg_pipeline_for(device, draw, format, samples)
  pass.set_pipeline(pipeline)
  draw_background_item(pass, draw)
}
