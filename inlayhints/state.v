// SPDX-License-Identifier: GPL-3.0-or-later
module inlayhints

fn debounce_value(ms u64) ?u64 {
	if ms == 0 { return none }
	return ms
}

fn same_kinds(a &[]HintKind, b &[]HintKind) bool {
	for k in a { if k !in b { return false } }
	for k in b { if k !in a { return false } }
	return true
}

fn push_unique(mut ids []u64, id u64) { if id !in ids { ids << id } }

fn chunks_contain(chunks &[]RowRange, range RowRange) bool { return range in chunks }

fn remove_chunk(mut chunks []RowRange, range RowRange) {
	for i := chunks.len - 1; i >= 0; i-- { if chunks[i] == range { chunks.delete(i) } }
}

pub fn LspInlayHintData.new(settings InlayHintSettings) LspInlayHintData {
	return LspInlayHintData{
		enabled:             settings.enabled
		enabled_in_settings: settings.enabled
		invalidate_debounce: debounce_value(settings.edit_debounce_ms)
		append_debounce:     debounce_value(settings.scroll_debounce_ms)
		allowed_hint_kinds:  settings.allowed_kinds.clone()
	}
}

pub fn (mut d LspInlayHintData) modifiers_override(enabled bool) ?bool {
	if d.modifiers_overridden == enabled { return none }
	d.modifiers_overridden = enabled
	if d.should_show() { return true }
	d.clear()
	return false
}

pub fn (mut d LspInlayHintData) toggle(enabled bool) bool {
	if d.enabled == enabled { return false }
	d.enabled = enabled
	d.modifiers_overridden = false
	if !enabled { d.clear() }
	return true
}

pub fn (mut d LspInlayHintData) clear() {
	d.hint_refresh_tasks.clear()
	d.hint_chunk_fetching.clear()
	d.added_hints.clear()
	d.hovered_command.clear()
	d.pending_text_edit.clear()
	d.pending_refresh_acceptance.clear()
}

// Clear tracking only for the named buffers. Other buffers keep their fetched
// chunks and added IDs so a NewLinesShown event cannot duplicate their hints.
// inlay_hints.rs adapted L162-L164
// Like clear(), but remove tracking only for the supplied buffer IDs.
// Other buffers retain hints and fetched chunks, preventing refetches or duplicates on new_lines_shown.
// end inlay_hints.rs adapted
pub fn (mut d LspInlayHintData) clear_for_buffers(ids &[]u64, current &[]Inlay, snapshot &Snapshot, host &Host) {
	if d.hovered_command.len > 0 && d.hovered_command[0].buffer_id in ids {
		d.hovered_command.clear()
	}
	if d.pending_text_edit.len > 0 && d.pending_text_edit[0].target.buffer_id in ids {
		d.pending_text_edit.clear()
	}
	if d.pending_refresh_acceptance.len > 0 {
		for id in ids {
			if id in d.pending_refresh_acceptance[0].buffer_ids {
				d.pending_refresh_acceptance.clear()
				break
			}
		}
	}
	d.remove_inlay_chunk_data(ids)
	for hint in current {
		if anchor := host.resolve_anchor(snapshot, hint.position) {
			if anchor.buffer_id in ids { d.added_hints.delete(hint.id) }
		}
	}
}

pub fn (mut d LspInlayHintData) remove_inlay_chunk_data(ids &[]u64) {
	if d.pending_refresh_acceptance.len > 0 {
		for id in ids {
			if id in d.pending_refresh_acceptance[0].buffer_ids {
				d.pending_refresh_acceptance.clear()
				break
			}
		}
	}
	mut keep := []HintRefreshTask{}
	for d.hint_refresh_tasks.len > 0 {
		mut work := d.hint_refresh_tasks.pop_left()
		if work.buffer_id !in ids { keep << work } else { work.close() }
	}
	d.hint_refresh_tasks = keep
	for i := d.hint_chunk_fetching.len - 1; i >= 0; i-- {
		if d.hint_chunk_fetching[i].buffer_id in ids { d.hint_chunk_fetching.delete(i) }
	}
}

pub fn (mut d LspInlayHintData) remove_pending_text_edit(remove fn (&HintTarget) bool) {
	if d.pending_text_edit.len > 0 && remove(&d.pending_text_edit[0].target) {
		d.pending_text_edit.clear()
	}
}

pub fn (mut d LspInlayHintData) remove_inlay(id u64) {
	d.added_hints.delete(id)
	if d.hovered_command.len > 0 && d.hovered_command[0].highlight.inlay == id {
		d.hovered_command.clear()
	}
}

// Recompute visibility and allowed kinds without throwing away the LSP cache.
// Only re-enabling requires another query. An unrelated settings update must
// preserve a manual toggle; a changed enabled setting deliberately resets it.
// inlay_hints.rs adapted L237-L239
// Check enabled hint kinds and the enabled setting, returning the required inlay splice.
// Disabling or changing kinds retains the external LSP cache; re-enabling allows another query.
// end inlay_hints.rs adapted
pub fn (mut d LspInlayHintData) update_settings(settings &InlayHintSettings, visible &[]Inlay) SettingsUpdate {
	// inlay_hints.rs adapted L246-L251
	// Only an actual change to settings.enabled replaces the manual enabled state.
	// Unrelated settings such as a theme must not change hint visibility.
	// Permanently preferring a remembered manual toggle would be confusing: a later enabled-setting change would then have no effect.
	// end inlay_hints.rs adapted
	old_enabled := d.enabled
	if settings.enabled != d.enabled_in_settings {
		d.enabled = settings.enabled
		d.enabled_in_settings = settings.enabled
		d.modifiers_overridden = false
	}
	d.invalidate_debounce = debounce_value(settings.edit_debounce_ms)
	d.append_debounce = debounce_value(settings.scroll_debounce_ms)
	if !old_enabled && !d.enabled {
		d.allowed_hint_kinds = settings.allowed_kinds.clone()
		return SettingsUpdate{}
	}
	if old_enabled && d.enabled && same_kinds(&settings.allowed_kinds, &d.allowed_hint_kinds) {
		return SettingsUpdate{}
	}
	d.allowed_hint_kinds = settings.allowed_kinds.clone()
	if old_enabled && !d.enabled {
		d.modifiers_overridden = false
		if visible.len == 0 { return SettingsUpdate{} }
		d.clear()
		mut removed := []u64{}
		for hint in visible { removed << hint.id }
		return SettingsUpdate{ splice: InlaySplice{ to_remove: removed } }
	}
	if !old_enabled { d.modifiers_overridden = false }
	mut removed := []u64{}
	for hint in visible {
		if kind := d.added_hints[hint.id] {
			if kind !in d.allowed_hint_kinds { removed << hint.id }
		}
	}
	return SettingsUpdate{ continue_refresh: true, splice: InlaySplice{ to_remove: removed } }
}

pub fn (d &LspInlayHintData) pending_refreshes(ids &[]u64) []Completion {
	mut result := []Completion{}
	for i in 0 .. d.hint_refresh_tasks.len {
		work := &d.hint_refresh_tasks[i]
		if work.buffer_id in ids && work.finished.completion.status() == 0 {
			result << work.finished.completion.clone()
		}
	}
	return result
}

pub fn (d &LspInlayHintData) should_refresh() bool { return d.enabled || d.modifiers_overridden }

pub fn (d &LspInlayHintData) should_show() bool { return d.enabled != d.modifiers_overridden }

fn (d &LspInlayHintData) chunk_index(id u64) int {
	for index, item in d.hint_chunk_fetching { if item.buffer_id == id { return index } }
	return -1
}

fn (mut d LspInlayHintData) drop_refreshes(id u64) {
	mut keep := []HintRefreshTask{}
	for d.hint_refresh_tasks.len > 0 {
		mut work := d.hint_refresh_tasks.pop_left()
		if work.buffer_id != id { keep << work } else { work.close() }
	}
	d.hint_refresh_tasks = keep
}
