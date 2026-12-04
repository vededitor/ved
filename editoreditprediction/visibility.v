// SPDX-License-Identifier: GPL-3.0-or-later
module editoreditprediction

pub fn (mut editor Editor) update_visible_edit_prediction(host &Host) !bool {
	return update_visible_impl(mut editor, host)
}

// BEGIN editor_edit_prediction adapted L829
// Check project-level disable_ai setting for the current buffer
// END editor_edit_prediction adapted
fn update_visible_impl(mut editor Editor, host &Host) !bool {
	if editor.ime_transaction {
		editor.discard_edit_prediction(.ignored, host)!
		return false
	}
	selection := editor.selection
	multi := host.snapshot(&editor)
	cursor := selection.head()
	position := host.map_position(&multi, cursor) or { return false }
	// Check project-level disable_ai setting for the current buffer.
	if host.ai_disabled(&position.buffer) { return false }
	selection_start := host.anchor_offset(&multi, selection.start)
	selection_end := host.anchor_offset(&multi, selection.end)
	menu_precedence := !editor.show_edit_predictions_in_menu() && (editor.menu_kind != .none || (editor.completion_task_count > 0 && !editor.has_active_edit_prediction()))
	mut invalid := false
	if editor.active.len > 0 {
		if range := editor.active[0].invalidation_range {
			start := host.anchor_offset(&multi, range.start)
			end := host.anchor_offset(&multi, range.end)
			cursor_offset := if selection.reversed { selection_start } else { selection_end }
			invalid = cursor_offset < start || cursor_offset > end
		}
	}
	if menu_precedence || selection_start != selection_end || invalid {
		editor.discard_edit_prediction(.ignored, host)!
		return false
	}
	editor.take_active_edit_prediction(true, host)!
	if editor.providers.len == 0 {
		editor.settings = PredictionSettings{}
		return false
	}
	provider_owner := editor.providers[0].clone()
	provider := provider_owner.get()
	editor.settings = editor.edit_prediction_settings_at_position(&position.buffer, position.anchor, host)
	editor.in_leading_whitespace = host.line_whitespace_upto(&multi, cursor)
	if editor.in_leading_whitespace {
		point := host.anchor_point(&multi, cursor)
		if indent := host.suggested_indent(&multi, point.row) {
			if indent == point.column { editor.in_leading_whitespace = false }
		}
	}
	suggestion := host.provider_suggest(provider, &position.buffer, position.anchor) or { return false }
	if suggestion.kind == .jump {
		host.provider_did_show(provider, .jump)
		editor.stale = []PredictionState{}
		editor.active = [PredictionState{
			completion:        Prediction{ kind: .move_outside, snapshot: suggestion.snapshot.clone(), target: suggestion.target }
			completion_id:     suggestion.id.clone()
			has_completion_id: suggestion.has_id
		}]
		host.effect(mut editor, Effect{ kind: .notify })!
		return true
	}
	mut edits := []Edit{}
	for edit in suggestion.edits {
		if range := host.map_buffer_range(&multi, edit.range) {
			edits << Edit{ range: range, text: edit.text.clone() }
		}
	}
	mut cursor_position := ?PredictedCursor(none)
	if predicted := suggestion.cursor_position {
		if anchor := host.anchor_in_excerpt(&multi, predicted.anchor) {
			cursor_position = PredictedCursor{ anchor: anchor, offset: predicted.offset }
		}
	}
	if edits.len == 0 { return false }
	first_start := edits[0].range.start
	first_point := host.anchor_point(&multi, first_start)
	edit_start := int_max(0, first_point.row - 2)
	last_end := edits[edits.len - 1].range.end
	last_point := host.anchor_point(&multi, last_end)
	edit_end := int_min(multi.max_row, last_point.row + 2)
	cursor_row := host.anchor_point(&multi, cursor).row
	mut buffer_index := -1
	for index, buffer in multi.buffers {
		if buffer.buffer_id == position.anchor.buffer_id {
			buffer_index = index
			break
		}
	}
	if buffer_index < 0 { return false }
	buffer_snapshot := multi.buffers[buffer_index].clone()
	mut inlay_ids := []u64{}
	mut invalidation_rows := RowRange{ start: edit_start, end: edit_end }
	mut move_rows := ?RowRange(none)
	if cursor_row < edit_start {
		move_rows = RowRange{ start: cursor_row, end: edit_end }
	} else if cursor_row > edit_end {
		move_rows = RowRange{ start: edit_start, end: cursor_row }
	}
	is_move := host.provider_supports_jump(provider) && (move_rows != none || editor.hidden_for_vim)
	mut completion := Prediction{}
	if is_move {
		host.provider_did_show(provider, .jump)
		invalidation_rows = move_rows or { RowRange{ start: edit_start, end: edit_end } }
		target_buffer := host.map_position(&multi, first_start) or { return false }
		completion = Prediction{ kind: .move_within, target: first_start, snapshot: target_buffer.buffer.clone() }
	} else {
		show_in_menu := editor.has_visible_completions_menu()
		show_in_buffer := !editor.edit_prediction_visible_in_cursor_popover(true) && !editor.hidden_for_vim
		display_mode := if all_edits_insertions_or_deletions(&edits, &multi, host) {
			if host.provider_show_tab_accept_marker(provider) {
				DisplayMode.tab_accept
			} else {
				DisplayMode.inline
			}
		} else {
			DisplayMode.diff_popover
		}
		report_shown := if display_mode == .tab_accept {
			show_in_menu || editor.edit_prediction_preview_is_active()
		} else {
			show_in_buffer || show_in_menu
		}
		if report_shown {
			host.provider_did_show(provider, if display_mode == .diff_popover {
				SuggestionDisplayType.diff_popover
			} else {
				SuggestionDisplayType.ghost_text
			})
		}
		if show_in_buffer {
			mut all_insertions := true
			for edit in edits {
				if host.anchor_offset(&multi, edit.range.start) < host.anchor_offset(&multi, edit.range.end) {
					all_insertions = false
					break
				}
			}
			if all_insertions {
				mut inlays := []Inlay{}
				for edit in edits {
					id := editor.next_inlay_id
					editor.next_inlay_id++
					inlay_ids << id
					inlays << Inlay{ id: id, anchor: edit.range.start, text: edit.text.clone() }
				}
				host.effect(mut editor, Effect{ kind: .splice_inlays, inlays: inlays })!
			} else {
				theme := host.theme()
				mut ranges := []AnchorRange{}
				for edit in edits { ranges << edit.range }
				host.effect(mut editor, Effect{ kind: .highlight_text, ranges: ranges, style: HighlightStyle{ background_color: theme.deleted_background.clone(), has_background_color: true } })!
			}
		}
		completion = Prediction{ kind: .edit, edits: edits.clone(), cursor_position: cursor_position, edit_preview: suggestion.edit_preview.clone(), display_mode: display_mode, snapshot: buffer_snapshot.clone() }
	}
	invalidation_range := AnchorRange{
		start: host.anchor_before(&multi, Point{ row: invalidation_rows.start, column: 0 })
		end:   host.anchor_after(&multi, Point{ row: invalidation_rows.end, column: host.line_len(&multi, invalidation_rows.end) })
	}
	editor.stale = []PredictionState{}
	editor.active = [PredictionState{ inlay_ids: inlay_ids, completion: completion, completion_id: suggestion.id.clone(), has_completion_id: suggestion.has_id, invalidation_range: invalidation_range }]
	host.effect(mut editor, Effect{ kind: .notify })!
	return true
}
