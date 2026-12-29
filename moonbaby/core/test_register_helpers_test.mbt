// Shared helpers for core black-box tests.

///|
fn register_scene_ready(scene : @core.SceneContext) -> Unit {
  let mut error_message : String? = None
  @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) {
    error_message = Some(@core.decode_error(err))
  })
  match error_message {
    Some(message) => abort("register_scene failed: " + message)
    None => ()
  }
}
