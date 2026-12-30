// Cube textures and GPU-resident environment texture bundles.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/texture/cube-texture.ts, src/loader-env/load-env.ts (`EnvironmentTextures`),
// src/loader-env/env-helpers.ts (`assembleEnvironmentTextures`),
// src/resource/gpu-texture-acquire.ts, src/resource/gpu-texture-release.ts.

///|
/// A GPU cube texture (`CubeTexture`). Unlike upstream's branded empty
/// interface, moonbaby stores the contract handles plus the metadata that
/// GGX prefiltering needs (size, mip count, format, usage) so pure code does
/// not have to query a native handle. `prefilter_cube_texture` results are
/// standalone allocations released with `dispose_prefiltered_cube_texture`;
/// results of `load_cube_texture` are shared through the URL cache.
pub(all) struct CubeTexture {
  texture : @gpu.Texture
  view : @gpu.TextureView
  sampler : @gpu.Sampler
  width : Int32
  height : Int32
  mip_level_count : Int32
  format : @gpu.TextureFormat
  usage : Int32
}

///|
/// Builds a `CubeTexture` wrapper around already-created GPU cube handles.
pub fn cube_texture_from_parts(
  texture : @gpu.Texture,
  view : @gpu.TextureView,
  sampler : @gpu.Sampler,
  width : Int32,
  height : Int32,
  mip_level_count : Int32,
  format : @gpu.TextureFormat,
  usage : Int32,
) -> CubeTexture {
  { texture, view, sampler, width, height, mip_level_count, format, usage, }
}

///|
/// GPU-resident environment textures shared by the IBL shaders and skyboxes
/// (upstream `EnvironmentTextures`). `irradiance_sh` holds the 27-float
/// spherical polynomial and `spherical_harmonics` holds the 36-float stride-4
/// pre-scaled coefficients consumed by the SceneUniforms struct.
pub(all) struct EnvironmentTextures {
  specular_cube : @gpu.Texture
  specular_cube_view : @gpu.TextureView
  brdf_lut : @gpu.Texture
  brdf_lut_view : @gpu.TextureView
  cube_sampler : @gpu.Sampler
  brdf_sampler : @gpu.Sampler
  irradiance_sh : FixedArray[Double]
  spherical_harmonics : FixedArray[Double]
  lod_generation_scale : Double
  lod_generation_offset : Double?
}

///|
/// Assembles an `EnvironmentTextures` from GPU handles and CPU SH arrays.
/// Creates the `cube` view for the specular texture and default views for
/// the BRDF LUT, and reuses the device sampler pool for trilinear/bilinear
/// samplers (mirrors upstream `assembleEnvironmentTextures`).
pub fn assemble_environment_textures(
  device : @gpu.Device,
  specular_cube : @gpu.Texture,
  brdf_lut : @gpu.Texture,
  irradiance_sh : FixedArray[Double],
  lod_generation_scale : Double,
  spherical_harmonics : FixedArray[Double],
  lod_generation_offset? : Double,
) -> EnvironmentTextures {
  {
    specular_cube,
    specular_cube_view: specular_cube.create_view(descriptor=@gpu.TextureViewDescriptor::{
      label: "environment-specular-cube",
      format: None,
      dimension: Some(@gpu.TextureViewDimension::Cube),
      aspect: @gpu.TextureAspect::All,
      base_mip_level: 0,
      mip_level_count: None,
      base_array_layer: 0,
      array_layer_count: None,
      usage: None,
      swizzle: None,
    }),
    brdf_lut,
    brdf_lut_view: brdf_lut.create_view(),
    cube_sampler: get_trilinear_sampler(device),
    brdf_sampler: get_bilinear_sampler(device),
    irradiance_sh: irradiance_sh.copy(),
    spherical_harmonics: spherical_harmonics.copy(),
    lod_generation_scale,
    lod_generation_offset,
  }
}

///|
priv struct GpuTextureRefEntry {
  texture : @gpu.Texture
  count : Ref[Int32]
}

///|
let gpu_texture_refcounts : Array[GpuTextureRefEntry] = []

///|
/// Increments the reference count of a raw GPU texture allocation (upstream
/// `acquireGPUTexture`).
pub fn acquire_gpu_texture(texture : @gpu.Texture) -> Unit {
  for entry in gpu_texture_refcounts {
    if physical_equal(entry.texture, texture) {
      entry.count.val = entry.count.val + 1
      return
    }
  }
  gpu_texture_refcounts.push({ texture, count: { val: 1, }, })
}

///|
/// Decrements the reference count of a raw GPU texture allocation and
/// destroys it when the last reference goes away (upstream `releaseGPUTexture`).
pub fn release_gpu_texture(texture : @gpu.Texture) -> Bool {
  let mut index = -1
  for i in 0..<gpu_texture_refcounts.length() {
    if physical_equal(gpu_texture_refcounts[i].texture, texture) {
      index = i
    }
  }
  if index < 0 {
    texture.destroy()
    return true
  }
  let entry = gpu_texture_refcounts[index]
  let next = entry.count.val - 1
  if next <= 0 {
    texture.destroy()
    let _ = gpu_texture_refcounts.remove(index)
    true
  } else {
    entry.count.val = next
    false
  }
}

///|
/// Builds a mipmapped `rgba8unorm` cube texture from six already-decoded
/// external image sources ordered `_px, _nx, _py, _ny, _pz, _nz` (GPU layer
/// order). Callers supply `@gpu.ExternalImageSource` handles obtained at the
/// browser boundary; mipmaps are generated per face with blit passes, and
/// the returned cube view uses dimension `cube` with a trilinear sampler.
/// Mirrors upstream `loadCubeTexture` (no Y flip on upload).
pub fn create_cube_texture_from_external_sources(
  device : @gpu.Device,
  sources : Array[@gpu.ExternalImageSource],
  width : Int32,
  height : Int32,
) -> CubeTexture raise TextureError {
  if sources.length() != 6 {
    raise TextureError::DataTooShort(
      "loadCubeTexture: expected 6 cube faces, got " +
      sources.length().to_string(),
    )
  }
  if width < 1 || height < 1 {
    raise TextureError::InvalidSize(
      "loadCubeTexture: face dimensions must be >= 1 (got " +
      width.to_string() +
      "x" +
      height.to_string() +
      ")",
    )
  }
  if width != height {
    raise TextureError::InvalidSize(
      "loadCubeTexture: cube faces must be square (got " +
      width.to_string() +
      "x" +
      height.to_string() +
      ")",
    )
  }
  let usage = @gpu.TEXTURE_USAGE_TEXTURE_BINDING |
    @gpu.TEXTURE_USAGE_COPY_DST |
    @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT
  let levels = mip_level_count(width, height)
  let texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(width, height, depth_or_array_layers=6),
      @gpu.TextureFormat::Rgba8Unorm,
      usage,
      label="cube-texture",
      mip_level_count=levels,
    ),
  )
  let queue = device.queue()
  for face in 0..<6 {
    queue.copy_external_image_to_texture(
      @gpu.CopyExternalImageSourceInfo::{
        source: sources[face],
        origin: None,
        flip_y: false,
      },
      @gpu.CopyExternalImageDestInfo::{
        texture,
        mip_level: 0,
        origin: @gpu.Origin3D::new(z=face),
        aspect: @gpu.TextureAspect::All,
        color_space: None,
        premultiplied_alpha: false,
      },
      @gpu.Extent3D::new(width, height, depth_or_array_layers=1),
    )
    generate_mipmaps(device, texture, @gpu.TextureFormat::Rgba8Unorm, face~)
  }
  let view = texture.create_view(descriptor=@gpu.TextureViewDescriptor::{
    label: "cube-texture-view",
    format: Some(@gpu.TextureFormat::Rgba8Unorm),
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
    get_trilinear_sampler(device),
    width,
    height,
    levels,
    @gpu.TextureFormat::Rgba8Unorm,
    usage,
  )
}
