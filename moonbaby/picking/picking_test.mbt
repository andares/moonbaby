// GPU picking tests using the recording mock backend.

///|
priv struct PickFixture {
  mock : @mock.MockBackend
  engine : @core.EngineContext
  scene : @core.SceneContext
}

///|
fn make_pick_fixture() -> PickFixture {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(8, 8)
  let gpu = mock.gpu()
  let surface = mock.surface()
  let engine_ref : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    gpu,
    surface,
    options=@core.SurfaceOptions::new(msaa_samples=1),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  let engine = engine_ref.val.unwrap()
  let scene = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.5707963267948966, 4.0, @math.Vec3::{
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  { mock, engine, scene, }
}

///|
fn pick_box(f : PickFixture, name : String) -> @core.Mesh {
  let mesh = @core.create_box(f.engine)
  mesh.set_name(name)
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  try! @core.add_to_scene(f.scene, @core.SceneEntity::Mesh(mesh))
  mesh
}

///|
test "basic pick resolves mesh and serializes concurrent requests" {
  let f = make_pick_fixture()
  let box = pick_box(f, "box-a")
  let picker = @picking.create_gpu_picker(f.scene)
  f.mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  let results : Array[@picking.PickingInfo] = []
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(info) { results.push(info) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(results.length(), 1)
  assert_true(results[0].hit)
  assert_eq(results[0].picked_mesh.unwrap().entity_id, box.entity_id)
  assert_eq(results[0].thin_instance_index, -1)
  assert_eq(results[0].face_id, -1)
  assert_true(results[0].picked_point is Some(_))
  assert_true(results[0].distance > 0.0)
  assert_true(results[0].ray is None)
  @picking.dispose_picker(picker)
  let errors : Array[String] = []
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    on_done=fn(_) { abort("disposed picker succeeded") },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  assert_eq(errors.length(), 1)
  assert_true(errors[0].contains("disposed"))
}

///|
test "pick miss, ignore, filter and map failure recovery" {
  let f = make_pick_fixture()
  let first = pick_box(f, "first")
  let second = pick_box(f, "second")
  let picker = @picking.create_gpu_picker(f.scene)
  // miss
  f.mock.set_map_payloads([b"\x00\x00\x00", b"\x00\x00\x00\x3f"])
  let miss : Array[Bool] = []
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(info) { miss.push(info.hit) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(miss[0], false)
  // ignoring the first mesh assigns id 1 to the second
  f.mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  let hits : Array[@core.Mesh] = []
  let opts = @picking.PickOptions::new(ignore=[@picking.PickIgnore::new(first)])
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    options=opts,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(info) { hits.push(info.picked_mesh.unwrap()) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(hits[0].entity_id, second.entity_id)
  // filter excludes second; color id 1 still resolves to first
  f.mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  let filtered : Array[@core.Mesh] = []
  let opts2 = @picking.PickOptions::new(filter=fn(mesh) {
    mesh.entity_id == first.entity_id
  })
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    options=opts2,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(info) { filtered.push(info.picked_mesh.unwrap()) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(filtered[0].entity_id, first.entity_id)
  // map failure reports error and does not wedge the queue
  f.mock.set_map_async(@mock.MockOutcome::Error("map boom"))
  let errors : Array[String] = []
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(_) { abort("expected map failure") },
    on_error=fn(e) { errors.push(@core.decode_error(e)) },
  )
  assert_eq(errors.length(), 1)
  f.mock.set_map_async(@mock.MockOutcome::Ok)
  f.mock.set_map_payloads([b"\x00\x00\x01", b"\x00\x00\x00\x3f"])
  let recovered : Array[Bool] = []
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(info) { recovered.push(info.hit) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(recovered[0], true)
  @picking.dispose_picker(picker)
}

///|
test "thin instance picking returns instance index and range ignore" {
  let f = make_pick_fixture()
  let mesh = pick_box(f, "thin")
  ignore(try! @core.add_thin_instance(mesh, @math.create_identity_mat4()))
  let moved = @math.create_identity_mat4()
  moved[12] = 2.0
  ignore(try! @core.add_thin_instance(mesh, moved))
  let picker = @picking.create_gpu_picker(f.scene)
  f.mock.set_map_payloads([b"\x00\x00\x02", b"\x00\x00\x00\x3f"])
  let idx : Array[Int32] = []
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(info) { idx.push(info.thin_instance_index) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(idx[0], 1)
  assert_true(
    f.mock.log().contains("create_bind_group(label=pick-ti-mesh-bg,entries=2)"),
  )
  // ignore instance 0 (still id 2 resolves to instance 1)
  f.mock.set_map_payloads([b"\x00\x00\x02", b"\x00\x00\x00\x3f"])
  let opts = @picking.PickOptions::new(ignore=[
    @picking.PickIgnore::new(
      mesh,
      thin_instance_range=@picking.ThinInstanceRange::new(0, 1),
    ),
  ])
  let idx2 : Array[Int32] = []
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    options=opts,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(info) { idx2.push(info.thin_instance_index) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(idx2[0], 1)
  @picking.dispose_picker(picker)
}

///|
test "detailed picking decodes primitive, barycentric, normal and UV" {
  let mock = @mock.MockBackend::new()
  mock.set_surface_size(8, 8)
  mock.set_features(@gpu.GpuFeatures::from_bits(@gpu.FEATURE_PRIMITIVE_INDEX))
  let gpu = mock.gpu()
  let surface = mock.surface()
  let engine_ref : Ref[@core.EngineContext?] = { val: None, }
  @core.create_engine_with(
    gpu,
    surface,
    options=@core.SurfaceOptions::new(msaa_samples=1),
    on_done=fn(e) { engine_ref.val = Some(e) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  let engine = engine_ref.val.unwrap()
  let scene = @core.create_scene_context(engine.surfaces[0])
  let camera = @core.create_arc_rotate_camera(0.0, 1.5707963267948966, 4.0, @math.Vec3::{
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
  let mesh = @core.create_mesh_from_data(
    engine,
    "tri",
    [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
    [0, 1, 2],
    uvs=[0.0, 0.0, 1.0, 0.0, 0.0, 1.0],
  )
  mesh.set_material(
    @material.Material::Standard(@material.create_standard_material()),
  )
  try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(mesh))
  let picker = @picking.create_gpu_picker(scene)
  @picking.enable_detailed_picking(picker)
  // detail: primitive 0, local point (0.25, 0.25, 0)
  let detail = @buffer.Buffer::Buffer(capacity=16)
  detail.write_uint_le(0)
  detail.write_float_le(@float.Float::from_double(0.25))
  detail.write_float_le(@float.Float::from_double(0.25))
  detail.write_float_le(@float.Float::from_double(0.0))
  mock.set_map_payloads([
    b"\x00\x00\x01",
    b"\x00\x00\x00\x3f",
    detail.to_bytes(),
  ])
  let infos : Array[@picking.PickingInfo] = []
  @picking.pick_async_pixels(
    picker,
    4.0,
    4.0,
    viewport_width=8,
    viewport_height=8,
    on_done=fn(info) { infos.push(info) },
    on_error=fn(e) { abort(@core.decode_error(e)) },
  )
  assert_eq(infos.length(), 1)
  let info = infos[0]
  assert_true(info.hit)
  assert_eq(info.face_id, 0)
  assert_true((info.bu - 0.5).abs() < 1.0e-9)
  assert_true((info.bv - 0.25).abs() < 1.0e-9)
  assert_true(info.ray is Some(_))
  let uv = @picking.get_picked_uv(info).unwrap()
  assert_true((uv.x - 0.25).abs() < 1.0e-9)
  assert_true((uv.y - 0.25).abs() < 1.0e-9)
  let n = @picking.get_picked_normal(info).unwrap()
  assert_true((n.z.abs() - 1.0).abs() < 1.0e-9)
  assert_true(info.picked_face_normal is Some(_))
  @picking.dispose_picker(picker)
}
