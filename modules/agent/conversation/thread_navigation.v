// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

pub fn (mut view ThreadView) scroll_to_user_message_index(user_message_index ?int, mut cx ViewContext) {
	if view.thread.entries.len == 0 { return }
	mut target := user_message_index
	if target == none {
		for ix := view.thread.entries.len - 1; ix >= 0; ix-- {
			if view.thread.is_user_authored_scroll_target(&view.thread.entries[ix]) {
				target = ix
				break
			}
		}
	}
	if ix := target { view.scroll_to_entry(ix, mut cx) } else { view.scroll_to_end(mut cx) }
}

pub fn (mut view ThreadView) scroll_to_end(mut cx ViewContext) {
	view.list_state.follow_tail = true
	view.list_state.scroll_position = acpthread.ListOffset{ item_ix: view.list_state.count }
	view.operation('list.scroll_to_end', {}, mut cx)
	cx.notify()
}

pub fn (mut view ThreadView) scroll_to_entry(entry_ix int, mut cx ViewContext) {
	view.list_state.follow_tail = false
	view.list_state.scroll_position = acpthread.ListOffset{ item_ix: entry_ix, offset_in_item: 0 }
	view.operation('list.scroll_to', {
		'item_ix':        entry_ix.str()
		'offset_in_item': '0'
	}, mut cx)
	cx.notify()
}

pub fn (mut view ThreadView) handle_feedback_click(feedback ThreadFeedback, mut window Window, mut cx ViewContext) {
	view.thread_feedback.submit(view.thread, feedback, mut window, mut cx)
	cx.notify()
}

pub fn (mut view ThreadView) submit_feedback_message(mut cx ViewContext) {
	view.thread_feedback.submit_comments(view.thread, mut cx)
	cx.notify()
}

pub fn (mut view ThreadView) scroll_to_top(mut cx ViewContext) { view.scroll_to_entry(0, mut cx) }

fn (mut view ThreadView) te_scroll_by(delta f64, mut cx ViewContext) {
	view.entry_state.scroll_delta += delta
	view.list_state.follow_tail = false
	view.operation('list.scroll_by', {
		'pixels': delta.str()
	}, mut cx)
	cx.notify()
}

pub fn (mut view ThreadView) scroll_output_page_up(mut cx ViewContext) {
	view.te_scroll_by(-view.entry_state.viewport_height * 0.9, mut cx)
}

pub fn (mut view ThreadView) scroll_output_page_down(mut cx ViewContext) {
	view.te_scroll_by(view.entry_state.viewport_height * 0.9, mut cx)
}

pub fn (mut view ThreadView) scroll_output_line_up(mut cx ViewContext) {
	view.te_scroll_by(-cx.thread_entries.line_height * 3, mut cx)
}

pub fn (mut view ThreadView) scroll_output_line_down(mut cx ViewContext) {
	view.te_scroll_by(cx.thread_entries.line_height * 3, mut cx)
}

pub fn (mut view ThreadView) scroll_output_to_top(mut cx ViewContext) { view.scroll_to_top(mut cx) }

pub fn (mut view ThreadView) scroll_output_to_bottom(mut cx ViewContext) {
	view.scroll_to_end(mut cx)
}

pub fn (mut view ThreadView) scroll_output_to_previous_message(mut cx ViewContext) {
	current := view.list_state.scroll_position or { acpthread.ListOffset{} }
	for ix := current.item_ix - 1; ix >= 0; ix-- {
		if ix < view.thread.entries.len && view.thread.is_user_authored_scroll_target(&view.thread.entries[ix]) {
			view.scroll_to_entry(ix, mut cx)
			return
		}
	}
}

pub fn (mut view ThreadView) scroll_output_to_next_message(mut cx ViewContext) {
	current := view.list_state.scroll_position or { acpthread.ListOffset{} }
	for ix := current.item_ix + 1; ix < view.thread.entries.len; ix++ {
		if view.thread.is_user_authored_scroll_target(&view.thread.entries[ix]) {
			view.scroll_to_entry(ix, mut cx)
			return
		}
	}
}

pub fn (mut view ThreadView) refresh_thread_search(mut window Window, mut cx ViewContext) {
	if !view.thread_search_visible { return }
	if mut bar := view.thread_search_bar {
		bar.pending_refresh = true
		view.operation('thread_search.update_matches', {
			'id':     bar.id.clone()
			'window': window.id.clone()
		}, mut cx)
		view.thread_search_bar = bar
	}
}

pub fn (mut view ThreadView) close_thread_search(mut window Window, mut cx ViewContext) bool {
	if !view.thread_search_visible { return false }
	if mut bar := view.thread_search_bar {
		bar.highlights.clear()
		view.operation('thread_search.clear_highlights', {
			'id': bar.id.clone()
		}, mut cx)
		view.thread_search_bar = bar
	}
	view.thread_search_visible = false
	window.focus(view.message_editor.focus_handle, mut cx)
	cx.notify()
	return true
}

pub fn (mut view ThreadView) toggle_search(mut window Window, mut cx ViewContext) {
	if view.thread_search_bar == none {
		bar := ThreadSearchBar{ id: 'thread-search-${view.session_id}', focus_handle: 'thread-search-focus-${view.session_id}' }
		view.operation('thread_search.new', {
			'id':               bar.id.clone()
			'focus_handle':     bar.focus_handle.clone()
			'entry_view_state': view.entry_view_state_id.clone()
			'on_activate':      'thread_entry.search_activate_deferred'
			'on_dismiss':       'thread_entry.search_dismiss'
		}, mut cx)
		view.thread_search_bar = bar
	}
	bar := view.thread_search_bar or { return }
	if view.thread_search_visible && window.contains_focused(bar.focus_handle) {
		view.close_thread_search(mut window, mut cx)
	} else {
		view.thread_search_visible = true
		window.focus(bar.focus_handle, mut cx)
		view.refresh_thread_search(mut window, mut cx)
		cx.notify()
	}
}

// The search entity callback defers navigation so it cannot re-enter a borrowed view.
pub fn (mut view ThreadView) activate_search_match(entry_ix int, mut cx ViewContext) {
	view.entry_state.deferred_search_entries << entry_ix
	view.operation('thread_search.defer_activate', {
		'entry_ix': entry_ix.str()
		'callback': 'thread_entry.flush_search_activation'
	}, mut cx)
}

pub fn (mut view ThreadView) flush_search_activation(mut cx ViewContext) {
	entries := view.entry_state.deferred_search_entries.clone()
	view.entry_state.deferred_search_entries.clear()
	for entry_ix in entries { view.scroll_to_entry(entry_ix, mut cx) }
}

pub fn (view &ThreadView) open_thread_as_markdown(workspace string, mut window Window, mut cx ViewContext) u64 {
	title := view.thread.title() or { default_thread_title }
	markdown := view.thread.to_markdown(&cx.acp)
	return open_markdown_in_workspace(title, markdown, workspace, mut window, mut cx)
}

pub fn (mut view ThreadView) sync_editor_mode(mut cx ViewContext) {
	has_messages := view.has_visible_conversation(cx)
	if !has_messages { view.editor_expanded = false }
	mut payload := {
		'editor':                                  view.message_editor.focus_handle.clone()
		'scale_ui_elements_with_buffer_font_size': 'false'
		'show_active_line_background':             'false'
	}
	if view.editor_expanded {
		payload['mode'] = 'full'
		payload['sizing_behavior'] = 'exclude_overscroll_margin'
	} else if !has_messages {
		payload['mode'] = 'full'
		payload['sizing_behavior'] = 'default'
	} else {
		payload['mode'] = 'auto_height'
		payload['min_lines'] = cx.thread_entries.message_editor_min_lines.str()
		payload['max_lines'] = cx.thread_entries.message_editor_max_lines.str()
	}
	view.operation('message_editor.set_mode', payload, mut cx)
}

pub fn (mut view ThreadView) sync_generating_indicator(cx &ViewContext) {
	generating := view.thread.status() == .generating && !view.thread.is_compacting()
	if generating && !view.generating_indicator_in_list {
		view.list_state.count++
		view.generating_indicator_in_list = true
	} else if !generating && view.generating_indicator_in_list {
		if view.list_state.count > 0 { view.list_state.count-- }
		view.generating_indicator_in_list = false
	}
}

pub fn (mut view ThreadView) auto_expand_streaming_thought(mut cx ViewContext) {
	if view.thread.status() != .generating { return }
	if view.entry_view_state.auto_expand_streaming_thought(view.thread, cx.thread_entries.thinking_display) {
		cx.notify()
	}
}

pub fn (mut view ThreadView) clear_auto_expand_tracking(mut cx ViewContext) {
	view.entry_view_state.auto_expanded_thought = none
}

pub fn (mut view ThreadView) toggle_thinking_block_expansion(entry_ix int, chunk_ix int, mut window Window, mut cx ViewContext) {
	view.entry_view_state.toggle_thinking_block_expansion(te_key(entry_ix, chunk_ix), cx.thread_entries.thinking_display)
	view.refresh_thread_search(mut window, mut cx)
	cx.notify()
}
