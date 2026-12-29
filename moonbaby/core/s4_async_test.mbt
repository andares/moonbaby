// Black-box tests for S4 asynchronous preload and registration: custom frame
// graph tasks, standalone frame-graph contexts and scene registration.

///|
struct ScriptedTask {
  id : Int32
  engine : @core.EngineContext
  script : Int32
  records : Ref[Int32]
  disposals : Ref[Int32]
  preload_calls : Ref[Int32]
  pending_done : Ref[(() -> Unit)?]
}

///|
fn scripted_task(
  id : Int32,
  engine : @core.EngineContext,
  script : Int32,
) -> ScriptedTask {
  {
    id,
    engine,
    script,
    records: { val: 0, },
    disposals: { val: 0, },
    preload_calls: { val: 0, },
    pending_done: { val: None, },
  }
}

///|
impl @core.Task for ScriptedTask with fn task_id(self) -> Int32 {
  self.id
}

///|
impl @core.Task for ScriptedTask with fn name(_self) -> String {
  "scripted"
}

///|
impl @core.Task for ScriptedTask with fn engine(self) -> @core.EngineContext {
  self.engine
}

///|
impl @core.Task for ScriptedTask with fn scene(_self) -> @core.SceneContext? {
  None
}

///|
impl @core.Task for ScriptedTask with fn record(self) -> Unit {
  self.records.val = self.records.val + 1
}

///|
impl @core.Task for ScriptedTask with fn preload(
  self,
  on_done~ : () -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  self.preload_calls.val = self.preload_calls.val + 1
  match self.script {
    0 => self.pending_done.val = Some(on_done)
    1 => on_error(@core.MoonbabyError::lite(70))
    _ => {
      on_error(@core.MoonbabyError::lite(70))
      on_done()
    }
  }
}

///|
impl @core.Task for ScriptedTask with fn dispose(self) -> Unit {
  self.disposals.val = self.disposals.val + 1
}

///|
fn fire_pending_done(task : ScriptedTask) -> Unit {
  match task.pending_done.val {
    Some(callback) => {
      task.pending_done.val = None
      callback()
    }
    None => abort("no pending preload callback")
  }
}

///|
test "async frame graph context preloads then registers" {
  let engine = make_engine(@mock.MockBackend::new())
  let surface = engine.surfaces[0]
  let ctx = @core.create_frame_graph_context(surface)
  let task = scripted_task(9001, engine, 0)
  let target : &@core.TaskTarget = ctx.frame_graph
  let task_ref : &@core.Task = task
  @core.add_task(target, task_ref)
  let done = Ref::{ val: 0, }
  let errors = Ref::{ val: 0, }
  @core.register_frame_graph_context_async(
    ctx,
    on_done=fn() { done.val = done.val + 1 },
    on_error=fn(_err) { errors.val = errors.val + 1 },
  )
  assert_eq(done.val, 0)
  assert_eq(errors.val, 0)
  assert_eq(task.records.val, 0)
  assert_eq(surface.contexts.length(), 0)
  fire_pending_done(task)
  assert_eq(done.val, 1)
  assert_eq(errors.val, 0)
  assert_eq(task.records.val, 1)
  assert_eq(surface.contexts.length(), 1)
  assert_eq(surface.contexts[0].id(), ctx.id)
  assert_true(ctx.registered)
  // Already registered: resolves immediately without rebuilding.
  let done2 = Ref::{ val: 0, }
  @core.register_frame_graph_context_async(
    ctx,
    on_done=fn() { done2.val = done2.val + 1 },
    on_error=fn(_err) { () },
  )
  assert_eq(done2.val, 1)
  assert_eq(task.records.val, 1)
  // Disposed before starting: resolves immediately.
  let ctx2 = @core.create_frame_graph_context(surface)
  @core.dispose_frame_graph_context(ctx2)
  let done3 = Ref::{ val: 0, }
  @core.register_frame_graph_context_async(
    ctx2,
    on_done=fn() { done3.val = done3.val + 1 },
    on_error=fn(_err) { () },
  )
  assert_eq(done3.val, 1)
  assert_false(ctx2.registered)
  assert_eq(surface.contexts.length(), 1)
}

///|
test "async frame graph context disposed during preload resolves without registering" {
  let engine = make_engine(@mock.MockBackend::new())
  let surface = engine.surfaces[0]
  let ctx = @core.create_frame_graph_context(surface)
  let task = scripted_task(9010, engine, 0)
  let target : &@core.TaskTarget = ctx.frame_graph
  let task_ref : &@core.Task = task
  @core.add_task(target, task_ref)
  let done = Ref::{ val: 0, }
  @core.register_frame_graph_context_async(
    ctx,
    on_done=fn() { done.val = done.val + 1 },
    on_error=fn(_err) { () },
  )
  @core.dispose_frame_graph_context(ctx)
  assert_eq(task.disposals.val, 1)
  fire_pending_done(task)
  assert_eq(done.val, 1)
  assert_false(ctx.registered)
  assert_eq(surface.contexts.length(), 0)
}

///|
test "async frame graph context preload failure reports first error" {
  let engine = make_engine(@mock.MockBackend::new())
  let surface = engine.surfaces[0]
  let ctx = @core.create_frame_graph_context(surface)
  let first = scripted_task(9020, engine, 1)
  let second = scripted_task(9021, engine, 2)
  let target : &@core.TaskTarget = ctx.frame_graph
  let first_ref : &@core.Task = first
  let second_ref : &@core.Task = second
  @core.add_task(target, first_ref)
  @core.add_task(target, second_ref)
  let done = Ref::{ val: 0, }
  let errors = Ref::{ val: 0, }
  @core.register_frame_graph_context_async(
    ctx,
    on_done=fn() { done.val = done.val + 1 },
    on_error=fn(_err) { errors.val = errors.val + 1 },
  )
  assert_eq(done.val, 0)
  assert_eq(errors.val, 1)
  assert_eq(first.records.val, 0)
  assert_eq(second.records.val, 0)
  assert_false(ctx.registered)
  assert_eq(surface.contexts.length(), 0)
  // Empty frame graph completes synchronously.
  let empty = @core.create_frame_graph_context(surface)
  let empty_done = Ref::{ val: 0, }
  @core.register_frame_graph_context_async(
    empty,
    on_done=fn() { empty_done.val = empty_done.val + 1 },
    on_error=fn(_err) { () },
  )
  assert_eq(empty_done.val, 1)
  assert_true(empty.registered)
  assert_eq(surface.contexts.length(), 1)
}

///|
test "duplicate frame graph registration during preload is joined" {
  let engine = make_engine(@mock.MockBackend::new())
  let surface = engine.surfaces[0]
  let ctx = @core.create_frame_graph_context(surface)
  let task = scripted_task(9015, engine, 0)
  let target : &@core.TaskTarget = ctx.frame_graph
  let task_ref : &@core.Task = task
  @core.add_task(target, task_ref)
  let first_done = Ref::{ val: 0, }
  let second_done = Ref::{ val: 0, }
  @core.register_frame_graph_context_async(
    ctx,
    on_done=fn() { first_done.val = first_done.val + 1 },
    on_error=fn(_err) { () },
  )
  @core.register_frame_graph_context_async(
    ctx,
    on_done=fn() { second_done.val = second_done.val + 1 },
    on_error=fn(_err) { () },
  )
  assert_eq(task.preload_calls.val, 1)
  assert_eq(first_done.val, 0)
  assert_eq(second_done.val, 0)
  fire_pending_done(task)
  assert_eq(first_done.val, 1)
  assert_eq(second_done.val, 1)
  assert_eq(task.records.val, 1)
  assert_eq(surface.contexts.length(), 1)
}

///|
test "scene async registration preloads and guards disposed, registered or failed states" {
  // Deferred preload completes through the callback.
  let f = fixture()
  f.scene.frame_graph.dispose()
  let task = scripted_task(9030, f.engine, 0)
  let target : &@core.TaskTarget = f.scene
  let task_ref : &@core.Task = task
  @core.add_task(target, task_ref)
  let done = Ref::{ val: 0, }
  let errors = Ref::{ val: 0, }
  @core.register_scene(f.scene, on_done=fn() { done.val = done.val + 1 }, on_error=fn(
    _err,
  ) {
    errors.val = errors.val + 1
  })
  assert_eq(done.val, 0)
  assert_eq(errors.val, 0)
  assert_eq(task.records.val, 0)
  assert_eq(f.engine.surfaces[0].contexts.length(), 0)
  fire_pending_done(task)
  assert_eq(done.val, 1)
  assert_eq(errors.val, 0)
  assert_eq(task.records.val, 1)
  assert_true(f.scene.registered)
  assert_eq(f.engine.surfaces[0].contexts.length(), 1)
  assert_eq(f.engine.surfaces[0].contexts[0].id(), f.scene.id)
  // Already registered: resolves immediately.
  let done2 = Ref::{ val: 0, }
  @core.register_scene(f.scene, on_done=fn() { done2.val = done2.val + 1 }, on_error=fn(
    _err,
  ) {
    ()
  })
  assert_eq(done2.val, 1)
  assert_eq(task.records.val, 1)
  // Disposed before starting: resolves immediately.
  let f2 = fixture()
  @core.dispose_scene(f2.scene)
  let done3 = Ref::{ val: 0, }
  @core.register_scene(f2.scene, on_done=fn() { done3.val = done3.val + 1 }, on_error=fn(
    _err,
  ) {
    ()
  })
  assert_eq(done3.val, 1)
  assert_false(f2.scene.registered)
  assert_eq(f2.engine.surfaces[0].contexts.length(), 0)
  // Disposed while preload is pending: resolves without registering.
  let f3 = fixture()
  f3.scene.frame_graph.dispose()
  let task3 = scripted_task(9031, f3.engine, 0)
  let target3 : &@core.TaskTarget = f3.scene
  let task3_ref : &@core.Task = task3
  @core.add_task(target3, task3_ref)
  let done4 = Ref::{ val: 0, }
  @core.register_scene(f3.scene, on_done=fn() { done4.val = done4.val + 1 }, on_error=fn(
    _err,
  ) {
    ()
  })
  @core.dispose_scene(f3.scene)
  assert_eq(task3.disposals.val, 1)
  fire_pending_done(task3)
  assert_eq(done4.val, 1)
  assert_false(f3.scene.registered)
  assert_eq(f3.engine.surfaces[0].contexts.length(), 0)
  // Preload failure is reported and nothing registers.
  let f4 = fixture()
  f4.scene.frame_graph.dispose()
  let task4 = scripted_task(9032, f4.engine, 1)
  let target4 : &@core.TaskTarget = f4.scene
  let task4_ref : &@core.Task = task4
  @core.add_task(target4, task4_ref)
  let done5 = Ref::{ val: 0, }
  let errors5 = Ref::{ val: 0, }
  @core.register_scene(f4.scene, on_done=fn() { done5.val = done5.val + 1 }, on_error=fn(
    _err,
  ) {
    errors5.val = errors5.val + 1
  })
  assert_eq(done5.val, 0)
  assert_eq(errors5.val, 1)
  assert_eq(task4.records.val, 0)
  assert_false(f4.scene.registered)
  assert_eq(f4.engine.surfaces[0].contexts.length(), 0)
}

///|
test "duplicate scene registration during preload is joined" {
  let f = fixture()
  f.scene.frame_graph.dispose()
  let task = scripted_task(9040, f.engine, 0)
  let target : &@core.TaskTarget = f.scene
  let task_ref : &@core.Task = task
  @core.add_task(target, task_ref)
  let first_done = Ref::{ val: 0, }
  let second_done = Ref::{ val: 0, }
  @core.register_scene(
    f.scene,
    on_done=fn() { first_done.val = first_done.val + 1 },
    on_error=fn(_err) { () },
  )
  @core.register_scene(
    f.scene,
    on_done=fn() { second_done.val = second_done.val + 1 },
    on_error=fn(_err) { () },
  )
  assert_eq(task.preload_calls.val, 1)
  assert_eq(first_done.val, 0)
  assert_eq(second_done.val, 0)
  fire_pending_done(task)
  assert_eq(first_done.val, 1)
  assert_eq(second_done.val, 1)
  assert_eq(task.records.val, 1)
  assert_true(f.scene.registered)
  assert_eq(f.engine.surfaces[0].contexts.length(), 1)
}
