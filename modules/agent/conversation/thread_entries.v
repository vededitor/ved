// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

pub fn (view &ThreadView) render_entries(window &Window, cx &ViewContext) UiElement {
	mut children := []UiElement{}
	count := view.thread.entries.len + if view.generating_indicator_in_list { 1 } else { 0 }
	range := view.entry_state.visible_range or { EntryIndexRange{ end: count } }
	for index := te_max(0, range.start); index < te_min(count, range.end); index++ {
		mut child := UiElement{ kind: 'empty' }
		if index < view.thread.entries.len {
			child = view.render_entry(index, view.thread.entries.len, &view.thread.entries[index], window, cx)
		} else if view.generating_indicator_in_list {
			child = view.render_generating(view.thread.is_waiting_for_confirmation() || view.has_pending_request_elicitation(cx), cx)
		}
		mut style := {
			'width': 'full'
		}
		if width := cx.thread_entries.max_content_width { style['max_width'] = width.str() }
		children << te_wrapped('row', 'entry-container-${index}', {
			'width':   'full'
			'justify': 'center'
		}, [te_wrapped('div', '', style, [child])])
	}
	return UiElement{
		kind:     'list'
		id:       view.session_id.clone()
		children: children
		style:    {
			'sizing':      'auto'
			'flex_grow':   '1'
			'item_count':  count.str()
			'processor':   'ThreadView.render_entry'
			'virtualized': 'true'
		}
	}
}

pub fn (view &ThreadView) render_entry(entry_ix int, total_entries int, entry &acpthread.AgentThreadEntry, window &Window, cx &ViewContext) UiElement {
	is_bottom := entry_ix + 1 == total_entries
	indented := entry.is_indented()
	previous := te_max(0, entry_ix - 1)
	first_indented := indented && (previous >= view.thread.entries.len || !view.thread.entries[previous].is_indented())
	mut blank_assistant := false
	mut primary := UiElement{ kind: 'empty' }
	match entry.kind {
		.user_message {
			if entry.user.content.source_items.len == 0 { return primary }
			editor := view.core.entry_editors[entry_ix] or { return primary }
			editing := view.editing_message == ?int(entry_ix)
			focused := window.is_focused(editor.focus_handle.clone())
			mut representable := true
			for block in entry.user.content.source_items {
				if !thread_block_editable(&block) {
					representable = false
					break
				}
			}
			can_edit := view.thread.can_rewind_to(entry.user.client_id, &cx.acp) && representable
			mut style := {
				'padding_y':    '3'
				'padding_x':    '2'
				'rounded':      'md'
				'background':   cx.ui.theme.editor_background.clone()
				'border':       '1'
				'border_color': cx.ui.theme.border.clone()
				'text_size':    'xs'
			}
			if indented {
				style['padding_y'] = '2'
				if cx.thread_controls.opaque_window { style['shadow'] = 'sm' }
			}
			if !can_edit {
				if view.is_subagent() { style['border_style'] = 'dashed' }
			} else if editing && focused {
				style['border_color'] = 'border_focused'
			} else if editing {
				style['border_style'] = 'dashed'
			} else {
				if cx.thread_controls.opaque_window { style['shadow'] = 'md' }
				style['hover_border'] = 'border_focused@0.8'
			}
			mut message_children := [UiElement{ kind: 'message_editor', id: editor.focus_handle.clone(), style: style }]
			if focused {
				mut buttons := []UiElement{}
				if can_edit {
					buttons << te_button('cancel', 'Close', 'cancel_editing', {}, view.is_loading_contents)
					if view.is_loading_contents {
						buttons << UiElement{ kind: 'spinner', id: 'loading-edited-message-content', tooltip: 'Loading Added Context…' }
					} else {
						buttons << te_button('regenerate', 'Return', 'regenerate', {
							'entry': entry_ix.str()
						}, false)
					}
				} else {
					agent := if view.is_subagent() { 'subagents' } else { view.agent_id.clone() }
					buttons << UiElement{
						kind:    'icon_button'
						id:      'non_editable'
						text:    'pencil_unavailable'
						tooltip: if representable {
							'Editing previous messages is not available for ${agent} yet.'
						} else {
							'This message contains unsupported content and cannot be edited or resent.'
						}
						style:   {
							'title':        'Unavailable Editing'
							'border_style': 'dashed'
						}
					}
				}
				message_children << te_wrapped('row', 'user-message-actions', {
					'position':   'absolute'
					'top':        '-3.5'
					'right':      '3'
					'background': 'editor_background'
					'border':     '1'
					'rounded':    'sm'
					'overflow':   'hidden'
				}, buttons)
			}
			primary = te_wrapped('column', 'user_message-${entry_ix}', {
				'padding_top':    if first_indented { '0.5' } else { '2' }
				'padding_bottom': '3'
				'padding_x':      '2'
				'gap':            '1.5'
				'width':          'full'
			}, [te_wrapped('div', '', {
				'position': 'relative'
			}, message_children)])
		}
		.assistant_message {
			mut chunks := []UiElement{}
			blank_assistant = true
			for chunk_ix, chunk in entry.assistant.chunks {
				if !chunk.block.visible_content(&cx.acp) { continue }
				blank_assistant = false
				chunks << if chunk.message_kind == .thought {
					view.render_thinking_block(entry_ix, chunk_ix, &chunk.block, window, cx)
				} else {
					te_node('div', 'assistant-message-chunk-${chunk_ix}', '', [view.render_message_content(entry_ix, chunk_ix, &chunk.block, window, cx)])
				}
			}
			if !blank_assistant {
				primary = te_wrapped('column', 'assistant-message-${entry_ix}', {
					'padding_x':      '5'
					'padding_y':      '1.5'
					'padding_bottom': if is_bottom { '4' } else { '1.5' }
					'width':          'full'
					'text':           'ui'
					'gap':            '3'
				}, chunks)
			}
		}
		.tool_call {
			if entry.tool_call.status() == .canceled && !te_tool_has_visible_output(&entry.tool_call, cx) {
				return primary
			}
			primary = view.render_any_tool_call(view.thread.session_id(), entry_ix, &entry.tool_call, view.focus_handle.clone(), .standalone, window, cx)
		}
		.elicitation {
			if _, elicitation := view.thread.elicitation(entry.elicitation_id.clone()) {
				if te_should_render_elicitation(elicitation) {
					primary = view.render_elicitation(entry_ix, elicitation, window, cx)
				}
			}
		}
		.context_compaction {
			primary = view.render_context_compaction(entry_ix, &entry.compaction, window, cx)
		}
		.session_message {
			primary = if card := te_acp_subagent_card(view.thread, entry_ix, &entry.session) {
				view.render_acp_subagent_card(entry_ix, &card, window, cx)
			} else {
				view.render_session_message(entry_ix, &entry.session, window, cx)
			}
		}
	}
	if entry.kind != .user_message {
		if state := view.entry_view_state.entries[entry_ix] {
			if focus := state.focus_handle { primary.style['track_focus'] = focus.clone() }
		}
	}
	if view.is_subagent() && entry.kind == .assistant_message && entry.assistant.is_subagent_output {
		primary = te_node('column', 'subagent-output-container', '', [
			UiElement{
				kind:     'row'
				id:       'subagent_output'
				text:     'Subagent Output'
				tooltip:  'Everything below this line was sent as output from this subagent to the main agent.'
				style:    {
					'padding_x': '5'
					'padding_y': '1'
					'gap':       '2'
					'dividers':  'both'
				}
				children: [te_icon('forward_arrow_up', 'muted')]
			},
			primary,
		])
	}
	if indented {
		primary = te_wrapped('div', 'indented-${entry_ix}', {
			'position':     'relative'
			'width':        'full'
			'padding_left': '5'
			'background':   'panel_background@0.2'
		}, [
			te_wrapped('div', 'indent-line', {
				'position':   'absolute'
				'left_px':    '18'
				'top_px':     if first_indented { '-12' } else { '0' }
				'bottom':     '0'
				'width_px':   '1'
				'background': 'border@0.6'
			}, []),
			primary,
		])
	}
	is_generating := view.thread.status() == .generating
	is_turn_end := ThreadView.entry_is_finalized_turn_end(&view.thread.entries, entry_ix) or { !is_generating }
	if is_turn_end && !blank_assistant {
		mut user_index := ?int(none)
		for i := te_min(entry_ix, view.thread.entries.len) - 1; i >= 0; i-- {
			if view.thread.is_user_authored_scroll_target(&view.thread.entries[i]) {
				user_index = i
				break
			}
		}
		primary = te_node('column', 'turn-end-${entry_ix}', '', [primary,
			view.render_thread_controls(view.thread, entry_ix, ThreadControlsPosition{ kind: .turn_end, user_message_index: user_index, is_thread_bottom: is_bottom }, cx)])
	}
	if is_bottom {
		mut children := [primary]
		if entry.kind != .assistant_message {
			children << view.render_thread_controls(view.thread, entry_ix, ThreadControlsPosition{ kind: .thread_bottom, is_thread_bottom: true }, cx)
		}
		if editor := view.thread_feedback.comments_editor {
			children << ThreadView.render_feedback_feedback_editor(editor, cx)
		}
		primary = te_node('column', 'thread-bottom', '', children)
	}
	if editing_index := view.editing_message {
		if editing_index < entry_ix && !view.is_subagent() {
			primary = te_wrapped('div', 'entry-overlay-${entry_ix}', {
				'position': 'relative'
			}, [primary, UiElement{
				kind:    'div'
				id:      'backdrop-${entry_ix}'
				style:   {
					'position':                  'absolute'
					'inset':                     '0'
					'background':                'panel_background'
					'opacity':                   '0.8'
					'block_mouse_except_scroll': 'true'
				}
				actions: [UiAction{ kind: 'thread_entry.cancel_editing' }]
			}])
		}
	}
	te_bind_entry_actions(mut primary, view.session_id.clone())
	return primary
}

fn te_tool_has_visible_output(call &acpthread.ToolCall, cx &ViewContext) bool {
	for content_ix, content in call.content() {
		match content.kind {
			.content_block {
				if content.block.visible_content(&cx.acp) { return true }
			}
			.diff, .legacy_diff, .terminal, .session_reference { return true }
			.diff_patch {
				if snapshot := cx.thread_entries.patch_previews['${call.id}:${content_ix}'] {
					if snapshot.files.len > 0 { return true }
				}
				if markdown := content.render.fallback {
					if markdown.source() != '' { return true }
				}
			}
			.text, .other {
				if content.markdown_handle.source() != '' { return true }
			}
		}
	}
	return false
}

fn te_should_render_elicitation(elicitation &acpthread.Elicitation) bool {
	return should_render_elicitation(elicitation)
}

pub fn (view &ThreadView) render_elicitation(entry_ix int, elicitation &acpthread.Elicitation, window &Window, cx &ViewContext) UiElement {
	mut node := render_elicitation_card(entry_ix, elicitation, view.agent_display_name.clone(), view.elicitation_form_states[elicitation.id], &ElicitationCardHandlers{ view_id: view.session_id.clone() })
	node.actions = view.elicitation_card_handlers(cx)
	for mut action in node.actions { action.id = elicitation.id.clone() }
	if form := view.elicitation_form_states[elicitation.id] {
		node.style['validating'] = form.validating.str()
		for field, error_text in form.errors {
			node.children << UiElement{ kind: 'form_error', id: field.clone(), text: error_text.clone() }
		}
	}
	node.style['external_renderer'] = 'ElicitationCard'
	return node
}

pub fn (view &ThreadView) elicitation_card_handlers(cx &ViewContext) []UiAction {
	return ['submit_elicitation', 'decline_elicitation', 'cancel_elicitation', 'dismiss_url_elicitation',
		'open_url', 'elicitation_boolean', 'elicitation_single_select', 'elicitation_multi_select'].map(UiAction{
		kind:    'thread_entry.' + it
		payload: {
			'session_id': view.session_id.clone()
		}
	})
}

pub fn ThreadView.render_feedback_feedback_editor(editor &MessageEditor, cx &ViewContext) UiElement {
	return UiElement{
		kind:     'row'
		id:       'feedback-editor'
		style:    {
			'key_context':   'AgentFeedbackMessageEditor'
			'padding':       '2'
			'margin_bottom': '2'
			'margin_x':      '5'
			'gap':           '1'
			'rounded':       'md'
			'border':        '1'
			'background':    'editor_background'
		}
		children: [
			UiElement{
				kind:  'editor'
				id:    editor.focus_handle.clone()
				style: {
					'width': 'full'
				}
			},
			te_button('dismiss-feedback-message', 'Close', 'dismiss_feedback', {}, false),
			te_button('submit-feedback-message', 'Return', 'submit_feedback', {}, false),
		]
		actions:  [
			UiAction{ kind: 'thread_entry.dismiss_feedback', value: 'menu::Cancel' },
			UiAction{ kind: 'thread_entry.submit_feedback', value: 'menu::Confirm' },
		]
	}
}

pub fn ThreadView.entry_is_finalized_turn_end(entries &[]acpthread.AgentThreadEntry, entry_ix int) ?bool {
	if entry_ix < 0 || entry_ix >= entries.len || entries[entry_ix].kind != .assistant_message {
		return false
	}
	for entry in entries[entry_ix + 1..] {
		match entry.kind {
			.user_message { return true }
			.assistant_message, .tool_call { return false }
			else {}
		}
	}
	return none
}

pub fn (view &ThreadView) render_thread_controls(session &acpthread.AcpThread, entry_ix int, position ThreadControlsPosition, cx &ViewContext) UiElement {
	bottom := position.kind == .thread_bottom || position.is_thread_bottom
	if bottom && (session.status() == .generating || session.is_waiting_for_confirmation() || view.has_pending_request_elicitation(cx)) {
		return UiElement{ kind: 'empty' }
	}
	mut children := []UiElement{}
	if bottom && cx.thread_entries.show_turn_stats {
		if duration := view.turn_fields.last_turn_duration {
			if duration > stopwatch_threshold_ms {
				if tokens := view.turn_fields.last_turn_tokens {
					if tokens > token_threshold {
						children << te_label('${te_tokens(tokens)} tokens')
						children << te_label('•')
					}
				}
				children << te_label(te_duration(duration))
				children << te_label('•')
			}
		}
	}
	if bottom && view.is_subagent() && view.is_thread_feedback_enabled(cx) {
		for rating in ['positive', 'negative'] {
			selected := if feedback := view.thread_feedback.feedback {
				feedback.str() == rating
			} else {
				false
			}
			mut button := te_button('feedback-${rating}', if rating == 'positive' {
				'thumbs_up'
			} else {
				'thumbs_down'
			}, 'feedback', {
				'rating': rating.clone()
			}, false)
			button.style['color'] = if selected { 'accent' } else { 'muted' }
			button.tooltip = if selected {
				if rating == 'positive' {
					'Thanks for your feedback!'
				} else {
					'We appreciate your feedback and will use it to improve in the future.'
				}
			} else {
				'Rating the thread sends all of your current conversation to the Zed team.'
			}
			children << button
		}
	}
	if copy_index := ThreadView.agent_message_copy_index(&session.entries, entry_ix, cx) {
		children << te_button('copy_agent_response-${entry_ix}', 'Copy This Agent Response', 'copy_response', {
			'entry':      copy_index.str()
			'session_id': session.session_id()
		}, false)
	}
	children << te_button('scroll_to_recent_user_prompt-${entry_ix}', 'Scroll to User Message', 'scroll_user', {
		'entry': if index := position.user_message_index { index.str() } else { '' }
	}, false)
	if bottom {
		children << te_button('scroll_to_top-${entry_ix}', 'Scroll to Top', 'scroll_top', {}, false)
	}
	return te_wrapped('row', 'thread-controls-${entry_ix}', {
		'width':         'full'
		'padding_y':     '1.5'
		'padding_x':     '4'
		'justify':       'end'
		'opacity':       '0.4'
		'hover_opacity': '1'
	}, children)
}

pub fn (view &ThreadView) is_thread_feedback_enabled(cx &ViewContext) bool {
	if enabled := cx.thread_entries.organization_feedback_enabled {
		if !enabled { return false }
	}
	return cx.thread_entries.feedback_enabled && cx.thread_entries.telemetry_sessions[view.session_id]
}

pub fn (view &ThreadView) available_local_commands(cx &ViewContext) []string {
	if view.is_thread_feedback_enabled(cx) { return ['thumbs_up', 'thumbs_down'] }
	return []string{}
}

pub fn (mut view ThreadView) sync_local_commands(mut cx ViewContext) {
	view.entry_state.local_commands = view.available_local_commands(cx)
	view.operation('message_editor.set_local_commands', {
		'commands': view.entry_state.local_commands.join(',')
	}, mut cx)
}

pub fn (view &ThreadView) render_request_elicitations(cx &ViewContext) []UiElement {
	parent := cx.thread_runtime.parents[view.server_view_id] or { return []UiElement{} }
	connection := parent.request_elicitation_connection() or { return []UiElement{} }
	return parent.render_request_elicitations(connection, view.server_view_id.clone(), cx)
}

pub fn (view &ThreadView) render_generating(confirmation bool, cx &ViewContext) UiElement {
	mut elapsed := ?string(none)
	if cx.thread_entries.show_turn_stats {
		if started := view.turn_fields.turn_started_at {
			if cx.now_ms - started > stopwatch_threshold_ms {
				elapsed = te_duration(cx.now_ms - started)
			}
		}
	}
	blocked := !confirmation && view.is_blocked_on_terminal_command(cx)
	waiting := confirmation || view.thread.has_in_progress_tool_calls()
	mut children := []UiElement{}
	if confirmation {
		children << te_wrapped('row','',{'width':'8','justify':'center'},[te_retained_generating_spinner(.sand)])
		children << UiElement{
			kind:  'loading_label'
			text:  'Awaiting Confirmation'
			style: {
				'min_width':   '8rem'
				'size':        'small'
				'color':       'muted'
				'single_line': 'true'
			}
		}
	} else if !blocked {
		children << te_wrapped('row','',{'width':'8','justify':'center'},[te_retained_generating_spinner(.dots)])
	}
	if value := elapsed {
		children << te_label(value)
		if tokens := view.turn_fields.turn_tokens {
			if tokens > token_threshold {
				children << te_node('row', '', '', [
					te_icon(if waiting { 'arrow_up' } else { 'arrow_down' }, 'muted'),
					te_label('${te_tokens(tokens)} tokens'),
				])
			}
		}
	}
	return te_wrapped('row', 'generating-spinner', {
		'padding_y':    '2'
		'padding_x_px': '22'
		'gap':          '2'
	}, children)
}

pub fn (view &ThreadView) render_message_content(entry_ix int, chunk_ix int, content &acpthread.MessageContent, window &Window, cx &ViewContext) UiElement {
	mut children := []UiElement{}
	for block_ix, block in content.blocks() {
		if !block.visible_content(&cx.acp) { continue }
		body := view.render_output_content_block(entry_ix, block_ix, &block, none, false, window, cx)
		children << UiElement{
			kind:     'div'
			id:       'message-content-block-${block_ix}'
			style:    {
				'debug_selector': 'message-content-${entry_ix}-${chunk_ix}-${block_ix}'
			}
			children: [view.render_message_context_menu(entry_ix, block.markdown(), body, cx)]
		}
	}
	return te_wrapped('column', '', {
		'width': 'full'
		'gap':   '3'
	}, children)
}

pub fn (view &ThreadView) render_thinking_block(entry_ix int, chunk_ix int, chunk &acpthread.MessageContent, window &Window, cx &ViewContext) UiElement {
	key := te_key(entry_ix, chunk_ix)
	state := view.entry_view_state.thinking_block_state(key.clone(), cx.thread_entries.thinking_display)
	auto_scroll := view.entry_view_state.auto_expanded_thought == ?string(key)
	mut header := UiElement{
		kind:     'row'
		id:       'thinking-block-header-${entry_ix}'
		style:    {
			'group':     'inner-card-header'
			'height_px': (cx.thread_entries.line_height - 2).str()
			'gap':       '1.5'
			'justify':   'between'
		}
		children: [te_icon('tool_think', 'muted'), te_label('Thinking'),
			te_icon(if state.open { 'chevron_up' } else { 'chevron_down' }, 'muted')]
		actions:  [UiAction{
			kind:    'thread_entry.toggle_thought'
			payload: {
				'entry': entry_ix.str()
				'chunk': chunk_ix.str()
			}
		}]
	}
	header = view.render_message_context_menu(entry_ix, none, header, cx)
	mut children := [header]
	if state.open {
		mut style := {
			'margin_left':      '1.5'
			'padding_left':     '3.5'
			'border_left':      '1'
			'border_color':     view.tool_card_border_color(cx)
			'overflow':         'hidden'
			'scroll_to_bottom': auto_scroll.str()
		}
		if state.constrained {
			style['max_height'] = '64'
			style['gradient_overlay'] = 'panel_background@0.8:0,panel_background@0:0.1,180deg'
		}
		if entry := view.entry_view_state.entries[entry_ix] {
			if handle := entry.thought_scroll_handles[chunk_ix] {
				style['scroll_handle'] = handle.clone()
			}
		}
		children << te_wrapped('div', 'thinking-content-${chunk_ix}', style, [view.render_message_content(entry_ix, chunk_ix, chunk, window, cx)])
	}
	return te_wrapped('column', 'thinking-block-${chunk_ix}', {
		'gap': '1'
	}, children)
}

pub fn (view &ThreadView) render_message_context_menu(entry_ix int, markdown ?&acpthread.Markdown, message_body UiElement, cx &ViewContext) UiElement {
	mut items := []UiElement{}
	if document := markdown {
		if context := cx.thread_entries.markdown_contexts[document.id.str()] {
			if link := context.link {
				items << te_button('copy-link', 'Copy Link', 'clipboard', {
					'text': link.clone()
				}, false)
				items << UiElement{ kind: 'separator' }
			}
			if text := context.selected_text {
				items << te_button('copy', 'Copy', 'clipboard', {
					'text':   text.clone()
					'action': 'markdown::Copy'
				}, false)
			}
			if text := context.selected_markdown {
				items << te_button('copy-markdown', 'Copy as Markdown', 'clipboard', {
					'text':   text.clone()
					'action': 'markdown::CopyAsMarkdown'
				}, false)
			}
		}
	}
	items << te_button('copy-this-response', 'Copy This Agent Response', 'copy_response', {
		'entry': entry_ix.str()
	}, false)
	items << UiElement{ kind: 'separator' }
	at_top := (view.list_state.scroll_position or { acpthread.ListOffset{} }).item_ix == 0
	items << te_button('scroll-thread', if at_top { 'Scroll to Bottom' } else { 'Scroll to Top' }, if at_top {
		'scroll_end'
	} else {
		'scroll_top'
	}, {}, false)
	items << te_button('open-thread-markdown', 'Open Thread as Markdown', 'open_markdown', {}, false)
	return UiElement{
		kind:     'right_click_menu'
		id:       'agent_context_menu-${entry_ix}'
		style:    {
			'menu_evaluation': 'on_open'
			'entry':           entry_ix.str()
		}
		children: [message_body, te_node('context_menu', '', '', items)]
	}
}

pub fn ThreadView.agent_message_copy_index(entries &[]acpthread.AgentThreadEntry, entry_index int, cx &ViewContext) ?int {
	if entry_index < 0 || entry_index >= entries.len { return none }
	for index := entry_index; index >= 0; index-- {
		entry := entries[index]
		if entry.kind == .user_message { break }
		if entry.kind == .assistant_message {
			for chunk in entry.assistant.chunks {
				if chunk.message_kind != .thought && chunk.block.visible_content(&cx.acp) {
					return index
				}
			}
		}
	}
	return none
}

pub fn ThreadView.get_agent_message_content(entries &[]acpthread.AgentThreadEntry, entry_index int, cx &ViewContext) ?string {
	if entry_index < 0 || entry_index >= entries.len || entries[entry_index].kind == .user_message {
		return none
	}
	mut start := 0
	mut end := entries.len
	for index := entry_index - 1; index >= 0; index-- {
		if entries[index].kind == .user_message {
			start = index + 1
			break
		}
	}
	for index := entry_index + 1; index < entries.len; index++ {
		if entries[index].kind == .user_message {
			end = index
			break
		}
	}
	mut messages := []string{}
	for entry in entries[start..end] {
		if entry.kind != .assistant_message { continue }
		mut chunks := []string{}
		for chunk in entry.assistant.chunks {
			if chunk.message_kind == .thought { continue }
			text := chunk.block.to_markdown(&cx.acp)
			if text.trim_space() != '' { chunks << text }
		}
		text := chunks.join('\n\n')
		if text != '' { messages << text }
	}
	text := messages.join('\n\n')
	if text == '' { return none }
	return text
}

pub fn (view &ThreadView) is_blocked_on_terminal_command(cx &ViewContext) bool {
	if view.thread.status() != .generating { return false }
	mut terminal_running := false
	for index := view.thread.entries.len - 1; index >= 0; index-- {
		entry := &view.thread.entries[index]
		if entry.kind == .user_message { break }
		if entry.kind == .tool_call && entry.tool_call.status() in [.in_progress, .pending] {
			if entry.tool_call.kind() == .execute { terminal_running = true } else { return false }
		}
	}
	return terminal_running
}

// GeneratingSpinnerElement renders lazily in the current host window. The
// retained view IDs match its implementation, preserving animation state.
fn te_retained_generating_spinner(variant GeneratingSpinnerVariant) UiElement {
 id := match variant {.dots {'generating-spinner-view'} .sand {'confirmation-spinner-view'} .other {'spinner-view'}}
 return UiElement{kind:'retained_view',id:id,style:{'window_scope':'current'},children:[GeneratingSpinner.new(variant).render()]}
}
