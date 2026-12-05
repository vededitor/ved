// SPDX-License-Identifier: Apache-2.0 OR MIT
module x11clipboard

import sync.arc

const fixture = arc.new(Fixture{})

struct Fixture {
	data      shared FixtureData
	servers   shared ServerSlots
	handovers shared HandoverSlots
}

struct ServerSlots {
mut:
	tasks []ServerTask
	ids   []u64
}

struct HandoverSlots {
mut:
	tasks []HandoverTask
	ids   []u64
}

struct ReadPlan implements Owned {
pub:
	target  u32
	events  []Event
	replies []PropertyReply
	failure string
}

struct RequestRecord implements IClone {
pub:
	kind      string
	window    u32
	property  u32
	type_atom u32
	bytes     []u8
	words     []u32
	event     Event
}

struct FixtureData {
mut:
	next_id           u64 = 10
	released          map[u64]int
	names             map[u64]string
	owner             map[u32]u32
	created           []WindowCreate
	connections       []u64
	plans             []ReadPlan
	events            []Event
	replies           []PropertyReply
	requests          []RequestRecord
	failures          string
	clock             i64
	conditions        map[u64]u64
	waits             []WaitConfig
	wait_epochs       []u64
	logs              []string
	manager_requested bool
	manager_mode      int
	joins             []u64
	panic_join        bool
	panic_message     ?string
	bad_screen        bool
	atom_name_queries int
	atom_names        map[u32]string
}

struct MockApi {}

fn (api &MockApi) thread_key(runtime &NativeHandle) u64 { return 1 }

fn reset_fixture() {
	f := fixture.get()
	lock f.servers {
		assert f.servers.tasks.len == 0
	}
	lock f.handovers {
		assert f.handovers.tasks.len == 0
	}
	lock f.data {
		f.data.owner.clear()
		f.data.created = []WindowCreate{}
		f.data.connections = []u64{}
		f.data.plans = []ReadPlan{}
		f.data.events = []Event{}
		f.data.replies = []PropertyReply{}
		f.data.requests = []RequestRecord{}
		f.data.failures = ''
		f.data.clock = 0
		f.data.waits = []WaitConfig{}
		f.data.wait_epochs = []u64{}
		f.data.logs = []string{}
		f.data.manager_requested = false
		f.data.manager_mode = 0
		f.data.joins = []u64{}
		f.data.panic_join = false
		f.data.panic_message = none
		f.data.bad_screen = false
		f.data.atom_name_queries = 0
		f.data.atom_names.clear()
	}
}

fn release_fixture_handle(id u64) {
	f := fixture.get()
	lock f.data {
		f.data.released[id] = f.data.released[id] + 1
	}
}

fn fixture_handle(name string) NativeHandle {
	f := fixture.get()
	mut id := u64(0)
	lock f.data {
		f.data.next_id++
		id = f.data.next_id
		f.data.names[id] = name
	}
	return native_handle(id, release_fixture_handle)
}

fn fixture_process() ClipboardProcess { return new_process(fixture_handle('runtime'), MockApi{}) }

fn mock_atoms() Atoms {
	return Atoms{ clipboard: 1, primary: 2, secondary: 3, clipboard_manager: 4, save_targets: 5, targets: 6, atom: 7, incr: 8, utf8_string: 9, utf8_mime_0: 10, utf8_mime_1: 11, string_atom: 12, text: 13, text_mime_unknown: 14, png_mime: 15, jpeg_mime: 16, webp_mime: 17, gif_mime: 18, svg_mime: 19, bmp_mime: 20, tiff_mime: 21, ico_mime: 22, pnm_mime: 23, arboard_clipboard: 24 }
}

fn fail_if(operation string) ! {
	f := fixture.get()
	rlock f.data {
		if f.data.failures == operation { return error('${operation} failure') }
	}
}

fn (api &MockApi) connect(runtime &NativeHandle, display &string) !ConnectResult {
	fail_if('connect')!
	handle := fixture_handle('connection')
	id := handle.id()
	f := fixture.get()
	mut bad := false
	lock f.data {
		f.data.connections << id
		bad = f.data.bad_screen
	}
	return ConnectResult{ connections: [handle], screen_index: if bad { 1 } else { 0 }, roots: [u32(50)] }
}

fn (api &MockApi) generate_id(runtime &NativeHandle, connection &NativeHandle) !u32 {
	fail_if('generate')!
	return u32(connection.id() + 1000)
}

fn (api &MockApi) create_window(runtime &NativeHandle, connection &NativeHandle, request WindowCreate) ! {
	fail_if('create')!
	f := fixture.get()
	lock f.data {
		f.data.created << request
	}
}

fn (api &MockApi) atoms(runtime &NativeHandle, connection &NativeHandle) !Atoms {
	fail_if('atoms')!
	return mock_atoms()
}

fn (api &MockApi) flush(runtime &NativeHandle, connection &NativeHandle) ! { fail_if('flush')! }

fn (api &MockApi) sync_connection(runtime &NativeHandle, connection &NativeHandle) ! {
	fail_if('sync')!
}

fn (api &MockApi) set_selection_owner(runtime &NativeHandle, connection &NativeHandle, window u32, selection u32, time u32) ! {
	fail_if('set_owner')!
	assert time == 0
	f := fixture.get()
	lock f.data {
		f.data.owner[selection] = window
	}
}

fn (api &MockApi) get_selection_owner(runtime &NativeHandle, connection &NativeHandle, selection u32) !u32 {
	fail_if('get_owner')!
	f := fixture.get()
	rlock f.data {
		return f.data.owner[selection]
	}
}

fn (api &MockApi) delete_property(runtime &NativeHandle, connection &NativeHandle, window u32, property u32) ! {
	fail_if('delete')!
	f := fixture.get()
	lock f.data {
		f.data.requests << RequestRecord{ kind: 'delete', window: window, property: property }
	}
}

fn (api &MockApi) convert_selection(runtime &NativeHandle, connection &NativeHandle, window u32, selection u32, target u32, property u32, time u32) ! {
	fail_if('convert')!
	assert time == 0
	f := fixture.get()
	lock f.data {
		f.data.requests << RequestRecord{ kind: 'convert', window: window, property: property, type_atom: target }
		if selection == mock_atoms().clipboard_manager {
			f.data.manager_requested = true
			return
		}
		if f.data.plans.len > 0 {
			plan := f.data.plans.pop_left()
			assert plan.target == target
			if plan.failure.len > 0 { return error(plan.failure) }
			f.data.events << plan.events
			for reply in plan.replies {
				f.data.replies << PropertyReply{ type_atom: reply.type_atom, value_len: reply.value_len, value: reply.value.clone() }
			}
		}
	}
}

fn (api &MockApi) poll_event(runtime &NativeHandle, connection &NativeHandle) !EventPoll {
	fail_if('poll')!
	f := fixture.get()
	lock f.data {
		if f.data.events.len > 0 {
			return EventPoll{ present: true, event: f.data.events.pop_left() }
		}
	}
	return EventPoll{}
}

fn (api &MockApi) wait_event(runtime &NativeHandle, connection &NativeHandle) !Event {
	fail_if('wait_event')!
	f := fixture.get()
	lock f.data {
		if f.data.events.len > 0 { return f.data.events.pop_left() }
	}
	return Event{ kind: .destroy_notify }
}

fn (api &MockApi) get_property(runtime &NativeHandle, connection &NativeHandle, request PropertyQuery) !PropertyReply {
	fail_if('get_property')!
	assert request.delete
	assert request.offset == 0
	assert request.length == u32(0xffffffff) / 4
	f := fixture.get()
	lock f.data {
		f.data.requests << RequestRecord{ kind: 'get_property', window: request.window, property: request.property, type_atom: request.type_atom }
		assert f.data.replies.len > 0
		return f.data.replies.pop_left()
	}
}

fn (api &MockApi) change_property8(runtime &NativeHandle, connection &NativeHandle, window u32, property u32, type_atom u32, bytes &[]u8) ! {
	fail_if('change8')!
	f := fixture.get()
	lock f.data {
		f.data.requests << RequestRecord{ kind: 'change8', window: window, property: property, type_atom: type_atom, bytes: bytes.clone() }
	}
}

fn (api &MockApi) change_property32(runtime &NativeHandle, connection &NativeHandle, window u32, property u32, type_atom u32, atoms &[]u32) ! {
	fail_if('change32')!
	f := fixture.get()
	lock f.data {
		f.data.requests << RequestRecord{ kind: 'change32', window: window, property: property, type_atom: type_atom, words: atoms.clone() }
	}
}

fn (api &MockApi) send_selection_notify(runtime &NativeHandle, connection &NativeHandle, event Event) ! {
	fail_if('send')!
	f := fixture.get()
	lock f.data {
		f.data.requests << RequestRecord{ kind: 'send', event: event }
	}
}

fn (api &MockApi) get_atom_name(runtime &NativeHandle, connection &NativeHandle, atom u32) ![]u8 {
	fail_if('atom_name')!
	f := fixture.get()
	lock f.data {
		f.data.atom_name_queries++
		if name := f.data.atom_names[atom] { return name.bytes() }
	}
	return 'atom-${atom}'.bytes()
}

fn (api &MockApi) destroy_window(runtime &NativeHandle, connection &NativeHandle, window u32) ! {
	fail_if('destroy')!
	f := fixture.get()
	lock f.data {
		f.data.requests << RequestRecord{ kind: 'destroy', window: window }
		f.data.events << Event{ kind: .destroy_notify }
	}
}

fn (api &MockApi) new_condition(runtime &NativeHandle) NativeHandle {
	handle := fixture_handle('condition')
	f := fixture.get()
	lock f.data {
		f.data.conditions[handle.id()] = 0
	}
	return handle
}

fn (api &MockApi) condition_epoch(runtime &NativeHandle, condition &NativeHandle) u64 {
	f := fixture.get()
	rlock f.data {
		return f.data.conditions[condition.id()]
	}
}

fn (api &MockApi) notify_all(runtime &NativeHandle, condition &NativeHandle) {
	f := fixture.get()
	lock f.data {
		f.data.conditions[condition.id()]++
	}
}

fn (api &MockApi) wait_condition(runtime &NativeHandle, condition &NativeHandle, epoch u64, wait WaitConfig) WaitWake {
	f := fixture.get()
	mut manager := false
	mut mode := 0
	lock f.data {
		f.data.waits << wait
		f.data.wait_epochs << epoch
		manager = f.data.manager_requested
		f.data.manager_requested = false
		mode = f.data.manager_mode
		if f.data.conditions[condition.id()] != epoch { return .notified }
	}
	if manager && mode in [1, 2] {
		drive_manager(mode)
		return .notified
	}
	if manager && mode == 3 { return .unexpected }
	return .timed_out
}

fn (api &MockApi) now_ms(runtime &NativeHandle) i64 {
	f := fixture.get()
	rlock f.data {
		return f.data.clock
	}
}

fn (api &MockApi) sleep_ms(runtime &NativeHandle, duration i64) {
	f := fixture.get()
	lock f.data {
		f.data.clock += duration
	}
}

fn (api &MockApi) spawn_server(runtime &NativeHandle, task ServerTask) !NativeHandle {
	handle := fixture_handle('server_thread')
	id := handle.id()
	f := fixture.get()
	lock f.servers {
		f.servers.tasks << task
		f.servers.ids << id
	}
	return handle
}

fn (api &MockApi) spawn_handover(runtime &NativeHandle, task HandoverTask) !NativeHandle {
	mut owned := task
	if _ := fail_if('spawn_handover') {
	} else {
		owned.drop()
		return err
	}
	handle := fixture_handle('handover_thread')
	id := handle.id()
	f := fixture.get()
	lock f.handovers {
		f.handovers.tasks << owned
		f.handovers.ids << id
	}
	return handle
}

fn (api &MockApi) join_thread(runtime &NativeHandle, join_handle &NativeHandle) JoinResult {
	id := join_handle.id()
	f := fixture.get()
	mut server := []ServerTask{}
	mut handover := []HandoverTask{}
	lock f.servers {
		for i in 0 .. f.servers.ids.len {
			if f.servers.ids[i] == id {
				server << f.servers.tasks.pop_left()
				f.servers.ids.delete(i)
				break
			}
		}
	}
	lock f.handovers {
		for i in 0 .. f.handovers.ids.len {
			if f.handovers.ids[i] == id {
				handover << f.handovers.tasks.pop_left()
				f.handovers.ids.delete(i)
				break
			}
		}
	}
	for server.len > 0 { run_server(server.pop()) }
	for handover.len > 0 { shut_down(handover.pop()) }
	lock f.data {
		f.data.joins << id
		return JoinResult{ panicked: f.data.panic_join, message: f.data.panic_message }
	}
}

fn (api &MockApi) hash_bytes(runtime &NativeHandle, bytes &[]u8) u64 {
	mut hash := u64(0)
	for byte in *bytes { hash = hash * 31 + u64(byte) }
	return hash
}

fn (api &MockApi) log(runtime &NativeHandle, level LogLevel, message &string) {
	f := fixture.get()
	lock f.data {
		f.data.logs << message.clone()
	}
}

fn pop_server() ServerTask {
	f := fixture.get()
	lock f.servers {
		assert f.servers.tasks.len > 0
		return f.servers.tasks.pop_left()
	}
}

fn put_server(task ServerTask) {
	f := fixture.get()
	lock f.servers {
		f.servers.tasks << task
	}
}

fn drive_manager(order int) {
	mut task := pop_server()
	inner := task.contexts[0].get()
	a := inner.atoms
	notify := Event{ kind: .selection_notify, selection: a.clipboard_manager, property: 0 }
	request := Event{ kind: .selection_request, selection: a.clipboard, target: a.utf8_string, property: 24, requestor: 99 }
	if order == 1 {
		task.step(notify) or { panic(err) }
		task.step(request) or { panic(err) }
	} else {
		task.step(request) or { panic(err) }
		task.step(notify) or { panic(err) }
	}
	put_server(task)
}

fn is_native_alive(weak &NativeWeak) bool {
	mut owner := weak.upgrade() or { return false }
	owner.drop()
	return true
}

fn release_count(id u64) int {
	f := fixture.get()
	rlock f.data {
		return f.data.released[id]
	}
}

fn finish_process(mut clipboard Clipboard, mut process ClipboardProcess) {
	clipboard.drop()
	process.wait_for_clipboard_handovers()
	process.drop()
}

fn queue_plan(target u32, format u32, bytes []u8) {
	a := mock_atoms()
	f := fixture.get()
	lock f.data {
		f.data.plans << ReadPlan{ target: target, events: [Event{ kind: .selection_notify, requestor: 99, selection: a.clipboard, target: target, property: a.arboard_clipboard }], replies: [PropertyReply{ type_atom: format, value_len: u32(bytes.len), value: bytes }] }
	}
}

fn set_failure(name string) {
	f := fixture.get()
	lock f.data {
		f.data.failures = name
	}
}

fn test_process_reuse_last_owner_handover_and_replacement_lifetimes() {
	reset_fixture()
	mut process := fixture_process()
	mut first := process.clipboard(':0') or { panic(err) }
	weak := first.server_weak()
	id := first.server_lease().id
	mut second := process.clipboard(':1') or { panic(err) }
	assert second.server_lease().id == id
	first.drop()
	assert is_native_alive(&weak)
	f := fixture.get()
	rlock f.handovers {
		assert f.handovers.tasks.len == 0
	}
	second.drop()
	rlock f.handovers {
		assert f.handovers.tasks.len == 1
	}
	assert is_native_alive(&weak)
	mut replacement := process.clipboard(':2') or { panic(err) }
	assert replacement.server_lease().id != id
	process.wait_for_clipboard_handovers()
	assert !is_native_alive(&weak)
	assert release_count(id) == 1
	finish_process(mut replacement, mut process)
}

fn test_owned_text_waits_and_owner_data_order() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	a := mock_atoms()
	clipboard.set_text('hello'.to_owned(), .clipboard, WaitConfig{ kind: .until, deadline_ms: 77 }) or { panic(err) }
	assert clipboard.is_owner(.clipboard)
	item := clipboard.get_any(.clipboard) or { panic(err) }
	assert item.kind == .text
	assert item.text == 'hello'
	clipboard.set_text('other'.to_owned(), .primary, WaitConfig{ kind: .forever }) or { panic(err) }
	f := fixture.get()
	rlock f.data {
		assert f.data.waits.len == 2
		assert f.data.waits[0].deadline_ms == 77
		assert f.data.waits[1].kind == .forever
		assert f.data.wait_epochs == [u64(1), 1]
		assert f.data.created[0].property_change
		assert f.data.created[0].structure_notify
		assert f.data.created[0].width == 1
	}
	inner := clipboard.inner.get()
	inner.write([ClipboardData{ bytes: [u8(12)], format: a.text },
		ClipboardData{ bytes: [u8(9)], format: a.utf8_string }], .clipboard, WaitConfig{}) or { panic(err) }
	result := inner.read(&[a.utf8_string, a.text], .clipboard) or { panic(err) }
	assert result.format == a.text
	finish_process(mut clipboard, mut process)
}

fn test_image_png_source_label_and_latin1_and_utf8_failure() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	clipboard.set_image(Image{ format: .jpeg, bytes: [u8(1), 2, 3] }, .clipboard, WaitConfig{}) or { panic(err) }
	image := clipboard.get_any(.clipboard) or { panic(err) }
	assert image.images[0].format == .png
	assert image.images[0].id == 1026
	assert clipboard.image_format_atom(.pnm) == 23
	inner := clipboard.inner.get()
	a := inner.atoms
	inner.write([ClipboardData{ bytes: [u8(65), 233], format: a.string_atom }], .clipboard, WaitConfig{}) or { panic(err) }
	text := clipboard.get_any(.clipboard) or { panic(err) }
	assert text.text == 'Aé'
	inner.write([ClipboardData{ bytes: [u8(255)], format: a.utf8_string }], .clipboard, WaitConfig{}) or { panic(err) }
	if _ := clipboard.get_any(.clipboard) {
		assert false
	} else {
		assert err.code() == int(ErrorKind.conversion_failure)
	}
	finish_process(mut clipboard, mut process)
}

fn test_targets_precedence_and_conversion_type_validation() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	a := mock_atoms()
	queue_plan(a.targets, a.atom, [u8(a.text), 0, 0, 0, u8(a.png_mime), 0, 0, 0, u8(255)])
	queue_plan(a.png_mime, a.png_mime, [u8(7)])
	image := clipboard.get_any(.clipboard) or { panic(err) }
	assert image.kind == .image
	assert image.images[0].bytes == [u8(7)]
	queue_plan(a.targets, a.atom, [u8(a.png_mime), 0, 0, 0])
	queue_plan(a.png_mime, 999, [u8(1)])
	if _ := clipboard.get_any(.clipboard) {
		assert false
	} else {
		assert err.code() == int(ErrorKind.conversion_failure)
	}
	finish_process(mut clipboard, mut process)
}

fn test_fallback_unsupported_empty_and_fatal_conversions() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	inner := clipboard.inner.get()
	a := inner.atoms
	queue_plan(a.targets, a.text, []u8{})
	queue_plan(a.utf8_string, 999, [u8(1)])
	queue_plan(a.text, a.text, 'ok'.bytes())
	formats := [a.utf8_string, a.text]
	result := inner.read(&formats, .clipboard) or { panic(err) }
	assert result.bytes.bytestr() == 'ok'
	f := fixture.get()
	lock f.data {
		f.data.plans << ReadPlan{ target: a.targets, events: [Event{ kind: .selection_notify, property: 0, target: a.targets }] }
	}
	queue_plan(a.utf8_string, a.utf8_string, 'plain'.bytes())
	plain := inner.read(&formats, .clipboard) or { panic(err) }
	assert plain.bytes.bytestr() == 'plain'
	rlock f.data {
		assert 'Clipboard TARGETS query failed with ContentNotAvailable - "The clipboard contents were not available in the requested format or the clipboard is empty."' in f.data.logs
	}
	lock f.data {
		f.data.plans << ReadPlan{ target: a.targets, failure: 'targets unavailable' }
		f.data.plans << ReadPlan{ target: a.utf8_string, events: [Event{ kind: .selection_notify, property: 0, target: a.utf8_string }] }
		f.data.plans << ReadPlan{ target: a.text, failure: 'connection lost' }
	}
	if _ := inner.read(&formats, .clipboard) {
		assert false
	} else {
		assert err.msg().contains('connection lost')
	}
	rlock f.data {
		assert 'Clipboard TARGETS query failed with Unknown { .. } - "Unknown error while interacting with the clipboard: targets unavailable"' in f.data.logs
	}
	finish_process(mut clipboard, mut process)
}

fn test_incremental_segments_and_exact_short_timeout_reset() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	inner := clipboard.inner.get()
	h := inner.host.get()
	mut reader := new_context(h, &inner.display) or { panic(err) }
	a := inner.atoms
	f := fixture.get()
	lock f.data {
		f.data.plans << ReadPlan{
			target:  a.utf8_string
			events:  [
				Event{ kind: .property_notify, atom: a.arboard_clipboard, state: .new_value },
				Event{ kind: .selection_notify, selection: a.clipboard, target: a.utf8_string, property: a.arboard_clipboard, requestor: 3 },
				Event{ kind: .selection_notify, selection: a.clipboard, target: a.utf8_string, property: a.arboard_clipboard },
				Event{ kind: .property_notify, atom: 999 },
				Event{ kind: .property_notify, atom: a.arboard_clipboard, state: .new_value, window: 3 },
				Event{ kind: .property_notify, atom: a.arboard_clipboard, state: .new_value, window: 3 },
			]
			replies: [
				PropertyReply{ type_atom: a.incr, value_len: 4, value: [u8(2), 0, 0, 0] },
				PropertyReply{ type_atom: a.incr, value_len: 4, value: [u8(2), 0, 0, 0] },
				PropertyReply{ type_atom: a.utf8_string, value_len: 2, value: 'hi'.bytes() },
				PropertyReply{ type_atom: a.utf8_string, value_len: 0 },
			]
		}
	}
	result := inner.read_single(&reader, .clipboard, a.utf8_string) or { panic(err) }
	assert result.bytes.bytestr() == 'hi'
	assert result.format == a.utf8_string
	rlock f.data {
		assert f.data.requests.filter(it.kind == 'get_property').len == 4
		assert f.data.logs.any(it.contains('already expecting INCR'))
	}
	mut progress := ReadProgress{ using_incr: true, timeout_end: 999 }
	lock f.data {
		f.data.clock = 23
		f.data.replies << PropertyReply{ type_atom: a.atom, value_len: 1, value: [u8(7)] }
	}
	assert !inner.handle_read_property_notify(&reader, a.targets, mut progress, Event{ kind: .property_notify, atom: a.arboard_clipboard, state: .new_value }) or { panic(err) }
	assert progress.timeout_end == 33
	assert progress.incr_data == [u8(7)]
	reader.drop()
	finish_process(mut clipboard, mut process)
}

fn test_read_notify_rejections_ignored_events_and_timeout() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	inner := clipboard.inner.get()
	h := inner.host.get()
	mut reader := new_context(h, &inner.display) or { panic(err) }
	a := inner.atoms
	mut progress := ReadProgress{}
	for event in [Event{ property: 0, target: a.text }, Event{ property: 24, target: 999 }] {
		if _ := inner.handle_read_selection_notify(&reader, a.text, mut progress, event) {
			assert false
		} else {
			assert err.code() == int(ErrorKind.content_not_available)
		}
	}
	ignored := inner.handle_read_selection_notify(&reader, a.text, mut progress, Event{ property: 24, target: a.text, selection: 999 }) or { panic(err) }
	assert ignored.kind == .event_not_recognized
	assert !inner.handle_read_property_notify(&reader, a.text, mut progress, Event{ atom: 24, state: .deleted }) or { panic(err) }
	f := fixture.get()
	lock f.data {
		f.data.events << Event{ kind: .other, debug_text: 'Unknown([33, 0, 7, 0, 99, 0, 0, 0])'.to_owned() }
	}
	if _ := inner.read_single(&reader, .clipboard, a.text) {
		assert false
	} else {
		assert err.code() == int(ErrorKind.content_not_available)
	}
	rlock f.data {
		assert f.data.clock == 4000
		assert 'An unexpected event arrived while reading the clipboard: Unknown([33, 0, 7, 0, 99, 0, 0, 0])' in f.data.logs
	}
	reader.drop()
	finish_process(mut clipboard, mut process)
}

fn test_served_targets_aliases_exact_contents_and_unknown_selection() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	clipboard.set_text('hello', .clipboard, WaitConfig{}) or { panic(err) }
	inner := clipboard.inner.get()
	a := inner.atoms
	inner.handle_selection_request(Event{ selection: a.clipboard, target: a.targets, requestor: 44, property: 55, sequence: 8, time: 9 }) or { panic(err) }
	inner.handle_selection_request(Event{ selection: a.clipboard, target: a.utf8_string, requestor: 44, property: 56 }) or { panic(err) }
	inner.handle_selection_request(Event{ selection: a.clipboard, target: a.utf8_mime_0, requestor: 44, property: 57 }) or { panic(err) }
	inner.handle_selection_request(Event{ selection: 999, target: a.text }) or { panic(err) }
	f := fixture.get()
	rlock f.data {
		assert f.data.requests[0].words == [a.targets, a.save_targets, a.utf8_string, a.utf8_mime_0,
			a.utf8_mime_1]
		assert f.data.requests[1].event.sequence == 8
		assert f.data.requests[1].event.time == 9
		assert f.data.requests[2].bytes.bytestr() == 'hello'
		assert f.data.requests[4].event.property == 0
		assert f.data.requests.len == 5
	}
	finish_process(mut clipboard, mut process)
}

fn test_clear_notification_and_stopped_worker_write_failure() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	clipboard.set_text('hello', .clipboard, WaitConfig{}) or { panic(err) }
	mut task := pop_server()
	inner := clipboard.inner.get()
	a := inner.atoms
	assert task.step(Event{ kind: .selection_clear, selection: a.clipboard }) or { panic(err) }
	if _ := inner.read(&[a.utf8_string], .clipboard) {
		assert false
	} else {
		assert err.code() == int(ErrorKind.content_not_available)
	}
	assert !task.step(Event{ kind: .destroy_notify }) or { panic(err) }
	task.drop()
	if _ := clipboard.set_text('later', .clipboard, WaitConfig{}) {
		assert false
	} else {
		assert err.msg().contains('handler thread')
	}
	// Source's exact strong-count condition cannot schedule a handover after worker exit.
	f := fixture.get()
	lock f.servers {
		f.servers.ids = []u64{}
	}
	clipboard.drop()
	process.drop()
}

fn test_manager_notification_order_and_handover_join() {
	for mode in [1, 2] {
		reset_fixture()
		mut process := fixture_process()
		mut clipboard := process.clipboard(':0') or { panic(err) }
		weak := clipboard.server_weak()
		clipboard.set_text('persist', .clipboard, WaitConfig{}) or { panic(err) }
		f := fixture.get()
		lock f.data {
			f.data.manager_mode = mode
		}
		finish_process(mut clipboard, mut process)
		assert !is_native_alive(&weak)
		rlock f.data {
			assert f.data.joins.len == 2
			assert f.data.waits.last().deadline_ms == 100
			assert !f.data.logs.any(it.contains('timed out'))
		}
	}
}

fn test_manager_requires_written_contents_and_ignores_unrelated_notify() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	clipboard.set_text('hello', .clipboard, WaitConfig{}) or { panic(err) }
	mut task := pop_server()
	inner := clipboard.inner.get()
	a := inner.atoms
	lock inner.data {
		inner.data.handover = .in_progress
	}
	task.step(Event{ kind: .selection_notify, selection: a.clipboard_manager, property: 0 }) or { panic(err) }
	task.step(Event{ kind: .selection_request, selection: a.clipboard, target: a.targets, property: 24 }) or { panic(err) }
	rlock inner.data {
		assert inner.data.handover == .in_progress
	}
	task.step(Event{ kind: .selection_notify, selection: a.clipboard }) or { panic(err) }
	task.step(Event{ kind: .selection_request, selection: a.clipboard, target: a.utf8_string, property: 24 }) or { panic(err) }
	rlock inner.data {
		assert inner.data.handover == .finished
	}
	put_server(task)
	finish_process(mut clipboard, mut process)
}

fn test_handover_timeout_unexpected_wake_and_join_panic_messages() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	clipboard.set_text('persist', .clipboard, WaitConfig{}) or { panic(err) }
	inner := clipboard.inner.get()
	f := fixture.get()
	inner.ask_clipboard_manager_to_request_our_data() or { panic(err) }
	lock f.data {
		f.data.manager_mode = 3
	}
	if _ := inner.ask_clipboard_manager_to_request_our_data() {
		assert false
	} else {
		assert err.msg().contains('should be unreachable')
	}
	lock f.data {
		f.data.manager_mode = 0
		f.data.panic_join = true
		f.data.panic_message = 'boom'.to_owned()
	}
	finish_process(mut clipboard, mut process)
	rlock f.data {
		assert f.data.logs.any(it.contains("Panic message: 'boom'"))
		assert f.data.logs.any(it == 'The clipboard handover thread panicked.')
		assert f.data.logs.any(it.contains('timed out'))
	}
}

fn test_owner_errors_error_formatting_and_atom_cache() {
	reset_fixture()
	mut process := fixture_process()
	mut clipboard := process.clipboard(':0') or { panic(err) }
	inner := clipboard.inner.get()
	set_failure('set_owner')
	if _ := clipboard.set_text('x', .clipboard, WaitConfig{}) {
		assert false
	} else {
		assert err.code() == int(ErrorKind.clipboard_occupied)
	}
	set_failure('get_owner')
	assert !clipboard.is_owner(.clipboard)
	set_failure('')
	assert inner.atom_name(123) == 'atom-123'
	assert inner.atom_name(123) == 'atom-123'
	f := fixture.get()
	rlock f.data {
		assert f.data.atom_name_queries == 1
	}
	set_failure('atom_name')
	assert inner.atom_name(456) == 'FAILED-TO-GET-THE-ATOM-NAME'
	set_failure('')
	assert inner.atom_name(456) == 'FAILED-TO-GET-THE-ATOM-NAME'
	assert parse_formats(&[u8(1), 2, 3, 4, 5]) == [u32(0x04030201)]
	assert unknown('problem'.to_owned()).debug() == 'Unknown { .. } - "Unknown error while interacting with the clipboard: problem"'
	assert ClipboardError{ kind: .content_not_available }.msg().contains('clipboard is empty')
	assert ClipboardError{ kind: .conversion_failure }.debug().starts_with('ConversionFailure -')
	lock f.data {
		f.data.atom_names[mock_atoms().utf8_string] = 'quote"\\\n\0é\u0301\u00a0\u200d\ue000\u0378ﾞ界'.to_owned()
	}
	clipboard.set_text('payload', .clipboard, WaitConfig{}) or { panic(err) }
	item := clipboard.get_any(.clipboard) or { panic(err) }
	assert item.text == 'payload'
	rlock f.data {
		assert 'read clipboard as format "quote\\"\\\\\\n\\0é\\u{301}\\u{a0}\\u{200d}\\u{e000}\\u{378}ﾞ界"' in f.data.logs
	}
	finish_process(mut clipboard, mut process)
}

fn test_native_handle_clone_weak_and_constructor_failures_release() {
	reset_fixture()
	mut resource := fixture_handle('probe')
	id := resource.id()
	weak := resource.downgrade()
	mut cloned := resource.clone()
	resource.drop()
	assert is_native_alive(&weak)
	cloned.drop()
	assert !is_native_alive(&weak)
	assert release_count(id) == 1
	for failure in ['generate', 'create', 'flush', 'atoms'] {
		set_failure(failure)
		mut process := fixture_process()
		if _ := process.clipboard(':0') {
			assert false
		} else {
			assert err.msg().contains('failure')
		}
		process.drop()
		f := fixture.get()
		rlock f.data {
			assert f.data.released[f.data.connections.last()] == 1
		}
	}
	set_failure('')
	f := fixture.get()
	lock f.data {
		f.data.bad_screen = true
	}
	mut process := fixture_process()
	if _ := process.clipboard(':0') {
		assert false
	} else {
		assert err.msg().contains('no screen found')
	}
	process.drop()
	rlock f.data {
		assert f.data.released[f.data.connections.last()] == 1
	}
}
