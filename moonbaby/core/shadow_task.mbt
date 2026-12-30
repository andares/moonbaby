// Scene-owned shadow scheduling task and generator preload/readiness helpers.

///|
pub struct ShadowTask {
  id : Int32
  engine : EngineContext
  scene : SceneContext
}

///|
fn scene_shadow_generators(scene : SceneContext) -> Array[ShadowGenerator] {
  let out : Array[ShadowGenerator] = []
  let seen : Array[Int32] = []
  for sg in scene.shadow_generators {
    if !seen.contains(sg.id) {
      seen.push(sg.id)
      out.push(sg)
    }
  }
  for light in scene.lights {
    match light.shadow_generator() {
      Some(sg) =>
        if !seen.contains(sg.id) {
          seen.push(sg.id)
          out.push(sg)
        }
      None => ()
    }
  }
  out
}

///|
fn ensure_shadow_task(scene : SceneContext) -> Unit {
  for task in scene.frame_graph.tasks {
    if task.name() == "shadow" {
      return
    }
  }
  let task = ShadowTask::{
    id: next_entity_id(),
    engine: scene.surface.engine,
    scene,
  }
  let trait_task : &Task = task
  scene.frame_graph.tasks.insert(0, trait_task)
}

///|
impl Task for ShadowTask with fn task_id(self) -> Int32 {
  self.id
}

///|
impl Task for ShadowTask with fn name(self) -> String {
  let _ = self
  "shadow"
}

///|
impl Task for ShadowTask with fn engine(self) -> EngineContext {
  self.engine
}

///|
impl Task for ShadowTask with fn scene(self) -> SceneContext? {
  Some(self.scene)
}

///|
impl Task for ShadowTask with fn preload(
  self,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  for sg in scene_shadow_generators(self.scene) {
    sg.ready = true
    sg.failed = false
    sg.last_error = None
    settle_ready_waiters(sg)
  }
  let _ = on_error
  on_done()
}

///|
impl Task for ShadowTask with fn record(self) -> Unit {
  let _ = self
}

///|
impl Task for ShadowTask with fn execute(self) -> Int32? {
  let mut draws = 0
  for sg in scene_shadow_generators(self.scene) {
    draws += render_shadow_generator(self.engine, sg)
  }
  Some(draws)
}

///|
impl Task for ShadowTask with fn dispose(self) -> Unit {
  for sg in scene_shadow_generators(self.scene) {
    drop_shadow_generator_task_state(sg)
  }
}

///|
fn drop_shadow_generator_task_state(sg : ShadowGenerator) -> Unit {
  match sg.task_state {
    Some(state) => {
      sg.task_state = None
      dispose_shadow_generator_task_state(sg.engine, state)
    }
    None => ()
  }
}

///|
fn dispose_shadow_generator(sg : ShadowGenerator) -> Unit {
  if sg.resources_disposed {
    return
  }
  sg.resources_disposed = true
  drop_shadow_generator_task_state(sg)
  sg.dispose_resources()
}

///|
fn mark_shadow_casters_dirty(
  scene : SceneContext,
  material : @material.Material,
) -> Unit {
  for sg in scene_shadow_generators(scene) {
    for mesh in sg.casters {
      match mesh.material {
        Some(visible) => {
          let terminal = @material.resolve_shadow_caster_material(visible)
          if @material.materials_equal(terminal, material) ||
            @material.materials_equal(visible, material) {
            sg.needs_render = true
          }
        }
        None => ()
      }
    }
  }
}
