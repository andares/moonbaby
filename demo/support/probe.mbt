// Pure probe-gating predicate shared by `Hud::attach_capture` and unit tests.

///|
/// Returns whether a capture may start this frame and, when a capture starts,
/// the next dirty/idle state. Probe mode captures whenever no readback is in
/// flight; normal mode captures the first frame and the frame after user
/// input has settled for `settle_frames` idle frames.
pub fn should_capture(
  pending : Bool,
  dirty : Bool,
  idle : Int32,
  probe : Bool,
  settle_frames : Int32,
) -> (Bool, Bool, Int32) {
  if pending {
    (false, dirty, idle)
  } else if probe || (dirty && idle >= settle_frames) {
    (true, false, idle)
  } else if dirty {
    (false, true, idle + 1)
  } else {
    (false, false, idle)
  }
}
