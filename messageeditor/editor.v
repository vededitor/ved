// SPDX-License-Identifier: GPL-3.0-or-later
module messageeditor

pub fn MessageEditor.new(identity NativeHandle, workspace WeakHandle, project WeakHandle, thread_store []NativeHandle, capabilities SharedSessionCapabilities, agent_id string, placeholder string, mode EditorMode, host Host) MessageEditor {
	mut registry := []NativeHandle{}
	if strong := project.upgrade() {
		mut reply := host.call(NativeRequest{ op: .project_language_registry, handles: [strong.clone()] }) or { panic(err) }
		for reply.handles.len > 0 { registry << reply.handles.pop_left() }
	}
	mut created := host.call(NativeRequest{ op: .new_editor, config: EditorConfig{ placeholder: placeholder, mode: mode, addon: MessageEditorAddon.new() } }) or { panic(err) }
	editor := take_handle(mut created)
	if registry.len > 0 {
		host.effect(NativeRequest{
			op:      .set_language_registry
			handles: [
				editor.clone(),
				registry[0].clone(),
			]
		})
	}
	mut made_mentions := host.call(NativeRequest{ op: .new_mention_set, weak_handles: [project.clone()], handles: thread_store.clone() }) or { panic(err) }
	mention_set := take_handle(mut made_mentions)
	locals := new_local_commands()
	delegate := MessageEditorCompletionDelegate{ session_capabilities: capabilities.clone(), has_thread_store: thread_store.len > 0, message_editor: identity.downgrade(), local_commands: locals.clone(), host: host.clone() }
	host.effect(NativeRequest{
		op:           .install_completion_provider
		handles:      [
			editor.clone(),
			mention_set.clone(),
		]
		weak_handles: [workspace.clone()]
		completion:   [delegate]
	})
	// Native callbacks dispatch to focus_event and handle_editor_event below.
	// Detached focus listeners remain owned by their native focus subscriptions.
	host.effect(NativeRequest{ op: .subscribe_focus_in, handles: [editor.clone(), identity.clone()], boolean: true })
	host.effect(NativeRequest{ op: .subscribe_focus_out, handles: [editor.clone(), identity.clone()], boolean: true })
	mut subscribed := host.call(NativeRequest{
		op:      .subscribe_editor
		handles: [
			editor.clone(),
			identity.clone(),
		]
	}) or { panic(err) }
	if registry.len > 0 {
		host.detach(BackgroundTask{ kind: .markdown, host: host.clone(), editor: [editor.clone()], project: registry })
	}
	return MessageEditor{ identity: identity, editor_handle: editor, mention_set: mention_set, workspace: workspace, session_capabilities: capabilities, local_commands: locals, agent_id: agent_id, thread_store: thread_store, subscriptions: take_handles(mut subscribed), host: host }
}

pub fn custom_context_menu(has_selection bool) []ContextMenuItem {
	return [ContextMenuItem{ label: 'Cut', action: 'Cut' },
		ContextMenuItem{ label: 'Copy', action: 'Copy', disabled: !has_selection },
		ContextMenuItem{ label: 'Paste', action: 'Paste' },
		ContextMenuItem{ label: 'Paste as Plain Text', action: 'PasteRaw' }]
}

pub fn (e &MessageEditor) focus_event(focused bool) {
	e.host.emit(&e.identity, Event{ kind: if focused { .focus } else { .lost_focus } })
}

pub fn (mut e MessageEditor) handle_editor_event(event &EditorEvent) {
	snapshot := e.host.snapshot(&e.editor_handle)
	if event.kind in [.input_handled, .input_ignored] && snapshot.read_only && event.text.len > 0 {
		cursor := newest(&snapshot).head.offset
		e.host.emit(&e.identity, Event{ kind: .input_attempted, attempt: InputAttempt{ text: event.text.clone() }, cursor_offset: cursor })
	}
	if event.kind == .edited && !snapshot.read_only {
		e.host.emit(&e.identity, Event{ kind: .edited })
		e.host.effect(NativeRequest{
			op:      .remove_invalid_mentions
			handles: [
				e.mention_set.clone(),
				e.editor_handle.clone(),
			]
		})
		mut hints := []Inlay{}
		if hint := e.command_hint(&snapshot) { hints << hint }
		mut remove := []u64{}
		if e.has_hint { remove << u64(0) }
		e.has_hint = hints.len > 0
		e.host.effect(NativeRequest{ op: .splice_inlays, handles: [e.editor_handle.clone()], ids: remove, inlays: hints })
		e.host.notify(&e.identity)
	}
}

pub fn (e &MessageEditor) set_local_commands(commands []LocalCommand) {
	e.local_commands.replace(commands)
}

pub fn (mut e MessageEditor) set_session_capabilities(capabilities SharedSessionCapabilities) {
	e.session_capabilities = capabilities
}

pub fn (e &MessageEditor) command_hint(snapshot &Snapshot) ?Inlay {
	capabilities := e.session_capabilities.snapshot()
	if capabilities.commands.len == 0 { return none }
	parsed := e.host.parse_command(&snapshot.text) or { return none }
	if parsed.has_argument || !parsed.has_command { return none }
	for command in capabilities.commands {
		if command.name != parsed.name { continue }
		if command_input(&command) != .text { return none }
		mut hint := command.hint.clone()
		mut position := parsed.range.end + 1
		if position > snapshot.text.len {
			position = snapshot.text.len
			hint = ' ' + hint
		}
		mut anchored := e.host.call(NativeRequest{ op: .anchor_after, handles: [e.editor_handle.clone()], number: position }) or { return none }
		anchor := take_anchor(mut anchored) or { return none }
		mut converted := e.host.call(NativeRequest{ op: .anchor_to_buffer, handles: [e.editor_handle.clone()], anchor: anchor }) or { return none }
		if take_anchor(mut converted) == none { return none }
		return Inlay{ id: 0, position: position, label: hint }
	}
	return none
}

pub fn (e &MessageEditor) editor() &NativeHandle { return &e.editor_handle }

pub fn (e &MessageEditor) is_empty() bool {
	text := e.text()
	return whitespace_prefix(&text) == text.len
}

pub fn (e &MessageEditor) is_completions_menu_visible() bool {
	return e.host.snapshot(&e.editor_handle).completions_visible
}

pub fn (mut e MessageEditor) clear() {
	e.host.effect(NativeRequest{ op: .clear, handles: [e.editor_handle.clone()] })
	e.clear_mentions()
}

fn (mut e MessageEditor) clear_mentions() {
	reply := e.host.call(NativeRequest{ op: .clear_mentions, handles: [e.mention_set.clone()] }) or { panic(err) }
	mut ids := []u64{}
	for crease in reply.mentions { ids << crease.id }
	e.host.effect(NativeRequest{ op: .remove_creases, handles: [e.editor_handle.clone()], ids: ids })
}

pub fn (mut e MessageEditor) send() {
	if !e.is_empty() {
		e.host.effect(NativeRequest{ op: .clear_inlay_hints, handles: [e.editor_handle.clone()] })
	}
	e.host.emit(&e.identity, Event{ kind: .send })
}

pub fn (mut e MessageEditor) trigger_completion_menu() { e.insert_context_prefix('@') }

pub fn (mut e MessageEditor) insert_context_type(keyword &string) {
	e.insert_context_prefix('@${*keyword}')
}

pub fn (mut e MessageEditor) insert_context_prefix(prefix string) {
	e.host.detach(BackgroundTask{ kind: .prefix, host: e.host.clone(), editor: [e.editor_handle.clone()], text: prefix })
}

pub fn (mut e MessageEditor) chat() { e.send() }

pub fn (mut e MessageEditor) send_immediately() {
	if e.is_empty() { return }
	e.host.effect(NativeRequest{ op: .clear_inlay_hints, handles: [e.editor_handle.clone()] })
	e.host.emit(&e.identity, Event{ kind: .send_immediately })
}

pub fn (mut e MessageEditor) chat_with_follow() {
	if mut workspace := e.workspace.upgrade() {
		e.host.call(NativeRequest{ op: .follow_agent, handles: [workspace.clone()] }) or { e.host.log(err.msg()) }
		workspace.drop()
	}
	e.send()
}

pub fn (mut e MessageEditor) cancel() { e.host.emit(&e.identity, Event{ kind: .cancel }) }

pub fn (mut e MessageEditor) set_read_only(value bool) {
	e.host.effect(NativeRequest{ op: .set_read_only, handles: [e.editor_handle.clone()], boolean: value })
	e.host.notify(&e.editor_handle)
}

pub fn (mut e MessageEditor) set_mode(mode EditorMode) {
	if e.host.snapshot(&e.editor_handle).mode != mode {
		e.host.effect(NativeRequest{ op: .set_mode, handles: [e.editor_handle.clone()], mode: mode })
		e.host.notify(&e.editor_handle)
	}
}

pub fn (e &MessageEditor) text() string { return e.host.snapshot(&e.editor_handle).text }

pub fn (mut e MessageEditor) set_cursor_offset(offset int) {
	snapshot := e.host.snapshot(&e.editor_handle)
	mut clipped := int_min(offset, snapshot.text.len)
	if clipped < 0 { clipped = 0 }
	// Bias::Left rounds a byte inside a UTF-8 code point to its start.
	for clipped > 0 && clipped < snapshot.text.len && snapshot.text[clipped] & 0xc0 == 0x80 {
		clipped--
	}
	e.host.effect(NativeRequest{ op: .select_ranges, handles: [e.editor_handle.clone()], ranges: [Range{ start: clipped, end: clipped }] })
}

pub fn (mut e MessageEditor) insert_text(text &string) {
	if text.len > 0 { e.host.insert(&e.editor_handle, text) }
}

pub fn (mut e MessageEditor) set_placeholder_text(placeholder &string) {
	e.host.effect(NativeRequest{ op: .set_placeholder, handles: [e.editor_handle.clone()], text: placeholder.clone() })
}

pub fn (e &MessageEditor) serialize_selection_with_mentions(expand_empty_to_line bool) ?SerializedSelection {
	snapshot := e.host.snapshot(&e.editor_handle)
	return serialize_snapshot_selection(&snapshot, expand_empty_to_line)
}

pub fn (mut e MessageEditor) copy() {
	serialized := e.serialize_selection_with_mentions(false) or {
		e.host.effect(NativeRequest{ op: .propagate })
		return
	}
	e.host.effect(NativeRequest{ op: .stop_propagation })
	e.host.effect(NativeRequest{ op: .clipboard_write, clipboard: ClipboardItem{ entries: [ClipboardEntry{ kind: .text, text: serialized.text.clone() }] } })
}

pub fn (mut e MessageEditor) cut() {
	serialized := e.serialize_selection_with_mentions(true) or {
		e.host.effect(NativeRequest{ op: .propagate })
		return
	}
	e.host.effect(NativeRequest{ op: .stop_propagation })
	e.host.effect(NativeRequest{ op: .transact_delete, handles: [e.editor_handle.clone()], ranges: serialized.ranges.clone() })
	e.host.effect(NativeRequest{ op: .clipboard_write, clipboard: ClipboardItem{ entries: [ClipboardEntry{ kind: .text, text: serialized.text.clone() }] } })
}

pub fn (mut e MessageEditor) paste_raw() {
	e.host.detach(BackgroundTask{ kind: .paste_raw, host: e.host.clone(), editor: [e.editor_handle.clone()] })
}

pub fn (e &MessageEditor) focus_handle() NativeHandle {
	mut reply := e.host.call(NativeRequest{ op: .focus_handle, handles: [e.editor_handle.clone()] }) or { panic(err) }
	return take_handle(mut reply)
}

pub fn (mut e MessageEditor) render() RenderSpec {
	reply := e.host.call(NativeRequest{ op: .theme }) or { panic(err) }
	return RenderSpec{
		key_context:       'MessageEditor'
		actions:           ['Chat', 'SendImmediately', 'ChatWithFollow', 'Cancel', 'PasteRaw']
		captured_actions:  ['Copy', 'Cut', 'Paste']
		flex_one:          true
		text_style:        reply.style.text_style.clone()
		editor_background: reply.style.editor_background
		local_player:      reply.style.local_player.clone()
		syntax:            reply.style.syntax.clone()
		inlay_hint_style:  reply.style.inlay_hint_style.clone()
		editor:            [e.editor_handle.clone()]
	}
}

pub fn MessageEditorAddon.new() MessageEditorAddon { return MessageEditorAddon{} }

pub fn (a &MessageEditorAddon) to_any() &MessageEditorAddon { return a }

pub fn (mut a MessageEditorAddon) to_any_mut() &MessageEditorAddon { return a }

pub fn (a &MessageEditorAddon) extend_key_context(mut context []string, host &Host) {
	reply := host.call(NativeRequest{ op: .use_modifier_to_send }) or { panic(err) }
	if reply.boolean { context << 'use_modifier_to_send' }
}
