// Per-clip animation controller: node TRS writeback, skeleton bone-matrix
// computation/upload and morph weight updates (ported from pinned upstream
// src/skeleton/skeleton-updater.ts).

///|
fn controller_root_transform() -> FixedArray[Double] {
  [
    -1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0,
  ]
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
  for skeleton in skeletons {
    if clip_uses_skeleton(clip, nodes, skeleton) {
      active_skeletons.push(skeleton)
    }
  }
  let start = clip.start_time.unwrap_or(0.0)
  let has_trs : Array[Bool] = []
  for i = 0; i < nodes.length(); i = i + 1 {
    has_trs.push(false)
  }
  for channel in clip.channels {
    if channel.node_idx >= 0 &&
      channel.node_idx < has_trs.length() &&
      channel.path != Weights {
      has_trs[channel.node_idx] = true
    }
  }
  {
    clip,
    nodes,
    node_targets: targets,
    excluded_node_indices: excluded,
    node_names: names,
    skeleton_bindings: active_skeletons,
    morph_bindings,
    trs: FixedArray::make(nodes.length() * 12, 0.0),
    local_matrices: FixedArray::make(nodes.length() * 16, 0.0),
    world_matrices: FixedArray::make(nodes.length() * 16, 0.0),
    has_trs_channel: has_trs,
    start_time: start,
    time: start,
    playing: true,
    speed_ratio: 1.0,
    looping: true,
    cached_mask: None,
    mask_active: false,
    mask_node_skip: [],
  }
}

///|
fn AnimationController::node_is_excluded(
  self : AnimationController,
  node_idx : Int32,
) -> Bool {
  self.excluded_node_indices.contains(node_idx)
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
  let new_names = match mask {
    Some(m) => Some(m.names)
    None => None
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
  let _ = new_names
  if same && self.mask_active == new_active {
    return
  }
  self.cached_mask = mask
  self.mask_active = new_active
  if new_active {
    let mask_unwrapped = mask.unwrap()
    let skip = Array::make(self.node_names.length(), false)
    for i = 0; i < self.node_names.length(); i = i + 1 {
      match self.node_names[i] {
        Some(name) =>
          skip[i] = !animation_group_mask_retains_target(mask_unwrapped, name)
        None => ()
      }
    }
    self.mask_node_skip = skip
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
  let scratch = FixedArray::make(4, 0.0)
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
        if !self.node_is_excluded(node_idx) &&
          node_idx < self.node_targets.length() {
          match self.node_targets[node_idx] {
            Some(target) =>
              target.node
              .position()
              .set(
                animation_f32(scratch[0]),
                animation_f32(scratch[1]),
                animation_f32(scratch[2]),
              )
            None => ()
          }
        }
      }
      Rotation => {
        evaluate_sampler(sampler, self.time, 4, true, scratch, 0)
        for c = 0; c < 4; c = c + 1 {
          self.trs[off + 3 + c] = animation_f32(scratch[c])
        }
        if !self.node_is_excluded(node_idx) &&
          node_idx < self.node_targets.length() {
          match self.node_targets[node_idx] {
            Some(target) =>
              target.node
              .rotation_quaternion()
              .set(
                animation_f32(scratch[0]),
                animation_f32(scratch[1]),
                animation_f32(scratch[2]),
                animation_f32(scratch[3]),
              )
            None => ()
          }
        }
      }
      Scale => {
        evaluate_sampler(sampler, self.time, 3, false, scratch, 0)
        for c = 0; c < 3; c = c + 1 {
          self.trs[off + 7 + c] = animation_f32(scratch[c])
        }
        if !self.node_is_excluded(node_idx) &&
          node_idx < self.node_targets.length() {
          match self.node_targets[node_idx] {
            Some(target) =>
              target.node
              .scaling()
              .set(
                animation_f32(scratch[0]),
                animation_f32(scratch[1]),
                animation_f32(scratch[2]),
              )
            None => ()
          }
        }
      }
      Weights => ()
    }
  }
  // Morph weights are per binding (multiple primitives may share a node).
  for binding in self.morph_bindings {
    let node_idx = binding.node_idx
    if node_idx < 0 ||
      node_idx >= self.nodes.length() ||
      self.node_is_masked(node_idx) ||
      binding.runtime_morph is None ||
      binding.target_count <= 0 {
      continue
    }
    let morph = binding.runtime_morph.unwrap()
    let mut channel : AnimationChannel? = None
    for candidate in self.clip.channels {
      if candidate.node_idx == node_idx && candidate.path == Weights {
        channel = Some(candidate)
      }
    }
    match channel {
      Some(ch) => {
        let sampler = self.clip.samplers[ch.sampler_idx]
        let values = FixedArray::make(binding.target_count, 0.0)
        evaluate_sampler(
          sampler,
          self.time,
          binding.target_count,
          false,
          values,
          0,
        )
        if morph_apply_animation_weights(morph, values, binding.target_count) {
          match binding.mesh {
            Some(mesh) => mesh.mark_deformation_changed()
            None => ()
          }
        }
      }
      None => ()
    }
  }
}

///|
fn AnimationController::compute_world_matrices(
  self : AnimationController,
) -> Unit {
  let identity = @math.create_identity_mat4()
  let root = controller_root_transform()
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
        }
      None =>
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
    }
  }
  // Topological order (parents before children).
  let visited = Array::make(self.nodes.length(), false)
  let order : Array[Int32] = []
  fn visit(
    controller : AnimationController,
    idx : Int32,
    seen : Array[Bool],
    out : Array[Int32],
  ) -> Unit {
    if idx < 0 || idx >= controller.nodes.length() || seen[idx] {
      return
    }
    seen[idx] = true
    let parent = controller.nodes[idx].parent_idx
    if parent >= 0 {
      visit(controller, parent, seen, out)
    }
    out.push(idx)
  }
  for i = 0; i < self.nodes.length(); i = i + 1 {
    visit(self, i, visited, order)
  }
  for idx in order {
    let local_off = idx * 16
    let world_off = idx * 16
    let parent = self.nodes[idx].parent_idx
    if parent < 0 || parent >= self.nodes.length() {
      let result = @math.multiply_mat4(root, self.local_matrix_copy(idx))
      for c = 0; c < 16; c = c + 1 {
        self.world_matrices[world_off + c] = animation_f32(result[c])
      }
    } else {
      let result = @math.multiply_mat4(
        self.world_matrix_copy(parent),
        self.local_matrix_copy(idx),
      )
      for c = 0; c < 16; c = c + 1 {
        self.world_matrices[world_off + c] = animation_f32(result[c])
      }
    }
    let _ = local_off
  }
  let _ = identity
}

///|
fn AnimationController::local_matrix_copy(
  self : AnimationController,
  idx : Int32,
) -> FixedArray[Double] {
  let out = FixedArray::make(16, 0.0)
  for c = 0; c < 16; c = c + 1 {
    out[c] = self.local_matrices[idx * 16 + c]
  }
  out
}

///|
fn AnimationController::world_matrix_copy(
  self : AnimationController,
  idx : Int32,
) -> FixedArray[Double] {
  let out = FixedArray::make(16, 0.0)
  for c = 0; c < 16; c = c + 1 {
    out[c] = self.world_matrices[idx * 16 + c]
  }
  out
}

///|
fn AnimationController::update_skeletons(self : AnimationController) -> Unit {
  if self.skeleton_bindings.length() == 0 {
    return
  }
  let uploaded : Array[SkeletonData] = []
  for binding in self.skeleton_bindings {
    match binding.runtime_skeleton {
      None => ()
      Some(skeleton) => {
        let mut changed = false
        let bone_count = binding.bone_count
        for j = 0; j < bone_count; j = j + 1 {
          let joint_idx = if j < binding.joint_nodes.length() {
            binding.joint_nodes[j]
          } else {
            -1
          }
          let world = if joint_idx >= 0 && joint_idx < self.nodes.length() {
            self.world_matrix_copy(joint_idx)
          } else {
            @math.create_identity_mat4()
          }
          let ibm = FixedArray::make(16, 0.0)
          let ibm_off = j * 16
          for c = 0; c < 16; c = c + 1 {
            ibm[c] = if ibm_off + c < binding.inverse_bind_matrices.length() {
              binding.inverse_bind_matrices[ibm_off + c]
            } else if c == 0 || c == 5 || c == 10 || c == 15 {
              1.0
            } else {
              0.0
            }
          }
          let mesh_joint = @math.multiply_mat4(binding.inv_mesh_world, world)
          let bone = @math.multiply_mat4(mesh_joint, ibm)
          let dst = j * 16
          if dst + 16 <= skeleton.bone_matrices.length() {
            for c = 0; c < 16; c = c + 1 {
              let rounded = animation_f32(bone[c])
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
          for existing in uploaded {
            if physical_equal(existing, skeleton) {
              seen = true
            }
          }
          if !seen {
            uploaded.push(skeleton)
          }
        }
      }
    }
  }
  for skeleton in uploaded {
    let _ = skeleton.upload_bone_texture()
  }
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
