// The platform seam of the facade. `mount` only talks to the engine through
// this trait so the orchestration is testable in Node (`@gpu/mock` + a stub)
// while production code uses `WebPlatform`.

///|
/// Platform capabilities required to mount a scene from JavaScript.
pub(open) trait FacadePlatform {
  /// Creates the engine for `canvas` (`SurfaceOptions::new(msaa_samples=4)`).
  fn create_engine(
    Self,
    @js.JsValue,
    (@core.EngineContext) -> Unit,
    (@core.MoonbabyError) -> Unit,
  ) -> Unit
  /// Loads a glTF/GLB URL into an `AssetContainer`.
  fn load_gltf(
    Self,
    @core.EngineContext,
    String,
    (@core.AssetContainer) -> Unit,
    (@core.MoonbabyError) -> Unit,
  ) -> Unit
  /// Loads a `.hdr` or `.env` environment onto the (not yet registered) scene.
  fn load_environment(
    Self,
    @core.SceneContext,
    EnvironmentKind,
    String,
    (@texture.EnvironmentTextures) -> Unit,
    (@core.MoonbabyError) -> Unit,
  ) -> Unit
  /// Attaches orbit controls and returns their detach function.
  fn attach_control(
    Self,
    @core.ArcRotateCamera,
    @js.JsValue,
    @core.SceneContext,
  ) -> () -> Unit
  fn start_engine(Self, @core.EngineContext) -> Unit
  fn stop_engine(Self, @core.EngineContext) -> Unit
  fn resize_engine(Self, @core.EngineContext) -> Unit
  fn start_animation_manager(Self, @core.AnimationManager) -> Unit raise @core.MoonbabyError
  fn stop_animation_manager(Self, @core.AnimationManager) -> Unit
  fn pick_async(
    Self,
    @picking.GpuPicker,
    Double,
    Double,
    (@picking.PickingInfo) -> Unit,
    (@core.MoonbabyError) -> Unit,
  ) -> Unit
  fn add_canvas_click_listener(Self, @js.JsValue, (@js.JsValue) -> Unit) -> Unit
  fn remove_canvas_click_listener(Self, @js.JsValue, (@js.JsValue) -> Unit) -> Unit
  /// CSS-space `(x, y)` of a click event relative to the canvas.
  fn click_position(Self, @js.JsValue, @js.JsValue) -> (Double, Double)
}
