// SPDX-License-Identifier: GPL-3.0-or-later
module inlineassistant

import sync.arc

pub struct AssistRenderer implements Owned, IClone, Drop {
pub mut:
	prompt arc.Arc[PromptEditor]
}

pub fn build_assist_editor_renderer(prompt &arc.Arc[PromptEditor]) AssistRenderer {
	return AssistRenderer{ prompt: prompt.clone() }
}

pub fn (renderer &AssistRenderer) render(margins Margins) BlockRender {
	renderer.prompt.get().margins.replace(margins)
	return BlockRender{ kind: .prompt, prompt: [renderer.prompt.clone()] }
}

pub fn (block &Block) render(margins Margins, line_height f64) BlockRender {
	match block.kind {
		.prompt {
			if block.prompt.len == 0 { return BlockRender{ kind: .prompt } }
			mut renderer := build_assist_editor_renderer(&block.prompt[0])
			defer { renderer.drop() }
			return renderer.render(margins)
		}
		.tool_description { return BlockRender{ kind: .tool_description } }
		.end_border {
			return BlockRender{ kind: .end_border, size_full: true, border_color: 'info_border', border_top_pixels: 1 }
		}
		.deleted_lines {
			return BlockRender{ kind: .deleted_lines, deleted: block.deleted.clone(), block_mouse_except_scroll: true, background: 'deleted_background', size_full: true, height_pixels: f64(block.height or { 0 }) * line_height, left_padding: margins.gutter_width }
		}
	}
}

struct OrderedRange implements Copy {
	range AnchorRange
	start i64
	end   i64
}

pub fn merge_ranges(mut ranges []AnchorRange, snapshot &Snapshot) ! {
	mut ordered := []OrderedRange{}
	for range in ranges {
		start := snapshot.position(range.start)!
		end := snapshot.position(range.end)!
		ordered << OrderedRange{ range: range, start: start.order, end: end.order }
	}
	ordered.sort_with_compare(fn (a &OrderedRange, b &OrderedRange) int {
		if a.start < b.start { return -1 }
		if a.start > b.start { return 1 }
		return if a.end > b.end {
			-1
		} else if a.end < b.end {
			1
		} else {
			0
		}
	})
	mut merged := []OrderedRange{}
	for item in ordered {
		if merged.len > 0 && merged[merged.len - 1].end > item.start {
			if merged[merged.len - 1].end < item.end {
				prior := merged[merged.len - 1]
				merged[merged.len - 1] = OrderedRange{ range: AnchorRange{ start: prior.range.start, end: item.range.end }, start: prior.start, end: item.end }
			}
		} else {
			merged << item
		}
	}
	ranges.clear()
	for item in merged { ranges << item.range }
}

pub fn (mut assistant InlineAssistant) update_editor_highlights(owner &arc.Arc[Editor]) ! {
	mut foreground := []AnchorRange{}
	mut pending := []AnchorRange{}
	mut transformed := []AnchorRange{}
	mut inserted := []AnchorRange{}
	mut editor_state := owner.get().state.snapshot()
	defer { editor_state.drop() }
	mut ids := []u64{}
	if owner.get().id in assistant.assists_by_editor {
		ids = assistant.assists_by_editor[owner.get().id].assist_ids.clone()
	}
	for id in ids {
		if id !in assistant.assists { continue }
		mut assist := assistant.assists[id].clone()
		defer { assist.drop() }
		mut codegen := assist.codegen.get().state.snapshot()
		defer { codegen.drop() }
		foreground << codegen.last_equal_ranges.clone()
		pending_range := AnchorRange{ start: codegen.edit_position or { assist.range.start }, end: assist.range.end }
		pending_offsets := editor_state.snapshot.offsets(&pending_range)!
		if pending_offsets.end > pending_offsets.start { pending << pending_range }
		if position := codegen.edit_position {
			edited := AnchorRange{ start: assist.range.start, end: position }
			offsets := editor_state.snapshot.offsets(&edited)!
			if offsets.end > offsets.start { transformed << edited }
		}
		if assist.decorations.len > 0 { inserted << codegen.inserted_row_ranges.clone() }
	}
	merge_ranges(mut foreground, &editor_state.snapshot)!
	merge_ranges(mut pending, &editor_state.snapshot)!
	merge_ranges(mut transformed, &editor_state.snapshot)!
	highlights := Highlights{ foreground: foreground, pending: pending, transformed: transformed, inserted: inserted }
	mut data := owner.get().state.snapshot()
	defer { data.drop() }
	data.highlights = highlights.clone()
	owner.get().state.replace(data.clone())
	assistant.effect(Operation{ kind: .highlights, target: owner.get().id, highlights: [highlights] })
}

pub fn (mut assistant InlineAssistant) update_editor_blocks(owner &arc.Arc[Editor], id u64) ! {
	if id !in assistant.assists || assistant.assists[id].decorations.len == 0 { return }
	mut assist := assistant.assists[id].clone()
	defer { assist.drop() }
	mut decorations := assist.decorations[0].clone()
	defer { decorations.drop() }
	mut codegen := assist.codegen.get().state.snapshot()
	defer { codegen.drop() }
	old_blocks := decorations.removed_line_block_ids.clone()
	decorations.removed_line_block_ids.clear()
	assistant.remove_blocks(owner, old_blocks)
	mut blocks := []Block{}
	for deleted in codegen.deleted_row_ranges {
		end_column := codegen.old_snapshot.line_len(deleted.old_end_inclusive)!
		start_key := '${deleted.old_start}:0'
		end_key := '${deleted.old_end_inclusive}:${end_column}'
		if start_key !in codegen.old_snapshot.buffer_points || end_key !in codegen.old_snapshot.buffer_points {
			return error('inlineassistant: native old-snapshot buffer point unavailable')
		}
		if codegen.old_buffer.len == 0 {
			return error('inlineassistant: native old buffer unavailable')
		}
		// todo(lw): start and end might come from different snapshots!
		range := PointRange{ start: codegen.old_snapshot.buffer_points[start_key], end: codegen.old_snapshot.buffer_points[end_key] }
		options := DeletedEditorOptions{}
		mut native := assistant.create_deleted_owned(DeletedRequest{ window_id: assistant.environment.current_window_id, buffer: codegen.old_buffer[0].clone(), range: range, options: options })!
		defer { native.drop() }
		mut deleted_editor := arc.new(DeletedEditor{ id: native.id, max_row: native.max_row, buffer: codegen.old_buffer[0].clone(), range: range, options: options, leases: native.leases.clone() })
		defer { deleted_editor.drop() }
		blocks << Block{ kind: .deleted_lines, anchor: deleted.new_row, placement: .above, style: .flex, height: deleted_editor.get().max_row + 1, deleted: [deleted_editor.clone()] }
	}
	decorations.removed_line_block_ids = assistant.add_blocks(owner, blocks)!
	assist.decorations = [decorations.clone()]
	assistant.assists[id] = assist.clone()
}
