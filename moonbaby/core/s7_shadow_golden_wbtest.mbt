// Consumption tests for the pinned S7 shadow config/matrix/UBO goldens.

///|
fn shg_find(id : String) -> @material.ShadowGolden {
  for g in @material.shadow_goldens {
    if g.id == id {
      return g
    }
  }
  abort("missing shadow golden: " + id)
}

///|
fn shg_near(
  actual : Double,
  expected : Double,
  tol : Double,
  label : String,
) -> Unit {
  if (actual - expected).abs() > tol {
    abort(label + ": " + actual.to_string() + " != " + expected.to_string())
  }
}

///|
fn shg_f32(v : Double) -> Double {
  @float.Float::from_double(v).to_double()
}

///|
fn shg_check_params_ubo(id : String, bias : Double, scale : Double) -> Unit {
  let g = shg_find(id)
  let expected = [bias, 0.0, scale, 0.0, 0.0, 1.0, 0.0, 0.0]
  if g.numbers.length() != 8 {
    abort(id + ": expected 8 numbers")
  }
  for i, v in expected {
    shg_near(g.numbers[i], shg_f32(v), 1.0e-6, id + "[" + i.to_string() + "]")
  }
}

///|
fn shg_check_receiver_ubo(
  id : String,
  depth0 : Double,
  depth1 : Double,
  info : Array[Double],
) -> Unit {
  let g = shg_find(id)
  if g.numbers.length() != 24 {
    abort(id + ": expected 24 numbers")
  }
  for i in 0..<16 {
    shg_near(g.numbers[i], 0.0, 0.0, id + ".matrix[" + i.to_string() + "]")
  }
  shg_near(g.numbers[16], shg_f32(depth0), 1.0e-6, id + ".depth0")
  shg_near(g.numbers[17], shg_f32(depth1), 1.0e-6, id + ".depth1")
  shg_near(g.numbers[18], 0.0, 0.0, id + ".pad0")
  shg_near(g.numbers[19], 0.0, 0.0, id + ".pad1")
  for i, v in info {
    shg_near(
      g.numbers[20 + i],
      shg_f32(v),
      1.0e-6,
      id + ".info[" + i.to_string() + "]",
    )
  }
}

///|
fn shg_check_array(
  actual : FixedArray[Double],
  golden : FixedArray[Double],
  offset : Int32,
  tol : Double,
  label : String,
) -> Unit {
  if offset + actual.length() > golden.length() {
    abort(label + ": golden too short")
  }
  for i, v in actual {
    shg_near(v, golden[offset + i], tol, label + "[" + i.to_string() + "]")
  }
}

///|
test "shadow config defaults, UBO layouts and blur WGSL match pinned goldens" {
  let mock = @mock.MockBackend::new()
  let engine = s6_engine(mock)
  let d = create_directional_light({ x: 0.45, y: -1.0, z: 0.35, })
  d.position().set(-4.5, 10.0, -3.5)
  let sp = create_spot_light(
    { x: 0.0, y: 3.2, z: 0.0, },
    { x: 0.0, y: -1.0, z: 0.0, },
    1.05,
    2.0,
  )
  sp.set_range(12.0)
  let pl = create_point_light({ x: 0.0, y: 1.5, z: 0.0, })
  pl.set_range(10.0)

  // ESM default factory.
  let esm = create_esm_directional_shadow_generator(engine, d)
  let eg = shg_find("esm_default").numbers
  assert_eq(eg.length(), 11)
  assert_eq(esm.map_size, eg[0].to_int())
  assert_eq(esm.depth_scale, eg[1])
  assert_eq(esm.bias, eg[2])
  assert_eq(esm.blur_kernel, eg[3])
  assert_eq(esm.blur_scale, eg[4])
  assert_eq(esm.darkness, eg[5])
  assert_eq(esm.frustum_edge_falloff, eg[6])
  assert_eq(esm.ortho_min_z, eg[7])
  assert_eq(esm.ortho_max_z, eg[8])
  assert_eq(esm.depth_values[0], eg[9])
  assert_eq(esm.depth_values[1], eg[10])
  shg_check_params_ubo("esm_params_ubo", esm.bias, esm.depth_scale)
  shg_check_receiver_ubo(
    "esm_receiver_ubo",
    esm.depth_values[0],
    esm.depth_values[1],
    [
      esm.shadows_info[0],
      esm.shadows_info[1],
      esm.shadows_info[2],
      esm.shadows_info[3],
    ],
  )
  assert_eq(shadow_blur_fragment_wgsl(1.0), shg_find("esm_blur_kernel1").text)
  assert_eq(shadow_blur_fragment_wgsl(5.0), shg_find("esm_blur_kernel5").text)

  // PCF directional default.
  let pcf_d = create_pcf_directional_shadow_generator(engine, d)
  let pg = shg_find("pcf_directional_default").numbers
  assert_eq(pg.length(), 11)
  assert_eq(pcf_d.map_size, pg[0].to_int())
  assert_eq(pcf_d.bias, pg[1])
  assert_eq(pcf_d.darkness, pg[2])
  assert_eq(pcf_d.ortho_min_z, pg[3])
  assert_eq(pcf_d.ortho_max_z, pg[4])
  for i in 0..<4 {
    assert_eq(pcf_d.shadows_info[i], pg[5 + i])
  }
  assert_eq(pcf_d.depth_values[0], pg[9])
  assert_eq(pcf_d.depth_values[1], pg[10])
  shg_check_params_ubo(
    "pcf_directional_params_ubo",
    pcf_d.bias,
    1.0 / pcf_d.map_size.to_double(),
  )
  shg_check_receiver_ubo(
    "pcf_directional_receiver_ubo",
    pcf_d.depth_values[0],
    pcf_d.depth_values[1],
    [
      pcf_d.shadows_info[0],
      pcf_d.shadows_info[1],
      pcf_d.shadows_info[2],
      pcf_d.shadows_info[3],
    ],
  )

  // PCF spotlight default.
  let pcf_s = create_pcf_spotlight_shadow_generator(engine, sp)
  let sg = shg_find("pcf_spot_default").numbers
  assert_eq(sg.length(), 9)
  assert_eq(pcf_s.map_size, sg[0].to_int())
  assert_eq(pcf_s.bias, sg[1])
  assert_eq(pcf_s.darkness, sg[2])
  for i in 0..<4 {
    assert_eq(pcf_s.shadows_info[i], sg[3 + i])
  }
  assert_eq(pcf_s.depth_values[0], sg[7])
  assert_eq(pcf_s.depth_values[1], sg[8])
  shg_check_params_ubo(
    "pcf_spot_params_ubo",
    pcf_s.bias,
    1.0 / pcf_s.map_size.to_double(),
  )
  let (sv, svp) = shadow_compute_spot_matrix(Light::Spot(sp), 1.0, 12.0)
  shg_check_array(sv, shg_find("spot_view").numbers, 0, 1.0e-5, "spot_view")
  shg_check_array(
    svp,
    shg_find("spot_matrix").numbers,
    0,
    1.0e-5,
    "spot_matrix",
  )

  // PCF point default.
  let pcf_p = create_pcf_point_light_shadow_generator(engine, pl)
  let og = shg_find("pcf_point_default").numbers
  assert_eq(og.length(), 9)
  assert_eq(pcf_p.map_size, og[0].to_int())
  assert_eq(pcf_p.bias, og[1])
  assert_eq(pcf_p.darkness, og[2])
  for i in 0..<4 {
    assert_eq(pcf_p.shadows_info[i], og[3 + i])
  }
  shg_near(pcf_p.depth_values[0], og[7], 1.0e-6, "pcf_point.depth0")
  shg_near(pcf_p.depth_values[1], og[8], 1.0e-6, "pcf_point.depth1")
  shg_check_params_ubo(
    "pcf_point_params_ubo",
    pcf_p.bias,
    1.0 / pcf_p.map_size.to_double(),
  )
  shg_check_receiver_ubo(
    "pcf_point_receiver_ubo",
    pcf_p.depth_values[0],
    pcf_p.depth_values[1],
    [
      pcf_p.shadows_info[0],
      pcf_p.shadows_info[1],
      pcf_p.shadows_info[2],
      pcf_p.shadows_info[3],
    ],
  )
  let kernel = pcf_p.filtering_quality.kernel_size().to_double()
  let focal = (pcf_p.map_size.to_double() - (kernel + 1.0)) /
    pcf_p.map_size.to_double()
  let (lm, views, projs) = shadow_write_omni_matrices(
    Light::Point(pl),
    1.0,
    10.0,
    focal,
  )
  let omni = shg_find("omni_matrices").numbers
  assert_eq(omni.length(), 208)
  shg_check_array(lm, omni, 0, 1.0e-5, "omni.lightMatrix")
  shg_check_array(views, omni, 16, 1.0e-5, "omni.faceViews")
  shg_check_array(projs, omni, 16 + 96, 1.0e-5, "omni.faceProjs")

  // Directional light view + caster fit.
  let dv = shadow_light_view(Light::Directional(d))
  shg_check_array(
    dv,
    shg_find("dir_light_view").numbers,
    0,
    1.0e-5,
    "dir_light_view",
  )
  let box = create_box(engine)
  let (fv, fvp) = shadow_compute_directional_matrix(
    Light::Directional(d),
    [box],
    1.0,
    10000.0,
  )
  shg_check_array(
    fv,
    shg_find("dir_fit_view").numbers,
    0,
    1.0e-5,
    "dir_fit_view",
  )
  shg_check_array(
    fvp,
    shg_find("dir_fit_viewproj").numbers,
    0,
    1.0e-5,
    "dir_fit_viewproj",
  )
  dispose_shadow_generator(esm)
  dispose_shadow_generator(pcf_d)
  dispose_shadow_generator(pcf_s)
  dispose_shadow_generator(pcf_p)
}

///|
test "all core shadow goldens are consumed by this package" {
  let core_ids = [
    "esm_default", "esm_params_ubo", "esm_receiver_ubo", "esm_blur_kernel1", "esm_blur_kernel5",
    "pcf_directional_default", "pcf_directional_params_ubo", "pcf_directional_receiver_ubo",
    "pcf_spot_default", "pcf_spot_params_ubo", "spot_matrix", "spot_view", "pcf_point_default",
    "pcf_point_params_ubo", "pcf_point_receiver_ubo", "omni_matrices", "dir_light_view",
    "dir_fit_viewproj", "dir_fit_view",
  ]
  let count = Ref::{ val: 0, }
  for g in @material.shadow_goldens {
    if core_ids.contains(g.id) {
      count.val = count.val + 1
    }
  }
  assert_eq(count.val, core_ids.length())
}
