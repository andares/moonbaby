// Morph target runtime, storage upload and shared ownership (S8).

///|
pub(all) struct MorphTargetGeometry {
  positions : FixedArray[Double]
  normals : FixedArray[Double]?
}

///|
pub(all) struct MorphTargetData {
  deltas_buffer : @gpu.Buffer
  count : Int32
  weights_buffer : @gpu.Buffer
  targets : Array[MorphTargetGeometry]
  weights : FixedArray[Double]
  names : Array[String]?
  priv weight_upload_data : FixedArray[Byte]
  priv weight_upload_bytes : Bytes
  priv single_weight_upload_data : FixedArray[Byte]
  priv single_weight_upload_bytes : Bytes
  priv vertex_count : Int32
  priv engine : EngineContext
  priv mut ref_count : Int32
  priv mut disposed : Bool
  priv mut version : Int32
}

///|
/// Byte size of the weights-buffer header (count, vertexCount, 2 padding u32).
pub const MORPH_WEIGHTS_HEADER_BYTES : Int32 = 16

///|
fn f32_morph_values(values : FixedArray[Double]) -> FixedArray[Double] {
  let out = FixedArray::make(values.length(), 0.0)
  for i, value in values {
    out[i] = animation_f32(value)
  }
  out
}

///|
/// Create morph-target storage buffers and CPU mirrors. All inputs are rounded
/// to Float32, matching the upstream typed-array upload.
pub fn create_morph_targets(
  engine : EngineContext,
  targets : Array[MorphTargetGeometry],
  vertex_count : Int32,
  morph_weights : FixedArray[Double]?,
  names? : Array[String],
) -> MorphTargetData {
  let device = engine.device
  let queue = device.queue()
  let target_count = targets.length()
  // GPU deltas and every CPU consumer (bounds/deformed picking/helpers) must
  // read the same Float32 values. Keep independent normalized mirrors instead
  // of retaining higher-precision caller arrays only on the CPU side.
  let normalized_targets : Array[MorphTargetGeometry] = []
  for target in targets {
    normalized_targets.push({
      positions: f32_morph_values(target.positions),
      normals: match target.normals {
        Some(normals) => Some(f32_morph_values(normals))
        None => None
      },
    })
  }
  let delta = FixedArray::make(target_count * vertex_count * 6, 0.0)
  for t, target in normalized_targets {
    let base = t * vertex_count * 6
    for v = 0; v < vertex_count; v = v + 1 {
      let src = v * 3
      let dst = base + v * 6
      if src + 2 < target.positions.length() {
        delta[dst] = animation_f32(target.positions[src])
        delta[dst + 1] = animation_f32(target.positions[src + 1])
        delta[dst + 2] = animation_f32(target.positions[src + 2])
      }
      match target.normals {
        Some(normals) =>
          if src + 2 < normals.length() {
            delta[dst + 3] = animation_f32(normals[src])
            delta[dst + 4] = animation_f32(normals[src + 1])
            delta[dst + 5] = animation_f32(normals[src + 2])
          }
        None => ()
      }
    }
  }
  let delta_bytes = f32_bytes(delta)
  let deltas_buffer = runtime_storage_buffer(
    device,
    delta_bytes.length().to_int64(),
    "morph-deltas",
  )
  queue.write_buffer(deltas_buffer, 0L, delta_bytes)

  let weights = FixedArray::make(target_count, 0.0)
  match morph_weights {
    Some(list) =>
      for i = 0; i < target_count && i < list.length(); i = i + 1 {
        weights[i] = animation_f32(list[i])
      }
    None => ()
  }
  let header = @buffer.Buffer::Buffer(
    capacity=MORPH_WEIGHTS_HEADER_BYTES + target_count * 4,
  )
  header.write_uint_le(target_count.reinterpret_as_uint())
  header.write_uint_le(vertex_count.reinterpret_as_uint())
  header.write_uint_le(0U)
  header.write_uint_le(0U)
  for weight in weights {
    header.write_float_le(@float.Float::from_double(weight))
  }
  let (weight_upload_data, weight_upload_bytes) = upload_scratch_bytes(
    target_count * 4,
  )
  upload_fill_f32(weight_upload_data, weights)
  let (single_weight_upload_data, single_weight_upload_bytes) = upload_scratch_bytes(
    4,
  )
  let weights_bytes = header.to_bytes()
  let weights_buffer = runtime_storage_buffer(
    device,
    weights_bytes.length().to_int64(),
    "morph-weights",
  )
  queue.write_buffer(weights_buffer, 0L, weights_bytes)

  let normalized_names = match names {
    Some(list) => Some(list.copy())
    None => None
  }
  MorphTargetData::{
    deltas_buffer,
    count: target_count,
    weights_buffer,
    targets: normalized_targets,
    weights,
    names: normalized_names,
    weight_upload_data,
    weight_upload_bytes,
    single_weight_upload_data,
    single_weight_upload_bytes,
    vertex_count,
    engine,
    ref_count: 1,
    disposed: false,
    version: 1,
  }
}

///|
fn morph_weights_equal(a : FixedArray[Double], b : FixedArray[Double]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
pub fn MorphTargetData::deformation_version(self : MorphTargetData) -> Int32 {
  self.version
}

///|
pub fn MorphTargetData::is_disposed(self : MorphTargetData) -> Bool {
  self.disposed
}

///|
pub fn MorphTargetData::target_count(self : MorphTargetData) -> Int32 {
  self.count
}

///|
pub fn MorphTargetData::vertex_count(self : MorphTargetData) -> Int32 {
  self.vertex_count
}

///|
fn MorphTargetData::ensure_alive(
  self : MorphTargetData,
) -> Unit raise MoonbabyError {
  if self.disposed {
    raise animation_error("Cannot update disposed morph targets")
  }
}

///|
pub fn set_morph_target_weights(
  engine : EngineContext,
  morph_targets : MorphTargetData,
  weights : FixedArray[Double],
) -> Unit raise MoonbabyError {
  morph_targets.ensure_alive()
  let count = morph_targets.count.min(weights.length())
  let previous = morph_targets.weights.copy()
  morph_targets.weights.fill(0.0)
  for i = 0; i < count; i = i + 1 {
    morph_targets.weights[i] = animation_f32(weights[i])
  }
  if !morph_weights_equal(morph_targets.weights, previous) {
    morph_targets.version = morph_targets.version + 1
  }
  upload_fill_f32(morph_targets.weight_upload_data, morph_targets.weights)
  engine.device
  .queue()
  .write_buffer(
    morph_targets.weights_buffer,
    MORPH_WEIGHTS_HEADER_BYTES.to_int64(),
    morph_targets.weight_upload_bytes,
  )
}

///|
pub fn set_morph_target_weight(
  engine : EngineContext,
  morph_targets : MorphTargetData,
  index : Int32,
  value : Double,
) -> Unit raise MoonbabyError {
  morph_targets.ensure_alive()
  if index < 0 || index >= morph_targets.count {
    return
  }
  let rounded = animation_f32(value)
  if morph_targets.weights[index] != rounded {
    morph_targets.weights[index] = rounded
    morph_targets.version = morph_targets.version + 1
  }
  upload_write_f32(morph_targets.single_weight_upload_data, 0, rounded)
  engine.device
  .queue()
  .write_buffer(
    morph_targets.weights_buffer,
    (MORPH_WEIGHTS_HEADER_BYTES + index * 4).to_int64(),
    morph_targets.single_weight_upload_bytes,
  )
}

///|
pub fn retain_morph_targets(morph_targets : MorphTargetData) -> Unit {
  if !morph_targets.disposed {
    morph_targets.ref_count = morph_targets.ref_count + 1
  }
}

///|
pub fn release_morph_targets(morph_targets : MorphTargetData) -> Unit {
  if morph_targets.disposed {
    return
  }
  morph_targets.ref_count = morph_targets.ref_count - 1
  if morph_targets.ref_count > 0 {
    return
  }
  morph_targets.disposed = true
  let engine = morph_targets.engine
  let deltas = morph_targets.deltas_buffer
  let weights = morph_targets.weights_buffer
  retire_gpu_resource(engine, fn() {
    deltas.destroy()
    weights.destroy()
  })
}

///|
pub fn adopt_mesh_morph_targets(
  mesh : Mesh,
  morph_targets : MorphTargetData,
) -> Unit {
  match mesh.morph_targets {
    Some(current) if physical_equal(current, morph_targets) => return
    Some(old) => release_morph_targets(old)
    None => ()
  }
  mesh.morph_targets = Some(morph_targets)
  mesh.deformation_version = mesh.deformation_version + 1
}

///|
pub fn share_mesh_morph_targets(
  mesh : Mesh,
  morph_targets : MorphTargetData?,
) -> Unit {
  let same = match (mesh.morph_targets, morph_targets) {
    (Some(a), Some(b)) => physical_equal(a, b)
    (None, None) => true
    _ => false
  }
  if same {
    return
  }
  match mesh.morph_targets {
    Some(old) => release_morph_targets(old)
    None => ()
  }
  match morph_targets {
    Some(m) => {
      retain_morph_targets(m)
      mesh.morph_targets = Some(m)
    }
    None => mesh.morph_targets = None
  }
  mesh.deformation_version = mesh.deformation_version + 1
}

///|
pub fn Mesh::morph_targets(self : Mesh) -> MorphTargetData? {
  self.morph_targets
}

///|
pub fn Mesh::skeleton(self : Mesh) -> SkeletonData? {
  self.skeleton
}

///|
pub fn Mesh::deformation_version(self : Mesh) -> Int32 {
  self.deformation_version
}

///|
pub fn Mesh::mark_deformation_changed(self : Mesh) -> Unit {
  self.deformation_version = self.deformation_version + 1
}

///|
/// Internal controller path: update CPU mirror and upload weights when alive.
fn morph_apply_animation_weights(
  morph : MorphTargetData,
  values : FixedArray[Double],
  count : Int32,
) -> Bool {
  let mut changed = false
  for i = 0; i < morph.count; i = i + 1 {
    let next = if i < count && i < values.length() {
      animation_f32(values[i])
    } else {
      0.0
    }
    if morph.weights[i] != next {
      changed = true
    }
    morph.weights[i] = next
  }
  if changed {
    morph.version = morph.version + 1
    if !morph.disposed {
      upload_fill_f32(morph.weight_upload_data, morph.weights)
      morph.engine.device
      .queue()
      .write_buffer(
        morph.weights_buffer,
        MORPH_WEIGHTS_HEADER_BYTES.to_int64(),
        morph.weight_upload_bytes,
      )
    }
  }
  changed
}
