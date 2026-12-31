// Per-clip animation controller: node TRS writeback, skeleton bone-matrix
// computation/upload and morph weight updates (ported from pinned upstream
// src/skeleton/skeleton-updater.ts). Per-frame scratch is preallocated once;
// only a larger morph targetCount grows the morph upload scratch.

///|
fn controller_root_transform() -> FixedArray[Double] {
  [
    -1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0,
  ]
}

///|
fn f32_round_slice(
  buf : FixedArray[Double],
  off : Int32,
  count : Int32,
) -> Unit {
  for c in 0..<count {
    buf[off + c] = animation_f32(buf[off + c])
  }
}

///|
fn clip_uses_skeleton(
  clip : AnimationClip,
  nodes : Array[NodeRest],
  skeleton : SkeletonBinding,
) -> Bool {
  // Match upstream clipSkeletons: a joint is active when this clip animates the
  // joint itself or one of its descendants. Unrelated clips must not reset or
  // upload another skeleton's current pose.
  for joint in skeleton.joint_nodes {
    let mut node_idx = joint
    while node_idx >= 0 && node_idx < nodes.length() {
      for channel in clip.channels {
        if channel.path != Weights && channel.node_idx == node_idx {
          return true
        }
      }
      node_idx = nodes[node_idx].parent_idx
    }
  }
  false
}

///|
fn compute_node_topo_order(nodes : Array[NodeRest]) -> Array[Int32] {
  let n = nodes.length()
  let order = FixedArray::make(n, 0)
  let visited = FixedArray::make(n, false)
  let cursor = Ref::{ val: 0, }
  fn visit(idx : Int32) -> Unit {
    if idx < 0 || idx >= n || visited[idx] {
      return
    }
    visited[idx] = true
    let p = nodes[idx].parent_idx
    if p >= 0 {
      visit(p)
    }
    order[cursor.val] = idx
    cursor.val = cursor.val + 1
  }
  for i in 0..<n {
    visit(i)
  }
  let out : Array[Int32] = []
  for i in 0..<n {
    out.push(order[i])
  }
  out
}

///|
fn precompute_binding_ibm(binding : SkeletonBinding) -> FixedArray[Double] {
  let out = FixedArray::make(binding.bone_count * 16, 0.0)
  for j in 0..<binding.bone_count {
    let off = j * 16
    for c in 0..<16 {
      let v = if off + c < binding.inverse_bind_matrices.length() {
        binding.inverse_bind_matrices[off + c]
      } else if c == 0 || c == 5 || c == 10 || c == 15 {
        1.0
      } else {
        0.0
      }
      out[off + c] = animation_f32(v)
    }
  }
  out
}

///|
pub fn create_animation_controller(
  clip : AnimationClip,
  nodes : Array[NodeRest],
  skeletons : Array[SkeletonBinding],
  morph_bindings : Array[MorphBinding],
  node_targets? : Array[AnimationNodeTarget?],
  excluded_node_indices? : Array[Int32],
  node_names? : Array[String?],
) -> AnimationController {
  let targets = node_targets.unwrap_or([])
  let excluded = excluded_node_indices.unwrap_or([])
  let names = node_names.unwrap_or([])
  let active_skeletons : Array[SkeletonBinding] = []
  let skeleton_ibms : Array[FixedArray[Double]] = []
  for skeleton in skeletons {
    if clip_uses_skeleton(clip, nodes, skeleton) {
      active_skeletons.push(skeleton)
      skeleton_ibms.push(precompute_binding_ibm(skeleton))
    }
  }
  let start = clip.start_time.unwrap_or(0.0)
  let has_trs : Array[Bool] = []
  let trs_mask = Array::make(nodes.length(), 0)
  for i = 0; i < nodes.length(); i = i + 1 {
    has_trs.push(false)
  }
  for channel in clip.channels {
    let bit = match channel.path {
      Translation => 1
      Rotation => 2
      Scale => 4
      Weights => 0
    }
    if bit != 0 && channel.node_idx >= 0 && channel.node_idx < has_trs.length() {
      has_trs[channel.node_idx] = true
      trs_mask[channel.node_idx] = trs_mask[channel.node_idx] | bit
    }
  }
  // Upstream nodeTrsBindings: Map insertion order of first seen TRS channel,
  // skipping excluded indices and missing nodeTargets.
  let node_trs_nodes : Array[Int32] = []
  let node_trs_mask : Array[Int32] = []
  for channel in clip.channels {
    let ni = channel.node_idx
    if ni < 0 || ni >= nodes.length() || channel.path == Weights {
      continue
    }
    if excluded.contains(ni) || ni >= targets.length() || targets[ni] is None {
      continue
    }
    let mut seen = false
    for existing in node_trs_nodes {
      if existing == ni {
        seen = true
        break
      }
    }
    if !seen {
      node_trs_nodes.push(ni)
      node_trs_mask.push(trs_mask[ni])
    }
  }
  // Upstream morphBindingsByNode: group morph bindings by nodeIdx, and drive
  // each group once per matching weights channel with bindings[0].targetCount.
  let morph_node_indices : Array[Int32] = []
  let morph_node_tc : Array[Int32] = []
  let morph_node_bindings : Array[Array[Int32]] = []
  for mi, mb in morph_bindings {
    let ni = mb.node_idx
    let mut found = -1
    for gi, existing in morph_node_indices {
      if existing == ni {
        found = gi
      }
    }
    if found >= 0 {
      morph_node_bindings[found].push(mi)
    } else {
      morph_node_indices.push(ni)
      morph_node_tc.push(mb.target_count)
      morph_node_bindings.push([mi])
    }
  }
  // Keep groups that have at least one weights channel, and precompute the
  // exact per-tick (channel, group) steps in upstream channel iteration order.
  let morph_steps : Array[(Int32, Int32)] = []
  for ci, channel in clip.channels {
    if channel.path != Weights {
      continue
    }
    for gi, ni in morph_node_indices {
      if ni == channel.node_idx {
        morph_steps.push((ci, gi))
      }
    }
  }
  {
    clip,
    nodes,
    node_targets: targets,
    excluded_node_indices: excluded,
    node_names: names,
    skeleton_bindings: active_skeletons,
    all_skeletons: skeletons,
    skeleton_ibms,
    morph_bindings,
    node_trs_nodes,
    node_trs_mask,
    morph_node_indices,
    morph_node_tc,
    morph_node_bindings,
    morph_steps,
    trs: FixedArray::make(nodes.length() * 12, 0.0),
    local_matrices: FixedArray::make(nodes.length() * 16, 0.0),
    world_matrices: FixedArray::make(nodes.length() * 16, 0.0),
    topo_order: compute_node_topo_order(nodes),
    has_trs_channel: has_trs,
    start_time: start,
    time: start,
    playing: true,
    speed_ratio: 1.0,
    looping: true,
    scratch_morph: FixedArray::make(16, 0.0),
    scratch_sample: FixedArray::make(4, 0.0),
    bone_tmp_a: FixedArray::make(16, 0.0),
    bone_tmp_b: FixedArray::make(16, 0.0),
    root_transform: controller_root_transform(),
    uploaded_scratch: [],
    cached_mask: None,
    mask_active: false,
    mask_node_skip: Array::make(nodes.length().max(names.length()), false),
  }
}

///|
fn AnimationController::node_is_masked(
  self : AnimationController,
  node_idx : Int32,
) -> Bool {
  if !self.mask_active ||
    node_idx < 0 ||
    node_idx >= self.mask_node_skip.length() {
    return false
  }
  self.mask_node_skip[node_idx]
}

///|
fn AnimationController::sync_mask(
  self : AnimationController,
  mask : AnimationGroupMask?,
) -> Unit {
  let new_active = match mask {
    Some(m) => !m.disabled
    None => false
  }
  let same = match (self.cached_mask, mask) {
    (Some(a), Some(b)) =>
      physical_equal(a, b) &&
      a.disabled == b.disabled &&
      a.mode == b.mode &&
      physical_equal(a.names, b.names)
    (None, None) => true
    _ => false
  }
  if same && self.mask_active == new_active {
    return
  }
  self.cached_mask = mask
  self.mask_active = new_active
  for i in 0..<self.mask_node_skip.length() {
    self.mask_node_skip[i] = false
  }
  if new_active {
    let mask_unwrapped = mask.unwrap()
    for i = 0; i < self.mask_node_skip.length(); i = i + 1 {
      let name = if i < self.node_names.length() {
        self.node_names[i].unwrap_or("")
      } else {
        ""
      }
      self.mask_node_skip[i] = !animation_group_mask_retains_target(
        mask_unwrapped, name,
      )
    }
  }
}

///|
fn AnimationController::reset_trs(self : AnimationController) -> Unit {
  for i, node in self.nodes {
    let off = i * 12
    self.trs[off] = animation_f32(node.tx)
    self.trs[off + 1] = animation_f32(node.ty)
    self.trs[off + 2] = animation_f32(node.tz)
    self.trs[off + 3] = animation_f32(node.rx)
    self.trs[off + 4] = animation_f32(node.ry)
    self.trs[off + 5] = animation_f32(node.rz)
    self.trs[off + 6] = animation_f32(node.rw)
    self.trs[off + 7] = animation_f32(node.sx)
    self.trs[off + 8] = animation_f32(node.sy)
    self.trs[off + 9] = animation_f32(node.sz)
    self.trs[off + 10] = 0.0
    self.trs[off + 11] = 0.0
  }
}

///|
fn AnimationController::apply_node_channels(self : AnimationController) -> Unit {
  let scratch = self.scratch_sample
  for channel in self.clip.channels {
    let node_idx = channel.node_idx
    if node_idx < 0 || node_idx >= self.nodes.length() {
      continue
    }
    if self.node_is_masked(node_idx) {
      continue
    }
    let sampler = self.clip.samplers[channel.sampler_idx]
    let off = node_idx * 12
    match channel.path {
      Translation => {
        evaluate_sampler(sampler, self.time, 3, false, scratch, 0)
        for c = 0; c < 3; c = c + 1 {
          self.trs[off + c] = animation_f32(scratch[c])
        }
      }
      Rotation => {
        evaluate_sampler(sampler, self.time, 4, true, scratch, 0)
        for c = 0; c < 4; c = c + 1 {
          self.trs[off + 3 + c] = animation_f32(scratch[c])
        }
      }
      Scale => {
        evaluate_sampler(sampler, self.time, 3, false, scratch, 0)
        for c = 0; c < 3; c = c + 1 {
          self.trs[off + 7 + c] = animation_f32(scratch[c])
        }
      }
      Weights => ()
    }
  }
  // Upstream writes live node targets from currentTRS once per bound node.
  for bi in 0..<self.node_trs_nodes.length() {
    let ni = self.node_trs_nodes[bi]
    let mask = self.node_trs_mask[bi]
    let o = ni * 12
    // Invariant: create_animation_controller only lists ni in node_trs_nodes
    // when node_targets[ni] is Some.
    let target = self.node_targets[ni].unwrap()
    if (mask & 1) != 0 {
      target.node
      .position()
      .set(
        animation_f32(self.trs[o]),
        animation_f32(self.trs[o + 1]),
        animation_f32(self.trs[o + 2]),
      )
    }
    if (mask & 2) != 0 {
      target.node
      .rotation_quaternion()
      .set(
        animation_f32(self.trs[o + 3]),
        animation_f32(self.trs[o + 4]),
        animation_f32(self.trs[o + 5]),
        animation_f32(self.trs[o + 6]),
      )
    }
    if (mask & 4) != 0 {
      target.node
      .scaling()
      .set(
        animation_f32(self.trs[o + 7]),
        animation_f32(self.trs[o + 8]),
        animation_f32(self.trs[o + 9]),
      )
    }
  }
  // Morph weights follow upstream channel loop order over grouped bindings.
  for step in self.morph_steps {
    let ci = step.0
    let gi = step.1
    let node_idx = self.morph_node_indices[gi]
    if self.node_is_masked(node_idx) {
      continue
    }
    let tc = self.morph_node_tc[gi]
    if tc <= 0 {
      continue
    }
    if self.scratch_morph.length() < tc {
      self.scratch_morph = FixedArray::make(tc, 0.0)
    }
    for i in 0..<self.scratch_morph.length() {
      self.scratch_morph[i] = 0.0
    }
    evaluate_sampler(
      self.clip.samplers[self.clip.channels[ci].sampler_idx],
      self.time,
      tc,
      false,
      self.scratch_morph,
      0,
    )
    for binding_index in self.morph_node_bindings[gi] {
      let binding = self.morph_bindings[binding_index]
      match binding.runtime_morph {
        Some(morph) =>
          if morph_apply_animation_weights(morph, self.scratch_morph, tc) {
            match binding.mesh {
              Some(mesh) => mesh.mark_deformation_changed()
              None => ()
            }
          }
        None => ()
      }
    }
  }
}

///|
fn AnimationController::compute_world_matrices(
  self : AnimationController,
) -> Unit {
  for i = 0; i < self.nodes.length(); i = i + 1 {
    let node = self.nodes[i]
    let off = i * 12
    let local_off = i * 16
    match node.matrix {
      Some(matrix) =>
        if !self.has_trs_channel[i] {
          for c = 0; c < 16; c = c + 1 {
            self.local_matrices[local_off + c] = animation_f32(matrix[c])
          }
        } else {
          @math.compose_mat4_into_buffer(
            self.local_matrices,
            local_off,
            self.trs[off],
            self.trs[off + 1],
            self.trs[off + 2],
            self.trs[off + 3],
            self.trs[off + 4],
            self.trs[off + 5],
            self.trs[off + 6],
            self.trs[off + 7],
            self.trs[off + 8],
            self.trs[off + 9],
          )
          f32_round_slice(self.local_matrices, local_off, 16)
        }
      None => {
        @math.compose_mat4_into_buffer(
          self.local_matrices,
          local_off,
          self.trs[off],
          self.trs[off + 1],
          self.trs[off + 2],
          self.trs[off + 3],
          self.trs[off + 4],
          self.trs[off + 5],
          self.trs[off + 6],
          self.trs[off + 7],
          self.trs[off + 8],
          self.trs[off + 9],
        )
        f32_round_slice(self.local_matrices, local_off, 16)
      }
    }
  }
  for k in 0..<self.topo_order.length() {
    let idx = self.topo_order[k]
    let local_off = idx * 16
    let world_off = idx * 16
    let parent = self.nodes[idx].parent_idx
    if parent < 0 || parent >= self.nodes.length() {
      @math.multiply_mat4_into_buffer(
        self.world_matrices,
        world_off,
        self.root_transform,
        0,
        self.local_matrices,
        local_off,
      )
    } else {
      @math.multiply_mat4_into_buffer(
        self.world_matrices,
        world_off,
        self.world_matrices,
        parent * 16,
        self.local_matrices,
        local_off,
      )
    }
    f32_round_slice(self.world_matrices, world_off, 16)
  }
}

///|
fn AnimationController::update_skeletons(self : AnimationController) -> Unit {
  if self.skeleton_bindings.length() == 0 {
    return
  }
  for si, binding in self.skeleton_bindings {
    match binding.runtime_skeleton {
      None => ()
      Some(skeleton) => {
        let mut changed = false
        let bone_count = binding.bone_count
        let ibm = self.skeleton_ibms[si]
        for j in 0..<bone_count {
          let joint_idx = if j < binding.joint_nodes.length() {
            binding.joint_nodes[j]
          } else {
            -1
          }
          if joint_idx >= 0 &&
            joint_idx < self.nodes.length() &&
            j * 16 + 16 <= skeleton.bone_matrices.length() {
            @math.multiply_mat4_into_buffer(
              self.bone_tmp_a,
              0,
              binding.inv_mesh_world,
              0,
              self.world_matrices,
              joint_idx * 16,
            )
            f32_round_slice(self.bone_tmp_a, 0, 16)
            @math.multiply_mat4_into_buffer(
              self.bone_tmp_b,
              0,
              self.bone_tmp_a,
              0,
              ibm,
              j * 16,
            )
            let dst = j * 16
            for c in 0..<16 {
              let rounded = animation_f32(self.bone_tmp_b[c])
              if skeleton.bone_matrices[dst + c] != rounded {
                skeleton.bone_matrices[dst + c] = rounded
                changed = true
              }
            }
          }
        }
        if changed {
          skeleton.mark_dirty()
          match binding.mesh {
            Some(mesh) => mesh.mark_deformation_changed()
            None => ()
          }
          let mut seen = false
          for existing in self.uploaded_scratch {
            if physical_equal(existing, skeleton) {
              seen = true
            }
          }
          if !seen {
            self.uploaded_scratch.push(skeleton)
          }
        }
      }
    }
  }
  for skeleton in self.uploaded_scratch {
    let _ = skeleton.upload_bone_texture()
  }
  self.uploaded_scratch.clear()
}

///|
/// Advance time and apply the clip pose. Zero delta evaluates at the current
/// time (seek); masks are resolved only when the mask pointer/settings change.
pub fn AnimationController::tick(
  self : AnimationController,
  delta_ms : Double,
) -> Unit {
  let duration = self.clip.duration
  if self.playing && duration > 0.0 {
    self.time = self.time + delta_ms / 1000.0 * self.speed_ratio
  }
  if duration <= 0.0 {
    self.time = self.start_time
  } else if self.looping {
    self.time = self.start_time + (self.time - self.start_time) % duration
    if self.time < self.start_time {
      self.time = self.time + duration
    }
  } else {
    let end_time = self.start_time + duration
    self.time = self.time.max(self.start_time).min(end_time)
  }
  self.reset_trs()
  self.apply_node_channels()
  self.compute_world_matrices()
  self.update_skeletons()
}

///|
/// Seek/evaluate current time without advancing.
pub fn AnimationController::evaluate(self : AnimationController) -> Unit {
  self.reset_trs()
  self.apply_node_channels()
  self.compute_world_matrices()
  self.update_skeletons()
}

///|
pub fn AnimationController::set_mask(
  self : AnimationController,
  mask : AnimationGroupMask?,
) -> Unit {
  self.sync_mask(mask)
}
