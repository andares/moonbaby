// Property weighted mixer (ported behaviour from
// @babylonjs/lite@1.48.0 src/animation/weighted-pointer-mixer.ts).

///|
priv struct PropertyMixBucket {
  owner_id : Int32
  property : String
  stride : Int32
  quaternion : Bool
  values : FixedArray[Double]
  mut quat_reference : FixedArray[Double]?
  mut binding : PropertyAnimationBinding
  mut contested : Bool
  mut active : Bool
}

///|
fn property_track_masked_out(
  group : AnimationGroup,
  track_index : Int32,
) -> Bool {
  let target = if track_index < group.targeted_animations.length() {
    Some(group.targeted_animations[track_index])
  } else {
    None
  }
  match (group.mask, target) {
    (Some(mask), Some(t)) =>
      match t.target_name {
        Some(name) => !animation_group_mask_retains_target(mask, name)
        None => false
      }
    _ => false
  }
}

///|
fn property_mix_bucket(
  buckets : Array[PropertyMixBucket],
  track : PropertyRuntimeTrack,
) -> Int32 raise MoonbabyError {
  let owner_id = (track.binding.mix_target_id)()
  let property = track.binding.mix_property
  for i, bucket in buckets {
    if bucket.owner_id == owner_id && bucket.property == property {
      if bucket.stride != track.stride {
        raise animation_error(
          "Weighted animation channels for the same property must use the same value size",
        )
      }
      if bucket.quaternion != track.quaternion {
        raise animation_error(
          "Weighted animation channels for the same property must use the same mixing strategy",
        )
      }
      bucket.binding = track.binding
      return i
    }
  }
  let bucket = PropertyMixBucket::{
    owner_id,
    property,
    stride: track.stride,
    quaternion: track.quaternion,
    values: FixedArray::make(track.stride, 0.0),
    quat_reference: None,
    binding: track.binding,
    contested: false,
    active: false,
  }
  buckets.push(bucket)
  buckets.length() - 1
}

///|
fn property_after_write_once(
  callbacks : Array[() -> Unit],
  after_write : (() -> Unit)?,
) -> Unit {
  match after_write {
    Some(after) => {
      for existing in callbacks {
        if physical_equal(existing, after) {
          return
        }
      }
      callbacks.push(after)
    }
    None => ()
  }
}

///|
fn property_accumulate_bucket(
  bucket : PropertyMixBucket,
  track : PropertyRuntimeTrack,
  sample : FixedArray[Double],
  weight : Double,
) -> Unit {
  if track.quaternion {
    match bucket.quat_reference {
      None => {
        let reference = FixedArray::make(track.stride, 0.0)
        for c = 0; c < track.stride; c = c + 1 {
          reference[c] = sample[c]
          bucket.values[c] += weight * sample[c]
        }
        bucket.quat_reference = Some(reference)
      }
      Some(reference) => {
        let dot = if track.stride == 4 {
          reference[0] * sample[0] +
          reference[1] * sample[1] +
          reference[2] * sample[2] +
          reference[3] * sample[3]
        } else {
          1.0
        }
        let sign = if dot < 0.0 { -1.0 } else { 1.0 }
        for c = 0; c < track.stride; c = c + 1 {
          bucket.values[c] += weight * sign * sample[c]
        }
      }
    }
  } else {
    for c = 0; c < track.stride; c = c + 1 {
      bucket.values[c] += weight * sample[c]
    }
  }
  bucket.active = true
}

///|
pub fn enable_property_animation_blending(manager : AnimationManager) -> Unit {
  manager.property_blending = true
  manager.task_category = Some("animation-group")
  manager.task_category_handler = Some(fn(m, delta_ms) raise MoonbabyError {
    animation_property_weighted_update(m, delta_ms)
  })
}

///|
fn animation_property_weighted_update(
  manager : AnimationManager,
  delta_ms : Double,
) -> Bool raise MoonbabyError {
  let buckets : Array[PropertyMixBucket] = []
  let groups = manager.animation_groups.copy()
  // Discover contested targets only from non-unit-weight groups. Weight zero
  // still contests a property but never contributes or clears its current value.
  for group in groups {
    if group.stopped || group.weight == 1.0 {
      continue
    }
    match group.driver {
      PropertyDriver(tracks, _, _, _) =>
        for ti = 0; ti < tracks.length(); ti = ti + 1 {
          if property_track_masked_out(group, ti) {
            continue
          }
          let index = property_mix_bucket(buckets, tracks[ti])
          buckets[index].contested = true
        }
      _ => ()
    }
  }
  if buckets.length() == 0 {
    // No mixing is needed: let the manager's ordinary animation-group tasks run.
    return false
  }
  let after_writes : Array[() -> Unit] = []
  for group in groups {
    if group.stopped {
      continue
    }
    match group.driver {
      PropertyDriver(tracks, _, _, _) => {
        let mut mix_group = group.weight != 1.0
        if !mix_group {
          for ti = 0; ti < tracks.length(); ti = ti + 1 {
            if property_track_masked_out(group, ti) {
              continue
            }
            let index = property_mix_bucket(buckets, tracks[ti])
            if buckets[index].contested {
              mix_group = true
            }
          }
        }
        if !mix_group {
          animation_tick_core(group, delta_ms)
          continue
        }
        let active = animation_advance_property_group(group, delta_ms)
        let weight = group.weight
        if !active || weight == 0.0 {
          continue
        }
        let time = group.current_time
        let scratch = FixedArray::make(16, 0.0)
        for ti = 0; ti < tracks.length(); ti = ti + 1 {
          if property_track_masked_out(group, ti) {
            continue
          }
          let track = tracks[ti]
          evaluate_property_sampler(
            track.sampler_cell.val,
            time,
            track.stride,
            track.quaternion,
            track.easing,
            scratch,
            0,
          )
          let index = property_mix_bucket(buckets, track)
          let bucket = buckets[index]
          if bucket.contested {
            property_accumulate_bucket(bucket, track, scratch, weight)
          } else {
            (track.binding.write)(scratch, 0)
            property_after_write_once(after_writes, track.binding.after_write)
          }
        }
      }
      GltfDriver(_) =>
        // Enabling property blending must not freeze manager-owned glTF groups.
        animation_tick_core(group, delta_ms)
      EmptyDriver => ()
    }
  }
  for bucket in buckets {
    if !bucket.active {
      continue
    }
    if bucket.quaternion && bucket.stride == 4 {
      let len_sq = bucket.values[0] * bucket.values[0] +
        bucket.values[1] * bucket.values[1] +
        bucket.values[2] * bucket.values[2] +
        bucket.values[3] * bucket.values[3]
      if len_sq > 0.0 {
        let inv = 1.0 / len_sq.sqrt()
        for c = 0; c < 4; c = c + 1 {
          bucket.values[c] = animation_f32(bucket.values[c] * inv)
        }
      }
    }
    (bucket.binding.write)(bucket.values, 0)
    property_after_write_once(after_writes, bucket.binding.after_write)
  }
  for after in after_writes {
    after()
  }
  true
}
