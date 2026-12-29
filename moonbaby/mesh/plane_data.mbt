// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/mesh/create-plane.ts.

///|
/// Create plane geometry matching upstream `createPlaneData`: a unit quad in
/// the XY plane with a -Z facing normal, 4 vertices, 2 triangles and UVs
/// spanning [0, 1].
pub fn create_plane_data(options? : PlaneOptions) -> PlaneData {
  let opts = match options {
    Some(o) => o
    None => PlaneOptions::new()
  }
  let size = opts.size.unwrap_or(1.0)
  let width = opts.width.unwrap_or(size)
  let height = opts.height.unwrap_or(size)
  let hw = width / 2.0
  let hh = height / 2.0
  {
    positions: [-hw, -hh, 0.0, hw, -hh, 0.0, hw, hh, 0.0, -hw, hh, 0.0],
    normals: [0.0, 0.0, -1.0, 0.0, 0.0, -1.0, 0.0, 0.0, -1.0, 0.0, 0.0, -1.0],
    uvs: [0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0],
    indices: [0, 1, 2, 0, 2, 3],
    vertex_count: 4,
    index_count: 6,
  }
}
