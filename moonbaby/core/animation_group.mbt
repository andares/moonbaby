// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/animation/animation-group.ts.

///|
pub fn play_animation(group : AnimationGroup) -> Unit {
  group.is_playing = true
  group.stopped = false
}

///|
pub fn pause_animation(group : AnimationGroup) -> Unit {
  group.is_playing = false
}

///|
pub fn stop_animation(group : AnimationGroup) -> Unit {
  group.is_playing = false
  group.current_time = group.start_time
  group.stopped = true
}

///|
fn animation_tick_core(group : AnimationGroup, delta_ms : Double) -> Unit {
  if group.stopped {
    return
  }
  match group.driver {
    PropertyDriver(_, _, _, _) => animation_tick_property_group(group, delta_ms)
    GltfDriver(ctrl) => {
      ctrl.time = group.current_time
      ctrl.playing = group.is_playing
      ctrl.speed_ratio = group.speed_ratio
      ctrl.looping = group.loop_animation
      ctrl.set_mask(group.mask)
      ctrl.tick(delta_ms)
      group.current_time = ctrl.time
    }
    EmptyDriver => ()
  }
}

///|
fn animation_scene_tick(group : AnimationGroup, delta_ms : Double) -> Unit {
  match group.manager_id {
    Some(_) => ()
    None => animation_tick_core(group, delta_ms)
  }
}

///|
pub fn go_to_frame(
  group : AnimationGroup,
  frame : Double,
  engine? : EngineContext,
) -> Unit {
  let _ = engine
  let rate = if group.frame_rate != 0.0 { group.frame_rate } else { 60.0 }
  group.current_time = frame / rate
  group.is_playing = false
  match group.driver {
    PropertyDriver(_, _, _, duration) => {
      group.current_time = group.current_time.max(0.0).min(duration)
      animation_apply_property_group(group, group.current_time)
    }
    GltfDriver(ctrl) => {
      ctrl.time = group.current_time
      ctrl.playing = false
      ctrl.speed_ratio = group.speed_ratio
      ctrl.looping = group.loop_animation
      ctrl.set_mask(group.mask)
      ctrl.tick(0.0)
      group.current_time = ctrl.time
    }
    EmptyDriver => ()
  }
}

///|
/// Internal scene attachment helper used by AssetContainer.
fn animation_attach_scene_group(
  scene : SceneContext,
  group : AnimationGroup,
) -> Unit {
  let mut present = false
  for existing in scene.animation_groups {
    if physical_equal(existing, group) {
      present = true
    }
  }
  if !present {
    scene.animation_groups.push(group)
  }
}

///|
/// Internal scene detachment helper used by AssetContainer.
fn animation_detach_scene_group(
  scene : SceneContext,
  group : AnimationGroup,
) -> Unit {
  for i = 0; i < scene.animation_groups.length(); i = i + 1 {
    if physical_equal(scene.animation_groups[i], group) {
      let _ = scene.animation_groups.remove(i)
      return
    }
  }
}

///|
fn animation_path_name(path : AnimationPath) -> String {
  match path {
    Translation => "translation"
    Rotation => "rotation"
    Scale => "scale"
    Weights => "weights"
  }
}

///|
/// Create one animation group per glTF animation clip. Only the first clip
/// starts playing, matching pinned upstream 1.48.0.
pub fn create_animation_groups(
  anim_data : GltfAnimationData,
) -> Array[AnimationGroup] {
  let out : Array[AnimationGroup] = []
  for clip_index, clip in anim_data.clips {
    let ctrl = create_animation_controller(
      clip,
      anim_data.nodes,
      anim_data.skeletons,
      anim_data.morph_bindings,
      node_targets=anim_data.node_targets,
      excluded_node_indices=anim_data.excluded_node_indices,
      node_names=anim_data.node_names,
    )
    let started = clip_index == 0
    let start_time = clip.start_time.unwrap_or(0.0)
    let targeted : Array[TargetedAnimation] = []
    for channel in clip.channels {
      let node_index = if channel.node_idx >= 0 {
        Some(channel.node_idx)
      } else {
        None
      }
      let target_name = if channel.node_idx >= 0 &&
        channel.node_idx < anim_data.node_names.length() {
        anim_data.node_names[channel.node_idx]
      } else {
        None
      }
      let target = if channel.node_idx >= 0 &&
        channel.node_idx < anim_data.node_targets.length() {
        match anim_data.node_targets[channel.node_idx] {
          Some(node_target) => Some(AnimationTarget::Node(node_target.node))
          None => None
        }
      } else {
        None
      }
      targeted.push({
        target,
        target_name,
        node_index,
        path: animation_path_name(channel.path),
      })
    }
    let group : AnimationGroup = {
      name: if clip.name == "" {
        "animation_" + clip_index.to_string()
      } else {
        clip.name
      },
      duration: clip.duration,
      frame_rate: clip.frame_rate.unwrap_or(60.0),
      is_playing: started,
      current_time: start_time,
      targeted_animations: targeted,
      metadata: clip.metadata,
      speed_ratio: 1.0,
      loop_animation: true,
      weight: 1.0,
      mask: None,
      stopped: !started,
      start_time,
      driver: GltfDriver(ctrl),
      manager_id: None,
      owner_manager: None,
      owner_task: None,
      order: 0,
      has_order: false,
      additive_reference_time: None,
    }
    out.push(group)
  }
  out
}
