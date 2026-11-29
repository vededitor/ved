// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import acpthread

pub fn (view &ThreadView) render_acp_subagent_card(entry_ix int, card &AcpSubagentCard, window &Window, cx &ViewContext) UiElement {
	mut other := ?&ThreadView(none)
	if candidate := cx.thread_entries.thread_views[card.subagent.session_id()] { other = candidate }
	state := SubagentCardState.from_acp_subagent(card.subagent, card.entries)
	content := view.render_subagent_card(view.thread.session_id(), entry_ix, card.id, &state, other, view.focus_handle, window, cx)
	return te_wrapped('column', 'subagent-card-${entry_ix}', {
		'margin_x': '20'
		'margin_y': '6'
		'gap':      '12'
	}, [content])
}

pub fn (view &ThreadView) render_subagent_tool_call(active_session_id string, entry_ix int, tool_call &acpthread.ToolCall, subagent_session_id ?string, focus_handle string, window &Window, cx &ViewContext) UiElement {
	mut other := ?&ThreadView(none)
	mut session := ?&acpthread.AcpThread(none)
	if id := subagent_session_id {
		if candidate := cx.thread_entries.thread_views[id] {
			other = candidate
			session = candidate.thread
		}
	}
	state := SubagentCardState.for_subagent_tool_call(tool_call, session, cx)
	content := view.render_subagent_card(active_session_id, entry_ix, 'tool-call-${tool_call.id}', &state, other, focus_handle, window, cx)
	return te_wrapped('column', '', {
		'margin_x': '20'
		'margin_y': '6'
		'gap':      '12'
	}, [content])
}

pub fn (view &ThreadView) render_subagent_card(active_session_id string, entry_ix int, card_id string, state &SubagentCardState, subagent_thread_view ?&ThreadView, focus_handle string, window &Window, cx &ViewContext) UiElement {
	mut session_id := ?string(none)
	mut pending := ?PendingToolCall(none)
	mut thread_title := ?string(none)
	mut model_name := ?string(none)
	mut description := ?string(none)
	mut stats := SubagentDiffStats{}
	mut has_entries := false
	if other := subagent_thread_view {
		session_id = other.thread.session_id()
		pending = view.conversation.pending_tool_call(other.thread.session_id(), cx)
		stats = cx.thread_entries.subagent_diff_stats[other.thread.session_id()] or { SubagentDiffStats{} }
		if title := other.thread.title() {
			if title != '' { thread_title = title }
		}
		if other.as_native_thread(cx) != none {
			if name := cx.thread_entries.subagent_models[other.thread.session_id()] {
				model_name = name
			}
		}
		if other.session_capabilities.description_format == 'markdown' {
			if association := other.thread.subagent_association() {
				if text := association.description {
					if text != '' { description = text }
				}
			}
		}
		has_entries = other.thread.entries.len > 0
	}
	expanded := view.is_subagent_card_expanded(card_id, cx)
	running := state.status == .running
	failed := state.status.is_failed_or_canceled()
	has_title := thread_title != none || state.label != none
	dashed := !has_title || failed
	title := state.title(thread_title)
	header_id := 'subagent-header-${entry_ix}'
	mut status_icon := match state.status {
		.running {
			UiElement{
				kind:  'spinner_label'
				style: {
					'size': 'small'
				}
			}
		}
		.canceled { te_icon('circle', 'icon_disabled@0.5') }
		.failed { te_icon('close', 'error') }
		.completed { te_icon('check', 'success') }
		.idle { te_icon('circle', 'muted') }
		.unknown { te_icon('circle_help', 'muted') }
	}
	status_icon.id = 'status-icon-${entry_ix}'
	status_icon.tooltip = match state.status {
		.canceled { 'Subagent Cancelled' }
		.failed { 'Subagent Failed' }
		.idle { 'Subagent idle; outcome unknown' }
		.unknown { 'Subagent Status Unknown' }
		else { '' }
	}
	mut title_children := [
		te_wrapped('row', '', {
			'width':   '16'
			'justify': 'center'
		}, [status_icon]),
		UiElement{
			kind:  'label'
			text:  title.clone()
			style: {
				'font_size': view.tool_name_font_size().str()
				'flex':      '1'
				'truncate':  'true'
			}
		},
	]
	if model := model_name {
		title_children << UiElement{
			kind:  'label'
			text:  '· ${model}'
			style: {
				'font_size': view.tool_name_font_size().str()
				'color':     'muted'
				'truncate':  'true'
			}
		}
	}
	if stats.files > 0 {
		title_children << te_label('— ${stats.files} ${if stats.files == 1 {
			'file'
		} else {
			'files'
		}} changed')
		title_children << UiElement{
			kind:  'diff_stat'
			id:    'subagent-diff-${entry_ix}'
			style: {
				'added':     stats.lines_added.str()
				'removed':   stats.lines_removed.str()
				'font_size': view.tool_name_font_size().str()
			}
		}
	}
	mut title_row := te_wrapped('row', 'subagent-title-${entry_ix}', {
		'padding_x': '4'
		'min_width': '0'
		'size':      'full'
		'gap':       '8'
		'justify':   'between'
		'rounded':   'small'
		'overflow':  'hidden'
	}, title_children)
	if !dashed && pending == none {
		title_row.tooltip = '${title}\n${if expanded {
			'Click to Collapse'
		} else {
			'Click to Preview'
		}}'
	}
	if (has_entries || description != none) && pending == none {
		title_row.style['cursor'] = 'pointer'
		title_row.style['hover_background'] = 'element_hover'
		mut disclosure := te_icon(if expanded { 'chevron_up' } else { 'chevron_down' }, 'muted')
		disclosure.style['visible_on_hover'] = header_id.clone()
		title_row.children << disclosure
		title_row.actions << UiAction{
			kind:    'thread_entry.toggle_subagent_card'
			payload: {
				'card_id':  card_id.clone()
				'entry_ix': entry_ix.str()
			}
		}
	}
	mut header_children := [title_row]
	if state.can_stop {
		if id := session_id {
			mut stop := te_button('stop-subagent-${entry_ix}', '', 'stop_subagent', {
				'session_id': id
			}, false)
			stop.tooltip = 'Stop Subagent'
			stop.style['icon'] = 'stop'
			stop.style['color'] = 'error'
			header_children << stop
		}
	}
	mut children := [te_wrapped('row', header_id, {
		'height':     '32'
		'padding':    '4'
		'width':      'full'
		'justify':    'between'
		'background': if !dashed { view.tool_card_header_bg(cx) } else { 'none' }
	}, header_children)]
	has_description := description != none
	if expanded {
		if text := description {
			children << UiElement{
				kind:  'markdown_label'
				id:    'subagent-description-${entry_ix}'
				text:  text
				style: {
					'padding_x':  '8'
					'padding_y':  '4'
					'font':       'ui_small'
					'text_color': 'muted'
				}
			}
		}
	}
	if other := subagent_thread_view {
		mut payload := {
			'session_id': other.thread.session_id()
		}
		if index := state.fullscreen_entry() { payload['entry_ix'] = index.str() }
		mut fullscreen := te_button('subagent-fullscreen-${entry_ix}', '', 'maximize_subagent', payload, false)
		fullscreen.kind = 'row'
		fullscreen.tooltip = 'Make Subagent Full Screen'
		fullscreen.style['padding_y'] = '4'
		fullscreen.style['width'] = 'full'
		fullscreen.style['justify'] = 'center'
		fullscreen.style['border_top'] = '1'
		fullscreen.style['border_style'] = if failed { 'dashed' } else { 'solid' }
		fullscreen.style['border_color'] = view.tool_card_border_color(cx)
		fullscreen.style['cursor'] = 'pointer'
		fullscreen.style['hover_background'] = 'element_hover'
		fullscreen.children << te_icon('maximize', 'muted')
		if running && pending != none {
			{
				waiting := pending
				if index, call := other.thread.tool_call(waiting.tool_call_id) {
					children << UiElement{
						kind:  'divider'
						style: {
							'direction': 'horizontal'
							'color':     'border'
						}
					}
					children << other.render_any_tool_call(active_session_id, index, call, focus_handle, .embedded, window, cx)
					children << fullscreen
				}
			}
		} else if expanded {
			if has_entries || !has_description {
				children << view.render_subagent_expanded_content(other, card_id, state, window, cx)
			}
			if message := state.error {
				children << UiElement{
					kind:  'callout'
					text:  message
					style: {
						'severity': 'error'
						'icon':     'x_circle'
					}
				}
			}
			children << fullscreen
		}
	}
	return te_wrapped('column', '', {
		'width':        'full'
		'rounded':      'medium'
		'border':       '1'
		'border_style': if dashed { 'dashed' } else { 'solid' }
		'border_color': view.tool_card_border_color(cx)
		'overflow':     'hidden'
	}, children)
}

pub fn (view &ThreadView) is_subagent_card_expanded(card_id string, cx &ViewContext) bool {
	if card_id.starts_with('tool-call-') {
		return view.entry_view_state.is_tool_call_expanded(card_id[10..])
	}
	if card_id.starts_with('session-message-') {
		return view.entry_view_state.expanded_session_messages[card_id[16..]]
	}
	return false
}

pub fn (mut view ThreadView) toggle_subagent_card_expansion(card_id string, mut cx ViewContext) bool {
	if card_id.starts_with('tool-call-') {
		view.entry_view_state.toggle_tool_call_expansion(card_id[10..])
	} else if card_id.starts_with('session-message-') {
		id := card_id[16..]
		view.entry_view_state.expanded_session_messages[id.clone()] = !view.entry_view_state.expanded_session_messages[id]
	}
	return view.is_subagent_card_expanded(card_id, cx)
}

pub fn (view &ThreadView) render_subagent_expanded_content(thread_view &ThreadView, card_id string, state &SubagentCardState, window &Window, cx &ViewContext) UiElement {
	session_id := thread_view.thread.session_id()
	total := thread_view.thread.entries.len
	range := state.preview_range(total, 8)
	mut entries := []UiElement{}
	if range.start >= 0 && range.end >= range.start && range.end <= total {
		for index := range.start; index < range.end; index++ {
			entries << thread_view.render_entry(index, total, &thread_view.thread.entries[index], window, cx)
		}
	}
	scroll_handle := view.entry_state.subagent_scroll_handles[session_id] or { 'subagent-scroll-${session_id}' }
	mut content := te_wrapped('column', 'subagent-entries-${session_id}-${card_id}', {
		'padding_bottom': '4'
		'min_height':     '0'
		'scroll_handle':  scroll_handle
		'scroll_to':      'bottom'
	}, entries)
	content.actions << UiAction{
		kind:    'thread_entry.subagent_scroll_bottom'
		payload: {
			'session_id': session_id.clone()
			'on':         'render'
		}
	}
	overlay := UiElement{
		kind:  'gradient'
		style: {
			'position':                  'absolute inset:0'
			'size':                      'full'
			'angle':                     '180'
			'color':                     'editor_background'
			'stops':                     '0:0.5,0.1:0'
			'block_mouse_except_scroll': 'true'
		}
	}
	return te_wrapped('column', '', {
		'width':        'full'
		'border_top':   '1'
		'border_style': if state.status.is_failed_or_canceled() { 'dashed' } else { 'solid' }
		'border_color': view.tool_card_border_color(cx)
		'overflow':     'hidden'
		'height':       '224'
	}, [content, overlay])
}
