// vtest vflags: -ownership
module asynccontext
import sync.arc
struct MockApp {
    UnavailableNativeApp
    borrowing arc.Atomic[int]
    is_quitting arc.Atomic[bool]
    has_window arc.Atomic[bool]
    has_state arc.Atomic[bool]
    calls arc.Atomic[int]
    flushes arc.Atomic[int]
    completed arc.Atomic[int]
    cancelled arc.Atomic[int]
}
fn mock() MockApp {
    return MockApp{borrowing: arc.new_atomic(0), is_quitting: arc.new_atomic(false), has_window: arc.new_atomic(true), has_state: arc.new_atomic(false), calls: arc.new_atomic(0), flushes: arc.new_atomic(0), completed: arc.new_atomic(0), cancelled: arc.new_atomic(0)}
}
fn (host &MockApp) clone() MockApp { return MockApp{borrowing: host.borrowing.clone(), is_quitting: host.is_quitting.clone(), has_window: host.has_window.clone(), has_state: host.has_state.clone(), calls: host.calls.clone(), flushes: host.flushes.clone(), completed: host.completed.clone(), cancelled: host.cancelled.clone()} }
fn (host &MockApp) try_borrow(exclusive bool) ! {
    count := host.borrowing.load()
    if count < 0 || (exclusive && count != 0) { return error('already borrowed') }
    if exclusive { host.borrowing.store(-1) } else { host.borrowing.add(1) }
}
fn (host &MockApp) release_borrow(exclusive bool) { if exclusive { assert host.borrowing.load() == -1; host.borrowing.store(0) } else { host.borrowing.sub(1) } }
fn (host &MockApp) quitting() bool { return host.is_quitting.load() }
fn (host &MockApp) window(handle AnyWindowHandle) !WindowSnapshot {
    if !host.has_window.load() { return error('window was released') }
    return WindowSnapshot{handle: handle, root: AnyView{entity_id: 9}}
}
fn (host &MockApp) find_window(entity_id u64) ?AnyWindowHandle { if host.has_window.load() { return AnyWindowHandle{id: 1} }; return none }
fn (host &MockApp) execute(request NativeRequest, callback Callback) NativeResult {
    assert host.borrowing.load() != 0
    host.calls.add(1)
    if request.flush_effects { host.flushes.add(1) }
    if request.operation == .default_global { host.has_state.store(true) }
    value := callback.invoke(NativeInvocation{entity_id: request.entity_id, window: request.window, root: request.root, value: NativeValue{text: 'native'}})
    match request.operation {
        .new_entity, .insert_entity, .new_window_entity, .replace_root_view { return NativeResult{value: value, entities: [arc.new(Entity{id: 42})]} }
        .reserve_entity { return NativeResult{value: value, reservation: Reservation{id: 77}} }
        else { return NativeResult{value: value} }
    }
}
fn (host &MockApp) has_global(key &string) bool { return host.has_state.load() }
fn (host &MockApp) allocate_window(options WindowOptions) !AnyWindowHandle { return AnyWindowHandle{id: 1} }
fn (host &MockApp) on_next_frame(window AnyWindowHandle, callback Callback) { callback.invoke(NativeInvocation{window: window}) }
fn (host &MockApp) prompt(request PromptRequest) PromptReceiver { return PromptReceiver{lease: NativeLease{}, poll_answer: fn (_ u64) PromptPoll { return PromptPoll{ready: true, answer: 2} }} }
fn executor(host &MockApp, id u64) Executor {
    completed := host.completed.clone()
    cancelled := host.cancelled.clone()
    return new_executor(id, true, fn [completed, cancelled] (id u64) NativeLease {
        done := completed.clone()
        stopped := cancelled.clone()
        return NativeLease{id: id, release: fn [done, stopped] (_ u64, success bool) { if success { done.add(1) } else { stopped.add(1) } }}
    })
}
fn setup(host &MockApp) (arc.Arc[AppCell], AsyncApp) {
    owner := arc.new(AppCell{native: host.clone()})
    context := new_async_app(&owner, executor(host, 1), executor(host, 2))
    return owner, context
}
struct CountCallback { calls arc.Atomic[int] }
fn (mut action CountCallback) call(invocation NativeInvocation) NativeValue { action.calls.add(1); return NativeValue{text: invocation.value.text.clone(), integer: 7} }
fn callback(counter &arc.Atomic[int]) Callback { return Callback{handler: CountCallback{calls: counter.clone()}} }
fn test_window_failure_fallback_consumes_builder_once() {
    host := mock()
    owner, app := setup(&host)
    mut context := new_context(app, AnyWindowHandle{id: 1})
    calls := arc.new_atomic(0)
    host.has_window.store(false)
    entity := context.new_entity(callback(&calls))
    assert entity.get().id == 42 && calls.load() == 1
    assert host.borrowing.load() == 0
    reservation := context.reserve_entity()
    second := context.insert_entity(reservation, callback(&calls))
    assert second.get().id == 42 && calls.load() == 2
    assert owner.strong_count() == 1
}
fn test_quitting_borrow_errors_and_prompt_disconnect() {
    host := mock()
    owner, mut app := setup(&host)
    calls := arc.new_atomic(0)
    host.is_quitting.store(true)
    if _ := app.update_window(AnyWindowHandle{id: 1}, callback(&calls)) { assert false } else { assert err.msg() == 'app is quitting' }
    assert calls.load() == 0 && host.borrowing.load() == 0
    mut context := new_context(app.clone(), AnyWindowHandle{id: 1})
    message := 'question'
    answers := [PromptButton{label: 'yes'}]
    mut disconnected := context.prompt(.warning, &message, none, &answers)
    assert disconnected.poll().closed
    host.is_quitting.store(false)
    host.borrowing.store(-1)
    if _ := app.update_window(AnyWindowHandle{id: 1}, callback(&calls)) { assert false } else { assert err.msg() == 'already borrowed' }
    host.borrowing.store(0)
    mut connected := context.prompt(.info, &message, none, &answers)
    assert connected.poll().answer == 2
    assert connected.poll().closed
    assert owner.strong_count() == 1
}
fn test_global_flush_and_window_entity_routing() {
    host := mock()
    owner, mut context := setup(&host)
    key := 'settings'
    calls := arc.new_atomic(0)
    assert !context.has_global(&key)
    assert context.try_read_global(&key, callback(&calls)) == none
    value := context.read_default_global(&key, NativeValue{text: 'default'}, callback(&calls))
    assert value.integer == 7 && host.flushes.load() == 1
    context.refresh()
    assert host.flushes.load() == 2
    context.read_global_context(&key, callback(&calls))
    assert host.flushes.load() == 3
    mut window := new_context(context.clone(), AnyWindowHandle{id: 1})
    entity := window.new_window_entity(callback(&calls)) or { panic(err) }
    result := window.update_window_entity(&entity, callback(&calls)) or { panic(err) }
    assert result.integer == 7
    host.has_window.store(false)
    if _ := window.update_window_entity(&entity, callback(&calls)) { assert false } else { assert err.msg() == 'entity has no current window' }
    assert owner.strong_count() == 1
}
fn make_deferred(context &AsyncApp, entity &arc.Arc[Entity], calls &arc.Atomic[int]) {
    weak := entity.downgrade()
    deferred := context.on_drop(&weak, callback(calls))
    assert deferred.callbacks.len == 1
}
fn test_deferred_callback_uses_weak_entity() {
    host := mock()
    owner, context := setup(&host)
    calls := arc.new_atomic(0)
    entity := arc.new(Entity{id: 3})
    make_deferred(&context, &entity, &calls)
    assert calls.load() == 1 && owner.strong_count() == 1
}
struct WaitingFuture implements Drop {
    ready arc.Atomic[bool]
    polls arc.Atomic[int]
    destroyed arc.Atomic[int]
}
fn (mut future WaitingFuture) poll(mut context AsyncApp) ?NativeValue { future.polls.add(1); if future.ready.load() { return NativeValue{text: 'done'} }; return none }
fn (mut future WaitingFuture) drop() { future.destroyed.add(1) }
struct CountedCreator { ready arc.Atomic[bool] polls arc.Atomic[int] destroyed arc.Atomic[int] factories arc.Atomic[int] }
fn (mut factory CountedCreator) create(mut context AsyncApp) AppFuture { factory.factories.add(1); return WaitingFuture{ready: factory.ready.clone(), polls: factory.polls.clone(), destroyed: factory.destroyed.clone()} }
fn test_spawn_factory_runs_once_and_future_is_retained() {
    host := mock()
    owner, context := setup(&host)
    ready := arc.new_atomic(false)
    polls := arc.new_atomic(0)
    destroyed := arc.new_atomic(0)
    factories := arc.new_atomic(0)
    factory := AppFutureFactory{creator: CountedCreator{ready: ready.clone(), polls: polls.clone(), destroyed: destroyed.clone(), factories: factories.clone()}}
    mut task := context.spawn(factory)
    assert factories.load() == 0
    assert !(task.poll() or { panic(err) }).ready
    assert !(task.poll() or { panic(err) }).ready
    assert factories.load() == 1 && polls.load() == 2
    ready.store(true)
    result := task.poll() or { panic(err) }
    assert result.ready && (result.value or { panic('missing result') }).text == 'done'
    assert host.completed.load() == 1 && destroyed.load() == 1
    assert owner.strong_count() == 1
}
fn dead_context(host &MockApp) AsyncApp {
    owner, context := setup(host)
    assert owner.strong_count() == 1
    return context
}
fn dead_entity() arc.Weak[Entity] { entity := arc.new(Entity{id: 8}); return entity.downgrade() }
fn defer_dead_entity(context &AsyncApp, calls &arc.Atomic[int]) {
    weak := dead_entity()
    deferred := context.on_drop(&weak, callback(calls))
    assert deferred.callbacks.len == 1
}
fn test_expired_app_and_entity_cancel_foreground_work() {
    host := mock()
    mut context := dead_context(&host)
    calls := arc.new_atomic(0)
    if _ := context.update_window(AnyWindowHandle{id: 1}, callback(&calls)) { assert false } else { assert err.msg() == 'app was released' }
    ready := arc.new_atomic(true)
    polls := arc.new_atomic(0)
    destroyed := arc.new_atomic(0)
    factory := AppFutureFactory{creator: CountedCreator{ready: ready.clone(), polls: polls.clone(), destroyed: destroyed.clone(), factories: calls.clone()}}
    mut foreground := context.spawn(factory)
    assert (foreground.poll() or { panic(err) }).cancelled
    assert calls.load() == 0 && host.cancelled.load() == 1
    mut background := context.background_spawn(WaitingFuture{ready: ready.clone(), polls: polls.clone(), destroyed: destroyed.clone()})
    assert (background.poll() or { panic(err) }).ready
    assert destroyed.load() == 1 && host.completed.load() == 1
    defer_dead_entity(&context, &calls)
    assert calls.load() == 0
}

struct RetainCallback { retained arc.Arc[Entity] }
fn (mut action RetainCallback) call(invocation NativeInvocation) NativeValue { return NativeValue{integer: i64(action.retained.get().id)} }
fn tracked_callback() (Callback, arc.Weak[Entity]) {
    retained := arc.new(Entity{id: 88})
    weak := retained.downgrade()
    action := Callback{handler: RetainCallback{retained: retained}}
    return action, weak
}
fn test_callback_captures_release_on_success_and_failure() {
    host := mock()
    owner, mut context := setup(&host)
    success, success_weak := tracked_callback()
    assert (context.update_window(AnyWindowHandle{id: 1}, success) or { panic(err) }).integer == 88
    assert success_weak.upgrade() == none
    host.has_window.store(false)
    missing, missing_weak := tracked_callback()
    if _ := context.update_window(AnyWindowHandle{id: 1}, missing) { assert false }
    assert missing_weak.upgrade() == none
    host.is_quitting.store(true)
    quitting, quitting_weak := tracked_callback()
    assert context.with_window(9, quitting) == none
    assert quitting_weak.upgrade() == none
    key := 'unassigned'
    global, global_weak := tracked_callback()
    assert context.try_read_global(&key, global) == none
    assert global_weak.upgrade() == none
    assert owner.strong_count() == 1 && host.borrowing.load() == 0
}
fn waiting_factory(ready &arc.Atomic[bool], polls &arc.Atomic[int], destroyed &arc.Atomic[int]) AppFutureFactory {
    return AppFutureFactory{creator: CountedCreator{ready: ready.clone(), polls: polls.clone(), destroyed: destroyed.clone(), factories: arc.new_atomic(0)}}
}
fn pending_foreground(host &MockApp, ready &arc.Atomic[bool], polls &arc.Atomic[int], destroyed &arc.Atomic[int]) AppTask {
    owner, context := setup(host)
    mut task := context.spawn(waiting_factory(ready, polls, destroyed))
    assert !(task.poll() or { panic(err) }).ready
    assert owner.strong_count() == 1
    return task
}
fn cancel_background_by_drop(context &AsyncApp, ready &arc.Atomic[bool], polls &arc.Atomic[int], destroyed &arc.Atomic[int]) {
    mut task := context.background_spawn(WaitingFuture{ready: ready.clone(), polls: polls.clone(), destroyed: destroyed.clone()})
    assert !(task.poll() or { panic(err) }).ready
}
fn test_pending_tasks_release_future_on_cancel_and_drop() {
    host := mock()
    ready := arc.new_atomic(false)
    polls := arc.new_atomic(0)
    destroyed := arc.new_atomic(0)
    mut foreground := pending_foreground(&host, &ready, &polls, &destroyed)
    assert (foreground.poll() or { panic(err) }).cancelled
    assert destroyed.load() == 1 && host.cancelled.load() == 1
    context := dead_context(&host)
    cancel_background_by_drop(&context, &ready, &polls, &destroyed)
    assert destroyed.load() == 2 && host.cancelled.load() == 2
}
struct WindowOnce implements Drop { destroyed arc.Atomic[int] }
fn (mut future WindowOnce) poll(mut context AsyncWindowContext) ?NativeValue { return NativeValue{integer: i64(context.window_handle().id)} }
fn (mut future WindowOnce) drop() { future.destroyed.add(1) }
struct WindowCreator { destroyed arc.Atomic[int] }
fn (mut creator WindowCreator) create(mut context AsyncWindowContext) WindowFuture { return WindowOnce{destroyed: creator.destroyed.clone()} }
fn test_window_task_preserves_context_and_destroys_completed_future() {
    host := mock()
    owner, app := setup(&host)
    context := new_context(app, AnyWindowHandle{id: 12})
    destroyed := arc.new_atomic(0)
    factory := WindowFutureFactory{creator: WindowCreator{destroyed: destroyed.clone()}}
    mut task := context.spawn(factory)
    result := task.poll() or { panic(err) }
    assert result.ready && (result.value or { panic('missing result') }).integer == 12
    assert destroyed.load() == 1 && host.completed.load() == 1
    assert owner.strong_count() == 1
}
