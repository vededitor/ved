// SPDX-License-Identifier: GPL-3.0-or-later
module inlineprompt

pub fn (view &PromptEditor) paste(window &Window, host &Host) {
	if inline_assistant_model_supports_images(host) {
		if task := host.paste_images(view.editor.clone(), view.mention_set.clone(), view.workspace.clone(), window) {
			// Capture-phase actions propagate by default, so stop the editor from also
			// pasting the clipboard's file paths as text.
			host.stop_propagation()
			host.detach(task)
		}
	}
}

pub fn (mut view PromptEditor) handle_prompt_editor_events(editor &Resource, event EditorEvent, window &Window, host &Host) {
	match event {
		.edited {
			snapshot := host.editor_snapshot(editor, window)
			host.remove_invalid_mentions(view.mention_set.get(), &snapshot)
			if workspace := host.workspace_for_window(window) {
				remote := host.is_remote(workspace.get())
				kind := 'inline assist'
				host.log_edit(workspace.get(), &kind, remote)
				drop_owned(workspace)
			}
			prompt := snapshot.text.clone()
			same := if index := view.prompt_history_ix {
				view.prompt_history[index] == prompt
			} else {
				false
			}
			if !same {
				view.prompt_history_ix = none
				view.pending_prompt = prompt
			}
			view.edited_since_done = true
			view.session.completion = CompletionState{ kind: .pending }
			host.notify()
		}
		.blurred {
			if view.show_rate_limit_notice {
				view.show_rate_limit_notice = false
				host.notify()
			}
		}
		.other {}
	}
}

pub fn (view &PromptEditor) is_completions_menu_visible(host &Host) bool {
	menu := host.editor_menu(view.editor.get())
	return menu.kind == .completions && menu.visible
}

pub fn (view &PromptEditor) trigger_completion_menu(window &Window, host &Host) {
	menu := host.editor_menu(view.editor.get())
	snapshot := host.editor_snapshot(view.editor.get(), window)
	offset := snapshot.cursor_offset
	has_at := offset > 0 && offset <= snapshot.text.len && snapshot.text[offset - 1] == `@`
	if menu.kind == .completions && menu.visible && has_at { return }
	at := '@'
	host.insert_text(view.editor.get(), &at, window)
	host.show_completions(view.editor.get(), window)
}

pub fn (view &PromptEditor) cancel(host &Host) {
	snapshot := host.codegen_snapshot(view.mode.codegen.get(), view.mode.kind)
	status := view.codegen_status(&snapshot)
	host.emit(PromptEditorEvent{
		kind: if status.kind == .pending {
			PromptEventKind.stop_requested
		} else {
			PromptEventKind.cancel_requested
		}
	})
}

pub fn (view &PromptEditor) confirm(host &Host) { view.handle_confirm(false, host) }

pub fn (view &PromptEditor) secondary_confirm(host &Host) {
	view.handle_confirm(view.mode.kind == .terminal, host)
}

pub fn (view &PromptEditor) handle_confirm(execute bool, host &Host) {
	snapshot := host.codegen_snapshot(view.mode.codegen.get(), view.mode.kind)
	match snapshot.status.kind {
		.idle, .error {
			view.fire_started_telemetry(host)
			host.emit(PromptEditorEvent{ kind: .start_requested })
		}
		.pending {}
		.done {
			if view.edited_since_done {
				view.fire_started_telemetry(host)
				host.emit(PromptEditorEvent{ kind: .start_requested })
			} else {
				host.emit(PromptEditorEvent{ kind: .confirm_requested, execute: execute })
			}
		}
	}
}

pub fn (view &PromptEditor) fire_started_telemetry(host &Host) {
	registry := host.model_registry()
	defer { drop_owned(registry) }
	if registry.inline_model.len == 0 { return }
	host.telemetry(started_event(view, &registry.inline_model[0], host))
}

fn started_event(view &PromptEditor, model &Model, host &Host) TelemetryEvent {
	mut language := OptionalText{}
	if view.mode.kind == .buffer {
		snapshot := host.codegen_snapshot(view.mode.codegen.get(), .buffer)
		language = snapshot.language_name.clone()
	}
	return TelemetryEvent{
		name:           'Assistant Started'
		session_id:     view.session.session_id.clone()
		kind:           if view.mode.kind == .buffer {
			'inline'
		} else {
			'inline_terminal'
		}
		phase:          'started'
		model:          model.telemetry_id.clone()
		model_provider: model.provider_id.clone()
		language_name:  language
	}
}

pub fn (mut view PromptEditor) thumbs_up(host &Host) { view.rate(.positive, host) }

pub fn (mut view PromptEditor) thumbs_down(host &Host) { view.rate(.negative, host) }

fn (mut view PromptEditor) rate(rating Rating, host &Host) {
	match view.session.completion.kind {
		.pending {
			view.toast("Can't rate, still generating...", OptionalText{}, host)
			return
		}
		.rated {
			view.toast('Already rated this completion', some_text(view.session.session_id.clone()), host)
			return
		}
		.generated {}
	}
	models := host.active_model(view.model_selector.get())
	if models.len == 0 {
		view.toast('No configured model', OptionalText{}, host)
		return
	}
	host.telemetry(rating_event(view, &models[0], rating, host))
	drop_owned(models)
	view.session.completion = CompletionState{ kind: .rated }
	host.notify()
}

fn rating_event(view &PromptEditor, model &Model, rating Rating, host &Host) TelemetryEvent {
	streaming := host.use_streaming_tools(model)
	mut selected := OptionalText{}
	if view.mode.kind == .buffer {
		snapshot := host.codegen_snapshot(view.mode.codegen.get(), .buffer)
		selected = snapshot.selected_text.clone()
	}
	prompt := host.editor_text(view.editor.get())
	return TelemetryEvent{
		name:                'Inline Assistant Rated'
		rating:              rating
		session_id:          view.session.session_id.clone()
		kind:                if view.mode.kind == .buffer {
			'inline'
		} else {
			'inline_terminal'
		}
		model:               model.telemetry_id.clone()
		prompt:              prompt
		completion:          view.session.completion.text.clone()
		selected_text:       selected
		use_streaming_tools: streaming
	}
}

pub fn (view &PromptEditor) toast(message string, uuid OptionalText, host &Host) {
	if workspace := view.workspace.upgrade() {
		host.show_toast(workspace.get(), Toast{
			message:    message
			copy_uuid:  uuid
			copy_label: if uuid.present {
				'Click to copy rating ID'
			} else {
				''
			}
		})
		drop_owned(workspace)
	}
}

pub fn (toast &Toast) click(host &Host) {
	if toast.copy_uuid.present { host.write_clipboard(&toast.copy_uuid.text) }
}

pub fn (mut view PromptEditor) move_up(window &Window, host &Host) {
	if index := view.prompt_history_ix {
		if index > 0 {
			view.prompt_history_ix = index - 1
			host.set_editor_text(view.editor.get(), &view.prompt_history[index - 1], window)
			host.move_cursor(view.editor.get(), true, window)
		}
	} else if view.prompt_history.len > 0 {
		index := view.prompt_history.len - 1
		view.prompt_history_ix = index
		host.set_editor_text(view.editor.get(), &view.prompt_history[index], window)
		host.move_cursor(view.editor.get(), true, window)
	}
}

pub fn (mut view PromptEditor) move_down(window &Window, host &Host) {
	if index := view.prompt_history_ix {
		if index < view.prompt_history.len - 1 {
			view.prompt_history_ix = index + 1
			host.set_editor_text(view.editor.get(), &view.prompt_history[index + 1], window)
		} else {
			view.prompt_history_ix = none
			host.set_editor_text(view.editor.get(), &view.pending_prompt, window)
		}
		host.move_cursor(view.editor.get(), false, window)
	}
}

pub fn (view &PromptEditor) cycle_prev(host &Host) {
	if view.mode.kind == .buffer {
		host.cycle_codegen(view.mode.codegen.get(), false)
	} else {
		// no cycle buttons in terminal mode
	}
}

pub fn (view &PromptEditor) cycle_next(host &Host) {
	if view.mode.kind == .buffer {
		host.cycle_codegen(view.mode.codegen.get(), true)
	} else {
		// no cycle buttons in terminal mode
	}
}

pub fn (mut view PromptEditor) handle_action(kind ActionKind, window &Window, host &Host) {
	match kind {
		.none {}
		.paste { view.paste(window, host) }
		.confirm { view.confirm(host) }
		.secondary_confirm { view.secondary_confirm(host) }
		.cancel { view.cancel(host) }
		.move_up { view.move_up(window, host) }
		.move_down { view.move_down(window, host) }
		.thumbs_up { view.thumbs_up(host) }
		.thumbs_down { view.thumbs_down(host) }
		.cycle_prev { view.cycle_prev(host) }
		.cycle_next { view.cycle_next(host) }
		.toggle_model_selector { host.toggle_model_selector(view.model_selector.get(), window) }
		.cycle_favorite_models { host.cycle_favorite_models(view.model_selector.get(), window) }
		.trigger_completion { view.trigger_completion_menu(window, host) }
		.start { host.emit(PromptEditorEvent{ kind: .start_requested }) }
		.stop { host.emit(PromptEditorEvent{ kind: .stop_requested }) }
		.accept { host.emit(PromptEditorEvent{ kind: .confirm_requested }) }
		.execute { host.emit(PromptEditorEvent{ kind: .confirm_requested, execute: true }) }
		.close { host.emit(PromptEditorEvent{ kind: .cancel_requested }) }
	}
}

pub fn (mode GenerationMode) start_label() string {
	return if mode == .generate { 'Generate' } else { 'Transform' }
}

pub fn (mode GenerationMode) tooltip_interrupt() string {
	return if mode == .generate { 'Interrupt Generation' } else { 'Interrupt Transform' }
}

pub fn (mode GenerationMode) tooltip_restart() string {
	return if mode == .generate { 'Restart Generation' } else { 'Restart Transform' }
}

pub fn (mode GenerationMode) tooltip_accept() string {
	return if mode == .generate { 'Accept Generation' } else { 'Accept Transform' }
}
