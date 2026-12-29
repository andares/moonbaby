// Black-box tests for the pure geometry data factories. Expected values come
// from the pinned upstream @babylonjs/lite@1.48.0 factories (Float32 storage),
// so floating-point comparisons use a tolerance.

///|
fn close(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() < tol
}

///|
fn sum(values : FixedArray[Double]) -> Double {
  let mut total = 0.0
  for value in values {
    total += value
  }
  total
}

///|
fn sum_int(values : FixedArray[Int32]) -> Int32 {
  let mut total = 0
  for value in values {
    total += value
  }
  total
}

///|
fn assert_head(
  actual : FixedArray[Double],
  expected : FixedArray[Double],
  tol : Double,
) -> Unit raise {
  assert_eq(actual.length() >= expected.length(), true)
  for i in 0..<expected.length() {
    assert_true(close(actual[i], expected[i], tol))
  }
}

///|
fn assert_range(
  actual : FixedArray[Double],
  start : Int32,
  expected : FixedArray[Double],
  tol : Double,
) -> Unit raise {
  for i in 0..<expected.length() {
    assert_true(close(actual[start + i], expected[i], tol))
  }
}

///|
test "create_box_data default matches the upstream unit box" {
  let data = @mesh.create_box_data()
  assert_eq(data.vertex_count, 24)
  assert_eq(data.index_count, 36)
  assert_eq(data.positions.length(), 72)
  assert_eq(data.normals.length(), 72)
  assert_eq(data.uvs.length(), 48)
  assert_eq(data.indices.length(), 36)
  assert_head(
    data.positions,
    [0.5, -0.5, 0.5, -0.5, -0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
    1.0e-6,
  )
  assert_head(
    data.normals,
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    1.0e-6,
  )
  assert_head(data.uvs, [1.0, 1.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0], 1.0e-6)
  for i in 0..<12 {
    assert_eq(data.indices[i], [0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7][i])
  }
  for i in 0..<6 {
    assert_eq(data.indices[30 + i], [20, 21, 22, 20, 22, 23][i])
  }
  assert_true(close(sum(data.positions), 0.0, 1.0e-9))
  assert_true(close(sum(data.normals), 0.0, 1.0e-9))
  assert_true(close(sum(data.uvs), 24.0, 1.0e-9))
  assert_eq(sum_int(data.indices), 408)
}

///|
test "create_box_data honours size and per-axis overrides" {
  let uniform = @mesh.create_box_data(options=@mesh.BoxOptions::new(size=2.0))
  assert_head(
    uniform.positions,
    [1.0, -1.0, 1.0, -1.0, -1.0, 1.0, -1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
    1.0e-6,
  )
  assert_range(
    uniform.positions,
    66,
    [-1.0, -1.0, -1.0, -1.0, -1.0, 1.0],
    1.0e-6,
  )
  let mixed = @mesh.create_box_data(
    options=@mesh.BoxOptions::new(size=2.0, width=4.0, depth=6.0),
  )
  assert_head(
    mixed.positions,
    [2.0, -1.0, 3.0, -2.0, -1.0, 3.0, -2.0, 1.0, 3.0, 2.0, 1.0, 3.0],
    1.0e-6,
  )
  assert_range(mixed.positions, 66, [-2.0, -1.0, -3.0, -2.0, -1.0, 3.0], 1.0e-6)
  let partial = @mesh.create_box_data(options=@mesh.BoxOptions::new(width=3.0))
  assert_head(
    partial.positions,
    [1.5, -0.5, 0.5, -1.5, -0.5, 0.5, -1.5, 0.5, 0.5, 1.5, 0.5, 0.5],
    1.0e-6,
  )
  assert_range(
    partial.positions,
    66,
    [-1.5, -0.5, -0.5, -1.5, -0.5, 0.5],
    1.0e-6,
  )
  let all = @mesh.create_box_data(
    options=@mesh.BoxOptions::new(size=1.0, width=2.0, height=3.0, depth=4.0),
  )
  assert_head(
    all.positions,
    [1.0, -1.5, 2.0, -1.0, -1.5, 2.0, -1.0, 1.5, 2.0, 1.0, 1.5, 2.0],
    1.0e-6,
  )
  assert_eq(all.vertex_count, 24)
  assert_eq(sum_int(all.indices), 408)
}

///|
test "create_box_data returns freshly allocated arrays" {
  let first = @mesh.create_box_data()
  first.normals[0] = 42.0
  first.uvs[0] = 42.0
  first.indices[0] = 42
  first.positions[0] = 42.0
  let second = @mesh.create_box_data()
  assert_eq(second.normals[0], 0.0)
  assert_eq(second.uvs[0], 1.0)
  assert_eq(second.indices[0], 0)
  assert_eq(second.positions[0], 0.5)
}

///|
test "create_sphere_data default matches the upstream 32-segment sphere" {
  let data = @mesh.create_sphere_data()
  assert_eq(data.vertex_count, 2415)
  assert_eq(data.index_count, 13872)
  assert_eq(data.positions.length(), 7245)
  assert_eq(data.normals.length(), 7245)
  assert_eq(data.uvs.length(), 4830)
  assert_eq(data.indices.length(), 13872)
  assert_head(
    data.positions,
    [0.0, 0.5, 0.0, 0.0, 0.5, 0.0, 0.0, 0.5, 0.0, 0.0, 0.5, 0.0],
    1.0e-6,
  )
  assert_head(
    data.normals,
    [0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0],
    1.0e-6,
  )
  assert_head(
    data.uvs,
    [
      0.0, 0.0, 0.014705882407724857, 0.0, 0.029411764815449715, 0.0, 0.04411764815449715,
      0.0,
    ],
    1.0e-6,
  )
  for i in 0..<12 {
    assert_eq(data.indices[i], [0, 1, 69, 69, 1, 70, 1, 2, 70, 70, 2, 71][i])
  }
  for i in 0..<6 {
    assert_eq(data.indices[13866 + i], [2344, 2345, 2413, 2413, 2345, 2414][i])
  }
  assert_range(data.positions, 7239, [0.0, -0.5, 0.0, 0.0, -0.5, 0.0], 1.0e-6)
  assert_true(close(sum(data.positions), 10.814834982156754, 1.0e-3))
  assert_true(close(sum(data.normals), 21.629669964313507, 1.0e-3))
  assert_true(close(sum(data.uvs), 2415.0000069281086, 1.0e-2))
  assert_eq(sum_int(data.indices), 16743504)
}

///|
test "create_sphere_data honours segments and per-axis diameters" {
  let small = @mesh.create_sphere_data(
    options=@mesh.SphereOptions::new(segments=4),
  )
  assert_eq(small.vertex_count, 91)
  assert_eq(small.index_count, 432)
  assert_eq(small.positions.length(), 273)
  assert_eq(small.uvs.length(), 182)
  assert_head(
    small.uvs,
    [0.0, 0.0, 0.0833333358168602, 0.0, 0.1666666716337204, 0.0, 0.25, 0.0],
    1.0e-6,
  )
  for i in 0..<12 {
    assert_eq(small.indices[i], [0, 1, 13, 13, 1, 14, 1, 2, 14, 14, 2, 15][i])
  }
  for i in 0..<6 {
    assert_eq(small.indices[426 + i], [76, 77, 89, 89, 77, 90][i])
  }
  assert_true(close(sum(small.positions), 1.8660253882408142, 1.0e-4))
  assert_true(close(sum(small.normals), 3.7320507764816284, 1.0e-4))
  assert_true(close(sum(small.uvs), 91.00000024586916, 1.0e-3))
  assert_eq(sum_int(small.indices), 19440)
  let scaled = @mesh.create_sphere_data(
    options=@mesh.SphereOptions::new(
      segments=3,
      diameter=2.0,
      diameter_x=4.0,
      diameter_y=2.0,
      diameter_z=6.0,
    ),
  )
  assert_eq(scaled.vertex_count, 66)
  assert_eq(scaled.index_count, 300)
  assert_head(
    scaled.positions,
    [0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0],
    1.0e-6,
  )
  for i in 0..<12 {
    assert_eq(scaled.indices[i], [0, 1, 11, 11, 1, 12, 1, 2, 12, 12, 2, 13][i])
  }
  for i in 0..<6 {
    assert_eq(scaled.indices[294 + i], [53, 54, 64, 64, 54, 65][i])
  }
  assert_true(close(sum(scaled.positions), 6.155367136001587, 1.0e-4))
  assert_true(close(sum(scaled.normals), 3.0776835680007935, 1.0e-4))
  assert_eq(sum_int(scaled.indices), 9750)
}

///|
test "create_sphere_data clamps segments to the upstream minimum of 3" {
  let clamped = @mesh.create_sphere_data(
    options=@mesh.SphereOptions::new(segments=1),
  )
  assert_eq(clamped.vertex_count, 66)
  assert_eq(clamped.index_count, 300)
  assert_head(
    clamped.positions,
    [0.0, 0.5, 0.0, 0.0, 0.5, 0.0, 0.0, 0.5, 0.0, 0.0, 0.5, 0.0],
    1.0e-6,
  )
  assert_true(close(sum(clamped.positions), 1.5388417840003967, 1.0e-4))
  assert_eq(sum_int(clamped.indices), 9750)
}
