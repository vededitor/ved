// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

// The queue is an external sibling module. Its small host-side state machine
// preserves FIFO identity and consumes the cancellation event from Send Now.
pub enum QueueProcessingState {
	auto_process
	paused
	absorbing_cancel
}

pub fn (mut queue MessageQueue) pause() {
	queue.paused = true
	queue.processing_state = .paused
}

pub fn (mut queue MessageQueue) resume() {
	queue.paused = false
	queue.processing_state = .auto_process
}

pub fn (queue &MessageQueue) can_fast_track() bool {
	return queue.fast_track && queue.entries.len > 0
}

pub fn (queue &MessageQueue) first_id() ?u64 {
	if queue.entries.len == 0 { return none }
	return queue.entries[0].id
}

pub fn (queue &MessageQueue) last_id() ?u64 {
	if queue.entries.len == 0 { return none }
	return queue.entries.last().id
}

pub fn (queue &MessageQueue) first() ?QueuedMessageEntry {
	if queue.entries.len == 0 { return none }
	return queue.entries[0].clone()
}

pub fn (queue &MessageQueue) entry_by_id(id u64) ?QueuedMessageEntry {
	for entry in queue.entries { if entry.id == id { return entry.clone() } }
	return none
}

pub fn (queue &MessageQueue) front_wants_steer() bool {
	return queue.entries.len > 0 && queue.entries[0].steer
}

pub fn (mut queue MessageQueue) enqueue(entry QueuedMessageEntry) {
	queue.entries << entry
	queue.resume()
	queue.fast_track = true
	queue.first_editor_focus_handle = queue.entries[0].editor.focus_handle.clone()
}

pub fn (mut queue MessageQueue) remove(id u64) ?QueuedMessageEntry {
	for index, entry in queue.entries {
		if entry.id != id { continue }
		removed := entry.clone()
		queue.entries.delete(index)
		queue.first_editor_focus_handle = if queue.entries.len > 0 {
			queue.entries[0].editor.focus_handle.clone()
		} else {
			''
		}
		return removed
	}
	return none
}

pub fn (mut queue MessageQueue) restore_after_failed_send(entry QueuedMessageEntry) {
	mut index := queue.entries.len
	for offset, queued in queue.entries {
		if queued.id > entry.id {
			index = offset
			break
		}
	}
	queue.entries.insert(index, entry)
	queue.pause()
	queue.first_editor_focus_handle = queue.entries[0].editor.focus_handle.clone()
}

pub fn (mut queue MessageQueue) clear() {
	queue.entries.clear()
	queue.fast_track = false
	queue.first_editor_focus_handle = ''
}

pub fn (mut queue MessageQueue) toggle_steer(id u64) {
	for mut entry in queue.entries {
		if entry.id == id {
			entry.steer = !entry.steer
			break
		}
	}
}

pub fn (mut queue MessageQueue) try_fast_track(is_generating bool) ?QueuedMessageEntry {
	if !queue.fast_track { return none }
	queue.fast_track = false
	id := queue.first_id() or { return none }
	entry := queue.remove(id) or { return none }
	queue.paused = false
	queue.processing_state = if is_generating {
		QueueProcessingState.absorbing_cancel
	} else {
		QueueProcessingState.auto_process
	}
	return entry
}

pub fn (queue &MessageQueue) auto_send_candidate(first_editor_focused bool) ?QueuedMessageEntry {
	if queue.paused || queue.processing_state != .auto_process || first_editor_focused {
		return none
	}
	return queue.first()
}

pub fn (mut queue MessageQueue) on_generation_stopped(first_editor_focused bool) ?QueuedMessageEntry {
	match queue.processing_state {
		.absorbing_cancel {
			queue.resume()
			return none
		}
		.paused { return none }
		.auto_process {
			entry := queue.auto_send_candidate(first_editor_focused) or { return none }
			return queue.remove(entry.id)
		}
	}
}

pub fn (mut queue MessageQueue) send_now(id u64, is_generating bool) ?QueuedMessageEntry {
	entry := queue.remove(id) or { return none }
	if is_generating {
		queue.processing_state = .absorbing_cancel
		queue.paused = false
	}
	return entry
}

pub fn (mut view ThreadView) queue_message(editor &MessageEditor, mut window Window, mut cx ViewContext) {
	if view.thread.status() == .idle {
		view.send_impl(editor, mut window, mut cx)
		return
	}
	task := view.resolve_message_contents(editor, mut cx)
	id := cx.allocate_task_id()
	view.core.flows[id] = ThreadCoreFlow{ id: id, kind: .queue, stage: .contents, contents: task, editor: editor }
	view.poll_thread_core(mut window, mut cx)
}

pub fn (mut view ThreadView) add_to_queue(content []acpthread.AcpContentBlock, tracked_buffers []string, mut window Window, mut cx ViewContext) {
	id := view.message_queue.next_id
	view.message_queue.next_id++
	mut editor := &MessageEditor{ focus_handle: 'queue:${view.session_id}:${id}', read_only: true }
	editor.set_thread_message(content.clone())
	editor.tracked_buffers = tracked_buffers.clone()
	subscription := 'queue_editor:${view.session_id}:${id}'
	cx.effect(HostEffect{
		kind:       'message_queue.new_editor'
		session_id: view.session_id.clone()
		payload:    {
			'id':           id.str()
			'focus_handle': editor.focus_handle.clone()
			'read_only':    'true'
			'min_lines':    '1'
			'max_lines':    '10'
			'subscription': subscription.clone()
			'window':       window.id.clone()
		}
		content:    content.clone()
		paths:      tracked_buffers.clone()
	})
	view.message_queue.enqueue(QueuedMessageEntry{ id: id, content: content, tracked_buffers: tracked_buffers, editor: editor, subscription: subscription })
	view.sync_queue_flag_to_native_thread(mut cx)
	cx.notify()
}

pub fn (mut view ThreadView) handle_queue_editor_event(id u64, event ThreadMessageEditorEvent, mut window Window, mut cx ViewContext) {
	match event.kind {
		.input_attempted {
			view.move_queued_message_to_main_editor(id, event.attempt, event.cursor_offset, mut window, mut cx)
		}
		.lost_focus { view.save_queued_message(id, mut cx) }
		.cancel, .send { window.focus(view.message_editor.focus_handle.clone(), mut cx) }
		.send_immediately { view.send_queued_message_now(id, mut window, mut cx) }
		else {}
	}
}

pub fn (mut view ThreadView) save_queued_message(id u64, mut cx ViewContext) {
	entry := view.message_queue.entry_by_id(id) or { return }
	if !thread_content_editable(&entry.content) { return }
	// Saving a queue editor calls its contents(false) directly, even though
	// the displayed editor is read-only until editing is materialized by the host.
	request_id := cx.allocate_task_id()
	task := ThreadContentTask{ id: request_id }
	cx.thread_core.contents[request_id] = ThreadContentRequest{ task: task.clone(), session_id: view.session_id.clone(), editor: entry.editor }
	cx.effect(HostEffect{
		kind:       'message_editor.contents'
		session_id: view.session_id.clone()
		task_id:    request_id
		payload:    {
			'editor':             entry.editor.focus_handle.clone()
			'expand_directories': 'false'
		}
		content:    entry.editor.draft.clone()
	})
	flow_id := cx.allocate_task_id()
	view.core.flows[flow_id] = ThreadCoreFlow{ id: flow_id, kind: .save_queue, stage: .contents, contents: task, queue_id: id, editor: entry.editor }
}

pub fn (mut view ThreadView) remove_from_queue(id u64, mut cx ViewContext) ?QueuedMessageEntry {
	removed := view.message_queue.remove(id) or { return none }
	view.sync_queue_flag_to_native_thread(mut cx)
	return removed
}

pub fn (mut view ThreadView) toggle_queue_entry_steer(id u64, mut cx ViewContext) {
	view.message_queue.toggle_steer(id)
	view.sync_queue_flag_to_native_thread(mut cx)
	cx.notify()
}

pub fn (view &ThreadView) sync_queue_flag_to_native_thread(mut cx ViewContext) {
	if view.as_native_thread(&cx) == none { return }
	mut end_at_boundary := false
	if view.message_queue.front_wants_steer() {
		if entry := view.message_queue.first() {
			view.thread.validate_prompt_content(&entry.content) or {
				view.operation('native.set_end_turn_at_next_boundary', {
					'enabled': 'false'
				}, mut cx)
				return
			}
			end_at_boundary = true
		}
	}
	view.operation('native.set_end_turn_at_next_boundary', {
		'enabled': end_at_boundary.str()
	}, mut cx)
}

pub fn (mut view ThreadView) validate_queued_entry(id u64, mut cx ViewContext) bool {
	entry := view.message_queue.entry_by_id(id) or { return false }
	view.thread.validate_prompt_content(&entry.content) or {
		view.handle_thread_error(ExternalError{ message: err.msg() }, mut cx)
		return false
	}
	return true
}

pub fn (mut view ThreadView) send_queued_message_after_generation_stopped(first_editor_focused bool, mut window Window, mut cx ViewContext) bool {
	if view.thread.foreground_activity() != .idle || view.is_loading_contents { return false }
	if candidate := view.message_queue.auto_send_candidate(first_editor_focused) {
		if !view.validate_queued_entry(candidate.id, mut cx) { view.message_queue.pause() }
	}
	if entry := view.message_queue.on_generation_stopped(first_editor_focused) {
		view.dispatch_queued_entry(entry, .automatic, mut window, mut cx)
		return true
	}
	return false
}

pub fn (mut view ThreadView) send_queued_message_now(id u64, mut window Window, mut cx ViewContext) {
	if !view.validate_queued_entry(id, mut cx) { return }
	if entry := view.message_queue.send_now(id, view.thread.status() == .generating) {
		view.dispatch_queued_entry(entry, .manual, mut window, mut cx)
	}
}

pub fn (mut view ThreadView) dispatch_queued_entry(entry QueuedMessageEntry, source QueuedMessageDispatchSource, mut window Window, mut cx ViewContext) {
	view.sync_queue_flag_to_native_thread(mut cx)
	cx.emit(ViewEvent{ kind: 'interacted', session_id: view.session_id.clone() })
	if source == .manual { window.focus(view.message_editor.focus_handle.clone(), mut cx) }
	mut native_command := false
	if entry.content.len > 0 && entry.content[0].kind == .text {
		native_command = leading_native_command(entry.content[0].text.text.clone(), view.session_capabilities.available_commands.clone()) != none
	}
	mut session := view.thread
	cancelled := session.cancel(mut cx.acp)
	id := cx.allocate_task_id()
	mut flow := view.new_send_flow(id, ThreadContentTask{}, native_command, &cx)
	flow.kind = .dispatch_queue
	flow.stage = .cancellation
	flow.acp_task = cancelled
	flow.queued_entry = entry
	flow.should_be_following = view.should_be_following
	view.core.flows[id] = flow
	view.is_loading_contents = true
	view.poll_thread_core(mut window, mut cx)
}

pub fn (mut view ThreadView) move_queued_message_to_main_editor(id u64, attempt ?ThreadInputAttempt, cursor_offset ?int, mut window Window, mut cx ViewContext) bool {
	if view.message_editor.read_only {
		view.handle_thread_error(ExternalError{ message: 'Discard the unsupported draft before moving a queued message into the composer.' }, mut cx)
		return false
	}
	if entry := view.message_queue.entry_by_id(id) {
		if !thread_content_editable(&entry.content) {
			view.handle_thread_error(ExternalError{ message: 'This queued message contains unsupported content and cannot be edited.' }, mut cx)
			return false
		}
	}
	queued := view.remove_from_queue(id, mut cx) or { return false }
	window.focus(view.message_editor.focus_handle.clone(), mut cx)
	mut offset := cursor_offset
	if view.message_editor.is_empty() {
		view.message_editor.set_thread_message(queued.content.clone())
	} else {
		existing := view.message_editor.contents_text()
		mut combined := view.message_editor.draft.clone()
		combined << acpthread.acp_text('\n\n')
		combined << queued.content.clone()
		view.message_editor.set_thread_message(combined)
		if position := cursor_offset { offset = existing.len + 2 + position }
	}
	view.message_editor.tracked_buffers << queued.tracked_buffers.clone()
	if position := offset { view.message_editor.cursor_offset = position }
	cx.effect(HostEffect{
		kind:       'message_editor.set_message'
		session_id: view.session_id.clone()
		content:    view.message_editor.draft.clone()
		payload:    {
			'editor':        view.message_editor.focus_handle.clone()
			'cursor_offset': view.message_editor.cursor_offset.str()
		}
	})
	if input := attempt {
		cx.effect(HostEffect{
			kind:       'message_editor.input_attempt'
			session_id: view.session_id.clone()
			payload:    {
				'editor':        view.message_editor.focus_handle.clone()
				'kind':          input.kind.str()
				'text':          input.text.clone()
				'clipboard_id':  input.clipboard_id.clone()
				'cursor_offset': view.message_editor.cursor_offset.str()
			}
		})
	}
	cx.notify()
	return true
}

pub fn (mut view ThreadView) handle_message_editor_move_up(mut window Window, mut cx ViewContext) {
	if !view.message_editor.is_empty() {
		view.operation('propagate', {}, mut cx)
		return
	}
	id := view.message_queue.last_id() or {
		view.operation('propagate', {}, mut cx)
		return
	}
	view.move_queued_message_to_main_editor(id, none, none, mut window, mut cx)
}

pub fn (mut view ThreadView) expand_message_editor(mut cx ViewContext) {
	if !view.has_visible_conversation(&cx) { return }
	view.set_editor_is_expanded(!view.editor_expanded, mut cx)
	view.operation('stop_propagation', {}, mut cx)
}

pub fn (mut view ThreadView) set_editor_is_expanded(expanded bool, mut cx ViewContext) {
	view.editor_expanded = expanded
	view.sync_editor_mode(mut cx)
	cx.notify()
}

pub fn ThreadView.title_editor_version(editor &MessageEditor) ?TitleEditorVersion {
	if !editor.singleton_buffer { return none }
	buffer_id := if editor.buffer_id != '' {
		editor.buffer_id.clone()
	} else {
		editor.focus_handle.clone()
	}
	if buffer_id == '' { return none }
	return TitleEditorVersion{ buffer_id: buffer_id, version: editor.version }
}

pub fn (mut view ThreadView) sync_title_editor(title string, mut window Window, mut cx ViewContext) {
	if view.core.title_editor.contents_text() == title { return }
	view.core.title_editor.set_thread_message([acpthread.acp_text(title.clone())])
	view.core.title_editor_sync_version = ThreadView.title_editor_version(view.core.title_editor)
	view.operation('title_editor.set_text', {
		'title':  title
		'window': window.id.clone()
	}, mut cx)
}

pub fn (mut view ThreadView) handle_title_editor_event(editor &MessageEditor, event ThreadTitleEditorEvent, mut window Window, mut cx ViewContext) {
	match event {
		.buffer_edited {
			if !window.is_focused(editor.focus_handle.clone()) { return }
			version := ThreadView.title_editor_version(editor)
			if version != none && version == view.core.title_editor_sync_version { return }
			title := editor.contents_text()
			if title == '' { return }
			view.apply_renamed_title(title, mut cx)
		}
		.blurred {
			if editor.contents_text() == '' {
				view.sync_title_editor(default_thread_title, mut window, mut cx)
			}
		}
		.other {}
	}
}

pub fn (mut view ThreadView) rename(title string, mut window Window, mut cx ViewContext) {
	view.sync_title_editor(title.clone(), mut window, mut cx)
	view.apply_renamed_title(title, mut cx)
}

pub fn (mut view ThreadView) apply_renamed_title(title string, mut cx ViewContext) {
	if cx.thread_core.metadata_store_available && !view.is_subagent() {
		cx.title_overrides[view.thread_id.clone()] = title.clone()
		view.operation('thread_metadata_store.set_title_override', {
			'thread_id': view.thread_id.clone()
			'title':     title.clone()
		}, mut cx)
	}
	mut session := view.thread
	if session.can_set_title(&cx.acp) {
		task := session.set_title(title, mut cx.acp)
		view.observe_thread_task(task, mut cx)
	}
}

pub fn (mut view ThreadView) cancel_editing(mut window Window, mut cx ViewContext) {
	if index := view.editing_message {
		view.editing_message = none
		if mut editor := view.core.entry_editors[index] {
			if index >= 0 && index < view.thread.entries.len && view.thread.entries[index].kind == .user_message {
				editor.set_thread_message(view.thread.entries[index].user.content.source_items.clone())
				cx.effect(HostEffect{
					kind:       'message_editor.set_source_message'
					session_id: view.session_id.clone()
					content:    editor.draft.clone()
					payload:    {
						'editor': editor.focus_handle.clone()
					}
				})
			}
		}
	}
	window.focus(view.message_editor.focus_handle.clone(), mut cx)
	cx.notify()
}
