// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/animation/property-animation.ts.

///|
priv struct AnimationSortedKey {
  time : Double
  value : AnimationKeyframeValue
}

///|
fn animation_string_has_suffix(value : String, suffix : String) -> Bool {
  let a = value.to_array()
  let b = suffix.to_array()
  if b.length() > a.length() {
    return false
  }
  let offset = a.length() - b.length()
  for i = 0; i < b.length(); i = i + 1 {
    if a[offset + i] != b[i] {
      return false
    }
  }
  true
}

///|
fn animation_key_stride(
  path : String,
  value : AnimationKeyframeValue,
) -> Int32 raise MoonbabyError {
  match value {
    Scalar(_) => 1
    Tuple(values) =>
      if values.length() == 0 {
        raise animation_error(
          "Animation track \"" + path + "\" requires a non-empty tuple value",
        )
      } else {
        values.length()
      }
  }
}

///|
fn animation_key_time(
  key : AnimationKeyframe,
  frame_rate : Double,
  path : String,
) -> Double raise MoonbabyError {
  let has_time = match key.time {
    Some(_) => true
    None => false
  }
  let has_frame = match key.frame {
    Some(_) => true
    None => false
  }
  if has_time == has_frame {
    raise animation_error(
      "Animation key for \"" +
      path +
      "\" must provide exactly one of time or frame",
    )
  }
  let time = match key.time {
    Some(value) => value
    None => key.frame.unwrap() / frame_rate
  }
  if !(time >= 0.0) {
    raise animation_error(
      "Animation key for \"" + path + "\" must have a non-negative time",
    )
  }
  time
}

///|
fn animation_write_key_value(
  path : String,
  value : AnimationKeyframeValue,
  stride : Int32,
  output : FixedArray[Double],
  offset : Int32,
) -> Unit raise MoonbabyError {
  match value {
    Scalar(v) =>
      if stride != 1 {
        raise animation_error(
          "Animation key for \"" +
          path +
          "\" expected " +
          stride.to_string() +
          " values",
        )
      } else {
        output[offset] = animation_f32(v)
      }
    Tuple(values) =>
      if values.length() != stride {
        raise animation_error(
          "Animation key for \"" +
          path +
          "\" expected " +
          stride.to_string() +
          " values",
        )
      } else {
        for i, v in values {
          output[offset + i] = animation_f32(v)
        }
      }
  }
}

///|
pub fn create_property_animation_clip(
  name : String,
  tracks : Array[PropertyAnimationTrackOptions],
  options? : PropertyAnimationClipOptions,
) -> PropertyAnimationClip raise MoonbabyError {
  if tracks.length() == 0 {
    raise animation_error(
      "createPropertyAnimationClip requires at least one track",
    )
  }
  let frame_rate = match options {
    Some(opts) =>
      match opts.frame_rate {
        Some(value) => value
        None =>
          match tracks[0].frame_rate {
            Some(value) => value
            None => 60.0
          }
      }
    None =>
      match tracks[0].frame_rate {
        Some(value) => value
        None => 60.0
      }
  }
  let mut duration = 0.0
  let built : Array[PropertyAnimationTrack] = []
  for track in tracks {
    if track.keys.length() == 0 {
      raise animation_error(
        "Animation track \"" + track.path + "\" requires at least one key",
      )
    }
    let track_rate = track.frame_rate.unwrap_or(frame_rate)
    if !(track_rate > 0.0) {
      raise animation_error(
        "Animation track \"" + track.path + "\" requires a positive frameRate",
      )
    }
    let stride = animation_key_stride(track.path, track.keys[0].value)
    let sorted : Array[AnimationSortedKey] = []
    for key in track.keys {
      sorted.push({
        time: animation_key_time(key, track_rate, track.path),
        value: key.value,
      })
    }
    // Stable insertion sort: equal times keep their authored order.
    for i = 1; i < sorted.length(); i = i + 1 {
      let current = sorted[i]
      let mut j = i
      while j > 0 && sorted[j - 1].time > current.time {
        sorted[j] = sorted[j - 1]
        j -= 1
      }
      sorted[j] = current
    }
    let input = FixedArray::make(sorted.length(), 0.0)
    let output = FixedArray::make(sorted.length() * stride, 0.0)
    for i, key in sorted {
      input[i] = animation_f32(key.time)
      animation_write_key_value(
        track.path,
        key.value,
        stride,
        output,
        i * stride,
      )
    }
    let last_time = input[input.length() - 1]
    if last_time > duration {
      duration = last_time
    }
    let quaternion = track.quaternion.unwrap_or(false) ||
      track.path == "rotationQuaternion" ||
      animation_string_has_suffix(track.path, ".rotationQuaternion")
    let interpolation = match track.interpolation {
      Some(PropertyAnimationInterpolation::Step) => AnimationInterpolation::Step
      _ => AnimationInterpolation::Linear
    }
    let sampler : AnimationSampler = { input, output, interpolation, }
    built.push({
      path: track.path,
      sampler,
      stride,
      quaternion,
      easing: track.easing,
      sampler_cell: Ref::{ val: sampler, },
    })
  }
  { name, tracks: built, duration, frame_rate, }
}

///|
fn animation_apply_property_tracks(
  tracks : Array[PropertyRuntimeTrack],
  time : Double,
  scratch : FixedArray[Double],
) -> Unit {
  for track in tracks {
    evaluate_property_sampler(
      track.sampler_cell.val,
      time,
      track.stride,
      track.quaternion,
      track.easing,
      scratch,
      0,
    )
    (track.binding.write)(scratch, 0)
    match track.binding.after_write {
      Some(after) => after()
      None => ()
    }
  }
}

///|
fn animation_apply_property_group(
  group : AnimationGroup,
  time : Double,
) -> Unit {
  match group.driver {
    PropertyDriver(tracks, _from, _to, duration) => {
      // Playback time is owned by advancePropertyGroup / goToFrame. Only the
      // local sampler input is clamped to the full clip domain; writing it back
      // here would reset a valid play-range clock on every tick.
      let clamped = time.max(0.0).min(duration)
      let scratch = FixedArray::make(16, 0.0)
      animation_apply_property_tracks(tracks, clamped, scratch)
    }
    GltfDriver(_) => ()
    EmptyDriver => ()
  }
}

///|
fn animation_advance_property_group(
  group : AnimationGroup,
  delta_ms : Double,
) -> Bool {
  match group.driver {
    PropertyDriver(_tracks, from_time, to_time, _duration) => {
      if !group.is_playing {
        return false
      }
      let mut time = group.current_time + delta_ms / 1000.0 * group.speed_ratio
      let range = (to_time - from_time).max(0.0)
      if range <= 0.0 {
        group.current_time = time
        return true
      }
      if group.loop_animation {
        time = from_time + (time - from_time) % range
        if time < from_time {
          time += range
        }
      } else {
        time = time.max(from_time).min(to_time)
      }
      group.current_time = time
      if !group.loop_animation && group.speed_ratio >= 0.0 && time >= to_time {
        group.is_playing = false
        group.stopped = true
      }
      true
    }
    GltfDriver(_) => false
    EmptyDriver => false
  }
}

///|
fn animation_tick_property_group(
  group : AnimationGroup,
  delta_ms : Double,
) -> Unit {
  if animation_advance_property_group(group, delta_ms) {
    animation_apply_property_group(group, group.current_time)
  }
}

///|
pub fn create_property_animation_group(
  manager : AnimationManager,
  target : PropertyAnimationTarget,
  clip : PropertyAnimationClip,
  options? : CreatePropertyAnimationGroupOptions,
) -> AnimationGroup raise MoonbabyError {
  let runtime_tracks : Array[PropertyRuntimeTrack] = []
  let targeted : Array[TargetedAnimation] = []
  for track in clip.tracks {
    let binding = resolve_property_binding(target, track.path, track.stride)
    targeted.push({
      target: Some(AnimationTarget::Property(target)),
      target_name: binding.target_name,
      node_index: None,
      path: binding.mix_property,
    })
    runtime_tracks.push({
      sampler_cell: track.sampler_cell,
      stride: track.stride,
      quaternion: track.quaternion,
      easing: track.easing,
      binding,
    })
  }
  let opts = options.unwrap_or({
    loop_: None,
    speed_ratio: None,
    from_frame: None,
    to_frame: None,
    from_time: None,
    to_time: None,
  })
  let from_time = match opts.from_time {
    Some(value) => value
    None =>
      match opts.from_frame {
        Some(value) => value / clip.frame_rate
        None => 0.0
      }
  }
  let to_time = match opts.to_time {
    Some(value) => value
    None =>
      match opts.to_frame {
        Some(value) => value / clip.frame_rate
        None => clip.duration
      }
  }
  if !(to_time > from_time) {
    raise animation_error(
      "Animation play range must have toTime greater than fromTime",
    )
  }
  let loop_animation = opts.loop_.unwrap_or(true)
  let speed_ratio = opts.speed_ratio.unwrap_or(1.0)
  let group : AnimationGroup = {
    name: clip.name,
    duration: clip.duration,
    frame_rate: if clip.frame_rate == 0.0 {
      60.0
    } else {
      clip.frame_rate
    },
    is_playing: false,
    current_time: from_time,
    targeted_animations: targeted,
    metadata: None,
    speed_ratio,
    loop_animation,
    weight: 1.0,
    mask: None,
    stopped: false,
    start_time: from_time,
    driver: PropertyDriver(runtime_tracks, from_time, to_time, clip.duration),
    manager_id: None,
    owner_manager: None,
    owner_task: None,
    order: 0,
    has_order: false,
    additive_reference_time: None,
  }
  play_animation(group)
  add_animation_group(manager, group)
  group
}
