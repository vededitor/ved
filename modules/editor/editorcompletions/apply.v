// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

pub fn (mut editor Editor) do_completion(item_index ?int, intent CompletionIntent) ?Task {
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.completion_menu.len == 0 {
		hide_menu(mut state)
		return none
	}
	menu := state.completion_menu.pop()
	defer { drop_owned(menu) }
	hide_menu(mut state)
	index := item_index or { menu.selected_item }
	if index < 0 || index >= menu.entries.len { return none }
	entry := menu.entries[index]
	if !entry.is_match { return none }
	if state.show_predictions_in_menu {
		state.api.borrow().effect(&state.context, Effect{ kind: .discard_prediction_rejected })
	}
	candidate_id := entry.candidate_id
	items := menu.completions.borrow()
	if candidate_id < 0 || candidate_id >= items.len { return none }
	completion := (*items)[candidate_id].clone()
	defer { drop_owned(completion) }
	state.api.borrow().effect(&state.context, Effect{ kind: .stop_propagation })
	mut buffer := menu.buffer.clone()
	defer { buffer.drop() }
	mut multi := state.api.borrow().multi_snapshot(&state.context)
	defer { multi.drop() }
	initial := multi.borrow().map_anchor(menu.initial_position) or { return none }
	defer { drop_owned(initial) }
	edit := state.api.borrow().process_completion_for_edit(&completion, intent, &buffer, initial.anchor)
	defer { drop_owned(edit) }
	new_text := edit.new_text.clone()
	replace_range := edit.replace_range
	mut buffer_snapshot := state.api.borrow().buffer_snapshot(&buffer)
	defer { buffer_snapshot.drop() }
	newest := state.newest_selection() or { return none }
	replace_multi := multi.borrow().buffer_range_to_multi(replace_range) or { return none }
	newest_buffer := multi.borrow().map_range(newest.range()) or { return none }
	defer { drop_owned(newest_buffer) }
	old_text := buffer_snapshot.borrow().text(ByteRange{buffer_snapshot.borrow().offset(replace_range.start), buffer_snapshot.borrow().offset(replace_range.end)})
	mut lookbehind := 0
	mut lookahead := 0
	if buffer_snapshot.borrow().remote_id() == newest_buffer.snapshot.borrow().remote_id() {
		lookbehind = int_max(0, buffer_snapshot.borrow().offset(newest_buffer.range.start) - buffer_snapshot.borrow().offset(replace_range.start))
		lookahead = int_max(0, buffer_snapshot.borrow().offset(replace_range.end) - buffer_snapshot.borrow().offset(newest_buffer.range.end))
	}
	prefix := old_text[..int_max(0, old_text.len - lookahead)]
	suffix := old_text[int_min(lookbehind, old_text.len)..]
	mut ranges := []AnchorRange{}
	mut commit_ranges := []AnchorRange{}
	mut linked := state.api.borrow().new_linked_edits(&state.context)
	defer { linked.drop() }
	for selection in state.selections {
		mut range := replace_multi
		if selection.id != newest.id {
			mut start := multi.borrow().offset(selection.start)
			mut end := multi.borrow().offset(selection.end)
			// if prefix is present, don't duplicate it
			if multi.borrow().contains_str_at(int_max(0, start - lookbehind), &prefix) {
				start = int_max(0, start - lookbehind)
				// if suffix is also present, mimic the newest cursor and replace it
				if multi.borrow().contains_str_at(end, &suffix) { end += lookahead }
			}
			range = AnchorRange{multi.borrow().anchor_at(start, .left), multi.borrow().anchor_at(end, .right)}
		}
		ranges << range
		start := multi.borrow().anchor_before(range.start)
		end := multi.borrow().anchor_at(multi.borrow().offset(range.end), .right)
		if mapped := multi.borrow().map_range(AnchorRange{start, end}) {
			defer { drop_owned(mapped) }
			if mapped.snapshot.borrow().remote_id() == newest_buffer.snapshot.borrow().remote_id() {
				commit_ranges << mapped.range
				if state.linked_edits_enabled {
					state.api.borrow().push_linked_edit(&linked, &state.context, mapped.range, &new_text)
				}
			}
		}
	}
	mut common_prefix_len := 0
	old_characters := old_text.runes()
	new_characters := new_text.runes()
	for character_index in 0 .. int_min(old_characters.len, new_characters.len) {
		if old_characters[character_index] != new_characters[character_index] { break }
		common_prefix_len += old_characters[character_index].str().len
	}
	state.api.borrow().effect(&state.context, Effect{ kind: .input_handled, text: new_text[common_prefix_len..] })
	state.api.borrow().begin_transaction(&state.context)
	if edit.snippets.len > 0 {
		mut snippet := edit.snippets[0].clone()
		snippet.text = new_text.clone()
		mut offsets := []ByteRange{}
		for range in ranges {
			offsets << ByteRange{multi.borrow().offset(range.start), multi.borrow().offset(range.end)}
		}
		state.api.borrow().insert_snippet(&state.context, &offsets, snippet) or {
			message := err.msg().clone()
			state.api.borrow().log_error(&message)
			drop_owned(message)
			drop_owned(err)
		}
	} else {
		mode := if mode := completion.insert_text_mode {
			if mode == 1 { ?int(none) } else { state.autoindent_mode }
		} else {
			state.autoindent_mode
		}
		state.api.borrow().edit(&state.context, &ranges, &new_text, mode)
	}
	state.api.borrow().apply_linked_edits(&linked)
	state.api.borrow().effect(&state.context, Effect{ kind: .refresh_prediction_completion_accepted, refresh_debounce: true, refresh_user_requested: false })
	tx_id := state.api.borrow().end_transaction(&state.context)
	state.api.borrow().invalidate_autoclose(&state.context, &state.selections, &multi)
	mut api := state.api.clone()
	defer { api.drop() }
	mut context := state.context.clone()
	defer { context.drop() }
	guard.drop()
	show_new := completion.confirm.len > 0 && completion.confirm[0].confirm(intent, &context)
	if show_new { editor.open_or_update_completions_menu(none, none, false) }
	mut after_guard := write_recover(&editor.cell)
	defer { after_guard.drop() }
	mut after := unsafe { after_guard.get() }
	if after.provider.len == 0 { return none }
	mut stores := []Entity{}
	if after.project.len > 0 { stores << api.borrow().lsp_store(&after.project[0]) }
	mut command := ?CodeAction(none)
	if stores.len > 0 && completion.source.kind == .lsp {
		if lsp_command := completion.source.command {
			if commands := api.borrow().execute_commands(stores[0], completion.source.server_id) {
				if lsp_command.command in commands {
					command = CodeAction{ server_id: completion.source.server_id, range: api.borrow().minimum_buffer_range(buffer_snapshot.borrow().remote_id()), command: lsp_command.clone(), resolved: false }
				}
			}
		}
	}
	apply_edits := after.provider[0].borrow().apply_additional_edits_for_completion(buffer.clone(), menu.completions.clone(), candidate_id, true, commit_ranges, &after.context)
	settings := api.borrow().editor_settings()
	if settings.show_signature_help_after_edits || settings.auto_signature_help {
		// After the code completion is finished, users often want to know what signatures are needed.
		// so we should automatically call signature_help
		api.borrow().effect(&after.context, Effect{ kind: .show_signature_help })
	}
	// After the code completion is finished, we should finalize the last transaction.
	// This ensure vim/helix not group the edits together.
	api.borrow().effect(&after.context, Effect{ kind: .finalize_last_transaction })
	job := CompletionJob{ api: api.clone(), editor: editor.downgrade(), buffer: buffer.clone(), lsp_stores: stores, command: command, transaction_id: tx_id, apply_edits: apply_edits }
	return api.borrow().spawn(job)
}

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn int_min(a int, b int) int { return if a < b { a } else { b } }
