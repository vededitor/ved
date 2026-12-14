// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import time

pub fn (view &ThreadView) render_thread_retry_status_callout(cx &ViewContext) ?UiElement {
	state := view.thread_retry_status or { return none }
	if fallback := acpthread.refusal_fallback_model_from_meta(state.meta) {
		return ctrl_callout(state.last_error.clone(), 'Retrying with ${fallback}', 'warning', [ctrl_button('dismiss-refusal-fallback', 'Dismiss', 'dismiss_retry', {})])
	}
	elapsed := if cx.now_ms > state.started_at.unix_milli() {
		cx.now_ms - state.started_at.unix_milli()
	} else {
		i64(0)
	}
	remaining := i64(state.duration / time.millisecond) - elapsed
	if remaining <= 0 { return none }
	seconds := u64(remaining / 1000) + 1
	mut message := if seconds == 1 {
		'Retrying. Next attempt in 1 second'
	} else {
		'Retrying. Next attempt in ${seconds} seconds'
	}
	if state.max_attempts != 1 { message += ' (Attempt ${state.attempt} of ${state.max_attempts})' }
	message += '.'
	return ctrl_with_border(ctrl_callout(state.last_error.clone(), message, 'warning', []UiElement{}), view.callout_border_position())
}

pub fn (view &ThreadView) activity_bar_bg(cx &ViewContext) string {
	return '${cx.ui.theme.editor_background}:blend(element_selected,0.3)'
}

pub fn (view &ThreadView) render_activity_bar(window &Window, cx &ViewContext) ?UiElement {
	changed := cx.thread_controls.changed_buffers[view.session_id] or { []ThreadChangedBuffer{} }
	plan := view.thread.plan()
	has_plan := if value := view.thread.plan() { !value.is_empty(&cx.acp) } else { false }
	has_queue := view.has_queued_messages()
	legacy := view.render_main_agent_awaiting_permission(window, cx) or { view.render_subagents_awaiting_permission(cx) or { UiElement{} } }
	generic := view.render_generic_permissions(cx)
	has_awaiting := generic != none || legacy.kind != ''
	if changed.len == 0 && !has_plan && !has_queue && !has_awaiting { return none }
	mut children := []UiElement{}
	if permission := generic { children << permission }
	if legacy.kind != '' {
		if children.len > 0 { children << ctrl_divider() }
		children << legacy
	}
	if has_awaiting && (has_plan || changed.len > 0 || has_queue) { children << ctrl_divider() }
	if current_plan := plan {
		if has_plan {
			children << view.render_plan_summary(&current_plan, window, cx)
			if view.plan_expanded { children << view.render_plan_body(&current_plan, window, cx) }
		}
	}
	if has_plan && changed.len > 0 { children << ctrl_divider() }
	// Source intentionally enables edit controls despite unfinished edits.
	pending_edits := false
	if changed.len > 0 && view.thread.parent_session_id == none {
		children << view.render_edits_summary(changed.clone(), view.edits_expanded, pending_edits, cx)
		if view.edits_expanded {
			children << view.render_edited_files(changed.clone(), pending_edits, cx)
		}
	}
	if has_queue {
		if has_plan || changed.len > 0 { children << ctrl_divider() }
		children << view.render_message_queue_summary(window, cx)
		if view.queue_expanded { children << view.render_message_queue_entries(window, cx) }
	}
	mut style := ctrl_bound_style(cx)
	style['background'] = view.activity_bar_bg(cx)
	style['border'] = '1 except bottom'
	style['rounded'] = 'top-md'
	if cx.thread_controls.opaque_window { style['shadow'] = '1,-1,2,black/0.12' }
	return UiElement{
		kind:     'h_flex'
		id:       'activity-bar'
		style:    {
			'width':     'full'
			'padding_x': '2'
			'justify':   'center'
		}
		children: [UiElement{ kind: 'v_flex', style: style, children: children }]
	}
}

fn ctrl_file_component(path string, windows bool) string {
	normalized := if windows { path.replace('\\', '/') } else { path.clone() }
	return normalized.all_after_last('/')
}

fn ctrl_file_parent(path string, windows bool) string {
	normalized := if windows { path.replace('\\', '/') } else { path.clone() }
	if !normalized.contains('/') { return '' }
	return normalized.all_before_last('/')
}

pub fn (view &ThreadView) render_edited_files(changed []ThreadChangedBuffer, pending_edits bool, cx &ViewContext) UiElement {
	mut sorted := changed.clone()
	sorted.sort_with_compare(fn (left &ThreadChangedBuffer, right &ThreadChangedBuffer) int {
		if left.path == none && right.path != none { return -1 }
		if left.path != none && right.path == none { return 1 }
		a := left.path or { '' }
		b := right.path or { '' }
		return compare_strings(a, b)
	})
	mut rows := []UiElement{}
	for index, buffer in sorted {
		path := buffer.path or { continue }
		name := ctrl_file_component(path, buffer.windows_paths)
		full_path := if name == '' { buffer.absolute_path.clone() } else { path.clone() }
		parent := ctrl_file_parent(path, buffer.windows_paths)
		separator := if buffer.windows_paths { '\\' } else { '/' }
		mut label := UiElement{
			kind:     'h_flex'
			id:       'file-name-path:${index}'
			tooltip:  full_path
			style:    {
				'cursor':  'pointer'
				'gap':     '0.5'
				'rounded': 'xs'
			}
			actions:  [ctrl_action('open_edited_buffer', {
				'buffer_id': buffer.id.clone()
			})]
			children: [
				UiElement{
					kind: 'icon'
					text: if buffer.icon == '' {
						'file'
					} else {
						buffer.icon.clone()
					}
				},
				ctrl_label(if name == '' { buffer.absolute_path.clone() } else { name }),
			]
		}
		if parent != '' { label.children << ctrl_label(parent + separator) }
		label.children << UiElement{
			kind:  'diff_stat'
			id:    'file'
			style: {
				'added':      buffer.lines_added.str()
				'removed':    buffer.lines_removed.str()
				'label_size': 'xsmall'
			}
		}
		rows << UiElement{
			kind:     'h_flex'
			id:       'file-container:${index}'
			style:    {
				'group':         'edited-code'
				'padding':       '1.5'
				'gap':           '2'
				'justify':       'between'
				'background':    cx.ui.theme.editor_background.clone()
				'border_bottom': (index < changed.len - 1).str()
			}
			children: [label, view.render_edited_files_buttons(index, &buffer, pending_edits, cx)]
		}
	}
	return UiElement{
		kind:     'v_flex'
		id:       'edited_files_list'
		children: rows
		style:    {
			'max_height': '40'
			'overflow_y': 'scroll'
		}
	}
}

pub fn (view &ThreadView) render_edited_files_buttons(index int, buffer &ThreadChangedBuffer, pending_edits bool, cx &ViewContext) UiElement {
	return UiElement{
		kind:     'h_flex'
		id:       'edited-buttons-container'
		style:    {
			'visible_on_hover': 'edited-code'
			'position':         'absolute'
			'right':            '0'
			'background':       cx.ui.theme.editor_background.clone()
		}
		actions:  [ctrl_action('hover_edited_file', {
			'index': index.str()
		})]
		children: [
			ctrl_button('review', 'Review', 'open_edited_buffer', {
				'buffer_id': buffer.id.clone()
			}),
			ctrl_disabled(ctrl_button('reject-file:${index}', 'Reject', 'reject_file', {
				'buffer_id':         buffer.id.clone()
				'range':             'all'
				'telemetry_session': view.session_id.clone()
			}), pending_edits),
			ctrl_disabled(ctrl_button('keep-file:${index}', 'Keep', 'keep_file', {
				'buffer_id':         buffer.id.clone()
				'range':             'all'
				'telemetry_session': view.session_id.clone()
			}), pending_edits),
		]
	}
}

pub struct SubagentPermissionItem implements IClone {
pub mut:
	label    string
	entry_ix int
}

pub fn collect_subagent_items_for_sessions(entries []acpthread.AgentThreadEntry, awaiting_session_ids []string, cx &ViewContext) []SubagentPermissionItem {
	mut by_session := map[string]SubagentPermissionItem{}
	for index, entry in entries {
		if entry.kind != .tool_call { continue }
		info := entry.tool_call.subagent_session_info or { continue }
		text := entry.tool_call.label.text.clone()
		by_session[info.session_id.clone()] = SubagentPermissionItem{
			label:    if text == '' {
				'Subagent'
			} else {
				text
			}
			entry_ix: index
		}
	}
	mut result := []SubagentPermissionItem{}
	for session in awaiting_session_ids {
		if item := by_session[session] { result << item.clone() }
	}
	return result
}

pub fn permission_tool_call(thread_model &acpthread.AcpThread, request &acpthread.AcpRequestPermissionRequest) ?(int, &acpthread.ToolCall) {
	if request.session_id != thread_model.session_id() { return none }
	if request.subject_kind !in ['', 'tool_call'] { return none }
	subject := request.subject_tool_call or { return none }
	return thread_model.tool_call(subject.tool_call_id.clone())
}

pub fn (view &ThreadView) render_generic_tool_permissions(active_session_id string, call &acpthread.ToolCall, cx &ViewContext) ?UiElement {
	if active_session_id != view.session_id { return none }
	request_ids := view.conversation.permission_requests[view.session_id] or { return none }
	mut cards := []UiElement{}
	for request_id in request_ids {
		stored := view.thread.permission_request(acpthread.PermissionRequestId(string(request_id).clone())) or { continue }
		request := stored.generic_request() or { continue }
		_, subject := permission_tool_call(view.thread, &request) or { continue }
		if subject.id == call.id {
			cards << view.render_generic_permission_card(view.session_id.clone(), request_id, &request, none, cx)
		}
	}
	if cards.len == 0 { return none }
	return UiElement{
		kind:     'v_flex'
		id:       'generic-tool-permissions'
		children: cards
		style:    {
			'max_height_px': '320'
			'overflow_y':    'scroll'
		}
	}
}

pub fn (view &ThreadView) render_generic_permissions(cx &ViewContext) ?UiElement {
	mut cards := []UiElement{}
	for session_id, request_ids in view.conversation.permission_requests {
		if view.is_subagent() && session_id != view.session_id { continue }
		thread_model := view.conversation.threads[session_id] or { continue }
		for request_id in request_ids {
			stored := thread_model.permission_request(acpthread.PermissionRequestId(string(request_id).clone())) or { continue }
			request := stored.generic_request() or { continue }
			if session_id == view.session_id && permission_tool_call(thread_model, &request) != none {
				continue
			}
			source := if session_id == view.session_id {
				?string(none)
			} else {
				?string('Subagent: ${subagent_label(thread_model)} (${session_id})')
			}
			cards << view.render_generic_permission_card(session_id.clone(), request_id, &request, source, cx)
		}
	}
	if cards.len == 0 { return none }
	return UiElement{
		kind:     'v_flex'
		id:       'generic-permissions'
		style:    {
			'max_height_px':  '320'
			'overflow_y':     'scroll'
			'debug_selector': 'standalone-generic-permissions'
		}
		children: cards
	}
}

pub fn (view &ThreadView) render_generic_permission_card(session_id string, request_id acpthread.PermissionRequestId, request &acpthread.AcpRequestPermissionRequest, source ?string, cx &ViewContext) UiElement {
	mut children := []UiElement{}
	if label := source {
		children << UiElement{
			kind:  'label'
			text:  label.clone()
			style: {
				'color': 'muted'
			}
		}
	}
	children << ctrl_label(request.title.clone())
	if description := request.description {
		children << UiElement{ kind: 'markdown_label', text: description.clone() }
	}
	match request.subject_kind {
		'command' {
			children << UiElement{
				kind:     'v_flex'
				children: [
					ctrl_label(request.subject_command.clone()),
					ctrl_label('Working directory: ${request.subject_cwd}'),
				]
			}
		}
		'other' {
			children << ctrl_label('Unknown permission subject: ${request.subject_other_type}')
		}
		'unknown' { children << ctrl_label('Unknown permission subject') }
		else {}
	}
	mut buttons := []UiElement{}
	for option in request.options.options {
		mut button := ctrl_button('generic-permission-option:${request_id}:${option.id}', option.name.clone(), 'permission_option', {
			'session_id': session_id.clone()
			'request_id': string(request_id).clone()
			'option_id':  option.id.clone()
		})
		button.tooltip = option.name.clone()
		button.style['truncate'] = 'true'
		button.style['width'] = 'full'
		buttons << button
	}
	buttons << ctrl_button('generic-permission-cancel:${request_id}', 'Cancel', 'permission_cancel', {
		'session_id': session_id.clone()
		'request_id': string(request_id).clone()
	})
	children << UiElement{
		kind:     'h_flex'
		style:    {
			'wrap': 'true'
			'gap':  '1'
		}
		children: buttons
	}
	return UiElement{
		kind:     'v_flex'
		id:       'generic-permission:${request_id}'
		style:    {
			'padding':   '2'
			'gap':       '2'
			'width':     'full'
			'text_size': 'small'
		}
		children: children
	}
}

pub fn (view &ThreadView) render_subagents_awaiting_permission(cx &ViewContext) ?UiElement {
	awaiting := view.conversation.subagents_awaiting_permission(cx)
	if awaiting.len == 0 { return none }
	items := collect_subagent_items_for_sessions(view.thread.entries, awaiting.map(it.session_id.clone()), cx)
	if items.len == 0 { return none }
	mut rows := [UiElement{
		kind:     'h_flex'
		style:    {
			'border_bottom': '1'
			'gap':           '1'
		}
		children: [ctrl_label('Subagents Awaiting Permission:'), ctrl_label(items.len.str())]
	}]
	for index, item in items {
		rows << UiElement{
			kind:    'h_flex'
			id:      'subagent-permission:${item.entry_ix}'
			text:    item.label.clone()
			tooltip: 'Scroll to Subagent'
			style:   {
				'icon':          'circle'
				'icon_color':    'warning'
				'border_bottom': (index < items.len - 1).str()
				'cursor':        'pointer'
			}
			actions: [ctrl_action('scroll_entry', {
				'index': item.entry_ix.str()
			})]
		}
	}
	return UiElement{ kind: 'v_flex', children: rows }
}

pub fn (view &ThreadView) render_main_agent_awaiting_permission(window &Window, cx &ViewContext) ?UiElement {
	active_id := view.thread.session_id()
	request := view.conversation.pending_permission_request_for_session(active_id.clone(), cx) or { return none }
	mut entry_ix := -1
	mut selected := acpthread.ToolCall{}
	if generic := request.generic_request() {
		index, call := permission_tool_call(view.thread, &generic) or { return none }
		entry_ix = index
		selected = call.clone()
	} else {
		if view.is_subagent() { return none }
		id := view.conversation.pending_tool_call_for_session(active_id.clone(), cx) or { return none }
		index, call := view.thread.tool_call(id) or { return none }
		entry_ix = index
		selected = call.clone()
	}
	mut pending_count := 0
	for id in view.conversation.permission_requests[active_id] {
		pending := view.thread.permission_request(id) or { continue }
		if pending.legacy_tool_call_id() != none {
			pending_count++
			continue
		}
		if generic := pending.generic_request() {
			if permission_tool_call(view.thread, &generic) != none { pending_count++ }
		}
	}
	first := view.controls.viewport_first or { return none }
	last := view.controls.viewport_last or { return none }
	arrow := if entry_ix < first {
		'arrow_up'
	} else if entry_ix > last {
		'arrow_down'
	} else {
		return none
	}
	label := if pending_count > 1 {
		'Awaiting Confirmation (${pending_count})'
	} else {
		'Awaiting Confirmation'
	}
	mut scroll := ctrl_button('main-agent-permission-scroll-to', 'Scroll', 'scroll_entry', {
		'index': entry_ix.str()
	})
	scroll.style['icon'] = arrow
	card := view.render_any_tool_call(active_id, entry_ix, &selected, view.focus_handle.clone(), .floating, window, cx)
	return UiElement{
		kind:     'v_flex'
		children: [
			UiElement{
				kind:     'h_flex'
				style:    {
					'border_bottom': '1'
				}
				children: [GeneratingSpinnerElement.new(.sand).render(window, cx), ctrl_label(label),
					scroll]
			},
			card,
		]
	}
}

pub fn (view &ThreadView) render_message_queue_summary(window &Window, cx &ViewContext) UiElement {
	count := view.message_queue.entries.len
	title := if count == 1 { '1 Queued Message' } else { '${count} Queued Messages' }
	return UiElement{
		kind:     'h_flex'
		id:       'queue-summary-row'
		style:    {
			'justify':       'between'
			'border_bottom': view.queue_expanded.str()
		}
		children: [
			UiElement{
				kind:    'h_flex'
				id:      'queue_summary'
				text:    title
				style:   {
					'disclosure': view.queue_expanded.str()
				}
				actions: [ctrl_action('toggle_queue', {})]
			},
			ctrl_button('clear_queue', 'Clear All', 'clear_queue', {}),
		]
	}
}

pub fn (mut view ThreadView) clear_queue(mut cx ViewContext) {
	view.message_queue.clear()
	view.sync_queue_flag_to_native_thread(mut cx)
	cx.notify()
}
