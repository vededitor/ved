module debuggerbreakpointlist

struct TestHost {
mut:
	next_id  u64 = 100
	requests []Request
	stored   string
}

fn (mut host TestHost) invoke(request Request) !Reply {
	op := request.operation
	text := request.text.clone()
	other := request.other.clone()
	host.requests << request
	if op == .new_list || op == .new_editor {
		host.next_id++
		return Reply{ handles: [resource(host.next_id)] }
	}
	if op == .find_worktree { return Reply{ id: 9, text: 'a.v' } }
	if op == .open_path { return Reply{ id: 42, found: true } }
	if op == .adapter_options { return Reply{ text: '{"exceptions":["all"]}' } }
	if op == .serialize_options { return Reply{ text: text } }
	if op == .write_kvp {
		host.stored = other
		return Reply{}
	}
	if op == .read_kvp { return Reply{ found: host.stored.len > 0, text: host.stored.clone() } }
	return Reply{ found: true }
}

fn list_fixture(mut host TestHost) BreakpointList {
	project := Project{ breakpoint_store: resource(2), dap_store: resource(3), worktree_store: resource(4) }
	workspace := resource(1)
	return new_breakpoint_list([resource(5)], workspace.downgrade(), &project, 'adapter', mut host) or { panic(err) }
}

fn source_snapshot() Snapshot {
	return Snapshot{ groups: [SourceGroup{ path: '/work/a.v', worktree_visible: true, worktree_root: 'work', relative_path: 'a.v', breakpoints: [
		SourceBreakpoint{ path: path('/work/a.v'), row: 8, state: .enabled, message: 'log' },
		SourceBreakpoint{ path: path('/work/a.v'), row: 2, state: .disabled },
	] }], visible_worktrees: 1, data: [DataBreakpoint{ id: 'data', label: 'counter', enabled: true }], exceptions: [ExceptionBreakpoint{ id: 'all', label: 'All Exceptions', enabled: false }] }
}

fn test_render_order_width_and_capability_restrictions() {
	mut host := TestHost{}
	mut list := list_fixture(mut host)
	cx := UiContext{}
	snapshot := source_snapshot()
	view := list.render(&snapshot, &cx)
	assert list.breakpoints.len == 4
	first := &list.breakpoints[0]
	assert first.kind is LineBreakpoint
	if first.kind is LineBreakpoint {
		assert first.kind.line == 3
	}
	assert view.children[0].children.len == 4
	assert list.max_width_index == ?int(3)
	list.selected_ix = 3
	props := SupportedBreakpointProperties.log | .condition | .hit_condition
	strip := list.breakpoints[3].render(none, props, 3, true, true)
	assert strip.children[1].children[1].children.len == 3
	assert strip.children[1].children[1].children[0].children[0].disabled
}

fn test_navigation_wrap_input_focus_and_cancel() {
	mut host := TestHost{}
	mut list := list_fixture(mut host)
	mut cx := UiContext{}
	snapshot := source_snapshot()
	list.render(&snapshot, &cx)
	list.select_previous(mut cx)
	assert list.selected_ix == ?int(3)
	list.select_next(mut cx)
	assert list.selected_ix == ?int(0)
	list.select_last(mut cx)
	assert list.selected_ix == ?int(3)
	list.select_first(mut cx)
	assert list.selected_ix == ?int(0)
	list.next_breakpoint_property(mut cx)
	assert list.strip_mode == ?ActiveBreakpointStripMode(.log)
	cx.input_focused = true
	list.select_next(mut cx)
	assert list.selected_ix == ?int(0)
	assert cx.propagations == 1
	list.dismiss(mut cx)
	assert !cx.input_focused
	list.dismiss(mut cx)
	assert list.strip_mode == none
}

fn test_property_editor_and_confirm_edit() {
	mut host := TestHost{}
	mut list := list_fixture(mut host)
	mut cx := UiContext{}
	snapshot := source_snapshot()
	list.render(&snapshot, &cx)
	list.select_ix(1, mut cx)
	list.set_active_breakpoint_property(.log)
	assert list.input_text == 'log'
	assert !list.input_read_only
	list.confirm(mut cx, mut host) or { panic(err) }
	assert cx.input_focused
	list.input_text = 'new log'
	list.confirm(mut cx, mut host) or { panic(err) }
	assert host.requests.last().action == .edit_log_message
	assert host.requests.last().other == 'new log'
	assert !cx.input_focused
	list.select_ix(3, mut cx)
	assert list.input_read_only
	assert list.input_text == ''
}

fn test_toggle_serialization_debounce_and_persistence() {
	mut host := TestHost{}
	mut list := list_fixture(mut host)
	mut cx := UiContext{}
	id := 'all'
	list.toggle_exception_breakpoint(&id, mut cx, mut host) or { panic(err) }
	list.toggle_exception_breakpoint(&id, mut cx, mut host) or { panic(err) }
	assert list.serialization.len == 1
	list.poll_serialization(999, mut host) or { panic(err) }
	assert host.stored == ''
	list.poll_serialization(1000, mut host) or { panic(err) }
	assert host.stored.contains('exceptions')
	assert list.serialization.len == 0
	list.deserialize_exception_breakpoints(&list.adapter_name, mut host) or { panic(err) }
	assert host.requests.last().operation == .set_options
	assert kvp_key(&list.adapter_name) == 'debug_adapter_`adapter`_persistence'
}

fn test_navigation_retains_path_and_weak_workspace() {
	mut host := TestHost{}
	workspace := resource(1)
	task := NavigationTask{ workspace: workspace.downgrade(), worktree_store: resource(2), path: path('/work/a.v'), row: 7 }
	task.run(mut host) or { panic(err) }
	assert host.requests[0].operation == .find_worktree
	assert host.requests[1].operation == .open_path
	assert host.requests[2].operation == .go_to_point
	assert host.requests[2].row == 7
}

fn test_property_click_and_control_strip_disable_rules() {
	mut host := TestHost{}
	mut list := list_fixture(mut host)
	mut cx := UiContext{}
	snapshot := source_snapshot()
	list.render(&snapshot, &cx)
	list.select_ix(0, mut cx)
	strip := BreakpointOptionsStrip{ props: SupportedBreakpointProperties.log, breakpoint: list.breakpoints[0].clone(), index: 0, selected: true }
	click := strip.on_click_callback(.log)
	click.invoke(mut list, mut cx, mut host) or { panic(err) }
	assert list.strip_mode == ?ActiveBreakpointStripMode(.log)
	click.invoke(mut list, mut cx, mut host) or { panic(err) }
	assert list.strip_mode == none
	assert !list.render_control_strip().children[1].disabled
	list.select_ix(2, mut cx)
	assert list.render_control_strip().children[1].disabled
}
