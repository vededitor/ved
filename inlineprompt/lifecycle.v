// SPDX-License-Identifier: GPL-3.0-or-later
module inlineprompt

import sync.arc

pub fn new_buffer(id InlineAssistId, margins arc.Arc[inlineprompt.MarginCell], history []string, prompt_buffer arc.Arc[inlineprompt.Resource], codegen arc.Arc[inlineprompt.Resource], session_id string, fs arc.Arc[inlineprompt.Resource], thread_store arc.Arc[inlineprompt.Resource], project arc.Weak[inlineprompt.Resource], workspace arc.Weak[inlineprompt.Resource], window &Window, host &Host) PromptEditor {
	mode := PromptEditorMode{ kind: .buffer, buffer_id: id, codegen: codegen, margins: [margins] }
	return new_prompt(mode, history, prompt_buffer, session_id, fs, thread_store, project, workspace, window, host)
}

pub fn new_terminal(id TerminalInlineAssistId, history []string, prompt_buffer arc.Arc[inlineprompt.Resource], codegen arc.Arc[inlineprompt.Resource], session_id string, fs arc.Arc[inlineprompt.Resource], thread_store arc.Arc[inlineprompt.Resource], project arc.Weak[inlineprompt.Resource], workspace arc.Weak[inlineprompt.Resource], window &Window, host &Host) PromptEditor {
	mode := PromptEditorMode{ kind: .terminal, terminal_id: id, codegen: codegen, height_in_lines: 1 }
	return new_prompt(mode, history, prompt_buffer, session_id, fs, thread_store, project, workspace, window, host)
}

fn new_prompt(mode PromptEditorMode, history []string, prompt_buffer arc.Arc[inlineprompt.Resource], session_id string, fs arc.Arc[inlineprompt.Resource], thread_store arc.Arc[inlineprompt.Resource], project arc.Weak[inlineprompt.Resource], workspace arc.Weak[inlineprompt.Resource], window &Window, host &Host) PromptEditor {
	subscription := host.observe_codegen(mode.codegen.get(), mode.kind)
	// Since the prompt editors for all inline assistants are linked,
	// always show the cursor (even when it isn't focused) because
	// typing in one will make what you typed appear in all of them.
	editor := host.new_editor(EditorConfig{ prompt_buffer: [prompt_buffer], show_cursor_when_unfocused: mode.kind == .buffer, placeholder: placeholder_text(&mode, window, host), context_menu_override: true }, window)
	mentions := host.new_mentions(project, thread_store)
	focus := host.editor_focus(editor.get())
	selector := inline_assistant_model_selector(fs, focus, window, host)
	mut view := PromptEditor{ owner: host.new_owner(), editor: editor, mention_set: mentions, workspace: workspace, model_selector: selector, mode: mode, prompt_history: history, codegen_subscription: subscription, session: SessionState{ session_id: session_id, completion: CompletionState{ kind: .pending } } }
	if view.mode.kind == .terminal { view.count_lines(host) }
	view.assign_completion_provider(host)
	view.subscribe_to_editor(window, host)
	return view
}

pub fn inline_assistant_model_selector(fs arc.Arc[inlineprompt.Resource], focus arc.Arc[inlineprompt.Resource], window &Window, host &Host) arc.Arc[inlineprompt.Resource] {
	picker := host.new_model_picker(ModelCallbacks{ fs: fs }, focus, true, window)
	return host.new_model_selector(picker)
}

pub fn (_ &ModelCallbacks) current_model(host &Host) []Model {
	registry := host.model_registry()
	model := registry.inline_model.clone()
	drop_owned(registry)
	return model
}

pub fn (callbacks &ModelCallbacks) select_model(model &Model, host &Host) {
	host.set_model_settings(callbacks.fs.clone(), ModelSettingsEdit{ provider: model.provider_id.clone(), model: model.model_id.clone() })
}

pub fn (callbacks &ModelCallbacks) favorite_model(model &Model, favorite bool, host &Host) {
	host.toggle_favorite(model, favorite, callbacks.fs.clone())
}

pub fn (edit &ModelSettingsEdit) apply(mut settings SettingsFile) {
	if settings.agent.len == 0 { settings.agent << AgentModelSettings{} }
	settings.agent[0].inline_assistant_model = [SelectedModel{ provider: edit.provider.clone(), model: edit.model.clone() }]
}

pub fn (view &PromptEditor) focus_handle(host &Host) arc.Arc[inlineprompt.Resource] {
	return host.editor_focus(view.editor.get())
}

// The native read snapshot is the borrowed App/Entity read scope for this call.
pub fn (view &PromptEditor) codegen_status['a](snapshot &'a CodegenSnapshot) &'a CodegenStatus {
	assert snapshot.kind == view.mode.kind
	return &snapshot.status
}

pub fn (mut view PromptEditor) subscribe_to_editor(window &Window, host &Host) {
	view.editor_subscriptions = []Resource{}
	view.editor_subscriptions << host.subscribe_editor(view.editor.get(), window)
}

pub fn (view &PromptEditor) assign_completion_provider(host &Host) {
	host.set_completion_provider(view.editor.get(), view.editor.downgrade(), view.mention_set.clone(), view.workspace.clone())
}

pub fn (view &PromptEditor) set_show_cursor_when_unfocused(value bool, host &Host) {
	host.show_cursor(view.editor.get(), value)
}

pub fn placeholder_text(mode &PromptEditorMode, window &Window, host &Host) string {
	mut action := 'Generate'
	if mode.kind == .buffer {
		snapshot := host.codegen_snapshot(mode.codegen.get(), .buffer)
		if !snapshot.is_insertion { action = 'Transform' }
	}
	toggle := 'assistant::ToggleFocus'
	key := host.action_keybinding(&toggle, window)
	binding := if key.present { '${key.text} to chat' } else { '' }
	return '${action}… (${binding} ― ↓↑ for history — @ to include context)'
}

pub fn (view &PromptEditor) prompt(host &Host) string { return host.editor_text(view.editor.get()) }

pub fn (mut view PromptEditor) unlink(window &Window, host &Host) {
	prompt := view.prompt(host)
	creases := extract_message_creases(view.editor.get(), view.mention_set.get(), window, host)
	focus := host.editor_focus(view.editor.get())
	focused := host.contains_focus(focus.get(), window)
	drop_owned(focus)
	editor := host.new_editor(EditorConfig{ placeholder: 'Add a prompt…', set_text: true, text: prompt }, window)
	ids := insert_message_creases(&editor, &creases, window, host)
	if focused {
		new_focus := host.editor_focus(editor.get())
		host.focus(new_focus.get(), window)
		drop_owned(new_focus)
	}
	view.editor = editor
	mentions := host.mention_ids(view.mention_set.get())
	$if debug {
		assert ids.len == mentions.len, 'Missing creases'
	}
	entries := host.clear_mentions(view.mention_set.get())
	mut remapped := []MentionEntry{}
	count := if entries.len < ids.len { entries.len } else { ids.len }
	for index in 0 .. count {
		remapped << MentionEntry{ id: ids[index], value: entries[index].value.clone() }
	}
	host.set_mentions(view.mention_set.get(), remapped)
	drop_owned(entries)
	view.assign_completion_provider(host)
	view.subscribe_to_editor(window, host)
}

pub fn (mut view PromptEditor) handle_buffer_codegen_changed(codegen arc.Arc[inlineprompt.Resource], host &Host) {
	defer { drop_owned(codegen) }
	snapshot := host.codegen_snapshot(view.mode.codegen.get(), view.mode.kind)
	match snapshot.status.kind {
		.idle { host.set_read_only(view.editor.get(), false) }
		.pending {
			view.session.completion = CompletionState{ kind: .pending }
			host.set_read_only(view.editor.get(), true)
		}
		.done {
			event := host.codegen_snapshot(codegen.get(), .buffer)
			view.session.completion = CompletionState{ kind: .generated, text: event.completion }
			view.edited_since_done = false
			host.set_read_only(view.editor.get(), false)
		}
		.error {
			view.edited_since_done = false
			host.set_read_only(view.editor.get(), false)
		}
	}
}

pub fn (mut view PromptEditor) handle_terminal_codegen_changed(codegen arc.Arc[inlineprompt.Resource], host &Host) {
	defer { drop_owned(codegen) }
	snapshot := host.codegen_snapshot(view.mode.codegen.get(), view.mode.kind)
	match snapshot.status.kind {
		.idle { host.set_read_only(view.editor.get(), false) }
		.pending {
			view.session.completion = CompletionState{ kind: .pending }
			host.set_read_only(view.editor.get(), true)
		}
		.done, .error {
			event := host.codegen_snapshot(codegen.get(), .terminal)
			view.session.completion = CompletionState{ kind: .generated, text: event.completion }
			view.edited_since_done = false
			host.set_read_only(view.editor.get(), false)
		}
	}
}

pub fn (mut view PromptEditor) count_lines(host &Host) {
	assert view.mode.kind == .terminal
	row := host.editor_max_row(view.editor.get())
	limit := if row + 1 < u32(max_lines) { row + 1 } else { u32(max_lines) }
	// Make the editor at least two lines tall, to account for padding and buttons.
	height := u8(if limit > 2 { limit } else { 2 })
	if view.mode.height_in_lines != height {
		view.mode.height_in_lines = height
		host.emit(PromptEditorEvent{ kind: .resized, height_in_lines: height })
	}
}

pub fn (view &PromptEditor) buffer_id() InlineAssistId {
	assert view.mode.kind == .buffer
	return view.mode.buffer_id
}

pub fn (view &PromptEditor) terminal_id() TerminalInlineAssistId {
	assert view.mode.kind == .terminal
	return view.mode.terminal_id
}

pub fn (view &'a PromptEditor) buffer_codegen['a]() &'a arc.Arc[inlineprompt.Resource] {
	assert view.mode.kind == .buffer
	return &view.mode.codegen
}

pub fn (view &'a PromptEditor) terminal_codegen['a]() &'a arc.Arc[inlineprompt.Resource] {
	assert view.mode.kind == .terminal
	return &view.mode.codegen
}

pub fn (view &'a PromptEditor) mention_set['a]() &'a arc.Arc[inlineprompt.Resource] {
	return &view.mention_set
}

pub fn (view &'a PromptEditor) editor_margins['a]() &'a arc.Arc[inlineprompt.MarginCell] {
	assert view.mode.kind == .buffer
	return &view.mode.margins[0]
}

pub fn extract_message_creases(editor &Resource, mention_set &Resource, window &Window, host &Host) []MessageCrease {
	ids := host.mention_ids(mention_set)
	snapshot := host.editor_snapshot(editor, window)
	mut result := []MessageCrease{}
	for index in 0 .. snapshot.creases.len {
		crease := &snapshot.creases[index]
		if crease.id !in ids || crease.metadata.len == 0 { continue }
		result << MessageCrease{ range: crease.range, label: crease.metadata[0].label.clone(), icon_path: crease.metadata[0].icon_path.clone() }
	}
	return result
}

pub fn insert_message_creases(editor &arc.Arc[inlineprompt.Resource], message_creases &[]MessageCrease, window &Window, host &Host) []u64 {
	snapshot := host.buffer_snapshot(editor.get())
	defer { drop_owned(snapshot) }
	mut creases := []Crease{}
	for crease in message_creases {
		start := host.anchor(snapshot.get(), crease.range.start, .after)
		end := host.anchor(snapshot.get(), crease.range.end, .before)
		creases << host.crease_for_mention(crease.label.clone(), crease.icon_path.clone(), AnchorRange{ start: start, end: end }, editor.downgrade())
	}
	ids := host.insert_creases(editor.get(), creases.clone())
	host.fold_creases(editor.get(), creases, false, window)
	return ids
}

pub fn inline_assistant_model_supports_images(host &Host) bool {
	registry := host.model_registry()
	return registry.inline_model.len > 0 && registry.inline_model[0].supports_images
}

pub fn supported_modes() []PromptContextType { return [.file, .symbol, .thread, .fetch, .skill] }

pub fn supports_images(host &Host) bool { return inline_assistant_model_supports_images(host) }

pub fn available_commands() []AvailableCommand { return []AvailableCommand{} }

pub fn confirm_command() {}
