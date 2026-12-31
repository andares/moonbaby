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
  after_write : (() -> Unit)?
  mut written : Bool
}

///|
pub fn enable_property_animation_blending(manager : AnimationManager) -> Unit {
  manager.property_blending = true
  manager.task_category = Some("animation-group")
  manager.task_category_handler = Some(fn(m, delta_ms) {
    animation_property_weighted_update(m, delta_ms)
    true
  })
}

///|
fn animation_property_weighted_update(
  manager : AnimationManager,
  delta_ms : Double,
) -> Unit {
  let buckets : Array[PropertyMixBucket] = []
  let group_count = manager.animation_groups.length()
  for gi = 0; gi < group_count; gi = gi + 1 {
    let group = manager.animation_groups[gi]
    match group.driver {
      PropertyDriver(tracks, _from, _to, _duration) => {
        let active = animation_advance_property_group(group, delta_ms)
        if active {
          let weight = group.weight
          let time = group.current_time
          let scratch = FixedArray::make(16, 0.0)
          for ti = 0; ti < tracks.length(); ti = ti + 1 {
            let track = tracks[ti]
            let target = if ti < group.targeted_animations.length() {
              Some(group.targeted_animations[ti])
            } else {
              None
            }
            let masked_out = match (group.mask, target) {
              (Some(mask), Some(t)) =>
                match t.target_name {
                  Some(name) => !animation_group_mask_retains_target(mask, name)
                  None => false
                }
              _ => false
            }
            if !masked_out {
              evaluate_property_sampler(
                track.sampler_cell.val,
                time,
                track.stride,
                track.quaternion,
                track.easing,
                scratch,
                0,
              )
              let owner_id = (track.binding.mix_target_id)()
              let property = track.binding.mix_property
              let mut bucket_index = -1
              for bi = 0; bi < buckets.length(); bi = bi + 1 {
                if buckets[bi].owner_id == owner_id &&
                  buckets[bi].property == property {
                  bucket_index = bi
                }
              }
              if bucket_index == -1 {
                let values = FixedArray::make(track.stride, 0.0)
                let bucket = PropertyMixBucket::{
                  owner_id,
                  property,
                  stride: track.stride,
                  quaternion: track.quaternion,
                  values,
                  quat_reference: None,
                  after_write: track.binding.after_write,
                  written: false,
                }
                buckets.push(bucket)
                bucket_index = buckets.length() - 1
              }
              let bucket = buckets[bucket_index]
              // Buckets with a different stride/quaternion mode are
              // invalid: the first declaration defines the shape.
              if bucket.stride == track.stride &&
                bucket.quaternion == track.quaternion {
                if track.quaternion {
                  match bucket.quat_reference {
                    None => {
                      let reference = FixedArray::make(track.stride, 0.0)
                      for c = 0; c < track.stride; c = c + 1 {
                        reference[c] = scratch[c]
                        bucket.values[c] += weight * scratch[c]
                      }
                      bucket.quat_reference = Some(reference)
                    }
                    Some(reference) => {
                      let dot = if track.stride == 4 {
                        reference[0] * scratch[0] +
                        reference[1] * scratch[1] +
                        reference[2] * scratch[2] +
                        reference[3] * scratch[3]
                      } else {
                        1.0
                      }
                      let sign = if dot < 0.0 { -1.0 } else { 1.0 }
                      for c = 0; c < track.stride; c = c + 1 {
                        bucket.values[c] += weight * sign * scratch[c]
                      }
                    }
                  }
                } else {
                  for c = 0; c < track.stride; c = c + 1 {
                    bucket.values[c] += weight * scratch[c]
                  }
                }
              }
            }
          }
        }
      }
      GltfDriver(_) => ()
      EmptyDriver => ()
    }
  }
  for bucket in buckets {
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
    // Find the binding that owns this bucket to write and publish.
    for gi = 0; gi < manager.animation_groups.length(); gi = gi + 1 {
      let group = manager.animation_groups[gi]
      match group.driver {
        PropertyDriver(tracks, _, _, _) =>
          for ti = 0; ti < tracks.length(); ti = ti + 1 {
            let binding = tracks[ti].binding
            if (binding.mix_target_id)() == bucket.owner_id &&
              binding.mix_property == bucket.property &&
              !bucket.written {
              (binding.write)(bucket.values, 0)
              bucket.written = true
              match bucket.after_write {
                Some(after) => after()
                None => ()
              }
            }
          }
        GltfDriver(_) => ()
        EmptyDriver => ()
      }
    }
  }
}
