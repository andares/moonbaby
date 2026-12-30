// GGX prefiltering of a cube texture into a linear rgba16float mip chain.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/texture/prefilter-cube-texture.ts (`PREFILTER_WGSL` is the exact pinned
// runtime string from lib/texture/prefilter-cube-texture.js).

///|
/// Babylon.js mapping between GGX alpha and prefiltered cube LOD
/// (`lod = log2(size * alpha) * scale`).
pub let prefilter_lod_generation_scale : Double = 0.8

///|
/// Options for `prefilter_cube_texture` (upstream `PrefilterCubeTextureOptions`).
pub(all) struct PrefilterCubeTextureOptions {
  gamma_space : Bool?
}

///|
pub fn PrefilterCubeTextureOptions::new(
  gamma_space? : Bool,
) -> PrefilterCubeTextureOptions {
  { gamma_space, }
}

///|
/// Exact pinned runtime compute WGSL for GGX cube prefiltering. Entry point
/// `prefilterMain` (matches upstream `prefilterCubeTexture`).
pub let prefilter_cube_wgsl : String = "struct Params{size:f32,sourceSize:f32,sourceLods:f32,alpha:f32,gamma:f32,samples:f32}@group(0)@binding(0)var source:texture_cube<f32>;@group(0)@binding(1)var sourceSampler:sampler;@group(0)@binding(2)var prefiltered:texture_storage_2d_array<rgba16float,write>;@group(0)@binding(3)var<uniform>params:Params;const PI=3.14159265359;fn faceDirection(face:u32,uv:vec2f)->vec3f{let s=uv.x*2-1;let t=uv.y*2-1;switch face{case 0u:{return normalize(vec3f(1,-t,-s));}case 1u:{return normalize(vec3f(-1,-t,s));}case 2u:{return normalize(vec3f(s,1,t));}case 3u:{return normalize(vec3f(s,-1,-t));}case 4u:{return normalize(vec3f(s,-t,1));}default:{return normalize(vec3f(-s,-t,-1));}}}fn radiance(direction:vec3f,lod:f32)->vec3f{return pow(max(textureSampleLevel(source,sourceSampler,direction,lod).rgb,vec3f(0)),vec3f(params.gamma));}@compute@workgroup_size(8,8,1)fn prefilterMain(@builtin(global_invocation_id)id:vec3u){let size=u32(params.size);if(id.x>=size||id.y>=size||id.z>=6u){return;}let n=faceDirection(id.z,(vec2f(id.xy)+0.5)/params.size);if(params.alpha<=0){textureStore(prefiltered,vec2i(id.xy),i32(id.z),vec4f(radiance(n,0),1));return;}let up=select(vec3f(1,0,0),vec3f(0,0,1),abs(n.z)<0.999);let tangentX=normalize(cross(up,n));let tangentY=cross(n,tangentX);let a2=params.alpha*params.alpha;let texelSolidAngle=4*PI/(6*params.sourceSize*params.sourceSize);var sum=vec3f(0);var weight=0.0;for(var i=0u;i<u32(params.samples);i++){let phi=2*PI*f32(i)/params.samples;let xi=f32(reverseBits(i))*2.3283064365386963e-10;let cosTheta=sqrt((1-xi)/(1+(a2-1)*xi));let sinTheta=sqrt(1-cosTheta*cosTheta);let h=tangentX*(cos(phi)*sinTheta)+tangentY*(sin(phi)*sinTheta)+n*cosTheta;let l=2*cosTheta*h-n;let nDotL=dot(n,l);if(nDotL>0){let d=cosTheta*cosTheta*(a2-1)+1;let pdf=a2/(PI*d*d)*0.25;let lod=clamp(0.5*log2(1/(params.samples*pdf*texelSolidAngle))+1,0,params.sourceLods);sum+=radiance(l,lod)*nDotL;weight+=nDotL;}}textureStore(prefiltered,vec2i(id.xy),i32(id.z),vec4f(sum/max(weight,1e-6),1));}"

///|
fn compute_uniform_buffer(device : @gpu.Device, label : String) -> @gpu.Buffer {
  device.create_buffer(
    @gpu.BufferDescriptor::new(
      32L,
      @gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
}

///|
fn write_f32_le(out : @buffer.Buffer, value : Double) -> Unit {
  out.write_float_le(@float.Float::from_double(value))
}

///|
/// Convolves `cube` with the GGX lobe into a new linear `rgba16float` cube of
/// the same size with a full mip chain (upstream `prefilterCubeTexture`).
/// `device` is taken explicitly because `texture` is below `core` (DIV-078
/// precedent). `cube` itself is borrowed — never destroy it here; pass the
/// result to `dispose_prefiltered_cube_texture` once unused.
pub fn prefilter_cube_texture(
  device : @gpu.Device,
  cube : CubeTexture,
  options? : PrefilterCubeTextureOptions,
) -> CubeTexture {
  let gamma_space = match options {
    Some(o) => o.gamma_space.unwrap_or(true)
    None => true
  }
  let gamma = if gamma_space { 2.2 } else { 1.0 }
  let size = cube.width
  let mips = mip_level_count(size, size)
  let usage = @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
    @gpu.TEXTURE_USAGE_STORAGE_BINDING |
    @gpu.TEXTURE_USAGE_COPY_DST
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(size, size, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba16Float,
      usage,
      label="prefiltered-cube",
      mip_level_count=mips,
    ),
  )
  let shader_module = device.create_shader_module(
    @gpu.ShaderModuleDescriptor::new(
      prefilter_cube_wgsl,
      label="prefilter-cube",
    ),
  )
  let bgl = device.create_bind_group_layout(
    @gpu.BindGroupLayoutDescriptor::new(
      [
        @gpu.BindGroupLayoutEntry::{
          binding: 0,
          visibility: @gpu.SHADER_STAGE_COMPUTE,
          resource: @gpu.BindGroupLayoutEntryResource::Texture(@gpu.TextureBindingLayout::{
            sample_type: @gpu.TextureSampleType::Float,
            view_dimension: @gpu.TextureViewDimension::Cube,
            multisampled: false,
          }),
        },
        @gpu.BindGroupLayoutEntry::{
          binding: 1,
          visibility: @gpu.SHADER_STAGE_COMPUTE,
          resource: @gpu.BindGroupLayoutEntryResource::Sampler(@gpu.SamplerBindingLayout::{
            type_: @gpu.SamplerBindingType::Filtering,
          }),
        },
        @gpu.BindGroupLayoutEntry::{
          binding: 2,
          visibility: @gpu.SHADER_STAGE_COMPUTE,
          resource: @gpu.BindGroupLayoutEntryResource::StorageTexture(@gpu.StorageTextureBindingLayout::{
            access: @gpu.StorageTextureAccess::WriteOnly,
            format: @gpu.TextureFormat::Rgba16Float,
            view_dimension: @gpu.TextureViewDimension::D2DArray,
          }),
        },
        @gpu.BindGroupLayoutEntry::{
          binding: 3,
          visibility: @gpu.SHADER_STAGE_COMPUTE,
          resource: @gpu.BindGroupLayoutEntryResource::Buffer(
            @gpu.BufferBindingLayout::default(),
          ),
        },
      ],
      label="prefilter-cube",
    ),
  )
  let pipeline_layout = device.create_pipeline_layout(
    @gpu.PipelineLayoutDescriptor::new([Some(bgl)], label="prefilter-cube"),
  )
  let pipeline = device.create_compute_pipeline(@gpu.ComputePipelineDescriptor::{
    label: "prefilter-cube",
    layout: Some(pipeline_layout),
    shader_module,
    entry_point: Some("prefilterMain"),
    constants: [],
  })
  let sampler = get_trilinear_sampler(device)
  let samples = if cube.mip_level_count > 1 { 512.0 } else { 1024.0 }
  let encoder = device.create_command_encoder(descriptor=@gpu.CommandEncoderDescriptor::{
    label: "prefilter-cube",
  })
  let can_copy = gamma == 1.0 &&
    cube.format == @gpu.TextureFormat::Rgba16Float &&
    (cube.usage & @gpu.TEXTURE_USAGE_COPY_SRC) != 0
  if can_copy {
    encoder.copy_texture_to_texture(
      @gpu.TexelCopyTextureInfo::{
        texture: cube.texture,
        mip_level: 0,
        origin: @gpu.Origin3D::new(),
        aspect: @gpu.TextureAspect::All,
      },
      @gpu.TexelCopyTextureInfo::{
        texture,
        mip_level: 0,
        origin: @gpu.Origin3D::new(),
        aspect: @gpu.TextureAspect::All,
      },
      @gpu.Extent3D::new(size, size, depth_or_array_layers=6),
    )
  }
  let buffers : Array[@gpu.Buffer] = []
  let views : Array[@gpu.TextureView] = []
  let bind_groups : Array[@gpu.BindGroup] = []
  let first_mip = if can_copy { 1 } else { 0 }
  for mip in first_mip..<mips {
    let mip_size = size >> mip
    let alpha = if mip == 0 {
      0.0
    } else {
      let v = @cmath.pow(2.0, mip.to_double() / prefilter_lod_generation_scale) /
        size.to_double()
      if v < 1.0 {
        v
      } else {
        1.0
      }
    }
    let params = compute_uniform_buffer(device, "prefilter-cube-params")
    let buf = @buffer.Buffer::Buffer(capacity=32)
    write_f32_le(buf, mip_size.to_double())
    write_f32_le(buf, size.to_double())
    write_f32_le(buf, (cube.mip_level_count - 1).to_double())
    write_f32_le(buf, alpha)
    write_f32_le(buf, gamma)
    write_f32_le(buf, samples)
    write_f32_le(buf, 0.0)
    write_f32_le(buf, 0.0)
    device.queue().write_buffer(params, 0L, buf.to_bytes())
    buffers.push(params)
    let dst_view = texture.create_view(descriptor=@gpu.TextureViewDescriptor::{
      label: "prefilter-cube-mip",
      format: None,
      dimension: Some(@gpu.TextureViewDimension::D2DArray),
      aspect: @gpu.TextureAspect::All,
      base_mip_level: mip,
      mip_level_count: Some(1),
      base_array_layer: 0,
      array_layer_count: Some(6),
      usage: None,
      swizzle: None,
    })
    views.push(dst_view)
    let bg = device.create_bind_group(@gpu.BindGroupDescriptor::{
      label: "prefilter-cube",
      layout: bgl,
      entries: [
        @gpu.BindGroupEntry::{
          binding: 0,
          resource: @gpu.BindingResource::TextureView(cube.view),
        },
        @gpu.BindGroupEntry::{
          binding: 1,
          resource: @gpu.BindingResource::Sampler(sampler),
        },
        @gpu.BindGroupEntry::{
          binding: 2,
          resource: @gpu.BindingResource::TextureView(dst_view),
        },
        @gpu.BindGroupEntry::{
          binding: 3,
          resource: @gpu.BindingResource::Buffer(
            @gpu.BufferBinding::new(params),
          ),
        },
      ],
    })
    bind_groups.push(bg)
    let pass = encoder.begin_compute_pass(descriptor=@gpu.ComputePassDescriptor::{
      label: "prefilter-cube",
      timestamp_writes: None,
    })
    pass.set_pipeline(pipeline)
    pass.set_bind_group(0, Some(bg))
    pass.dispatch_workgroups((mip_size + 7) / 8, y=(mip_size + 7) / 8, z=6)
    pass.end()
  }
  let command_buffer = encoder.finish()
  device.queue().submit([command_buffer])
  command_buffer.release()
  for buffer in buffers {
    buffer.destroy()
  }
  for bg in bind_groups {
    bg.release()
  }
  for view in views {
    view.release()
  }
  pipeline.release()
  pipeline_layout.release()
  bgl.release()
  shader_module.release()
  encoder.release()
  let view = texture.create_view(descriptor=@gpu.TextureViewDescriptor::{
    label: "prefiltered-cube-view",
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
  cube_texture_from_parts(
    texture,
    view,
    sampler,
    size,
    size,
    mips,
    @gpu.TextureFormat::Rgba16Float,
    usage,
  )
}

///|
/// Destroys the GPU allocation of a cube returned by
/// `prefilter_cube_texture`, once nothing renders with it (upstream
/// `disposePrefilteredCubeTexture`). Never pass a cache-owned `load_cube_texture`
/// result here.
pub fn dispose_prefiltered_cube_texture(cube : CubeTexture) -> Unit {
  cube.view.release()
  cube.texture.destroy()
}
