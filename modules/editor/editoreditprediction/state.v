// SPDX-License-Identifier: GPL-3.0-or-later
module editoreditprediction

import sync.arc

pub fn make_suggestion_styles(theme &ThemeStatus) EditPredictionStyles {
	return EditPredictionStyles{
		insertion:  HighlightStyle{ color: theme.predictive.clone(), has_color: true }
		whitespace: HighlightStyle{ background_color: theme.created_background.clone(), has_background_color: true }
	}
}

pub fn (preview &PredictionPreview) released_too_fast() bool {
	return !preview.active && preview.released_fast
}

pub fn (mut preview PredictionPreview) set_previous_scroll_position(position ?ScrollAnchor) {
	if preview.active {
		if value := position {
			preview.previous_scroll_positions = [value]
		} else {
			preview.previous_scroll_positions = []ScrollAnchor{}
		}
	}
}

pub fn edit_prediction_edit_text(current &BufferSnapshot, edits &[]Edit, preview &EditPreview, include_deletions bool, multi &MultiBufferSnapshot, host &Host) HighlightedText {
	mut mapped := []Edit{}
	for edit in *edits {
		if range := host.map_range_to_buffer(multi, edit.range) {
			mapped << Edit{ range: range, text: edit.text.clone() }
		}
	}
	return host.highlight_edits(current, &mapped, preview, include_deletions)
}

pub fn new_editor(snapshot MultiBufferSnapshot, native NativeResource) Editor {
	return Editor{ snapshot: snapshot, lifetime: arc.new(native) }
}

pub fn (mut editor Editor) set_edit_prediction_provider(providers []arc.Arc[Provider], trigger RequestTrigger, host &Host) ! {
	set_provider_impl(mut editor, providers, trigger, host)!
}

fn set_provider_impl(mut editor Editor, providers []arc.Arc[Provider], trigger RequestTrigger, host &Host) ! {
	assert providers.len <= 1
	if providers.len > 0 {
		observation := host.observe(providers[0].get(), editor.lifetime.downgrade())!
		editor.observations = [observation]
	} else {
		editor.observations = []ProviderObservation{}
	}
	editor.providers = providers
	editor.update_edit_prediction_settings(host)!
	editor.refresh_edit_prediction(false, false, trigger, host)!
}

// The native subscription upgrades the captured weak editor target before
// delivering this continuation; an expired/replaced target cannot update state.
pub fn provider_changed(observation &ProviderObservation, mut editor Editor, host &Host) ! {
	live := observation.target.upgrade() or { return }
	if !arc.ptr_eq(&live, &editor.lifetime) { return }
	if editor.focused { editor.update_visible_edit_prediction(host)! }
}

pub fn (mut editor Editor) set_edit_predictions_hidden_for_vim_mode(hidden bool, host &Host) ! {
	if hidden != editor.hidden_for_vim {
		editor.hidden_for_vim = hidden
		if hidden {
			editor.update_visible_edit_prediction(host)!
		} else {
			editor.refresh_edit_prediction(true, false, .vim_mode_changed, host)!
		}
	}
}

pub fn (mut editor Editor) toggle_edit_predictions(host &Host) ! {
	if editor.show_override != none {
		editor.set_show_edit_predictions(none, host)!
	} else {
		editor.set_show_edit_predictions(!editor.edit_predictions_enabled(), host)!
	}
}

pub fn (mut editor Editor) set_show_edit_predictions(show ?bool, host &Host) ! {
	editor.show_override = show
	editor.update_edit_prediction_settings(host)!
	if value := show {
		if !value {
			editor.discard_edit_prediction(.ignored, host)!
			return
		}
	}
	editor.refresh_edit_prediction(false, true, .explicit, host)!
}

pub fn (mut editor Editor) refresh_edit_prediction(debounce bool, user_requested bool, trigger RequestTrigger, host &Host) !bool {
	return refresh_impl(mut editor, debounce, user_requested, trigger, host)
}

fn refresh_impl(mut editor Editor, debounce bool, user_requested bool, trigger RequestTrigger, host &Host) !bool {
	if editor.following_leader {
		editor.discard_edit_prediction(.ignored, host)!
		return false
	}
	cursor := editor.selection.head()
	snapshot := host.snapshot(&editor)
	position := host.map_position(&snapshot, cursor) or { return false }
	if host.ai_disabled(&position.buffer) { return false }
	if !editor.edit_predictions_enabled_in_buffer(&position.buffer, position.anchor, host) {
		editor.discard_edit_prediction(.ignored, host)!
		return false
	}
	editor.update_visible_edit_prediction(host)!
	if !user_requested && (!editor.should_show_edit_predictions() || !editor.focused || position.buffer.text.len == 0) {
		editor.discard_edit_prediction(.ignored, host)!
		return false
	}
	if editor.providers.len == 0 { return false }
	provider_owner := editor.providers[0].clone()
	provider := provider_owner.get()
	duration := if debounce { host.debounce_millis(&provider.name) } else { u64(0) }
	host.provider_refresh(provider, &position.buffer, position.anchor, duration, trigger)
	return true
}

pub fn (editor &Editor) edit_predictions_enabled() bool { return editor.settings.enabled }

pub fn (mut editor Editor) update_edit_prediction_settings(host &Host) ! {
	update_settings_impl(mut editor, host)!
}

fn update_settings_impl(mut editor Editor, host &Host) ! {
	if editor.providers.len == 0 {
		editor.settings = PredictionSettings{}
		editor.discard_edit_prediction(.ignored, host)!
		return
	}
	snapshot := host.snapshot(&editor)
	if position := host.map_position(&snapshot, editor.selection.head()) {
		if host.ai_disabled(&position.buffer) {
			editor.settings = PredictionSettings{}
			editor.discard_edit_prediction(.ignored, host)!
			return
		}
		editor.settings = editor.edit_prediction_settings_at_position(&position.buffer, position.anchor, host)
	}
}

pub fn (editor &Editor) edit_prediction_preview_is_active() bool { return editor.preview.active }

pub fn (editor &Editor) edit_predictions_enabled_at_cursor(host &Host) bool {
	return enabled_at_cursor_impl(editor, host)
}

fn enabled_at_cursor_impl(editor &Editor, host &Host) bool {
	snapshot := host.snapshot(editor)
	position := host.map_position(&snapshot, editor.selection.head()) or { return false }
	return editor.edit_predictions_enabled_in_buffer(&position.buffer, position.anchor, host)
}

pub fn (mut editor Editor) show_edit_prediction(host &Host) ! {
	if !editor.has_active_edit_prediction() {
		editor.refresh_edit_prediction(false, true, .explicit, host)!
		return
	}
	editor.update_visible_edit_prediction(host)!
}

pub fn (editor &Editor) has_active_edit_prediction() bool { return editor.active.len > 0 }

pub fn (editor &Editor) has_visible_completions_menu() bool {
	return editor.menu_visible && editor.menu_kind == .completions
}

// BEGIN editor_edit_prediction adapted L609
// Returns true when we're displaying the edit prediction popover below the cursor
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L610
// like we are not previewing and the LSP autocomplete menu is visible
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L611
// or we are in `preview_requires_modifier` mode.
// END editor_edit_prediction adapted
pub fn (editor &Editor) edit_prediction_visible_in_cursor_popover(has_completion bool) bool {
	if editor.edit_prediction_preview_is_active() || !editor.show_edit_predictions_in_menu() || !editor.edit_predictions_enabled() {
		return false
	}
	if editor.has_visible_completions_menu() { return true }
	return has_completion && editor.edit_prediction_requires_modifier()
}

pub fn (editor &Editor) edit_prediction_provider() ?arc.Arc[Provider] {
	return provider_handle_impl(editor)
}

fn provider_handle_impl(editor &Editor) ?arc.Arc[Provider] {
	if editor.providers.len == 0 { return none }
	return editor.providers[0].clone()
}

pub fn (editor &Editor) show_edit_predictions_in_menu() bool {
	return editor.settings.enabled && editor.settings.show_in_menu
}

pub fn (editor &Editor) edit_prediction_requires_modifier() bool {
	return editor.settings.enabled && editor.settings.preview_requires_modifier
}

pub fn (mut editor Editor) discard_edit_prediction(reason DiscardReason, host &Host) !bool {
	return discard_impl(mut editor, reason, host)
}

fn discard_impl(mut editor Editor, reason DiscardReason, host &Host) !bool {
	if reason == .rejected {
		id := if editor.active.len > 0 {
			editor.active[0].completion_id.clone()
		} else {
			''.to_owned()
		}
		has_id := editor.active.len > 0 && editor.active[0].has_completion_id
		editor.report_edit_prediction_event(&id, has_id, false, host)!
	}
	if editor.providers.len > 0 {
		owner := editor.providers[0].clone()
		host.provider_discard(owner.get(), reason)
	}
	return editor.take_active_edit_prediction(reason == .ignored, host)
}

pub fn (mut editor Editor) take_active_edit_prediction(preserve_stale bool, host &Host) !bool {
	return take_active_impl(mut editor, preserve_stale, host)
}

fn take_active_impl(mut editor Editor, preserve_stale bool, host &Host) !bool {
	if editor.active.len == 0 {
		if !preserve_stale { editor.stale = []PredictionState{} }
		return false
	}
	active := editor.active.pop()
	host.effect(mut editor, Effect{ kind: .splice_inlays, remove_inlay_ids: active.inlay_ids.clone() })!
	host.effect(mut editor, Effect{ kind: .clear_highlights })!
	editor.stale = if preserve_stale { [active] } else { []PredictionState{} }
	return true
}

pub fn (mut editor Editor) update_edit_prediction_preview(modifiers &Modifiers, host &Host) ! {
	update_preview_impl(mut editor, modifiers, host)!
}

fn update_preview_impl(mut editor Editor, modifiers &Modifiers, host &Host) ! {
	if editor.edit_prediction_preview_modifiers_held(modifiers, host) {
		if !editor.preview.active {
			editor.preview = PredictionPreview{ active: true, since_millis: host.now_millis() }
			editor.update_visible_edit_prediction(host)!
			host.effect(mut editor, Effect{ kind: .notify })!
		}
	} else if editor.preview.active {
		if editor.preview.previous_scroll_positions.len > 0 && editor.position_maps.len > 0 {
			position := host.resolve_scroll(editor.preview.previous_scroll_positions[0], &editor.position_maps[0])
			host.effect(mut editor, Effect{ kind: .set_scroll_position, x: position.x, y: position.y })!
		}
		editor.preview = PredictionPreview{ released_fast: host.now_millis() - editor.preview.since_millis < 200 }
		host.effect(mut editor, Effect{ kind: .clear_row_highlights })!
		editor.update_visible_edit_prediction(host)!
		host.effect(mut editor, Effect{ kind: .notify })!
	}
}

pub fn (editor &Editor) edit_predictions_disabled_in_scope(buffer &BufferSnapshot, position Anchor, host &Host) bool {
	return disabled_scope_impl(buffer, position, host)
}

fn disabled_scope_impl(buffer &BufferSnapshot, position Anchor, host &Host) bool {
	return scope_disabled(host.scope_settings(buffer, position))
}

fn scope_disabled(settings ScopeSettings) bool {
	return settings.has_scope_name && settings.scope_name in settings.disabled_scopes
}

pub fn (editor &Editor) edit_prediction_settings_at_position(buffer &BufferSnapshot, position Anchor, host &Host) PredictionSettings {
	return settings_at_impl(editor, buffer, position, host)
}

fn settings_at_impl(editor &Editor, buffer &BufferSnapshot, position Anchor, host &Host) PredictionSettings {
	show := editor.show_override or { true }
	if !editor.full_mode || !show || editor.edit_predictions_disabled_in_scope(buffer, position, host) {
		return PredictionSettings{}
	}
	settings := host.scope_settings(buffer, position)
	if !settings.show_predictions { return consume_prediction_settings(settings, false) }
	show_menu := editor.providers.len > 0 && host.provider_show_in_menu(editor.providers[0].get())
	return consume_prediction_settings(settings, show_menu)
}

fn consume_prediction_settings(settings ScopeSettings, show_menu bool) PredictionSettings {
	if !settings.show_predictions { return PredictionSettings{} }
	return PredictionSettings{ enabled: true, show_in_menu: show_menu, preview_requires_modifier: settings.preview_requires_modifier }
}

pub fn (editor &Editor) should_show_edit_predictions() bool {
	return !editor.snippet_active && editor.edit_predictions_enabled()
}

pub fn (editor &Editor) edit_predictions_enabled_in_buffer(buffer &BufferSnapshot, position Anchor, host &Host) bool {
	return enabled_buffer_impl(editor, buffer, position, host)
}

fn enabled_buffer_impl(editor &Editor, buffer &BufferSnapshot, position Anchor, host &Host) bool {
	if editor.read_only || editor.following_leader || editor.providers.len == 0 { return false }
	owner := editor.providers[0].clone()
	if !host.provider_enabled(owner.get(), buffer, position) { return false }
	if !buffer.has_file { return true }
	return consume_file_enabled(host.scope_settings(buffer, position))
}

fn consume_file_enabled(settings ScopeSettings) bool {
	return settings.file_enabled
}

pub fn (editor &Editor) report_edit_prediction_event(id &string, has_id bool, accepted bool, host &Host) ! {
	// Telemetry is emitted through a separate effect callback since this source
	// method only borrows Editor; capture the native target with an owning payload.
	report_event_impl(editor, id, has_id, accepted, host)!
}

fn report_event_impl(editor &Editor, id &string, has_id bool, accepted bool, host &Host) ! {
	if editor.providers.len == 0 { return }
	snapshot := host.snapshot(editor)
	position := host.map_position(&snapshot, editor.selection.head()) or { return }
	mut extension := ''.to_owned()
	mut has_extension := false
	if position.buffer.has_file {
		file_name := host.file_name(&position.buffer)
		if dot := file_name.last_index('.') {
			if dot > 0 && file_name != '..' {
				extension = file_name[dot + 1..]
				has_extension = true
			}
		}
	}
	owner := editor.providers[0].clone()
	host.telemetry(editor.lifetime.get(), Effect{
		kind:               .telemetry
		text:               if accepted {
			'Edit Prediction Accepted'
		} else {
			'Edit Prediction Discarded'
		}
		provider:           owner.get().name.clone()
		prediction_id:      id.clone()
		has_prediction_id:  has_id
		accepted:           accepted
		file_extension:     extension
		has_file_extension: has_extension
	})!
}
