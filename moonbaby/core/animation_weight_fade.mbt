// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/animation/animation-weight-fade.ts.

///|
pub(all) struct FadeAnimationWeightOptions {
  to : Double
  duration_ms : Double
  from : Double?
}

///|
pub(all) struct CrossFadeAnimationGroupsOptions {
  duration_ms : Double
  to_weight : Double?
}

///|
priv struct AnimationWeightFade {
  group : AnimationGroup
  from : Double
  to : Double
  duration_ms : Double
  mut elapsed_ms : Double
}

///|
fn animation_validate_weight(weight : Double) -> Double raise MoonbabyError {
  if !weight.is_finite() || weight < 0.0 || weight > 1.0 {
    raise animation_error(
      "Animation weight must be a finite number between 0 and 1, got " +
      weight.to_string(),
    )
  }
  weight
}

///|
pub fn set_animation_weight(
  group : AnimationGroup,
  weight : Double,
) -> Unit raise MoonbabyError {
  group.weight = animation_validate_weight(weight)
}

///|
pub fn fade_animation_weight(
  manager : AnimationManager,
  group : AnimationGroup,
  options : FadeAnimationWeightOptions,
) -> Unit raise MoonbabyError {
  let to = animation_validate_weight(options.to)
  let from = match options.from {
    Some(value) => animation_validate_weight(value)
    None => group.weight
  }
  if !(options.duration_ms > 0.0) || !options.duration_ms.is_finite() {
    raise animation_error(
      "Animation weight fade duration must be a finite positive number, got " +
      options.duration_ms.to_string(),
    )
  }
  group.weight = from
  for i = manager.fades.length() - 1; i >= 0; i = i - 1 {
    if physical_equal(manager.fades[i].group, group) {
      let _ = manager.fades.remove(i)
    }
  }
  manager.fades.push({
    group,
    from,
    to,
    duration_ms: options.duration_ms,
    elapsed_ms: 0.0,
  })
  manager.fade_hook_active = true
}

///|
pub fn cross_fade_animation_groups(
  manager : AnimationManager,
  from_group : AnimationGroup,
  to_group : AnimationGroup,
  options : CrossFadeAnimationGroupsOptions,
) -> Unit raise MoonbabyError {
  let to_weight = animation_validate_weight(options.to_weight.unwrap_or(1.0))
  fade_animation_weight(manager, from_group, {
    to: 0.0,
    duration_ms: options.duration_ms,
    from: None,
  })
  fade_animation_weight(manager, to_group, {
    to: to_weight,
    duration_ms: options.duration_ms,
    from: None,
  })
}

///|
fn animation_update_weight_fades(
  manager : AnimationManager,
  delta_ms : Double,
) -> Unit {
  for i = manager.fades.length() - 1; i >= 0; i = i - 1 {
    let fade = manager.fades[i]
    fade.elapsed_ms = fade.duration_ms.min(fade.elapsed_ms + delta_ms.max(0.0))
    let t = fade.elapsed_ms / fade.duration_ms
    fade.group.weight = fade.from + (fade.to - fade.from) * t
    if fade.elapsed_ms >= fade.duration_ms {
      fade.group.weight = fade.to
      let _ = manager.fades.remove(i)
    }
  }
}
