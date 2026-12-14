module settingsinput

struct Confirmation {
	id    u64
	value ?string
}

struct Recorder {
mut:
	records []Confirmation
}

fn (mut recorder Recorder) confirm(id u64, value ?string) {
	recorder.records << Confirmation{ id: id, value: value }
}

fn node_id(index u64) u64 { return index + 100 }

fn test_unicode_text_runs_and_boundary_positions() {
	text := 'a'.repeat(255) + ' béta_世界🙂'
	result := build_a11y_text_runs(&text, 255, uint(text.len + 999), node_id)
	assert result.runs.len == 2
	assert result.runs[0].value.len == 255
	assert result.runs[0].word_starts == [u8(0)]
	assert result.runs[0].next_on_line or { u64(0) } == 101
	assert result.runs[1].previous_on_line or { u64(0) } == 100
	assert result.runs[1].word_starts == [u8(1)]
	assert result.runs[1].character_lengths == [u8(1), 1, 2, 1, 1, 1, 3, 3, 4]
	assert result.selection.anchor == TextPosition{ node: 100, character_index: 255 }
	assert result.selection.focus == TextPosition{ node: 101, character_index: 9 }
	assert a11y_text_position(510, node_id) == TextPosition{ node: 101, character_index: 255 }
	assert is_word_char(`é`) && is_word_char(`世`) && is_word_char(`_`)
	assert !is_word_char(`🙂`)
}

fn test_empty_runs_and_non_boundary_offsets() {
	empty := ''
	result := build_a11y_text_runs(&empty, 999, 999, node_id)
	assert result.runs.len == 1
	assert result.runs[0].value == ''
	assert result.selection.anchor.character_index == 0
	text := 'é🙂z'
	assert char_index_for_byte(&text, 0) == 0
	assert char_index_for_byte(&text, 1) == 1
	assert char_index_for_byte(&text, 2) == 1
	assert char_index_for_byte(&text, 3) == 2
	assert char_index_for_byte(&text, 999) == 3
}

fn test_keyed_reconciliation_preserves_focused_edits() {
	mut host := FieldHost{}
	key := 'setting'
	first := new_field(key.clone()).with_initial_text('old').action_slot('delete'.repeat(2)).render(mut host)
	assert first.editor.get().id == 1
	assert first.editor.strong_count() == 2
	assert first.action_slot or { '' } == 'deletedelete'
	host.set_focused(&key, true)
	host.set_text(&key, 'unsaved')
	second := new_field(key.clone()).with_initial_text('remote').render(mut host)
	assert second.editor.get().id == first.editor.get().id
	host.flush_deferred()
	assert host.text(&key) or { '' } == 'unsaved'
	host.set_focused(&key, false)
	_ := new_field(key.clone()).with_initial_text('remote').render(mut host)
	assert host.text(&key) or { '' } == 'unsaved'
	owners_before_flush := first.editor.strong_count()
	host.flush_deferred()
	assert first.editor.strong_count() == owners_before_flush
	assert host.text(&key) or { '' } == 'remote'
	_ := new_field(key.clone()).with_initial_text('remote').render(mut host)
	host.flush_deferred()
	assert host.text(&key) or { '' } == 'remote'
}

fn test_a11y_freezes_on_focus_and_resyncs_on_blur() {
	mut host := FieldHost{ a11y_active: true }
	key := 'name'
	first := new_field(key.clone()).with_initial_text('first').with_placeholder('Name').render(mut host)
	assert first.label or { '' } == 'Name'
	assert first.a11y.frozen_value == 'first'
	host.set_focused(&key, true)
	host.set_text(&key, 'typing')
	host.set_selection(&key, 2, 6)
	live := text_field_a11y_state(&key, mut host)
	assert live.frozen_value == 'first'
	runs := live.live_runs or { panic('a11y runs') }
	assert runs.runs[0].value == 'typing'
	assert runs.selection.focus.character_index == 6
	host.set_focused(&key, false)
	assert text_field_a11y_state(&key, mut host).frozen_value == 'typing'
	host.a11y_active = false
	inactive := text_field_a11y_state(&key, mut host)
	assert inactive.frozen_value == ''
	assert inactive.live_runs == none
}

fn test_confirm_clear_and_accessibility_events() {
	mut host := FieldHost{}
	mut sink := Recorder{}
	key := 'name'
	first := new_field(key.clone()).on_confirm(ConfirmHandler{ id: 9 }).display_clear_button().display_confirm_button().clear_on_confirm().render(mut host)
	host.set_focused(&key, true)
	host.set_text(&key, 'value')
	view := new_field(key.clone()).on_confirm(ConfirmHandler{ id: 9 }).display_clear_button().display_confirm_button().clear_on_confirm().render(mut host)
	assert view.confirm_visible && view.clear_visible
	assert first.editor.strong_count() == 3
	assert confirm_handler_count(&view.confirm_action) == 2
	assert view.confirm_action.dispatch(mut host, none, mut sink)
	assert first.editor.strong_count() == 3
	assert confirm_handler_count(&view.confirm_action) == 2
	assert sink.records.len == 1
	assert sink.records[0].value or { '' } == 'value'
	assert host.text(&key) or { 'x' } == ''
	assert first.set_value_action.dispatch(mut host, 'accessibility', mut sink)
	assert host.text(&key) or { '' } == 'accessibility'
	assert sink.records.len == 2
	assert first.clear_action.dispatch(mut host, none, mut sink)
	assert sink.records.len == 2
	assert first.set_value_action.dispatch(mut host, '', mut sink)
	assert sink.records[2].value == none
	assert !first.set_value_action.dispatch(mut host, none, mut sink)
	assert first.editor.strong_count() == 3
	assert confirm_handler_count(&first.confirm_action) == 2
}

fn test_focus_out_keeps_empty_some_and_handler_alive() {
	mut host := FieldHost{}
	mut sink := Recorder{}
	key := 'plain'
	view := new_field(key.clone()).on_confirm(ConfirmHandler{ id: 42 }).render(mut host)
	assert confirm_handler_count(&view.confirm_action) == 3
	host.focus_out(&key, mut sink)
	host.focus_out(&key, mut sink)
	assert sink.records.len == 2
	assert sink.records[0].value != none
	assert sink.records[0].value or { 'fallback' } == ''
	assert sink.records[1].id == 42
	assert confirm_handler_count(&view.confirm_action) == 3
}

fn detached_action(mut host FieldHost) FieldAction {
	view := new_field('gone').on_confirm(ConfirmHandler{ id: 9 }).render(mut host)
	mut sink := Recorder{}
	assert view.confirm_action.dispatch(mut host, none, mut sink)
	return view.confirm_action.clone()
}

fn test_weak_actions_do_not_revive_removed_editors() {
	mut host := FieldHost{}
	mut sink := Recorder{}
	action := detached_action(mut host)
	key := 'gone'
	host.remove(&key)
	assert action.editor.upgrade() == none
	assert !action.dispatch(mut host, none, mut sink)
	assert sink.records.len == 0
}

fn confirm_handler_count(action &FieldAction) u64 {
	if action.handler != none { return action.handler.strong_count() }
	return 0
}
