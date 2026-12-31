// Consumption of pinned upstream S8 deformable shadow bounds goldens.

///|

///|
fn sb_arr(j : Json) -> Array[Json] {
  match j {
    Json::Array(a) => a
    _ => abort("expected array")
  }
}

///|
fn sb_field(j : Json, k : String) -> Json {
  match j {
    Json::Object(m) => m.get(k).unwrap_or(@json.null)
    _ => @json.null
  }
}

///|
fn sb_nums(j : Json) -> FixedArray[Double] {
  let items = sb_arr(j)
  let out = FixedArray::make(items.length(), 0.0)
  for i, item in items {
    out[i] = match item {
      Json::Number(n, ..) => animation_f32(n)
      _ => abort("expected number")
    }
  }
  out
}

///|
fn sb_int(j : Json) -> Int32 {
  match j {
    Json::Number(n, ..) => n.to_int()
    _ => abort("expected int")
  }
}

///|
fn sb_bool(j : Json) -> Bool {
  match j {
    Json::True => true
    Json::False => false
    _ => false
  }
}

///|
test "S8 dynamic morph/skeleton shadow bounds match upstream bounds, version and change flags" {
  let ids = [
    "s8_bounds_morph_only", "s8_bounds_skeleton_only", "s8_bounds_morph_then_skeleton",
    "s8_bounds_fallback_no_providers", "s8_bounds_unused_bone_excluded",
  ]
  let consumed : Array[String] = []
  for id in ids {
    let mut golden : @material.ShadowGolden? = None
    for entry in @material.shadow_goldens {
      if entry.id == id {
        golden = Some(entry)
      }
    }
    let g = golden.unwrap()
    consumed.push(g.id)
    let input = try! @json.parse(g.text)
    let positions = sb_nums(sb_field(input, "positions"))
    let bmin_arr = sb_nums(sb_field(input, "boundMin"))
    let bmax_arr = sb_nums(sb_field(input, "boundMax"))
    let pair = ag_engine_mock()
    let engine = pair.0
    let normals = FixedArray::make(positions.length(), 0.0)
    for i in 0..<normals.length() {
      normals[i] = if i % 3 == 1 { 1.0 } else { 0.0 }
    }
    let indices = FixedArray::make(6, 0)
    for i in 0..<6 {
      indices[i] = i
    }
    let mesh = create_mesh_from_data(engine, id, positions, normals, indices)
    mesh.bound_min = Some((bmin_arr[0], bmin_arr[1], bmin_arr[2]))
    mesh.bound_max = Some((bmax_arr[0], bmax_arr[1], bmax_arr[2]))
    let morph_shadows = sb_bool(sb_field(input, "morphShadows"))
    let skel_shadows = sb_bool(sb_field(input, "skeletonShadows"))

    let mut mt : MorphTargetData? = None
    match sb_field(input, "morph") {
      Json::Object(mm) => {
        let tlist = sb_arr(mm.get("targets").unwrap())
        let geoms : Array[MorphTargetGeometry] = []
        for tj in tlist {
          geoms.push({
            positions: sb_nums(sb_field(tj, "positions")),
            normals: None,
          })
        }
        let m = create_morph_targets(
          engine,
          geoms,
          positions.length() / 3,
          Some(sb_nums(mm.get("weights").unwrap())),
        )
        adopt_mesh_morph_targets(mesh, m)
        mt = Some(m)
      }
      _ => ()
    }
    let mut sk : SkeletonData? = None
    match sb_field(input, "skeleton") {
      Json::Object(sm) => {
        let bc = sb_int(sm.get("boneCount").unwrap())
        let jarr = sb_nums(sm.get("joints").unwrap())
        let joints = FixedArray::make(jarr.length(), 0)
        for i, v in jarr {
          joints[i] = v.to_int()
        }
        let s = create_skeleton_data(
          engine,
          joints,
          sb_nums(sm.get("weights").unwrap()),
          bc,
          sb_nums(sm.get("boneMatrices").unwrap()),
          None,
          None,
        )
        try! adopt_mesh_skeleton(mesh, s)
        sk = Some(s)
      }
      _ => ()
    }

    let steps = sb_arr(sb_field(input, "steps"))
    let mut prev_min = (0.0, 0.0, 0.0)
    let mut prev_max = (0.0, 0.0, 0.0)
    let mut prev_exp_ver = 0.0
    let mut prev_actual_version = shadow_caster_version_with_deform(
      [mesh],
      morph_shadows,
      skel_shadows,
    )
    for si in 0..<steps.length() {
      let st = steps[si]
      let mut inputs_changed = false
      match sb_field(st, "weights") {
        Json::Array(_) =>
          match mt {
            Some(m) => {
              let next_weights = sb_nums(sb_field(st, "weights"))
              for i in 0..<next_weights.length() {
                if i >= m.weights.length() || m.weights[i] != next_weights[i] {
                  inputs_changed = true
                }
              }
              try! set_morph_target_weights(engine, m, next_weights)
            }
            None => ()
          }
        _ => ()
      }
      match sb_field(st, "boneEdits") {
        Json::Array(edits) =>
          match sk {
            Some(s) => {
              let mut bone_changed = false
              for ej in edits {
                let ea = sb_arr(ej)
                let idx = sb_int(ea[0])
                let next = animation_f32(
                  match ea[1] {
                    Json::Number(n, ..) => n
                    _ => 0.0
                  },
                )
                if s.bone_matrices[idx] != next {
                  s.bone_matrices[idx] = next
                  bone_changed = true
                }
              }
              if bone_changed {
                inputs_changed = true
                // Same mutation path as AnimationController::update_skeletons:
                // dirty only when a Float32 bone-matrix element actually changed.
                s.mark_dirty()
                mesh.mark_deformation_changed()
              }
            }
            None => ()
          }
        _ => ()
      }
      let (mn, mx) = shadow_local_bounds_expanded(
        mesh, morph_shadows, skel_shadows,
      )
      let off = si * 8
      let expected_bounds = FixedArray::make(6, 0.0)
      for k in 0..<6 {
        expected_bounds[k] = g.numbers[off + k]
      }
      let actual_bounds = FixedArray::make(6, 0.0)
      actual_bounds[0] = mn.0
      actual_bounds[1] = mn.1
      actual_bounds[2] = mn.2
      actual_bounds[3] = mx.0
      actual_bounds[4] = mx.1
      actual_bounds[5] = mx.2
      ag_exact_list(
        actual_bounds,
        expected_bounds,
        id + " bounds step " + si.to_string(),
      )
      let changed_now = si == 0 ||
        mn.0 != prev_min.0 ||
        mn.1 != prev_min.1 ||
        mn.2 != prev_min.2 ||
        mx.0 != prev_max.0 ||
        mx.1 != prev_max.1 ||
        mx.2 != prev_max.2
      if si > 0 {
        assert_eq(
          changed_now,
          g.numbers[off + 7] == 1.0,
          msg="bounds changed flag matches upstream",
        )
      }
      // Upstream proxy version delta increases iff bounds changed; our caster
      // version is likewise driven by bounds/deformation dirty versions.
      let exp_ver = g.numbers[off + 6]
      let actual_version = shadow_caster_version_with_deform(
        [mesh],
        morph_shadows,
        skel_shadows,
      )
      if si > 0 {
        let delta = exp_ver - prev_exp_ver
        assert_eq(
          delta,
          if changed_now {
            1.0
          } else {
            0.0
          },
          msg="upstream version delta matches changed flag",
        )
        // Independently verify the real MoonBit invalidation path (not a manual
        // version increment): actual setters/dirty calls above drive this value.
        if id == "s8_bounds_unused_bone_excluded" {
          // Upstream's bounds-only proxy does not change its version for an
          // unused-bone edit. MoonBaby's pre-existing deformation-version
          // contract also tracks the actual matrix change, so it is allowed to
          // refit conservatively even though the computed bounds are unchanged.
          assert_true(actual_version > prev_actual_version)
        } else if inputs_changed {
          assert_true(actual_version > prev_actual_version)
        } else {
          assert_eq(actual_version, prev_actual_version)
        }
      }
      prev_actual_version = actual_version
      prev_exp_ver = exp_ver
      prev_min = mn
      prev_max = mx
    }
    dispose_mesh_gpu(mesh)
    flush_gpu_retirements(engine)
  }
  // Fail-closed completeness: every s8_bounds_* golden consumed once.
  let mut total = 0
  for entry in @material.shadow_goldens {
    if entry.id.has_prefix("s8_bounds_") {
      total += 1
      assert_eq(consumed.filter(fn(c) { c == entry.id }).length(), 1)
    }
  }
  assert_eq(consumed.length(), total)
}
