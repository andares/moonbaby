// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/animation/animation-manager.ts, animation-group-task.ts.

///|
pub(all) struct AnimationTaskOptions {
  category : String?
  dispose : ((AnimationManager) -> Unit)?
}

///|
pub(all) struct AnimationManagerOptions {
  engine : EngineContext?
  fixed_delta_ms : Double?
  on_update : ((Double) -> Unit)?
}

///|
pub struct AnimationManager {
  animations : Array[AnimationTask]
  mut fixed_delta_ms : Double
  mut running : Bool
  engine : EngineContext?
  on_update : ((Double) -> Unit)?
  priv id : Int32
  priv mut task_category : String?
  priv mut task_category_handler : ((AnimationManager, Double) -> Bool raise MoonbabyError)?
  priv mut pre_update : ((AnimationManager, Double) -> Unit)?
  priv fades : Array[AnimationWeightFade]
  priv mut fade_hook_active : Bool
  priv mut property_blending : Bool
  priv mut gltf_blending : Bool
  priv mut gltf_blend_scratch : GltfBlendScratch
  priv mut property_mix_scratch : PropertyMixScratch
  priv animation_groups : Array[AnimationGroup]
  priv mut next_animation_group_order : Int32
}

///|
pub struct AnimationTask {
  mut active : Bool
  priv update : (AnimationManager, Double, AnimationTask) -> Unit
  priv dispose : ((AnimationManager) -> Unit)?
  priv category : String?
  priv mut owner : AnimationManager?
}

///|
pub fn create_animation_task(
  update : (AnimationManager, Double, AnimationTask) -> Unit,
  options? : AnimationTaskOptions,
) -> AnimationTask {
  let opts = options.unwrap_or({ category: None, dispose: None, })
  {
    active: true,
    update,
    dispose: opts.dispose,
    category: opts.category,
    owner: None,
  }
}

///|
pub fn create_animation_manager(
  options? : AnimationManagerOptions,
) -> AnimationManager {
  let opts = options.unwrap_or({
    engine: None,
    fixed_delta_ms: None,
    on_update: None,
  })
  {
    animations: [],
    fixed_delta_ms: opts.fixed_delta_ms.unwrap_or(0.0),
    running: false,
    engine: opts.engine,
    on_update: opts.on_update,
    id: next_entity_id(),
    task_category: None,
    task_category_handler: None,
    pre_update: None,
    fades: [],
    fade_hook_active: false,
    property_blending: false,
    gltf_blending: false,
    gltf_blend_scratch: gltf_blend_scratch_new(),
    property_mix_scratch: property_mix_scratch_new(),
    animation_groups: [],
    next_animation_group_order: 0,
  }
}

///|
pub fn set_animation_task_category_handler(
  manager : AnimationManager,
  category : String,
  handler : (AnimationManager, Double) -> Bool raise MoonbabyError,
) -> Unit raise MoonbabyError {
  if category == "" {
    raise animation_error("Animation task category is required.")
  }
  manager.task_category = Some(category)
  manager.task_category_handler = Some(handler)
}

///|
pub fn add_animation_task(
  manager : AnimationManager,
  task : AnimationTask,
) -> Unit raise MoonbabyError {
  match task.owner {
    Some(owner) =>
      if physical_equal(owner, manager) {
        return
      } else {
        raise animation_error(
          "AnimationTask is already attached to another AnimationManager",
        )
      }
    None => ()
  }
  task.active = true
  task.owner = Some(manager)
  manager.animations.push(task)
}

///|
fn animation_task_index(
  manager : AnimationManager,
  task : AnimationTask,
) -> Int32 {
  for i = 0; i < manager.animations.length(); i = i + 1 {
    if physical_equal(manager.animations[i], task) {
      return i
    }
  }
  -1
}

///|
fn animation_remove_task_at(manager : AnimationManager, index : Int32) -> Unit {
  let task = manager.animations[index]
  let _ = manager.animations.remove(index)
  match task.owner {
    Some(owner) if physical_equal(owner, manager) => task.owner = None
    _ => ()
  }
  task.active = false
  match task.dispose {
    Some(dispose) => dispose(manager)
    None => ()
  }
}

///|
pub fn remove_animation_task(
  manager : AnimationManager,
  task : AnimationTask,
) -> Unit {
  let index = animation_task_index(manager, task)
  if index != -1 {
    animation_remove_task_at(manager, index)
  } else {
    match task.owner {
      Some(owner) if physical_equal(owner, manager) => task.owner = None
      _ => ()
    }
    task.active = false
  }
}

///|
pub fn clear_animation_manager(manager : AnimationManager) -> Unit {
  while manager.animations.length() > 0 {
    animation_remove_task_at(manager, manager.animations.length() - 1)
  }
}

///|
pub fn update_animation_manager(
  manager : AnimationManager,
  delta_ms : Double,
) -> Unit raise MoonbabyError {
  let step = if manager.fixed_delta_ms > 0.0 {
    manager.fixed_delta_ms
  } else {
    delta_ms
  }
  if !step.is_finite() || step < 0.0 {
    return
  }
  match manager.pre_update {
    Some(pre) => pre(manager, step)
    None => ()
  }
  if manager.fade_hook_active {
    animation_update_weight_fades(manager, step)
  }
  let handled_category = match
    (manager.task_category, manager.task_category_handler) {
    (Some(category), Some(handler)) =>
      if handler(manager, step) {
        Some(category)
      } else {
        None
      }
    _ => None
  }
  let tasks = manager.animations.copy()
  for task in tasks {
    let in_handled_category = match (handled_category, task.category) {
      (Some(handled), Some(category)) => handled == category
      _ => false
    }
    if task.active && !in_handled_category {
      (task.update)(manager, step, task)
    }
  }
}

///|
/// Autonomous rAF tick boundary used by `web`. The pure layer only applies a
/// step and invokes `on_update`; actual scheduler availability lives in web.
#warnings("-unused_error_type")
pub fn animation_manager_autonomous_tick(
  manager : AnimationManager,
  delta_ms : Double,
) -> Unit raise MoonbabyError {
  let step = if manager.fixed_delta_ms > 0.0 {
    manager.fixed_delta_ms
  } else {
    delta_ms
  }
  try! update_animation_manager(manager, delta_ms)
  match manager.on_update {
    Some(on_update) => on_update(step)
    None => ()
  }
}

///|
pub fn get_animation_groups(
  manager : AnimationManager,
) -> Array[AnimationGroup] {
  manager.animation_groups.copy()
}

///|
fn animation_group_index(
  manager : AnimationManager,
  group : AnimationGroup,
) -> Int32 {
  for i = 0; i < manager.animation_groups.length(); i = i + 1 {
    if physical_equal(manager.animation_groups[i], group) {
      return i
    }
  }
  -1
}

///|
fn animation_group_dispose(
  manager : AnimationManager,
  group : AnimationGroup,
) -> Unit {
  let index = animation_group_index(manager, group)
  if index != -1 {
    let _ = manager.animation_groups.remove(index)
  }
  match group.manager_id {
    Some(id) if id == manager.id => {
      group.manager_id = None
      group.owner_manager = None
      group.owner_task = None
    }
    _ => ()
  }
  // Upstream `_mixerCleanup`: releasing a property group also releases the
  // manager's weighted-pointer scratch (buckets, custom owners and closures).
  match group.driver {
    PropertyDriver(_, _, _, _) =>
      manager.property_mix_scratch = property_mix_scratch_new()
    GltfDriver(_) => manager.gltf_blend_scratch = gltf_blend_scratch_new()
    _ => ()
  }
}

///|
pub fn add_animation_group(
  manager : AnimationManager,
  group : AnimationGroup,
) -> Unit raise MoonbabyError {
  match group.manager_id {
    Some(id) =>
      if id == manager.id {
        return
      } else {
        raise animation_error(
          "AnimationGroup \"" +
          group.name +
          "\" is already attached to another AnimationManager",
        )
      }
    None => ()
  }
  if group.owner_task is None {
    let task = create_animation_task(
      fn(_task_manager, delta_ms, _task) {
        animation_tick_core(group, delta_ms)
      },
      options=AnimationTaskOptions::{
        category: Some("animation-group"),
        dispose: Some(owner_manager => {
          animation_group_dispose(owner_manager, group)
        }),
      },
    )
    group.owner_task = Some(task)
  }
  if !group.has_order {
    group.order = manager.next_animation_group_order
    manager.next_animation_group_order = group.order + 1
    group.has_order = true
  }
  let order = group.order
  let mut group_index = manager.animation_groups.length()
  while group_index > 0 &&
        manager.animation_groups[group_index - 1].order > order {
    group_index -= 1
  }
  manager.animation_groups.insert(group_index, group)
  group.manager_id = Some(manager.id)
  group.owner_manager = Some(manager)
  let task = group.owner_task.unwrap()
  add_animation_task(manager, task)
  // Keep group tasks in stable first-attachment order relative to neighbours,
  // while leaving unrelated manager tasks in place.
  if group_index + 1 < manager.animation_groups.length() {
    let next_task = manager.animation_groups[group_index + 1].owner_task
    match next_task {
      Some(next) => {
        let ti = animation_task_index(manager, task)
        let ni = animation_task_index(manager, next)
        if ti > ni && ni != -1 {
          let moved = manager.animations[ti]
          let _ = manager.animations.remove(ti)
          manager.animations.insert(ni, moved)
        }
      }
      None => ()
    }
  }
}

///|
pub fn add_animation_groups(
  manager : AnimationManager,
  groups : Array[AnimationGroup],
) -> Unit raise MoonbabyError {
  for group in groups {
    add_animation_group(manager, group)
  }
}

///|
pub fn remove_animation_group(
  manager : AnimationManager,
  group : AnimationGroup,
) -> Unit {
  match group.owner_task {
    Some(task) if group.manager_id == Some(manager.id) => {
      remove_animation_task(manager, task)
      return
    }
    _ => ()
  }
  let index = animation_group_index(manager, group)
  if index != -1 {
    let _ = manager.animation_groups.remove(index)
  }
  match group.manager_id {
    Some(id) if id == manager.id => {
      group.manager_id = None
      group.owner_manager = None
    }
    _ => ()
  }
}

///|
pub fn animation_manager_set_running(
  manager : AnimationManager,
  running : Bool,
) -> Unit {
  manager.running = running
}
