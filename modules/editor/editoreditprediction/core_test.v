module editoreditprediction

import os
import sync.arc

fn core_anchor(offset int) Anchor { return Anchor{ id: u64(1000 + offset), buffer_id: 1 } }

fn core_snapshot(text string, version u64) MultiBufferSnapshot {
	length := text.len
	rows := text.count('\n')
	return MultiBufferSnapshot{ len: length, max_row: rows, buffers: [BufferSnapshot{ buffer_id: 1, version: version, text: text, file_path: '/work/example.rs'.to_owned(), has_file: true }] }
}

fn core_editor(text string) Editor {
	mut editor := new_editor(core_snapshot(text, 0), NativeResource{})
	editor.selection = Selection{ start: core_anchor(0), end: core_anchor(0) }
	editor.focused = true
	editor.settings = PredictionSettings{ enabled: true }
	return editor
}

fn core_position(snapshot &MultiBufferSnapshot, anchor Anchor) ?BufferPosition {
	for buffer in snapshot.buffers {
		if buffer.buffer_id == anchor.buffer_id {
			return BufferPosition{ buffer: buffer.clone(), anchor: anchor }
		}
	}
	return none
}

fn core_map_range(snapshot &MultiBufferSnapshot, range AnchorRange) ?AnchorRange {
	if range.start.buffer_id != 1 || range.end.buffer_id != 1 || snapshot.buffers.len == 0 {
		return none
	}
	return range
}

fn core_excerpt(_ &MultiBufferSnapshot, anchor Anchor) ?Anchor {
	if anchor.buffer_id != 1 { return none }
	return anchor
}

fn core_offset(snapshot &MultiBufferSnapshot, anchor Anchor) int {
	assert anchor.id >= 1000
	if anchor.id >= 1000000 {
		return int(anchor.id - 1000000 - 1000) + int(snapshot.buffers[0].version)
	}
	return int(anchor.id - 1000)
}

fn core_buffer_point(snapshot &BufferSnapshot, anchor Anchor) Point {
	offset := int(anchor.id % 1000000) - 1000
	mut row := 0
	mut column := 0
	for i := 0; i < offset && i < snapshot.text.len; i++ {
		if snapshot.text[i] == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

fn core_point(snapshot &MultiBufferSnapshot, anchor Anchor) Point {
	return core_buffer_point(&snapshot.buffers[0], anchor)
}

fn core_point_anchor(snapshot &MultiBufferSnapshot, point Point) Anchor {
	text := &snapshot.buffers[0].text
	mut row := 0
	mut offset := 0
	for offset < text.len && row < point.row {
		if (*text)[offset] == `\n` { row++ }
		offset++
	}
	return core_anchor(int_min(offset + point.column, text.len))
}

fn core_offset_anchor(_ &MultiBufferSnapshot, offset int) Anchor { return core_anchor(offset) }

fn core_bias(_ &MultiBufferSnapshot, anchor Anchor) Anchor {
	return Anchor{ id: anchor.id + 1000000, buffer_id: anchor.buffer_id }
}

fn core_line_len(snapshot &MultiBufferSnapshot, row int) int {
	lines := snapshot.buffers[0].text.split('\n')
	return if row >= 0 && row < lines.len { lines[row].len } else { 0 }
}

fn core_whitespace(snapshot &MultiBufferSnapshot, anchor Anchor) bool {
	point := core_point(snapshot, anchor)
	start := core_point_anchor(snapshot, Point{ row: point.row, column: 0 })
	for i := core_offset(snapshot, start); i < core_offset(snapshot, anchor); i++ {
		if snapshot.buffers[0].text[i] != ` ` && snapshot.buffers[0].text[i] != `\t` {
			return false
		}
	}
	return true
}

fn core_indent(_ &MultiBufferSnapshot, _ int) ?int { return 2 }

fn core_display_row(position_map &PositionMap, anchor Anchor) int {
	return core_point(&position_map.snapshot, anchor).row
}

fn core_scroll(anchor ScrollAnchor, _ &PositionMap) ScrollAnchor { return anchor }

fn core_ai_disabled(snapshot &BufferSnapshot) bool { return snapshot.text == 'disabled-ai' }

fn core_scope_settings(snapshot &BufferSnapshot, _ Anchor) ScopeSettings {
	return ScopeSettings{
		owners:                    snapshot.owners.clone()
		show_predictions:          snapshot.text != 'disabled-language'
		preview_requires_modifier: snapshot.text == 'subtle'
		disabled_scopes:           ['comment']
		scope_name:                if snapshot.text == 'disabled-scope' {
			'comment'
		} else {
			'code'
		}
		has_scope_name:            true
		file_enabled:              snapshot.text != 'disabled-file'
	}
}

fn core_enabled(provider &Provider, _ &BufferSnapshot, _ Anchor) bool {
	return provider.name != 'disabled'
}

fn core_suggest(provider &Provider, snapshot &BufferSnapshot, anchor Anchor) ?Suggestion {
	match provider.name {
		'none', 'disabled' { return none }
		'jump' {
			return Suggestion{ kind: .jump, id: 'jump-id'.to_owned(), has_id: true, snapshot: snapshot.clone(), target: core_anchor(1) }
		}
		'insertion', 'tab', 'no-jump' {
			return Suggestion{ id: 'local-id'.to_owned(), has_id: true, edits: [Edit{ range: AnchorRange{ start: anchor, end: anchor }, text: arc.new('hello\nworld'.to_owned()) }], edit_preview: [EditPreview{ start_row: 0, end_row: 1 }] }
		}
		'replacement' {
			return Suggestion{ edits: [Edit{ range: AnchorRange{ start: core_anchor(0), end: core_anchor(2) }, text: arc.new('XY\nZ'.to_owned()) }] }
		}
		'deletion' {
			return Suggestion{ edits: [Edit{ range: AnchorRange{ start: core_anchor(0), end: core_anchor(2) }, text: arc.new(''.to_owned()) }] }
		}
		'far' {
			offset := snapshot.text.index('target') or { 0 }
			return Suggestion{ edits: [Edit{ range: AnchorRange{ start: core_anchor(offset), end: core_anchor(offset) }, text: arc.new('next'.to_owned()) }] }
		}
		'invalid' {
			return Suggestion{ edits: [Edit{ range: AnchorRange{ start: Anchor{ id: 1000, buffer_id: 2 }, end: Anchor{ id: 1000, buffer_id: 2 } }, text: arc.new('invalid'.to_owned()) }] }
		}
		else { panic('unexpected test provider ${provider.name}') }
	}
}

fn core_refresh(_ &Provider, _ &BufferSnapshot, _ Anchor, duration u64, _ RequestTrigger) {
	assert duration == 0 || duration == 150
}

fn core_accept(_ &Provider) {}

fn core_discard(_ &Provider, _ DiscardReason) {}

fn core_did_show(_ &Provider, _ SuggestionDisplayType) {}

fn core_debounce(_ &string) u64 { return 150 }

fn core_observe(_ &Provider, target arc.Weak[NativeResource]) !ProviderObservation {
	return ProviderObservation{ target: target }
}

fn core_bindings(editor &Editor, granularity Granularity) []KeyBinding {
	if editor.snapshot.buffers[0].text == 'no-bindings' { return []KeyBinding{} }
	if editor.snapshot.buffers[0].text == 'unmodified-only' {
		return [KeyBinding{ keystrokes: [Keystroke{ key: 'Tab'.to_owned() }] }]
	}
	return match granularity {
		.full {
			[
				KeyBinding{ keystrokes: [Keystroke{ key: 'Tab'.to_owned(), modifiers: Modifiers{ shift: true } }] },
				KeyBinding{ keystrokes: []Keystroke{} },
				KeyBinding{ keystrokes: [Keystroke{ key: 'Tab'.to_owned() }] },
			]
		}
		.word {
			[KeyBinding{ keystrokes: [Keystroke{ key: 'Right'.to_owned(), modifiers: Modifiers{ control: true } }] }]
		}
		.line {
			[KeyBinding{ keystrokes: [Keystroke{ key: 'Right'.to_owned(), modifiers: Modifiers{ alt: true } }] }]
		}
	}
}

fn core_theme() ThemeStatus {
	return ThemeStatus{ predictive: 'predictive'.to_owned(), created_background: 'created'.to_owned(), deleted_background: 'deleted'.to_owned(), highlighted_line_background: 'line'.to_owned() }
}

fn core_highlight(_ &BufferSnapshot, edits &[]Edit, _ &EditPreview, deletions bool) HighlightedText {
	mut text := ''.to_owned()
	for edit in *edits { text += edit.text.get().clone() }
	return HighlightedText{
		text:       text
		highlights: if deletions {
			[HighlightSpan{ style_id: 9 }]
		} else {
			[]HighlightSpan{}
		}
	}
}

fn core_alphabetic(character rune) bool {
	return (character >= `a` && character <= `z`) || (character >= `A` && character <= `Z`) || character in [
		`é`,
		`λ`,
		`Ж`,
		`你`,
		rune(0x0345),
	]
}

fn core_character_whitespace(character rune) bool {
	return character in [` `, `\t`, `\n`, `\r`, rune(0x2003)]
}

fn core_now() i64 { return 1000 }

fn core_telemetry(_ &NativeResource, effect Effect) ! {
	assert effect.kind == .telemetry
	assert effect.file_extension == 'rs'
	assert effect.has_file_extension
}

fn core_effect(mut editor Editor, effect Effect) ! {
	match effect.kind {
		.hide_context_menu {
			editor.menu_visible = false
			editor.menu_kind = .none
		}
		.select { editor.selection = Selection{ start: effect.target, end: effect.target } }
		.edit {
			mut text := editor.snapshot.buffers[0].text.clone()
			mut inserted := 0
			for i := effect.edits.len - 1; i >= 0; i-- {
				start := core_offset(&editor.snapshot, effect.edits[i].range.start)
				end := core_offset(&editor.snapshot, effect.edits[i].range.end)
				part := effect.edits[i].text.get()
				text = text[..start] + *part + text[end..]
				inserted += part.len - (end - start)
			}
			version := editor.snapshot.buffers[0].version + u64(int_max(inserted, 0))
			editor.snapshot = core_snapshot(text, version)
			editor.last_transaction_id = (editor.last_transaction_id or { u64(0) }) + 1
		}
		.replace_selections {
			start := core_offset(&editor.snapshot, editor.selection.start)
			end := core_offset(&editor.snapshot, editor.selection.end)
			text := editor.snapshot.buffers[0].text[..start] + effect.text + editor.snapshot.buffers[0].text[end..]
			editor.snapshot = core_snapshot(text, 0)
			editor.selection = Selection{ start: core_anchor(start + effect.text.len), end: core_anchor(start + effect.text.len) }
		}
		else {}
	}
	editor.native_events << effect
}

fn core_release_path(id u64) string {
	return os.join_path(os.temp_dir(), 'editor_prediction_release_${id}')
}

fn core_reset_release(id u64) { os.rm(core_release_path(id)) or {} }

fn core_release(id u64) {
	path := core_release_path(id)
	assert !os.exists(path)
	os.write_file(path, 'released') or { panic(err) }
}

fn core_find_path(_ &NativeResource, path &string) ?string {
	if path.starts_with('/work/') { return path.clone() }
	return none
}

fn core_open(workspace &NativeResource, _ &string) !NativeResource {
	return NativeResource{ id: workspace.id + 100, release: core_release }
}

fn core_await(task &NativeResource) !NativeOpenResult {
	return NativeOpenResult{ is_editor: true, editor: NativeResource{ id: task.id + 100, release: core_release } }
}

fn core_navigate(_ &NativeResource, target Point) ! {
	assert target.row == 0
	return error('native editor closed during continuation')
}

fn core_detach(task OpenEditorTask) { task.wait() or { panic(err) } }

fn core_host() Host {
	return Host{ map_position: core_position, map_range_to_buffer: core_map_range, map_buffer_range: core_map_range, anchor_in_excerpt: core_excerpt, anchor_offset: core_offset, anchor_point: core_point, buffer_anchor_point: core_buffer_point, anchor_before: core_point_anchor, anchor_after: core_point_anchor, anchor_after_offset: core_offset_anchor, bias_right: core_bias, line_len: core_line_len, line_whitespace_upto: core_whitespace, suggested_indent: core_indent, display_row: core_display_row, resolve_scroll: core_scroll, ai_disabled: core_ai_disabled, scope_settings: core_scope_settings, provider_enabled: core_enabled, provider_suggest: core_suggest, provider_refresh: core_refresh, provider_accept: core_accept, provider_discard: core_discard, provider_did_show: core_did_show, debounce_millis: core_debounce, observe: core_observe, bindings: core_bindings, theme: core_theme, highlight_edits: core_highlight, effect: core_effect, telemetry: core_telemetry, is_alphabetic: core_alphabetic, is_whitespace: core_character_whitespace, now_millis: core_now, find_project_path: core_find_path, open_path: core_open, await_open: core_await, navigate: core_navigate, detach_task: core_detach, file_name: core_file_name, debug_path: core_debug_path }
}

fn core_provider(name string, show_in_menu bool, subtle bool) arc.Arc[Provider] {
	return arc.new(Provider{ name: name, show_in_menu: show_in_menu, show_tab_accept_marker: subtle, supports_jump: true })
}

fn core_prediction(text string, start int, end int, cursor ?PredictedCursor) PredictionState {
	return PredictionState{ completion_id: 'accepted-id'.to_owned(), has_completion_id: true, completion: Prediction{ kind: .edit, edits: [Edit{ range: AnchorRange{ start: core_anchor(start), end: core_anchor(end) }, text: arc.new(text) }], cursor_position: cursor } }
}

fn test_core_styles_and_mapped_highlight_input() {
	println(@FN)
	host := core_host()
	theme := core_theme()
	styles := make_suggestion_styles(&theme)
	assert styles.insertion.color == 'predictive' && styles.whitespace.background_color == 'created'
	snapshot := core_snapshot('ab'.to_owned(), 0)
	edits := [
		Edit{ range: AnchorRange{ start: core_anchor(0), end: core_anchor(1) }, text: arc.new('valid'.to_owned()) },
		Edit{ range: AnchorRange{ start: Anchor{ buffer_id: 9 }, end: Anchor{ buffer_id: 9 } }, text: arc.new('filtered'.to_owned()) },
	]
	preview := EditPreview{}
	result := edit_prediction_edit_text(&snapshot.buffers[0], &edits, &preview, true, &snapshot, &host)
	assert result.text == 'valid' && result.highlights[0].style_id == 9
}

fn test_core_unicode_partial_text_and_inclusive_line() {
	println(@FN)
	host := core_host()
	word := 'éλЖ你ͅabc, next'.to_owned()
	assert partial_insertion_text(&word, .word, &host) == 'éλЖ你ͅabc'
	punctuation := '  ,!?éabc'.to_owned()
	assert partial_insertion_text(&punctuation, .word, &host) == '  ,!?'
	line := 'first\nsecond'.to_owned()
	assert partial_insertion_text(&line, .line, &host) == 'first\n'
	empty := ''.to_owned()
	assert partial_insertion_text(&empty, .line, &host) == ''
}

fn test_core_keybind_precedence_fallback_and_modifier_gating() {
	println(@FN)
	host := core_host()
	mut editor := core_editor('text'.to_owned())
	assert !editor.accept_edit_prediction_keystroke(.full, &host)[0].modifiers.modified()
	assert editor.preview_edit_prediction_keystroke(&host)[0].modifiers.shift
	editor.settings = PredictionSettings{ enabled: true, preview_requires_modifier: true }
	assert editor.edit_prediction_keybind_display(.inline, &host).action == .preview
	assert editor.edit_prediction_preview_modifiers_held(&Modifiers{ control: true }, &host)
	assert editor.edit_prediction_preview_modifiers_held(&Modifiers{ alt: true }, &host)
	assert !editor.edit_prediction_preview_modifiers_held(&Modifiers{ shift: true, control: true }, &host)
	editor.menu_kind = .other
	editor.menu_visible = true
	assert !editor.edit_prediction_preview_modifiers_held(&Modifiers{ shift: true }, &host)
	editor.menu_kind = .completions
	assert editor.edit_prediction_preview_modifiers_held(&Modifiers{ shift: true }, &host)
	editor.snapshot = core_snapshot('unmodified-only'.to_owned(), 0)
	assert editor.edit_prediction_keybind_display(.inline, &host).missing_accept_keystroke
	assert !editor.edit_prediction_keybind_display(.cursor_popover_compact, &host).missing_accept_keystroke
	editor.preview = PredictionPreview{ released_fast: true }
	assert editor.edit_prediction_keybind_display(.cursor_popover_compact, &host).show_hold_label
}

fn test_core_settings_and_refresh_gates() {
	println(@FN)
	host := core_host()
	mut editor := core_editor('text'.to_owned())
	editor.providers = [core_provider('none'.to_owned(), true, false)]
	assert editor.edit_predictions_enabled_at_cursor(&host)
	assert editor.refresh_edit_prediction(true, true, .explicit, &host)!
	editor.read_only = true
	assert !editor.edit_predictions_enabled_at_cursor(&host)
	editor.read_only = false
	editor.following_leader = true
	assert !editor.refresh_edit_prediction(false, true, .explicit, &host)!
	editor.following_leader = false
	editor.focused = false
	assert !editor.refresh_edit_prediction(false, false, .explicit, &host)!
	assert editor.refresh_edit_prediction(false, true, .explicit, &host)!
	editor.focused = true
	editor.snapshot = core_snapshot('disabled-ai'.to_owned(), 0)
	editor.update_edit_prediction_settings(&host)!
	assert !editor.settings.enabled
	for text in ['disabled-scope', 'disabled-language'] {
		editor.snapshot = core_snapshot(text.clone(), 0)
		editor.update_edit_prediction_settings(&host)!
		assert !editor.settings.enabled
	}
	editor.snapshot = core_snapshot('disabled-file'.to_owned(), 0)
	assert !editor.edit_predictions_enabled_at_cursor(&host)
	editor.snapshot = core_snapshot('subtle'.to_owned(), 0)
	editor.update_edit_prediction_settings(&host)!
	assert editor.settings.enabled && editor.settings.show_in_menu && editor.settings.preview_requires_modifier
	editor.set_show_edit_predictions(false, &host)!
	assert !editor.settings.enabled
	editor.toggle_edit_predictions(&host)!
	assert editor.show_override == none && editor.settings.enabled
}

fn test_core_visibility_inlays_diff_jump_and_invalid_mapping() {
	println(@FN)
	host := core_host()
	mut editor := core_editor('abc'.to_owned())
	editor.providers = [core_provider('insertion'.to_owned(), false, false)]
	assert editor.update_visible_edit_prediction(&host)!
	assert editor.active[0].completion.kind == .edit
	assert editor.active[0].completion.display_mode == .inline
	assert editor.active[0].inlay_ids == [u64(0)] && editor.next_inlay_id == 1
	assert editor.native_events[0].inlays[0].text.get().clone() == 'hello\nworld'
	editor.providers = [core_provider('replacement'.to_owned(), false, false)]
	assert editor.update_visible_edit_prediction(&host)!
	assert editor.active[0].completion.display_mode == .diff_popover && editor.active[0].inlay_ids.len == 0
	assert editor.native_events[editor.native_events.len - 2].kind == .highlight_text
	editor.providers = [core_provider('tab'.to_owned(), false, true)]
	assert editor.update_visible_edit_prediction(&host)!
	assert editor.active[0].completion.display_mode == .tab_accept
	editor.providers = [core_provider('jump'.to_owned(), false, false)]
	assert editor.update_visible_edit_prediction(&host)!
	assert editor.active[0].completion.kind == .move_outside && editor.active[0].invalidation_range == none
	editor.providers = [core_provider('invalid'.to_owned(), false, false)]
	assert !editor.update_visible_edit_prediction(&host)!
	assert editor.active.len == 0 && editor.stale.len == 1
}

fn test_core_far_jump_and_inclusive_invalidation_bounds() {
	println(@FN)
	host := core_host()
	mut editor := core_editor('a\nb\nc\nd\ne\nf\ntarget\nz'.to_owned())
	editor.providers = [core_provider('far'.to_owned(), false, false)]
	assert editor.update_visible_edit_prediction(&host)!
	assert editor.active[0].completion.kind == .move_within
	range := editor.active[0].invalidation_range or { panic('missing range') }
	assert core_offset(&editor.snapshot, range.start) == 0
	editor.selection = Selection{ start: range.end, end: range.end }
	assert editor.update_visible_edit_prediction(&host)!
	editor.selection = Selection{ start: core_anchor(editor.snapshot.len + 1), end: core_anchor(editor.snapshot.len + 1) }
	assert !editor.update_visible_edit_prediction(&host)!
	assert editor.active.len == 0
}

fn test_core_ime_selection_and_menu_precedence() {
	println(@FN)
	host := core_host()
	mut editor := core_editor('abc'.to_owned())
	editor.providers = [core_provider('insertion'.to_owned(), false, false)]
	assert editor.update_visible_edit_prediction(&host)!
	editor.ime_transaction = true
	assert !editor.update_visible_edit_prediction(&host)!
	assert editor.active.len == 0 && editor.stale.len == 1
	editor.ime_transaction = false
	editor.menu_kind = .other
	assert !editor.update_visible_edit_prediction(&host)!
	editor.menu_kind = .none
	editor.selection = Selection{ start: core_anchor(0), end: core_anchor(1) }
	assert !editor.update_visible_edit_prediction(&host)!
	editor.selection = Selection{ start: core_anchor(2), end: core_anchor(2) }
	editor.snapshot = core_snapshot('  abc'.to_owned(), 0)
	assert editor.update_visible_edit_prediction(&host)!
	assert !editor.in_leading_whitespace
}

fn test_core_stale_shared_payload_lifecycle() {
	println(@FN)
	host := core_host()
	shared_text := arc.new('shared'.to_owned())
	mut editor := core_editor('abc'.to_owned())
	editor.active = [PredictionState{ completion: Prediction{ edits: [Edit{ range: AnchorRange{ start: core_anchor(0), end: core_anchor(0) }, text: shared_text.clone() }] }, inlay_ids: [u64(8)] }]
	assert shared_text.strong_count() == 2
	assert editor.take_active_edit_prediction(true, &host)!
	assert shared_text.strong_count() == 2 && editor.stale.len == 1
	assert !editor.take_active_edit_prediction(false, &host)!
	assert shared_text.strong_count() == 1
}

fn test_core_partial_acceptance_unicode_and_fallback() {
	println(@FN)
	host := core_host()
	mut editor := core_editor('abc'.to_owned())
	editor.active = [core_prediction('éλ word'.to_owned(), 0, 0, none)]
	editor.accept_next_word_edit_prediction(&host)!
	assert editor.snapshot.buffers[0].text == 'éλabc'
	assert editor.native_events[0].kind == .input_handled && editor.native_events[0].text == 'éλ'
	editor.active = [core_prediction('line\nrest'.to_owned(), 4, 4, none)]
	editor.accept_next_line_edit_prediction(&host)!
	assert editor.snapshot.buffers[0].text == 'éλline\nabc'
	editor.active = [core_prediction('Z'.to_owned(), 0, 1, none)]
	editor.accept_next_word_edit_prediction(&host)!
	assert editor.snapshot.buffers[0].text.starts_with('Z')
	assert editor.native_events.any(it.kind == .edit)
}

fn test_core_full_acceptance_tracks_anchor_and_records_transaction() {
	println(@FN)
	host := core_host()
	mut editor := core_editor('abc'.to_owned())
	editor.active = [core_prediction('X'.to_owned(), 3, 3, none)]
	editor.accept_edit_prediction(&host)!
	assert editor.snapshot.buffers[0].text == 'abcX'
	assert core_offset(&editor.snapshot, editor.selection.head()) == 4
	assert editor.native_events.any(it.kind == .selection_history && it.transaction_id == 1)
	editor.active = [core_prediction('Y'.to_owned(), 4, 4, PredictedCursor{ anchor: core_anchor(0), offset: 99 })]
	editor.accept_edit_prediction(&host)!
	assert editor.snapshot.buffers[0].text == 'abcXY'
	assert core_offset(&editor.snapshot, editor.selection.head()) == editor.snapshot.len
	assert editor.native_events.filter(it.kind == .selection_history).len == 2
}

fn test_core_jump_preview_restore_and_partial_selection_rules() {
	println(@FN)
	host := core_host()
	mut editor := core_editor('a\nb\nc\nd\ne'.to_owned())
	editor.settings = PredictionSettings{ enabled: true, preview_requires_modifier: true }
	editor.preview = PredictionPreview{ active: true, since_millis: 900 }
	editor.position_maps = [PositionMap{ visible_rows: RowRange{ start: 0, end: 2 }, scroll_anchor: ScrollAnchor{ id: 7, x: 3, y: 4 }, snapshot: editor.snapshot.clone() }]
	editor.active = [PredictionState{ completion: Prediction{ kind: .move_within, target: core_anchor(8) } }]
	editor.accept_edit_prediction(&host)!
	assert editor.preview.previous_scroll_positions.len == 1
	assert editor.native_events[0].kind == .highlight_rows && editor.native_events[1].kind == .autoscroll_fit
	editor.update_edit_prediction_preview(&Modifiers{}, &host)!
	assert editor.preview.released_too_fast()
	assert editor.native_events.any(it.kind == .set_scroll_position && it.x == 3 && it.y == 4)
	editor.active = [PredictionState{ completion: Prediction{ kind: .move_within, target: core_anchor(8) } }]
	editor.selection_count = 2
	before := editor.native_events.len
	editor.accept_next_word_edit_prediction(&host)!
	assert editor.native_events.len == before
	editor.selection_count = 1
	editor.accept_next_word_edit_prediction(&host)!
	assert editor.selection.head() == core_anchor(8)
	editor.position_maps = [PositionMap{ visible_rows: RowRange{ start: 0, end: 5 }, snapshot: editor.snapshot.clone() }]
	before_unfold := editor.native_events.len
	editor.accept_edit_prediction(&host)!
	assert editor.native_events[before_unfold].kind == .unfold
	assert editor.native_events[before_unfold].inclusive && !editor.native_events[before_unfold].autoscroll
}

fn test_core_cursor_preview_multiline_and_single_deletion() {
	println(@FN)
	host := core_host()
	mut editor := core_editor('a\nb\nc'.to_owned())
	mut one := core_prediction(''.to_owned(), 0, 2, none)
	one = PredictionState{ completion: Prediction{ edits: one.completion.edits.clone(), snapshot: editor.snapshot.buffers[0].clone() } }
	assert !editor.edit_prediction_cursor_popover_prefers_preview(&one, &host)
	more := PredictionState{ completion: Prediction{ edits: [Edit{ range: AnchorRange{ start: core_anchor(0), end: core_anchor(4) }, text: arc.new(''.to_owned()) }], snapshot: editor.snapshot.buffers[0].clone() } }
	assert editor.edit_prediction_cursor_popover_prefers_preview(&more, &host)
	editor.active = [more.clone()]
	assert editor.edit_prediction_keybind_display(.cursor_popover_expanded, &host).action == .preview
}

fn core_task_scope(owner &arc.Arc[NativeResource], host &Host, await_completion bool) {
	snapshot := core_snapshot('abc'.to_owned(), 0)
	if await_completion {
		task := open_editor_at_anchor(&snapshot.buffers[0], core_anchor(1), owner, host)
		assert owner.strong_count() == 2
		task.wait() or { panic(err) }
	} else {
		task := open_editor_at_anchor(&snapshot.buffers[0], core_anchor(1), owner, host)
		assert owner.strong_count() == 2
		assert task.error_text.len == 0
	}
}

fn test_core_pending_task_owns_workspace_and_releases_on_cancel_or_completion() {
	println(@FN)
	host := core_host()
	core_reset_release(7100)
	core_reset_release(7200)
	core_reset_release(7300)
	owner := arc.new(NativeResource{ id: 7100, release: core_release })
	core_task_scope(&owner, &host, false)
	assert owner.strong_count() == 1
	assert os.exists(core_release_path(7200)) && !os.exists(core_release_path(7300))
	core_reset_release(7200)
	core_task_scope(&owner, &host, true)
	assert owner.strong_count() == 1
	assert os.exists(core_release_path(7200)) && os.exists(core_release_path(7300))
	missing_snapshot := BufferSnapshot{ has_file: false }
	task := open_editor_at_anchor(&missing_snapshot, core_anchor(0), &owner, &host)
	task.wait() or {
		assert err.msg() == 'project path not found for edit prediction target None'
		assert owner.strong_count() == 1
		return
	}
	assert false
}

fn core_editor_observation_scope(owner &arc.Arc[Provider], host &Host) arc.Weak[NativeResource] {
	mut editor := core_editor('abc'.to_owned())
	editor.set_edit_prediction_provider([owner.clone()], .explicit, host) or { panic(err) }
	assert owner.strong_count() == 2
	assert editor.lifetime.strong_count() == 1
	assert editor.observations.len == 1
	weak := editor.lifetime.downgrade()
	provider_owner := editor.edit_prediction_provider() or { panic('missing provider') }
	assert provider_owner.get().name == 'none' && owner.strong_count() == 3
	return weak
}

fn test_core_subscription_weak_target_and_provider_owner_cleanup() {
	println(@FN)
	host := core_host()
	owner := core_provider('none'.to_owned(), false, false)
	weak := core_editor_observation_scope(&owner, &host)
	assert owner.strong_count() == 1
	assert weak.upgrade() == none
}

fn core_file_name(snapshot &BufferSnapshot) string { return snapshot.file_path.all_after_last('/') }

fn core_debug_path(snapshot &BufferSnapshot) string { return 'Some("${snapshot.file_path}")' }

fn core_snapshot_owner_scope(owner &arc.Arc[NativeResource], host &Host) {
	mut editor := core_editor('abc'.to_owned())
	editor.providers = [core_provider('none'.to_owned(), false, false)]
	editor.snapshot = MultiBufferSnapshot{ owners: [owner.clone()], len: 3, max_row: 0, buffers: [BufferSnapshot{ owners: [owner.clone()], buffer_id: 1, text: 'abc'.to_owned(), has_file: true, file_path: '/work/example.rs'.to_owned() }] }
	assert owner.strong_count() == 3
	assert editor.edit_predictions_enabled_at_cursor(host)
	assert owner.strong_count() == 3
	editor.update_edit_prediction_settings(host) or { panic(err) }
	assert owner.strong_count() == 3
	editor.refresh_edit_prediction(false, true, .explicit, host) or { panic(err) }
	assert owner.strong_count() == 3
}

fn test_core_native_snapshot_and_settings_owners_release_once() {
	println(@FN)
	host := core_host()
	owner := arc.new(NativeResource{})
	core_snapshot_owner_scope(&owner, &host)
	assert owner.strong_count() == 1
}

fn core_native_filename(_ &BufferSnapshot) string { return '.config.v'.to_owned() }

fn core_native_telemetry(_ &NativeResource, event Effect) ! {
	assert event.file_extension == 'v' && event.has_file_extension
	assert event.text == 'Edit Prediction Discarded' && !event.accepted
}

fn core_escaped_path_debug(_ &BufferSnapshot) string { return 'Some("a\\"b\\\\c")'.to_owned() }

fn core_no_project_path(_ &NativeResource, _ &string) ?string { return none }

fn test_core_native_filename_and_debug_path_adapters() {
	println(@FN)
	host := Host{ ...core_host(), file_name: core_native_filename, telemetry: core_native_telemetry, debug_path: core_escaped_path_debug, find_project_path: core_no_project_path }
	mut editor := core_editor('abc'.to_owned())
	editor.providers = [core_provider('none'.to_owned(), false, false)]
	id := 'prediction'.to_owned()
	editor.report_edit_prediction_event(&id, true, false, &host)!
	owner := arc.new(NativeResource{})
	task := open_editor_at_anchor(&editor.snapshot.buffers[0], core_anchor(0), &owner, &host)
	task.wait() or {
		assert err.msg() == 'project path not found for edit prediction target Some("a\\"b\\\\c")'
		return
	}
	assert false
}
