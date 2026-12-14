module debuggervariablelist

import encoding.utf8
import sync.arc

struct NativeFixture {
mut:
	releases        map[u64]int
	future_releases map[u64]int
	cancellations   map[u64]int
}

__global variable_native_fixture = NativeFixture{}

fn reset_native_fixture() {
	variable_native_fixture.releases = map[u64]int{}
	variable_native_fixture.future_releases = map[u64]int{}
	variable_native_fixture.cancellations = map[u64]int{}
}

fn release_native(_ NativeKind, id u64) { variable_native_fixture.releases[id]++ }

fn release_future(id u64, cancel bool) {
	variable_native_fixture.future_releases[id]++
	if cancel { variable_native_fixture.cancellations[id]++ }
}

fn native(id u64, kind NativeKind) arc.Arc[Native] { return own_native(id, kind, release_native) }

fn expired(weak &arc.Weak[Native]) bool {
	mut owner := weak.upgrade() or { return true }
	owner.drop()
	return false
}

struct Recorded {
	call       Call
	entity     u64
	frame      ?i64
	reference  i64
	text       string
	other      string
	flag       bool
	select_all bool
	font_size  string
	access     []Access
	menu       []MenuItem
	context    []arc.Weak[DataContext]
}

struct TestHost {
mut:
	next_id      u64 = 100
	next_future  u64 = 1000
	requests     []Recorded
	scope_values []Scope
	children     map[i64][]Variable
	watch_values []Watcher
	caps         Capabilities = Capabilities{ set_variable: true, data_breakpoints: true, read_memory: true }
	edited_text  string       = 'edited'
	pending      int
	fail_poll    bool
	result_text  string
	has_result   bool
	information  []DataInfo
}

fn (mut host TestHost) record(request &Request) {
	mut context := []arc.Weak[DataContext]{}
	for owner in &request.context { context << owner.downgrade() }
	host.requests << Recorded{ call: request.call, entity: request.entity, frame: request.frame, reference: request.reference, text: request.text.clone(), other: request.other.clone(), flag: request.flag, select_all: request.select_all, font_size: request.font_size.clone(), access: request.access.clone(), menu: request.menu.clone(), context: context }
}

fn (mut host TestHost) invoke(request Request) !Reply {
	mut owned := request
	defer { owned.drop() }
	host.record(&owned)
	kind := match owned.call {
		.new_focus { NativeKind.focus }
		.subscribe_frames, .subscribe_session, .subscribe_focus_out, .subscribe_menu {
			NativeKind.subscription
		}
		.new_editor { NativeKind.editor }
		.new_menu { NativeKind.menu }
		else { return Reply{} }
	}
	host.next_id++
	return Reply{ handles: [native(host.next_id, kind)] }
}

fn (mut host TestHost) start(_ &arc.Arc[Native], request Request) !Operation {
	mut owned := request
	defer { owned.drop() }
	host.record(&owned)
	host.next_future++
	return Operation{ id: host.next_future, release: release_future }
}

fn (mut host TestHost) poll(_ &Operation) !Poll {
	if host.pending > 0 {
		host.pending--
		return Poll{ pending: true }
	}
	if host.fail_poll { return error('native future failed') }
	return Poll{ text: host.result_text.clone(), has_text: host.has_result, data_info: host.information.clone() }
}

fn (mut host TestHost) scopes(_ &arc.Arc[Native], _ i64) []Scope {
	return host.scope_values.clone()
}

fn (mut host TestHost) variables(_ &arc.Arc[Native], reference i64) []Variable {
	if reference !in host.children { return [] }
	return host.children[reference].clone()
}

fn (mut host TestHost) watchers(_ &arc.Arc[Native]) []Watcher { return host.watch_values.clone() }

fn (mut host TestHost) capabilities(_ &arc.Arc[Native]) Capabilities { return host.caps }

fn (mut host TestHost) editor_text(_ &arc.Arc[Native]) string { return host.edited_text.clone() }

fn (mut host TestHost) is_alphabetic(character rune) bool { return utf8.is_letter(character) }

fn fixture_list(mut host TestHost) VariableList {
	running := native(5, .running)
	return new_variable_list(native(1, .view), native(2, .session), native(3, .stack_frames), native(4, .memory), running.downgrade(), mut host) or { panic(err) }
}

fn fixture_host() TestHost {
	return TestHost{
		scope_values: [Scope{ name: 'Locals', variables_reference: 10 },
			Scope{ name: 'Globals', variables_reference: 20 },
			Scope{ name: 'Registers', variables_reference: 30, expensive: true }]
		children:     {
			i64(10): [
				Variable{ name: 'alpha', value: '1', variables_reference: 11, evaluate_name: 'eval.alpha', has_evaluate_name: true },
				Variable{ name: 'beta', value: '2' },
			]
			i64(11): [Variable{ name: 'child', value: '3' }]
			i64(20): [Variable{ name: 'global', value: '4' }]
		}
	}
}

fn select_variable(mut list VariableList, name string) {
	for entry in &list.entries {
		if entry.entry.kind == .variable && entry.entry.variable.name == name {
			list.selection = [entry.path.clone()]
			return
		}
	}
	panic('missing variable ${name}')
}

fn test_paths_borrowed_variants_and_item_ids() {
	root := for_scope('Locals')
	child := root.with_child('Locals').with_child('x').with_name('x')
	assert root.leaf_name == ['Locals']
	assert child.leaf_name == ['x']
	assert child.indices.get().names == ['Locals', 'x']
	cloned := child.clone()
	assert child.same(&cloned)
	empty_child := root.with_child('')
	assert !for_scope('').same(&empty_child)
	entry := ListEntry{ entry: DapEntry{ kind: .variable, variable: Variable{ name: 'x', value: '2' } }, path: child }
	assert (entry.as_variable() or { panic('borrow') }).value == '2'
	assert entry.as_watcher() == none
	assert entry.item_id() == 'variable-x-Locals-x'
	assert entry.item_value_id() == 'variable-x-Locals-x-value'
}

fn test_scope_building_expansion_parent_refresh_and_width() {
	mut host := fixture_host()
	host.watch_values = [Watcher{ expression: 'first', value: '0' },
		Watcher{ expression: 'second', value: '1' }]
	mut list := fixture_list(mut host)
	mut cx := UiContext{ text_pixels: 1 }
	list.selected_stack_frame_id = 7
	list.build_entries(mut host, mut cx)
	assert list.entries.len == 7
	assert list.entries[0].entry.watcher.expression == 'second'
	assert list.entries[1].entry.watcher.expression == 'first'
	assert list.entries[2].entry.scope.name == 'Locals'
	assert list.entries[3].entry.variable.name == 'alpha'
	assert list.entries[5].entry.scope.name == 'Globals'
	assert list.entries[6].entry.scope.expensive
	alpha_path := list.entries[3].path.clone()
	assert list.entry_states[alpha_path.key()].parent_reference == 10
	list.toggle_entry(&alpha_path, mut host, mut cx)
	assert list.entries[4].entry.variable.name == 'child'
	assert list.entry_states[list.entries[4].path.key()].parent_reference == 11
	assert list.entry_states[list.entries[4].path.key()].depth == 3
	assert list.completion_variables().len == 3
	assert list.max_width_index == ?int(4)
	list.handle_session_event(.historic_snapshot_selected, mut host, mut cx)
	assert list.selected_stack_frame_id == none
	assert list.entries.len == 8
	list.disabled(true, mut cx)
	notifications := cx.notifications
	list.disabled(true, mut cx)
	assert cx.notifications == notifications
	mut filtered_host := TestHost{
		scope_values: [
			Scope{ name: 'Local empty', variables_reference: 1 },
			Scope{ name: 'Only non-local', variables_reference: 2 },
		]
		children:     {
			i64(2): [Variable{ name: 'hidden' }]
		}
	}
	mut filtered := fixture_list(mut filtered_host)
	filtered.selected_stack_frame_id = 1
	filtered.build_entries(mut filtered_host, mut cx)
	assert filtered.entries.len == 1
	assert !filtered.entry_states[filtered.entries[0].path.key()].is_expanded
}

fn test_navigation_edit_confirm_and_native_editor_release() {
	reset_native_fixture()
	mut host := fixture_host()
	mut list := fixture_list(mut host)
	mut cx := UiContext{}
	list.handle_stack_frame_list_events(.selected_changed, 7, mut host, mut cx) or { panic(err) }
	assert host.requests.last().call == .refresh_watchers
	list.select_prev(mut host, mut cx) or { panic(err) }
	assert list.selection[0].same(&list.entries[list.entries.len - 1].path)
	list.select_next(mut host, mut cx) or { panic(err) }
	assert list.selection[0].same(&list.entries[0].path)
	select_variable(mut list, 'alpha')
	list.edit_variable(mut host, mut cx) or { panic(err) }
	assert list.edited_path.len == 1
	editor_id := list.edited_path[0].editor.get().id
	weak_editor := list.edited_path[0].editor.downgrade()
	assert host.requests[host.requests.len - 2].select_all
	assert host.requests[host.requests.len - 2].flag
	list.confirm(mut host) or { panic(err) }
	assert host.requests.last().call == .set_variable
	assert host.requests.last().reference == 10
	assert host.requests.last().text == 'alpha'
	assert host.requests.last().other == 'edited'
	assert expired(&weak_editor)
	assert variable_native_fixture.releases[editor_id] == 1
	list.copy_variable_name(mut host) or { panic(err) }
	assert host.requests.last().text == 'alpha'
	list.expand_selected_entry(mut host, mut cx) or { panic(err) }
	assert list.entry_states[list.selection[0].key()].is_expanded
	list.collapse_selected_entry(mut host, mut cx) or { panic(err) }
	assert !list.entry_states[list.selection[0].key()].is_expanded
}

fn detach_copy(mut host TestHost, mut cx UiContext) arc.Weak[Native] {
	mut list := fixture_list(mut host)
	list.selected_stack_frame_id = 7
	list.build_entries(mut host, mut cx)
	select_variable(mut list, 'alpha')
	list.copy_variable_value(mut host, mut cx) or { panic(err) }
	return list.identity.downgrade()
}

fn test_detached_copy_survives_view_and_cancels_native_future() {
	reset_native_fixture()
	mut host := fixture_host()
	host.pending = 1
	host.has_result = true
	host.result_text = 'evaluated'
	mut cx := UiContext{}
	view := detach_copy(mut host, mut cx)
	assert expired(&view)
	assert variable_native_fixture.releases[1] == 1
	assert cx.detached.len == 1
	assert host.requests.last().text == 'eval.alpha'
	poll_detached(mut host, mut cx) or { panic(err) }
	assert cx.detached.len == 1
	assert variable_native_fixture.future_releases[1001] == 0
	poll_detached(mut host, mut cx) or { panic(err) }
	assert cx.detached.len == 0
	assert host.requests.last().text == 'evaluated'
	assert variable_native_fixture.future_releases[1001] == 1
	assert variable_native_fixture.cancellations[1001] == 0
	mut list := fixture_list(mut host)
	list.selected_stack_frame_id = 1
	list.build_entries(mut host, mut cx)
	select_variable(mut list, 'beta')
	host.fail_poll = true
	list.copy_variable_value(mut host, mut cx) or { panic(err) }
	poll_detached(mut host, mut cx) or { panic(err) }
	assert host.requests.last().text == '2'
	list.copy_variable_value(mut host, mut cx) or { panic(err) }
	cx.detached = []
	assert variable_native_fixture.future_releases[1003] == 1
	assert variable_native_fixture.cancellations[1003] == 1
}

fn test_context_menu_capabilities_access_types_and_native_release() {
	reset_native_fixture()
	mut host := fixture_host()
	host.information = [DataInfo{
		has_data_id:      true
		data_id:          'data'
		has_access_types: true
		access_types:     [
			.read,
			.write,
		]
	}]
	mut list := fixture_list(mut host)
	mut cx := UiContext{}
	list.selected_stack_frame_id = 7
	list.build_entries(mut host, mut cx)
	select_variable(mut list, 'alpha')
	list.deploy_list_entry_context_menu(list.entries[1].clone(), Point{ x: 3, y: 5 }, mut host, mut cx) or { panic(err) }
	assert cx.detached[0].focus.len == 1
	poll_detached(mut host, mut cx) or { panic(err) }
	list.apply_updates(mut host, mut cx) or { panic(err) }
	assert list.has_open_context_menu()
	assert list.open_context_menu[0].items.len == 8
	assert list.open_context_menu[0].items[6].label == 'Toggle Read Data Breakpoint'
	menu_id := list.open_context_menu[0].menu.get().id
	menu_weak := list.open_context_menu[0].menu.downgrade()
	cx.menu_contains_focus = true
	list.dismiss_context_menu(mut host, mut cx) or { panic(err) }
	assert cx.focused == list.focus.get().id
	assert expired(&menu_weak)
	assert variable_native_fixture.releases[menu_id] == 1
	list.toggle_data_breakpoint([Access.read_write], mut host, mut cx) or { panic(err) }
	context_weak := host.requests.last().context[0].clone()
	mut context_owner := context_weak.upgrade() or { panic('context must live while the native future is pending') }
	context_owner.drop()
	poll_detached(mut host, mut cx) or { panic(err) }
	assert host.requests.last().call == .create_data_breakpoint
	assert host.requests.last().access.len == 0
	assert context_weak.upgrade() == none
	list.toggle_data_breakpoint([Access.read], mut host, mut cx) or { panic(err) }
	poll_detached(mut host, mut cx) or { panic(err) }
	assert host.requests.last().access == [Access.read]
}

fn enqueue_menu_then_release_view(mut host TestHost, mut cx UiContext) arc.Weak[Native] {
	mut list := fixture_list(mut host)
	list.selected_stack_frame_id = 1
	list.build_entries(mut host, mut cx)
	list.deploy_list_entry_context_menu(list.entries[1].clone(), Point{}, mut host, mut cx) or { panic(err) }
	return list.focus.downgrade()
}

fn test_pending_menu_retains_focus_and_expired_targets_release_updates() {
	reset_native_fixture()
	mut host := fixture_host()
	host.pending = 1
	mut cx := UiContext{}
	focus := enqueue_menu_then_release_view(mut host, mut cx)
	assert !expired(&focus)
	assert variable_native_fixture.releases[1] == 1
	poll_detached(mut host, mut cx) or { panic(err) }
	assert !expired(&focus)
	cx.detached = []
	assert expired(&focus)
	assert variable_native_fixture.releases[101] == 1
	assert variable_native_fixture.cancellations[1001] == 1
	mut other := fixture_list(mut host)
	other.apply_updates(mut host, mut cx) or { panic(err) }
	assert cx.updates.len == 0
}

fn test_memory_expression_rules_deferred_weak_running_and_watchers() {
	reset_native_fixture()
	mut host := TestHost{
		scope_values: [Scope{ name: 'Locals', variables_reference: 10 }]
		children:     {
			i64(10): [Variable{ name: 'ptr', value: '0x1', has_type_hint: true, type_hint: 'étoile *', memory_reference: 'mem', has_memory_reference: true, has_evaluate_name: true, evaluate_name: '/nat ptr' }]
		}
	}
	mut running := native(6, .running)
	mut list := new_variable_list(native(1, .view), native(2, .session), native(3, .stack_frames), native(4, .memory), running.downgrade(), mut host) or { panic(err) }
	mut cx := UiContext{}
	list.selected_stack_frame_id = 9
	list.build_entries(mut host, mut cx)
	select_variable(mut list, 'ptr')
	list.jump_to_variable_memory(mut host, mut cx) or { panic(err) }
	assert host.requests.last().other == 'étoile *'
	poll_detached(mut host, mut cx) or { panic(err) }
	assert host.requests.last().call == .activate_memory
	weak_running := running.downgrade()
	running.drop()
	assert expired(&weak_running)
	assert variable_native_fixture.releases[6] == 1
	host.children[10] = [Variable{ name: 'ptr', has_type_hint: true, type_hint: 'int[4]', has_evaluate_name: true, evaluate_name: '/nat ptr', memory_reference: 'mem', has_memory_reference: true }]
	list.build_entries(mut host, mut cx)
	list.jump_to_variable_memory(mut host, mut cx) or { panic(err) }
	assert host.requests.last().other == 'ptr'
	count := host.requests.len
	poll_detached(mut host, mut cx) or { panic(err) }
	assert host.requests.len == count
	list.add_watcher(mut host, mut cx) or { panic(err) }
	assert host.requests.last().text == '/nat ptr'
	poll_detached(mut host, mut cx) or { panic(err) }
	assert cx.updates.len == 1
	list.apply_updates(mut host, mut cx) or { panic(err) }
	assert cx.updates.len == 0
}

fn test_syntax_truncation_render_and_weak_callback_release() {
	assert syntax_result(' TRUE ', '', false) == 'boolean'
	assert syntax_result('anything', '  int64 ', true) == 'number'
	assert syntax_result('\u2003None\u2003', '', false) == 'comment'
	assert syntax_result("'hello'", '', false) == 'string'
	assert syntax_result('1.3e-9', '', false) == 'number'
	assert syntax_result('-Infinity', '', false) == 'number'
	assert syntax_result('1_000', '', false) == 'variable.special'
	assert syntax_result('object', 'İnt', true) == 'variable.special'
	assert syntax_result('İnf', '', false) == 'variable.special'
	assert truncate_result('abcdefghij', 8) == 'abc...hij'
	assert truncate_result('abcdefghij', 2) == 'abc'
	assert truncate_result('a🙂bc🙂d🙂ef', 8) == 'a🙂...🙂ef'
	mut host := fixture_host()
	mut list := fixture_list(mut host)
	mut cx := UiContext{ list_contains_focus: true }
	list.selected_stack_frame_id = 1
	list.build_entries(mut host, mut cx)
	select_variable(mut list, 'alpha')
	theme := Theme{
		panel:         Color{ h: 0.1 }
		marked_active: Color{ h: 0.9 }
		disabled:      Color{ h: 0.5 }
		syntax:        {
			'number':   Color{ h: 0.8 }
			'variable': Color{ h: 0.6 }
		}
	}
	view := list.render(mut host, &theme, &cx)
	assert view.actions.len == 15
	assert view.children[0].children[1].border == ?Color(theme.marked_active)
	value := &view.children[0].children[1].children[0].children[0].children[1]
	assert value.tooltip == '1'
	value.clicks[0].apply(mut list, 2, Point{}, mut host, mut cx) or { panic(err) }
	assert list.edited_path.len == 1
	list.focus_out(mut cx)
	assert list.edited_path.len == 0
	list.disabled(true, mut cx)
	value_text := '1'
	type_text := 'int'
	colors := list.variable_color(.class, &value_text, &type_text, true, &theme)
	assert colors.name == ?Color(theme.disabled)
	assert colors.value == ?Color(theme.disabled)
	weak := list.identity.downgrade()
	list.identity.drop()
	assert expired(&weak)
	value.clicks[0].apply(mut list, 2, Point{}, mut host, mut cx) or { panic(err) }
	assert list.edited_path.len == 0
}

fn syntax_result(value string, hint string, has_hint bool) string {
	return syntax_token_for_value(&value, &hint, has_hint)
}

fn truncate_result(value string, limit int) string { return center_truncate_string(&value, limit) }
