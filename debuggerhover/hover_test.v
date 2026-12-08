module debuggerhover

import sync.arc

struct TestHost {
mut:
	notifications     int
	loads             []LoadRequest
	task_tokens       []arc.Weak[TaskToken]
	children          []Variable
	load_error        string
	active            ?SessionFrame
	clipboard         []string
	watches           []WatchRequest
	watch_expressions []string
	dismissals        []MenuDismiss
	deferred_focus    []arc.Arc[MenuIdentity]
	focused_handle    u64  = 7
	menu_has_focus    bool = true
	prevented         int
	stopped           int
	logged            []string
}

fn (h &TestHost) active_debug_session(_ u64) ?SessionFrame { return h.active }

fn (h &TestHost) focused() ?u64 { return h.focused_handle }

fn (h &TestHost) mouse_position() Point { return Point{ x: 13, y: 19 } }

fn (h &TestHost) menu_contains_focused(_ u64) bool { return h.menu_has_focus }

fn (h &TestHost) shape_text_width(text &string, size f32, _ &string) f32 {
	return f32(text.len) * size
}

fn (h &TestHost) replace_control_characters(text &string) string {
	return text.replace('\n', '␊')
}

fn (h &TestHost) project_unavailable_error() string { return 'entity has been dropped' }

fn (mut h TestHost) notify() { h.notifications++ }

fn (mut h TestHost) schedule_load(request LoadRequest) Lease {
	h.loads << request
	token := arc.new(TaskToken{ id: u64(h.loads.len) })
	h.task_tokens << token.downgrade()
	return Lease{ id: u64(h.loads.len), token: token }
}

fn (mut h TestHost) load_debugger_hover_children(_ u64, session u64, reference u64) ![]Variable {
	assert session == 44 && reference > 0
	if h.load_error.len > 0 { return error(h.load_error) }
	return h.children.clone()
}

fn (mut h TestHost) schedule_watch(_ u64, session u64, frame i64, expression string, request WatchRequest) {
	assert session == 44 && frame == 9
	h.watch_expressions << expression
	h.watches << request
}

fn (mut h TestHost) create_menu(entries &[]MenuEntry, context &string) arc.Arc[MenuIdentity] {
	assert entries.len > 0 && *context == 'menu DebuggerHoverMenu'
	return arc.new(MenuIdentity{ id: 81, focus: 82 })
}

fn (mut h TestHost) select_toggled_or_first(menu u64) {
	assert menu == 81
}

fn (mut h TestHost) subscribe_menu_dismiss(callback MenuDismiss) Lease {
	h.dismissals << callback
	return lease(9)
}

fn (mut h TestHost) focus_after_two_frames(menu arc.Arc[MenuIdentity]) { h.deferred_focus << menu }

fn (mut h TestHost) focus(handle u64) { h.focused_handle = handle }

fn (mut h TestHost) write_clipboard(text string) { h.clipboard << text }

fn (mut h TestHost) prevent_default() { h.prevented++ }

fn (mut h TestHost) stop_propagation() { h.stopped++ }

fn (mut h TestHost) log_error(message string) { h.logged << message }

fn root_variable(expandable bool) Variable {
	return Variable{ name: 'obj', value: '{…}', type_name: 'Object', evaluate_name: 'self.obj', variables_reference: 1, expandable: expandable }
}

fn root_view(project &arc.Arc[Identity], expandable bool) HoverView {
	return new_view(HoverData{ session_id: 44, session_name: 'Debugger'.clone(), root: root_variable(expandable) }, [project.downgrade()], arc.new(Identity{ id: 1 }))
}

fn test_build_expands_and_starts_load_only_for_children() {
	mut host := TestHost{}
	project := arc.new(Identity{ id: 8 })
	mut view := build_debugger_hover_view(HoverData{ session_id: 44, root: root_variable(true) }, [project.downgrade()], arc.new(Identity{ id: 1 }), mut host) or { panic('missing view') }
	assert view.nodes[0].is_expanded && view.nodes[0].children_state == .loading
	assert host.loads.len == 1 && host.notifications == 1
	callback_1 := host.loads[0].clone()
	result := run_load(&callback_1, mut host)
	callback_2 := host.loads[0].clone()
	complete_load(mut view, &callback_2, result, mut host)
	assert view.nodes[0].children_state == .loaded && view.nodes[0].children.len == 0
	assert host.task_tokens[0].upgrade() == none
	assert build_debugger_hover_view(none, []arc.Weak[Identity]{}, arc.new(Identity{ id: 2 }), mut host) == none
}

fn test_child_failure_retries_and_collapsed_completion_preserves_state() {
	mut host := TestHost{ load_error: 'adapter failure' }
	project := arc.new(Identity{ id: 8 })
	mut view := root_view(&project, true)
	toggle_node(mut view, []int{}, mut host)
	request := host.loads[0].clone()
	result := run_load(&request, mut host)
	complete_load(mut view, &request, result, mut host)
	assert view.nodes[0].failure == 'adapter failure' && view.nodes[0].children_state == .failed
	toggle_node(mut view, []int{}, mut host)
	assert !view.nodes[0].is_expanded && host.loads.len == 1
	toggle_node(mut view, []int{}, mut host)
	assert host.loads.len == 2 && view.nodes[0].children_state == .loading
	toggle_node(mut view, []int{}, mut host)
	callback_3 := host.loads[1].clone()
	complete_load(mut view, &callback_3, LoadResult{ children: [Variable{ name: 'child', value: '3' }] }, mut host)
	assert !view.nodes[0].is_expanded && view.nodes[0].children_state == .loaded
	assert visible_paths(&view) == [[]int{}]
	complete_load(mut view, &request, LoadResult{ failure: 'stale' }, mut host)
	assert view.nodes[0].children_state == .loaded
}

fn test_keyboard_navigation_invalid_selection_and_leaf_boundaries() {
	mut host := TestHost{}
	project := arc.new(Identity{ id: 8 })
	mut view := root_view(&project, true)
	toggle_node(mut view, []int{}, mut host)
	callback_4 := host.loads[0].clone()
	complete_load(mut view, &callback_4, LoadResult{ children: [Variable{ name: 'a' },
		Variable{ name: 'b', expandable: true, variables_reference: 2 }] }, mut host)
	assert visible_paths(&view) == [[]int{}, [0], [1]]
	expand_selected(mut view, mut host)
	assert view.selected_path == [0]
	select_next(mut view, mut host)
	assert view.selected_path == [1]
	expand_selected(mut view, mut host)
	assert host.loads.len == 2
	callback_5 := host.loads[1].clone()
	complete_load(mut view, &callback_5, LoadResult{ children: [Variable{ name: 'nested' }] }, mut host)
	expand_selected(mut view, mut host)
	assert view.selected_path == [1, 0]
	collapse_selected(mut view, mut host)
	assert view.selected_path == [1]
	collapse_selected(mut view, mut host)
	assert !view.nodes[2].is_expanded
	select_previous(mut view, mut host)
	assert view.selected_path == [0]
	select_path(mut view, [99], mut host)
	select_next(mut view, mut host)
	assert view.selected_path.len == 0
	before := host.notifications
	select_previous(mut view, mut host)
	toggle_node(mut view, [0], mut host)
	toggle_node(mut view, [99], mut host)
	assert host.notifications == before
}

fn test_missing_project_and_watch_session_guards_and_errors() {
	mut host := TestHost{}
	mut view := new_view(HoverData{ session_id: 44, root: root_variable(true) }, []arc.Weak[Identity]{}, arc.new(Identity{ id: 1 }))
	toggle_node(mut view, []int{}, mut host)
	request := host.loads[0].clone()
	result := run_load(&request, mut host)
	assert (result.failure or { '' }) == 'project is no longer available'
	complete_load(mut view, &request, result, mut host)
	add_watch(mut view, 'obj', mut host)
	assert (view.operation_error or { '' }) == 'The debug session is no longer paused here'
	project := arc.new(Identity{ id: 8 })
	view.project = [project.downgrade()]
	host.active = SessionFrame{ session_id: 45, frame_id: 9 }
	add_watch(mut view, 'obj', mut host)
	assert host.watches.len == 0
	host.active = SessionFrame{ session_id: 44, frame_id: 9 }
	add_watch(mut view, 'obj', mut host)
	assert host.watch_expressions == ['obj'] && view.operation_error == none
	callback_6 := host.watches[0].clone()
	complete_watch(mut view, &callback_6, 'network', mut host)
	assert (view.operation_error or { '' }) == 'Could not add watch: network'
	callback_7 := host.watches[0].clone()
	complete_watch(mut view, &callback_7, none, mut host)
	assert view.operation_error == none
}

fn test_menu_snapshot_copy_watch_and_focus_restoration() {
	mut host := TestHost{ active: SessionFrame{ session_id: 44, frame_id: 9 } }
	project := arc.new(Identity{ id: 8 })
	mut view := root_view(&project, false)
	menu := variable_menu(mut view, root_variable(false), mut host)
	assert has_menu(&view) && view.menus[0].entries.len == 3
	assert view.menu_position.x == 13 && host.deferred_focus.len == 1
	copy_action := Action{ kind: .copy_value, text: '{…}'.clone() }
	activate(&copy_action, mut view, mut host)
	watch := Action{ kind: .add_watch, view: [view.identity.downgrade()], text: 'self.obj' }
	activate(&watch, mut view, mut host)
	assert host.clipboard == ['{…}'] && host.watch_expressions == ['self.obj']
	host.focused_handle = menu.get().focus
	callback_8 := host.dismissals[0].clone()
	dismiss_menu(mut view, &callback_8, mut host)
	assert !has_menu(&view) && host.focused_handle == 7
	assert context_menu(&view) == none
}

fn test_render_scalar_colors_and_header_mouse_semantics() {
	mut host := TestHost{}
	project := arc.new(Identity{ id: 8 })
	mut view := root_view(&project, false)
	theme := Theme{ text: 1, text_accent: 2, text_muted: 3, syntax: {
		'variable': u32(7)
	} }
	tree := render(&view, &theme)
	scalar := &tree.children[0]
	assert scalar.kind == 'Scalar' && scalar.children[0].text == 'obj = {…}'
	assert scalar.children[0].highlights[0].end == 3
	assert (scalar.children[0].highlights[0].color or { 0 }) == 7
	assert (scalar.children[0].highlights[2].color or { 0 }) == 2
	assert content_width(&view, &theme, &host) == none
	header := render_header(&view)
	activate(&header.children[2].children[2].action[0], mut view, mut host)
	assert host.prevented == 0 && host.stopped == 0
	activate(&scalar.right_action[0], mut view, mut host)
	assert host.prevented == 1 && host.stopped == 1
}

fn test_expandable_render_bounds_status_width_and_deferred_menu_priority() {
	mut host := TestHost{}
	project := arc.new(Identity{ id: 8 })
	mut view := root_view(&project, true)
	theme := Theme{ default_font_size: 1, rem_size: 10, buffer_font: 'Mono' }
	toggle_node(mut view, []int{}, mut host)
	loading := render(&view, &theme)
	assert loading.children[1].children[0].text == 'Loading…'
	assert loading.children[1].padding_left == 32
	callback_9 := host.loads[0].clone()
	complete_load(mut view, &callback_9, LoadResult{ children: [Variable{ name: 'long-child', value: '123', type_name: 'Hidden' }] }, mut host)
	tree := render(&view, &theme)
	assert tree.children.len == 2
	assert tree.children[0].children[0].children[1].children.len == 3
	assert tree.children[1].children[0].children[1].children.len == 2
	record_row_bounds(&tree.children[1].bounds_cache[0], &tree.children[1].bounds_path, Bounds{ width: 40, height: 20 })
	select_path(mut view, [0], mut host)
	assert (selected_row_bounds(&view) or { panic('no bounds') }).height == 20
	assert (content_width(&view, &theme, &host) or { 0 }) == 60
	variable_menu(mut view, root_variable(true), mut host)
	view.operation_error = 'watch failed'
	rerender := render(&view, &theme)
	assert selected_row_bounds(&view) == none
	assert rerender.children[2].kind == 'DeferredMenu' && rerender.children[2].priority == 3 && rerender.children[2].margin == 8
	assert rerender.children[3].children[0].text == 'watch failed'
	assert debugger_hover_row_selector(&[1, 2]) == 'debugger-hover-node-1-2'
	assert debugger_hover_toggle_selector(&[]int{}) == 'debugger-hover-toggle-root'
	assert debugger_hover_type_suffix(1, 'Ignored') == none
}

fn expired_task_owner(mut host TestHost) arc.Weak[Identity] {
	project := arc.new(Identity{ id: 8 })
	mut view := root_view(&project, true)
	weak := view.identity.downgrade()
	toggle_node(mut view, []int{}, mut host)
	return weak
}

fn test_task_and_bounds_ownership_are_retained_then_released() {
	mut host := TestHost{}
	weak := expired_task_owner(mut host)
	assert weak.upgrade() == none
	assert host.task_tokens[0].upgrade() == none
	project := arc.new(Identity{ id: 8 })
	bounds := retained_bounds(&project)
	record_row_bounds(&bounds, &[]int{}, Bounds{ width: 99 })
	assert (read_bounds(&bounds, &[]int{}) or { panic('bounds') }).width == 99
	assert bounds.strong_count() == 1
}

fn retained_bounds(project &arc.Arc[Identity]) arc.Arc[BoundsStore] {
	view := root_view(project, true)
	tree := render(&view, &Theme{})
	return tree.children[0].bounds_cache[0].clone()
}
