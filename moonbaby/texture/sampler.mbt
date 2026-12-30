// Per-device sampler pool (mirrors upstream
// src/resource/texture-sampler-pool.ts defaults: nearest / clamp-to-edge /
// anisotropy 1), keyed by the effective descriptor.

///|
priv struct SamplerPoolEntry {
  device : @gpu.Device
  key : String
  sampler : @gpu.Sampler
}

///|
let sampler_pool : Array[SamplerPoolEntry] = []

///|
fn sampler_key(descriptor : @gpu.SamplerDescriptor) -> String {
  descriptor.address_mode_u.to_string() +
  ":" +
  descriptor.address_mode_v.to_string() +
  ":" +
  descriptor.address_mode_w.to_string() +
  ":" +
  descriptor.mag_filter.to_string() +
  ":" +
  descriptor.min_filter.to_string() +
  ":" +
  descriptor.mipmap_filter.to_string() +
  ":" +
  descriptor.max_anisotropy.to_string()
}

///|
/// Returns the pooled sampler for `descriptor` on `device`, creating it on the
/// first use. The pool is per-device (identified by handle identity) and keyed
/// by the effective address/filter/anisotropy fields, like upstream.
pub fn get_or_create_sampler(
  device : @gpu.Device,
  descriptor? : @gpu.SamplerDescriptor,
) -> @gpu.Sampler {
  let desc = match descriptor {
    Some(d) => d
    None => @gpu.SamplerDescriptor::default()
  }
  let key = sampler_key(desc)
  for entry in sampler_pool {
    if physical_equal(entry.device, device) && entry.key == key {
      return entry.sampler
    }
  }
  let sampler = device.create_sampler(descriptor=desc)
  sampler_pool.push({ device, key, sampler, })
  sampler
}

///|
/// Bilinear sampler (`linear` mag/min, `nearest` mipmap, WebGPU default
/// clamp-to-edge addressing). Mirrors upstream `getBilinearSampler`.
pub fn get_bilinear_sampler(device : @gpu.Device) -> @gpu.Sampler {
  get_or_create_sampler(device, descriptor=@gpu.SamplerDescriptor::{
    label: "bilinear",
    address_mode_u: @gpu.AddressMode::ClampToEdge,
    address_mode_v: @gpu.AddressMode::ClampToEdge,
    address_mode_w: @gpu.AddressMode::ClampToEdge,
    mag_filter: @gpu.FilterMode::Linear,
    min_filter: @gpu.FilterMode::Linear,
    mipmap_filter: @gpu.MipmapFilterMode::Nearest,
    lod_min_clamp: 0.0,
    lod_max_clamp: 32.0,
    max_anisotropy: 1,
    compare: None,
  })
}

///|
/// Trilinear sampler (`linear` mag/min/mipmap, WebGPU default clamp-to-edge
/// addressing). Mirrors upstream `getTrilinearSampler`.
pub fn get_trilinear_sampler(device : @gpu.Device) -> @gpu.Sampler {
  get_or_create_sampler(device, descriptor=@gpu.SamplerDescriptor::{
    label: "trilinear",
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
}

///|
/// Clears and releases every pooled sampler owned by `device`. Called by
/// `core.dispose_engine` so disposed devices are not retained by the pool
/// (upstream `clearSamplerCache`).
pub fn clear_sampler_cache(device : @gpu.Device) -> Unit {
  let mut index = 0
  while index < sampler_pool.length() {
    if physical_equal(sampler_pool[index].device, device) {
      sampler_pool[index].sampler.release()
      let _ = sampler_pool.remove(index)
    } else {
      index += 1
    }
  }
}

///|
/// Internal helper shared by the texture factories: pools a sampler built from
/// the optional fields using upstream's defaults.
fn sampler_for_texture(
  device : @gpu.Device,
  address_mode_u~ : @gpu.AddressMode? = None,
  address_mode_v~ : @gpu.AddressMode? = None,
  min_filter~ : @gpu.FilterMode? = None,
  mag_filter~ : @gpu.FilterMode? = None,
  mipmap_filter~ : @gpu.MipmapFilterMode? = None,
  default_address~ : @gpu.AddressMode,
  default_filter~ : @gpu.FilterMode,
  max_anisotropy~ : Int32 = 1,
) -> @gpu.Sampler {
  let sampler_desc = @gpu.SamplerDescriptor::{
    label: "",
    address_mode_u: address_mode_u.unwrap_or(default_address),
    address_mode_v: address_mode_v.unwrap_or(default_address),
    address_mode_w: @gpu.AddressMode::ClampToEdge,
    mag_filter: mag_filter.unwrap_or(default_filter),
    min_filter: min_filter.unwrap_or(default_filter),
    mipmap_filter: mipmap_filter.unwrap_or(@gpu.MipmapFilterMode::Nearest),
    lod_min_clamp: 0.0,
    lod_max_clamp: 32.0,
    max_anisotropy,
    compare: None,
  }
  get_or_create_sampler(device, descriptor=sampler_desc)
}
