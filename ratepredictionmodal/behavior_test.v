module ratepredictionmodal

import sync.arc

struct TestHost {
mut:
	next_id  u64 = 100
	requests []Request
}

fn (mut host TestHost) invoke(request Request) !Reply {
	op := request.operation
	host.requests << request
	if op in [.new_editor, .new_buffer, .new_diff, .new_markdown, .subscribe_buffer, .observe,
		.new_focus, .try_global] {
		host.next_id++
		return Reply{ handles: [resource(host.next_id)], flag: true }
	}
	return Reply{ flag: true }
}

fn (mut host TestHost) build_result(prediction &Prediction) !Preview {
	mut text := prediction.snapshot.get().text.clone()
	for i := prediction.edits.len - 1; i >= 0; i-- {
		edit := &prediction.edits[i]
		text = text[..edit.range.start] + edit.text + text[edit.range.end..]
	}
	return Preview{ text: text }
}

fn (mut host TestHost) anchor_to_result(prediction &Prediction, anchor int) int {
	mut result := anchor
	for edit in prediction.edits {
		if edit.range.end <= anchor {
			result += edit.text.len - (edit.range.end - edit.range.start)
		}
	}
	return result
}

fn (mut host TestHost) current_editable_text(prediction &Prediction, range Range) !string {
	clipped := clamp_range(&prediction.buffer.get().text, range)
	return prediction.buffer.get().text[clipped.start..clipped.end]
}

fn (mut host TestHost) unified_diff(before &string, after &string) !string {
	if *before == *after { return '' }
	return '@@ -1 +1 @@\n-${*before}\n+${*after}\n'
}

fn make_prediction(id string, has_edit bool) Prediction {
	return Prediction{
		id:              id
		snapshot:        snapshot('hello\nworld', 'a.v')
		buffer:          snapshot('HELLO\nworld', 'a.v')
		inputs:          arc.new(Inputs{ version: .v2, events: ['changed a.v\n'], cursor_path: 'a.v', cursor_excerpt: 'hello', cursor_offset: 2 })
		edits:           if has_edit {
			[Edit{ range: Range{ start: 0, end: 5 }, text: 'hallo' }]
		} else {
			[]Edit{}
		}
		editable_range:  Range{ start: 0, end: 5 }
		cursor_position: CursorPosition{ anchor: 5 }
		trigger:         .buffer_edit
	}
}

fn make_store() Store {
	return Store{
		identity:    resource(1)
		predictions: [make_prediction('one', true), make_prediction('empty', false),
			make_prediction('two', true)]
	}
}

fn test_utf8_cursor_excerpt_offsets_and_v3_fallback() {
	text := 'aéz'
	assert floor_char_boundary(&text, 2) == 1
	assert ceil_char_boundary(&text, 2) == 3
	assert ceil_char_boundary(&text, text.len) == text.len
	assert ceil_char_boundary(&text, text.len + 10) == text.len
	empty := ''
	assert ceil_char_boundary(&empty, 0) == 0
	assert ceil_char_boundary(&empty, 10) == 0
	mut out := TextBuffer{}
	path := 'a.v'
	write_cursor_excerpt(mut out, &path, &text, 2)
	assert out.text == '## Cursor Excerpt\n\n```a.v\na<CURSOR>éz\n```\n\n'
	excerpt := RelatedExcerpt{ text: 'first\naéz\n', row_range: Range{ start: 5, end: 8 } }
	assert offset_for_position_in_excerpt(&excerpt, Point{ row: 6, column: 2 }) == ?int(7)
	assert offset_for_position_in_excerpt(&excerpt, Point{ row: 4 }) == none
	assert offset_for_position_in_excerpt(&excerpt, Point{ row: 10 }) == none
	mut missing := TextBuffer{}
	write_zeta3_cursor_excerpt(mut missing, &Inputs{ version: .v3, cursor_path: 'b.v', cursor_position: Point{ row: 2, column: 3 } })
	assert missing.text.contains('No current-file excerpt found for `b.v` at row 2, column 3.')
}

fn test_feedback_completion_prefix_case_replacement_and_triggers() {
	provider := FeedbackCompletionProvider{}
	text := 'reason @CON'
	responses := provider.completions(&text, text.len)
	assert responses.len == 1
	assert responses[0].dynamic_width
	assert !responses[0].is_incomplete
	assert responses[0].completions.len == 2
	assert responses[0].completions[0].replace_range == Range{ start: 7, end: 11 }
	plain := 'hello'
	assert provider.completions(&plain, plain.len)[0].completions.len == 0
	yes := '@'
	no := 'é'
	assert provider.is_completion_trigger(&yes)
	assert !provider.is_completion_trigger(&no)
}

fn test_navigation_skips_empty_edits_and_preview_preserves_feedback() {
	mut host := TestHost{}
	store := make_store()
	mut modal := new_rate_predictions_modal(store.identity.clone(), resource(2), mut host) or { panic(err) }
	mut cx := Context{}
	modal.select_next_edit(&store, mut cx)
	assert modal.selected_index == 2
	modal.select_prev_edit(&store, mut cx)
	assert modal.selected_index == 0
	modal.confirm(&store, mut cx, mut host) or { panic(err) }
	assert modal.active_prediction.len == 1
	modal.active_prediction[0].feedback = 'keep feedback'
	editor_id := modal.active_prediction[0].feedback_editor.get().id
	modal.preview_completion(&store, mut cx, mut host) or { panic(err) }
	assert modal.active_prediction[0].feedback == 'keep feedback'
	assert modal.active_prediction[0].feedback_editor.get().id == editor_id
	assert modal.active_prediction[0].expected_text == 'HELLO\nworld'
}

fn test_rating_gates_negative_feedback_and_advances_to_next_edit() {
	mut host := TestHost{}
	mut store := make_store()
	mut modal := new_rate_predictions_modal(store.identity.clone(), resource(2), mut host) or { panic(err) }
	mut cx := Context{}
	modal.confirm(&store, mut cx, mut host) or { panic(err) }
	modal.thumbs_down_active(mut store, mut cx, mut host) or { panic(err) }
	assert store.ratings.len == 0
	modal.active_prediction[0].feedback = 'wrong word'
	patch := modal.expected_patch_for_active(mut host) or { panic(err) }
	assert patch.len == 1
	assert patch[0].starts_with('--- a/a.v\n+++ b/a.v\n')
	modal.thumbs_down_active(mut store, mut cx, mut host) or { panic(err) }
	assert store.ratings.len == 1
	assert store.ratings[0].rating == .negative
	assert modal.selected_index == 2
	assert modal.active_prediction[0].prediction.id == 'two'
}

fn test_diff_subscriptions_marker_boundaries_and_ui_state() {
	mut host := TestHost{}
	store := make_store()
	mut modal := new_rate_predictions_modal(store.identity.clone(), resource(2), mut host) or { panic(err) }
	mut cx := Context{}
	modal.confirm(&store, mut cx, mut host) or { panic(err) }
	modal.expected_buffer_changed(.reparsed, 'EXPECTED')
	assert modal.active_prediction[0].expected_diff_task.new_text == 'EXPECTED'
	modal.active_prediction[0].expected_diff_task.run(mut host) or { panic(err) }
	assert host.requests.last().operation == .set_base_text
	mut inlay_count := 0
	for request in host.requests {
		if request.operation == .splice_inlays { inlay_count += request.inlays.len }
	}
	assert inlay_count == 5
	view := modal.render(&store, &Theme{}, 1400, 1000)
	assert view.width == 1080
	assert view.height == 700
	modal.failure_menu_deployed = true
	modal.outside_mouse_down(mut cx)
	assert cx.dismissals == 0
	modal.failure_menu_deployed = false
	modal.outside_mouse_down(mut cx)
	assert cx.dismissals == 1
	modal.choose_failure_mode(0)
	assert modal.active_prediction[0].feedback == '@location Unexpected location'
}

fn test_input_sections_and_all_trigger_labels() {
	inputs := Inputs{ version: .v3, events: ['event\n'], related_files: [RelatedFile{ path: 'a.v', excerpts: [RelatedExcerpt{ text: 'hello', row_range: Range{ start: 3 }, context_source: .current_file }] }], cursor_path: 'a.v', cursor_position: Point{ row: 3, column: 2 } }
	mut output := TextBuffer{}
	write_formatted_inputs(mut output, &inputs)
	assert output.text.contains('## Events\n\n```diff\nevent\n```')
	assert output.text.contains('## Related files')
	assert output.text.contains('he<CURSOR>llo')
	icon, label := trigger_meta(.prediction_partially_accepted)
	assert icon == 'CheckDouble'
	assert label == 'Prediction Partially Accepted'
}

fn test_weak_dispatch_releases_temporary_owner_on_every_branch() {
	mut host := TestHost{}
	mut store := make_store()
	mut modal := new_rate_predictions_modal(store.identity.clone(), resource(2), mut host) or { panic(err) }
	mut cx := Context{}
	ui := Ui{ weak: [modal.identity.downgrade()] }
	before := modal.identity.strong_count()
	modal.dispatch(&ui, .raw_input, mut store, mut cx, mut host) or { panic(err) }
	assert modal.current_view == .raw_input
	assert modal.identity.strong_count() == before
	mut unrelated := resource(900)
	unrelated_ui := Ui{ weak: [unrelated.downgrade()] }
	modal.dispatch(&unrelated_ui, .suggested_edits, mut store, mut cx, mut host) or { panic(err) }
	assert unrelated.strong_count() == 1
	assert modal.current_view == .raw_input
	unrelated.drop()
	assert unrelated_ui.weak[0].upgrade() == none
	modal.dispatch(&unrelated_ui, .suggested_edits, mut store, mut cx, mut host) or { panic(err) }
	assert modal.current_view == .raw_input
}

__global rate_native_releases int

fn record_native_release(_ u64) { rate_native_releases++ }

fn retain_native_handle_once() {
	owner := arc.new(Resource{ id: 500, release: record_native_release })
	other := owner.clone()
	assert other.get().id == 500
	assert owner.strong_count() == 2
}

fn test_native_last_owner_releases_once() {
	rate_native_releases = 0
	retain_native_handle_once()
	assert rate_native_releases == 1
}
