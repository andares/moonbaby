// Live skeleton runtime and bone-texture upload (S8).

///|
/// GPU and CPU state for one live skeleton. Shared ownership is tracked by
/// `ref_count`; the last owner retires GPU resources through the scene fence.
pub(all) struct SkeletonData {
  bone_texture : @gpu.Texture
  bone_count : Int32
  joints_buffer : @gpu.Buffer
  weights_buffer : @gpu.Buffer
  joints1_buffer : @gpu.Buffer?
  weights1_buffer : @gpu.Buffer?
  joints : FixedArray[Int32]
  weights : FixedArray[Double]
  joints1 : FixedArray[Int32]?
  weights1 : FixedArray[Double]?
  bone_matrices : FixedArray[Double]
  priv bone_upload_data : FixedArray[Byte]
  priv bone_upload_bytes : Bytes
  priv engine : EngineContext
  priv mut ref_count : Int32
  priv mut disposed : Bool
  priv mut uploaded_version : Int32
  priv mut version : Int32
}

///|
fn runtime_storage_buffer(
  device : @gpu.Device,
  bytes : Int64,
  label : String,
) -> @gpu.Buffer {
  device.create_buffer(
    @gpu.BufferDescriptor::new(
      bytes,
      @gpu.BUFFER_USAGE_STORAGE | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
}

///|
fn runtime_vertex_buffer(
  device : @gpu.Device,
  bytes : Int64,
  label : String,
) -> @gpu.Buffer {
  device.create_buffer(
    @gpu.BufferDescriptor::new(
      bytes,
      @gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
}

///|
fn f32_skeleton_values(values : FixedArray[Double]) -> FixedArray[Double] {
  let out = FixedArray::make(values.length(), 0.0)
  for i, value in values {
    out[i] = animation_f32(value)
  }
  out
}

///|
/// Creates a live skeleton with `rgba32float` bone texture (4 texels per
/// bone) and vertex buffers for joints/weights. Not a root upstream export;
/// called by the glTF skin assembler.
pub fn create_skeleton_data(
  engine : EngineContext,
  joints : FixedArray[Int32],
  weights : FixedArray[Double],
  bone_count : Int32,
  bone_data : FixedArray[Double],
  joints1 : FixedArray[Int32]?,
  weights1 : FixedArray[Double]?,
) -> SkeletonData {
  let device = engine.device
  let queue = device.queue()
  let normalized_weights = f32_skeleton_values(weights)
  let normalized_bone_data = f32_skeleton_values(bone_data)
  let width = bone_count * 4
  let bone_texture = device.create_texture(
    @gpu.TextureDescriptor::new(
      @gpu.Extent3D::new(width, 1),
      @gpu.TextureFormat::Rgba32Float,
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST,
      label="skeleton-bone-texture",
    ),
  )
  let (bone_upload_data, bone_upload_bytes) = upload_scratch_bytes(
    bone_count * 16 * 4,
  )
  upload_fill_f32(bone_upload_data, normalized_bone_data)
  queue.write_texture(
    @gpu.TexelCopyTextureInfo::{
      texture: bone_texture,
      mip_level: 0,
      origin: @gpu.Origin3D::new(),
      aspect: @gpu.TextureAspect::All,
    },
    bone_upload_bytes,
    @gpu.TexelCopyBufferLayout::{
      offset: 0L,
      bytes_per_row: Some(width * 16),
      rows_per_image: Some(1),
    },
    @gpu.Extent3D::new(width, 1),
  )
  let joints_u32 = FixedArray::make(joints.length(), 0)
  for i, value in joints {
    joints_u32[i] = value
  }
  let j1 : FixedArray[Int32]? = joints1
  let w1 : FixedArray[Double]? = match weights1 {
    Some(values) => Some(f32_skeleton_values(values))
    None => None
  }
  let has8 = match (j1, w1) {
    (Some(a), Some(b)) => a.length() == b.length()
    _ => false
  }
  let joints1_buf = if has8 {
    Some(
      runtime_vertex_buffer(
        device,
        (j1.unwrap().length() * 4).to_int64(),
        "skeleton-joints1",
      ),
    )
  } else {
    None
  }
  let weights1_buf = if has8 {
    Some(
      runtime_vertex_buffer(
        device,
        (w1.unwrap().length() * 4).to_int64(),
        "skeleton-weights1",
      ),
    )
  } else {
    None
  }
  let joints_buffer = runtime_vertex_buffer(
    device,
    (joints.length() * 4).to_int64(),
    "skeleton-joints",
  )
  let weights_buffer = runtime_vertex_buffer(
    device,
    (weights.length() * 4).to_int64(),
    "skeleton-weights",
  )
  queue.write_buffer(joints_buffer, 0L, u32_bytes(joints_u32))
  queue.write_buffer(weights_buffer, 0L, f32_bytes(normalized_weights))
  match (joints1_buf, weights1_buf) {
    (Some(jb), Some(wb)) => {
      queue.write_buffer(jb, 0L, u32_bytes(j1.unwrap()))
      queue.write_buffer(wb, 0L, f32_bytes(w1.unwrap()))
    }
    _ => ()
  }
  SkeletonData::{
    bone_texture,
    bone_count,
    joints_buffer,
    weights_buffer,
    joints1_buffer: joints1_buf,
    weights1_buffer: weights1_buf,
    joints,
    weights: normalized_weights,
    joints1: if has8 {
      Some(j1.unwrap())
    } else {
      None
    },
    weights1: if has8 {
      Some(w1.unwrap())
    } else {
      None
    },
    bone_matrices: normalized_bone_data,
    bone_upload_data,
    bone_upload_bytes,
    engine,
    ref_count: 1,
    disposed: false,
    uploaded_version: 0,
    version: 1,
  }
}

///|
fn skeleton_bone_view_if_enabled(
  skeleton : SkeletonData,
  mesh_features : Int32,
  enabled : Bool,
) -> @gpu.TextureView? {
  if (mesh_features & @material.MSH_HAS_SKELETON) != 0 && enabled {
    Some(skeleton.bone_texture.create_view())
  } else {
    None
  }
}

///|
pub fn SkeletonData::bone_texture(self : SkeletonData) -> @gpu.Texture {
  self.bone_texture
}

///|
pub fn SkeletonData::bone_count(self : SkeletonData) -> Int32 {
  self.bone_count
}

///|
pub fn SkeletonData::is_disposed(self : SkeletonData) -> Bool {
  self.disposed
}

///|
pub fn SkeletonData::joints_buffer(self : SkeletonData) -> @gpu.Buffer {
  self.joints_buffer
}

///|
pub fn SkeletonData::weights_buffer(self : SkeletonData) -> @gpu.Buffer {
  self.weights_buffer
}

///|
pub fn SkeletonData::joints1_buffer(self : SkeletonData) -> @gpu.Buffer? {
  self.joints1_buffer
}

///|
pub fn SkeletonData::weights1_buffer(self : SkeletonData) -> @gpu.Buffer? {
  self.weights1_buffer
}

///|
pub fn SkeletonData::bone_matrices(self : SkeletonData) -> FixedArray[Double] {
  self.bone_matrices
}

///|
pub fn SkeletonData::has_eight_influences(self : SkeletonData) -> Bool {
  self.joints1 is Some(_) && self.weights1 is Some(_)
}

///|
pub fn SkeletonData::deformation_version(self : SkeletonData) -> Int32 {
  self.version
}

///|
/// Marks bone matrices changed for the next upload (used by controller helpers).
pub fn SkeletonData::mark_dirty(self : SkeletonData) -> Unit {
  self.version = self.version + 1
}

///|
/// Uploads `bone_matrices` to the rgba32float bone texture when it changed and
/// the resource is still alive. Returns false when disposed (CPU state stays
/// authoritative for live controllers).
pub fn SkeletonData::upload_bone_texture(self : SkeletonData) -> Bool {
  if self.disposed {
    return false
  }
  if self.uploaded_version != self.version {
    let width = self.bone_count * 4
    if width > 0 && self.bone_matrices.length() >= self.bone_count * 16 {
      upload_fill_f32(self.bone_upload_data, self.bone_matrices)
      self.engine.device
      .queue()
      .write_texture(
        @gpu.TexelCopyTextureInfo::{
          texture: self.bone_texture,
          mip_level: 0,
          origin: @gpu.Origin3D::new(),
          aspect: @gpu.TextureAspect::All,
        },
        self.bone_upload_bytes,
        @gpu.TexelCopyBufferLayout::{
          offset: 0L,
          bytes_per_row: Some(width * 16),
          rows_per_image: Some(1),
        },
        @gpu.Extent3D::new(width, 1),
      )
    }
    self.uploaded_version = self.version
  }
  true
}

///|
fn SkeletonData::retain(self : SkeletonData) -> Unit {
  if !self.disposed {
    self.ref_count = self.ref_count + 1
  }
}

///|
fn SkeletonData::release(self : SkeletonData) -> Unit {
  if self.disposed {
    return
  }
  self.ref_count = self.ref_count - 1
  if self.ref_count > 0 {
    return
  }
  self.disposed = true
  let engine = self.engine
  let texture = self.bone_texture
  let jb = self.joints_buffer
  let wb = self.weights_buffer
  let j1 = self.joints1_buffer
  let w1 = self.weights1_buffer
  retire_gpu_resource(engine, fn() {
    texture.destroy()
    jb.destroy()
    wb.destroy()
    match j1 {
      Some(b) => b.destroy()
      None => ()
    }
    match w1 {
      Some(b) => b.destroy()
      None => ()
    }
  })
}

///|
pub fn release_skeleton_data(skeleton : SkeletonData) -> Unit {
  skeleton.release()
}

///|
pub fn retain_skeleton_data(skeleton : SkeletonData) -> Unit {
  skeleton.retain()
}

///|
fn ensure_skeleton_thin_supported(mesh : Mesh) -> Unit raise MoonbabyError {
  if mesh.skeleton is Some(_) {
    raise MoonbabyError::gpu(
      @gpu.GpuError::new(
        @gpu.GpuErrorKind::Unsupported,
        "Live skeleton animation with thin instances is not supported; use baked VAT or a regular mesh.",
      ),
    )
  }
}

///|
pub fn adopt_mesh_skeleton(
  mesh : Mesh,
  skeleton : SkeletonData,
) -> Unit raise MoonbabyError {
  if mesh.thin_instances is Some(_) {
    raise MoonbabyError::gpu(
      @gpu.GpuError::new(
        @gpu.GpuErrorKind::Unsupported,
        "Live skeleton animation with thin instances is not supported; use baked VAT or a regular mesh.",
      ),
    )
  }
  match mesh.skeleton {
    Some(old) =>
      if physical_equal(old, skeleton) {
        return
      } else {
        old.release()
      }
    None => ()
  }
  mesh.skeleton = Some(skeleton)
  mesh.deformation_version = mesh.deformation_version + 1
}
