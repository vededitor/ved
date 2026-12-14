module ratepredictionmodal

import sync.arc

pub fn toggle(workspace &arc.Arc[Resource], language_registry arc.Arc[Resource], mut host Host) ![]RatePredictionsModal {
	mut global := host.invoke(Request{ operation: .try_global })!
	if global.handles.len == 0 { return [] }
	store := global.handles.pop()
	modal := new_rate_predictions_modal(store, language_registry, mut host)!
	host.invoke(Request{ operation: .toggle_modal, entity: workspace.get().id, other_entity: modal.identity.get().id })!
	host.invoke(Request{ operation: .telemetry, text: 'Rate Prediction Modal Open', other: 'Edit Prediction' })!
	return [modal]
}

pub fn new_rate_predictions_modal(store arc.Arc[Resource], language_registry arc.Arc[Resource], mut host Host) !RatePredictionsModal {
	subscription := allocate(Request{ operation: .observe, entity: store.get().id, text: 'notify' }, mut host)!
	diff_editor := allocate(Request{ operation: .new_editor, config: EditorConfig{ read_only: true, expand_all_hunks: true, disable_inline_diagnostics: true, disable_gutter: true } }, mut host)!
	identity := allocate(Request{ operation: .new_focus }, mut host)!
	return RatePredictionsModal{ ep_store: store, language_registry: language_registry, subscription: subscription, diff_editor: diff_editor, identity: identity }
}

pub fn (mut modal RatePredictionsModal) dismiss(mut cx Context) { cx.dismissals++ }

pub fn (mut modal RatePredictionsModal) select_next(store &Store, mut cx Context) {
	modal.selected_index++
	if modal.selected_index > store.predictions.len { modal.selected_index = store.predictions.len }
	cx.notifications++
}

pub fn (mut modal RatePredictionsModal) select_previous(mut cx Context) {
	if modal.selected_index > 0 { modal.selected_index-- }
	cx.notifications++
}

pub fn (mut modal RatePredictionsModal) select_next_edit(store &Store, mut cx Context) {
	// Skip straight to the next item
	for i in modal.selected_index + 1 .. store.predictions.len {
		if store.predictions[i].edits.len > 0 {
			modal.selected_index = i
			cx.notifications++
			return
		}
	}
}

pub fn (mut modal RatePredictionsModal) select_prev_edit(store &Store, mut cx Context) {
	// Skip straight to the previous item
	for i := modal.selected_index - 1; i >= 0; i-- {
		if i < store.predictions.len && store.predictions[i].edits.len > 0 {
			modal.selected_index = i
			break
		}
	}
	cx.notifications++
}

pub fn (mut modal RatePredictionsModal) select_first(mut cx Context) {
	modal.selected_index = 0
	cx.notifications++
}

pub fn (mut modal RatePredictionsModal) select_last(store &Store, mut cx Context) {
	modal.selected_index = store.predictions.len - 1
	cx.notifications++
}

pub fn (modal &RatePredictionsModal) expected_patch_for_active(mut host Host) ![]string {
	if modal.active_prediction.len == 0 { return []string{} }
	active := &modal.active_prediction[0]
	diff := host.unified_diff(&active.prediction.snapshot.get().text, &active.expected_text)!
	if diff.len == 0 { return []string{} }
	if path := active.prediction.snapshot.get().path {
		return ['--- a/${path}\n+++ b/${path}\n${diff}']
	}
	return [diff]
}

fn (mut modal RatePredictionsModal) rate_active(rating Rating, mut store Store, mut cx Context, mut host Host) ! {
	if modal.active_prediction.len > 0 {
		active := &modal.active_prediction[0]
		if rating == .negative && active.feedback.len == 0 { return }
		patch := modal.expected_patch_for_active(mut host)!
		host.invoke(Request{ operation: .rate_prediction, entity: modal.ep_store.get().id, text: active.prediction.id.clone(), other: active.feedback.clone(), rating: rating, patch: if patch.len > 0 {
			?string(patch[0].clone())
		} else {
			none
		} })!
		store.ratings << RatingRecord{ prediction_id: active.prediction.id.clone(), rating: rating, feedback: active.feedback.clone(), expected_patch: if patch.len > 0 {
			?string(patch[0].clone())
		} else {
			none
		} }
	}
	mut prediction := []Prediction{}
	if modal.active_prediction.len > 0 {
		prediction << modal.active_prediction[0].prediction.clone()
	}
	modal.select_completion(prediction, false, store, mut cx, mut host)!
	modal.select_next_edit(store, mut cx)
	modal.confirm(store, mut cx, mut host)!
}

pub fn (mut modal RatePredictionsModal) thumbs_up_active(mut store Store, mut cx Context, mut host Host) ! {
	modal.rate_active(.positive, mut store, mut cx, mut host)!
}

pub fn (mut modal RatePredictionsModal) thumbs_down_active(mut store Store, mut cx Context, mut host Host) ! {
	modal.rate_active(.negative, mut store, mut cx, mut host)!
}

pub fn (modal &RatePredictionsModal) focus_completions(mut cx Context) {
	cx.focused = modal.identity.get().id
	cx.notifications++
}

pub fn (mut modal RatePredictionsModal) preview_completion(store &Store, mut cx Context, mut host Host) ! {
	mut prediction := []Prediction{}
	if modal.selected_index >= 0 && modal.selected_index < store.predictions.len {
		prediction << store.predictions[modal.selected_index].clone()
	}
	modal.select_completion(prediction, false, store, mut cx, mut host)!
}

pub fn (mut modal RatePredictionsModal) confirm(store &Store, mut cx Context, mut host Host) ! {
	mut prediction := []Prediction{}
	if modal.selected_index >= 0 && modal.selected_index < store.predictions.len {
		prediction << store.predictions[modal.selected_index].clone()
	}
	modal.select_completion(prediction, true, store, mut cx, mut host)!
}

pub fn update_buffer_diff(diff &arc.Arc[Resource], new_text string, old_text string) DiffTask {
	return DiffTask{ diff: diff.clone(), new_text: new_text, old_text: old_text }
}

pub fn insert_editable_region_markers(editor &arc.Arc[Resource], buffer &arc.Arc[Resource], text &string, marker Range, mut host Host) ! {
	range := clamp_range(text, marker)
	inlays := [
		Inlay{ id: 0, kind: 'Hint', position: range.start, label: '╭─ editable region start\n', parameter_hint: true, resolved: true },
		Inlay{ id: 1, kind: 'Hint', position: range.end, label: '\n╰─ editable region end', parameter_hint: true, resolved: true },
	]
	mapped := host.invoke(Request{ operation: .resolve_anchors, entity: editor.get().id, other_entity: buffer.get().id, inlays: inlays.clone() })!
	if !mapped.flag { return }
	host.invoke(Request{ operation: .splice_inlays, entity: editor.get().id, other_entity: buffer.get().id, inlays: inlays })!
}

pub fn (mut modal RatePredictionsModal) select_completion(predictions []Prediction, focus bool, store &Store, mut cx Context, mut host Host) ! {
	if predictions.len == 0 {
		modal.active_prediction = []
		cx.notifications++
		return
	}
	prediction := predictions[0].clone()
	// Avoid resetting completion rating if it's already selected.
	for i in 0 .. store.predictions.len {
		if store.predictions[i].id == prediction.id {
			modal.selected_index = i
			break
		}
	}
	cx.notifications++
	if modal.active_prediction.len > 0 && modal.active_prediction[0].prediction.id == prediction.id {
		if focus { cx.focused = modal.active_prediction[0].feedback_editor.get().id }
		return
	}
	mut editable := prediction.editable_range
	if editable == none && prediction.edits.len > 0 {
		editable = Range{ start: prediction.edits[0].range.start, end: prediction.edits.last().range.end }
	}
	preview := host.build_result(&prediction)!
	predicted_buffer := allocate(Request{ operation: .new_buffer, text: preview.text.clone(), other: prediction.snapshot.get().language.clone() }, mut host)!
	mut visible := preview.visible_range or { PointRange{} }
	if preview.visible_range == none {
		if range := editable {
			visible = PointRange{ start: point_at(&prediction.snapshot.get().text, range.start), end: point_at(&prediction.snapshot.get().text, range.end) }
		}
	}
	max_point := point_at(&preview.text, preview.text.len)
	context_range := PointRange{
		start: Point{
			row: if visible.start.row < 5 {
				0
			} else {
				visible.start.row - 5
			}
		}
		end:   point_min(Point{
			row: if visible.end.row > 2147483642 {
				2147483647
			} else {
				visible.end.row + 5
			}
		}, max_point)
	}
	predicted_diff := allocate(Request{ operation: .new_diff, text: preview.text.clone(), other: prediction.snapshot.get().language.clone() }, mut host)!
	predicted_task := update_buffer_diff(&predicted_diff, preview.text.clone(), prediction.snapshot.get().text.clone())
	host.invoke(Request{ operation: .configure_editor, entity: modal.diff_editor.get().id, other_entity: predicted_buffer.get().id, text: 'disable_header' })!
	host.invoke(Request{ operation: .set_excerpts, entity: modal.diff_editor.get().id, other_entity: predicted_buffer.get().id, flag: true, ranges: [context_range] })!
	host.invoke(Request{ operation: .add_diff, entity: modal.diff_editor.get().id, other_entity: predicted_diff.get().id })!
	if range := editable {
		insert_editable_region_markers(&modal.diff_editor, &predicted_buffer, &preview.text, Range{ start: host.anchor_to_result(&prediction, range.start), end: host.anchor_to_result(&prediction, range.end) }, mut host)!
	}
	if cursor := prediction.cursor_position {
		offset := ceil_char_boundary(&preview.text, host.anchor_to_result(&prediction, cursor.anchor) + cursor.offset)
		inlays := [Inlay{ id: 0, kind: 'EditPrediction', position: offset, label: '▏' }]
		mapped := host.invoke(Request{ operation: .resolve_anchors, entity: modal.diff_editor.get().id, other_entity: predicted_buffer.get().id, inlays: inlays.clone() })!
		if mapped.flag {
			host.invoke(Request{ operation: .splice_inlays, entity: modal.diff_editor.get().id, other_entity: predicted_buffer.get().id, inlays: inlays })!
		}
	}
	mut formatted := TextBuffer{}
	write_formatted_inputs(mut formatted, prediction.inputs.get())
	mut expected_text := prediction.snapshot.get().text.clone()
	mut expected_range := ?Range(none)
	if range := editable {
		original := clamp_range(&expected_text, range)
		current_region := host.current_editable_text(&prediction, range)!
		expected_text = expected_text[..original.start] + current_region + expected_text[original.end..]
		expected_range = Range{ start: original.start, end: original.start + current_region.len }
	}
	expected_buffer := allocate(Request{ operation: .new_buffer, text: expected_text.clone() }, mut host)!
	host.invoke(Request{ operation: .set_language, entity: expected_buffer.get().id, text: prediction.snapshot.get().language.clone(), flag: true })!
	expected_excerpt := if range := expected_range {
		PointRange{ start: point_at(&expected_text, range.start), end: point_at(&expected_text, range.end) }
	} else {
		visible
	}
	expected_diff := allocate(Request{ operation: .new_diff, text: expected_text.clone(), other: prediction.snapshot.get().language.clone() }, mut host)!
	expected_task := update_buffer_diff(&expected_diff, expected_text.clone(), prediction.snapshot.get().text.clone())
	expected_editor := allocate(Request{ operation: .new_editor, config: EditorConfig{ expand_all_hunks: true, disable_inline_diagnostics: true, disable_gutter: true, disable_code_actions: true, disable_runnables: true, disable_bookmarks: true, disable_breakpoints: true, disable_wrap_guides: true, disable_edit_predictions: true } }, mut host)!
	host.invoke(Request{ operation: .set_excerpts, entity: expected_editor.get().id, other_entity: expected_buffer.get().id, ranges: [expected_excerpt] })!
	host.invoke(Request{ operation: .add_diff, entity: expected_editor.get().id, other_entity: expected_diff.get().id })!
	host.invoke(Request{ operation: .configure_editor, entity: expected_editor.get().id, other_entity: expected_buffer.get().id, text: 'disable_header' })!
	if range := expected_range {
		insert_editable_region_markers(&expected_editor, &expected_buffer, &expected_text, range, mut host)!
	}
	subscription := allocate(Request{ operation: .subscribe_buffer, entity: expected_buffer.get().id, text: 'Edited|LanguageChanged|Reparsed' }, mut host)!
	observer := ExpectedBufferSubscription{ owner: subscription, diff: expected_diff.clone(), original: prediction.snapshot.clone() }
	feedback_editor := allocate(Request{ operation: .new_editor, config: EditorConfig{ multiline: true, disable_scrollbars: true, disable_minimap: true, wrap_editor_width: true, disable_line_numbers: true, disable_gutter: true, disable_code_actions: true, disable_runnables: true, disable_bookmarks: true, disable_breakpoints: true, disable_wrap_guides: true, disable_indent_guides: true, disable_edit_predictions: true, placeholder: 'Add your feedback…', feedback_completions: true } }, mut host)!
	if focus { cx.focused = feedback_editor.get().id }
	markdown := allocate(Request{ operation: .new_markdown, entity: modal.language_registry.get().id, text: formatted.text.clone() }, mut host)!
	modal.active_prediction = [ActivePrediction{ prediction: prediction, feedback_editor: feedback_editor, expected_buffer: expected_buffer, expected_editor: expected_editor, formatted_inputs: markdown, subscription: observer, predicted_diff_task: predicted_task, expected_diff_task: expected_task, expected_text: expected_text }]
	cx.notifications++
}

pub enum BufferEvent {
	edited
	language_changed
	reparsed
	other
}

pub fn (mut modal RatePredictionsModal) expected_buffer_changed(event BufferEvent, new_text string) {
	if event == .other || modal.active_prediction.len == 0 { return }
	mut active := &modal.active_prediction[0]
	active.expected_diff_task = update_buffer_diff(&active.subscription.diff, new_text.clone(), active.subscription.original.get().text.clone())
	active.expected_text = new_text
}

pub fn (modal &RatePredictionsModal) focus_handle() u64 { return modal.identity.get().id }

pub fn (mut modal RatePredictionsModal) choose_failure_mode(index int) {
	if modal.active_prediction.len == 0 || index < 0 || index >= failure_modes.len { return }
	mode := &failure_modes[index]
	modal.active_prediction[0].feedback = '${mode.key} ${mode.description}'
}

pub fn (mut modal RatePredictionsModal) outside_mouse_down(mut cx Context) {
	if !modal.failure_menu_deployed { cx.dismissals++ }
}

pub fn (mut modal RatePredictionsModal) change_view(view RatePredictionView, mut cx Context) {
	modal.current_view = view
	cx.notifications++
}
