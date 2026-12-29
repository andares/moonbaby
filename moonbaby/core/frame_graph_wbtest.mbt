// White-box tests for frame-graph task ordering, using local task
// implementations (external packages can implement `Task` too).

///|
struct CountingTask {
  id : Int32
  label : String
  engine : EngineContext
  events : Array[String]
  execute_result : Int32?
}

///|
impl Task for CountingTask with fn task_id(self) -> Int32 {
  self.id
}

///|
impl Task for CountingTask with fn name(self) -> String {
  self.label
}

///|
impl Task for CountingTask with fn engine(self) -> EngineContext {
  self.engine
}

///|
impl Task for CountingTask with fn scene(_self) -> SceneContext? {
  None
}

///|
impl Task for CountingTask with fn record(self) -> Unit {
  self.events.push(self.label + ":record")
}

///|
impl Task for CountingTask with fn execute(self) -> Int32? {
  self.events.push(self.label + ":execute")
  self.execute_result
}

///|
impl Task for CountingTask with fn dispose(self) -> Unit {
  self.events.push(self.label + ":dispose")
}

///|
struct SilentTask {
  id : Int32
  engine : EngineContext
  events : Array[String]
}

///|
impl Task for SilentTask with fn task_id(self) -> Int32 {
  self.id
}

///|
impl Task for SilentTask with fn name(_self) -> String {
  "silent"
}

///|
impl Task for SilentTask with fn engine(self) -> EngineContext {
  self.engine
}

///|
impl Task for SilentTask with fn scene(_self) -> SceneContext? {
  None
}

///|
impl Task for SilentTask with fn record(self) -> Unit {
  self.events.push("silent:record")
}

///|
impl Task for SilentTask with fn dispose(self) -> Unit {
  self.events.push("silent:dispose")
}

///|
fn wb_engine() -> EngineContext {
  let mock = @mock.MockBackend::new()
  let engine_ref : Ref[EngineContext?] = { val: None, }
  create_engine_with(
    mock.gpu(),
    mock.surface(),
    on_done=fn(engine) { engine_ref.val = Some(engine) },
    on_error=fn(_err) { () },
  )
  engine_ref.val.unwrap()
}

///|
fn wb_task(
  id : Int32,
  label : String,
  engine : EngineContext,
  events : Array[String],
  execute_result : Int32?,
) -> CountingTask {
  { id, label, engine, events, execute_result, }
}

///|
fn wb_labels(graph : FrameGraph) -> String {
  let mut out = ""
  for task in graph.tasks {
    out = out + task.name() + ","
  }
  out
}

///|
test "frame graph insertion keeps the requested order" {
  let engine = wb_engine()
  let events : Array[String] = []
  let graph = FrameGraph::new()
  assert_eq(graph.built, false)
  let a = wb_task(1, "a", engine, events, Some(1))
  let b = wb_task(2, "b", engine, events, Some(2))
  let c = wb_task(3, "c", engine, events, None)
  let d = wb_task(4, "d", engine, events, None)
  let e = wb_task(5, "e", engine, events, None)
  let target : &TaskTarget = graph
  let a_ref : &Task = a
  let b_ref : &Task = b
  let c_ref : &Task = c
  let d_ref : &Task = d
  let e_ref : &Task = e
  add_task(target, a_ref)
  add_task(target, b_ref)
  assert_eq(wb_labels(graph), "a,b,")
  add_task_after(target, c_ref, a_ref)
  assert_eq(wb_labels(graph), "a,c,b,")
  add_task_before(target, d_ref, b_ref)
  assert_eq(wb_labels(graph), "a,c,d,b,")
  add_task_at_start(target, e_ref)
  assert_eq(wb_labels(graph), "e,a,c,d,b,")
  // Unknown anchors fall back to appending.
  let orphan = wb_task(6, "orphan", engine, events, None)
  let orphan_ref : &Task = orphan
  let stranger = wb_task(7, "stranger", engine, events, None)
  let stranger_ref : &Task = stranger
  add_task_after(target, orphan_ref, stranger_ref)
  add_task_before(target, stranger_ref, orphan_ref)
  assert_eq(wb_labels(graph), "e,a,c,d,b,stranger,orphan,")
  let extra = wb_task(8, "extra", engine, events, None)
  let missing = wb_task(9, "missing", engine, events, None)
  let extra_ref : &Task = extra
  let missing_ref : &Task = missing
  add_task_before(target, extra_ref, missing_ref)
  assert_eq(wb_labels(graph), "e,a,c,d,b,stranger,orphan,extra,")
}

///|
test "frame graph builds, executes and disposes its tasks" {
  let engine = wb_engine()
  let events : Array[String] = []
  let graph = FrameGraph::new()
  let a = wb_task(1, "a", engine, events, Some(2))
  let silent = SilentTask::{ id: 2, engine, events, }
  let b = wb_task(3, "b", engine, events, Some(3))
  let target : &TaskTarget = graph
  let a_ref : &Task = a
  let silent_ref : &Task = silent
  let b_ref : &Task = b
  add_task(target, a_ref)
  add_task(target, silent_ref)
  add_task(target, b_ref)
  graph.build()
  assert_eq(graph.built, true)
  assert_eq(events.length(), 3)
  assert_eq(events[0], "a:record")
  assert_eq(events[1], "silent:record")
  assert_eq(events[2], "b:record")
  assert_eq(graph.execute(), 5)
  assert_eq(events[3], "a:execute")
  assert_eq(events[4], "b:execute")
  assert_eq(events.length(), 5)
  graph.dispose()
  assert_eq(graph.built, false)
  assert_eq(graph.tasks.length(), 0)
  assert_eq(events[5], "a:dispose")
  assert_eq(events[6], "silent:dispose")
  assert_eq(events[7], "b:dispose")
  assert_eq(Task::task_id(a), 1)
  assert_eq(Task::name(a), "a")
  assert_true(Task::scene(a) is None)
  assert_true(Task::engine(a).surfaces.length() == 1)
}

///|
test "a scene is a task target for its own frame graph" {
  let engine = wb_engine()
  let events : Array[String] = []
  let scene = create_scene_context(engine.surfaces[0], options=SceneContextOptions::{
    default_render_task: Some(false),
  })
  let task = wb_task(1, "scene-task", engine, events, Some(4))
  let target : &TaskTarget = scene
  let task_ref : &Task = task
  add_task(target, task_ref)
  assert_eq(scene.frame_graph.tasks.length(), 1)
  assert_eq(wb_labels(scene.frame_graph), "scene-task,")
  assert_eq(scene.frame_graph.execute(), 4)
}
