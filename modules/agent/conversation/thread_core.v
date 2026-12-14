// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import encoding.utf8

pub fn (view &ThreadView) snapshot_recovery() ?ThreadRecovery {
	if !view.thread.uses_reported_activity() || !view.thread.is_observation_closed() { return none }
	mut draft := view.message_editor.draft.clone()
	if view.message_editor.read_only {
		if saved := view.thread.draft_prompt() { draft = saved.clone() }
	}
	mut submissions := []SavedSubmission{}
	for record in view.thread.recoverable_submissions() {
		submissions << SavedSubmission{
			content: record.content.clone()
			state:   record.state
			receipt: record.receipt
			echoed:  record.echoed
			error:   if record.state == .failed {
				?string(record.error_message.clone())
			} else {
				?string(none)
			}
		}
	}
	mut queued := [][]acpthread.AcpContentBlock{}
	mut tracked := [][]string{}
	for entry in view.message_queue.entries {
		queued << if entry.editor.read_only {
			entry.content.clone()
		} else {
			entry.editor.draft.clone()
		}
		tracked << entry.tracked_buffers.clone()
	}
	return ThreadRecovery{ session_id: view.session_id.clone(), work_dirs: view.thread.work_dirs(), title: view.thread.title(), submissions: submissions, draft: draft, queued: queued, queued_tracked_buffers: tracked }
}

pub fn (mut view ThreadView) restore_recovery(recovery &ThreadRecovery, mut window Window, mut cx ViewContext) {
	for index, content in recovery.queued {
		tracked := if index < recovery.queued_tracked_buffers.len {
			recovery.queued_tracked_buffers[index].clone()
		} else {
			[]string{}
		}
		view.add_to_queue(content.clone(), tracked, mut window, mut cx)
	}
	view.message_queue.pause()
}

pub fn (mut view ThreadView) schedule_save(mut cx ViewContext) {
	view.core.save_deadline = cx.now_ms + cx.thread_core.serialization_throttle_ms
	view.operation('timer.thread_save', {
		'deadline_ms': (cx.now_ms + cx.thread_core.serialization_throttle_ms).str()
	}, mut cx)
}

pub fn (mut view ThreadView) handle_message_editor_event(event ThreadMessageEditorEvent, mut window Window, mut cx ViewContext) {
	if event.kind in [.focus, .slash_autocomplete_opened, .send] {
		if connection := view.as_native_connection(&cx) {
			connection_effect(connection, 'native.ensure_skills_scan_started', view.session_id.clone(), {}, mut cx)
			if view.core.project_available {
				connection_effect(connection, 'native.refresh_skills_for_project', view.session_id.clone(), {}, mut cx)
			}
		}
	}
	match event.kind {
		.send { view.send(mut window, mut cx) }
		.send_immediately { view.interrupt_and_send(mut window, mut cx) }
		.cancel {
			if !view.close_thread_search(mut window, mut cx) { view.cancel_generation(mut cx) }
		}
		.focus { view.cancel_editing(mut window, mut cx) }
		.local_command_invoked { view.run_local_command(event.command, mut window, mut cx) }
		.lost_focus, .slash_autocomplete_opened, .input_attempted, .edited {}
	}
}

pub fn (mut view ThreadView) run_local_command(command PromptLocalCommand, mut window Window, mut cx ViewContext) {
	match command {
		.thumbs_up {
			view.handle_feedback_click(.positive, mut window, mut cx)
			view.show_local_command_toast('Thanks for your feedback!', mut cx)
		}
		.thumbs_down { view.handle_feedback_click(.negative, mut window, mut cx) }
	}
}

pub fn (view &ThreadView) show_local_command_toast(message string, mut cx ViewContext) {
	if !view.core.workspace_available { return }
	view.operation('workspace.status_toast', {
		'message': message
		'icon':    'check'
		'size':    'small'
		'color':   'success'
	}, mut cx)
}

pub fn (view &ThreadView) as_native_connection(cx &ViewContext) ?&AgentConnection {
	if !view.core.connection.native { return none }
	return view.core.connection
}

pub fn (view &ThreadView) as_native_thread(cx &ViewContext) ?&NativeProfileThread {
	connection := view.as_native_connection(cx) or { return none }
	return connection.native_threads[view.session_id] or { return none }
}

pub fn (view &ThreadView) resolve_message_contents(editor &MessageEditor, mut cx ViewContext) ThreadContentTask {
	if editor.read_only {
		return ThreadContentTask{ ready: true, failure: 'This draft contains unsupported content and cannot be edited or sent. Discard the draft to write a new message.' }
	}
	mut expand := false
	if native := view.as_native_thread(&cx) {
		expand = view.core.profile_tools_empty[native.profile]
	}
	id := cx.allocate_task_id()
	task := ThreadContentTask{ id: id }
	cx.thread_core.contents[id] = ThreadContentRequest{ task: task.clone(), session_id: view.session_id.clone(), editor: editor, expand_directories: expand }
	cx.effect(HostEffect{
		kind:       'message_editor.contents'
		session_id: view.session_id.clone()
		task_id:    id
		payload:    {
			'editor':             editor.focus_handle.clone()
			'expand_directories': expand.str()
		}
		content:    editor.draft.clone()
		paths:      editor.tracked_buffers.clone()
	})
	return task
}

pub fn (view &ThreadView) current_model_id(cx &ViewContext) ?string {
	if !view.model_selector { return none }
	if view.as_native_thread(cx) != none {
		if native := cx.thread_controls.native_threads[view.session_id] {
			if model := native.model { return model.provider_id + '/' + model.id }
		}
	}
	if id := view.core.model_id { return id.clone() }
	return none
}

pub fn (view &ThreadView) current_mode_id(cx &ViewContext) ?string {
	if native := view.as_native_thread(cx) { return native.profile.clone() }
	if !view.mode_selector { return none }
	if id := view.core.mode_id { return id.clone() }
	return none
}

pub fn (view &ThreadView) is_subagent() bool { return view.parent_session_id != none }

pub fn (view &ThreadView) has_visible_conversation(cx &ViewContext) bool {
	if view.generating_indicator_in_list { return true }
	for entry in view.thread.entries {
		if entry.kind != .user_message || entry.user.content.source_items.len > 0 { return true }
	}
	return false
}

pub fn (view &ThreadView) can_edit_user_message(index int, cx &ViewContext) bool {
	if index < 0 || index >= view.thread.entries.len { return false }
	entry := &view.thread.entries[index]
	if entry.kind != .user_message { return false }
	return view.thread.can_rewind_to(entry.user.client_id, &cx.acp) && entry.user.content.source_items.len > 0 && thread_content_editable(&entry.user.content.source_items)
}

pub fn (view &ThreadView) active_editor() &MessageEditor {
	if index := view.editing_message {
		if editor := view.core.entry_editors[index] { return editor }
	}
	return view.message_editor
}

pub fn (view &ThreadView) has_queued_messages() bool { return view.message_queue.entries.len > 0 }

pub fn (mut view ThreadView) materialize_tool_call_views(entry_ix int, mut window Window, mut cx ViewContext) {
	view.operation('entry_view_state.materialize_entry', {
		'entry_index': entry_ix.str()
		'window':      window.id.clone()
	}, mut cx)
}

pub fn (mut view ThreadView) handle_entry_view_event(event ThreadEntryEvent, mut window Window, mut cx ViewContext) {
	match event.kind {
		.new_diff {
			if cx.thread_core.expand_edit_card {
				view.entry_view_state.expanded_tool_calls[event.tool_call_id.clone()] = true
			}
		}
		.new_terminal {
			if cx.thread_core.expand_terminal_card {
				view.entry_view_state.expanded_tool_calls[event.tool_call_id.clone()] = true
			}
		}
		.terminal_moved_to_background {
			view.entry_view_state.collapse_tool_call(event.tool_call_id.clone())
		}
		.open_diff_location {
			view.open_diff_location(event.path.clone(), event.position, event.split, mut window, mut cx)
		}
		.message_editor {
			match event.editor_event.kind {
				.focus {
					if view.can_edit_user_message(event.entry_index, &cx) {
						view.editing_message = event.entry_index
						view.core.entry_editors[event.entry_index] = event.editor
						cx.notify()
					}
				}
				.lost_focus {
					if view.can_edit_user_message(event.entry_index, &cx) {
						entry := &view.thread.entries[event.entry_index]
						if event.editor.contents_text() == entry.user.content.to_markdown(&cx.acp) {
							view.editing_message = none
							cx.notify()
						}
					}
				}
				.send {
					if view.can_edit_user_message(event.entry_index, &cx) {
						view.regenerate(event.entry_index, event.editor, mut window, mut cx)
					}
				}
				.cancel { view.cancel_editing(mut window, mut cx) }
				else {}
			}
		}
	}
}

pub fn (mut view ThreadView) open_diff_location(path string, position acpthread.Point, split bool, mut window Window, mut cx ViewContext) {
	if !view.core.project_available || !view.core.workspace_available { return }
	project_path := view.core.project_paths[path] or { return }
	request := cx.begin_thread_host_request(view.session_id.clone(), if split {
		'workspace.split_path'
	} else {
		'workspace.open_path'
	}, {
		'path':   project_path.clone()
		'focus':  'true'
		'window': window.id.clone()
	})
	id := cx.allocate_task_id()
	view.core.flows[id] = ThreadCoreFlow{ id: id, kind: .open_diff, stage: .host, host_request_id: request, position: position }
}

pub fn (mut view ThreadView) start_turn(mut cx ViewContext) u64 {
	view.thread_error = none
	return view.initialize_turn(mut cx)
}

pub fn (mut view ThreadView) initialize_turn(mut cx ViewContext) u64 {
	view.turn_fields.turn_generation++
	view.turn_fields.turn_started_at = cx.now_ms
	view.turn_fields.last_turn_duration = none
	view.turn_fields.last_turn_tokens = none
	view.turn_fields.turn_tokens = u64(0)
	view.turn_fields.timer_active = true
	view.turn_fields.next_tick_ms = cx.now_ms + 1000
	view.operation('timer.thread_turn', {
		'generation':  view.turn_fields.turn_generation.str()
		'interval_ms': '1000'
	}, mut cx)
	return view.turn_fields.turn_generation
}

pub fn (mut view ThreadView) stop_turn(generation u64, mut cx ViewContext) {
	if view.turn_fields.turn_generation != generation { return }
	if started := view.turn_fields.turn_started_at {
		view.turn_fields.last_turn_duration = if cx.now_ms >= started {
			cx.now_ms - started
		} else {
			i64(0)
		}
	} else {
		view.turn_fields.last_turn_duration = none
	}
	view.turn_fields.turn_started_at = none
	view.turn_fields.last_turn_tokens = view.turn_fields.turn_tokens
	view.turn_fields.turn_tokens = none
	view.turn_fields.timer_active = false
}

pub fn (mut view ThreadView) sync_reported_activity(mut cx ViewContext) {
	if !view.thread.uses_reported_activity() { return }
	activity := view.thread.foreground_activity()
	generation := view.thread.activity_generation()
	started := view.thread.activity_started_at()
	duration := view.thread.activity_duration()
	tokens := view.thread.reported_activity_output_tokens()
	match activity {
		.unconfirmed { view.turn_fields.reported_activity_generation = none }
		.unknown {}
		.running, .requires_action {
			if view.turn_fields.reported_activity_generation != ?u64(generation) {
				view.initialize_turn(mut cx)
				view.turn_fields.turn_started_at = started
				view.turn_fields.reported_activity_generation = generation
			}
		}
		.idle {
			if view.turn_fields.turn_started_at != none {
				view.stop_turn(view.turn_fields.turn_generation, mut cx)
			}
			if view.turn_fields.reported_activity_generation != ?u64(generation) {
				view.turn_fields.last_turn_tokens = none
			}
			view.turn_fields.reported_activity_generation = generation
			view.turn_fields.last_turn_duration = duration
			if value := tokens { view.turn_fields.last_turn_tokens = value }
		}
	}
	cx.notify()
}

pub fn (mut view ThreadView) sync_follow_agent_state(mut cx ViewContext) {
	view.should_be_following = view.core.workspace_available && view.core.workspace_following
}

pub fn (view &ThreadView) report_activity_completion(reason ?acpthread.AcpStopReason, duration ?i64, mut cx ViewContext) {
	mut values := {
		'status':       ThreadView.activity_completion_status(reason)
		'turn_time_ms': (duration or { i64(0) }).str()
		'side':         cx.ui.settings.sidebar_side.clone()
	}
	if model := view.current_model_id(&cx) { values['model'] = model.clone() }
	if mode := view.current_mode_id(&cx) { values['mode'] = mode.clone() }
	view.emit_thread_telemetry('Agent Turn Completed', values, mut cx)
}

pub fn ThreadView.activity_completion_status(reason ?acpthread.AcpStopReason) string {
	stop := reason or { return 'unknown' }
	return match stop {
		.end_turn { 'success' }
		.cancelled { 'cancelled' }
		.max_tokens, .max_turn_requests, .refusal, .error { 'failure' }
		else { 'unknown' }
	}
}

pub fn (view &ThreadView) in_flight_prompt(cx &ViewContext) ?[]acpthread.AcpContentBlock {
	id := view.current_submission or { return none }
	record := view.thread.submission(id) or { return none }
	if record.state == .completed { return none }
	return record.content.clone()
}

pub fn ThreadView.submission_text_parts(content []acpthread.AcpContentBlock, separator string) []string {
	mut parts := []string{}
	mut previous := ?bool(none)
	for block in content {
		is_text := block.kind == .text
		if was_text := previous {
			if !(was_text && is_text) { parts << separator.clone() }
		}
		previous = is_text
		parts << match block.kind {
			.text { block.text.text.clone() }
			.resource_link { block.resource_link.name.clone() }
			.resource {
				match block.resource.kind {
					.text { block.resource.text.uri.clone() }
					.blob { block.resource.blob.uri.clone() }
					else { '[Resource attachment]' }
				}
			}
			.image { '[Image attachment]' }
			.audio { '[Audio attachment]' }
			.other { '[Unsupported attachment]' }
		}
	}
	return parts
}

pub fn (mut view ThreadView) restore_submission(submission_id u64, mut window Window, mut cx ViewContext) {
	if view.message_editor.contents_text() != '' { return }
	record := view.thread.submission(submission_id) or { return }
	if record.state !in [.failed, .cancelled] { return }
	if !thread_content_editable(&record.content) {
		view.handle_thread_error(ExternalError{ message: 'This saved submission contains unsupported content and cannot be restored. The original submission has been kept.' }, mut cx)
		return
	}
	view.message_editor.set_thread_message(record.content.clone())
	view.operation('message_editor.set_message', {
		'editor': view.message_editor.focus_handle.clone()
		'window': window.id.clone()
	}, mut cx)
	cx.notify()
}

pub fn (mut view ThreadView) sync_submission_reveal(id u64, mut cx ViewContext) {
	mut unsettled := false
	if record := view.thread.submission(id) { unsettled = record.is_unsettled() }
	if !unsettled {
		view.core.revealed_unsettled_submissions.delete(id)
		view.core.submission_reveal_deadlines.delete(id)
		return
	}
	if id in view.core.revealed_unsettled_submissions || id in view.core.submission_reveal_deadlines {
		return
	}
	view.core.submission_reveal_deadlines[id] = cx.now_ms + 1000
	view.operation('timer.submission_reveal', {
		'submission_id': id.str()
		'deadline_ms':   (cx.now_ms + 1000).str()
	}, mut cx)
}

pub fn (view &ThreadView) render_recoverable_submissions(cx &ViewContext) ?UiElement {
	if !view.thread.uses_reported_activity() { return none }
	mut rows := []UiElement{}
	for record in view.thread.recoverable_submissions() {
		if record.is_unsettled() && record.id !in view.core.revealed_unsettled_submissions {
			continue
		}
		mut status := 'Message'
		mut detail := ''
		mut settled := false
		restorable := record.state in [.failed, .cancelled]
		match record.state {
			.pending { status = 'Sending…' }
			.accepted {
				if !record.echoed {
					status = 'Waiting…'
					detail = "The agent accepted this message but hasn't shown it yet."
				}
			}
			.disconnected {
				status = 'Connection lost'
				settled = true
				detail = if record.receipt != none {
					'The agent accepted this message, then the connection was lost.'
				} else {
					'The agent may already have acted on this message. Sending it again could run the same work twice.'
				}
			}
			.failed {
				status = 'Failed'
				detail = thread_truncate(record.error_message.clone(), 500)
				settled = true
			}
			.cancelled {
				status = 'Cancelled'
				settled = true
			}
			else {}
		}
		mut preview_runes := []rune{}
		for character in ThreadView.submission_text_parts(record.content.clone(), ' ').join('').runes() {
			if preview_runes.len >= 201 { break }
			preview_runes << if utf8.is_space(character) { rune(32) } else { character }
		}
		color := if !settled {
			'muted'
		} else if restorable {
			'error'
		} else {
			'warning'
		}
		mut buttons := [UiElement{
			kind:     'div'
			style:    {
				'debug_selector': 'copy-submission-${record.id}'
			}
			children: [
				UiElement{
					kind:    'button'
					id:      'copy-submission:${record.id}'
					text:    'Copy'
					style:   {
						'label_size': 'small'
					}
					actions: [UiAction{ kind: 'thread.copy_submission', id: record.id.str() }]
				},
			]
		}]
		if restorable {
			buttons << UiElement{
				kind:     'div'
				style:    {
					'debug_selector': 'restore-submission-${record.id}'
				}
				children: [
					UiElement{
						kind:    'button'
						id:      'restore-submission:${record.id}'
						text:    'Restore'
						tooltip: 'Copy into an empty composer. The saved submission is kept until discarded.'
						style:   {
							'label_size': 'small'
						}
						actions: [UiAction{ kind: 'thread.restore_submission', id: record.id.str() }]
					},
				]
			}
		}
		if settled {
			buttons << UiElement{
				kind:    'button'
				id:      'discard-submission:${record.id}'
				text:    'Discard'
				style:   {
					'label_size': 'small'
				}
				actions: [UiAction{ kind: 'thread.discard_submission', id: record.id.str() }]
			}
		}
		rows << UiElement{
			kind:     'h_flex'
			id:       'recoverable-submission:${record.id}'
			style:    {
				'width': 'full'
				'px':    '3'
				'py':    '0.5'
				'gap':   '2'
			}
			children: [
				UiElement{
					kind:     'div'
					id:       'recoverable-submission-status:${record.id}'
					tooltip:  detail
					style:    {
						'flex': 'none'
					}
					children: [
						UiElement{
							kind:  'label'
							text:  status
							style: {
								'size':  'small'
								'color': color
							}
						},
					]
				},
				UiElement{
					kind:     'div'
					style:    {
						'flex':      '1'
						'min_width': '0'
					}
					children: [
						UiElement{
							kind:  'label'
							text:  thread_truncate(preview_runes.string(), 200)
							style: {
								'size':        'small'
								'color':       'muted'
								'single_line': 'true'
								'truncate':    'true'
							}
						},
					]
				},
				UiElement{
					kind:     'h_flex'
					style:    {
						'flex': 'none'
						'gap':  '1'
					}
					children: buttons
				},
			]
		}
	}
	if rows.len == 0 { return none }
	return UiElement{
		kind:     'v_flex'
		id:       'recoverable-submissions'
		style:    {
			'py':           '1'
			'border_top':   '1'
			'border_color': cx.ui.theme.border.clone()
			'max_height':   '120'
			'overflow_y':   'scroll'
		}
		children: rows
	}
}

pub fn (mut view ThreadView) update_turn_tokens(update acpthread.OutputTokensUpdate, mut cx ViewContext) {
	match update.kind {
		.unchanged {}
		.legacy_add {
			if view.thread.activity_generation() != update.activity_generation { return }
			if view.thread.foreground_activity() != .idle { view.sync_reported_activity(mut cx) }
			if tokens := view.turn_fields.turn_tokens {
				view.turn_fields.turn_tokens = tokens + update.output_tokens
			}
		}
		.snapshot {
			if view.thread.activity_generation() != update.activity_generation { return }
			view.sync_reported_activity(mut cx)
		}
	}
	view.emit_token_limit_telemetry_if_needed(mut cx)
}

pub fn (mut view ThreadView) emit_token_limit_telemetry_if_needed(mut cx ViewContext) {
	usage := view.thread.token_usage() or { return }
	ratio := usage.ratio()
	if ratio == .normal {
		view.last_token_limit_telemetry = none
		return
	}
	if prior := view.last_token_limit_telemetry {
		if int(prior) >= int(ratio) { return }
	}
	view.last_token_limit_telemetry = ratio
	view.emit_thread_telemetry('Agent Token Limit Warning', {
		'kind': if ratio == .warning { 'warning' } else { 'exceeded' }
	}, mut cx)
}

pub fn (mut view ThreadView) clear_external_source_prompt_warning(mut cx ViewContext) {
	if !view.show_external_source_prompt_warning { return }
	view.show_external_source_prompt_warning = false
	cx.notify()
}
