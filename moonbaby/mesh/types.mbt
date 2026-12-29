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
