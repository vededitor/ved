// SPDX-License-Identifier: GPL-3.0-or-later
module editoreditprediction

pub fn (mut editor Editor) accept_partial_edit_prediction(granularity Granularity, host &Host) ! {
	accept_partial_impl(mut editor, granularity, host)!
}

// BEGIN editor_edit_prediction adapted L400
// Highlight and request scroll
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L449
// Compute fallback cursor position BEFORE applying the edit,
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L450
// so the anchor tracks through the edit correctly
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L467
// Resolve cursor position after the edit is applied
// END editor_edit_prediction adapted
// BEGIN editor_edit_prediction adapted L469
// The anchor tracks through the edit, then we add the offset
// END editor_edit_prediction adapted
fn accept_partial_impl(mut editor Editor, granularity Granularity, host &Host) ! {
	if editor.read_only { return }
	if editor.show_edit_predictions_in_menu() {
		host.effect(mut editor, Effect{ kind: .hide_context_menu })!
	}
	if editor.active.len == 0 { return }
	if granularity != .full && editor.selection_count != 1 { return }
	// This owned snapshot retains each shared prediction payload while Editor is
	// mutated by synchronous native effects and provider continuations.
	active := editor.active[0].clone()
	match active.completion.kind {
		.move_within {
			target := active.completion.target
			if granularity == .full {
				if editor.position_maps.len > 0 {
					target_row := host.display_row(&editor.position_maps[0], target)
					visible_rows := editor.position_maps[0].visible_rows
					visible := target_row >= visible_rows.start && target_row < visible_rows.end
					if visible || !editor.edit_prediction_requires_modifier() {
						host.effect(mut editor, Effect{ kind: .unfold, ranges: [AnchorRange{ start: target, end: target }], inclusive: true, autoscroll: false })!
						host.effect(mut editor, Effect{ kind: .select, target: target, scroll: .newest })!
						host.effect(mut editor, Effect{ kind: .clear_row_highlights })!
						editor.preview.set_previous_scroll_position(none)
					} else {
						// Highlight and request scroll.
						editor.preview.set_previous_scroll_position(editor.position_maps[0].scroll_anchor)
						theme := host.theme()
						host.effect(mut editor, Effect{ kind: .highlight_rows, ranges: [AnchorRange{ start: target, end: target }], style: HighlightStyle{ background_color: theme.highlighted_line_background.clone(), has_background_color: true }, autoscroll: true })!
						host.effect(mut editor, Effect{ kind: .autoscroll_fit })!
					}
				}
			} else {
				host.effect(mut editor, Effect{ kind: .select, target: target, scroll: .newest })!
			}
		}
		.move_outside {
			if editor.workspace_owners.len > 0 {
				task := open_editor_at_anchor(&active.completion.snapshot, active.completion.target, &editor.workspace_owners[0], host)
				host.detach_task(task)
			}
		}
		.edit {
			editor.report_edit_prediction_event(&active.completion_id, active.has_completion_id, true, host)!
			if granularity == .full {
				previous_transaction := editor.last_transaction_id
				// Compute fallback cursor position BEFORE applying the edit, so the
				// anchor tracks through the edit correctly.
				before := host.snapshot(&editor)
				if active.completion.edits.len == 0 { return }
				fallback := host.bias_right(&before, active.completion.edits[active.completion.edits.len - 1].range.end)
				host.effect(mut editor, Effect{ kind: .edit, edits: active.completion.edits.clone() })!
				if editor.providers.len > 0 {
					provider_owner := editor.providers[0].clone()
					host.provider_accept(provider_owner.get())
				}
				// Resolve cursor position after the edit is applied.
				mut cursor_target := fallback
				if predicted := active.completion.cursor_position {
					// The anchor tracks through the edit, then we add the offset.
					after := host.snapshot(&editor)
					base := host.anchor_offset(&after, predicted.anchor)
					target_offset := int_min(base + predicted.offset, after.len)
					cursor_target = host.anchor_after_offset(&after, target_offset)
				}
				host.effect(mut editor, Effect{ kind: .select, target: cursor_target, scroll: .none })!
				if transaction := editor.last_transaction_id {
					if previous_transaction != ?u64(transaction) {
						host.effect(mut editor, Effect{ kind: .selection_history, transaction_id: transaction, selection: editor.selection })!
					}
				}
				editor.update_visible_edit_prediction(host)!
				if editor.active.len == 0 {
					editor.refresh_edit_prediction(true, true, .prediction_accepted, host)!
				}
				host.effect(mut editor, Effect{ kind: .notify })!
			} else {
				snapshot := host.snapshot(&editor)
				cursor_offset := host.anchor_offset(&snapshot, editor.selection.head())
				mut insertion_index := -1
				for index, edit in active.completion.edits {
					start := host.anchor_offset(&snapshot, edit.range.start)
					end := host.anchor_offset(&snapshot, edit.range.end)
					if start >= end && start == cursor_offset {
						insertion_index = index
						break
					}
				}
				if insertion_index >= 0 {
					text := active.completion.edits[insertion_index].text.get()
					text_to_insert := partial_insertion_text(text, granularity, host)
					host.effect(mut editor, Effect{ kind: .input_handled, text: text_to_insert.clone() })!
					host.effect(mut editor, Effect{ kind: .replace_selections, text: text_to_insert })!
					editor.refresh_edit_prediction(true, true, .prediction_partially_accepted, host)!
					host.effect(mut editor, Effect{ kind: .notify })!
				} else {
					editor.accept_partial_edit_prediction(.full, host)!
				}
			}
		}
	}
}

fn partial_insertion_text(text &string, granularity Granularity, host &Host) string {
	if granularity == .line {
		if newline := text.index('\n') { return (*text)[..newline + 1] }
		return text.clone()
	}
	assert granularity == .word
	characters := text.runes()
	mut length := 0
	for character in characters {
		if !host.is_alphabetic(character) { break }
		length += character.str().len
	}
	if length == 0 {
		for character in characters {
			if !host.is_whitespace(character) && host.is_alphabetic(character) { break }
			length += character.str().len
		}
	}
	return (*text)[..length]
}

pub fn (mut editor Editor) accept_next_word_edit_prediction(host &Host) ! {
	editor.accept_partial_edit_prediction(.word, host)!
}

pub fn (mut editor Editor) accept_next_line_edit_prediction(host &Host) ! {
	editor.accept_partial_edit_prediction(.line, host)!
}

pub fn (mut editor Editor) accept_edit_prediction(host &Host) ! {
	editor.accept_partial_edit_prediction(.full, host)!
}
