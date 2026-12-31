// Consumes every generated animation golden case (pinned upstream runtime).

///|
test "upstream animation numeric goldens" {
  assert_true(@core.animation_golden_numbers.length() > 0)
  for golden in @core.animation_golden_numbers {
    let actual = match golden.func_name {
      "circle" => @core.circle_ease(golden.input)
      "quadratic" => @core.quadratic_ease(golden.input)
      "cubic" => @core.cubic_ease(golden.input)
      "quartic" => @core.quartic_ease(golden.input)
      "quintic" => @core.quintic_ease(golden.input)
      "sine" => @core.sine_ease(golden.input)
      "power" => @core.power_ease(golden.input, power=2.0)
      "exponential" => @core.exponential_ease(golden.input, exponent=2.0)
      "back" => @core.back_ease(golden.input, amplitude=1.0)
      "elastic" =>
        @core.elastic_ease(golden.input, oscillations=3.0, springiness=3.0)
      "bounce" => @core.bounce_ease(golden.input, bounces=3.0, bounciness=2.0)
      "bezier" =>
        @core.bezier_curve_ease(golden.input, x1=0.25, y1=0.1, x2=0.75, y2=0.9)
      "factory_power" => @core.create_power_ease(power=2.0)(golden.input)
      "factory_bounce" =>
        @core.create_bounce_ease(bounces=3.0, bounciness=2.0)(golden.input)
      name => abort("unconsumed animation golden function: " + name)
    }
    assert_true(
      (actual - golden.value).abs() < 1.0e-5,
      msg="animation golden mismatch " +
        golden.id +
        ": " +
        actual.to_string() +
        " vs " +
        golden.value.to_string(),
    )
  }
}

///|
test "upstream sampler goldens" {
  assert_true(@core.animation_golden_samplers.length() > 0)
  for golden in @core.animation_golden_samplers {
    let interpolation = match golden.interpolation {
      0 => @core.AnimationInterpolation::Linear
      1 => @core.AnimationInterpolation::Step
      _ => @core.AnimationInterpolation::CubicSpline
    }
    let sampler = @core.AnimationSampler::{
      input: golden.input,
      output: golden.output,
      interpolation,
    }
    let out = FixedArray::make(golden.stride, 0.0)
    if golden.property {
      @core.evaluate_property_sampler(
        sampler,
        golden.t,
        golden.stride,
        golden.is_quat,
        if golden.eased {
          Some(@core.quadratic_ease)
        } else {
          None
        },
        out,
        0,
      )
    } else {
      @core.evaluate_sampler(
        sampler,
        golden.t,
        golden.stride,
        golden.is_quat,
        out,
        0,
      )
    }
    for i, expected in golden.expected {
      assert_true(
        (out[i] - expected).abs() < 1.0e-5,
        msg="sampler golden mismatch " +
          golden.id +
          "[" +
          i.to_string() +
          "]: " +
          out[i].to_string() +
          " vs " +
          expected.to_string(),
      )
    }
  }
}
