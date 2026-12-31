// Weighted / additive glTF TRS + skeleton mixing (ported from pinned
// src/animation/weighted-gltf-mixer.ts). Per-manager scratch and per-node-array
// target buffers are allocated once and reused on every tick.

///|
pub(all) struct AnimationAdditiveOptions {
  reference_time : Double?
  reference_frame : Double?
}

///|
pub fn enable_animation_blending(manager : AnimationManager) -> Unit {
  manager.gltf_blending = true
  manager.task_category = Some("animation-group")
  manager.task_category_handler = Some((m, delta_ms) => {
    animation_gltf_weighted_update(m, delta_ms)
  })
}

///|
pub fn set_animation_additive(
  group : AnimationGroup,
  options? : AnimationAdditiveOptions,
) -> Unit raise MoonbabyError {
  let opts = options.unwrap_or({ reference_time: None, reference_frame: None, })
  let has_time = match opts.reference_time {
    Some(_) => true
    None => false
  }
  let has_frame = match opts.reference_frame {
    Some(_) => true
    None => false
  }
  if has_time && has_frame {
    raise animation_error(
      "Animation additive reference must specify only one of reference time or reference frame",
    )
  }
  let reference = if has_time {
    opts.reference_time.unwrap()
  } else if has_frame {
    let rate = if group.frame_rate != 0.0 { group.frame_rate } else { 60.0 }
    opts.reference_frame.unwrap() / rate
  } else {
    0.0
  }
  if !reference.is_finite() || reference < 0.0 {
    raise animation_error(
      "Animation additive reference time must be a finite non-negative value",
    )
  }
  group.additive_reference_time = Some(reference)
  match group.owner_manager {
    Some(manager) => enable_animation_blending(manager)
    None => ()
  }
}

///|
priv struct GltfBlendTarget {
  nodes : Array[NodeRest]
  skeletons : Array[SkeletonBinding]
  skeleton_ibms : Array[FixedArray[Double]]
  skeleton_ibm_cache : Array[(SkeletonBinding, FixedArray[Double])]
  has_trs_channel : Array[Bool]
  topo_order : Array[Int32]
  trs : FixedArray[Double]
  local_matrices : FixedArray[Double]
  world_matrices : FixedArray[Double]
  t_weight : FixedArray[Double]
  r_weight : FixedArray[Double]
  s_weight : FixedArray[Double]
  sample : FixedArray[Double]
  reference : FixedArray[Double]
  delta : FixedArray[Double]
  bone_tmp_a : FixedArray[Double]
  bone_tmp_b : FixedArray[Double]
  root_transform : FixedArray[Double]
  uploaded_scratch : Array[SkeletonData]
  mut active : Bool
}

///|
priv struct GltfBlendScratch {
  groups : Array[AnimationGroup]
  targets : Array[GltfBlendTarget]
  weighted_nodes : Array[Array[NodeRest]]
}

///|
fn gltf_blend_scratch_new() -> GltfBlendScratch {
  { groups: [], targets: [], weighted_nodes: [], }
}

///|
fn gltf_blend_slerp(
  trs : FixedArray[Double],
  offset : Int32,
  ax : Double,
  ay : Double,
  az : Double,
  aw : Double,
  bx_in : Double,
  by_in : Double,
  bz_in : Double,
  bw_in : Double,
  t : Double,
) -> Unit {
  let mut bx = bx_in
  let mut by = by_in
  let mut bz = bz_in
  let mut bw = bw_in
  let mut dot = ax * bx + ay * by + az * bz + aw * bw
  if dot < 0.0 {
    bx = -bx
    by = -by
    bz = -bz
    bw = -bw
    dot = -dot
  }
  if dot > 0.9995 {
    trs[offset] = animation_f32(ax + t * (bx - ax))
    trs[offset + 1] = animation_f32(ay + t * (by - ay))
    trs[offset + 2] = animation_f32(az + t * (bz - az))
    trs[offset + 3] = animation_f32(aw + t * (bw - aw))
    gltf_blend_normalize_quat(trs, offset)
    return
  } else {
    let theta = @cmath.acos(dot)
    let sin_theta = @cmath.sin(theta)
    let wa = @cmath.sin((1.0 - t) * theta) / sin_theta
    let wb = @cmath.sin(t * theta) / sin_theta
    trs[offset] = animation_f32(wa * ax + wb * bx)
    trs[offset + 1] = animation_f32(wa * ay + wb * by)
    trs[offset + 2] = animation_f32(wa * az + wb * bz)
    trs[offset + 3] = animation_f32(wa * aw + wb * bw)
  }
}

///|
fn gltf_blend_normalize_quat(trs : FixedArray[Double], offset : Int32) -> Unit {
  let x = trs[offset]
  let y = trs[offset + 1]
  let z = trs[offset + 2]
  let w = trs[offset + 3]
  let len_sq = x * x + y * y + z * z + w * w
  if len_sq > 0.0 {
    let inv = 1.0 / len_sq.sqrt()
    trs[offset] = animation_f32(x * inv)
    trs[offset + 1] = animation_f32(y * inv)
    trs[offset + 2] = animation_f32(z * inv)
    trs[offset + 3] = animation_f32(w * inv)
  }
}

///|
fn gltf_blend_get_target(
  targets : Array[GltfBlendTarget],
  ctrl : AnimationController,
) -> Int32 {
  for i, target in targets {
    if physical_equal(target.nodes, ctrl.nodes) {
      return i
    }
  }
  let count = ctrl.nodes.length()
  let target = GltfBlendTarget::{
    nodes: ctrl.nodes,
    skeletons: [],
    skeleton_ibms: [],
    skeleton_ibm_cache: [],
    has_trs_channel: ctrl.has_trs_channel,
    topo_order: compute_node_topo_order(ctrl.nodes),
    trs: FixedArray::make(count * 12, 0.0),
    local_matrices: FixedArray::make(count * 16, 0.0),
    world_matrices: FixedArray::make(count * 16, 0.0),
    t_weight: FixedArray::make(count, 0.0),
    r_weight: FixedArray::make(count, 0.0),
    s_weight: FixedArray::make(count, 0.0),
    sample: FixedArray::make(4, 0.0),
    reference: FixedArray::make(4, 0.0),
    delta: FixedArray::make(4, 0.0),
    bone_tmp_a: FixedArray::make(16, 0.0),
    bone_tmp_b: FixedArray::make(16, 0.0),
    root_transform: controller_root_transform(),
    uploaded_scratch: [],
    active: false,
  }
  targets.push(target)
  gltf_blend_reset_target(target)
  gltf_blend_merge_skeletons(target, ctrl)
  targets.length() - 1
}

///|
///
/// Merge the active clip's skeleton bindings without duplicating a binding.
/// A weighted target accumulates the union of skeletons used by participating
/// non-stopped clips, never the unfiltered skeleton list.
fn gltf_blend_merge_skeletons(
  target : GltfBlendTarget,
  ctrl : AnimationController,
) -> Unit {
  for binding in ctrl.skeleton_bindings {
    let mut found = false
    for existing in target.skeletons {
      if physical_equal(existing, binding) {
        found = true
        break
      }
    }
    if !found {
      target.skeletons.push(binding)
    }
    // IBM bytes depend only on the binding, so cache them by binding identity
    // instead of recomputing on every weighted tick.
    let mut ibm : FixedArray[Double]? = None
    for entry in target.skeleton_ibm_cache {
      if physical_equal(entry.0, binding) {
        ibm = Some(entry.1)
        break
      }
    }
    match ibm {
      Some(values) => target.skeleton_ibms.push(values)
      None => {
        let values = precompute_binding_ibm(binding)
        target.skeleton_ibm_cache.push((binding, values))
        target.skeleton_ibms.push(values)
      }
    }
  }
}

///|
fn gltf_blend_reset_target(target : GltfBlendTarget) -> Unit {
  target.active = false
  target.t_weight.fill(0.0)
  target.r_weight.fill(0.0)
  target.s_weight.fill(0.0)
  for i, node in target.nodes {
    let off = i * 12
    target.trs[off] = animation_f32(node.tx)
    target.trs[off + 1] = animation_f32(node.ty)
    target.trs[off + 2] = animation_f32(node.tz)
    target.trs[off + 3] = animation_f32(node.rx)
    target.trs[off + 4] = animation_f32(node.ry)
    target.trs[off + 5] = animation_f32(node.rz)
    target.trs[off + 6] = animation_f32(node.rw)
    target.trs[off + 7] = animation_f32(node.sx)
    target.trs[off + 8] = animation_f32(node.sy)
    target.trs[off + 9] = animation_f32(node.sz)
  }
}

///|
fn gltf_blend_channel_masked(
  group : AnimationGroup,
  channel_index : Int32,
  node_idx : Int32,
) -> Bool {
  match group.mask {
    Some(mask) =>
      if mask.disabled || node_idx < 0 {
        false
      } else {
        let name = if channel_index < group.targeted_animations.length() {
          group.targeted_animations[channel_index].target_name.unwrap_or("")
        } else {
          ""
        }
        !animation_group_mask_retains_target(mask, name)
      }
    None => false
  }
}

///|
fn gltf_blend_advance_time(
  group : AnimationGroup,
  ctrl : AnimationController,
  delta_ms : Double,
) -> Double {
  let clip = ctrl.clip
  let start = clip.start_time.unwrap_or(0.0)
  let end_time = start + clip.duration
  if group.is_playing {
    group.current_time = group.current_time +
      delta_ms / 1000.0 * group.speed_ratio
  }
  if clip.duration <= 0.0 {
    group.current_time = start
  } else if group.loop_animation && group.is_playing {
    group.current_time = start + (group.current_time - start) % clip.duration
    if group.current_time < start {
      group.current_time = group.current_time + clip.duration
    }
  } else {
    group.current_time = group.current_time.max(start).min(end_time)
  }
  group.current_time
}

///|
fn gltf_blend_accumulate_group(
  group : AnimationGroup,
  ctrl : AnimationController,
  target : GltfBlendTarget,
  delta_ms : Double,
) -> Unit {
  let t = gltf_blend_advance_time(group, ctrl, delta_ms)
  let weight = group.weight
  target.active = true
  if weight == 0.0 {
    return
  }
  let clip = ctrl.clip
  let sample = target.sample
  for ci, channel in clip.channels {
    let node_idx = channel.node_idx
    if node_idx < 0 ||
      node_idx >= target.nodes.length() ||
      gltf_blend_channel_masked(group, ci, node_idx) {
      continue
    }
    let sampler = clip.samplers[channel.sampler_idx]
    let base = node_idx * 12
    match channel.path {
      AnimationPath::Translation => {
        evaluate_sampler(sampler, t, 3, false, sample, 0)
        if target.t_weight[node_idx] == 0.0 {
          for c = 0; c < 3; c = c + 1 {
            target.trs[base + c] = 0.0
          }
        }
        for c = 0; c < 3; c = c + 1 {
          target.trs[base + c] = animation_f32(
            target.trs[base + c] + sample[c] * weight,
          )
        }
        target.t_weight[node_idx] = animation_f32(
          target.t_weight[node_idx] + weight,
        )
      }
      AnimationPath::Scale => {
        evaluate_sampler(sampler, t, 3, false, sample, 0)
        if target.s_weight[node_idx] == 0.0 {
          for c = 0; c < 3; c = c + 1 {
            target.trs[base + 7 + c] = 0.0
          }
        }
        for c = 0; c < 3; c = c + 1 {
          target.trs[base + 7 + c] = animation_f32(
            target.trs[base + 7 + c] + sample[c] * weight,
          )
        }
        target.s_weight[node_idx] = animation_f32(
          target.s_weight[node_idx] + weight,
        )
      }
      AnimationPath::Rotation => {
        evaluate_sampler(sampler, t, 4, true, sample, 0)
        if target.r_weight[node_idx] == 0.0 {
          for c = 0; c < 4; c = c + 1 {
            target.trs[base + 3 + c] = animation_f32(sample[c])
          }
          target.r_weight[node_idx] = animation_f32(weight)
        } else {
          let accumulated = target.r_weight[node_idx]
          gltf_blend_slerp(
            target.trs,
            base + 3,
            target.trs[base + 3],
            target.trs[base + 4],
            target.trs[base + 5],
            target.trs[base + 6],
            sample[0],
            sample[1],
            sample[2],
            sample[3],
            weight / (accumulated + weight),
          )
          target.r_weight[node_idx] = animation_f32(accumulated + weight)
        }
      }
      AnimationPath::Weights => ()
    }
  }
}

///|
fn gltf_blend_accumulate_additive(
  group : AnimationGroup,
  ctrl : AnimationController,
  target : GltfBlendTarget,
) -> Unit {
  let reference_time = match group.additive_reference_time {
    Some(v) => v
    None => return
  }
  let weight = group.weight
  if weight == 0.0 {
    return
  }
  let clip = ctrl.clip
  let t = group.current_time
  let sample = target.sample
  let reference = target.reference
  let delta = target.delta
  for ci, channel in clip.channels {
    let node_idx = channel.node_idx
    if node_idx < 0 ||
      node_idx >= target.nodes.length() ||
      gltf_blend_channel_masked(group, ci, node_idx) {
      continue
    }
    let base = node_idx * 12
    let sampler = clip.samplers[channel.sampler_idx]
    match channel.path {
      AnimationPath::Translation => {
        evaluate_sampler(sampler, t, 3, false, sample, 0)
        evaluate_sampler(sampler, reference_time, 3, false, reference, 0)
        for c = 0; c < 3; c = c + 1 {
          target.trs[base + c] = animation_f32(
            target.trs[base + c] + (sample[c] - reference[c]) * weight,
          )
        }
      }
      AnimationPath::Scale => {
        evaluate_sampler(sampler, t, 3, false, sample, 0)
        evaluate_sampler(sampler, reference_time, 3, false, reference, 0)
        for c = 0; c < 3; c = c + 1 {
          target.trs[base + 7 + c] = animation_f32(
            target.trs[base + 7 + c] + (sample[c] - reference[c]) * weight,
          )
        }
      }
      AnimationPath::Rotation => {
        evaluate_sampler(sampler, t, 4, true, sample, 0)
        evaluate_sampler(sampler, reference_time, 4, true, reference, 0)
        let ax = -reference[0]
        let ay = -reference[1]
        let az = -reference[2]
        let aw = reference[3]
        delta[0] = aw * sample[0] +
          ax * sample[3] +
          ay * sample[2] -
          az * sample[1]
        delta[1] = aw * sample[1] -
          ax * sample[2] +
          ay * sample[3] +
          az * sample[0]
        delta[2] = aw * sample[2] +
          ax * sample[1] -
          ay * sample[0] +
          az * sample[3]
        delta[3] = aw * sample[3] -
          ax * sample[0] -
          ay * sample[1] -
          az * sample[2]
        gltf_blend_normalize_quat(delta, 0)
        let bx = target.trs[base + 3]
        let by = target.trs[base + 4]
        let bz = target.trs[base + 5]
        let bw = target.trs[base + 6]
        let dx = delta[0]
        let dy = delta[1]
        let dz = delta[2]
        let dw = delta[3]
        gltf_blend_slerp(
          target.trs,
          base + 3,
          bx,
          by,
          bz,
          bw,
          bw * dx + bx * dw + by * dz - bz * dy,
          bw * dy - bx * dz + by * dw + bz * dx,
          bw * dz + bx * dy - by * dx + bz * dw,
          bw * dw - bx * dx - by * dy - bz * dz,
          weight,
        )
      }
      AnimationPath::Weights => ()
    }
  }
}

///|
/// Upstream `uploadTarget`: partial-rotation remainder against rest rotation,
/// world matrix composition from accumulated TRS, bone matrix computation and
/// bone texture upload (does not write plain SceneNode TRS).
fn gltf_blend_upload_target(
  manager : AnimationManager,
  target : GltfBlendTarget,
) -> Unit {
  let _ = manager
  if !target.active {
    return
  }
  for i, node in target.nodes {
    let rw = target.r_weight[i]
    let base = i * 12
    if rw > 0.0 && rw < 1.0 {
      gltf_blend_slerp(
        target.trs,
        base + 3,
        animation_f32(node.rx),
        animation_f32(node.ry),
        animation_f32(node.rz),
        animation_f32(node.rw),
        target.trs[base + 3],
        target.trs[base + 4],
        target.trs[base + 5],
        target.trs[base + 6],
        rw,
      )
    } else if rw > 0.0 {
      gltf_blend_normalize_quat(target.trs, base + 3)
    }
  }
  for idx in target.topo_order {
    let local_off = idx * 16
    let node = target.nodes[idx]
    let base = idx * 12
    match node.matrix {
      Some(matrix) =>
        if !target.has_trs_channel[idx] {
          for c = 0; c < 16; c = c + 1 {
            target.local_matrices[local_off + c] = animation_f32(matrix[c])
          }
        } else {
          gltf_blend_compose_trs_local(target, idx, base)
        }
      None => gltf_blend_compose_trs_local(target, idx, base)
    }
    let parent = node.parent_idx
    if parent >= 0 && parent < target.nodes.length() {
      @math.multiply_mat4_into_buffer(
        target.world_matrices,
        local_off,
        target.world_matrices,
        parent * 16,
        target.local_matrices,
        local_off,
      )
    } else {
      @math.multiply_mat4_into_buffer(
        target.world_matrices,
        local_off,
        target.root_transform,
        0,
        target.local_matrices,
        local_off,
      )
    }
    f32_round_slice(target.world_matrices, local_off, 16)
  }
  let uploaded = target.uploaded_scratch
  uploaded.clear()
  for si, binding in target.skeletons {
    match binding.runtime_skeleton {
      Some(skeleton) => {
        let mut changed = false
        let ibm = target.skeleton_ibms[si]
        for j in 0..<binding.bone_count {
          let joint = if j < binding.joint_nodes.length() {
            binding.joint_nodes[j]
          } else {
            -1
          }
          let dst = j * 16
          if joint >= 0 &&
            joint < target.nodes.length() &&
            dst + 16 <= skeleton.bone_matrices.length() {
            @math.multiply_mat4_into_buffer(
              target.bone_tmp_a,
              0,
              binding.inv_mesh_world,
              0,
              target.world_matrices,
              joint * 16,
            )
            f32_round_slice(target.bone_tmp_a, 0, 16)
            @math.multiply_mat4_into_buffer(
              target.bone_tmp_b,
              0,
              target.bone_tmp_a,
              0,
              ibm,
              j * 16,
            )
            for c in 0..<16 {
              let rounded = animation_f32(target.bone_tmp_b[c])
              if skeleton.bone_matrices[dst + c] != rounded {
                skeleton.bone_matrices[dst + c] = rounded
                changed = true
              }
            }
          }
        }
        // Upstream computes/writes bones each weighted tick, but moonbaby's
        // deformation version is a change signal for shadow refit. Only an
        // actually changed Float32 pose may dirty/upload resources; otherwise
        // a paused or zero-delta weighted group would redraw every frame.
        if changed {
          // Disposed resources still advance the authoritative CPU mirror;
          // `upload_bone_texture` alone suppresses the stale GPU write.
          skeleton.mark_dirty()
          let mut seen = false
          for existing in uploaded {
            if physical_equal(existing, skeleton) {
              seen = true
            }
          }
          if !seen {
            uploaded.push(skeleton)
          }
          match binding.mesh {
            Some(mesh) => mesh.mark_deformation_changed()
            None => ()
          }
        }
      }
      None => ()
    }
  }
  for skeleton in uploaded {
    let _ = skeleton.upload_bone_texture()
  }
  uploaded.clear()
}

///|
fn gltf_blend_compose_trs_local(
  target : GltfBlendTarget,
  idx : Int32,
  base : Int32,
) -> Unit {
  let local_off = idx * 16
  @math.compose_mat4_into_buffer(
    target.local_matrices,
    local_off,
    target.trs[base],
    target.trs[base + 1],
    target.trs[base + 2],
    target.trs[base + 3],
    target.trs[base + 4],
    target.trs[base + 5],
    target.trs[base + 6],
    target.trs[base + 7],
    target.trs[base + 8],
    target.trs[base + 9],
  )
  f32_round_slice(target.local_matrices, local_off, 16)
}

///|
fn gltf_blend_find_target_for_nodes(
  targets : Array[GltfBlendTarget],
  nodes : Array[NodeRest],
) -> Int32 {
  for ti, target in targets {
    if physical_equal(target.nodes, nodes) {
      return ti
    }
  }
  -1
}

///|
fn animation_gltf_weighted_update(
  manager : AnimationManager,
  delta_ms : Double,
) -> Bool raise MoonbabyError {
  let scratch = manager.gltf_blend_scratch
  scratch.groups.clear()
  for group in manager.animation_groups {
    scratch.groups.push(group)
  }
  for target in scratch.targets {
    gltf_blend_reset_target(target)
    // Rebuild the participating skeleton union every tick. Stopped or removed
    // clips must not have their skeletons reset from rest by another clip.
    target.skeletons.clear()
    target.skeleton_ibms.clear()
  }
  scratch.weighted_nodes.clear()
  // First pass: identify node-array targets participating in mixing.
  for group in scratch.groups {
    if group.stopped {
      continue
    }
    match group.driver {
      GltfDriver(ctrl) =>
        if group.weight != 1.0 || group.additive_reference_time is Some(_) {
          let mut seen = false
          for existing in scratch.weighted_nodes {
            if physical_equal(existing, ctrl.nodes) {
              seen = true
            }
          }
          if !seen {
            scratch.weighted_nodes.push(ctrl.nodes)
            let idx = gltf_blend_get_target(scratch.targets, ctrl)
            let _ = idx
          }
          let ti = gltf_blend_find_target_for_nodes(scratch.targets, ctrl.nodes)
          if ti >= 0 {
            gltf_blend_merge_skeletons(scratch.targets[ti], ctrl)
          }
        }
      _ => ()
    }
  }
  let has_weighted = scratch.weighted_nodes.length() > 0
  // Second pass: accumulate non-additive groups; tick unblended groups.
  for group in scratch.groups {
    if group.stopped {
      continue
    }
    match group.driver {
      GltfDriver(ctrl) => {
        let mut in_weighted = false
        for nodes in scratch.weighted_nodes {
          if physical_equal(nodes, ctrl.nodes) {
            in_weighted = true
          }
        }
        if in_weighted {
          let target_index = gltf_blend_find_target_for_nodes(
            scratch.targets,
            ctrl.nodes,
          )
          if target_index >= 0 {
            if group.additive_reference_time is Some(_) {
              scratch.targets[target_index].active = true
              let _ = gltf_blend_advance_time(group, ctrl, delta_ms)
            } else {
              if manager.engine is None {
                raise MoonbabyError::lite(41, args=[])
              }
              gltf_blend_accumulate_group(
                group,
                ctrl,
                scratch.targets[target_index],
                delta_ms,
              )
            }
          }
        } else {
          animation_tick_core(group, delta_ms)
        }
      }
      _ =>
        match group.driver {
          PropertyDriver(_, _, _, _) =>
            animation_tick_property_group(group, delta_ms)
          _ => ()
        }
    }
  }
  if has_weighted {
    // Third pass: additive groups apply after overrides.
    for group in scratch.groups {
      if group.stopped {
        continue
      }
      match (group.driver, group.additive_reference_time) {
        (GltfDriver(ctrl), Some(_)) => {
          let ti = gltf_blend_find_target_for_nodes(scratch.targets, ctrl.nodes)
          if ti >= 0 {
            gltf_blend_accumulate_additive(group, ctrl, scratch.targets[ti])
          }
        }
        _ => ()
      }
    }
    for target in scratch.targets {
      if target.active {
        if manager.engine is None {
          raise MoonbabyError::lite(42, args=[])
        }
        gltf_blend_upload_target(manager, target)
      }
    }
  }
  true
}
