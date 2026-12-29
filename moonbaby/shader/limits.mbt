// Shared MAX_LIGHTS ceiling used by the material templates and render UBO
// layouts (upstream src/light/types.ts `MAX_LIGHTS`).

///|
let max_lights_value : Ref[Int32] = Ref::{ val: 16, }

///|
/// Current maximum number of lights baked into shaders and UBO arrays.
pub fn max_lights() -> Int32 {
  max_lights_value.val
}

///|
/// Sets the light cap without validation (the public validated entry point is
/// `core.set_max_lights`).
pub fn set_max_lights_unchecked(n : Int32) -> Unit {
  max_lights_value.val = n
}
