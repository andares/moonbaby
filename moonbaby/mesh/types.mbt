// Geometry option and data value types for the mesh factories.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/mesh/create-box.ts,
// src/mesh/create-sphere.ts.

///|
/// Box dimensions. Explicit axis dimensions override `size`.
pub(all) struct BoxOptions {
  size : Double?
  width : Double?
  height : Double?
  depth : Double?
}

///|
/// Creates box options; every field is optional and `None` means "unset".
pub fn BoxOptions::new(
  size? : Double,
  width? : Double,
  height? : Double,
  depth? : Double,
) -> BoxOptions {
  { size, width, height, depth, }
}

///|
/// CPU data for a box: 24 vertices and 36 indices, freshly allocated per call.
pub(all) struct BoxData {
  positions : FixedArray[Double]
  normals : FixedArray[Double]
  uvs : FixedArray[Double]
  indices : FixedArray[Int32]
  vertex_count : Int32
  index_count : Int32
}

///|
/// Options for `create_sphere_data` — a subset of Babylon's CreateSphere.
pub(all) struct SphereOptions {
  segments : Int32?
  diameter : Double?
  diameter_x : Double?
  diameter_y : Double?
  diameter_z : Double?
}

///|
/// Creates sphere options; every field is optional and `None` means "unset".
pub fn SphereOptions::new(
  segments? : Int32,
  diameter? : Double,
  diameter_x? : Double,
  diameter_y? : Double,
  diameter_z? : Double,
) -> SphereOptions {
  { segments, diameter, diameter_x, diameter_y, diameter_z, }
}

///|
/// Procedural UV sphere data — matches Babylon MeshBuilder.CreateSphere
/// defaults. Left-handed winding (CCW front face).
pub(all) struct SphereMeshData {
  positions : FixedArray[Double]
  normals : FixedArray[Double]
  uvs : FixedArray[Double]
  indices : FixedArray[Int32]
  vertex_count : Int32
  index_count : Int32
}

///|
/// Options for `create_ground_data` (upstream `GroundOptions`). `min_height`
/// and `max_height` belong to the heightmap loader (not ported in S3) and are
/// kept for interface parity.
pub(all) struct GroundOptions {
  width : Double?
  height : Double?
  subdivisions : Int32?
  min_height : Double?
  max_height : Double?
  uv_scale : (Double, Double)?
}

///|
/// Creates ground options; every field is optional and `None` means "unset".
pub fn GroundOptions::new(
  width? : Double,
  height? : Double,
  subdivisions? : Int32,
  min_height? : Double,
  max_height? : Double,
  uv_scale? : (Double, Double),
) -> GroundOptions {
  { width, height, subdivisions, min_height, max_height, uv_scale, }
}

///|
/// CPU data for a ground grid (subdivision × subdivision quads in the XZ plane).
pub(all) struct GroundData {
  positions : FixedArray[Double]
  normals : FixedArray[Double]
  uvs : FixedArray[Double]
  indices : FixedArray[Int32]
  vertex_count : Int32
  index_count : Int32
}

///|
/// Options for `create_plane_data` (upstream `PlaneOptions`).
pub(all) struct PlaneOptions {
  size : Double?
  width : Double?
  height : Double?
}

///|
/// Creates plane options; every field is optional and `None` means "unset".
pub fn PlaneOptions::new(
  size? : Double,
  width? : Double,
  height? : Double,
) -> PlaneOptions {
  { size, width, height, }
}

///|
/// CPU data for a plane (unit quad in the XY plane, normal -Z).
pub(all) struct PlaneData {
  positions : FixedArray[Double]
  normals : FixedArray[Double]
  uvs : FixedArray[Double]
  indices : FixedArray[Int32]
  vertex_count : Int32
  index_count : Int32
}

///|
/// Options for `create_torus_data` (upstream `TorusOptions`).
pub(all) struct TorusOptions {
  diameter : Double?
  thickness : Double?
  tessellation : Int32?
}

///|
/// Creates torus options; every field is optional and `None` means "unset".
pub fn TorusOptions::new(
  diameter? : Double,
  thickness? : Double,
  tessellation? : Int32,
) -> TorusOptions {
  { diameter, thickness, tessellation, }
}

///|
/// CPU data for a torus.
pub(all) struct TorusData {
  positions : FixedArray[Double]
  normals : FixedArray[Double]
  uvs : FixedArray[Double]
  indices : FixedArray[Int32]
  vertex_count : Int32
  index_count : Int32
}
