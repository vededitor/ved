module visualtestcontext

import sync.arc

const fixture = arc.new(Fixture{})

struct Fixture {
	data shared FixtureData
}

struct NumberData {
mut:
	value int
}

struct Number implements Owned, Drop {
	id   u64
	data shared NumberData
}

fn (number &Number) identity() u64 { return number.id }

fn (mut number Number) drop() { release(number.id) }

struct Entry implements Owned {
mut:
	id      u64
	type_id string
	value   Value
}

struct JobEntry implements Owned {
mut:
	future    Future
	handle_id u64
}

struct FixtureData {
mut:
	next          u64 = 100
	seed          u64
	drops         map[u64]int
	calls         []string
	options       []WindowOptions
	keys          []Keystroke
	events        []MouseEvent
	actions       []Action
	clipboard     []ClipboardItem
	entries       []Entry
	roots         []Entity
	jobs          []JobEntry
	timers        map[u64]i64
	now           i64
	parks         int
	window_exists bool = true
	render_error  bool
}

fn release(id u64) {
	f := fixture.get()
	lock f.data {
		f.data.drops[id]++
	}
}

fn token(id u64) Resource { return native_resource(id, unsafe { static_release(release) }) }

fn new_id() u64 {
	f := fixture.get()
	lock f.data {
		id := f.data.next
		f.data.next++
		return id
	}
	return 0
}

fn record(value string) {
	f := fixture.get()
	lock f.data {
		f.data.calls << value
	}
}

fn drop_count(id u64) int {
	f := fixture.get()
	rlock f.data {
		return f.data.drops[id]
	}
	return 0
}

fn call_log() []string {
	f := fixture.get()
	rlock f.data {
		return f.data.calls.clone()
	}
	return []string{}
}

fn clear_values() {
	f := fixture.get()
	mut values := []Value{}
	mut roots := []Entity{}
	mut jobs := []JobEntry{}
	lock f.data {
		for f.data.entries.len > 0 {
			mut entry := f.data.entries.pop()
			values << Value{ owner: entry.value.owner.clone() }
			entry.value.drop()
		}
		for f.data.roots.len > 0 { roots << f.data.roots.pop() }
		for f.data.jobs.len > 0 { jobs << f.data.jobs.pop() }
	}
	for mut value in values { value.drop() }
	for mut root in roots { root.drop() }
	for mut job in jobs { job.future.drop() }
}

fn reset_fixture() {
	clear_values()
	f := fixture.get()
	lock f.data {
		f.data = FixtureData{}
	}
}

struct Bundle implements Owned, Drop {
	id u64
mut:
	children []Resource
	app      bool
	released bool
}

fn (bundle &Bundle) identity() u64 { return bundle.id }

fn (mut bundle Bundle) drop() {
	if bundle.released { return }
	bundle.released = true
	if bundle.app { clear_values() }
	for mut child in bundle.children { child.drop() }
	bundle.children = []Resource{}
	release(bundle.id)
}

fn wrap(id u64, children []Resource) Resource {
	return unsafe { resource(Bundle{ id: id, children: children }) }
}

fn create_visual(platform Resource, seed u64) Resource {
	f := fixture.get()
	lock f.data {
		f.data.seed = seed
	}
	return wrap(2, [platform])
}

fn get_service(platform &Resource, kind ServiceKind) Resource {
	return wrap(10 + u64(kind), [platform.clone()])
}

fn builtin(kind BuiltinKind) Resource { return token(20 + u64(kind)) }

fn create_text(platform_text Resource) Resource { return wrap(30, [platform_text]) }

fn create_app(platform Resource, assets Resource, http Resource) Resource {
	return unsafe { resource(Bundle{ id: 40, children: [platform, assets, http], app: true }) }
}

fn set_mode(_ &Resource, mode GpuiMode) {
	assert mode == .test
	record('mode:test')
}

fn capture_supported(_ &Resource) bool { return true }

fn park(_ &Resource) {
	f := fixture.get()
	lock f.data {
		f.data.parks++
	}
	record('park')
}

fn advance(_ &Resource, duration i64) {
	f := fixture.get()
	lock f.data {
		f.data.now += duration
	}
	record('advance:${duration}')
}

fn now(_ &Resource) i64 {
	f := fixture.get()
	rlock f.data {
		return f.data.now
	}
	return 0
}

fn mock_timer(_ &Resource, duration i64) Resource {
	id := new_id()
	f := fixture.get()
	lock f.data {
		f.data.timers[id] = f.data.now + duration
	}
	record('timer:${duration}')
	return token(id)
}

fn timer_ready(timer &Resource) bool {
	f := fixture.get()
	rlock f.data {
		return f.data.now >= f.data.timers[timer.id()]
	}
	return false
}

fn clipboard_write(_ &Resource, item ClipboardItem) {
	f := fixture.get()
	lock f.data {
		f.data.clipboard = [item]
	}
}

fn clipboard_read(_ &Resource) ?ClipboardItem {
	f := fixture.get()
	rlock f.data {
		if f.data.clipboard.len > 0 { return f.data.clipboard[0].clone() }
	}
	return none
}

fn spawn_job(executor &Resource, future Future) Resource {
	id := new_id()
	f := fixture.get()
	lock f.data {
		f.data.jobs << JobEntry{ future: future, handle_id: id }
	}
	record('spawn:${executor.id()}')
	return unsafe { resource(JobToken{ id: id }) }
}

struct JobToken implements Owned, Drop {
	id u64
mut:
	released bool
}

fn (task &JobToken) identity() u64 { return task.id }

fn (mut task JobToken) drop() {
	if task.released { return }
	task.released = true
	f := fixture.get()
	mut cancelled := []JobEntry{}
	mut retained := []JobEntry{}
	lock f.data {
		for f.data.jobs.len > 0 {
			job := f.data.jobs.pop()
			if job.handle_id == task.id { cancelled << job } else { retained << job }
		}
		f.data.jobs = retained
	}
	for mut job in cancelled { job.future.drop() }
	release(task.id)
}

fn complete_job() Resource {
	f := fixture.get()
	mut jobs := []JobEntry{}
	lock f.data {
		jobs << f.data.jobs.pop()
	}
	mut job := jobs.pop()
	return job.future.execute_once()
}

fn value_of(number int) Value {
	return Value{ owner: unsafe { resource(Number{ id: new_id(), data: NumberData{ value: number } }) } }
}

fn number_of(value &Value) int {
	payload := value.owner.payload()
	if payload is Number {
		rlock payload.data {
			return payload.data.value
		}
	}
	panic('not a number')
}

fn set_number(mut value Value, number int) {
	payload := value.owner.payload()
	if payload is Number {
		lock payload.data {
			payload.data.value = number
		}
		return
	}
	panic('not a number')
}

fn find_value(id u64, type_id &string) Value {
	f := fixture.get()
	rlock f.data {
		for i in 0 .. f.data.entries.len {
			if f.data.entries[i].id == id && f.data.entries[i].type_id == *type_id {
				return Value{ owner: f.data.entries[i].value.owner.clone() }
			}
		}
	}
	panic('missing value')
}

fn take_value(id u64, type_id &string) Value {
	f := fixture.get()
	mut found := []Value{}
	lock f.data {
		for i in 0 .. f.data.entries.len {
			if f.data.entries[i].id == id && f.data.entries[i].type_id == *type_id {
				found << Value{ owner: f.data.entries[i].value.owner.clone() }
				f.data.entries[i].value.drop()
				f.data.entries.delete(i)
				break
			}
		}
	}
	if found.len == 0 { panic('missing leased value') }
	return found.pop()
}

fn store_value(id u64, type_id string, value Value) {
	f := fixture.get()
	lock f.data {
		f.data.entries << Entry{ id: id, type_id: type_id, value: value }
	}
}

fn host_open_window(mut app App, options WindowOptions, builder WindowBuilder) !WindowHandle {
	f := fixture.get()
	lock f.data {
		f.data.options << options
	}
	mut placeholder := Entity{ id: 0, type_id: 'placeholder', owner: token(900) }
	mut window := Window{ id: 1, owner: token(901), root: placeholder }
	root := builder.run(mut window, mut app)
	lock f.data {
		f.data.roots << root
	}
	window.drop()
	return WindowHandle{ id: 1 }
}

fn host_begin_window(mut _ App, handle WindowHandle) !Window {
	f := fixture.get()
	mut roots := []Entity{}
	rlock f.data {
		if !f.data.window_exists || handle.id != 1 || f.data.roots.len == 0 {
			return error('window absent')
		}
		roots << f.data.roots[0].clone()
	}
	record('begin_window')
	return Window{ id: handle.id, owner: token(902), root: roots.pop() }
}

fn host_end_window(mut _ App, window Window) {
	mut owned := window
	owned.drop()
	record('end_window')
}

fn host_find_window(_ &App, id u64) ?WindowHandle {
	f := fixture.get()
	rlock f.data {
		if f.data.window_exists && f.data.roots.len > 0 && f.data.roots[0].id == id {
			return WindowHandle{ id: 1 }
		}
	}
	return none
}

fn host_read_window(_ &App, handle WindowHandle, type_id &string) !Entity {
	f := fixture.get()
	rlock f.data {
		if !f.data.window_exists || handle.id != 1 || f.data.roots.len == 0 || f.data.roots[0].type_id != *type_id {
			return error('wrong root')
		}
		return f.data.roots[0].clone()
	}
	return error('window absent')
}

fn host_new_entity(mut app App, type_id string, builder EntityBuilder) Entity {
	reservation := host_reserve(mut app, type_id)
	return host_insert(mut app, reservation, builder)
}

fn host_reserve(mut _ App, type_id string) Reservation {
	id := new_id()
	return Reservation{ id: id, type_id: type_id, owner: token(id) }
}

fn host_insert(mut app App, reservation Reservation, builder EntityBuilder) Entity {
	entity := Entity{ id: reservation.id, type_id: reservation.type_id.clone(), owner: reservation.owner.clone() }
	value := builder.run(&entity, mut app)
	store_value(entity.id, entity.type_id.clone(), value)
	mut owned := reservation
	owned.drop()
	return entity
}

fn host_entity_value(_ &App, entity &Entity) Value { return find_value(entity.id, &entity.type_id) }

fn host_lease_entity(mut _ App, entity &Entity) EntityLease {
	record('lease_entity:${entity.id}')
	return EntityLease{ owner: entity.owner.clone(), value: take_value(entity.id, &entity.type_id) }
}

fn host_end_entity(mut _ App, lease EntityLease) {
	mut owned := lease
	id := owned.owner.id()
	store_value(id, 'Number', Value{ owner: owned.value.owner.clone() })
	owned.drop()
	record('end_entity:${id}')
}

fn host_has_global(_ &App, type_id &string) bool {
	f := fixture.get()
	rlock f.data {
		for i in 0 .. f.data.entries.len {
			if f.data.entries[i].id == 0 && f.data.entries[i].type_id == *type_id { return true }
		}
	}
	return false
}

fn host_global(_ &App, type_id &string) Value { return find_value(0, type_id) }

fn host_set_global(mut _ App, type_id string, value Value) { store_value(0, type_id, value) }

fn host_lease_global(mut _ App, type_id &string) GlobalLease {
	record('lease_global')
	return GlobalLease{ owner: token(903), value: take_value(0, type_id) }
}

fn host_end_global(mut _ App, lease GlobalLease) {
	mut owned := lease
	store_value(0, 'Number', Value{ owner: owned.value.owner.clone() })
	owned.drop()
	record('end_global')
}

fn host_os(_ &App) string { return 'macos' }

fn host_parse_key(text &string, os &string) !Keystroke {
	assert *os == 'macos'
	record('parse:${*text}')
	if *text == 'invalid' { return error('unknown key') }
	return Keystroke{ key: text.clone(), modifiers: Modifiers{ platform: text.starts_with('cmd-') } }
}

fn host_dispatch_key(mut _ Window, key Keystroke, mut _ App) {
	f := fixture.get()
	lock f.data {
		f.data.keys << key
	}
}

fn host_dispatch_event(mut _ Window, event MouseEvent, mut _ App) {
	f := fixture.get()
	lock f.data {
		f.data.events << event
	}
}

fn host_dispatch_action(mut _ Window, action Action, mut _ App) {
	f := fixture.get()
	lock f.data {
		f.data.actions << action
	}
}

fn host_render(mut _ Window) !Image {
	f := fixture.get()
	rlock f.data {
		if f.data.render_error { return error('GPU readback failed') }
	}
	return Image{ width: 1, height: 1, rgba: [u8(1), 2, 3, 255] }
}

fn mock_api() NativeApi {
	return unsafe {
		native_api(NativeApiDefinition{
			create_visual_platform: create_visual
			service:                get_service
			builtin:                builtin
			create_text_system:     create_text
			create_app:             create_app
			capture_supported:      capture_supported
			run_until_parked:       park
			advance_clock:          advance
			spawn:                  spawn_job
			timer:                  mock_timer
			timer_ready:            timer_ready
			now:                    now
			write_clipboard:        clipboard_write
			read_clipboard:         clipboard_read
			app:                    app_api(AppApiDefinition{
				set_mode:           set_mode
				open_window:        host_open_window
				begin_window:       host_begin_window
				end_window:         host_end_window
				find_window:        host_find_window
				read_window:        host_read_window
				new_entity:         host_new_entity
				reserve_entity:     host_reserve
				insert_entity:      host_insert
				entity_value:       host_entity_value
				lease_entity:       host_lease_entity
				end_entity_lease:   host_end_entity
				has_global:         host_has_global
				global_value:       host_global
				set_global:         host_set_global
				lease_global:       host_lease_global
				end_global_lease:   host_end_global
				platform_os:        host_os
				parse_keystroke:    host_parse_key
				dispatch_keystroke: host_dispatch_key
				dispatch_event:     host_dispatch_event
				dispatch_action:    host_dispatch_action
				render_to_image:    host_render
			})
		})
	}
}

fn make_context() VisualTestAppContext { return with_seed(token(1), token(22), mock_api(), 123) }

fn build_number(capture &Resource, _ &Entity, mut _ App) Value {
	return value_of(int(capture.id()))
}

fn make_entity_builder(number u64) EntityBuilder {
	return EntityBuilder{ capture: token(number), dispatch: unsafe { entity_builder_dispatch(build_number) } }
}

fn build_root(capture &Resource, mut _ Window, mut app App) Entity {
	return host_new_entity(mut app, 'Number', make_entity_builder(capture.id()))
}

fn make_window_builder(number u64) WindowBuilder {
	return WindowBuilder{ capture: token(number), dispatch: unsafe { window_builder_dispatch(build_root) } }
}

fn increment(mut value Value, mut _ App) int {
	number := number_of(&value) + 1
	set_number(mut value, number)
	return number
}

fn inspect_value(value &Value, _ &App) int { return number_of(value) }

fn inspect_mode(app &App) bool { return app.mode == .test }

fn set_normal(mut app App) int {
	app.mode = .normal
	return 99
}

fn check_not_leased(mut value Value, mut app App) int {
	key := 'Number'
	assert !app.api.has_global(&app, &key)
	return increment(mut value, mut app)
}

fn inspect_window(root Entity, mut window Window, mut app App) u64 {
	mut owned := root
	defer { owned.drop() }
	assert app.mode == .test
	return window.id
}

fn inspect_with_window(mut window Window, mut _ App) u64 { return window.id }

fn inspect_root(root Entity, _ &App) u64 {
	mut owned := root
	defer { owned.drop() }
	return owned.id
}

fn is_at_least(capture &Resource, value &Value) bool {
	return number_of(value) >= int(capture.id())
}

fn predicate(threshold u64) Predicate {
	return Predicate{ capture: token(threshold), dispatch: unsafe { predicate_dispatch(is_at_least) } }
}

fn run_future(capture &Resource) Resource {
	record('future:${capture.id()}')
	return token(999)
}

fn test_seed_constructor_shared_app_and_resource_lifetimes() {
	reset_fixture()
	for value, expected in {
		'':                     u64(0)
		'0':                    0
		'+17':                  17
		'-1':                   0
		' 2':                   0
		'2 ':                   0
		'18446744073709551615': u64(18446744073709551615)
		'18446744073709551616': 0
		'x':                    0
	} {
		assert parse_seed(&value) == expected
	}
	mut context := make_context()
	mut second := context.clone()
	assert context.read[bool](inspect_mode)
	assert context.is_screen_capture_supported()
	assert context.text_system().id() == 30
	mut executor := context.executor()
	mut foreground := context.foreground_executor()
	assert executor.id() == 11 && foreground.id() == 12
	assert context.update[int](set_normal) == 99
	assert !second.read[bool](inspect_mode)
	assert context.app.borrow_count() == 0
	f := fixture.get()
	rlock f.data {
		assert f.data.seed == 123
	}
	context.drop()
	assert drop_count(40) == 0
	second.drop()
	assert drop_count(40) == 1 && drop_count(30) == 1 && drop_count(22) == 1 && drop_count(21) == 1
	assert drop_count(1) == 0
	executor.drop()
	foreground.drop()
	assert drop_count(1) == 1 && drop_count(2) == 1
	reset_fixture()
}

fn test_offscreen_windows_root_callbacks_and_capture_errors() {
	reset_fixture()
	mut context := make_context()
	handle := context.open_offscreen_window_default(make_window_builder(7)) or { panic(err) }
	assert handle.id == 1
	f := fixture.get()
	rlock f.data {
		options := f.data.options[0]
		bounds := options.bounds or { panic('missing bounds') }
		assert bounds.origin == Point{ x: -10000, y: -10000 }
		assert bounds.size == Size{ width: 1280, height: 800 }
		assert !options.focus && options.show
	}
	assert context.update_window[u64](handle, inspect_window) or { panic(err) } == 1
	type_id := 'Number'
	root_id := context.read_window[u64](handle, &type_id, inspect_root) or { panic(err) }
	assert context.with_window[u64](root_id, inspect_with_window) or { panic('missing root window') } == 1
	assert context.with_window[u64](9999, inspect_with_window) == none
	image := context.capture_screenshot(handle) or { panic(err) }
	assert image.width == 1 && image.height == 1 && image.rgba == [u8(1), 2, 3, 255]
	lock f.data {
		f.data.render_error = true
	}
	if _ := context.capture_screenshot(handle) {
		assert false
	} else {
		assert err.msg() == 'GPU readback failed'
	}
	assert context.app.borrow_count() == 0
	lock f.data {
		f.data.window_exists = false
	}
	if _ := context.update_window[u64](handle, inspect_window) {
		assert false
	} else {
		assert err.msg() == 'window absent'
	}
	assert context.app.borrow_count() == 0
	context.drop()
	assert drop_count(7) == 2
	reset_fixture()
}

fn test_entity_reservation_globals_and_lease_restoration() {
	reset_fixture()
	mut context := make_context()
	type_id := 'Number'
	reservation := context.reserve_entity(type_id.clone())
	mut entity := context.insert_entity(reservation, make_entity_builder(8))
	assert context.read_entity[int](&entity, inspect_value) == 8
	assert context.update_entity[int](&entity, increment) == 9
	assert context.read_entity[int](&entity, inspect_value) == 9
	mut second := context.new_entity(type_id.clone(), make_entity_builder(17))
	assert context.read_entity[int](&second, inspect_value) == 17
	assert !context.has_global(&type_id)
	context.set_global(type_id.clone(), value_of(10))
	assert context.has_global(&type_id)
	assert context.read_global[int](&type_id, inspect_value) == 10
	assert context.update_global[int](&type_id, check_not_leased) == 11
	assert context.read_global[int](&type_id, inspect_value) == 11
	assert context.app.borrow_count() == 0
	assert 'lease_global' in call_log() && 'end_global' in call_log()
	entity.drop()
	second.drop()
	context.drop()
	reset_fixture()
}

fn test_keystroke_unicode_input_mouse_events_and_error_parking() {
	reset_fixture()
	mut context := make_context()
	handle := context.open_offscreen_window(Size{ width: 10, height: 20 }, make_window_builder(7)) or { panic(err) }
	keys := 'cmd-p\u00a0escape\tenter\n'
	context.simulate_keystrokes(handle, &keys)
	input := 'é👩‍💻'
	context.simulate_input(handle, &input)
	position := Point{ x: 13, y: 19 }
	mods := Modifiers{ shift: true }
	context.simulate_mouse_move(handle, position, .left, mods)
	context.simulate_click(handle, position, mods)
	context.dispatch_action(handle, Action{ type_id: 'Save', data: 'payload' })
	f := fixture.get()
	rlock f.data {
		assert f.data.keys.len == 7
		assert f.data.keys[0].key == 'cmd-p' && f.data.keys[0].modifiers.platform
		assert f.data.keys[3].key == 'é' && f.data.keys[6].key == '💻'
		assert f.data.keys[4].key_char or { '' } == '👩'
		assert f.data.keys[5].key == '‍'
		assert f.data.events.len == 3
		assert f.data.events[0].kind == .move && f.data.events[0].position == position
		assert f.data.events[1].kind == .down && (f.data.events[1].button or { panic('missing mouse button') }) == .left && f.data.events[1].click_count == 1 && !f.data.events[1].first_mouse
		assert f.data.events[2].kind == .up && f.data.events[2].click_count == 1
		assert f.data.parks == 6
		assert f.data.actions[0].type_id == 'Save' && f.data.actions[0].data == 'payload'
	}
	lock f.data {
		f.data.window_exists = false
	}
	context.simulate_event(handle, MouseEvent{ kind: .move })
	context.dispatch_action(handle, Action{ type_id: 'Ignored' })
	context.simulate_keystrokes(handle, &keys)
	rlock f.data {
		assert f.data.parks == 9 && f.data.keys.len == 7 && f.data.actions.len == 1
	}
	assert context.app.borrow_count() == 0
	context.drop()
	reset_fixture()
}

fn test_clipboard_and_owned_foreground_background_futures() {
	reset_fixture()
	mut context := make_context()
	assert context.read_from_clipboard() == none
	context.write_to_clipboard(ClipboardItem{ text: 'copied', bytes: [u8(1), 2] })
	item := context.read_from_clipboard() or { panic('clipboard missing') }
	assert item.text or { '' } == 'copied'
	assert item.bytes == [u8(1), 2]
	mut task := context.spawn(Future{ capture: token(71), dispatch: unsafe { future_dispatch(run_future) } })
	mut background := context.background_spawn(Future{ capture: token(72), dispatch: unsafe { future_dispatch(run_future) } })
	assert drop_count(71) == 0 && drop_count(72) == 0
	mut result1 := complete_job()
	mut result2 := complete_job()
	assert result1.id() == 999 && result2.id() == 999
	result1.drop()
	result2.drop()
	task.drop()
	background.drop()
	assert drop_count(71) == 1 && drop_count(72) == 1
	assert 'spawn:11' in call_log() && 'spawn:12' in call_log()
	mut cancelled := context.spawn(Future{ capture: token(73), dispatch: unsafe { future_dispatch(run_future) } })
	cancelled.drop()
	assert drop_count(73) == 1
	assert !('future:73' in call_log())
	context.drop()
	reset_fixture()
}

fn test_wait_condition_timeout_ordering_and_retained_context() {
	reset_fixture()
	mut context := make_context()
	mut entity := context.new_entity('Number', make_entity_builder(0))
	mut waiting := context.wait_for(&entity, predicate(1), 10_000_000)
	assert !(waiting.poll() or { panic(err) })
	context.advance_clock(10_000_000)
	assert !(waiting.poll() or { panic(err) })
	context.advance_clock(10_000_000)
	if _ := waiting.poll() {
		assert false
	} else {
		assert err.msg() == 'Timed out waiting for condition'
	}
	waiting.drop()
	mut satisfied := context.wait_for(&entity, predicate(1), 0)
	assert !(satisfied.poll() or { panic(err) })
	assert context.update_entity[int](&entity, increment) == 1
	context.advance_clock(10_000_000)
	assert satisfied.poll() or { panic(err) }
	assert context.app.borrow_count() == 0
	entity.drop()
	context.drop()
	assert drop_count(40) == 0
	satisfied.drop()
	assert drop_count(40) == 1
	reset_fixture()
}

fn test_animation_future_waits_two_frames_and_parks_once() {
	reset_fixture()
	mut context := make_context()
	mut animation := context.wait_for_animations()
	f := fixture.get()
	rlock f.data {
		assert f.data.timers.len == 0
	}
	assert !animation.poll()
	context.advance_clock(31_000_000)
	assert !animation.poll()
	rlock f.data {
		assert f.data.parks == 0
	}
	context.advance_clock(1_000_000)
	assert animation.poll() && animation.poll()
	rlock f.data {
		assert f.data.parks == 1
	}
	animation.drop()
	context.drop()
	reset_fixture()
}
