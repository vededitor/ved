// SPDX-License-Identifier: GPL-3.0-or-later
module inlineassistant

pub fn (mut assistant InlineAssistant) finish_assist(id u64, undo bool) {
	if id in assistant.assists {
		group_id := assistant.assists[id].group_id
		if group_id in assistant.assist_groups && assistant.assist_groups[group_id].linked {
			ids := assistant.unlink_assist_group(group_id)
			for member in ids { assistant.finish_assist(member, undo) }
			return
		}
	}
	assistant.dismiss_assist(id)
	if id !in assistant.assists { return }
	mut assist := assistant.assists[id].clone()
	defer { assist.drop() }
	assistant.assists.delete(id)
	if assist.group_id in assistant.assist_groups {
		mut group := assistant.assist_groups[assist.group_id].clone()
		defer { group.drop() }
		group.assist_ids = group.assist_ids.filter(it != id)
		if group.assist_ids.len == 0 {
			assistant.assist_groups.delete(assist.group_id)
		} else {
			assistant.assist_groups[assist.group_id] = group.clone()
		}
	}
	if assist.editor_id in assistant.assists_by_editor {
		mut record := assistant.assists_by_editor[assist.editor_id].clone()
		defer { record.drop() }
		record.assist_ids = record.assist_ids.filter(it != id)
		if record.assist_ids.len == 0 {
			assistant.assists_by_editor.delete(assist.editor_id)
			if acquired_owner := assist.editor.upgrade() {
				mut owner := acquired_owner
				defer { owner.drop() }
				assistant.update_editor_highlights(&owner) or { assistant.errors << err.msg() }
			}
		} else {
			record.highlight_update_pending = true
			assistant.assists_by_editor[assist.editor_id] = record.clone()
		}
	}
	mut data := assist.codegen.get().state.snapshot()
	defer { data.drop() }
	if data.alternative.len == 0 {
		assistant.errors << 'inlineassistant: native active CodegenAlternative unavailable'
		return
	}
	mut alternative := data.alternative[0].clone()
	defer { alternative.drop() }
	if assistant.environment.model.len > 0 {
		language := assistant.assist_language(&assist) or {
			assistant.errors << err.msg()
			[]string{}
		}
		assistant.report(if undo {
			'Assistant Response Rejected'
		} else {
			'Assistant Response Accepted'
		}, if undo { 'rejected' } else { 'accepted' }, assist.codegen.get().session_id.clone(), language, alternative.get().message_id.clone())
	}
	if undo {
		assistant.effect(Operation{ kind: .codegen_undo, target: assist.codegen.get().id })
	} else {
		assistant.confirmed_assists[id] = alternative.clone()
	}
}

pub fn (mut assistant InlineAssistant) dismiss_assist(id u64) bool {
	if id !in assistant.assists { return false }
	mut assist := assistant.assists[id].clone()
	defer { assist.drop() }
	mut owner := assist.editor.upgrade() or { return false }
	defer { owner.drop() }
	if assist.decorations.len == 0 { return false }
	mut decorations := assist.decorations[0].clone()
	defer { decorations.drop() }
	assist.decorations.clear()
	assistant.assists[id] = assist.clone()
	mut remove := decorations.removed_line_block_ids.clone()
	if decorations.prompt_block_id !in remove { remove << decorations.prompt_block_id }
	if decorations.end_block_id !in remove { remove << decorations.end_block_id }
	if explanation := decorations.model_explanation_block_id {
		if explanation !in remove { remove << explanation }
	}
	assistant.remove_blocks(&owner, remove)
	if decorations.prompt_editor.get().contains_focus() {
		assistant.focus_next_assist(id)
	}
	if assist.editor_id in assistant.assists_by_editor {
		mut record := assistant.assists_by_editor[assist.editor_id].clone()
		defer { record.drop() }
		if scroll_lock_value := record.scroll_lock {
			if scroll_lock_value.assist_id == id { record.scroll_lock = none }
		}
		record.highlight_update_pending = true
		assistant.assists_by_editor[assist.editor_id] = record.clone()
	}
	return true
}

pub fn (mut assistant InlineAssistant) focus_next_assist(id u64) {
	if id !in assistant.assists { return }
	mut assist := assistant.assists[id].clone()
	defer { assist.drop() }
	if assist.group_id !in assistant.assist_groups { return }
	mut ids := assistant.assist_groups[assist.group_id].assist_ids.clone()
	defer { unsafe { ids.free() } }
	index := ids.index(id)
	assert index >= 0
	for step in 1 .. ids.len {
		candidate := ids[(index + step) % ids.len]
		if candidate in assistant.assists && assistant.assists[candidate].decorations.len > 0 {
			assistant.focus_assist(candidate)
			return
		}
	}
	if acquired_owner := assist.editor.upgrade() {
		mut owner := acquired_owner
		defer { owner.drop() }
		mut data := owner.get().state.snapshot()
		defer { data.drop() }
		data.focused = true
		owner.get().state.replace(data.clone())
		assistant.effect(Operation{ kind: .focus_editor, target: owner.get().id })
	}
}

pub fn (mut assistant InlineAssistant) focus_assist(id u64) {
	if id !in assistant.assists { return }
	if assistant.assists[id].decorations.len > 0 {
		mut prompt := assistant.assists[id].decorations[0].prompt_editor.clone()
		defer { prompt.drop() }
		mut state := prompt.get().state.snapshot()
		defer { state.drop() }
		state.focused = true
		state.contains_focus = true
		prompt.get().state.replace(state.clone())
		assistant.effect(Operation{ kind: .focus_prompt, target: prompt.get().id, assist_id: id })
		assistant.effect(Operation{ kind: .select_all, target: prompt.get().id })
	}
	assistant.scroll_to_assist(id)
}

pub fn (mut assistant InlineAssistant) scroll_to_assist(id u64) {
	if id !in assistant.assists { return }
	mut assist := assistant.assists[id].clone()
	defer { assist.drop() }
	mut owner := assist.editor.upgrade() or { return }
	defer { owner.drop() }
	assistant.effect(Operation{ kind: .select_no_scroll, target: owner.get().id, anchor: assist.range.start })
	mut data := owner.get().state.snapshot()
	defer { data.drop() }
	mut top := 0.0
	mut bottom := 0.0
	mut blocks_found := false
	if assist.decorations.len > 0 {
		decorations := &assist.decorations[0]
		if decorations.prompt_block_id in data.block_rows && decorations.end_block_id in data.block_rows {
			top = data.block_rows[decorations.prompt_block_id]
			bottom = data.block_rows[decorations.end_block_id]
			blocks_found = true
		} else {
			assistant.effect(Operation{ kind: .bug, text: 'bug: failed to find blocks for scrolling to inline assist' })
		}
	}
	if !blocks_found {
		position := data.snapshot.position(assist.range.start) or {
			assistant.errors << err.msg()
			return
		}
		top = position.display_row
		bottom = top + 1.0
	}
	height := data.visible_lines or { 0.0 }
	// Don't scroll up too far in the case of a large vertical_scroll_margin.
	target_top := max_f64(top - data.vertical_scroll_margin, top - height / 2.0)
	// Don't scroll down past where the top would still be visible.
	target_bottom := min_f64(bottom + data.vertical_scroll_margin, target_top + height)
	if target_top < data.scroll.y {
		assistant.set_scroll(&owner, ScrollPosition{ y: target_top })
	} else if target_bottom > data.scroll.y + height {
		assistant.set_scroll(&owner, ScrollPosition{ y: target_bottom - height })
	}
}

pub fn (mut assistant InlineAssistant) unlink_assist_group(group_id u64) []u64 {
	if group_id !in assistant.assist_groups { return []u64{} }
	mut group := assistant.assist_groups[group_id].clone()
	defer { group.drop() }
	group.linked = false
	assistant.assist_groups[group_id] = group.clone()
	for id in group.assist_ids {
		if id in assistant.assists && assistant.assists[id].decorations.len > 0 {
			mut prompt := assistant.assists[id].decorations[0].prompt_editor.clone()
			defer { prompt.drop() }
			mut state := prompt.get().state.snapshot()
			defer { state.drop() }
			state.linked = false
			prompt.get().state.replace(state.clone())
			assistant.effect(Operation{ kind: .prompt_unlink, target: prompt.get().id })
		}
	}
	return group.assist_ids.clone()
}

pub fn (mut assistant InlineAssistant) start_assist(id u64) {
	if id !in assistant.assists { return }
	group_id := assistant.assists[id].group_id
	if group_id in assistant.assist_groups && assistant.assist_groups[group_id].linked {
		ids := assistant.unlink_assist_group(group_id)
		for member in ids { assistant.start_assist(member) }
		return
	}
	mut assist := assistant.assists[id].clone()
	defer { assist.drop() }
	prompt := assist.user_prompt() or { return }
	mentions := assist.mention_set() or { return }
	assistant.prompt_history = assistant.prompt_history.filter(it != prompt)
	assistant.prompt_history << prompt.clone()
	if assistant.prompt_history.len > prompt_history_max_len { assistant.prompt_history.delete(0) }
	if assistant.environment.model.len == 0 { return }
	model := assistant.environment.model[0].clone()
	context := assistant.backend.get().load_context(mentions) or {
		assistant.errors << err.msg()
		return
	}
	assistant.start_owned(StartRequest{ codegen: assist.codegen.clone(), model: model, prompt: prompt, context: context }) or { assistant.errors << err.msg() }
}

pub fn (mut assistant InlineAssistant) stop_assist(id u64) {
	if id !in assistant.assists { return }
	assistant.effect(Operation{ kind: .codegen_stop, target: assistant.assists[id].codegen.get().id })
}
