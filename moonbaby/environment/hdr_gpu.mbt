// GPU pipelines for HDR → IBL and RGBD `.env` decoding.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/loader-hdr/hdr-ibl-pipeline.ts and src/loader-env/rgbd-decode.ts.
// Uses explicit bind group layouts and pipeline layouts (WebGPU-valid on
// every backend without relying on "auto" layout inference).

///|
fn env_uniform_buffer(
  device : @gpu.Device,
  label : String,
  size : Int64,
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
fn compute_bgl_entry_uniform(binding : Int32) -> @gpu.BindGroupLayoutEntry {
  {
    binding,
    visibility: @gpu.SHADER_STAGE_COMPUTE,
    resource: @gpu.BindGroupLayoutEntryResource::Buffer(
      @gpu.BufferBindingLayout::default(),
    ),
  }
}

///|
fn compute_bgl_entry_tex(
  binding : Int32,
  sample : @gpu.TextureSampleType,
) -> @gpu.BindGroupLayoutEntry {
  {
    binding,
    visibility: @gpu.SHADER_STAGE_COMPUTE,
    resource: @gpu.BindGroupLayoutEntryResource::Texture(@gpu.TextureBindingLayout::{
      sample_type: sample,
      view_dimension: @gpu.TextureViewDimension::D2D,
      multisampled: false,
    }),
  }
}

///|
fn compute_bgl_entry_storage(
  binding : Int32,
  dim : @gpu.TextureViewDimension,
) -> @gpu.BindGroupLayoutEntry {
  {
    binding,
    visibility: @gpu.SHADER_STAGE_COMPUTE,
    resource: @gpu.BindGroupLayoutEntryResource::StorageTexture(@gpu.StorageTextureBindingLayout::{
      access: @gpu.StorageTextureAccess::WriteOnly,
      format: @gpu.TextureFormat::Rgba16Float,
      view_dimension: dim,
    }),
  }
}

///|
fn make_compute_pipeline(
  device : @gpu.Device,
  label : String,
  wgsl : String,
  bgl_entries : Array[@gpu.BindGroupLayoutEntry],
  entry_point : String,
  constants : Array[@gpu.ConstantEntry],
) -> (
  @gpu.ComputePipeline,
  @gpu.BindGroupLayout,
  @gpu.ShaderModule,
  @gpu.PipelineLayout,
) {
  let shader_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(wgsl, label~),
  )
  let bgl = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new(bgl_entries, label~),
  )
  let layout = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new([Some(bgl)], label~),
  )
  let pipeline = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
    label,
    layout: Some(layout),
    shader_module,
    entry_point: Some(entry_point),
    constants,
  })
  (pipeline, bgl, shader_module, layout)
}

///|
fn submit_compute_once(
  device : @gpu.Device,
  pipeline : @gpu.ComputePipeline,
  bind_group : @gpu.BindGroup,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Unit {
  let encoder = device.create_command_encoder()
  let pass = encoder.begin_compute_pass()
  pass.set_pipeline(pipeline)
  pass.set_bind_group(0, Some(bind_group))
  pass.dispatch_workgroups(x, y~, z~)
  pass.end()
  let cmd = encoder.finish()
  device.queue().submit([cmd])
  cmd.release()
  encoder.release()
}

///|
/// Converts an equirectangular HDR panorama to a 6-face linear `rgba16float`
/// cubemap via compute shader (upstream `equirectToCubemapGPU`).
pub fn equirect_to_cubemap_gpu(
  device : @gpu.Device,
  hdr : HdrImage,
  face_size : Int32,
) -> @gpu.Texture raise EnvironmentError {
  if face_size < 1 {
    raise EnvironmentError::Unsupported(
      "loadHdrEnvironment: faceSize must be >= 1 (got " +
      face_size.to_string() +
      ")",
    )
  }
  let usage_src = @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
    @gpu.TEXTURE_USAGE_COPY_DST
  let equirect_tex = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(hdr.width, hdr.height),
      @gpu.TextureFormat::Rgba32Float,
      usage_src,
      label="hdr-equirect",
    ),
  )
  let rgba = @buffer.Buffer::Buffer(capacity=hdr.width * hdr.height * 16)
  for i in 0..<(hdr.width * hdr.height).to_int() {
    rgba.write_float_le(@float.Float::from_double(hdr.data[i * 3]))
    rgba.write_float_le(@float.Float::from_double(hdr.data[i * 3 + 1]))
    rgba.write_float_le(@float.Float::from_double(hdr.data[i * 3 + 2]))
    rgba.write_float_le(@float.Float::from_double(1.0))
  }
  device
  .queue()
  .write_texture(
    @gpu.TexelCopyTextureInfo::{
      texture: equirect_tex,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
    },
    rgba.to_bytes(),
    @gpu.TexelCopyBufferLayout::{
      offset: 0L,
      bytes_per_row: Some(hdr.width * 16),
      rows_per_image: Some(hdr.height),
    },
    @gpu.Extent3D::new(hdr.width, hdr.height, depth_or_array_layers=1),
  )
  let cube_tex = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(face_size, face_size, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba16Float,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
      @gpu.TEXTURE_USAGE_STORAGE_BINDING |
      @gpu.TEXTURE_USAGE_COPY_SRC,
      label="hdr-cubemap",
      mip_level_count=1,
    ),
  )
  let (pipeline, bgl, shader_module, layout) = make_compute_pipeline(
    device,
    "hdr-equirect-to-cube",
    eq_cube_wgsl,
    [
      compute_bgl_entry_tex(0, @gpu.TextureSampleType::UnfilterableFloat),
      compute_bgl_entry_storage(1, @gpu.TextureViewDimension::D2DArray),
      compute_bgl_entry_uniform(2),
    ],
    "main",
    [],
  )
  let param_buf = env_uniform_buffer(device, "hdr-equirect-params", 16L)
  let params = @buffer.Buffer::Buffer(capacity=16)
  params.write_uint_le(face_size.reinterpret_as_uint())
  params.write_uint_le(hdr.width.reinterpret_as_uint())
  params.write_uint_le(hdr.height.reinterpret_as_uint())
  params.write_uint_le(0U)
  device.queue().write_buffer(param_buf, 0L, params.to_bytes())
  let in_view = equirect_tex.create_view()
  let out_view = cube_tex.create_view(descriptor=@gpu.TextureViewDescriptor::{
    label: "hdr-cubemap-array",
    format: None,
    dimension: Some(@gpu.TextureViewDimension::D2DArray),
    aspect: @gpu.TextureAspect::All,
    base_mip_level: 0,
    mip_level_count: Some(1),
    base_array_layer: 0,
    array_layer_count: Some(6),
    usage: None,
    swizzle: None,
  })
  let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "hdr-equirect-to-cube",
    layout: bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::TextureView(in_view),
      },
      @gpu.BindGroupEntry::{
        binding: 1,
        resource: @gpu.BindingResource::TextureView(out_view),
      },
      @gpu.BindGroupEntry::{
        binding: 2,
        resource: @gpu.BindingResource::Buffer(
          @gpu.BufferBinding::new(param_buf),
        ),
      },
    ],
  })
  let wg = (face_size + 7) / 8
  submit_compute_once(device, pipeline, bg, wg, wg, 6)
  bg.release()
  in_view.release()
  out_view.release()
  equirect_tex.destroy()
  param_buf.destroy()
  pipeline.release()
  layout.release()
  bgl.release()
  shader_module.release()
  cube_tex
}

///|
priv struct BrdfCacheEntry {
  device : @gpu.Device
  pipeline : @gpu.ComputePipeline
  bgl : @gpu.BindGroupLayout
}

///|
let brdf_pipeline_cache : Ref[BrdfCacheEntry?] = { val: None, }

///|
fn brdf_entry_for(device : @gpu.Device) -> BrdfCacheEntry {
  match brdf_pipeline_cache.val {
    Some(entry) =>
      if physical_equal(entry.device, device) {
        return entry
      } else {
        // Match upstream's single-current-device cache without retaining every
        // disposed device forever.
        entry.pipeline.release()
        entry.bgl.release()
      }
    None => ()
  }
  let (pipeline, bgl, shader_module, layout) = make_compute_pipeline(
    device,
    "hdr-brdf-lut",
    brdf_lut_wgsl,
    [compute_bgl_entry_storage(0, @gpu.TextureViewDimension::D2D)],
    "main",
    [],
  )
  shader_module.release()
  layout.release()
  let entry : BrdfCacheEntry = { device, pipeline, bgl, }
  brdf_pipeline_cache.val = Some(entry)
  entry
}

///|
/// Generates the 256×256 `rgba16float` split-sum BRDF LUT on the GPU (upstream
/// `generateBrdfLut`). Compute pipeline is cached per device.
pub fn generate_brdf_lut(device : @gpu.Device) -> @gpu.Texture {
  let entry = brdf_entry_for(device)
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(256, 256),
      @gpu.TextureFormat::Rgba16Float,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_STORAGE_BINDING,
      label="brdf-lut",
    ),
  )
  let view = texture.create_view()
  let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "brdf-lut",
    layout: entry.bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::TextureView(view),
      },
    ],
  })
  submit_compute_once(device, entry.pipeline, bg, 32, 32, 1)
  bg.release()
  view.release()
  texture
}

///|
/// GGX-prefilters the linear equirect cubemap and destroys the source
/// allocation (upstream `prefilterHdrCubemap`).
pub fn prefilter_hdr_cubemap(
  device : @gpu.Device,
  source : @gpu.Texture,
) -> @gpu.Texture {
  let source_view = source.create_view(descriptor=@gpu.TextureViewDescriptor::{
    label: "hdr-src-cube-view",
    format: None,
    dimension: Some(@gpu.TextureViewDimension::Cube),
    aspect: @gpu.TextureAspect::All,
    base_mip_level: 0,
    mip_level_count: None,
    base_array_layer: 0,
    array_layer_count: None,
    usage: None,
    swizzle: None,
  })
  let cube = @texture.cube_texture_from_parts(
    source,
    source_view,
    @texture.get_trilinear_sampler(device),
    source.width(),
    source.height(),
    source.mip_level_count(),
    source.format(),
    source.usage(),
  )
  let out = @texture.prefilter_cube_texture(
    device,
    cube,
    options=@texture.PrefilterCubeTextureOptions::new(gamma_space=false),
  )
  source.destroy()
  source_view.release()
  out.view.release()
  out.texture
}

///|
priv struct RgbdPipelines {
  device : @gpu.Device
  no_flip : (@gpu.ComputePipeline, @gpu.BindGroupLayout)
  flip : (@gpu.ComputePipeline, @gpu.BindGroupLayout)
}

///|
let rgbd_cache : Ref[RgbdPipelines?] = { val: None, }

///|
fn rgbd_pipelines_for(device : @gpu.Device) -> RgbdPipelines {
  match rgbd_cache.val {
    Some(entry) =>
      if physical_equal(entry.device, device) {
        return entry
      } else {
        let (p0, b0) = entry.no_flip
        let (p1, b1) = entry.flip
        p0.release()
        b0.release()
        p1.release()
        b1.release()
      }
    None => ()
  }
  let bgl_entries = [
    compute_bgl_entry_tex(0, @gpu.TextureSampleType::Float),
    compute_bgl_entry_storage(1, @gpu.TextureViewDimension::D2D),
  ]
  let rgbd_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(rgbd_decode_wgsl, label="rgbd-decode"),
  )
  fn make_variant(
    flip_val : Double,
  ) -> (@gpu.ComputePipeline, @gpu.BindGroupLayout) {
    let bgl = device.create_bind_group_layout(
      @gpu.BindGroupLayoutDescriptor::new(bgl_entries, label="rgbd-decode"),
    )
    let layout = device.create_pipeline_layout(
      @gpu.PipelineLayoutDescriptor::new([Some(bgl)], label="rgbd-decode"),
    )
    let pipeline = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
      label: "rgbd-decode",
      layout: Some(layout),
      shader_module: rgbd_module,
      entry_point: Some("main"),
      constants: [{ key: "0", value: flip_val, }],
    })
    layout.release()
    (pipeline, bgl)
  }
  let entry : RgbdPipelines = {
    device,
    no_flip: make_variant(0.0),
    flip: make_variant(1.0),
  }
  rgbd_module.release()
  rgbd_cache.val = Some(entry)
  entry
}

///|
/// Decodes a single RGBD PNG (BRDF LUT) into a linear `rgba16float` 2D
/// texture without Y-flip (upstream `decodeBrdfPng`).
pub fn decode_brdf_png(
  device : @gpu.Device,
  source : @gpu.ExternalImageSource,
  width : Int32,
  height : Int32,
) -> @gpu.Texture {
  let entry = rgbd_pipelines_for(device)
  let (pipeline, bgl) = entry.no_flip
  let input_tex = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(width, height),
      @gpu.TextureFormat::Rgba8Unorm,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
      @gpu.TEXTURE_USAGE_COPY_DST |
      @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
      label="rgbd-brdf-input",
    ),
  )
  device
  .queue()
  .copy_external_image_to_texture(
    @gpu.CopyExternalImageSourceInfo::{ source, origin: None, flip_y: false, },
    @gpu.CopyExternalImageDestInfo::{
      texture: input_tex,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
      color_space: None,
      premultiplied_alpha: false,
    },
    @gpu.Extent3D::new(width, height, depth_or_array_layers=1),
  )
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(width, height),
      @gpu.TextureFormat::Rgba16Float,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_STORAGE_BINDING,
      label="brdf-lut-rgbd",
    ),
  )
  let in_view = input_tex.create_view()
  let out_view = texture.create_view()
  let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
    label: "rgbd-decode",
    layout: bgl,
    entries: [
      @gpu.BindGroupEntry::{
        binding: 0,
        resource: @gpu.BindingResource::TextureView(in_view),
      },
      @gpu.BindGroupEntry::{
        binding: 1,
        resource: @gpu.BindingResource::TextureView(out_view),
      },
    ],
  })
  submit_compute_once(
    device,
    pipeline,
    bg,
    (width + 7) / 8,
    (height + 7) / 8,
    1,
  )
  bg.release()
  in_view.release()
  out_view.release()
  input_tex.destroy()
  texture
}

///|
/// Decodes `.env` RGBD faces (`images` in `mip * 6 + face` order) into a
/// mipmapped linear `rgba16float` cubemap, Y-flipping on read (upstream
/// `uploadCubemapRGBD`). Submits one command buffer per face to serialize
/// hazards on the reused per-mip scratch textures.
pub fn upload_cubemap_rgbd(
  device : @gpu.Device,
  images : Array[@gpu.ExternalImageSource],
  width : Int32,
  mip_count : Int32,
) -> @gpu.Texture {
  let entry = rgbd_pipelines_for(device)
  let (pipeline, bgl) = entry.flip
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(width, width, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba16Float,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
      @gpu.TEXTURE_USAGE_COPY_DST |
      @gpu.TEXTURE_USAGE_COPY_SRC |
      @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
      label="env-rgbd-cube",
      mip_level_count=mip_count,
    ),
  )
  for mip in 0..<mip_count {
    let mip_size = if width >> mip > 0 { width >> mip } else { 1 }
    let input_tex = device.create_texture(
      @gpu.TextureDescriptor::new(
        @gpu.Extent3D::new(mip_size, mip_size),
        @gpu.TextureFormat::Rgba8Unorm,
        @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
        @gpu.TEXTURE_USAGE_COPY_DST |
        @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
        label="rgbd-face-input",
      ),
    )
    let output_tex = device.create_texture(
      @gpu.TextureDescriptor::new(
        @gpu.Extent3D::new(mip_size, mip_size),
        @gpu.TextureFormat::Rgba16Float,
        @gpu.TEXTURE_USAGE_STORAGE_BINDING | @gpu.TEXTURE_USAGE_COPY_SRC,
        label="rgbd-face-output",
      ),
    )
    let in_view = input_tex.create_view()
    let out_view = output_tex.create_view()
    let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
      label: "rgbd-decode",
      layout: bgl,
      entries: [
        @gpu.BindGroupEntry::{
          binding: 0,
          resource: @gpu.BindingResource::TextureView(in_view),
        },
        @gpu.BindGroupEntry::{
          binding: 1,
          resource: @gpu.BindingResource::TextureView(out_view),
        },
      ],
    })
    for face in 0..<6 {
      let idx = (mip * 6 + face).to_int()
      if idx < images.length() {
        device
        .queue()
        .copy_external_image_to_texture(
          @gpu.CopyExternalImageSourceInfo::{
            source: images[idx],
            origin: None,
            flip_y: false,
          },
          @gpu.CopyExternalImageDestInfo::{
            texture: input_tex,
            mip_level: 0,
            origin: @gpu.Origin3D::new(),
            aspect: @gpu.TextureAspect::All,
            color_space: None,
            premultiplied_alpha: false,
          },
          @gpu.Extent3D::new(mip_size, mip_size, depth_or_array_layers=1),
        )
        let encoder = device.create_command_encoder()
        let pass = encoder.begin_compute_pass()
        pass.set_pipeline(pipeline)
        pass.set_bind_group(0, Some(bg))
        let wg = (mip_size + 7) / 8
        pass.dispatch_workgroups(wg, y=wg)
        pass.end()
        encoder.copy_texture_to_texture(
          @gpu.TexelCopyTextureInfo::{
            texture: output_tex,
            mip_level: 0,
            origin: @gpu.Origin3D::new(),
            aspect: @gpu.TextureAspect::All,
          },
          @gpu.TexelCopyTextureInfo::{
            texture,
            mip_level: mip,
            origin: @gpu.Origin3D::new(z=face),
            aspect: @gpu.TextureAspect::All,
          },
          @gpu.Extent3D::new(mip_size, mip_size, depth_or_array_layers=1),
        )
        let cmd = encoder.finish()
        device.queue().submit([cmd])
        cmd.release()
        encoder.release()
      }
    }
    bg.release()
    in_view.release()
    out_view.release()
    input_tex.destroy()
    output_tex.destroy()
  }
  texture
}

///|
/// Full HDR panorama → `EnvironmentTextures` GPU pipeline (steps 2–6 of
/// upstream `loadHdrEnvironment`, pure CPU SH + GPU compute, no DOM/Promise).
pub fn build_hdr_environment_textures(
  device : @gpu.Device,
  hdr : HdrImage,
  face_size : Int32,
) -> @texture.EnvironmentTextures raise EnvironmentError {
  let irradiance = compute_sh_from_equirect(hdr.data, hdr.width, hdr.height)
  let sh36 = polynomial_to_pre_scaled_harmonics(irradiance)
  let src_cube = equirect_to_cubemap_gpu(device, hdr, face_size)
  let specular = prefilter_hdr_cubemap(device, src_cube)
  let brdf = generate_brdf_lut(device)
  @texture.assemble_environment_textures(
    device, specular, brdf, irradiance, @texture.prefilter_lod_generation_scale,
    sh36,
  )
}

///|
/// Full `.env` decoded face bitmaps + BRDF bitmap → `EnvironmentTextures`
/// (pure GPU upload/compute half of upstream `loadEnvironment`).
pub fn build_env_environment_textures(
  device : @gpu.Device,
  parsed : ParsedEnv,
  face_images : Array[@gpu.ExternalImageSource],
  brdf_image : @gpu.ExternalImageSource,
  brdf_width : Int32,
  brdf_height : Int32,
) -> @texture.EnvironmentTextures {
  let specular = upload_cubemap_rgbd(
    device,
    face_images,
    parsed.width,
    parsed.mip_count,
  )
  let brdf = decode_brdf_png(device, brdf_image, brdf_width, brdf_height)
  let sh36 = polynomial_to_pre_scaled_harmonics(parsed.irradiance_sh)
  @texture.assemble_environment_textures(
    device,
    specular,
    brdf,
    parsed.irradiance_sh,
    @texture.prefilter_lod_generation_scale,
    sh36,
  )
}

///|
/// Parses `.hdr` bytes and runs the full GPU HDR pipeline into
/// `EnvironmentTextures` (pure layer counterpart of upstream
/// `loadHdrEnvironment` between fetch and scene attachment).
/// `face_size` defaults to 256 like upstream.
pub fn load_hdr_environment_from_bytes(
  device : @gpu.Device,
  bytes : Bytes,
  face_size? : Int32,
) -> @texture.EnvironmentTextures raise EnvironmentError {
  let hdr = parse_rgbe(bytes)
  let fs = match face_size {
    Some(v) => v
    None => 256
  }
  build_hdr_environment_textures(device, hdr, fs)
}
