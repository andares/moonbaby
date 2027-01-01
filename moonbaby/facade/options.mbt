// JavaScript option-object parsing and validation for `mount` and the app
// methods. Every accepted value is converted into a typed MoonBit struct;
// malformed input raises `FacadeError::InvalidOption` (which `mount` rejects
// the returned promise with, `code: -1`).

///|
fn invalid(field : String, detail : String) -> FacadeError {
  FacadeError::InvalidOption(field + " " + detail)
}

///|
fn opt_field(obj : @js.JsValue, key : String) -> @js.JsValue? {
  let value = obj.get(key)
  if value.is_nullish() {
    None
  } else {
    Some(value)
  }
}

///|
fn require_object(
  value : @js.JsValue,
  field : String,
) -> @js.JsValue raise FacadeError {
  if !js_is_plain_object(value) {
    raise invalid(field, "must be an object")
  }
  value
}

///|
fn require_array(
  value : @js.JsValue,
  field : String,
) -> @js.JsValue raise FacadeError {
  if !js_is_array(value) {
    raise invalid(field, "must be an array")
  }
  value
}

///|
fn number_from(value : @js.JsValue, field : String) -> Double raise FacadeError {
  if js_typeof(value) != "number" || !js_is_finite(value) {
    raise invalid(field, "must be a finite number")
  }
  value.as_double()
}

///|
fn int_from(value : @js.JsValue, field : String) -> Int32 raise FacadeError {
  if js_typeof(value) != "number" || !js_is_integer(value) {
    raise invalid(field, "must be an integer")
  }
  let number = value.as_double()
  // JsValue::as_int uses JavaScript `| 0`; reject out-of-range input instead
  // of silently wrapping a large integer into an unrelated Int32 value.
  if number < -2147483648.0 || number > 2147483647.0 {
    raise invalid(field, "must be a 32-bit integer")
  }
  value.as_int()
}

///|
fn bool_from(value : @js.JsValue, field : String) -> Bool raise FacadeError {
  if js_typeof(value) != "boolean" {
    raise invalid(field, "must be a boolean")
  }
  value.as_bool()
}

///|
fn string_from(value : @js.JsValue, field : String) -> String raise FacadeError {
  if js_typeof(value) != "string" {
    raise invalid(field, "must be a string")
  }
  value.as_string()
}

///|
fn opt_string(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> String? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => Some(string_from(value, field))
  }
}

///|
fn opt_number(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> Double? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => Some(number_from(value, field))
  }
}

///|
fn opt_int(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> Int32? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => Some(int_from(value, field))
  }
}

///|
fn opt_bool(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> Bool? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => Some(bool_from(value, field))
  }
}

///|
fn opt_object(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> @js.JsValue? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => Some(require_object(value, field))
  }
}

///|
fn opt_array(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> @js.JsValue? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => Some(require_array(value, field))
  }
}

///|
fn parse_numbers(
  value : @js.JsValue,
  field : String,
  count : Int32,
) -> FixedArray[Double] raise FacadeError {
  let arr = require_array(value, field)
  if js_array_length(arr) != count {
    raise invalid(
      field,
      "must be an array of " + count.to_string() + " numbers",
    )
  }
  let out = FixedArray::make(count, 0.0)
  for i = 0; i < count; i = i + 1 {
    out[i] = number_from(js_array_get(arr, i), field)
  }
  out
}

///|
fn parse_vec3(
  value : @js.JsValue,
  field : String,
) -> @math.Vec3 raise FacadeError {
  let nums = parse_numbers(value, field, 3)
  @math.Vec3::{ x: nums[0], y: nums[1], z: nums[2], }
}

///|
fn opt_vec3(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> @math.Vec3? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => Some(parse_vec3(value, field))
  }
}

///|
fn opt_vec3_tuple(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> (Double, Double, Double)? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => {
      let nums = parse_numbers(value, field, 3)
      Some((nums[0], nums[1], nums[2]))
    }
  }
}

///|
fn opt_quat_tuple(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> (Double, Double, Double, Double)? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => {
      let nums = parse_numbers(value, field, 4)
      Some((nums[0], nums[1], nums[2], nums[3]))
    }
  }
}

///|
fn opt_pair(
  obj : @js.JsValue,
  key : String,
  field : String,
) -> (Double, Double)? raise FacadeError {
  match opt_field(obj, key) {
    None => None
    Some(value) => {
      let nums = parse_numbers(value, field, 2)
      Some((nums[0], nums[1]))
    }
  }
}

///|
fn hex_digit(c : Char, field : String) -> Double raise FacadeError {
  let code = c.to_int()
  if code >= 48 && code <= 57 {
    (code - 48).to_double()
  } else if code >= 97 && code <= 102 {
    (code - 87).to_double()
  } else if code >= 65 && code <= 70 {
    (code - 55).to_double()
  } else {
    raise invalid(field, "has an invalid hex digit")
  }
}

///|
fn hex_byte(
  chars : Array[Char],
  index : Int32,
  field : String,
) -> Double raise FacadeError {
  (hex_digit(chars[index], field) * 16.0 + hex_digit(chars[index + 1], field)) /
  255.0
}

///|
/// Parses `#rgb`, `#rrggbb` or `#rrggbbaa` into non-premultiplied RGBA 0..1.
pub fn parse_css_color(
  text : String,
  field : String,
) -> @math.Color4 raise FacadeError {
  let body = match text.strip_prefix("#") {
    Some(rest) => rest.to_owned()
    None => raise invalid(field, "must be a hex color like #rrggbb")
  }
  let chars = body.to_array()
  match chars.length() {
    3 =>
      @math.Color4::{
        r: hex_digit(chars[0], field) * 17.0 / 255.0,
        g: hex_digit(chars[1], field) * 17.0 / 255.0,
        b: hex_digit(chars[2], field) * 17.0 / 255.0,
        a: 1.0,
      }
    6 =>
      @math.Color4::{
        r: hex_byte(chars, 0, field),
        g: hex_byte(chars, 2, field),
        b: hex_byte(chars, 4, field),
        a: 1.0,
      }
    8 =>
      @math.Color4::{
        r: hex_byte(chars, 0, field),
        g: hex_byte(chars, 2, field),
        b: hex_byte(chars, 4, field),
        a: hex_byte(chars, 6, field),
      }
    _ => raise invalid(field, "must be #rgb, #rrggbb or #rrggbbaa")
  }
}

///|
fn color3_of(color : @math.Color4) -> @math.Color3 {
  @math.Color3::{ r: color.r, g: color.g, b: color.b, }
}

///|
pub fn parse_camera_spec(
  value : @js.JsValue,
  field : String,
) -> CameraSpec raise FacadeError {
  let obj = require_object(value, field)
  {
    alpha: opt_number(obj, "alpha", field + ".alpha"),
    beta: opt_number(obj, "beta", field + ".beta"),
    radius: opt_number(obj, "radius", field + ".radius"),
    target: opt_vec3(obj, "target", field + ".target"),
  }
}

///|
fn parse_environment_spec(
  url : String,
  field : String,
) -> EnvironmentSpec raise FacadeError {
  if url == "" {
    raise invalid(field, "must not be empty")
  }
  let kind = if url.to_lower().has_suffix(".env") {
    EnvironmentKind::EnvFile
  } else {
    EnvironmentKind::Hdr
  }
  { url, kind, }
}

///|
fn parse_animation_spec(
  value : @js.JsValue,
  field : String,
) -> AnimationSpec raise FacadeError {
  let obj = require_object(value, field)
  let autoplay = match opt_bool(obj, "autoplay", field + ".autoplay") {
    Some(v) => v
    None => true
  }
  {
    autoplay,
    clip: opt_string(obj, "clip", field + ".clip"),
    looping: opt_bool(obj, "loop", field + ".loop"),
  }
}

///|
fn parse_tone_mapping_spec(
  value : @js.JsValue,
  field : String,
) -> ToneMappingSpec raise FacadeError {
  let obj = require_object(value, field)
  {
    exposure: opt_number(obj, "exposure", field + ".exposure"),
    contrast: opt_number(obj, "contrast", field + ".contrast"),
  }
}

///|
pub fn parse_material_spec(
  value : @js.JsValue,
  field : String,
) -> MaterialSpec raise FacadeError {
  let obj = require_object(value, field)
  let type_name = match opt_string(obj, "type", field + ".type") {
    Some(t) => t
    None => raise invalid(field + ".type", "is required")
  }
  let kind = if type_name == "pbr" {
    MaterialType::Pbr
  } else if type_name == "standard" {
    MaterialType::Standard
  } else {
    raise invalid(field + ".type", "must be \"pbr\" or \"standard\"")
  }
  let base_color = match opt_string(obj, "baseColor", field + ".baseColor") {
    None => None
    Some(text) => Some(parse_css_color(text, field + ".baseColor"))
  }
  let emissive = match opt_string(obj, "emissive", field + ".emissive") {
    None => None
    Some(text) => {
      let color = parse_css_color(text, field + ".emissive")
      Some(color3_of(color))
    }
  }
  {
    kind,
    base_color,
    metallic: opt_number(obj, "metallic", field + ".metallic"),
    roughness: opt_number(obj, "roughness", field + ".roughness"),
    emissive,
    alpha: opt_number(obj, "alpha", field + ".alpha"),
  }
}

///|
fn parse_primitive_spec(
  value : @js.JsValue,
  field : String,
) -> PrimitiveSpec raise FacadeError {
  let obj = require_object(value, field)
  let kind = match opt_string(obj, "kind", field + ".kind") {
    Some(k) => k
    None => raise invalid(field + ".kind", "is required")
  }
  let shape = match kind {
    "sphere" =>
      PrimitiveShape::Sphere(
        @mesh.SphereOptions::new(
          segments?=opt_int(obj, "segments", field + ".segments"),
          diameter?=opt_number(obj, "diameter", field + ".diameter"),
          diameter_x?=opt_number(obj, "diameterX", field + ".diameterX"),
          diameter_y?=opt_number(obj, "diameterY", field + ".diameterY"),
          diameter_z?=opt_number(obj, "diameterZ", field + ".diameterZ"),
        ),
      )
    "box" =>
      PrimitiveShape::Box(
        @mesh.BoxOptions::new(
          size?=opt_number(obj, "size", field + ".size"),
          width?=opt_number(obj, "width", field + ".width"),
          height?=opt_number(obj, "height", field + ".height"),
          depth?=opt_number(obj, "depth", field + ".depth"),
        ),
      )
    "ground" =>
      PrimitiveShape::Ground(
        @mesh.GroundOptions::new(
          width?=opt_number(obj, "width", field + ".width"),
          height?=opt_number(obj, "height", field + ".height"),
          subdivisions?=opt_int(obj, "subdivisions", field + ".subdivisions"),
          min_height?=opt_number(obj, "minHeight", field + ".minHeight"),
          max_height?=opt_number(obj, "maxHeight", field + ".maxHeight"),
          uv_scale?=opt_pair(obj, "uvScale", field + ".uvScale"),
        ),
      )
    "plane" =>
      PrimitiveShape::Plane(
        @mesh.PlaneOptions::new(
          size?=opt_number(obj, "size", field + ".size"),
          width?=opt_number(obj, "width", field + ".width"),
          height?=opt_number(obj, "height", field + ".height"),
        ),
      )
    "torus" =>
      PrimitiveShape::Torus(
        @mesh.TorusOptions::new(
          diameter?=opt_number(obj, "diameter", field + ".diameter"),
          thickness?=opt_number(obj, "thickness", field + ".thickness"),
          tessellation?=opt_int(obj, "tessellation", field + ".tessellation"),
        ),
      )
    _ =>
      raise invalid(
        field + ".kind",
        "must be one of \"sphere\", \"box\", \"ground\", \"plane\" or \"torus\"",
      )
  }
  let material = match opt_object(obj, "material", field + ".material") {
    None => None
    Some(value) => Some(parse_material_spec(value, field + ".material"))
  }
  {
    shape,
    position: opt_vec3_tuple(obj, "position", field + ".position"),
    rotation: opt_quat_tuple(obj, "rotation", field + ".rotation"),
    scale: opt_vec3_tuple(obj, "scale", field + ".scale"),
    material,
  }
}

///|
/// Parses the JS `mount` options object (or `undefined` / `null` for defaults).
pub fn parse_mount_options(
  options : @js.JsValue,
) -> MountOptions raise FacadeError {
  if options.is_nullish() {
    return {
      model: None,
      environment: None,
      camera: None,
      shadows: false,
      background: None,
      primitives: [],
      animation: AnimationSpec::{ autoplay: true, clip: None, looping: None, },
      tone_mapping: None,
      on_pick: None,
    }
  }
  let obj = require_object(options, "options")
  let model = opt_string(obj, "model", "model")
  let environment = match opt_string(obj, "environment", "environment") {
    None => None
    Some(url) => Some(parse_environment_spec(url, "environment"))
  }
  let camera = match opt_object(obj, "camera", "camera") {
    None => None
    Some(value) => Some(parse_camera_spec(value, "camera"))
  }
  let shadows = match opt_bool(obj, "shadows", "shadows") {
    Some(v) => v
    None => false
  }
  let background = match opt_string(obj, "background", "background") {
    None => None
    Some(text) => {
      let color = parse_css_color(text, "background")
      Some(@gpu.Color::new(color.r, color.g, color.b, a=color.a))
    }
  }
  let primitives = match opt_array(obj, "primitives", "primitives") {
    None => []
    Some(arr) => {
      let out : Array[PrimitiveSpec] = []
      let len = js_array_length(arr)
      for i = 0; i < len; i = i + 1 {
        out.push(
          parse_primitive_spec(
            js_array_get(arr, i),
            "primitives[" + i.to_string() + "]",
          ),
        )
      }
      out
    }
  }
  let animation = match opt_object(obj, "animation", "animation") {
    None => AnimationSpec::{ autoplay: true, clip: None, looping: None, }
    Some(value) => parse_animation_spec(value, "animation")
  }
  let tone_mapping = match opt_object(obj, "toneMapping", "toneMapping") {
    None => None
    Some(value) => Some(parse_tone_mapping_spec(value, "toneMapping"))
  }
  let on_pick = match opt_field(obj, "onPick") {
    None => None
    Some(value) => {
      if js_typeof(value) != "function" {
        raise invalid("onPick", "must be a function")
      }
      Some(value)
    }
  }
  {
    model,
    environment,
    camera,
    shadows,
    background,
    primitives,
    animation,
    tone_mapping,
    on_pick,
  }
}
