// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/mesh/create-box.ts

///|
/// One bit per position component (72 components): 1 = positive half,
/// 0 = negative half. Upstream packs them into three 32-bit words.
let box_position_signs : FixedArray[Int64] = [1260470181L, 3738583663L, 128L]

///|
let box_normals : FixedArray[Double] = [
  0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, -1.0, 0.0,
  0.0, -1.0, 0.0, 0.0, -1.0, 0.0, 0.0, -1.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0,
  0.0, 1.0, 0.0, 0.0, -1.0, 0.0, 0.0, -1.0, 0.0, 0.0, -1.0, 0.0, 0.0, -1.0, 0.0,
  0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, -1.0, 0.0,
  0.0, -1.0, 0.0, 0.0, -1.0, 0.0, 0.0, -1.0, 0.0,
]

///|
let box_uvs : FixedArray[Double] = [
  1.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0,
  1.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0,
  1.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0,
]

///|
let box_indices : FixedArray[Int32] = [
  0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7, 8, 9, 10, 8, 10, 11, 12, 13, 14, 12, 14, 15,
  16, 17, 18, 16, 18, 19, 20, 21, 22, 20, 22, 23,
]

///|
/// Create box CPU data. `size` is the fallback for unspecified axes; omitting
/// `options` yields a unit box. Every call returns freshly allocated arrays, so
/// callers may mutate the result without affecting later calls.
pub fn create_box_data(options? : BoxOptions) -> BoxData {
  let opts = match options {
    Some(o) => o
    None => BoxOptions::new()
  }
  let size = opts.size.unwrap_or(1.0)
  let dimensions = [
    opts.width.unwrap_or(size),
    opts.height.unwrap_or(size),
    opts.depth.unwrap_or(size),
  ]
  let positions = FixedArray::make(72, 0.0)
  for index in 0..<72 {
    let word = box_position_signs[index >> 5]
    let sign = (word >> (index & 31)) & 1L
    positions[index] = (sign.to_double() - 0.5) * dimensions[index % 3]
  }
  {
    positions,
    normals: box_normals.copy(),
    uvs: box_uvs.copy(),
    indices: box_indices.copy(),
    vertex_count: 24,
    index_count: 36,
  }
}
