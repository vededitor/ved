module gpuiappcontext

#include "@VMODROOT/modules/gpui/gpuiappcontext/fixture.h"

fn C.gac_reset()
fn C.gac_new(int) voidptr
fn C.gac_drop(voidptr)
fn C.gac_id(voidptr) int
fn C.gac_count(int) int
fn C.gac_tick(int)

fn tracked(id int) Handle { return native_handle(C.gac_new(id), tracked_drop) }

fn tracked_drop(ptr voidptr) { C.gac_drop(ptr) }

struct Seen {
	kind       Kind
	subject    u64
	peer       u64
	window     u64
	event      u64
	phase      DispatchPhase
	visibility Visibility
	blurred    u64
	weak_alive bool
}

struct TestHost {
mut:
	registrations  []Registration
	work           []Work
	schedules      []Schedule
	events         []Value
	calls          []AppCall
	held           []Entity
	focus          []Handle
	seen           []Seen
	windows        map[u64]u64
	available      bool = true
	drop_on_window bool
	notified       u64
	emitter        u64
	activations    int
	window_calls   int
	lease_calls    int
	awaited        int
	focused        u64
	focus_window   u64
	focus_reads    []bool
	background     int
}

fn host(owner &Handle) &TestHost { return unsafe { &TestHost(owner.payload()) } }

fn destroy_test_host(ptr voidptr) {
	mut h := unsafe { &TestHost(ptr) }
	h.registrations = []Registration{}
	h.work = []Work{}
	h.events = []Value{}
	h.calls = []AppCall{}
	h.held = []Entity{}
	h.focus = []Handle{}
	unsafe {
		h.schedules.free()
		h.seen.free()
		h.windows.free()
		h.focus_reads.free()
		free(h)
	}
	C.gac_tick(0)
}

fn make_app() App {
	mut h := unsafe { &TestHost(vcalloc(int(sizeof(TestHost)))) }
	unsafe { *h = TestHost{ focus: [tracked(900)] } }
	return new_app(native_handle(h, destroy_test_host), Bindings{
		register:         register_test
		defer_work:       defer_test
		spawn_task:       spawn_test
		activate:         activate_test
		notify:           notify_test
		ensure_window:    ensure_test
		current_window:   current_test
		window:           window_test
		lease:            lease_test
		dispatch:         dispatch_test
		emit:             emit_test
		focus_handle:     focus_handle_test
		focus:            focus_test
		focus_owners:     focus_owners_test
		await_future:     await_test
		on_action:        action_test
		background_spawn: background_test
	})
}

fn register_test(owner &Handle, registration Registration) PendingSubscription {
	mut h := host(owner)
	pending := registration.pending
	id := h.registrations.len
	h.registrations << registration
	mut activation := []Handle{}
	if pending { activation << tracked(1000 + id) }
	return PendingSubscription{ subscriptions: [Subscription{ owner: tracked(1100 + id) }], activation: activation }
}

fn action_test(owner &Handle, registration Registration) {
	mut h := host(owner)
	h.registrations << registration
}

fn defer_test(owner &Handle, work Work, schedule Schedule) {
	mut h := host(owner)
	h.work << work
	h.schedules << schedule
}

fn spawn_test(owner &Handle, work Work, schedule Schedule) Handle {
	mut h := host(owner)
	h.work << work
	h.schedules << schedule
	return tracked(1200 + h.work.len)
}

fn activate_test(owner &Handle, activation Handle) {
	mut h := host(owner)
	h.activations++
	assert C.gac_id(activation.payload()) >= 1000
}

fn notify_test(owner &Handle, id EntityId) {
	mut h := host(owner)
	h.notified = id
}

fn ensure_test(owner &Handle, id EntityId, window WindowId) {
	mut h := host(owner)
	h.windows[id] = window
}

fn current_test(owner &Handle, id EntityId) ?WindowId {
	h := host(owner)
	return h.windows[id] or { return none }
}

fn window_test(owner &Handle, window WindowId) []Handle {
	mut h := host(owner)
	h.window_calls++
	if h.drop_on_window { h.held = []Entity{} }
	if !h.available { return []Handle{} }
	return [tracked(1300 + int(window))]
}

fn lease_test(owner &Handle, entity &Entity, mutable bool) Handle {
	mut h := host(owner)
	h.lease_calls++
	assert mutable
	return tracked(1400 + int(entity.id))
}

fn dispatch_test(owner &Handle, call AppCall) !Value {
	mut h := host(owner)
	key := call.key
	operation := call.operation
	h.calls << call
	if key == 999 && operation in [.with_window, .read_window, .update_window] {
		return error('window unavailable')
	}
	return value(70, tracked(1500))
}

fn emit_test(owner &Handle, id EntityId, event Value) {
	mut h := host(owner)
	h.emitter = id
	h.events << event
}

fn focus_handle_test(owner &Handle, entity &Entity, read bool) u64 {
	mut h := host(owner)
	h.focus_reads << read
	return 100 + entity.id
}

fn focus_test(owner &Handle, window WindowId, id u64) {
	mut h := host(owner)
	h.focused = id
	h.focus_window = window
}

fn focus_owners_test(owner &Handle) Handle {
	h := host(owner)
	return h.focus[0].clone()
}

fn await_test(owner &Handle, future Value) {
	mut h := host(owner)
	h.awaited++
	assert future.kind == 500
}

fn background_test(owner &Handle, future Value) Handle {
	mut h := host(owner)
	h.background++
	assert future.kind == 500
	return tracked(1600)
}

fn callback(id int) Callback { return Callback{ capture: tracked(id), invoke: record_call } }

fn record_call(capture &Handle, invocation &Invocation, app &App) Value {
	mut h := host(&app.owner)
	assert C.gac_id(capture.payload()) > 0
	mut weak_alive := false
	if invocation.weak_subjects.len > 0 { weak_alive = invocation.weak_subjects[0].is_alive() }
	if invocation.blurred.len > 0 {
		assert invocation.blurred[0].is_alive()
	}
	h.seen << Seen{
		kind:       invocation.kind
		subject:    if invocation.subjects.len > 0 { invocation.subjects[0].id } else { 0 }
		peer:       if invocation.peers.len > 0 { invocation.peers[0].id } else { 0 }
		window:     invocation.delivery.window
		event:      invocation.delivery.event_type
		phase:      invocation.delivery.phase
		visibility: invocation.delivery.visibility
		blurred:    if invocation.blurred.len > 0 { invocation.blurred[0].id } else { 0 }
		weak_alive: weak_alive
	}
	return value(500, tracked(1700))
}

fn drain_work(app &App) {
	mut h := host(&app.owner)
	mut queue := []Work{}
	for h.work.len > 0 { queue << h.work.pop() }
	for queue.len > 0 {
		work := queue.pop()
		result := work.run(app, &Delivery{})
		drop_owned(result)
		drop_owned(work)
	}
}

fn consume_entity(entity Entity) {
	assert entity.id != 0
}

fn consume_app(app App) {
	assert app.owner.payload() != unsafe { nil }
}

fn test_handles_weak_observers_and_callback_release() {
	C.gac_reset()
	app := make_app()
	mut h := host(&app.owner)
	view := entity(1, 11, tracked(1))
	other := entity(2, 22, tracked(2))
	weak := view.downgrade()
	mut cx := new_context(&app, view.downgrade())
	assert cx.entity_id() == 1
	check_view_owner(cx.borrow())
	check_view_owner(cx.deref())
	check_view_owner(cx.borrow_mut())
	check_view_owner(cx.deref_mut())
	copy := cx.entity()
	consume_entity(copy)
	sub := cx.observe(&other, callback(101))
	assert h.registrations[0].fire(&app, &Delivery{ emitters: [other.clone()] })
	assert h.seen.last().subject == 1 && h.seen.last().peer == 2
	assert C.gac_count(1401) == 1
	cx.notify()
	assert h.notified == 1
	drop_owned(cx)
	consume_entity(view)
	assert !weak.is_alive()
	assert !h.registrations[0].fire(&app, &Delivery{ emitters: [other.clone()] })
	h.registrations = []Registration{}
	assert C.gac_count(101) == 1
	drop_owned(sub)
	assert C.gac_count(1100) == 1
}

fn test_subscriptions_self_and_released_payloads() {
	C.gac_reset()
	app := make_app()
	mut h := host(&app.owner)
	view := entity(1, 11, tracked(1))
	other := entity(2, 22, tracked(2))
	cx := new_context(&app, view.downgrade())
	a := cx.observe_self(callback(101))
	b := cx.subscribe_self(50, callback(102))
	c := cx.subscribe(&other, 50, callback(103))
	assert h.registrations[0].observers.len == 0 && h.registrations[1].observers.len == 0
	assert h.registrations[0].fire(&app, &Delivery{ emitters: [view.clone()] })
	assert h.registrations[1].fire(&app, &Delivery{ event_type: 50, events: [value(50, tracked(50))], emitters: [view.clone()] })
	assert h.registrations[2].fire(&app, &Delivery{ event_type: 50, events: [value(50, tracked(50))], emitters: [other.clone()] })
	d := cx.on_release(callback(104))
	e := cx.observe_release(&other, callback(105))
	f := cx.on_release_in(7, callback(106))
	g := cx.observe_release_in(&other, 7, callback(107))
	assert !h.registrations[3].fire(&app, &Delivery{ released: [value(11, tracked(60))] })
	assert !h.registrations[4].fire(&app, &Delivery{ released: [value(22, tracked(61))] })
	assert !h.registrations[5].fire(&app, &Delivery{ window: 7, released: [value(11, tracked(62))] })
	assert !h.registrations[6].fire(&app, &Delivery{ window: 7, released: [value(22, tracked(63))] })
	assert h.seen.len == 7 && h.seen.last().window == 7
	drop_owned(a)
	drop_owned(b)
	drop_owned(c)
	drop_owned(d)
	drop_owned(e)
	drop_owned(f)
	drop_owned(g)
}

fn test_current_window_resolution_and_observer_keep_rules() {
	C.gac_reset()
	app := make_app()
	mut h := host(&app.owner)
	view := entity(1, 11, tracked(1))
	other := entity(2, 22, tracked(2))
	cx := new_context(&app, view.downgrade())
	a := cx.observe_in(&other, 7, callback(101))
	b := cx.subscribe_in(&other, 50, 7, callback(102))
	h.available = false
	assert h.registrations[0].fire(&app, &Delivery{})
	assert h.seen.len == 0
	h.available = true
	h.windows[1] = 8
	assert h.registrations[0].fire(&app, &Delivery{})
	assert h.seen.last().window == 8 && h.seen.last().peer == 2
	assert h.registrations[1].fire(&app, &Delivery{ event_type: 50, events: [value(50, tracked(50))] })
	assert h.seen.last().event == 50 && h.seen.last().window == 8
	cx.defer_in(7, callback(103))
	h.windows[1] = 9
	drain_work(&app)
	assert h.seen.last().window == 9
	consume_entity(other)
	assert !h.registrations[0].fire(&app, &Delivery{})
	// Both handles must upgrade before an erased event is downcast.
	assert !h.registrations[1].fire(&app, &Delivery{ event_type: 999 })
	drop_owned(a)
	drop_owned(b)
}

fn test_pending_global_activation_and_reentrant_weak_probe() {
	C.gac_reset()
	app := make_app()
	mut h := host(&app.owner)
	view := entity(1, 11, tracked(1))
	cx := new_context(&app, view.downgrade())
	a := cx.observe_global(55, callback(101))
	b := cx.observe_global_in(56, 7, callback(102))
	assert h.registrations[0].pending && h.registrations[1].pending
	assert h.registrations[0].key == 55 && h.registrations[1].key == 56
	assert h.activations == 0 && h.work.len == 2
	drain_work(&app)
	assert h.activations == 2
	assert C.gac_count(1000) == 1 && C.gac_count(1001) == 1
	assert h.registrations[0].fire(&app, &Delivery{})
	h.available = false
	assert h.registrations[1].fire(&app, &Delivery{})
	assert h.seen.len == 1
	h.available = true
	h.held << view.clone()
	drop_owned(cx)
	consume_entity(view)
	h.drop_on_window = true
	// The initial is_alive probe must release its strong handle before this
	// window call drops the last native owner. The second update then fails.
	assert !h.registrations[1].fire(&app, &Delivery{})
	assert C.gac_count(1) == 1
	assert !h.registrations[0].fire(&app, &Delivery{})
	drop_owned(a)
	drop_owned(b)
}

fn test_focus_filters_and_blurred_descendant() {
	C.gac_reset()
	app := make_app()
	mut h := host(&app.owner)
	view := entity(1, 11, tracked(1))
	cx := new_context(&app, view.downgrade())
	a := cx.on_focus(10, 7, callback(101))
	b := cx.on_focus_in(10, 7, callback(102))
	c := cx.on_blur(10, 7, callback(103))
	d := cx.on_focus_lost(7, callback(104))
	e := cx.on_focus_out(10, 7, callback(105))
	assert h.work.len == 5 && h.activations == 0
	drain_work(&app)
	assert h.activations == 5
	assert h.registrations[0].fire(&app, &Delivery{ window: 7, previous_focus_path: [u64(10)], current_focus_path: [u64(10)] })
	assert h.seen.len == 0 && h.lease_calls == 1
	assert h.registrations[0].fire(&app, &Delivery{ window: 7, current_focus_path: [u64(10)] })
	assert h.registrations[1].fire(&app, &Delivery{
		window:             7
		current_focus_path: [
			u64(10),
			11,
		]
	})
	assert h.registrations[1].fire(&app, &Delivery{
		window:              7
		previous_focus_path: [
			u64(10),
			11,
		]
		current_focus_path:  [u64(10), 12]
	})
	assert h.seen.len == 2
	assert h.registrations[2].fire(&app, &Delivery{ window: 7, previous_focus_path: [u64(10)], current_focus_path: [u64(11)] })
	assert h.registrations[3].fire(&app, &Delivery{ window: 7 })
	assert h.registrations[4].fire(&app, &Delivery{
		window:              7
		previous_focus_path: [
			u64(10),
			11,
		]
		current_focus_path:  [u64(20)]
	})
	assert h.seen.len == 5 && h.seen.last().blurred == 11
	assert h.registrations[4].fire(&app, &Delivery{ window: 7, current_focus_path: [u64(20)] })
	assert h.seen.len == 5
	drop_owned(a)
	drop_owned(b)
	drop_owned(c)
	drop_owned(d)
	drop_owned(e)
}

fn test_window_callbacks_actions_and_quit_future() {
	C.gac_reset()
	app := make_app()
	mut h := host(&app.owner)
	view := entity(1, 11, tracked(1))
	cx := new_context(&app, view.downgrade())
	mut subscriptions := []Subscription{}
	subscriptions << cx.observe_window_bounds(7, callback(101))
	subscriptions << cx.observe_window_activation(7, callback(102))
	subscriptions << cx.observe_window_visibility(7, callback(103))
	subscriptions << cx.observe_window_appearance(7, callback(104))
	subscriptions << cx.observe_window_display(7, callback(105))
	subscriptions << cx.observe_button_layout_changed(7, callback(106))
	subscriptions << cx.observe_keystrokes(callback(107))
	subscriptions << cx.observe_pending_input(7, callback(108))
	subscriptions << cx.on_app_restart(callback(109))
	subscriptions << cx.on_app_quit(callback(110))
	cx.on_action(90, 7, callback(111))
	assert h.registrations[10].event_type == 90
	for i in 0 .. h.registrations.len {
		assert h.registrations[i].fire(&app, &Delivery{ window: 7, event_type: 90, phase: .capture, visibility: .occluded })
	}
	assert h.seen.len == 11 && h.seen[2].visibility == .occluded
	assert h.seen.last().phase == .capture && h.seen.last().event == 90
	assert h.awaited == 1
	drop_owned(cx)
	consume_entity(view)
	for i in 0 .. h.registrations.len {
		assert h.registrations[i].fire(&app, &Delivery{}) == (h.registrations[i].kind in [
			.restart,
			.quit,
			.listener,
			.action,
		])
	}
	assert h.awaited == 1
}

fn test_strong_processor_frame_focus_and_weak_spawn() {
	C.gac_reset()
	app := make_app()
	mut h := host(&app.owner)
	view := entity(1, 11, tracked(1))
	weak := view.downgrade()
	cx := new_context(&app, view.downgrade())
	listener := cx.listener(callback(101))
	processor := cx.processor(callback(102))
	cx.on_next_frame(7, callback(103))
	cx.focus_self(7)
	cx.focus_view(&view, 8)
	assert h.focused == 101 && h.focus_window == 8 && h.focus_reads == [false]
	a := cx.spawn_task(callback(104))
	b := cx.spawn_in(7, callback(105))
	c := cx.spawn_in_with_priority(.high, 8, callback(106))
	assert h.work[4].priority == .high && h.schedules[4] == .window_foreground
	drop_owned(cx)
	consume_entity(view)
	assert weak.is_alive()
	result := processor.run(&app, &Delivery{ window: 9 })
	drop_owned(result)
	assert h.seen.last().window == 9
	drop_owned(processor)
	drain_work(&app)
	assert h.focus_reads == [false, true] && h.focus_window == 7
	assert !weak.is_alive()
	assert h.seen[1].kind == .next_frame
	assert h.seen[2].kind == .spawned && !h.seen[2].weak_alive
	assert listener.fire(&app, &Delivery{ window: 7 })
	assert C.gac_count(1) == 1
	drop_owned(a)
	drop_owned(b)
	drop_owned(c)
}

fn make_drop_guard(app &App, view &Entity) Deferred {
	cx := new_context(app, view.downgrade())
	return cx.on_drop(callback(101))
}

fn test_deferred_destructor_and_app_expiry() {
	C.gac_reset()
	app := make_app()
	h := host(&app.owner)
	view := entity(1, 11, tracked(1))
	guard := make_drop_guard(&app, &view)
	assert h.seen.len == 0
	drop_owned(guard)
	assert h.seen.len == 1 && h.seen[0].kind == .dropped
	guard2 := make_drop_guard(&app, &view)
	consume_entity(view)
	drop_owned(guard2)
	assert h.seen.len == 1
	other := entity(2, 22, tracked(2))
	guard3 := make_drop_guard(&app, &other)
	consume_app(app)
	assert C.gac_count(0) == 1
	drop_owned(guard3)
	assert C.gac_count(101) == 3
}

fn test_app_context_forwarders_and_owned_event_arena() {
	C.gac_reset()
	app := make_app()
	mut h := host(&app.owner)
	view := entity(1, 11, tracked(1))
	cx := new_context(&app, view.downgrade())
	a := cx.new_entity(22, callback(101)) or { panic(err) }
	drop_owned(a)
	b := cx.reserve_entity(22) or { panic(err) }
	c := cx.insert_entity(b, callback(102)) or { panic(err) }
	drop_owned(c)
	d := cx.update_entity(&view, callback(103)) or { panic(err) }
	drop_owned(d)
	loan := cx.as_mut(&view) or { panic(err) }
	assert loan.lease.kind == 70
	e := cx.read_entity(&view, callback(104)) or { panic(err) }
	drop_owned(e)
	f := cx.update_window(7, callback(105)) or { panic(err) }
	drop_owned(f)
	g := cx.with_window(1, callback(106)) or { panic('window') }
	drop_owned(g)
	x := cx.read_window(7, callback(107)) or { panic(err) }
	drop_owned(x)
	y := cx.read_global(88, callback(108)) or { panic(err) }
	drop_owned(y)
	task := cx.background_spawn(value(500, tracked(501)))
	drop_owned(task)
	assert h.background == 1
	cx.emit(value(50, tracked(50)))
	assert h.emitter == 1 && h.events[0].kind == 50 && C.gac_count(50) == 0
	h.events = []Value{}
	assert C.gac_count(50) == 1
	assert h.calls.len == 10
	assert h.calls[0].operation == .new_entity && h.calls[0].kind == 22
	assert h.calls[1].operation == .reserve_entity
	assert h.calls[2].operation == .insert_entity && h.calls[2].values.len == 1
	assert h.calls[3].entities[0].id == 1 && h.calls[4].operation == .as_mut
	assert h.calls[9].operation == .read_global && h.calls[9].kind == 88
	mut missing := false
	if ignored := cx.with_window(999, callback(109)) { drop_owned(ignored) } else { missing = true }
	assert missing
	mut failed := false
	cx.update_window(999, callback(110)) or {
		failed = true
		unit()
	}
	assert failed
}

fn test_retained_app_and_lease_survive_outer_owner_movement() {
	C.gac_reset()
	app := make_app()
	view := entity(1, 11, tracked(1))
	cx := new_context(&app, view.downgrade())
	consume_app(app)
	assert C.gac_count(0) == 0
	cx.notify()
	app_view := cx.deref()
	assert host(&app_view.owner).notified == 1
	drop_owned(app_view)
	loan := cx.as_mut(&view) or { panic(err) }
	drop_owned(cx)
	assert loan.lease.kind == 70
	loan_view := loan.app()
	assert loan_view.owner.payload() != unsafe { nil }
	drop_owned(loan_view)
	assert C.gac_count(0) == 0
	drop_owned(loan)
	assert C.gac_count(0) == 1
}

fn check_view_owner(view App) {
	assert view.owner.resource.strong_count() == 3
}

fn test_app_views_retain_native_state_after_context_and_guard_moves() {
	C.gac_reset()
	app := make_app()
	view := entity(1, 11, tracked(1))
	cx := new_context(&app, view.downgrade())
	app_view := cx.deref()
	loan := cx.as_mut(&view) or { panic(err) }
	loan_view := loan.app()
	consume_app(app)
	drop_owned(cx)
	drop_owned(loan)
	assert C.gac_count(0) == 0
	app_view.api.notify(&app_view.owner, 7)
	assert host(&loan_view.owner).notified == 7
	consume_app(app_view)
	assert C.gac_count(0) == 0
	consume_app(loan_view)
	assert C.gac_count(0) == 1
}
