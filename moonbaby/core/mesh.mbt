// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/mesh/mesh.ts,
// src/mesh/mesh-factories.ts.

///|
/// GPU buffers owned by a mesh.
pub struct MeshGpu {
  positions : @gpu.Buffer
  normals : @gpu.Buffer
  uvs : @gpu.Buffer
  has_uvs : Bool
  indices : @gpu.Buffer
  vertex_count : Int32
  index_count : Int32
}

///|
/// A mesh: transform hierarchy, material and GPU geometry. Plain data — a mesh
/// never references the scene it is added to.
pub struct Mesh {
  state : NodeState
  id : Int32
  mut material : @material.Material?
  mut bound_min : @math.Vec3Tuple?
  mut bound_max : @math.Vec3Tuple?
  gpu : MeshGpu
  mut disposed : Bool
}

///|
/// Packs `values` as little-endian f32 bytes.
fn f32_bytes(values : FixedArray[Double]) -> Bytes {
  let buffer = @buffer.Buffer::Buffer(capacity=values.length() * 4)
  for value in values {
    buffer.write_float_le(@float.Float::from_double(value))
  }
  buffer.to_bytes()
}

///|
/// Packs `values` as little-endian u32 bytes.
fn u32_bytes(values : FixedArray[Int32]) -> Bytes {
  let buffer = @buffer.Buffer::Buffer(capacity=values.length() * 4)
  for value in values {
    buffer.write_uint_le(value.reinterpret_as_uint())
  }
  buffer.to_bytes()
}

///|
fn create_vertex_buffer(
  device : @gpu.Device,
  queue : @gpu.Queue,
  values : FixedArray[Double],
  label : String,
) -> @gpu.Buffer {
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      (values.length() * 4).to_int64(),
      @gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
  queue.write_buffer(buffer, 0L, f32_bytes(values))
  buffer
}

///|
fn create_index_buffer(
  device : @gpu.Device,
  queue : @gpu.Queue,
  values : FixedArray[Int32],
  label : String,
) -> @gpu.Buffer {
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      (values.length() * 4).to_int64(),
      @gpu.BUFFER_USAGE_INDEX | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
  queue.write_buffer(buffer, 0L, u32_bytes(values))
  buffer
}

///|
/// Uploads geometry to GPU buffers and returns a Mesh. The caller must assign
/// a material before the mesh is rendered. When `uvs` is non-empty it is
/// uploaded as an extra `float32x2` vertex buffer at `@location(2)` for
/// texture sampling.
pub fn create_mesh_from_data(
  engine : EngineContext,
  name : String,
  positions : FixedArray[Double],
  normals : FixedArray[Double],
  indices : FixedArray[Int32],
  uvs? : FixedArray[Double],
) -> Mesh {
  let device = engine.device
  let queue = device.queue()
  let positions_buffer = create_vertex_buffer(
    device,
    queue,
    positions,
    name + "-positions",
  )
  let normals_buffer = create_vertex_buffer(
    device,
    queue,
    normals,
    name + "-normals",
  )
  let vertex_count = positions.length() / 3
  let provided_uvs = match uvs {
    Some(values) =>
      if values.length() > 0 {
        Some(create_vertex_buffer(device, queue, values, name + "-uvs"))
      } else {
        None
      }
    None => None
  }
  let has_uvs = provided_uvs is Some(_)
  // Upstream always creates a UV buffer; meshes without real UVs get a
  // zero-filled float32x2 buffer so textured shaders can bind it safely.
  let uvs_buffer = match provided_uvs {
    Some(buffer) => buffer
    None =>
      device.create_buffer(
        @gpu.BufferDescriptor::new(
          (vertex_count * 8).to_int64(),
          @gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
          label=name + "-uvs-zero",
        ),
      )
  }
  let indices_buffer = create_index_buffer(
    device,
    queue,
    indices,
    name + "-indices",
  )
  let (min, max) = @math.compute_aabb(positions)
  let bound_min = if min.0.is_finite() { Some(min) } else { None }
  let bound_max = if min.0.is_finite() { Some(max) } else { None }
  {
    state: NodeState::new(name),
    id: next_entity_id(),
    material: None,
    bound_min,
    bound_max,
    gpu: MeshGpu::{
      positions: positions_buffer,
      normals: normals_buffer,
      uvs: uvs_buffer,
      has_uvs,
      indices: indices_buffer,
      vertex_count,
      index_count: indices.length(),
    },
    disposed: false,
  }
}

///|
/// Create a box mesh. Caller must assign material.
pub fn create_box(engine : EngineContext, options? : @mesh.BoxOptions) -> Mesh {
  let data = match options {
    Some(o) => @mesh.create_box_data(options=o)
    None => @mesh.create_box_data()
  }
  create_mesh_from_data(
    engine,
    "box",
    data.positions,
    data.normals,
    data.indices,
    uvs=data.uvs,
  )
}

///|
/// Create a sphere mesh. Caller must assign material.
pub fn create_sphere(
  engine : EngineContext,
  options? : @mesh.SphereOptions,
) -> Mesh {
  let data = match options {
    Some(o) => @mesh.create_sphere_data(options=o)
    None => @mesh.create_sphere_data()
  }
  create_mesh_from_data(
    engine,
    "sphere",
    data.positions,
    data.normals,
    data.indices,
    uvs=data.uvs,
  )
}

///|
/// Create a ground mesh (XZ grid). Caller must assign material.
pub fn create_ground(
  engine : EngineContext,
  options? : @mesh.GroundOptions,
) -> Mesh {
  let data = match options {
    Some(o) => @mesh.create_ground_data(options=o)
    None => @mesh.create_ground_data()
  }
  create_mesh_from_data(
    engine,
    "ground",
    data.positions,
    data.normals,
    data.indices,
    uvs=data.uvs,
  )
}

///|
/// Create a plane mesh (XY quad, -Z normal). Caller must assign material.
pub fn create_plane(
  engine : EngineContext,
  options? : @mesh.PlaneOptions,
) -> Mesh {
  let data = match options {
    Some(o) => @mesh.create_plane_data(options=o)
    None => @mesh.create_plane_data()
  }
  create_mesh_from_data(
    engine,
    "plane",
    data.positions,
    data.normals,
    data.indices,
    uvs=data.uvs,
  )
}

///|
/// Create a torus mesh. Caller must assign material.
pub fn create_torus(
  engine : EngineContext,
  options? : @mesh.TorusOptions,
) -> Mesh {
  let data = match options {
    Some(o) => @mesh.create_torus_data(options=o)
    None => @mesh.create_torus_data()
  }
  create_mesh_from_data(
    engine,
    "torus",
    data.positions,
    data.normals,
    data.indices,
    uvs=data.uvs,
  )
}

///|
/// Assigns the mesh's material (upstream writes `mesh.material` directly).
pub fn Mesh::set_material(self : Mesh, material : @material.Material) -> Unit {
  self.material = Some(material)
}

///|
/// Releases the mesh's GPU buffers and retires it for good: a disposed mesh
/// can no longer be added to a scene.
fn Mesh::release_gpu(self : Mesh) -> Unit {
  if !self.disposed {
    self.disposed = true
    self.gpu.positions.destroy()
    self.gpu.normals.destroy()
    self.gpu.uvs.destroy()
    self.gpu.indices.destroy()
  }
}

///|
pub impl IWorldMatrixProvider for Mesh with fn world_matrix(self) -> @math.Mat4 {
  self.state.world_matrix()
}

///|
pub impl IWorldMatrixProvider for Mesh with fn world_matrix_version(self) -> Int32 {
  self.state.world_matrix_version()
}

///|
pub impl IParentable for Mesh with fn parent(self) -> &IWorldMatrixProvider? {
  self.state.parent()
}

///|
pub impl IParentable for Mesh with fn set_parent(
  self,
  parent : &IWorldMatrixProvider?,
) -> Unit {
  self.state.set_parent(parent)
}

///|
pub extend Mesh with IWorldMatrixProvider::{world_matrix, world_matrix_version}

///|
pub extend Mesh with IParentable::{parent, set_parent}

///|
pub impl SceneNode for Mesh with fn node_state(self) -> NodeState {
  self.state
}

///|
pub impl SceneNode for Mesh with fn as_entity(self) -> SceneEntity {
  SceneEntity::Mesh(self)
}

///|
pub extend Mesh with SceneNode::{
  name,
  set_name,
  children,
  position,
  rotation_quaternion,
  scaling,
  visible,
  set_visible,
  as_entity,
}
