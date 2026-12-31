// Property weighted mixer (ported from pinned upstream
// src/animation/weighted-pointer-mixer.ts). Per-manager scratch buckets, sample
// buffer and afterWrite list are reused across ticks without re-allocation.

///|
priv struct PropertyMixBucket {
  mut owner_id : Int32
  mut property : String
  mut stride : Int32
  mut quaternion : Bool
  mut values : FixedArray[Double]
  quat_ref : FixedArray[Double]
  mut has_ref : Bool
  mut binding : PropertyAnimationBinding
  mut contested : Bool
  mut active : Bool
}

///|
priv struct PropertyMixScratch {
  groups : Array[AnimationGroup]
  buckets : Array[PropertyMixBucket]
  mut bucket_count : Int32
  after_writes : Array[() -> Unit]
  sample : FixedArray[Double]
}

///|
fn property_mix_scratch_new() -> PropertyMixScratch {
  {
    groups: [],
    buckets: [],
    bucket_count: 0,
    after_writes: [],
    sample: FixedArray::make(16, 0.0),
  }
}

///|
/// Upstream `trackMaskedOut`: property runtime tracks have no `_targetName`,
/// so mask lookup uses `track._targetName ?? ""` (no implicit bone name).
fn property_track_masked_out(
  group : AnimationGroup,
  _track_index : Int32,
) -> Bool {
  match group.mask {
    Some(mask) =>
      if mask.disabled {
        false
      } else {
        !animation_group_mask_retains_target(mask, "")
      }
    None => false
  }
}

///|
/// Upstream `findTrackBucket` (read-only over buckets created in pass 1).
fn property_find_bucket(
  scratch : PropertyMixScratch,
  track : PropertyRuntimeTrack,
) -> Int32 {
  let target = (track.binding.mix_target_id)()
  for i in 0..<scratch.bucket_count {
    let bucket = scratch.buckets[i]
    if bucket.owner_id == target &&
      bucket.property == track.binding.mix_property {
      return i
    }
  }
  -1
}

///|
/// Upstream `getTrackBucket`: reuses a slot in `buckets` by `bucket_count`
/// index, resetting accumulators; throws upstream code 43 on arity mismatch.
fn property_mix_bucket_get(
  scratch : PropertyMixScratch,
  track : PropertyRuntimeTrack,
) -> Int32 raise MoonbabyError {
  let target = (track.binding.mix_target_id)()
  let property = track.binding.mix_property
  let arity = track.stride
  for i in 0..<scratch.bucket_count {
    let candidate = scratch.buckets[i]
    if candidate.owner_id == target && candidate.property == property {
      if candidate.stride != arity {
        raise MoonbabyError::lite(43, args=[])
      }
      candidate.binding = track.binding
      candidate.quaternion = track.quaternion
      return i
    }
  }
  let index = scratch.bucket_count
  if index < scratch.buckets.length() {
    let b = scratch.buckets[index]
    b.owner_id = target
    b.property = property
    b.stride = arity
    b.quaternion = track.quaternion
    b.binding = track.binding
    b.contested = false
    b.active = false
    b.has_ref = false
    if b.values.length() == arity {
      b.values.fill(0.0)
    } else {
      b.values = FixedArray::make(arity, 0.0)
    }
  } else {
    scratch.buckets.push({
      owner_id: target,
      property,
      stride: arity,
      quaternion: track.quaternion,
      values: FixedArray::make(arity, 0.0),
      quat_ref: FixedArray::make(4, 0.0),
      has_ref: false,
      binding: track.binding,
      contested: false,
      active: false,
    })
  }
  scratch.bucket_count = index + 1
  index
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
/// Upstream `accumulateWeightedTrack` with Float32Array bucket.values writes.
fn property_accumulate_bucket(
  bucket : PropertyMixBucket,
  track : PropertyRuntimeTrack,
  sample : FixedArray[Double],
  weight : Double,
) -> Unit {
  bucket.active = true
  let mut sign = 1.0
  if bucket.quaternion && track.stride == 4 {
    if !bucket.has_ref {
      bucket.quat_ref[0] = sample[0]
      bucket.quat_ref[1] = sample[1]
      bucket.quat_ref[2] = sample[2]
      bucket.quat_ref[3] = sample[3]
      bucket.has_ref = true
    } else {
      let dot = bucket.quat_ref[0] * sample[0] +
        bucket.quat_ref[1] * sample[1] +
        bucket.quat_ref[2] * sample[2] +
        bucket.quat_ref[3] * sample[3]
      sign = if dot < 0.0 { -1.0 } else { 1.0 }
    }
  }
  for i in 0..<track.stride {
    bucket.values[i] = animation_f32(
      bucket.values[i] + sample[i] * weight * sign,
    )
  }
}

///|
/// Upstream `advancePropertyGroupTime` in weighted-pointer-mixer.ts (distinct
/// from the direct property controller tick: paused groups clamp currentTime
/// into the full clip domain and still write the evaluated pose).
fn property_mixer_advance_time(
  group : AnimationGroup,
  delta_ms : Double,
  from_time : Double,
  to_time : Double,
  clip_duration : Double,
) -> Double {
  if group.is_playing {
    group.current_time = group.current_time +
      delta_ms / 1000.0 * group.speed_ratio
  }
  let clip_start = 0.0
  let clip_end = clip_start + clip_duration
  let from_t = clip_start.max(from_time.min(clip_end))
  let to_t = if to_time > from_t { to_time.min(clip_end) } else { clip_end }
  let duration = (to_t - from_t).max(0.0)
  if duration <= 0.0 {
    group.current_time = from_t
    return group.current_time
  }
  if group.is_playing {
    if group.loop_animation {
      group.current_time = from_t + (group.current_time - from_t) % duration
      if group.current_time < from_t {
        group.current_time = group.current_time + duration
      }
    } else {
      group.current_time = group.current_time.max(from_t).min(to_t)
      if group.speed_ratio >= 0.0 && group.current_time >= to_t {
        group.is_playing = false
        group.stopped = true
      }
    }
  } else {
    group.current_time = group.current_time.max(clip_start).min(clip_end)
  }
  group.current_time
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
  let scratch = manager.property_mix_scratch
  scratch.after_writes.clear()
  scratch.bucket_count = 0
  scratch.groups.clear()
  for group in manager.animation_groups {
    scratch.groups.push(group)
  }
  // Pass 1: discover contested buckets from non-unit-weight groups.
  for group in scratch.groups {
    if group.stopped || group.weight == 1.0 {
      continue
    }
    match group.driver {
      PropertyDriver(tracks, _, _, _) =>
        for ti = 0; ti < tracks.length(); ti = ti + 1 {
          if property_track_masked_out(group, ti) {
            continue
          }
          let bi = property_mix_bucket_get(scratch, tracks[ti])
          if !scratch.buckets[bi].contested {
            scratch.buckets[bi].contested = true
          }
        }
      _ => ()
    }
  }
  if scratch.bucket_count == 0 {
    // Upstream returns false so ordinary animation-group tasks run directly.
    return false
  }
  let mut handled_groups = 0
  // Pass 2: advance/write groups and accumulate contested samples.
  for group in scratch.groups {
    if group.stopped {
      continue
    }
    match group.driver {
      PropertyDriver(tracks, from_time, to_time, clip_duration) => {
        let mut any_contested = false
        for ti = 0; ti < tracks.length(); ti = ti + 1 {
          if property_track_masked_out(group, ti) {
            continue
          }
          let bi = property_find_bucket(scratch, tracks[ti])
          if bi >= 0 && scratch.buckets[bi].contested {
            any_contested = true
          }
        }
        if !(group.weight != 1.0 || any_contested) {
          animation_tick_core(group, delta_ms)
          continue
        }
        handled_groups += 1
        let t = property_mixer_advance_time(
          group, delta_ms, from_time, to_time, clip_duration,
        )
        let weight = group.weight
        if weight == 0.0 {
          continue
        }
        let sample = scratch.sample
        for ti = 0; ti < tracks.length(); ti = ti + 1 {
          if property_track_masked_out(group, ti) {
            continue
          }
          let track = tracks[ti]
          evaluate_property_sampler(
            track.sampler_cell.val,
            t,
            track.stride,
            track.quaternion,
            track.easing,
            sample,
            0,
          )
          let bi = property_find_bucket(scratch, track)
          if bi < 0 || !scratch.buckets[bi].contested {
            (track.binding.write)(sample, 0)
            property_after_write_once(
              scratch.after_writes,
              track.binding.after_write,
            )
          } else {
            property_accumulate_bucket(
              scratch.buckets[bi],
              track,
              sample,
              weight,
            )
          }
        }
      }
      _ => animation_tick_core(group, delta_ms)
    }
  }
  // Final pass: publish weighted bucket sums and deduplicated afterWrite.
  for bi in 0..<scratch.bucket_count {
    let bucket = scratch.buckets[bi]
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
    property_after_write_once(scratch.after_writes, bucket.binding.after_write)
  }
  for after in scratch.after_writes {
    after()
  }
  handled_groups > 0
}
