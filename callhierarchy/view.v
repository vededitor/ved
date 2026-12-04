module callhierarchy

import sync.arc

pub fn init(mut runtime Runtime) { runtime.observing_editors = true }

pub fn register(mut runtime Runtime) {
	if !runtime.editor_full { return }
	runtime.registrations << 'ShowIncomingCalls'
	runtime.registrations << 'ShowOutgoingCalls'
}

pub fn new_delegate(owner arc.Arc[Backend], mode CallHierarchyMode, previous ?ScrollPosition, focus string) CallHierarchyDelegate {
	return CallHierarchyDelegate{ owner: owner, mode: mode, prev_scroll_position: previous, focus: focus, candidates: arc.new([]StringMatchCandidate{}) }
}

pub fn new_view(owner arc.Arc[Backend], mode CallHierarchyMode, mut runtime Runtime) !CallHierarchyView {
	width := owner.get().modal_width
	modal_width := width(WidthRequest{ base_pixels: 42 * runtime.rem_size, viewport_pixels: runtime.viewport_width, configured_value: runtime.settings.modal_max_width, configured_kind: runtime.settings.modal_width_kind.clone() })!
	mut delegate := new_delegate(owner, mode, runtime.scroll, 'call-hierarchy-picker'.to_owned())
	delegate.modal_width = modal_width
	delegate.fetch_root(mut runtime)
	return CallHierarchyView{ delegate: delegate, mode: mode, width_rems: modal_width / runtime.rem_size, max_height_rems: runtime.viewport_height * 0.75 / runtime.rem_size }
}

pub fn (mut view CallHierarchyView) retry_empty_hierarchy(should_retry bool, mut runtime Runtime) {
	if view.delegate.root_items.len == 0 && should_retry { view.delegate.fetch_root(mut runtime) }
}

pub fn (mut view CallHierarchyView) language_server_buffer_registered(buffer_id u64, mut runtime Runtime) {
	should_retry := view.delegate.queried_buffers.len > 0 && view.delegate.queried_buffers[0].get().remote_id == buffer_id
	view.retry_empty_hierarchy(should_retry, mut runtime)
}

pub fn (mut view CallHierarchyView) language_server_work_end(mut runtime Runtime) {
	should_retry := view.delegate.queried_buffers.len > 0
	view.retry_empty_hierarchy(should_retry, mut runtime)
}

pub fn (mut view CallHierarchyView) set_mode(mode CallHierarchyMode, mut runtime Runtime) {
	if view.mode == mode {
		runtime.dismiss_events++
		return
	}
	view.mode = mode
	view.delegate.mode = mode
	if view.delegate.root_items.len > 0 {
		root := view.delegate.root_items[0].clone()
		view.delegate.load_calls(root, []CallHierarchyItem{}, mut runtime)
	}
	view.delegate.update_matches(''.to_owned(), mut runtime) or { runtime.errors << err.msg() }
	runtime.placeholder_refreshes++
	runtime.notifications++
}

pub fn (view &CallHierarchyView) focus_handle() string { return view.delegate.focus.clone() }

pub fn (mut view CallHierarchyView) on_before_dismiss(mut runtime Runtime) bool {
	view.delegate.restore_editor(mut runtime)
	return true
}

pub fn (view &CallHierarchyView) render_view() UiNode {
	return UiNode{ kind: 'v_flex', properties: {
		'key_context': 'CallHierarchyPicker'
		'actions':     'ShowIncomingCalls,ShowOutgoingCalls,ToggleDirection'
	}, children: [UiNode{ kind: 'uniform_list_picker', properties: {
		'width_rems':      view.width_rems.str()
		'max_height_rems': view.max_height_rems.str()
		'show_scrollbar':  'true'
	} }] }
}

pub fn (mut view CallHierarchyView) dispatch(action &string, mut runtime Runtime) {
	match *action {
		'ShowIncomingCalls' { view.set_mode(.incoming, mut runtime) }
		'ShowOutgoingCalls' { view.set_mode(.outgoing, mut runtime) }
		'ToggleDirection' { view.set_mode(view.mode.opposite(), mut runtime) }
		'SelectChild' { view.delegate.select_child(mut runtime) }
		'SelectParent' { view.delegate.select_parent(mut runtime) }
		else { runtime.errors << 'Unknown call hierarchy action: ${*action}' }
	}
}

pub fn toggle_call_hierarchy(owner arc.Arc[Backend], mode CallHierarchyMode, mut runtime Runtime) ![]CallHierarchyView {
	if !runtime.editor_alive { return []CallHierarchyView{} }
	if !runtime.workspace_alive {
		runtime.errors << 'call hierarchy: editor has no workspace'
		return []CallHierarchyView{}
	}
	runtime.modal_toggles++
	return [new_view(owner, mode, mut runtime)!]
}

pub fn (mut delegate CallHierarchyDelegate) fetch_root(mut runtime Runtime) {
	if runtime.anchors.len == 0 {
		delegate.state = .no_symbol
		runtime.notifications++
		return
	}
	anchor := runtime.anchors[0].clone()
	delegate.queried_buffers = [anchor.buffer.clone()]
	delegate.state = .loading
	runtime.notifications++
	prepare := delegate.owner.get().prepare
	roots := prepare(PrepareRequest{ buffer: anchor.buffer.clone(), position: anchor.offset }) or {
		runtime.errors << 'failed to prepare call hierarchy: ${err}'
		if runtime.picker_alive {
			if runtime.workspace_alive { runtime.workspace_errors << err.msg() }
			delegate.dismissed(mut runtime)
		}
		return
	}
	if !runtime.picker_alive { return }
	if roots.len == 0 {
		delegate.state = .no_symbol
		runtime.notifications++
		return
	}
	root := roots[0].clone()
	delegate.root_items = [root.clone()]
	runtime.placeholder_refreshes++
	delegate.load_and_apply_calls(root, []CallHierarchyItem{}, mut runtime) or { runtime.errors << err.msg() }
}

pub fn (mut delegate CallHierarchyDelegate) load_calls(root_item CallHierarchyItem, select_items []CallHierarchyItem, mut runtime Runtime) {
	delegate.state = .loading
	delegate.calls.clear()
	delegate.matches.clear()
	delegate.selection = 0
	runtime.notifications++
	delegate.load_and_apply_calls(root_item, select_items, mut runtime) or { runtime.errors << err.msg() }
}

pub fn (delegate &CallHierarchyDelegate) selected_call() ?Call {
	if delegate.selection < 0 || delegate.selection >= delegate.matches.len { return none }
	index := delegate.matches[delegate.selection].candidate_id
	if index < 0 || index >= delegate.calls.len { return none }
	return delegate.calls[index].clone()
}

pub fn (mut delegate CallHierarchyDelegate) expand_selected(mut runtime Runtime) bool {
	call := delegate.selected_call() or { return false }
	new_root := call.item.clone()
	if delegate.root_items.len > 0 { delegate.root_stack << delegate.root_items[0].clone() }
	delegate.root_items = [new_root.clone()]
	delegate.load_calls(new_root, []CallHierarchyItem{}, mut runtime)
	return true
}

pub fn (mut delegate CallHierarchyDelegate) collapse_to_parent(mut runtime Runtime) bool {
	if delegate.root_stack.len == 0 { return false }
	parent := delegate.root_stack.pop()
	child := delegate.root_items.clone()
	delegate.root_items = [parent.clone()]
	delegate.load_calls(parent, child, mut runtime)
	return true
}

pub fn (delegate &CallHierarchyDelegate) preview_selected(mut runtime Runtime) {
	runtime.row_highlights.clear()
	call := delegate.selected_call() or { return }
	if !runtime.editor_singleton || runtime.editor_buffer_id != call.target.buffer.get().remote_id {
		return
	}
	if !utf8_boundary(&call.target.buffer.get().text, call.target.range.start) || !utf8_boundary(&call.target.buffer.get().text, call.target.range.end) {
		return
	}
	runtime.row_highlights << call.target.range
	runtime.preview_color = 'editor_highlighted_line_background'
	runtime.preview_autoscroll = true
	runtime.autoscroll_center = true
}

pub fn (delegate &CallHierarchyDelegate) restore_editor(mut runtime Runtime) {
	runtime.row_highlights.clear()
	if position := delegate.prev_scroll_position { runtime.scroll = position }
}

pub fn delegate_name() string { return 'call hierarchy' }

pub fn (delegate &CallHierarchyDelegate) placeholder_text() string {
	if delegate.root_items.len > 0 {
		name := &delegate.root_items[0].name
		return if delegate.mode == .incoming {
			'Search calls to `${*name}`...'
		} else {
			'Search calls from `${*name}`...'
		}
	}
	return if delegate.mode == .incoming {
		'Search incoming calls...'
	} else {
		'Search outgoing calls...'
	}
}

pub fn (delegate &CallHierarchyDelegate) match_count() int { return delegate.matches.len }

pub fn (delegate &CallHierarchyDelegate) selected_index() int { return delegate.selection }

pub fn (delegate &CallHierarchyDelegate) no_matches_text() string {
	return match delegate.state {
		.loading { 'Fetching call hierarchy…' }
		.no_symbol { 'No callable symbol under the cursor' }
		.loaded {
			if delegate.calls.len == 0 {
				if delegate.mode == .incoming {
					'No incoming calls found'
				} else {
					'No outgoing calls found'
				}
			} else {
				'No matches'
			}
		}
	}
}

pub fn (mut delegate CallHierarchyDelegate) set_selected_index(index int, mut runtime Runtime) {
	delegate.selection = index
	delegate.preview_selected(mut runtime)
}

pub fn (mut delegate CallHierarchyDelegate) update_matches(query string, mut runtime Runtime) ! {
	delegate.query = query.clone()
	if query.len == 0 {
		delegate.matches = identity_matches(delegate.calls.len)
		delegate.selection = 0
		return
	}
	search := delegate.owner.get().search
	matches := search(SearchRequest{ candidates: delegate.candidates.get().clone(), query: query, smart_case: true, use_positions: true, limit: 100 })!
	if !runtime.picker_alive { return }
	delegate.matches = matches
	delegate.selection = 0
	runtime.notifications++
}

pub fn (mut delegate CallHierarchyDelegate) confirm(secondary bool, mut runtime Runtime) {
	call := delegate.selected_call() or { return }
	delegate.prev_scroll_position = none
	if runtime.workspace_alive {
		request := OpenRequest{ buffer: call.target.buffer.clone(), position: position_at(call.target.buffer.get(), call.target.range.start), secondary: secondary, focus: true, activate: true, allow_preview: true, navigation: true, center_autoscroll: true }
		open_target := delegate.owner.get().open_target
		open_target(request.clone()) or {
			runtime.errors << err.msg()
			delegate.dismissed(mut runtime)
			return
		}
		runtime.open_requests << request
	}
	delegate.dismissed(mut runtime)
}

pub fn (mut delegate CallHierarchyDelegate) dismissed(mut runtime Runtime) {
	delegate.restore_editor(mut runtime)
	if runtime.view_alive { runtime.dismiss_events++ }
}

pub fn (mut delegate CallHierarchyDelegate) select_child(mut runtime Runtime) ?string {
	if delegate.expand_selected(mut runtime) { return ''.to_owned() }
	return none
}

pub fn (mut delegate CallHierarchyDelegate) select_parent(mut runtime Runtime) ?string {
	if delegate.collapse_to_parent(mut runtime) { return ''.to_owned() }
	return none
}
