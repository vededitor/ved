// SPDX-License-Identifier: GPL-3.0-or-later
module inlineassistant

import sync.arc

pub enum PromptEvent {
	start_requested
	stop_requested
	confirmed
	canceled
	resized
}

pub enum EditorEventKind {
	edited
	scroll_position_changed
	selections_changed
	other
}

pub struct EditorEvent implements IClone {
pub:
	kind           EditorEventKind
	transaction_id u64
	edited_ranges  []OffsetRange
}

pub enum CodegenEvent {
	undone
	finished
}

pub fn (mut assistant InlineAssistant) handle_prompt_editor_focus_in(id u64) {
	if id !in assistant.assists { return }
	mut assist := assistant.assists[id].clone()
	defer { assist.drop() }
	if assist.decorations.len == 0 { return }
	mut group := assistant.assist_groups[assist.group_id].clone()
	defer { group.drop() }
	group.active_assist_id = id
	assistant.assist_groups[assist.group_id] = group.clone()
	if group.linked {
		for member in group.assist_ids {
			if member in assistant.assists && assistant.assists[member].decorations.len > 0 {
				mut prompt := assistant.assists[member].decorations[0].prompt_editor.clone()
				defer { prompt.drop() }
				assistant.set_prompt_cursor(&prompt, true)
			}
		}
	}
	if acquired_owner := assist.editor.upgrade() {
		mut owner := acquired_owner
		defer { owner.drop() }
		mut data := owner.get().state.snapshot()
		defer { data.drop() }
		mut record := assistant.assists_by_editor[assist.editor_id].clone()
		defer { record.drop() }
		record.scroll_lock = none
		block := assist.decorations[0].prompt_block_id
		if block in data.block_rows {
			row := data.block_rows[block]
			bottom := data.scroll.y + (data.visible_lines or { 0.0 })
			if data.scroll.y <= row && row < bottom {
				record.scroll_lock = ScrollLock{ assist_id: id, distance_from_top: row - data.scroll.y }
			}
		}
		assistant.assists_by_editor[assist.editor_id] = record.clone()
	}
}

pub fn (mut assistant InlineAssistant) handle_prompt_editor_focus_out(id u64) {
	if id !in assistant.assists { return }
	group_id := assistant.assists[id].group_id
	mut group := assistant.assist_groups[group_id].clone()
	defer { group.drop() }
	if group.active_assist_id != ?u64(id) { return }
	group.active_assist_id = none
	assistant.assist_groups[group_id] = group.clone()
	if group.linked {
		for member in group.assist_ids {
			if member in assistant.assists && assistant.assists[member].decorations.len > 0 {
				mut prompt := assistant.assists[member].decorations[0].prompt_editor.clone()
				defer { prompt.drop() }
				assistant.set_prompt_cursor(&prompt, false)
			}
		}
	}
}

pub fn (mut assistant InlineAssistant) handle_prompt_editor_event(prompt &PromptEditor, event PromptEvent) {
	match event {
		.start_requested { assistant.start_assist(prompt.assist_id) }
		.stop_requested { assistant.stop_assist(prompt.assist_id) }
		.confirmed { assistant.finish_assist(prompt.assist_id, false) }
		.canceled { assistant.finish_assist(prompt.assist_id, true) }
		.resized {
			// This only matters for the terminal inline assistant
		}
	}
}

fn half_open_contains(range OffsetRange, offset u64) bool {
	return range.start <= offset && offset < range.end
}

fn (snapshot &Snapshot) offsets(range &AnchorRange) !OffsetRange {
	start := snapshot.position(range.start)!
	end := snapshot.position(range.end)!
	return OffsetRange{ start: start.offset, end: end.offset }
}

fn abs_diff(a u64, b u64) u64 { return if a > b { a - b } else { b - a } }

pub fn (mut assistant InlineAssistant) handle_editor_newline(owner &arc.Arc[Editor]) {
	id := owner.get().id
	if id !in assistant.assists_by_editor { return }
	mut snapshot := owner.get().state.snapshot()
	defer { snapshot.drop() }
	if snapshot.snapshot.selections.len == 1 {
		mut ids := assistant.assists_by_editor[id].assist_ids.clone()
		defer { unsafe { ids.free() } }
		for assist_id in ids {
			if assist_id !in assistant.assists { continue }
			assist_range := assistant.assists[assist_id].range
			range := snapshot.snapshot.offsets(&assist_range) or {
				assistant.errors << err.msg()
				continue
			}
			selection := snapshot.snapshot.newest_offsets
			if half_open_contains(range, selection.start) && half_open_contains(range, selection.end) {
				if assistant.assists[assist_id].codegen.get().status() == .pending {
					assistant.dismiss_assist(assist_id)
				} else {
					assistant.finish_assist(assist_id, false)
				}
				return
			}
		}
	}
	assistant.effect(Operation{ kind: .propagate, target: id })
}

pub fn (mut assistant InlineAssistant) handle_editor_cancel(owner &arc.Arc[Editor]) {
	id := owner.get().id
	if id !in assistant.assists_by_editor { return }
	mut snapshot := owner.get().state.snapshot()
	defer { snapshot.drop() }
	if snapshot.snapshot.selections.len == 1 {
		mut ids := assistant.assists_by_editor[id].assist_ids.clone()
		defer { unsafe { ids.free() } }
		mut closest := ?u64(none)
		mut previous_distance := u64(0)
		for assist_id in ids {
			if assist_id !in assistant.assists || assistant.assists[assist_id].decorations.len == 0 {
				continue
			}
			assist_range := assistant.assists[assist_id].range
			range := snapshot.snapshot.offsets(&assist_range) or {
				assistant.errors << err.msg()
				continue
			}
			selection := snapshot.snapshot.newest_offsets
			if half_open_contains(range, selection.start) && half_open_contains(range, selection.end) {
				assistant.focus_assist(assist_id)
				return
			}
			distance := min_u64(abs_diff(range.start, selection.start), abs_diff(range.start, selection.end)) + min_u64(abs_diff(range.end, selection.start), abs_diff(range.end, selection.end))
			if closest == none || distance < previous_distance {
				closest = assist_id
				previous_distance = distance
			}
		}
		if candidate := closest { assistant.focus_assist(candidate) }
	}
	assistant.effect(Operation{ kind: .propagate, target: id })
}

pub fn (mut assistant InlineAssistant) handle_editor_release(editor_id u64) {
	if editor_id !in assistant.assists_by_editor { return }
	mut ids := assistant.assists_by_editor[editor_id].assist_ids.clone()
	defer { unsafe { ids.free() } }
	for id in ids { assistant.finish_assist(id, true) }
}

pub fn (mut assistant InlineAssistant) handle_editor_change(owner &arc.Arc[Editor]) {
	id := owner.get().id
	if id !in assistant.assists_by_editor { return }
	scroll_lock_value := assistant.assists_by_editor[id].scroll_lock or { return }
	if scroll_lock_value.assist_id !in assistant.assists || assistant.assists[scroll_lock_value.assist_id].decorations.len == 0 {
		return
	}
	block := assistant.assists[scroll_lock_value.assist_id].decorations[0].prompt_block_id
	mut data := owner.get().state.snapshot()
	defer { data.drop() }
	if block !in data.block_rows { return }
	target := data.block_rows[block] - scroll_lock_value.distance_from_top
	if target != data.scroll.y {
		assistant.set_scroll(owner, ScrollPosition{ x: data.scroll.x, y: target })
	}
}

pub fn (mut assistant InlineAssistant) handle_editor_event(owner &arc.Arc[Editor], event &EditorEvent) {
	editor_id := owner.get().id
	if editor_id !in assistant.assists_by_editor { return }
	mut record := assistant.assists_by_editor[editor_id].clone()
	defer { record.drop() }
	mut snapshot := owner.get().state.snapshot()
	defer { snapshot.drop() }
	match event.kind {
		.edited {
			for id in record.assist_ids {
				if id !in assistant.assists { continue }
				status := assistant.assists[id].codegen.get().status()
				if status != .done && status != .error { continue }
				assist_range := assistant.assists[id].range
				range := snapshot.snapshot.offsets(&assist_range) or {
					assistant.errors << err.msg()
					continue
				}
				for edited in event.edited_ranges {
					if edited.start < range.end && range.start < edited.end {
						assistant.finish_assist(id, false)
						break
					}
				}
			}
		}
		.scroll_position_changed {
			if scroll_lock_value := record.scroll_lock {
				if scroll_lock_value.assist_id in assistant.assists && assistant.assists[scroll_lock_value.assist_id].decorations.len > 0 {
					block := assistant.assists[scroll_lock_value.assist_id].decorations[0].prompt_block_id
					if block !in snapshot.block_rows || snapshot.block_rows[block] - snapshot.scroll.y != scroll_lock_value.distance_from_top {
						mut next := record.clone()
						next.scroll_lock = none
						assistant.assists_by_editor[editor_id] = next.clone()
					}
				}
			}
		}
		.selections_changed {
			for id in record.assist_ids {
				if id in assistant.assists && assistant.assists[id].decorations.len > 0 && assistant.assists[id].decorations[0].prompt_editor.get().has_focus() {
					return
				}
			}
			mut next := record.clone()
			next.scroll_lock = none
			assistant.assists_by_editor[editor_id] = next.clone()
		}
		.other {}
	}
}

pub fn (mut assistant InlineAssistant) handle_codegen_change(id u64) {
	if id !in assistant.assists { return }
	if acquired_owner := assistant.assists[id].editor.upgrade() {
		mut owner := acquired_owner
		defer { owner.drop() }
		assistant.queue_highlights(owner.get().id)
		assistant.update_editor_blocks(&owner, id) or { assistant.errors << err.msg() }
	}
}

pub fn (mut assistant InlineAssistant) handle_codegen_event(id u64, event CodegenEvent) {
	if event == .undone {
		assistant.finish_assist(id, false)
		return
	}
	if id !in assistant.assists { return }
	mut assist := assistant.assists[id].clone()
	defer { assist.drop() }
	if assist.decorations.len == 0 {
		mut state := assist.codegen.get().state.snapshot()
		defer { state.drop() }
		if state.status == .error {
			if acquired_owner := assist.workspace.upgrade() {
				mut owner := acquired_owner
				defer { owner.drop() }
				assistant.effect(Operation{ kind: .toast, workspace_id: owner.get().id, assist_id: id, text: 'Inline assistant error: ${state.error_message}' })
			}
		}
		assistant.finish_assist(id, false)
	}
}

fn (mut assistant InlineAssistant) queue_highlights(editor_id u64) {
	if editor_id !in assistant.assists_by_editor { return }
	mut record := assistant.assists_by_editor[editor_id].clone()
	defer { record.drop() }
	record.highlight_update_pending = true
	assistant.assists_by_editor[editor_id] = record.clone()
}

pub fn (mut assistant InlineAssistant) flush_highlight_updates() {
	ids := assistant.assists_by_editor.keys()
	for id in ids {
		if id !in assistant.assists_by_editor || !assistant.assists_by_editor[id].highlight_update_pending {
			continue
		}
		mut record := assistant.assists_by_editor[id].clone()
		defer { record.drop() }
		record.highlight_update_pending = false
		if acquired_owner := record.editor.upgrade() {
			mut owner := acquired_owner
			defer { owner.drop() }
			assistant.assists_by_editor[id] = record.clone()
			assistant.update_editor_highlights(&owner) or { assistant.errors << err.msg() }
		} else {
			record.watcher.clear()
			assistant.assists_by_editor[id] = record.clone()
			assistant.errors << 'editor was dropped'
		}
	}
}
