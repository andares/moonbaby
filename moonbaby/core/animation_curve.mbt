// Curve inspection/editing for glTF and property groups.

///|
pub(all) struct AnimationCurveKey {
  time : Double
  value : FixedArray[Double]
  in_tangent : FixedArray[Double]?
  out_tangent : FixedArray[Double]?
}

///|
pub(all) struct AnimationCurveTrack {
  target : TargetedAnimation
  source : String
  interpolation : String
  component_count : Int32
  quaternion : Bool
  easing : ((Double) -> Double)?
  shared_sampler : Bool
  keys : Array[AnimationCurveKey]
}

///|
pub(all) struct SetAnimationTrackKeysOptions {
  detach_property_track : Bool?
}

///|
priv struct CurveSourceInfo {
  target : TargetedAnimation
  source_property : Bool
  sampler : AnimationSampler
  component_count : Int32
  quaternion : Bool
  easing : ((Double) -> Double)?
  shared_sampler : Bool
  end_time : Double
  apply : (AnimationSampler, Bool) -> Unit
}

///|
fn animation_curve_interpolation_name(
  interpolation : AnimationInterpolation,
) -> String {
  match interpolation {
    Linear => "linear"
    Step => "step"
    CubicSpline => "cubicSpline"
  }
}

///|
fn animation_copy_slice(
  source : FixedArray[Double],
  offset : Int32,
  length : Int32,
) -> FixedArray[Double] {
  let out = FixedArray::make(length, 0.0)
  for i = 0; i < length; i = i + 1 {
    out[i] = source[offset + i]
  }
  out
}

///|
fn animation_curve_validate_sampler(
  sampler : AnimationSampler,
) -> Int32 raise MoonbabyError {
  let multiplier = match sampler.interpolation {
    CubicSpline => 3
    _ => 1
  }
  if sampler.input.length() == 0 {
    raise animation_error("Animation group has a malformed sampler")
  }
  let denom = sampler.input.length() * multiplier
  if denom == 0 || sampler.output.length() % denom != 0 {
    raise animation_error("Animation group has a malformed sampler")
  }
  let component_count = sampler.output.length() / denom
  if component_count < 1 {
    raise animation_error("Animation group has a malformed sampler")
  }
  component_count
}

///|
fn animation_curve_source(
  group : AnimationGroup,
  track_index : Int32,
  inspect_sharing : Bool,
) -> CurveSourceInfo raise MoonbabyError {
  if track_index < 0 {
    raise animation_error("Animation track index is out of range")
  }
  let target = if track_index < group.targeted_animations.length() {
    group.targeted_animations[track_index]
  } else {
    raise animation_error("Animation group has an invalid track")
  }
  match group.driver {
    PropertyDriver(tracks, _, _, duration) =>
      if track_index >= tracks.length() {
        raise animation_error("Animation track index is out of range")
      } else {
        let track = tracks[track_index]
        let sampler = track.sampler_cell.val
        let component_count = animation_curve_validate_sampler(sampler)
        {
          target,
          source_property: true,
          sampler,
          component_count,
          quaternion: track.quaternion,
          easing: track.easing,
          shared_sampler: false,
          end_time: duration,
          apply: fn(new_sampler, detach) {
            if detach {
              tracks[track_index].sampler_cell = Ref::{ val: new_sampler, }
            } else {
              tracks[track_index].sampler_cell.val = new_sampler
            }
          },
        }
      }
    GltfDriver(ctrl) => {
      let clip = ctrl.clip
      if track_index >= clip.channels.length() {
        raise animation_error("Animation track index is out of range")
      }
      let channel = clip.channels[track_index]
      if channel.sampler_idx < 0 ||
        channel.sampler_idx >= clip.samplers.length() {
        raise animation_error("Animation group has an invalid channel")
      }
      let sampler = clip.samplers[channel.sampler_idx]
      let component_count = animation_curve_validate_sampler(sampler)
      let mut shared = false
      if inspect_sharing {
        for i, other in clip.channels {
          if i != track_index && other.sampler_idx == channel.sampler_idx {
            shared = true
          }
        }
      }
      {
        target,
        source_property: false,
        sampler,
        component_count,
        quaternion: channel.path == AnimationPath::Rotation,
        easing: None,
        shared_sampler: shared,
        end_time: clip.start_time.unwrap_or(0.0) + clip.duration,
        apply: fn(new_sampler, _detach) {
          ctrl.clip.samplers[channel.sampler_idx] = new_sampler
        },
      }
    }
    EmptyDriver =>
      raise animation_error(
        "Animation group does not expose editable keyframe samplers",
      )
  }
}

///|
pub fn get_animation_group_tracks(
  group : AnimationGroup,
) -> Array[AnimationCurveTrack] raise MoonbabyError {
  let out : Array[AnimationCurveTrack] = []
  match group.driver {
    EmptyDriver =>
      raise animation_error(
        "Animation group does not expose editable keyframe samplers",
      )
    _ => ()
  }
  for i = 0; i < group.targeted_animations.length(); i = i + 1 {
    let info = animation_curve_source(group, i, true)
    let cubic = match info.sampler.interpolation {
      CubicSpline => true
      _ => false
    }
    let stride = info.component_count
    let width = if cubic { stride * 3 } else { stride }
    let keys : Array[AnimationCurveKey] = []
    for k = 0; k < info.sampler.input.length(); k = k + 1 {
      let offset = k * width
      if cubic {
        keys.push({
          time: info.sampler.input[k],
          value: animation_copy_slice(
            info.sampler.output,
            offset + stride,
            stride,
          ),
          in_tangent: Some(
            animation_copy_slice(info.sampler.output, offset, stride),
          ),
          out_tangent: Some(
            animation_copy_slice(
              info.sampler.output,
              offset + 2 * stride,
              stride,
            ),
          ),
        })
      } else {
        keys.push({
          time: info.sampler.input[k],
          value: animation_copy_slice(info.sampler.output, offset, stride),
          in_tangent: None,
          out_tangent: None,
        })
      }
    }
    out.push({
      target: info.target,
      source: if info.source_property {
        "property"
      } else {
        "gltf"
      },
      interpolation: animation_curve_interpolation_name(
        info.sampler.interpolation,
      ),
      component_count: stride,
      quaternion: info.quaternion,
      easing: info.easing,
      shared_sampler: info.shared_sampler,
      keys,
    })
  }
  out
}

///|
pub fn evaluate_animation_track(
  group : AnimationGroup,
  track_index : Int32,
  time : Double,
) -> FixedArray[Double] raise MoonbabyError {
  let info = animation_curve_source(group, track_index, false)
  let output = FixedArray::make(info.component_count, 0.0)
  if info.source_property {
    evaluate_property_sampler(
      info.sampler,
      time,
      info.component_count,
      info.quaternion,
      info.easing,
      output,
      0,
    )
  } else {
    evaluate_sampler(
      info.sampler,
      time,
      info.component_count,
      info.quaternion,
      output,
      0,
    )
  }
  output
}

///|
fn animation_write_curve_component(
  values : FixedArray[Double]?,
  expected : Int32,
  output : FixedArray[Double],
  offset : Int32,
) -> Unit raise MoonbabyError {
  match values {
    Some(array) =>
      if array.length() != expected {
        raise animation_error(
          "Animation key requires " + expected.to_string() + " components",
        )
      } else {
        for i, value in array {
          let rounded = animation_f32(value)
          if !rounded.is_finite() {
            raise animation_error(
              "Animation key components must be finite Float32 values",
            )
          }
          output[offset + i] = rounded
        }
      }
    None =>
      raise animation_error(
        "Animation key requires " + expected.to_string() + " components",
      )
  }
}

///|
pub fn set_animation_track_keys(
  group : AnimationGroup,
  track_index : Int32,
  keys : Array[AnimationCurveKey],
  options? : SetAnimationTrackKeysOptions,
) -> Unit raise MoonbabyError {
  let info = animation_curve_source(group, track_index, false)
  if keys.length() == 0 {
    raise animation_error("Animation track requires at least one key")
  }
  let cubic = match info.sampler.interpolation {
    CubicSpline => true
    _ => false
  }
  let stride = info.component_count
  let input = FixedArray::make(keys.length(), 0.0)
  let output = FixedArray::make(
    keys.length() * stride * (if cubic { 3 } else { 1 }),
    0.0,
  )
  let mut previous = -1.0 / 0.0
  for i, key in keys {
    let time = animation_f32(key.time)
    if !time.is_finite() ||
      key.time < 0.0 ||
      key.time > info.end_time ||
      time > info.end_time ||
      time <= previous {
      raise animation_error(
        "Animation key times must be strictly increasing and within the original clip duration",
      )
    }
    input[i] = time
    previous = time
    let offset = i * stride * (if cubic { 3 } else { 1 })
    if cubic {
      animation_write_curve_component(key.in_tangent, stride, output, offset)
      animation_write_curve_component(
        Some(key.value),
        stride,
        output,
        offset + stride,
      )
      animation_write_curve_component(
        key.out_tangent,
        stride,
        output,
        offset + 2 * stride,
      )
    } else {
      let has_tangent = match (key.in_tangent, key.out_tangent) {
        (None, None) => false
        _ => true
      }
      if has_tangent {
        raise animation_error("Tangents require cubic spline interpolation")
      }
      animation_write_curve_component(Some(key.value), stride, output, offset)
    }
  }
  let new_sampler : AnimationSampler = {
    input,
    output,
    interpolation: info.sampler.interpolation,
  }
  let detach = match options {
    Some(opts) => opts.detach_property_track.unwrap_or(false)
    None => false
  }
  (info.apply)(new_sampler, detach)
}
