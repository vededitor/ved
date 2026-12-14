// SPDX-License-Identifier: GPL-3.0-or-later
module buffersearch

import strconv

// Ordinary functions keep the source receiver's borrow explicit and retain
// ownership cleanup on the pinned compiler. See the compiler limitations note.
pub fn new_buffer_search_bar(identity NativeHandle, query_editor NativeHandle,
	replacement_editor NativeHandle, settings SearchSettings, host Host,
	languages []NativeHandle) BufferSearchBar {
	options := settings.options
	mut bar := BufferSearchBar{
		identity:           identity
		host:               host
		query_editor:       InputEditor{ handle: query_editor, use_autoclose: false, use_selection_highlight: false }
		replacement_editor: InputEditor{ handle: replacement_editor }
		search_options:     options
		configured_options: options
		default_options:    options
		settings:           settings
	}
	emit(mut bar, Effect{ kind: .create_query_editor, item_id: bar.query_editor.handle.id })
	emit(mut bar, Effect{ kind: .create_replacement_editor, item_id: bar.replacement_editor.handle.id })
	emit(mut bar, Effect{ kind: .subscribe_query, item_id: bar.query_editor.handle.id })
	emit(mut bar, Effect{ kind: .subscribe_replacement, item_id: bar.replacement_editor.handle.id })
	for registry in languages {
		emit(mut bar, Effect{ kind: .set_language_registry, item_id: bar.query_editor.handle.id, request_id: registry.id })
		id := allocate_request(mut bar)
		bar.language_request = id
		bar.requests << Request{ id: id, kind: .load_regex_language, bar: bar.identity.downgrade(), languages: [registry.clone()] }
	}
	return bar
}

fn allocate_request(mut bar BufferSearchBar) u64 {
	id := bar.next_request
	bar.next_request++
	return id
}

fn emit(mut bar BufferSearchBar, effect Effect) {
	mut retained := effect
	if retained.owner.len == 0 { retained.owner = effect_owner(bar, retained.item_id) }
	mut dispatched := true
	bar.host.apply_effect(&retained) or {
		bar.errors << err.msg()
		dispatched = false
	}
	retained.dispatched = dispatched
	bar.effects << retained
}

fn effect_owner(bar &BufferSearchBar, id u64) []NativeHandle {
	if id == 0 || id == bar.identity.id { return [bar.identity.clone()] }
	if id == bar.query_editor.handle.id { return [bar.query_editor.handle.clone()] }
	if id == bar.replacement_editor.handle.id { return [bar.replacement_editor.handle.clone()] }
	mut item_owners_1 := active_item(bar)
	for item_owners_1.len > 0 {
		mut item := item_owners_1.pop()

		if id == item.handle.id || id == item.focus_handle || id == (item.editor_id or { u64(0) }) {
			return [item.handle.clone()]
		}
		for split in item.split_editor { if id == split.id { return [split.clone()] } }
	}
	mut cached_owners_2 := cached_matches(bar, id)
	for cached_owners_2.len > 0 {
		cached := cached_owners_2.pop()
		if owner := cached.item.upgrade() { return [owner.clone()] }
	}
	return []NativeHandle{}
}

fn notify(mut bar BufferSearchBar) { emit(mut bar, Effect{ kind: .notify }) }

fn propagate(mut bar BufferSearchBar) { emit(mut bar, Effect{ kind: .propagate }) }

pub fn weak_handle(bar &BufferSearchBar) WeakHandle { return bar.identity.downgrade() }

// Snapshot accessors clone shared leases before mutating the owner. Zero-or-one
// owning arrays avoid the pinned compiler's optional-owner extraction defect.
fn active_item(bar &BufferSearchBar) []SearchableItem {
	return bar.active_searchable_item.clone()
}

fn external_query(bar &BufferSearchBar) []PendingExternalQuery {
	return bar.pending_external_query.clone()
}

fn split_handle(bar &BufferSearchBar) []WeakHandle {
	return bar.splittable_editor.clone()
}

fn regex_handle(bar &BufferSearchBar) []NativeHandle {
	return bar.regex_language.clone()
}

pub fn take_effects(mut bar BufferSearchBar) []Effect {
	result := bar.effects.clone()
	bar.effects.clear()
	return result
}

pub fn take_requests(mut bar BufferSearchBar) []Request {
	result := bar.requests.clone()
	bar.requests.clear()
	return result
}

pub fn complete_regex_language(mut bar BufferSearchBar, request_id u64, language NativeHandle) bool {
	if (bar.language_request or { return false }) != request_id { return false }
	bar.language_request = none
	bar.regex_language = [language]
	adjust_query_regex_language(mut bar)
	return true
}

pub fn fail_regex_language(mut bar BufferSearchBar, request_id u64, message string) {
	if (bar.language_request or { return }) != request_id { return }
	bar.language_request = none
	bar.errors << 'loading regex language: ${message}'
}

pub fn query_editor_focused(bar &BufferSearchBar) bool { return bar.query_editor_has_focus }

pub fn focus_handle(bar &BufferSearchBar) u64 { return bar.query_editor.handle.id }

pub fn is_dismissed(bar &BufferSearchBar) bool { return bar.dismissed }

pub fn query(bar &BufferSearchBar) string { return bar.query_editor.text.clone() }

pub fn replacement(bar &BufferSearchBar) string { return bar.replacement_editor.text.clone() }

pub fn contribute_context(bar &BufferSearchBar, mut context []string) {
	if !bar.dismissed { context << 'buffer_search_deployed' }
}

pub fn supported_options(bar &BufferSearchBar) SupportedOptions {
	mut item_owners_3 := active_item(bar)
	for item_owners_3.len > 0 {
		mut item := item_owners_3.pop()

		return item.options.clone()
	}
	return SupportedOptions{}
}

pub fn uses_hidden_splittable_editor(bar &BufferSearchBar) bool {
	if bar.splittable_editor.len > 0 { return false }
	mut item_owners_4 := active_item(bar)
	for item_owners_4.len > 0 {
		mut item := item_owners_4.pop()

		return item.split_editor.len > 0
	}
	return false
}

// Supply expand/collapse only for a multibuffer that is not project search.
pub fn needs_expand_collapse_option(bar &BufferSearchBar) bool {
	if uses_hidden_splittable_editor(bar) { return false }
	mut item_owners_5 := active_item(bar)
	for item_owners_5.len > 0 {
		mut item := item_owners_5.pop()

		return item.buffer_kind == .multibuffer && !item.options.find_in_results
	}
	return false
}

pub fn deployed_toolbar_location(bar &BufferSearchBar) ToolbarItemLocation {
	return if needs_expand_collapse_option(bar) { .primary_left } else { .secondary }
}

pub fn set_active_pane_item(mut bar BufferSearchBar, item []SearchableItem) ToolbarItemLocation {
	notify(mut bar)
	bar.active_searchable_item_subscriptions.clear()
	bar.splittable_editor.clear()
	bar.splittable_editor_subscription.clear()
	cancel_pending_search(mut bar)
	mut previous_owners_6 := active_item(bar)
	for previous_owners_6.len > 0 {
		mut previous := previous_owners_6.pop()

		emit(mut bar, Effect{ kind: .select_search_options, item_id: previous.handle.id })
	}
	bar.active_searchable_item.clear()
	assert item.len <= 1
	bar.active_searchable_item = item
	mut next_values := active_item(bar)
	for next_values.len > 0 {
		next := next_values.pop()
		for split in next.split_editor {
			if next.split_editor_visible {
				bar.splittable_editor = [split.downgrade()]
				emit(mut bar, Effect{ kind: .subscribe_split_editor, item_id: split.id })
			}
		}
		id := next.handle.id
		is_project_search := next.options.find_in_results
		emit(mut bar, Effect{ kind: .subscribe_search_events, item_id: id })
		if bar.settings.macos { emit(mut bar, Effect{ kind: .subscribe_item_focus, item_id: id }) }
		sync_select_search_options(mut bar)
		update_matches(mut bar, true, false)
		if needs_expand_collapse_option(bar) && is_dismissed(bar) {
			return .primary_left
		} else if !is_dismissed(bar) {
			if is_project_search { dismiss(mut bar) } else { return deployed_toolbar_location(bar) }
		}
	}
	return .hidden
}

// Host attaches the actual subscription returned by GPUI, not a fabricated ID.
// A stale attachment is consumed and released immediately.
pub fn attach_item_subscription(mut bar BufferSearchBar, item_id u64, subscription NativeHandle) bool {
	mut item_owners_7 := active_item(bar)
	for item_owners_7.len > 0 {
		mut item := item_owners_7.pop()

		if item.handle.id == item_id {
			bar.active_searchable_item_subscriptions << subscription
			return true
		}
	}
	return false
}

pub fn attach_split_subscription(mut bar BufferSearchBar, split_id u64, subscription NativeHandle) bool {
	mut split_owners_8 := split_handle(bar)
	for split_owners_8.len > 0 {
		split := split_owners_8.pop()
		if split.id == split_id && split.is_alive() {
			bar.splittable_editor_subscription = [subscription]
			return true
		}
	}
	return false
}

pub fn split_editor_observed(mut bar BufferSearchBar) { notify(mut bar) }

pub fn active_item_focused(mut bar BufferSearchBar) {
	if !bar.settings.macos || bar.active_searchable_item.len == 0 { return }
	// No need to read the pasteboard when focus came from this toolbar.
	if bar.query_editor_has_focus || bar.replacement_editor_has_focus { return }
	emit(mut bar, Effect{ kind: .read_find_pasteboard_deferred })
}

pub fn complete_find_pasteboard(mut bar BufferSearchBar, text ?string, metadata ?string) {
	if !bar.settings.macos { return }
	value := text or { return }
	if bar.query_editor.text == value { return }
	mut options := bar.search_options
	if bits := metadata {
		if parsed := strconv.parse_uint(bits, 10, 32) {
			if parsed & ~u64(63) == 0 { options = decode_search_options(u32(parsed)) }
		}
	}
	if bar.dismissed {
		bar.pending_external_query = [PendingExternalQuery{ text: value.clone(), options: options }]
	} else {
		search(mut bar, &value, options, true)
	}
}

// Preserve the six source bit positions in cross-application pasteboard data.
fn decode_search_options(bits u32) SearchOptions {
	mut result := SearchOptions.zero()
	if bits & 1 != 0 { result.set(.whole_word) }
	if bits & 2 != 0 { result.set(.case_sensitive) }
	if bits & 4 != 0 { result.set(.include_ignored) }
	if bits & 8 != 0 { result.set(.regex) }
	if bits & 16 != 0 { result.set(.one_match_per_line) }
	if bits & 32 != 0 { result.set(.backwards) }
	return result
}

pub fn dismiss(mut bar BufferSearchBar) {
	bar.dismissed = true
	bar.events << .dismissed
	bar.query_error = none
	sync_select_search_options(mut bar)
	for _, cached in bar.searchable_items_with_matches {
		if cached.item.is_alive() {
			emit(mut bar, Effect{ kind: .clear_matches, item_id: cached.item.id })
		}
	}
	needs_collapse_expand := needs_expand_collapse_option(bar)
	mut item_owners_9 := active_item(bar)
	for item_owners_9.len > 0 {
		mut item := item_owners_9.pop()

		bar.selection_search_enabled = none
		bar.replace_enabled = false
		emit(mut bar, Effect{ kind: .visibility, item_id: item.handle.id, enabled: false })
		emit(mut bar, Effect{ kind: .filtered_ranges, item_id: item.handle.id })
		focus(mut bar, item.focus_handle)
	}
	bar.events << .update_location
	bar.locations << if needs_collapse_expand {
		ToolbarItemLocation.primary_left
	} else {
		ToolbarItemLocation.hidden
	}
	notify(mut bar)
}

pub fn show(mut bar BufferSearchBar) bool {
	mut item_lookup := active_item(bar)
	if item_lookup.len == 0 { return false }
	mut item := item_lookup.pop()

	configured := bar.settings.options
	if bar.dismissed && configured != bar.configured_options {
		// Apply settings only while dismissed, so repeated show calls cannot
		// hide a configuration change.
		bar.configured_options = configured
		bar.search_options = configured
		bar.default_options = configured
	}
	// BACKWARDS belongs to Vim searching, not normal search settings.
	bar.search_options.clear(.backwards)
	bar.dismissed = false
	sync_select_search_options(mut bar)
	adjust_query_regex_language(mut bar)
	emit(mut bar, Effect{ kind: .visibility, item_id: item.handle.id, enabled: true })
	notify(mut bar)
	bar.events << .update_location
	bar.locations << deployed_toolbar_location(bar)
	return true
}

pub fn deploy(mut bar BufferSearchBar, deploy &Deploy, seed_query_override ?SeedQuerySetting) bool {
	mut range := ?FilteredSearchRange(none)
	if deploy.selection_search_enabled { range = .defaults }
	if !show(mut bar) {
		propagate(mut bar)
		return false
	}
	mut item_owners_10 := active_item(bar)
	for item_owners_10.len > 0 {
		mut item := item_owners_10.pop()

		emit(mut bar, Effect{ kind: .filtered_ranges, item_id: item.handle.id, range: range })
	}
	search_suggested(mut bar, seed_query_override)
	smartcase(mut bar)
	bar.replace_enabled = bar.replace_enabled || deploy.replace_enabled
	if bar.selection_search_enabled == none && deploy.selection_search_enabled {
		bar.selection_search_enabled = .defaults
	}
	if deploy.focus {
		has_seed_text := query_suggestion(mut bar, seed_query_override) != none
		if deploy.replace_enabled && has_seed_text {
			focus_direct(mut bar, bar.replacement_editor.handle.id)
		} else {
			select_query(mut bar)
			focus_direct(mut bar, bar.query_editor.handle.id)
		}
	}
	return true
}

pub fn toggle(mut bar BufferSearchBar, action &Deploy) {
	if is_dismissed(bar) { deploy(mut bar, action, none) } else { dismiss(mut bar) }
}

pub fn query_suggestion(mut bar BufferSearchBar, seed_query_override ?SeedQuerySetting) ?string {
	mut item_lookup := active_item(bar)
	if item_lookup.len == 0 { return none }
	mut item := item_lookup.pop()

	setting := seed_query_override or { bar.settings.seed_query }
	text := bar.host.query_suggestion(item.handle.id, setting) or {
		bar.errors << err.msg()
		return none
	}
	if text.len == 0 { return none }
	return text
}

pub fn select_query(mut bar BufferSearchBar) {
	emit(mut bar, Effect{ kind: .select_query, item_id: bar.query_editor.handle.id })
}

pub fn set_replacement(mut bar BufferSearchBar, replacement ?string) {
	text := replacement or {
		bar.replace_enabled = false
		return
	}
	bar.replace_enabled = true
	bar.replacement_editor.text = text.clone()
	emit(mut bar, Effect{ kind: .edit_replacement, item_id: bar.replacement_editor.handle.id, text: text.clone() })
}

pub fn focus_replace(mut bar BufferSearchBar) {
	focus(mut bar, bar.replacement_editor.handle.id)
	notify(mut bar)
}

pub fn use_selection_for_find(mut bar BufferSearchBar) {
	deploy(mut bar, &Deploy{ focus: false }, .always)
}

pub fn focus_editor(mut bar BufferSearchBar) {
	mut item_owners_11 := active_item(bar)
	for item_owners_11.len > 0 {
		mut item := item_owners_11.pop()

		focus_direct(mut bar, item.focus_handle)
	}
}

fn focus_direct(mut bar BufferSearchBar, handle u64) {
	bar.focused_handle = handle
	emit(mut bar, Effect{ kind: .focus, item_id: handle })
}

pub fn focus(mut bar BufferSearchBar, handle u64) {
	emit(mut bar, Effect{ kind: .invalidate_character_coordinates })
	focus_direct(mut bar, handle)
}

pub fn toggle_fold_all(mut bar BufferSearchBar) { toggle_fold_all_in_item(mut bar) }

pub fn toggle_fold_all_in_item(mut bar BufferSearchBar) {
	mut item_owners_12 := active_item(bar)
	for item_owners_12.len > 0 {
		mut item := item_owners_12.pop()

		if editor_id := item.editor_id {
			emit(mut bar, Effect{ kind: if item.has_any_buffer_folded {
				.unfold_all
			} else {
				.fold_all
			}, item_id: editor_id })
		}
	}
}

pub fn toggle_soft_wrap(mut bar BufferSearchBar) {
	// The query editor would swallow this action; keep toolbar focus while
	// relaying it to the searched editor.
	mut item_owners_13 := active_item(bar)
	for item_owners_13.len > 0 {
		mut item := item_owners_13.pop()

		for split in item.split_editor {
			// The split editor keeps both sides in sync; its Editor view exposes
			// only the RHS, so prefer the split object when split is active.
			if item.is_split {
				emit(mut bar, Effect{ kind: .toggle_soft_wrap, item_id: split.id })
				return
			}
		}
		if editor_id := item.editor_id {
			emit(mut bar, Effect{ kind: .toggle_soft_wrap, item_id: editor_id })
		}
	}
}
