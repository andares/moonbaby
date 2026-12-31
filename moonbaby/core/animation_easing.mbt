// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/animation/easing.ts.

///|
pub fn circle_ease(gradient : Double) -> Double {
  let clamped = gradient.max(0.0).min(1.0)
  1.0 - (1.0 - clamped * clamped).sqrt()
}

///|
pub fn quadratic_ease(gradient : Double) -> Double {
  gradient * gradient
}

///|
pub fn cubic_ease(gradient : Double) -> Double {
  gradient * gradient * gradient
}

///|
pub fn quartic_ease(gradient : Double) -> Double {
  let squared = gradient * gradient
  squared * squared
}

///|
pub fn quintic_ease(gradient : Double) -> Double {
  let squared = gradient * gradient
  squared * squared * gradient
}

///|
pub fn sine_ease(gradient : Double) -> Double {
  1.0 - @cmath.sin(3.141592653589793 / 2.0 * (1.0 - gradient))
}

///|
pub fn power_ease(gradient : Double, power~ : Double = 2.0) -> Double {
  @cmath.pow(gradient, power.max(0.0))
}

///|
pub fn exponential_ease(gradient : Double, exponent~ : Double = 2.0) -> Double {
  if exponent <= 0.0 {
    gradient
  } else {
    (@cmath.exp(exponent * gradient) - 1.0) / (@cmath.exp(exponent) - 1.0)
  }
}

///|
pub fn back_ease(gradient : Double, amplitude~ : Double = 1.0) -> Double {
  gradient * gradient * gradient -
  gradient * amplitude.max(0.0) * @cmath.sin(3.141592653589793 * gradient)
}

///|
pub fn elastic_ease(
  gradient : Double,
  oscillations~ : Double = 3.0,
  springiness~ : Double = 3.0,
) -> Double {
  let clamped_oscillations = oscillations.max(0.0)
  let clamped_springiness = springiness.max(0.0)
  let magnitude = if clamped_springiness == 0.0 {
    gradient
  } else {
    (@cmath.exp(clamped_springiness * gradient) - 1.0) /
    (@cmath.exp(clamped_springiness) - 1.0)
  }
  magnitude *
  @cmath.sin(
    (2.0 * 3.141592653589793 * clamped_oscillations + 3.141592653589793 / 2.0) *
    gradient,
  )
}

///|
pub fn bounce_ease(
  gradient : Double,
  bounces~ : Double = 3.0,
  bounciness~ : Double = 2.0,
) -> Double {
  let clamped_bounces = bounces.max(0.0)
  let safe_bounciness = if bounciness <= 1.0 { 1.001 } else { bounciness }
  let bounce_power = @cmath.pow(safe_bounciness, clamped_bounces)
  let inverse_scale = 1.0 - safe_bounciness
  let scale = (1.0 - bounce_power) / inverse_scale + bounce_power * 0.5
  let scaled_gradient = gradient * scale
  let bounce = @cmath.floor(
    @cmath.ln(-scaled_gradient * inverse_scale + 1.0) /
    @cmath.ln(safe_bounciness),
  )
  let next_bounce = bounce + 1.0
  let start = (1.0 - @cmath.pow(safe_bounciness, bounce)) /
    (inverse_scale * scale)
  let end = (1.0 - @cmath.pow(safe_bounciness, next_bounce)) /
    (inverse_scale * scale)
  let midpoint = (start + end) * 0.5
  let offset = gradient - midpoint
  let radius = midpoint - start
  -@cmath.pow(1.0 / safe_bounciness, clamped_bounces - bounce) /
  (radius * radius) *
  (offset - radius) *
  (offset + radius)
}

///|
pub fn bezier_curve_ease(
  gradient : Double,
  x1~ : Double = 0.0,
  y1~ : Double = 0.0,
  x2~ : Double = 1.0,
  y2~ : Double = 1.0,
) -> Double {
  if gradient == 0.0 {
    return 0.0
  }
  let x_cubic = 1.0 - 3.0 * x2 + 3.0 * x1
  let x_quadratic = 3.0 * x2 - 6.0 * x1
  let x_linear = 3.0 * x1
  let mut curve_time = gradient
  for _ in 0..<5 {
    let squared_time = curve_time * curve_time
    let x = x_cubic * squared_time * curve_time +
      x_quadratic * squared_time +
      x_linear * curve_time
    let derivative = 3.0 * x_cubic * squared_time +
      2.0 * x_quadratic * curve_time +
      x_linear
    curve_time = curve_time - (x - gradient) / derivative
    curve_time = curve_time.max(0.0).min(1.0)
  }
  let inverse_time = 1.0 - curve_time
  3.0 * inverse_time * inverse_time * curve_time * y1 +
  3.0 * inverse_time * curve_time * curve_time * y2 +
  curve_time * curve_time * curve_time
}

///|
pub fn create_power_ease(power~ : Double = 2.0) -> (Double) -> Double {
  fn(gradient) { power_ease(gradient, power~) }
}

///|
pub fn create_exponential_ease(exponent~ : Double = 2.0) -> (Double) -> Double {
  fn(gradient) { exponential_ease(gradient, exponent~) }
}

///|
pub fn create_back_ease(amplitude~ : Double = 1.0) -> (Double) -> Double {
  fn(gradient) { back_ease(gradient, amplitude~) }
}

///|
pub fn create_elastic_ease(
  oscillations~ : Double = 3.0,
  springiness~ : Double = 3.0,
) -> (Double) -> Double {
  fn(gradient) { elastic_ease(gradient, oscillations~, springiness~) }
}

///|
pub fn create_bounce_ease(
  bounces~ : Double = 3.0,
  bounciness~ : Double = 2.0,
) -> (Double) -> Double {
  fn(gradient) { bounce_ease(gradient, bounces~, bounciness~) }
}

///|
pub fn create_bezier_curve_ease(
  x1~ : Double = 0.0,
  y1~ : Double = 0.0,
  x2~ : Double = 1.0,
  y2~ : Double = 1.0,
) -> (Double) -> Double {
  fn(gradient) { bezier_curve_ease(gradient, x1~, y1~, x2~, y2~) }
}
