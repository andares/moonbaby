// ESM Gaussian blur WGSL generation (pinned upstream shadow-blur shaders).

///|
let shadow_blur_vertex_wgsl : String = "struct c{@builtin(position) clipPos:vec4<f32>,@location(0) sampleCenter:vec2<f32>}@vertex fn main(@builtin(vertex_index) d:u32)->c{var e=array<vec2<f32>,3>(vec2<f32>(-1.0,-1.0),vec2<f32>(3.0,-1.0),vec2<f32>(-1.0,3.0));var a:c;let b=e[d];a.clipPos=vec4<f32>(b,0.0,1.0);a.sampleCenter=b*vec2<f32>(0.5,-0.5)+0.5;return a;}"

///|
fn shadow_nearest_best_kernel(ideal : Double) -> Int32 {
  let v = @double.round(if ideal < 1.0 { 1.0 } else { ideal }).to_int()
  let candidate = v / 4 * 4 + 1
  if candidate < 3 {
    3
  } else {
    candidate
  }
}

///|
fn shadow_gaussian_weight(x : Double) -> Double {
  let sigma = 1.0 / 3.0
  let denom = 2.0 * sigma * sigma
  @cmath.exp(-(x * x) / denom) / ((2.0 * 3.14159265358979323846).sqrt() * sigma)
}

///|
fn shadow_pad10(text : String) -> String {
  let mut out = text
  while out.length() < 10 {
    out = "0" + out
  }
  out
}

///|
/// Formats like JavaScript `Number.prototype.toPrecision(10)` used by the
/// pinned upstream blur shader generator.
fn shadow_wgsl_float(value : Double) -> String {
  let n = if value == 0.0 { 0.0 } else { value }
  if n == 0.0 {
    return "0.000000000"
  }
  let negative = n < 0.0
  let a = n.abs()
  let mut exp = @cmath.log10(a).floor().to_int()
  let mut rounded = @double.round(a * @cmath.pow(10.0, (9 - exp).to_double()))
  if rounded >= 10000000000.0 {
    exp += 1
    rounded = @double.round(a * @cmath.pow(10.0, (9 - exp).to_double()))
  }
  let digits = shadow_pad10(rounded.to_int64().to_string())
  let sign = if negative { "-" } else { "" }
  let body = if exp >= 10 || exp <= -7 {
    let frac = "." + digits[1:].to_owned()
    let exp_text = if exp >= 0 {
      "e+" + exp.to_string()
    } else {
      "e" + exp.to_string()
    }
    digits[:1].to_owned() + frac + exp_text
  } else if exp >= 0 {
    let int_len = exp + 1
    if int_len >= digits.length() {
      digits
    } else {
      digits[:int_len].to_owned() + "." + digits[int_len:].to_owned()
    }
  } else {
    let zeros = -exp - 1
    let mut out = "0."
    for _ in 0..<zeros {
      out += "0"
    }
    out + digits
  }
  sign + body
}

///|
fn shadow_blur_fragment_wgsl(blur_kernel : Double) -> String {
  let n = shadow_nearest_best_kernel(blur_kernel)
  let center = (n - 1) / 2
  let offsets = FixedArray::make(n, 0.0)
  let weights = FixedArray::make(n, 0.0)
  let mut total = 0.0
  for i in 0..<n {
    let u = i.to_double() / (n - 1).to_double()
    let w = shadow_gaussian_weight(u * 2.0 - 1.0)
    offsets[i] = (i - center).to_double()
    weights[i] = w
    total += w
  }
  for i in 0..<n {
    weights[i] = weights[i] / total
  }
  let linear_offsets : Array[Double] = []
  let linear_weights : Array[Double] = []
  let mut i = 0
  while i <= center {
    let j = if i + 1 < center { i + 1 } else { center }
    if i == j {
      linear_offsets.push(offsets[i])
      linear_weights.push(weights[i])
    } else {
      let shared = j == center
      let w_linear = weights[i] + weights[j] * (if shared { 0.5 } else { 1.0 })
      let off_linear = offsets[i] + 1.0 / (1.0 + weights[i] / weights[j])
      linear_offsets.push(off_linear)
      linear_offsets.push(-off_linear)
      linear_weights.push(w_linear)
      linear_weights.push(w_linear)
    }
    i += 2
  }
  let count = linear_offsets.length()
  let mut off_text = ""
  for idx, v in linear_offsets {
    if idx > 0 {
      off_text += ","
    }
    off_text += shadow_wgsl_float(v)
  }
  let mut weight_text = ""
  for idx, v in linear_weights {
    if idx > 0 {
      weight_text += ","
    }
    weight_text += shadow_wgsl_float(v)
  }
  "struct BlurParams{delta:vec2<f32>,_pad:vec2<f32>,};@group(0)@binding(0)var<uniform>params:BlurParams;@group(0)@binding(1)var srcTex:texture_2d<f32>;@group(0)@binding(2)var srcSampler:sampler;const OFFSETS=array<f32," +
  count.to_string() +
  ">(" +
  off_text +
  ");const WEIGHTS=array<f32," +
  count.to_string() +
  ">(" +
  weight_text +
  ");@fragment fn main(@location(0)sampleCenter:vec2<f32>)->@location(0)vec4<f32>{var blend=vec4<f32>(0.0);for(var i=0u;i<" +
  count.to_string() +
  "u;i=i+1u){blend+=textureSample(srcTex,srcSampler,sampleCenter+params.delta*OFFSETS[i])*WEIGHTS[i];}return blend;}"
}
