// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

pub fn (view &ThreadView) render_session_message(entry_ix int, message &acpthread.SessionMessage, window &Window, cx &ViewContext) UiElement {
	side := message.side(view.thread.session_id())
	icon := if side.kind == .outgoing { 'send' } else { 'envelope' }
	direction := match side.kind {
		.outgoing { 'To' }
		.incoming { 'From' }
		.unknown { 'Message between sessions' }
	}
	mut heading := [te_icon(icon, 'muted'), te_label(direction)]
	if id := side.participant {
		if label := view.session_participant_label(id.clone(), cx) {
			mut button := te_button('session-message-participant-${entry_ix}', label, 'session_participant', {
				'entry_ix':   entry_ix.str()
				'session_id': id
			}, false)
			button.tooltip = 'Open Session'
			heading << button
		} else {
			heading << te_label('Unavailable Session')
		}
	}
	return te_wrapped('column', 'session-message-${entry_ix}', {
		'padding_x': '20'
		'padding_y': '6'
		'width':     'full'
		'gap':       '6'
		'font':      'ui'
	}, [te_wrapped('row', '', {
		'gap': '6'
	}, heading), te_wrapped('column', '', {
		'padding_left': '12'
		'border_left':  '2'
		'border_color': 'border'
	}, [view.render_message_content(entry_ix, 0, &message.content, window, cx)])])
}

pub fn (mut view ThreadView) open_session_message_participant(entry_ix int, session_id string, mut window Window, mut cx ViewContext) {
	if view.server_view_id == '' { return }
	mut linked := ?int(none)
	if other := cx.thread_entries.thread_views[session_id] {
		if entry_ix >= 0 && entry_ix < view.thread.entries.len {
			entry := &view.thread.entries[entry_ix]
			if entry.kind == .session_message {
				linked = other.thread.linked_session_message(&entry.session, view.thread.session_id())
			}
		}
	}
	view.dispatch_parent_thread_action('navigate_thread', {
		'session_id': session_id.clone()
		'window':     window.id.clone()
	}, mut window, mut cx)
	if index := linked {
		if mut participant := cx.thread_entries.thread_views[session_id] {
			participant.scroll_to_entry(index, mut cx)
		}
	}
}

pub fn (view &ThreadView) session_participant_label(session_id string, cx &ViewContext) ?string {
	session := view.conversation.thread(session_id) or { return none }
	if session.parent_session_id() == none { return 'Main Agent' }
	return subagent_label(session)
}

pub fn (view &ThreadView) render_collapsible_command(group string, is_preview bool, command &acpthread.Markdown, window &Window, cx &ViewContext) UiElement {
	source := command.source()
	text := if source.starts_with('```\n') && source.ends_with('\n```') {
		source[4..source.len - 4]
	} else {
		source
	}
	mut children := []UiElement{}
	if is_preview {
		children << te_wrapped('row', '', {
			'height': '24'
		}, [te_label('Run Command')])
	}
	mut markdown := view.render_markdown(command, MarkdownStyle{ font: 'agent_buffer', font_size: 12 }, cx)
	markdown.style['line_height'] = '17'
	markdown.style['height_is_multiple_of_line_height'] = 'true'
	markdown.style['code_block_overflow_x_scroll'] = 'false'
	markdown.style['code_copy_button'] = 'hidden'
	markdown.style['code_wrap_button'] = 'hidden'
	markdown.style['code_border'] = 'false'
	children << markdown
	mut copy_button := te_button('${group}-copy-command', '', 'copy_text', {
		'text': text
	}, false)
	copy_button.tooltip = 'Copy Command'
	copy_button.style['visible_on_hover'] = group.clone()
	copy_button.style['position'] = 'absolute top:4 right:4'
	copy_button.style['icon'] = 'copy'
	children << copy_button
	return te_wrapped('column', group, {
		'position':    'relative'
		'padding':     '6'
		'padding_top': if is_preview { '4' } else { '6' }
	}, children)
}

pub fn (view &ThreadView) render_tool_call_content(session_id string, entry_ix int, content &acpthread.ToolCallContent, context_ix int, tool_call &acpthread.ToolCall, card_layout bool, has_failed bool, focus_handle string, window &Window, cx &ViewContext) UiElement {
	match content.kind {
		.text, .other {
			return view.render_markdown_output(content.markdown_handle, entry_ix, context_ix, tool_call, card_layout, window, cx)
		}
		.content_block {
			return view.render_output_content_block(entry_ix, context_ix, &content.block, tool_call, card_layout, window, cx)
		}
		.diff, .legacy_diff {
			return view.render_diff_editor(entry_ix, content.diff, tool_call, has_failed, cx)
		}
		.terminal {
			return view.render_terminal_tool_call(session_id, entry_ix, content.terminal, tool_call, focus_handle, .standalone, window, cx)
		}
		.session_reference {
			return view.render_tool_call_session_reference(entry_ix, context_ix, &content.reference, cx)
		}
		.diff_patch {
			key := '${tool_call.id}:${context_ix}'
			preview := cx.thread_entries.patch_previews[key] or { PatchRenderSnapshot{ fallback: content.render.fallback } }
			mut children := []UiElement{}
			for file in preview.files {
				if file.change_index < 0 || file.change_index >= content.patch_source.changes.len {
					continue
				}
				change := &content.patch_source.changes[file.change_index]
				mut rows := [te_label(acpthread.diff_change_label(change))]
				if file.hunks.len == 0 { rows << te_label('No text preview available') }
				for hunk in file.hunks {
					mut hunks := [te_label(hunk.header.clone())]
					if entry := view.entry_view_state.entries[entry_ix] {
						if editor := entry.patch_editors[hunk.buffer_id] {
							hunks << UiElement{ kind: 'editor', id: editor }
						}
					}
					rows << te_node('column', '', '', hunks)
				}
				children << te_wrapped('column', '', {
					'gap':          '4'
					'padding':      '8'
					'border_top':   (context_ix > 0).str()
					'border_color': view.tool_card_border_color(cx)
				}, rows)
			}
			if preview.files.len == 0 && preview.fallback == none {
				children << te_wrapped('column', '', {
					'padding': '8'
				}, [te_label('No text preview available')])
			}
			if markdown := preview.fallback {
				children << view.render_markdown_output(markdown, entry_ix, context_ix, tool_call, card_layout, window, cx)
			}
			return te_node('column', '', '', children)
		}
	}
}

pub fn (view &ThreadView) render_tool_call_session_reference(entry_ix int, context_ix int, reference &acpthread.AcpSessionReference, cx &ViewContext) UiElement {
	mut participant := te_label('Unavailable Session')
	if label := view.session_participant_label(reference.session_id, cx) {
		participant = te_button('tool-call-session-reference-${entry_ix}-${context_ix}', label, 'navigate_session', {
			'session_id': reference.session_id.clone()
		}, false)
		participant.tooltip = 'Open Session'
	}
	return te_wrapped('row', '', {
		'padding_x': '8'
		'padding_y': '4'
		'gap':       '6'
	}, [te_icon('forward_arrow', 'muted'), participant])
}

pub fn (view &ThreadView) render_output_content_block(entry_ix int, context_ix int, content &acpthread.ContentBlock, tool_call ?&acpthread.ToolCall, card_layout bool, window &Window, cx &ViewContext) UiElement {
	if markdown := content.markdown() {
		if call := tool_call {
			return view.render_markdown_output(markdown, entry_ix, context_ix, call, card_layout, window, cx)
		}
		return view.render_markdown(markdown, themed_markdown_style(window, cx), cx)
	}
	if embedded := content.embedded_resource() {
		if tool_call != none {
			return view.render_embedded_resource_output(&embedded.resource, context_ix, card_layout, cx)
		}
		return view.render_embedded_resource_label(&embedded.resource)
	}
	if link := content.resource_link() { return view.render_resource_link(&link, cx) }
	if image := content.image() {
		mut location := ?acpthread.ToolCallLocation(none)
		if call := tool_call {
			if call.locations.len > 0 { location = call.locations[0].clone() }
		}
		return view.render_image_output(entry_ix, image, location, card_layout, cx)
	}
	return UiElement{ kind: 'empty' }
}

fn (view &ThreadView) te_output_style(context_ix int, card_layout bool, cx &ViewContext) map[string]string {
	if card_layout {
		return {
			'padding':      '8'
			'border_top':   (context_ix > 0).str()
			'border_color': view.tool_card_border_color(cx)
		}
	}
	return {
		'margin_left_rem': '0.4'
		'padding_x':       '14'
		'border_left':     '1'
		'border_color':    view.tool_card_border_color(cx)
	}
}

pub fn (view &ThreadView) render_embedded_resource_output(resource &acpthread.AcpEmbeddedResource, context_ix int, card_layout bool, cx &ViewContext) UiElement {
	mut style := view.te_output_style(context_ix, card_layout, cx)
	style['gap'] = '4'
	return te_wrapped('column', '', style, [view.render_embedded_resource_label(resource)])
}

pub fn (view &ThreadView) render_embedded_resource_label(resource &acpthread.AcpEmbeddedResource) UiElement {
	uri := match resource.kind {
		.blob { resource.blob.uri.clone() }
		.text { resource.text.uri.clone() }
		else { '' }
	}
	if uri == '' { return UiElement{ kind: 'empty' } }
	mut result := te_label(uri)
	result.style['size'] = 'xsmall'
	return result
}

pub fn (view &ThreadView) render_resource_link(resource_link &acpthread.AcpResourceLink, cx &ViewContext) UiElement {
	if !view.core.project_available { return UiElement{ kind: 'empty' } }
	uri := resource_link.uri.clone()
	is_file := uri.starts_with('file://')
	mut label := uri.clone()
	if is_file {
		remainder := uri[7..]
		path := remainder.all_before('#')
		path_label := cx.thread_entries.file_labels[path] or { path }
		label = if remainder.contains('#') {
			'${path_label}#${remainder.all_after('#')}'
		} else {
			path_label
		}
	}
	mut button := te_button('item-${uri}', label, 'open_link', {
		'url':       uri
		'workspace': view.workspace.clone()
	}, false)
	button.style['truncate'] = 'true'
	button.style['color'] = 'muted'
	if !is_file { button.children << te_icon('arrow_up_right', 'muted') }
	return te_wrapped('column', '', {
		'margin_left_rem': '0.4'
		'padding_left':    '10'
		'border_left':     '1'
		'border_color':    view.tool_card_border_color(cx)
		'overflow':        'hidden'
	}, [button])
}

pub fn (view &ThreadView) render_diff_editor(entry_ix int, diff &acpthread.Diff, tool_call &acpthread.ToolCall, has_failed bool, cx &ViewContext) UiElement {
	mut editor := ?DiffEditorSnapshot(none)
	if entry := view.entry_view_state.entries[entry_ix] {
		if candidate := entry.diff_editors[diff.path] {
			if candidate.has_revealed_range { editor = candidate }
		}
	}
	show_top_border := !has_failed || editor != none
	mut child := UiElement{ kind: 'empty' }
	if existing := editor {
		child = UiElement{ kind: 'editor', id: existing.editor_id.clone() }
	} else if tool_call.status() in [.in_progress, .pending] && view.as_native_connection(cx) != none {
		child = view.render_diff_loading(cx)
	}
	return te_wrapped('column', '', {
		'height':       'full'
		'border_top':   show_top_border.str()
		'border_style': if has_failed { 'dashed' } else { 'solid' }
		'border_color': view.tool_card_border_color(cx)
	}, [child])
}

pub fn (view &ThreadView) render_markdown_output(markdown &acpthread.Markdown, entry_ix int, context_ix int, tool_call &acpthread.ToolCall, card_layout bool, window &Window, cx &ViewContext) UiElement {
	style := themed_markdown_style(window, cx)
	output := view.render_numbered_read_file_output(markdown, entry_ix, context_ix, tool_call, style.clone(), cx) or { view.render_markdown(markdown, style, cx) }
	mut container := view.te_output_style(context_ix, card_layout, cx)
	container['gap'] = '8'
	container['text_size'] = 'xsmall'
	container['text_color'] = 'muted'
	return te_wrapped('column', '', container, [output])
}

pub fn (view &ThreadView) render_numbered_read_file_output(markdown &acpthread.Markdown, entry_ix int, context_ix int, tool_call &acpthread.ToolCall, markdown_style MarkdownStyle, cx &ViewContext) ?UiElement {
	if tool_call.tool_name != ?string('read_file') { return none }
	parsed := parse_cat_numbered_markdown_code_block(markdown.source()) or { return none }
	mut language := ?string(none)
	if parsed_language := cx.thread_runtime.markdown_languages[markdown.id] {
		language = parsed_language.clone()
	}
	mut output := render_cat_numbered_code_block(parsed, language, markdown_style, 'copy-read-file-output-${entry_ix}-${context_ix}', cx)
	output.markdown = markdown
	output.actions << UiAction{
		kind:    'thread_entry.ensure_markdown_parsed'
		id:      markdown.id.str()
		payload: {
			'on': 'render'
		}
	}
	return output
}

pub fn (view &ThreadView) render_image_output(entry_ix int, image acpthread.ImageView, location ?acpthread.ToolCallLocation, card_layout bool, cx &ViewContext) UiElement {
	mut children := []UiElement{}
	if location != none {
		children << te_wrapped('row', '', {
			'width':   'full'
			'justify': 'end'
		}, [te_button('go-to-file-${entry_ix}', 'Go to File', 'open_tool_location', {
			'entry_ix':    entry_ix.str()
			'location_ix': '0'
		}, false)])
	}
	children << UiElement{
		kind:  'image'
		image: image
		style: {
			'max_width':  '384'
			'max_height': '384'
			'object_fit': 'scale_down'
		}
	}
	mut style := if card_layout { map[string]string{} } else { view.te_output_style(0, false, cx) }
	style['gap'] = '8'
	return te_wrapped('column', 'agent-output-image', style, children)
}
