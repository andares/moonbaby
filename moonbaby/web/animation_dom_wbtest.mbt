// White-box coverage for animation manager loop guard.

///|
test "animation manager loop tick returns when manager is not running" {
  let manager = @core.create_animation_manager()
  @core.animation_manager_set_running(manager, false)
  let state_loop = AnimationManagerLoop::{
    manager,
    handle: 0,
    last_time: 0.0,
    running: true,
  }
  state_loop.tick(16.0)
  assert_eq(state_loop.handle, 0)
}
