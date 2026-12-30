// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/frame-graph/frame-graph.ts

///|
/// Polymorphic interface that all frame-graph tasks implement: records its GPU
/// state once when the graph is built and executes once per frame.
pub(open) trait Task {
  fn task_id(Self) -> Int32
  fn name(Self) -> String
  fn engine(Self) -> EngineContext
  fn scene(Self) -> SceneContext?
  fn record(Self) -> Unit
  fn execute(Self) -> Int32? = _
  fn preload(Self, on_done~ : () -> Unit, on_error~ : (MoonbabyError) -> Unit) -> Unit = _
  fn dispose(Self) -> Unit
  fn remove_mesh(Self, Mesh) -> Unit = _
}

///|
/// Tasks without a recorded-pass fast path execute nothing.
impl Task with fn execute(_self) -> Int32? {
  None
}

///|
/// Tasks without asynchronous resources complete preload synchronously.
impl Task with fn preload(_self, on_done~, on_error~) -> Unit {
  let _ = on_error
  on_done()
}

///|
/// Tasks that do not own per-mesh resources ignore scene removals.
impl Task with fn remove_mesh(_self, _mesh) -> Unit {

}

///|
/// Anything that owns a frame graph: a `FrameGraph` itself or a `SceneContext`
/// (upstream's `addTask(target: FrameGraph | SceneContext, task)` union).
pub(open) trait TaskTarget {
  fn target_frame_graph(Self) -> FrameGraph
}

///|
/// An ordered task list that is built once and executed every frame.
pub struct FrameGraph {
  tasks : Array[&Task]
  mut built : Bool
}

///|
/// Creates an empty standalone frame graph.
pub fn FrameGraph::new() -> FrameGraph {
  { tasks: [], built: false, }
}

///|
/// Build (or rebuild) every task in execute order.
pub fn FrameGraph::build(self : FrameGraph) -> Unit {
  for task in self.tasks {
    task.record()
  }
  self.built = true
}

///|
/// Execute every task. Returns the total draw-call count.
pub fn FrameGraph::execute(self : FrameGraph) -> Int32 {
  let mut draws = 0
  for task in self.tasks {
    match task.execute() {
      Some(count) => draws += count
      None => ()
    }
  }
  draws
}

///|
/// Runs every task's preload hook and calls `on_done` once all complete. The
/// first error is forwarded to `on_error`; later completions are ignored.
pub fn FrameGraph::preload(
  self : FrameGraph,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  let tasks = self.tasks.copy()
  if tasks.length() == 0 {
    on_done()
    return
  }
  let remaining = Ref::{ val: tasks.length(), }
  let failed = Ref::{ val: false, }
  for task in tasks {
    task.preload(
      on_done=fn() {
        if failed.val {
          return
        }
        remaining.val = remaining.val - 1
        if remaining.val == 0 {
          on_done()
        }
      },
      on_error=fn(err) {
        if !failed.val {
          failed.val = true
          on_error(err)
        }
      },
    )
  }
}

///|
/// Free all GPU resources owned by this frame graph.
pub fn FrameGraph::dispose(self : FrameGraph) -> Unit {
  for task in self.tasks {
    task.dispose()
  }
  self.tasks.clear()
  self.built = false
}

///|
pub impl TaskTarget for FrameGraph with fn target_frame_graph(self) -> FrameGraph {
  self
}

///|
fn task_index(tasks : Array[&Task], needle : &Task) -> Int32 {
  let mut index = -1
  for i in 0..<tasks.length() {
    if tasks[i].task_id() == needle.task_id() {
      index = i
    }
  }
  index
}

///|
/// Adds a task at the END of execute order.
pub fn add_task(target : &TaskTarget, task : &Task) -> Unit {
  target.target_frame_graph().tasks.push(task)
}

///|
/// Inserts a task immediately AFTER another task in execute order. If `after`
/// is not found, the task is appended at the end.
pub fn add_task_after(
  target : &TaskTarget,
  task : &Task,
  after : &Task,
) -> Unit {
  let graph = target.target_frame_graph()
  let index = task_index(graph.tasks, after)
  if index >= 0 {
    graph.tasks.insert(index + 1, task)
  } else {
    graph.tasks.push(task)
  }
}

///|
/// Inserts a task BEFORE another task in execute order. If `before` is not
/// found, the task is appended at the end.
pub fn add_task_before(
  target : &TaskTarget,
  task : &Task,
  before : &Task,
) -> Unit {
  let graph = target.target_frame_graph()
  let index = task_index(graph.tasks, before)
  if index >= 0 {
    graph.tasks.insert(index, task)
  } else {
    graph.tasks.push(task)
  }
}

///|
/// Inserts a task at the START of execute order.
pub fn add_task_at_start(target : &TaskTarget, task : &Task) -> Unit {
  target.target_frame_graph().tasks.insert(0, task)
}
