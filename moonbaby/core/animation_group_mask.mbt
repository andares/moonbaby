// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/animation/animation-group-mask.ts.

///|
#derive(Eq)
pub(all) enum AnimationGroupMaskMode {
  Include
  Exclude
}

///|
/// Target-name filter for an animation group.
pub(all) struct AnimationGroupMask {
  mut mode : AnimationGroupMaskMode
  names : Array[String]
  mut disabled : Bool
}

///|
pub fn create_animation_group_mask(
  names? : Array[String],
  mode? : AnimationGroupMaskMode,
) -> AnimationGroupMask {
  {
    mode: mode.unwrap_or(Include),
    names: names.unwrap_or([]).copy(),
    disabled: false,
  }
}

///|
/// Exact, case-sensitive target-name match.
pub fn animation_group_mask_retains_target(
  mask : AnimationGroupMask,
  name : String,
) -> Bool {
  if mask.disabled {
    return true
  }
  let present = mask.names.contains(name)
  match mask.mode {
    Include => present
    Exclude => !present
  }
}

///|
fn animation_error(message : String) -> MoonbabyError {
  MoonbabyError::gpu(@gpu.GpuError::new(@gpu.GpuErrorKind::Validation, message))
}

///|
/// Current public names array of a mask.
pub fn AnimationGroupMask::names(self : AnimationGroupMask) -> Array[String] {
  self.names
}
