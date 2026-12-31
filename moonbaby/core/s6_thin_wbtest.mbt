// White-box S6 thin-instance tests: CPU state, GPU sync, indirect draw args,
// retirement and world-bounds accumulation.

///|
fn s6_engine(mock : @mock.MockBackend) -> EngineContext {
  let res : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(e) { res.val = Some(e) },
    on_error=fn(_) { abort("engine creation failed") },
  )
  res.val.unwrap()
}

///|
fn s6_raises(f : () -> Unit raise MoonbabyError, needle : String) -> Bool {
  try {
    f()
    false
  } catch {
    e => decode_error(e).contains(needle)
  }
}

///|
fn s6_tri_mesh(engine : EngineContext) -> Mesh {
  create_mesh_from_data(
    engine,
    "s6-tri",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
  )
}

///|
fn s6_mat(tx : Double, ty : Double, tz : Double) -> @math.Mat4 {
  let m = @math.create_identity_mat4()
  m[12] = tx
  m[13] = ty
  m[14] = tz
  m
}

///|
test "thin API guards, add growth, remove and colors" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let mesh = s6_tri_mesh(engine)
  set_thin_instance_count(mesh, 3)
  set_thin_instance_matrix(mesh, 0, s6_mat(1.0, 0.0, 0.0))
  remove_thin_instance(mesh, 0)
  flush_thin_instances(mesh)
  set_thin_instance_colors(mesh, [1.0, 1.0, 1.0, 1.0])
  set_thin_instance_color(mesh, 0, 1.0, 0.0, 0.0, 1.0)
  assert_true(mesh.thin_instances is None)
  assert_true(
    s6_raises(
      () => enable_thin_instance_dynamic_draw_count(mesh),
      "requires mesh.thinInstances",
    ),
  )
  assert_true(
    s6_raises(
      () => enable_thin_instance_world_bounds(mesh),
      "requires mesh.thinInstances",
    ),
  )
  // Upstream is a no-op when the mesh has no thin-instance pool.
  set_thin_instance_draw_count(mesh, 1)
  assert_true(mesh.thin_instances is None)

  // add_thin_instance without prior state allocates capacity 16.
  assert_eq(try! add_thin_instance(mesh, s6_mat(0.0, 0.0, 0.0)), 0)
  let ti0 = mesh.thin_instances.unwrap()
  assert_eq(ti0.count, 1)
  assert_eq(ti0.capacity, 16)
  assert_eq(ti0.version, 1)
  assert_eq(ti0.dirty_max, 1)
  for i in 1..<17 {
    assert_eq(try! add_thin_instance(mesh, s6_mat(i.to_double(), 0.0, 0.0)), i)
  }
  let ti = mesh.thin_instances.unwrap()
  assert_eq(ti.count, 17)
  assert_eq(ti.capacity, 32)

  // set matrix dirty min/max combinations.
  ti.dirty_min = 10
  ti.dirty_max = 10
  set_thin_instance_matrix(mesh, 3, s6_mat(9.0, 0.0, 0.0))
  assert_eq(ti.dirty_min, 3)
  assert_eq(ti.dirty_max, 10)
  ti.dirty_min = 2
  ti.dirty_max = 30
  set_thin_instance_matrix(mesh, 20, s6_mat(8.0, 0.0, 0.0))
  assert_eq(ti.dirty_min, 2)
  assert_eq(ti.dirty_max, 30)
  ti.dirty_min = 4
  ti.dirty_max = 0
  set_thin_instance_matrix(mesh, 5, s6_mat(7.0, 0.0, 0.0))
  assert_eq(ti.dirty_min, 4)
  assert_eq(ti.dirty_max, 6)

  // remove middle swaps last into slot; remove last leaves slots.
  remove_thin_instance(mesh, 1)
  assert_eq(ti.count, 16)
  remove_thin_instance(mesh, 15)
  assert_eq(ti.count, 15)

  // Colors and per-instance color dirty ranges.
  set_thin_instance_color(mesh, 0, 1.0, 0.0, 0.0, 1.0)
  set_thin_instance_colors(mesh, FixedArray::make(15 * 4, 1.0))
  set_thin_instance_color(mesh, 0, 0.25, 0.5, 0.75, 1.0)
  assert_eq(ti.dirty_color_min, 0)
  assert_eq(ti.dirty_color_max, 15)
  ti.dirty_color_min = 5
  set_thin_instance_color(mesh, 6, 1.0, 1.0, 0.0, 1.0)
  assert_eq(ti.dirty_color_min, 5)
  assert_eq(ti.dirty_color_max, 15)
  ti.dirty_color_max = 2
  set_thin_instance_color(mesh, 1, 0.0, 1.0, 0.0, 1.0)
  assert_eq(ti.dirty_color_max, 2)
  ti.dirty_color_min = 4
  ti.dirty_color_max = 0
  set_thin_instance_color(mesh, 1, 0.0, 0.0, 1.0, 1.0)
  assert_eq(ti.dirty_color_min, 1)
  assert_eq(ti.dirty_color_max, 2)

  // enable flags idempotent.
  enable_thin_instance_dynamic_draw_count(mesh)
  assert_eq(ti.draw_args_instance_count, Some(-1))
  enable_thin_instance_dynamic_draw_count(mesh)
  enable_thin_instance_world_bounds(mesh)
  assert_true(mesh.expand_thin_world_bounds)

  // remove / set_color no-color branches.
  set_thin_instance_colors(mesh, FixedArray::make(15 * 4, 1.0))
  ti.colors = None
  set_thin_instance_color(mesh, 0, 1.0, 1.0, 1.0, 1.0)
  remove_thin_instance(mesh, 0)
  assert_eq(ti.count, 14)
}

///|
test "thin GPU sync, indirect args and retirement" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let mesh = s6_tri_mesh(engine)
  try! set_thin_instances(mesh, FixedArray::make(2 * 16, 0.0), 2)
  let ti = mesh.thin_instances.unwrap()
  for i in 0..<2 {
    let m = s6_mat(i.to_double(), 0.0, 0.0)
    for j in 0..<16 {
      ti.matrices[i * 16 + j] = m[j]
    }
  }

  // No colors: has_color false, then has_color true with colors None.
  sync_thin_instance_gpu_data(engine, ti, false)
  assert_true(ti.gpu_buffer is Some(_))
  assert_true(ti.color_gpu_buffer is None)
  assert_eq(ti.gpu_version, ti.version)
  let log1 = mock.log()
  assert_true(log1.contains("write_buffer("))
  // Same version again: no extra write.
  sync_thin_instance_gpu_data(engine, ti, true)
  assert_true(ti.color_gpu_buffer is None)

  // set_thin_instance_matrix marks dirty and writes only the dirty range.
  set_thin_instance_matrix(mesh, 1, s6_mat(5.0, 0.0, 0.0))
  sync_thin_instance_gpu_data(engine, ti, false)
  assert_eq(ti.dirty_min, ti.count)
  assert_eq(ti.dirty_max, 0)

  // Colors create buffer; second sync no-op; grow count recreates both buffers.
  let colors = FixedArray::make(2 * 4, 1.0)
  colors[0] = 0.5
  set_thin_instance_colors(mesh, colors)
  sync_thin_instance_gpu_data(engine, ti, true)
  assert_true(ti.color_gpu_buffer is Some(_))
  assert_eq(ti.color_gpu_version, ti.color_version)
  sync_thin_instance_gpu_data(engine, ti, true)
  try! set_thin_instances(mesh, FixedArray::make(4 * 16, 0.0), 4)
  set_thin_instance_colors(mesh, FixedArray::make(4 * 4, 1.0))
  sync_thin_instance_gpu_data(engine, ti, true)
  assert_true(ti.gpu_buffer.unwrap().size() >= 4L * 64L)
  flush_gpu_retirements(engine)
  assert_true(mock.log().contains("buffer_destroy|"))

  // Draw args: first create/write, unchanged no write, changed writes, all-zero invariants.
  ti.draw_args_buffer = None
  ti.draw_args_data = None
  let args_buf = sync_thin_instance_draw_args(engine, ti, mesh)
  assert_true(ti.draw_args_data is Some(_))
  assert_true(args_buf.size() == 20L)
  let before = mock.log().split("queue_write_buffer").count()
  let _ = sync_thin_instance_draw_args(engine, ti, mesh)
  assert_eq(mock.log().split("queue_write_buffer").count(), before)
  let args = ti.draw_args_data.unwrap()
  args[2] = 3
  let _ = sync_thin_instance_draw_args(engine, ti, mesh)
  assert_eq(args[2], 0)

  // sync_thin_instance_for_draw branches.
  ti.draw_args_buffer = None
  ti.draw_args_instance_count = None
  assert_true(sync_thin_instance_for_draw(engine, ti, false, mesh) is None)
  assert_eq(ti.draw_args_instance_count, Some(4))
  assert_true(sync_thin_instance_for_draw(engine, ti, false, mesh) is None)
  set_thin_instance_count(mesh, 3)
  assert_true(sync_thin_instance_for_draw(engine, ti, false, mesh) is Some(_))
  assert_true(ti.draw_args_buffer is Some(_))
  enable_thin_instance_dynamic_draw_count(mesh)
  assert_true(sync_thin_instance_for_draw(engine, ti, false, mesh) is Some(_))

  // Fixed-pool draw count errors and success.
  let fresh = s6_tri_mesh(engine)
  try! set_thin_instances(fresh, FixedArray::make(2 * 16, 0.0), 2)
  let fti = fresh.thin_instances.unwrap()
  assert_true(
    s6_raises(
      () => set_thin_instance_draw_count(fresh, -1),
      "between 0 and capacity 2",
    ),
  )
  assert_true(
    s6_raises(
      () => set_thin_instance_draw_count(fresh, 3),
      "between 0 and capacity 2",
    ),
  )
  assert_true(
    s6_raises(
      () => set_thin_instance_draw_count(fresh, 1),
      "fully synchronized",
    ),
  )
  sync_thin_instance_gpu_data(engine, fti, false)
  set_thin_instance_draw_count(fresh, 2)
  set_thin_instance_draw_count(fresh, 1)
  assert_eq(fti.count, 1)
  assert_eq(fti.gpu_version, fti.version)
  set_thin_instance_colors(fresh, FixedArray::make(2 * 4, 1.0))
  assert_true(
    s6_raises(
      () => set_thin_instance_draw_count(fresh, 0),
      "fully synchronized",
    ),
  )
  sync_thin_instance_gpu_data(engine, fti, true)
  set_thin_instance_draw_count(fresh, 0)
  assert_eq(fti.count, 0)

  // Version changes with empty dirty ranges (count 0) and dirty_max > count.
  let z = s6_tri_mesh(engine)
  try! set_thin_instances(z, FixedArray::make(0, 0.0), 0)
  let zti = z.thin_instances.unwrap()
  set_thin_instance_colors(z, FixedArray::make(0, 0.0))
  sync_thin_instance_gpu_data(engine, zti, true)
  ti.dirty_min = 0
  ti.dirty_max = 99
  set_thin_instance_count(mesh, 4)
  sync_thin_instance_gpu_data(engine, ti, false)
  assert_eq(ti.dirty_max, 0)

  // Release with buffers retires once; empty release is a no-op.
  drain_gpu_retirements(engine)
  let empty = s6_tri_mesh(engine)
  empty.thin_instances = Some(
    new_thin_instance_data(FixedArray::make(0, 0.0), 0, 0),
  )
  empty.thin_instances.unwrap().release_gpu(engine)
  fti.release_gpu(engine)
  drain_gpu_retirements(engine)
}

///|
test "thin world bounds accumulation branches" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let mesh = s6_tri_mesh(engine)
  // Bounds are populated by create_mesh_from_data.
  assert_true(mesh.bound_min is Some(_))
  assert_true(mesh.bound_max is Some(_))
  let min0 : @math.Vec3Tuple = (10.0, 10.0, 10.0)
  let max0 : @math.Vec3Tuple = (-10.0, -10.0, -10.0)
  let b = expand_mesh_world_bounds(mesh, min0, max0).unwrap()
  assert_true(b.0.0 < 10.0 && b.1.0 > -10.0)

  // Missing bounds return None.
  let saved_min = mesh.bound_min
  mesh.bound_min = None
  assert_true(expand_mesh_world_bounds(mesh, min0, max0) is None)
  mesh.bound_min = saved_min
  let saved_max = mesh.bound_max
  mesh.bound_max = None
  assert_true(expand_mesh_world_bounds(mesh, min0, max0) is None)
  mesh.bound_max = saved_max

  // Thin instances with expand flag: identity instance included, zero-linear skipped.
  let mats = FixedArray::make(2 * 16, 0.0)
  let m0 = s6_mat(2.0, 0.0, 0.0)
  for i in 0..<16 {
    mats[i] = m0[i]
  }
  try! set_thin_instances(mesh, mats, 2)
  let ti = mesh.thin_instances.unwrap()
  // Second matrix is all zero: skipped by linear_size check.
  enable_thin_instance_world_bounds(mesh)
  let b2 = expand_mesh_world_bounds(
    mesh,
    (10.0, 10.0, 10.0),
    (-10.0, -10.0, -10.0),
  ).unwrap()
  assert_true(b2.0.0 < 9.0 && b2.1.0 > -5.0)

  // Expand false applies base world matrix only.
  mesh.expand_thin_world_bounds = false
  let b3 = expand_mesh_world_bounds(mesh, min0, max0).unwrap()
  assert_true(b3.0.0 < 10.0)

  // Wide existing bounds take neither low nor high update branches.
  let bwide = expand_mesh_world_bounds(
    mesh,
    (-100.0, -100.0, -100.0),
    (100.0, 100.0, 100.0),
  ).unwrap()
  assert_eq(bwide.0.0, -100.0)
  assert_eq(bwide.1.0, 100.0)

  // count larger than matrix array uses min_i32; negative scale uses abs.
  ti.count = 10
  ti.matrices = m0
  mesh.expand_thin_world_bounds = true
  let neg = s6_mat(-1.0, -1.0, -1.0)
  for i in 0..<16 {
    ti.matrices[i] = neg[i]
  }
  let b4 = expand_mesh_world_bounds(mesh, min0, max0).unwrap()
  assert_true(b4.0.0 < 10.0 && b4.1.0 < 10.0 && b4.0.2 < 10.0)
  // count below matrix length exercises the other min_i32 arm.
  ti.count = 1
  ti.matrices = FixedArray::make(32, 0.0)
  for i in 0..<16 {
    ti.matrices[i] = neg[i]
  }
  let b5 = expand_mesh_world_bounds(mesh, min0, max0).unwrap()
  assert_true(b5.0.0 < 10.0)
}
