// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/mesh/mesh.ts,
// src/mesh/mesh-factories.ts.

///|
/// Per-attribute stride/offset override for interleaved glTF vertex buffers.
pub(all) struct AttributePacking {
  stride : Int64
  offset : Int64
}

///|
/// Raw strided attribute source (a bufferView slice uploaded once and bound at
/// offset 0; the attribute offset/stride live in the pipeline layout).
pub(all) struct InterleavedAttributeSource {
  buffer_view_id : Int32
  data : Bytes
  stride : Int64
  offset : Int64
  // Accessor count, which may be smaller than bufferView.byteLength/stride
  // when the view contains trailing data or another primitive's vertices.
  vertex_count : Int32
}

///|
/// Description of geometry buffers uploaded for one mesh/primitive.
pub(all) struct MeshGeometrySpec {
  positions : FixedArray[Double]
  normals : FixedArray[Double]
  tangents : FixedArray[Double]?
  uvs : FixedArray[Double]
  uvs2 : FixedArray[Double]?
  colors : FixedArray[Double]?
  indices : FixedArray[Int32]
  index_format : @gpu.IndexFormat
  interleave_position : InterleavedAttributeSource?
  interleave_normal : InterleavedAttributeSource?
  interleave_uv : InterleavedAttributeSource?
}

///|
/// Ref-counted GPU buffer backing an interleaved glTF bufferView. Shared by
/// all attributes and all primitives referencing that bufferView so the raw
/// bytes are uploaded once and destroyed once after the last owner retires.
pub struct InterleavedAllocation {
  buffer : @gpu.Buffer
  mut ref_count : Int32
}

///|
/// GPU buffers owned by a mesh (possibly shared by repeated glTF primitives).
pub(all) struct MeshGpu {
  positions : @gpu.Buffer
  normals : @gpu.Buffer
  uvs : @gpu.Buffer
  has_uvs : Bool
  tangents : @gpu.Buffer?
  uvs2 : @gpu.Buffer?
  colors : @gpu.Buffer?
  indices : @gpu.Buffer
  index_format : @gpu.IndexFormat
  vertex_count : Int32
  index_count : Int32
  position_packing : AttributePacking?
  normal_packing : AttributePacking?
  uv_packing : AttributePacking?
  tangent_packing : AttributePacking?
  uvs2_packing : AttributePacking?
  colors_packing : AttributePacking?
  interleaved_allocations : Array[InterleavedAllocation]
  mut ref_count : Int32
}

///|
/// Lazily materialized CPU geometry used by detailed GPU picking. Tight
/// attributes are shared directly; interleaved attributes are de-strided only
/// when first requested.
pub struct MeshCpuGeometry {
  mut positions : FixedArray[Double]?
  mut normals : FixedArray[Double]?
  mut uvs : FixedArray[Double]?
  indices : FixedArray[Int32]
  position_source : InterleavedAttributeSource?
  normal_source : InterleavedAttributeSource?
  uv_source : InterleavedAttributeSource?
  tight_positions : FixedArray[Double]?
  tight_normals : FixedArray[Double]?
  tight_uvs : FixedArray[Double]?
  vertex_count : Int32
}

///|
/// Immutable geometry build result; multiple Mesh objects may share one.
pub(all) struct MeshGeometry {
  gpu : MeshGpu
  bound_min : @math.Vec3Tuple?
  bound_max : @math.Vec3Tuple?
  engine : EngineContext
  cpu_geometry : MeshCpuGeometry
}

///|
/// A mesh: transform hierarchy, material and GPU geometry. Plain data — a mesh
/// never references the scene it is added to.
pub struct Mesh {
  state : NodeState
  entity_id : Int32
  mut id : String?
  geometry_engine : EngineContext
  cpu_geometry : MeshCpuGeometry
  mut material : @material.Material?
  mut bound_min : @math.Vec3Tuple?
  mut bound_max : @math.Vec3Tuple?
  gpu : MeshGpu
  mut disposed : Bool
  mut thin_instances : ThinInstanceData?
  mut skeleton : SkeletonData?
  mut morph_targets : MorphTargetData?
  mut deformation_version : Int32
  mut has_vertex_alpha_flag : Bool
  mut receive_shadows_flag : Bool
  mut pickable_flag : Bool
  flat_normal : Bool
  topology : Int32
  mut mirrored : Bool
  mut expand_thin_world_bounds : Bool
  scene_ids : Array[Int32]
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
/// Packs `values` as little-endian u16 bytes.
fn u16_bytes(values : FixedArray[Int32]) -> Bytes {
  let out = FixedArray::make(values.length() * 2, b'\x00')
  for i, value in values {
    let v = value & 0xffff
    out[i * 2] = (v & 0xff).to_byte()
    out[i * 2 + 1] = ((v >> 8) & 0xff).to_byte()
  }
  Bytes::from_array(out)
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
fn create_raw_vertex_buffer(
  device : @gpu.Device,
  queue : @gpu.Queue,
  data : Bytes,
  label : String,
) -> @gpu.Buffer {
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      data.length().to_int64(),
      @gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
  queue.write_buffer(buffer, 0L, data)
  buffer
}

///|
fn create_index_buffer_bytes(
  device : @gpu.Device,
  queue : @gpu.Queue,
  values : FixedArray[Int32],
  format : @gpu.IndexFormat,
  label : String,
) -> @gpu.Buffer {
  let data = if format == @gpu.IndexFormat::Uint16 {
    u16_bytes(values)
  } else {
    u32_bytes(values)
  }
  let buffer = device.create_buffer(
    @gpu.BufferDescriptor::new(
      data.length().to_int64(),
      @gpu.BUFFER_USAGE_INDEX | @gpu.BUFFER_USAGE_COPY_DST,
      label~,
    ),
  )
  queue.write_buffer(buffer, 0L, data)
  buffer
}

///|
fn read_interleaved_f32(data : Bytes, offset : Int32) -> Double {
  let raw = data[offset].to_int().to_int64() |
    (data[offset + 1].to_int().to_int64() << 8) |
    (data[offset + 2].to_int().to_int64() << 16) |
    (data[offset + 3].to_int().to_int64() << 24)
  @float.Float::reinterpret_from_uint(raw.reinterpret_as_uint64().to_uint()).to_double()
}

///|
/// Scans object-local POSITION bounds directly from an interleaved bufferView,
/// avoiding an eager CPU de-stride copy solely for AABB generation.
fn compute_interleaved_aabb(
  source : InterleavedAttributeSource,
) -> (@math.Vec3Tuple, @math.Vec3Tuple) {
  let stride = source.stride.to_int()
  let count = source.vertex_count
  let mut min = (@double.infinity, @double.infinity, @double.infinity)
  let mut max = (
    @double.neg_infinity, @double.neg_infinity, @double.neg_infinity,
  )
  for vertex in 0..<count {
    let base = vertex * stride + source.offset.to_int()
    let x = read_interleaved_f32(source.data, base)
    let y = read_interleaved_f32(source.data, base + 4)
    let z = read_interleaved_f32(source.data, base + 8)
    if x < min.0 {
      min = (x, min.1, min.2)
    }
    if y < min.1 {
      min = (min.0, y, min.2)
    }
    if z < min.2 {
      min = (min.0, min.1, z)
    }
    if x > max.0 {
      max = (x, max.1, max.2)
    }
    if y > max.1 {
      max = (max.0, y, max.2)
    }
    if z > max.2 {
      max = (max.0, max.1, z)
    }
  }
  (min, max)
}

///|
fn destride_f32(
  source : InterleavedAttributeSource,
  components : Int32,
) -> FixedArray[Double] {
  let stride = source.stride.to_int()
  let offset = source.offset.to_int()
  let count = source.vertex_count
  let out = FixedArray::make(count * components, 0.0)
  for vertex in 0..<count {
    let base = vertex * stride + offset
    for c in 0..<components {
      out[vertex * components + c] = read_interleaved_f32(
        source.data,
        base + c * 4,
      )
    }
  }
  out
}

///|
/// Uploads geometry to GPU buffers and returns a shareable geometry owner.
pub fn create_mesh_geometry(
  engine : EngineContext,
  name : String,
  spec : MeshGeometrySpec,
  extra_interleave? : Array[(String, InterleavedAttributeSource)],
  interleave_pool? : Map[Int32, InterleavedAllocation],
) -> MeshGeometry {
  let device = engine.device
  let queue = device.queue()
  let pool = interleave_pool.unwrap_or(Map([]))
  let adopted_ids : Array[Int32] = []
  let adopted_allocs : Array[InterleavedAllocation] = []
  let extra_for = fn(key : String) -> InterleavedAttributeSource? {
    match extra_interleave {
      None => None
      Some(entries) => {
        for entry in entries {
          if entry.0 == key {
            return Some(entry.1)
          }
        }
        None
      }
    }
  }
  let upload_attr = fn(
    interleave : InterleavedAttributeSource?,
    values : FixedArray[Double]?,
    label : String,
  ) {
    match interleave {
      Some(src) => {
        let alloc = match pool.get(src.buffer_view_id) {
          // A zero-ref entry has a retirement callback pending (or already
          // executed); never resurrect its buffer for a new geometry.
          Some(existing) if existing.ref_count > 0 => existing
          _ => {
            let buffer = create_raw_vertex_buffer(
              device,
              queue,
              src.data,
              label,
            )
            let created = InterleavedAllocation::{ buffer, ref_count: 0, }
            pool.set(src.buffer_view_id, created)
            created
          }
        }
        if !adopted_ids.contains(src.buffer_view_id) {
          adopted_ids.push(src.buffer_view_id)
          alloc.ref_count = alloc.ref_count + 1
          adopted_allocs.push(alloc)
        }
        (
          Some(alloc.buffer),
          Some(AttributePacking::{ stride: src.stride, offset: src.offset, }),
        )
      }
      None =>
        match values {
          Some(vals) =>
            (Some(create_vertex_buffer(device, queue, vals, label)), None)
          None => (None, None)
        }
    }
  }
  let (pos_buf, pos_pack) = upload_attr(
    spec.interleave_position,
    Some(spec.positions),
    name + "-positions",
  )
  let (norm_buf, norm_pack) = upload_attr(
    spec.interleave_normal,
    Some(spec.normals),
    name + "-normals",
  )
  let uv_values = if spec.uvs.length() > 0 { Some(spec.uvs) } else { None }
  let (uv_buf_opt, uv_pack) = upload_attr(
    spec.interleave_uv,
    uv_values,
    name + "-uvs",
  )
  let vertex_count = if spec.positions.length() > 0 {
    spec.positions.length() / 3
  } else {
    match spec.interleave_position {
      Some(source) => source.vertex_count
      None => 0
    }
  }
  let has_uvs = spec.uvs.length() > 0 || spec.interleave_uv is Some(_)
  let uvs_buffer = match uv_buf_opt {
    Some(b) => b
    None =>
      device.create_buffer(
        @gpu.BufferDescriptor::new(
          (vertex_count * 8).to_int64(),
          @gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
          label=name + "-uvs-zero",
        ),
      )
  }
  let has_interleave = fn(src : InterleavedAttributeSource?) -> Bool {
    src is Some(_)
  }
  let non_empty = fn(vals : FixedArray[Double]?) -> Bool {
    match vals {
      Some(v) => v.length() > 0
      None => false
    }
  }
  let tan_src = extra_for("tangent")
  let (tan_buf_opt, tan_pack) = upload_attr(
    tan_src,
    if non_empty(spec.tangents) {
      spec.tangents
    } else {
      None
    },
    name + "-tangents",
  )
  let tangents = if has_interleave(tan_src) || non_empty(spec.tangents) {
    tan_buf_opt
  } else {
    None
  }
  let uv2_src = extra_for("uv2")
  let (uv2_buf_opt, uv2_pack) = upload_attr(
    uv2_src,
    if non_empty(spec.uvs2) {
      spec.uvs2
    } else {
      None
    },
    name + "-uvs2",
  )
  let uvs2 = if has_interleave(uv2_src) || non_empty(spec.uvs2) {
    uv2_buf_opt
  } else {
    None
  }
  let col_src = extra_for("color")
  let (col_buf_opt, col_pack) = upload_attr(
    col_src,
    if non_empty(spec.colors) {
      spec.colors
    } else {
      None
    },
    name + "-colors",
  )
  let colors = if has_interleave(col_src) || non_empty(spec.colors) {
    col_buf_opt
  } else {
    None
  }
  let indices_buffer = create_index_buffer_bytes(
    device,
    queue,
    spec.indices,
    spec.index_format,
    name + "-indices",
  )
  let (min, max) = if spec.positions.length() > 0 {
    @math.compute_aabb(spec.positions)
  } else {
    match spec.interleave_position {
      Some(source) => compute_interleaved_aabb(source)
      None =>
        (
          (@double.infinity, @double.infinity, @double.infinity),
          (@double.neg_infinity, @double.neg_infinity, @double.neg_infinity),
        )
    }
  }
  let bound_min = if min.0.is_finite() { Some(min) } else { None }
  let bound_max = if min.0.is_finite() { Some(max) } else { None }
  let tight_positions = if spec.positions.length() > 0 {
    Some(spec.positions)
  } else {
    None
  }
  let tight_normals = if spec.normals.length() > 0 {
    Some(spec.normals)
  } else {
    None
  }
  let tight_uvs = if spec.uvs.length() > 0 { Some(spec.uvs) } else { None }
  let cpu_positions = match spec.interleave_position {
    Some(_) => None
    None => tight_positions
  }
  let cpu_normals = match spec.interleave_normal {
    Some(_) => None
    None => tight_normals
  }
  let cpu_uvs = match spec.interleave_uv {
    Some(_) => None
    None => tight_uvs
  }
  let cpu_geometry = MeshCpuGeometry::{
    positions: cpu_positions,
    normals: cpu_normals,
    uvs: cpu_uvs,
    indices: spec.indices,
    position_source: spec.interleave_position,
    normal_source: spec.interleave_normal,
    uv_source: spec.interleave_uv,
    tight_positions,
    tight_normals,
    tight_uvs,
    vertex_count,
  }
  {
    gpu: MeshGpu::{
      positions: pos_buf.unwrap(),
      normals: norm_buf.unwrap(),
      uvs: uvs_buffer,
      has_uvs,
      tangents,
      uvs2,
      colors,
      indices: indices_buffer,
      index_format: spec.index_format,
      vertex_count,
      index_count: spec.indices.length(),
      position_packing: pos_pack,
      normal_packing: norm_pack,
      uv_packing: uv_pack,
      tangent_packing: tan_pack,
      uvs2_packing: uv2_pack,
      colors_packing: col_pack,
      interleaved_allocations: adopted_allocs,
      ref_count: 0,
    },
    bound_min,
    bound_max,
    engine,
    cpu_geometry,
  }
}

///|
/// Creates a Mesh that owns one reference to `geometry`. Multiple calls share
/// the same GPU buffers; the last owner releases them.
pub fn create_mesh_with_geometry(
  name : String,
  geometry : MeshGeometry,
  flat_normal? : Bool,
  topology? : Int32,
  mirrored? : Bool,
) -> Mesh {
  geometry.gpu.ref_count = geometry.gpu.ref_count + 1
  {
    state: NodeState::new(name),
    entity_id: next_entity_id(),
    id: None,
    geometry_engine: geometry.engine,
    cpu_geometry: geometry.cpu_geometry,
    material: None,
    bound_min: geometry.bound_min,
    bound_max: geometry.bound_max,
    gpu: geometry.gpu,
    disposed: false,
    thin_instances: None,
    skeleton: None,
    morph_targets: None,
    deformation_version: 0,
    has_vertex_alpha_flag: false,
    receive_shadows_flag: false,
    pickable_flag: true,
    flat_normal: flat_normal.unwrap_or(false),
    topology: topology.unwrap_or(0),
    mirrored: mirrored.unwrap_or(false),
    expand_thin_world_bounds: false,
    scene_ids: [],
  }
}

///|
/// Uploads geometry to GPU buffers and returns a Mesh. The caller must assign
/// a material before the mesh is rendered. `uvs` / `uvs2` / `tangents` /
/// `colors` map to upstream's optional typed-array parameters.
pub fn create_mesh_from_data(
  engine : EngineContext,
  name : String,
  positions : FixedArray[Double],
  normals : FixedArray[Double],
  indices : FixedArray[Int32],
  uvs? : FixedArray[Double],
  uvs2? : FixedArray[Double],
  tangents? : FixedArray[Double],
  colors? : FixedArray[Double],
) -> Mesh {
  let spec = MeshGeometrySpec::{
    positions,
    normals,
    tangents,
    uvs: uvs.unwrap_or([]),
    uvs2,
    colors,
    indices,
    index_format: @gpu.IndexFormat::Uint32,
    interleave_position: None,
    interleave_normal: None,
    interleave_uv: None,
  }
  let geometry = create_mesh_geometry(engine, name, spec)
  create_mesh_with_geometry(name, geometry)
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
/// Lazily materialized CPU positions for detailed picking (None when absent).
pub fn Mesh::cpu_positions(self : Mesh) -> FixedArray[Double]? {
  let cpu = self.cpu_geometry
  match cpu.positions {
    Some(v) => Some(v)
    None =>
      match cpu.position_source {
        Some(src) => {
          let v = destride_f32(src, 3)
          cpu.positions = Some(v)
          Some(v)
        }
        None => None
      }
  }
}

///|
/// Lazily materialized CPU normals for detailed picking (None when absent).
pub fn Mesh::cpu_normals(self : Mesh) -> FixedArray[Double]? {
  let cpu = self.cpu_geometry
  match cpu.normals {
    Some(v) => Some(v)
    None =>
      match cpu.normal_source {
        Some(src) => {
          let v = destride_f32(src, 3)
          cpu.normals = Some(v)
          Some(v)
        }
        None => None
      }
  }
}

///|
/// Lazily materialized CPU UVs for detailed picking (None when absent).
pub fn Mesh::cpu_uvs(self : Mesh) -> FixedArray[Double]? {
  let cpu = self.cpu_geometry
  match cpu.uvs {
    Some(v) => Some(v)
    None =>
      match cpu.uv_source {
        Some(src) => {
          let v = destride_f32(src, 2)
          cpu.uvs = Some(v)
          Some(v)
        }
        None => None
      }
  }
}

///|
/// CPU index array retained for detailed picking.
pub fn Mesh::cpu_indices(self : Mesh) -> FixedArray[Int32] {
  self.cpu_geometry.indices
}

///|
/// CPU vertex count (from the uploaded position stream).
pub fn Mesh::cpu_vertex_count(self : Mesh) -> Int32 {
  self.cpu_geometry.vertex_count
}

///|
/// Assigns the mesh's material (upstream writes `mesh.material` directly).
pub fn Mesh::set_material(self : Mesh, material : @material.Material) -> Unit {
  self.material = Some(material)
}

///|
/// Assigns the source-file string id used by light include/exclude filters.
pub fn Mesh::set_id(self : Mesh, id : String?) -> Unit {
  self.id = id
}

///|
/// Returns the source-file string id (upstream `mesh.id`).
pub fn Mesh::get_id(self : Mesh) -> String? {
  self.id
}

///|
/// Assigns whether this mesh receives shadows.
pub fn Mesh::set_receive_shadows(self : Mesh, value : Bool) -> Unit {
  self.receive_shadows_flag = value
}

///|
/// Returns whether this mesh receives shadows.
pub fn Mesh::receive_shadows(self : Mesh) -> Bool {
  self.receive_shadows_flag
}

///|
/// Assigns whether the GPU picker may hit this mesh.
pub fn Mesh::set_pickable(self : Mesh, value : Bool) -> Unit {
  self.pickable_flag = value
}

///|
/// Returns whether this mesh is pickable.
pub fn Mesh::pickable(self : Mesh) -> Bool {
  self.pickable_flag
}

///|
/// Assigns whether vertex/instance alpha participates in Standard transparency.
pub fn Mesh::set_has_vertex_alpha(self : Mesh, value : Bool) -> Unit {
  self.has_vertex_alpha_flag = value
}

///|
/// Reads the vertex-alpha flag (upstream `mesh.hasVertexAlpha`).
pub fn Mesh::has_vertex_alpha(self : Mesh) -> Bool {
  self.has_vertex_alpha_flag
}

///|
/// Marks whether this mesh's triangles need reversed winding.
pub fn Mesh::set_mirrored(self : Mesh, value : Bool) -> Unit {
  self.mirrored = value
}

///|
/// Returns whether this mesh carries reversed winding.
pub fn Mesh::is_mirrored(self : Mesh) -> Bool {
  self.mirrored
}

///|
/// Primitive topology index (0 triangle-list, 1 point-list, 2 line-list,
/// 3 line-strip, 4 triangle-strip).
pub fn Mesh::topology_mode(self : Mesh) -> Int32 {
  self.topology
}

///|
/// Releases this mesh's shared geometry/tin-instance claim. Destruction is
/// deferred until the next submission fence when `engine` is live.
fn Mesh::release_gpu(self : Mesh, engine : EngineContext) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  let gpu = self.gpu
  if gpu.ref_count > 0 {
    gpu.ref_count = gpu.ref_count - 1
  }
  if gpu.ref_count == 0 {
    // Non-interleaved buffers belong to this MeshGpu. Interleaved raw buffers
    // belong to shared InterleavedAllocation objects and are only destroyed
    // when their last geometry reference retires.
    let buffers : Array[@gpu.Buffer] = [gpu.indices]
    if gpu.position_packing is None {
      buffers.push(gpu.positions)
    }
    if gpu.normal_packing is None {
      buffers.push(gpu.normals)
    }
    if gpu.uv_packing is None {
      buffers.push(gpu.uvs)
    }
    match gpu.tangents {
      Some(b) => if gpu.tangent_packing is None { buffers.push(b) }
      None => ()
    }
    match gpu.uvs2 {
      Some(b) => if gpu.uvs2_packing is None { buffers.push(b) }
      None => ()
    }
    match gpu.colors {
      Some(b) => if gpu.colors_packing is None { buffers.push(b) }
      None => ()
    }
    for alloc in gpu.interleaved_allocations {
      if alloc.ref_count > 0 {
        alloc.ref_count = alloc.ref_count - 1
      }
      if alloc.ref_count == 0 {
        buffers.push(alloc.buffer)
      }
    }
    // Every tight buffer above is freshly allocated per geometry, and each
    // interleaved allocation appears once per geometry (deduplicated by
    // bufferView id at creation), so `buffers` never holds a duplicate.
    retire_gpu_resource(engine, fn() {
      for buffer in buffers {
        buffer.destroy()
      }
    })
  }
  match self.thin_instances {
    Some(ti) => ti.release_gpu(engine)
    None => ()
  }
  match self.skeleton {
    Some(skeleton) => skeleton.release()
    None => ()
  }
  match self.morph_targets {
    Some(morph) => release_morph_targets(morph)
    None => ()
  }
}

///|
/// Public terminal mesh disposal: releases this mesh's shared GPU claim and
/// marks it retired (repeat calls are no-ops; re-adding raises 916).
pub fn dispose_mesh_gpu(mesh : Mesh) -> Unit {
  mesh.release_gpu(mesh.geometry_engine)
}

///|
/// Releases a partially assembled loader mesh that never joined a scene.
/// This is an internal rollback bridge for `andares/moonbaby/gltf`; normal
/// callers should use `remove_from_scene` / `dispose_scene` instead.
pub fn release_mesh_gpu_for_loader(mesh : Mesh, engine : EngineContext) -> Unit {
  mesh.release_gpu(engine)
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
