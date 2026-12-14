// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import json2

pub fn (view &ThreadView) render_terminal_tool_call(active_session_id string, entry_ix int, terminal &acpthread.Terminal, tool_call &acpthread.ToolCall, focus_handle string, layout ToolCallLayout, window &Window, cx &ViewContext) UiElement {
	failed := tool_call.status() in [.rejected, .canceled, .failed]
	mut request := ?acpthread.PermissionRequest(none)
	if id := tool_call.authorization_id() { request = view.thread.permission_request(id) }
	generic := view.render_generic_tool_permissions(active_session_id.clone(), tool_call, cx)
	confirmation := request != none || generic != none
	snapshot := cx.thread_entries.terminal_outputs[terminal.id] or { TerminalOutputSnapshot{} }
	output_exists := snapshot.ended_at_ms != none
	finished := output_exists && tool_call.status() !in [.in_progress, .pending, .paused]
	truncated := output_exists && snapshot.original_content_len > snapshot.content.len
	command_failed := finished && ((snapshot.exit_code or { 0 }) != 0 || snapshot.signal != none)
	end := snapshot.ended_at_ms or { cx.now_ms }
	elapsed := if end >= snapshot.started_at_ms { end - snapshot.started_at_ms } else { i64(0) }
	group := 'terminal-tool-header-group-${terminal.id}'
	expanded := view.entry_view_state.is_tool_call_expanded(tool_call.id)
	mut terminal_view := ?TerminalViewSnapshot(none)
	if entry := view.entry_view_state.entries[entry_ix] {
		terminal_view = entry.terminal_views[terminal.id]
	}
	standalone := layout == .standalone
	below := (expanded && terminal_view != none) || confirmation
	mut header := UiElement{
		kind:     'terminal_tool_header'
		id:       terminal.id.clone()
		text:     terminal.cwd or { 'current directory' }
		style:    {
			'group':          group.clone()
			'expanded':       expanded.str()
			'rounded_top':    standalone.str()
			'rounded_bottom': (standalone && !below).str()
			'elapsed_ms':     elapsed.str()
			'running':        (!finished && !confirmation).str()
			'failed':         (failed || command_failed).str()
		}
		children: [view.render_collapsible_command(group, false, tool_call.label, window, cx)]
		actions:  [UiAction{
			kind:    'thread_entry.toggle_tool'
			payload: {
				'tool_call_id': tool_call.id.clone()
				'entry_ix':     entry_ix.str()
			}
		}]
	}
	if failed || command_failed {
		if code := snapshot.exit_code { header.style['exit_code'] = code.str() }
	}
	if terminal.is_process_backed() {
		header.actions << UiAction{
			kind:    'thread_entry.stop_process_terminal'
			payload: {
				'terminal_id':  terminal.id.clone()
				'tool_call_id': tool_call.id.clone()
			}
		}
	}
	if terminal.can_cancel() {
		header.actions = header.actions.filter(it.kind != 'thread_entry.stop_process_terminal')
		header.actions << UiAction{
			kind:    'thread_entry.cancel_terminal'
			payload: {
				'terminal_id': terminal.id.clone()
			}
		}
		header.style['stop_description'] = 'Asks the agent to stop this process. Its output stays here.'
	}
	if truncated {
		header.style['truncated_tooltip'] = if snapshot.content_line_count + 10 > cx.thread_entries.max_terminal_scroll_history_lines {
			'Output exceeded terminal max lines and was truncated, the model received the first ${te_bytes(snapshot.content.len)}.'
		} else {
			'Output is ${te_bytes(snapshot.original_content_len)} long, and to avoid unexpected token usage, only ${te_bytes(snapshot.content.len)} was sent back to the agent.'
		}
	}
	if reason := tool_call.sandbox_not_applied {
		warning := view.sandbox_not_applied_warning(&reason, cx)
		header.children << UiElement{ kind: 'sandbox_warning', text: warning.title, tooltip: warning.detail, actions: [UiAction{ kind: 'thread_entry.open_url', value: warning.docs_url }] }
	}
	mut children := [header]
	if expanded {
		if terminal_widget := terminal_view {
			mut terminal_element := UiElement{
				kind:    'terminal'
				id:      terminal_widget.id.clone()
				actions: [UiAction{
					kind:    'thread_entry.terminal_new_thread'
					payload: {
						'on':               'NewTerminal'
						'stop_propagation': 'true'
					}
				}]
			}
			if terminal_widget.scrollable { terminal_element.style['height_rem'] = '18.5' }
			children << te_wrapped('column', '', {
				'border_top':   '1'
				'border_style': if failed || command_failed { 'dashed' } else { 'solid' }
				'border_color': 'border@0.6'
				'round_bottom': 'medium'
				'font':         'ui_small'
				'height':       'full'
			}, [terminal_element])
		}
	}
	if authorization := request {
		children << view.render_permission_buttons(view.thread.session_id(), view.is_first_tool_call(active_session_id, tool_call.id, cx), &authorization, entry_ix, focus_handle, view.sandbox_confusables_block_allow(tool_call, cx), cx)
	}
	terminals := tool_call.terminals()
	if permissions := generic {
		if terminals.len > 0 && terminals[0].id == terminal.id { children << permissions }
	}
	mut style := {
		'overflow': 'hidden'
	}
	if standalone {
		style['margin_y'] = '6'
		style['margin_x'] = '20'
		style['border'] = '1'
		style['border_style'] = if failed || command_failed { 'dashed' } else { 'solid' }
		style['border_color'] = 'border@0.6'
		style['rounded'] = 'medium'
	}
	return te_wrapped('column', 'terminal-card-${terminal.id}', style, children)
}

pub fn (view &ThreadView) sandbox_not_applied_warning(reason &acpthread.SandboxNotAppliedReason, cx &ViewContext) TerminalSandboxWarning {
	snapshot := cx.thread_entries.sandbox_reasons[json2.encode(reason.value)] or { TerminalSandboxReason{} }
	mut title := "Couldn't create a sandbox"
	mut detail := snapshot.error.message.clone()
	mut section := snapshot.error.docs_section
	if snapshot.kind == .disabled_for_thread {
		title = 'Ran without sandbox'
		if earlier := view.find_thread_sandbox_error(cx) {
			detail = 'Allowed for this thread after the sandbox failed: ${earlier.message}'
			section = earlier.docs_section
		} else {
			detail = 'Unsandboxed execution is allowed for the rest of this thread.'
			section = none
		}
	}
	if snapshot.kind == .unknown {
		title = 'Sandbox status unavailable'
		detail = 'The sandbox reason has not been decoded by the host.'
		section = none
	}
	return TerminalSandboxWarning{ title: title, detail: detail, docs_url: view.te_sandbox_docs_url(section, cx) }
}

pub fn (view &ThreadView) find_thread_sandbox_error(cx &ViewContext) ?ThreadSandboxError {
	for entry in view.thread.entries {
		if entry.kind != .tool_call { continue }
		if reason := entry.tool_call.sandbox_not_applied {
			if snapshot := cx.thread_entries.sandbox_reasons[json2.encode(reason.value)] {
				if snapshot.kind == .creation_failed { return snapshot.error.clone() }
			}
		}
	}
	return none
}

pub fn (view &ThreadView) is_first_tool_call(active_session_id string, tool_call_id string, cx &ViewContext) bool {
	if pending := view.conversation.pending_tool_call(active_session_id, cx) {
		return view.thread.session_id() == pending.session_id && tool_call_id == pending.tool_call_id
	}
	return false
}

pub fn (view &ThreadView) render_any_tool_call(active_session_id string, entry_ix int, tool_call &acpthread.ToolCall, focus_handle string, layout ToolCallLayout, window &Window, cx &ViewContext) UiElement {
	mut children := []UiElement{}
	if tool_call.is_subagent() {
		mut subagent_id := ?string(none)
		if info := tool_call.subagent_session_info { subagent_id = info.session_id.clone() }
		children << view.render_subagent_tool_call(active_session_id.clone(), entry_ix, tool_call, subagent_id, focus_handle, window, cx)
		if generic := view.render_generic_tool_permissions(active_session_id.clone(), tool_call, cx) {
			children << generic
		}
	} else {
		terminals := tool_call.terminals()
		if terminals.len > 0 {
			for terminal in terminals {
				children << view.render_terminal_tool_call(active_session_id.clone(), entry_ix, terminal, tool_call, focus_handle.clone(), layout, window, cx)
			}
		} else {
			children << view.render_tool_call(active_session_id, entry_ix, tool_call, focus_handle, layout, window, cx)
		}
	}
	mut result := te_wrapped('column', 'tool-call-${tool_call.id}-${layout.id_str()}', {
		'width': 'full'
	}, children)
	te_bind_entry_actions(mut result, view.session_id.clone())
	return result
}

pub fn (view &ThreadView) render_tool_call(active_session_id string, entry_ix int, tool_call &acpthread.ToolCall, focus_handle string, layout ToolCallLayout, window &Window, cx &ViewContext) UiElement {
	has_location := tool_call.locations.len == 1
	header_id := 'inner-tool-call-header-${entry_ix}'
	status := tool_call.status()
	failed := status in [.rejected, .canceled, .failed]
	generic := view.render_generic_tool_permissions(active_session_id.clone(), tool_call, cx)
	confirmation := status == .waiting_for_confirmation || generic != none
	execute := tool_call.kind() == .execute
	contents := tool_call.content()
	diffs := tool_call.diffs()
	is_edit := tool_call.kind() == .edit || diffs.len > 0 || contents.any(it.kind == .diff_patch)
	canceled_edit := is_edit && status == .canceled
	mut diff_snapshot := ?DiffEditorSnapshot(none)
	if diffs.len > 0 {
		if entry := view.entry_view_state.entries[entry_ix] {
			diff_snapshot = entry.diff_editors[diffs[0].path]
		}
	}
	mut has_changes := false
	mut output_focus := false
	mut output_focus_handle := focus_handle.clone()
	if snapshot := diff_snapshot {
		has_changes = canceled_edit && snapshot.has_changes
		output_focus = window.is_focused(snapshot.focus_handle.clone())
		output_focus_handle = snapshot.focus_handle.clone()
	}
	card := confirmation || is_edit || execute
	show_raw := !execute && !is_edit && !contents.any(it.image() != none)
	has_content := contents.len > 0 || (show_raw && tool_call.raw_input != none)
	collapsible := has_content && !confirmation
	open := view.entry_view_state.is_tool_call_content_visible(tool_call) || generic != none
	mut output := []UiElement{}
	if open {
		if status == .waiting_for_confirmation {
			for index, content in contents {
				output << view.render_tool_call_content(active_session_id.clone(), entry_ix, &content, index, tool_call, card, failed, focus_handle.clone(), window, cx)
			}
			if details := tool_call.sandbox_authorization_details {
				output << view.render_sandbox_authorization_details(entry_ix, tool_call.id, &details, window, cx)
			}
			if details := tool_call.sandbox_fallback_authorization_details {
				output << view.render_sandbox_fallback_authorization_details(&details, cx)
			}
			if show_raw {
				expanded := view.expanded_tool_call_raw_inputs[tool_call.id]
				mut rows := [te_button('raw-input-disclosure-${entry_ix}', if expanded {
					'Raw Input:'
				} else {
					'View Raw Input'
				}, 'toggle_raw_input', {
					'tool_call_id': tool_call.id.clone()
				}, false)]
				rows[0].style['disclosure'] = if expanded { 'chevron_up' } else { 'chevron_down' }
				if expanded {
					if input := tool_call.raw_input_markdown {
						rows << view.render_markdown(input, themed_markdown_style(window, cx), cx)
					}
				}
				output << te_wrapped('column', '', {
					'padding':      '8'
					'gap':          '4'
					'border_top':   '1'
					'border_color': view.tool_card_border_color(cx)
				}, rows)
			}
		} else if status in [.pending, .in_progress] && is_edit && contents.len == 0 && view.as_native_connection(cx) != none {
			output << view.render_diff_loading(cx)
		} else if status != .rejected {
			if show_raw {
				mut rows := [te_label('Raw Input:')]
				if input := tool_call.raw_input_markdown {
					rows << te_node('column', 'tool-call-raw-input-markdown-${entry_ix}', '', [view.render_markdown(input, themed_markdown_style(window, cx), cx)])
				}
				rows << te_label('Output:')
				output << te_wrapped('column', '', {
					'margin_top':      '6'
					'margin_left_rem': '0.4'
					'padding_x':       '14'
					'padding_bottom':  '4'
					'gap':             '4'
					'border_left':     '1'
					'border_color':    view.tool_card_border_color(cx)
				}, rows)
			}
			for index, content in contents {
				output << te_node('column', 'tool-call-output-${entry_ix}-${index}', '', [view.render_tool_call_content(active_session_id.clone(), entry_ix, &content, index, tool_call, card, failed, focus_handle.clone(), window, cx)])
			}
			if !card {
				output << te_wrapped('column', '', {
					'margin_left_rem': '0.4'
					'padding_x':       '14'
					'padding_top':     '8'
					'border_left':     '1'
					'border_color':    view.tool_card_border_color(cx)
				}, [te_button('tool_output-collapse-${tool_call.id}', '', 'collapse_tool', {
					'tool_call_id': tool_call.id.clone()
				}, false)])
			}
		}
	}
	mut header := UiElement{}
	if execute {
		header = view.render_collapsible_command(header_id.clone(), true, tool_call.label, window, cx)
		header.style['background'] = view.tool_card_header_bg(cx)
	} else {
		mut controls := []UiElement{}
		if collapsible {
			mut button := te_button('expand-output-${entry_ix}', '', 'toggle_tool', {
				'tool_call_id': tool_call.id.clone()
				'entry_ix':     entry_ix.str()
			}, false)
			button.style['icon'] = if open { 'chevron_up' } else { 'chevron_down' }
			button.style['visible_on_hover'] = header_id.clone()
			controls << button
		}
		if failed {
			if canceled_edit && !has_changes {
				mut icon := te_icon('x_circle', 'muted')
				icon.tooltip = 'Interrupted Edit'
				controls << icon
			} else if !canceled_edit {
				controls << te_icon('close', 'error')
			}
		}
		if has_changes && canceled_edit && !view.discarded_partial_edits[tool_call.id] {
			mut button := te_button('discard-partial-edit-${entry_ix}', '', 'discard_partial_edit', {
				'tool_call_id': tool_call.id.clone()
				'path':         diffs[0].path.clone()
			}, false)
			button.style['icon'] = 'undo'
			button.tooltip = 'Discard Interrupted Edit\nYou can discard this interrupted partial edit and restore the original file content.'
			controls << button
		}
		if status == .paused {
			mut icon := te_icon('debug_pause', 'muted')
			icon.id = 'paused-tool-call-${entry_ix}'
			icon.tooltip = 'Paused'
			controls << icon
		}
		if tool_call.can_cancel() {
			mut button := te_button('stop-tool-call-${entry_ix}', '', 'cancel_tool', {
				'tool_call_id': tool_call.id.clone()
			}, false)
			button.style['icon'] = 'stop'
			button.style['color'] = 'error'
			button.tooltip = 'Stop Tool Call'
			controls << button
		}
		if output_focus {
			mut button := te_button('open-file-button', 'Open File', 'open_excerpts', {
				'focus_handle': output_focus_handle
			}, false)
			button.style['key_binding'] = 'OpenExcerpts'
			button.style['variant'] = 'outlined'
			controls << button
		}
		header = te_wrapped('row', header_id, {
			'width':        'full'
			'justify':      'between'
			'position':     'relative'
			'padding':      if card { '2' } else { '0' }
			'round_top_px': if card { '5' } else { '0' }
			'background':   if card { view.tool_card_header_bg(cx) } else { 'none' }
		}, [
			view.render_tool_call_label(entry_ix, tool_call, is_edit, canceled_edit, has_changes, card, window, cx),
			te_node('row', '', '', controls),
		])
	}
	mut body_children := [header]
	body_children << output
	mut body := te_node('column', '', '', body_children)
	if layout == .floating {
		body = te_wrapped('column', 'floating-tool-call-body-${entry_ix}', {
			'max_height': '160'
			'overflow_y': 'scroll'
		}, [body])
	}
	mut children := [body]
	if id := tool_call.authorization_id() {
		if request := view.thread.permission_request(id) {
			children << view.render_permission_buttons(view.thread.session_id(), view.is_first_tool_call(active_session_id, tool_call.id, cx), &request, entry_ix, focus_handle, view.sandbox_confusables_block_allow(tool_call, cx), cx)
		}
	}
	if permissions := generic { children << permissions }
	mut style := map[string]string{}
	if layout == .standalone {
		style['margin_y'] = if card { '6' } else { '4' }
		style['margin_left'] = if has_location && !card { '16' } else { '20' }
		style['margin_right'] = '20'
		if card {
			style['rounded'] = 'medium'
			style['border'] = '1'
			style['border_style'] = if failed { 'dashed' } else { 'solid' }
			style['border_color'] = view.tool_card_border_color(cx)
			style['background'] = 'editor_background'
			style['overflow'] = 'hidden'
		}
	}
	return te_wrapped('column', '', style, children)
}

pub fn (view &ThreadView) render_diff_loading(cx &ViewContext) UiElement {
	mut bars := []UiElement{}
	for index, width in ['75%', '25%', '50%', '60%', '40%'] {
		bars << UiElement{
			kind:  'loading_bar'
			id:    index.str()
			style: {
				'height':        '4'
				'width':         width
				'rounded':       'full'
				'background':    'element_active'
				'animation_ms':  '2000'
				'repeat':        'true'
				'phase_delay':   (0.15 * f64(index)).str()
				'phase_scale':   '0.7'
				'wave':          '1-abs(0.5-delta)*2'
				'clamp':         '0,1'
				'curve':         'ease_in_out'
				'opacity_min':   '0.1'
				'opacity_range': '0.9'
			}
		}
	}
	return te_wrapped('column', '', {
		'padding':      '12'
		'gap':          '4'
		'round_bottom': 'medium'
		'background':   'editor_background'
	}, bars)
}

pub fn ThreadView.tool_call_icon_tooltip(tool_name ?string, interrupted_edit bool) ?string {
	if name := tool_name {
		if name.trim_space() != '' {
			return if interrupted_edit {
				'Interrupted Edit\nTool: ${name}'
			} else {
				'Tool: ${name}'
			}
		}
	}
	if interrupted_edit { return 'Interrupted Edit' }
	return none
}

pub fn (view &ThreadView) render_tool_call_label(entry_ix int, tool_call &acpthread.ToolCall, is_edit bool, has_failed bool, has_diff_changes bool, use_card_layout bool, window &Window, cx &ViewContext) UiElement {
	has_location := tool_call.locations.len == 1
	is_file := tool_call.kind() == .edit && has_location
	interrupted := is_file && has_failed && has_diff_changes
	mut icon_name := if has_location {
		cx.thread_entries.file_icons[tool_call.locations[0].path] or { 'tool_pencil' }
	} else {
		'tool_pencil'
	}
	if !is_file {
		icon_name = if tool_call.is_subagent() {
			view.agent_icon.clone()
		} else {
			match tool_call.kind() {
				.read, .search { 'tool_search' }
				.edit { 'tool_pencil' }
				.delete { 'tool_delete_file' }
				.move, .switch_mode { 'arrow_right_left' }
				.execute { 'tool_terminal' }
				.think { 'tool_think' }
				.fetch { 'tool_web' }
				else { 'tool_hammer' }
			}
		}
	}
	mut icon := te_icon(icon_name, 'muted')
	icon.id = 'tool-call-icon-${entry_ix}'
	if tooltip := ThreadView.tool_call_icon_tooltip(tool_call.tool_name, interrupted) {
		icon.tooltip = tooltip
	}
	if interrupted {
		icon.style['decoration'] = 'triangle'
		icon.style['decoration_color'] = 'warning'
		icon.style['decoration_background'] = view.tool_card_header_bg(cx)
		icon.style['decoration_position'] = '-2,-2'
	}
	mut label := view.render_markdown(tool_call.label, MarkdownStyle{ text_color: cx.ui.theme.text_muted.clone(), font_size: cx.ui.theme.agent_font_size }, cx)
	if has_location {
		label.id = 'open-tool-call-location-${entry_ix}'
		label.style['prevent_mouse_interaction'] = 'true'
		label.style['text_color'] = if use_card_layout { 'text' } else { 'text_muted' }
		label.tooltip = 'Go to File'
		label.actions << UiAction{
			kind:    'thread_entry.open_tool_location'
			payload: {
				'entry_ix':    entry_ix.str()
				'location_ix': '0'
			}
		}
	}
	mut children := [icon, label]
	if !is_edit {
		children << UiElement{
			kind:  'gradient'
			style: {
				'position': 'absolute top:0 right:0'
				'width':    '48'
				'height':   'full'
				'angle':    '90'
				'color':    if use_card_layout {
					view.tool_card_header_bg(cx)
				} else {
					'panel_background'
				}
				'stops':    '0:0.2,1:1'
			}
		}
	}
	return te_wrapped('row', '', {
		'position':         'relative'
		'width':            'full'
		'height':           (cx.thread_entries.line_height - 2).str()
		'font_size':        view.tool_name_font_size().str()
		'gap':              '6'
		'padding_x':        if has_location || use_card_layout { '4' } else { '0' }
		'cursor':           if has_location { 'pointing_hand' } else { 'default' }
		'rounded_px':       if has_location { '3' } else { '0' }
		'hover_background': if has_location { 'element_hover@0.5' } else { 'none' }
		'overflow':         'hidden'
	}, children)
}

pub fn (view &ThreadView) open_tool_call_location(entry_ix int, location_ix int, mut window Window, mut cx ViewContext) ?u64 {
	if entry_ix < 0 || entry_ix >= view.thread.entries.len || !view.core.project_available || !view.core.workspace_available {
		return none
	}
	location, anchor := view.thread.entries[entry_ix].location(location_ix) or { return none }
	id := cx.allocate_task_id()
	cx.thread_entries.open_location_operations[id] = OpenToolLocationOperation{ id: id, session_id: view.session_id.clone(), path: location.path.clone(), line: location.line, anchor: anchor }
	project_path := cx.thread_entries.project_paths[location.path] or { '' }
	view.operation(if project_path != '' {
		'workspace.open_path'
	} else {
		'workspace.open_abs_path'
	}, {
		'task_id':    id.str()
		'path':       if project_path != '' { project_path } else { location.path.clone() }
		'focus':      'true'
		'window':     window.id.clone()
		'completion': 'thread_entry.complete_open_tool_location'
	}, mut cx)
	return id
}

pub fn (mut view ThreadView) complete_open_tool_call_location(id u64, result OpenToolLocationResult, mut window Window, mut cx ViewContext) ! {
	mut operation := cx.thread_entries.open_location_operations[id] or { return error('Unknown tool-location operation') }
	if operation.complete || operation.session_id != view.session_id {
		return error('Stale tool-location operation')
	}
	operation.complete = true
	operation.error = result.error
	cx.thread_entries.open_location_operations[id] = operation.clone()
	if failure := result.error {
		cx.log_error(failure)
		return
	}
	if editor := result.editor_id {
		mut payload := {
			'editor':     editor
			'window':     window.id.clone()
			'autoscroll': 'default'
		}
		if anchor := operation.anchor {
			if result.singleton && result.anchor_available {
				payload['buffer_id'] = anchor.buffer_id.clone()
				payload['row'] = anchor.position.row.str()
				payload['column'] = anchor.position.column.str()
				view.operation('editor.select_anchor_range', payload, mut cx)
				return
			}
		}
		line := operation.line or { u32(0) }
		payload['row'] = if line > 0 { (line - 1).str() } else { '0' }
		payload['column'] = '0'
		view.operation('editor.select_range', payload, mut cx)
	}
}

pub fn (view &ThreadView) tool_card_header_bg(cx &ViewContext) string {
	return 'element_background.blend(editor_foreground@0.025)'
}

pub fn (view &ThreadView) tool_card_border_color(cx &ViewContext) string { return 'border@0.8' }

pub fn (view &ThreadView) tool_name_font_size() f64 { return 13.0 }
