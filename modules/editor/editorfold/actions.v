// SPDX-License-Identifier: GPL-3.0-or-later
module editorfold

import modules.project.lsplogstore as native

pub fn (snapshot &Snapshot) render_crease_toggle(row u32, contains_cursor bool, editor native.Entity, mut host Host) ?RenderPlan {
	mut owned_editor := editor
	defer { owned_editor.release() }
	folded := host.is_line_folded(snapshot, row)
	mut foldable := false
	if crease := host.crease(snapshot, row, true) {
		foldable = true
		if crease.render_toggle.len > 0 {
			callback := ToggleCallback{ strong: [owned_editor.clone()], row: row, custom: true }
			return host.render_toggle(&crease.render_toggle[0], row, folded, callback)
		}
	}
	foldable = foldable || (!snapshot.use_lsp_folding_ranges && host.starts_indent(snapshot, row))
	if folded || (foldable && (contains_cursor || snapshot.gutter_hovered)) {
		callback := ToggleCallback{ weak: [owned_editor.downgrade()], row: row, was_folded: folded }
		return RenderPlan{ kind: 'disclosure', id: 'gutter_crease:${row}', expanded: !folded, toggle_state: folded, callbacks: [callback] }
	}
	return none
}

pub fn (callback &ToggleCallback) invoke(folded bool, mut editor Editor, mut host Host) bool {
	mut owner := if callback.strong.len > 0 {
		callback.strong[0].clone()
	} else if callback.weak.len > 0 {
		callback.weak[0].upgrade() or { return false }
	} else {
		return false
	}
	defer { owner.release() }
	if owner.id() != editor.identity.id { return false }
	should_fold := if callback.custom { folded } else { !callback.was_folded }
	if should_fold {
		editor.fold_at(callback.row, mut host)
	} else {
		editor.unfold_at(callback.row, mut host)
	}
	return true
}

pub fn (snapshot &Snapshot) render_crease_trailer(row u32, mut host Host) ?RenderPlan {
	folded := host.is_line_folded(snapshot, row)
	crease := host.crease(snapshot, row, true) or { return none }
	if crease.kind != .inline || crease.render_trailer.len == 0 { return none }
	return host.render_trailer(&crease.render_trailer[0], row, folded)
}

fn selection_query_range(snapshot &Snapshot, selection &Selection, mut host Host) PointRange {
	if !selection.is_empty() { return selection.range() }
	point := host.to_display(snapshot, selection.head())
	return PointRange{
		start: host.to_buffer(snapshot, Point{ row: point.row })
		end:   host.to_buffer(snapshot, Point{ row: point.row, column: host.line_length(snapshot, point.row, true) })
	}
}

fn selected_buffer_ids(snapshot &Snapshot, include_pending bool, mut host Host) []u64 {
	mut ids := []u64{}
	for range in snapshot.disjoint_anchors {
		for id in host.buffer_ids_for_range(snapshot, range) { if id !in ids { ids << id } }
	}
	if include_pending {
		for range in snapshot.pending_anchors {
			for id in host.buffer_ids_for_range(snapshot, range) { if id !in ids { ids << id } }
		}
	}
	return ids
}

pub fn (mut editor Editor) toggle_fold(mut host Host) {
	state := host.snapshot(&editor, .buffer)
	if state.item_singleton {
		snapshot := host.snapshot(&editor, .display)
		range := selection_query_range(&snapshot, &snapshot.newest, mut host)
		if host.folds_in_range(&snapshot, range).len > 0 {
			editor.unfold_lines(mut host)
		} else {
			editor.fold(mut host)
		}
	} else {
		ids := selected_buffer_ids(&state, false, mut host)
		mut unfold := false
		for id in ids {
			if editor.is_buffer_folded(id, mut host) {
				unfold = true
				break
			}
		}
		for id in ids {
			if unfold {
				editor.unfold_buffer(id, mut host)
			} else {
				editor.fold_buffer(id, mut host)
			}
		}
	}
}

pub fn (mut editor Editor) toggle_fold_recursive(mut host Host) {
	selection_snapshot := host.snapshot(&editor, .display)
	snapshot := host.snapshot(&editor, .display)
	range := selection_query_range(&snapshot, &selection_snapshot.newest, mut host)
	if host.folds_in_range(&snapshot, range).len > 0 {
		editor.unfold_recursive(mut host)
	} else {
		editor.fold_recursive(mut host)
	}
}

pub fn (mut editor Editor) fold(mut host Host) {
	state := host.snapshot(&editor, .buffer)
	if !state.item_singleton {
		for id in selected_buffer_ids(&state, false, mut host) { editor.fold_buffer(id, mut host) }
		return
	}
	snapshot := host.snapshot(&editor, .display)
	mut creases := []Crease{}
	for selection in snapshot.adjusted {
		range := selection.range().sorted()
		if range.start.row != range.end.row {
			mut found := false
			mut row := range.start.row
			for row <= range.end.row {
				if crease := host.crease(&snapshot, row, false) {
					found = true
					row = host.range_to_points(&snapshot, crease.range).end.row + 1
					creases << crease
				} else {
					row++
				}
			}
			if found { continue }
		}
		for row := i64(range.start.row); row >= 0; row-- {
			if crease := host.crease(&snapshot, u32(row), false) {
				if host.range_to_points(&snapshot, crease.range).end.row >= range.start.row {
					creases << crease
					break
				}
			}
		}
	}
	editor.fold_creases(creases, true, mut host)
}

pub fn (mut editor Editor) toggle_fold_all(mut host Host) {
	state := host.snapshot(&editor, .buffer)
	mut has_folds := false
	if state.singleton {
		snapshot := host.snapshot(&editor, .display)
		has_folds = host.folds_in_range(&snapshot, OffsetRange{ end: u64(snapshot.text.len) }).len > 0
	} else {
		for id in state.all_buffer_ids {
			if editor.is_buffer_folded(id, mut host) {
				has_folds = true
				break
			}
		}
	}
	if has_folds { editor.unfold_all(mut host) } else { editor.fold_all(mut host) }
}

pub fn (mut editor Editor) fold_at_level_1(mut host Host) { editor.fold_at_level(1, mut host) }

pub fn (mut editor Editor) fold_at_level_2(mut host Host) { editor.fold_at_level(2, mut host) }

pub fn (mut editor Editor) fold_at_level_3(mut host Host) { editor.fold_at_level(3, mut host) }

pub fn (mut editor Editor) fold_at_level_4(mut host Host) { editor.fold_at_level(4, mut host) }

pub fn (mut editor Editor) fold_at_level_5(mut host Host) { editor.fold_at_level(5, mut host) }

pub fn (mut editor Editor) fold_at_level_6(mut host Host) { editor.fold_at_level(6, mut host) }

pub fn (mut editor Editor) fold_at_level_7(mut host Host) { editor.fold_at_level(7, mut host) }

pub fn (mut editor Editor) fold_at_level_8(mut host Host) { editor.fold_at_level(8, mut host) }

pub fn (mut editor Editor) fold_at_level_9(mut host Host) { editor.fold_at_level(9, mut host) }

/// Folds the document at the level derived from the newest selection's line
/// indentation.
///
/// Empty and white-space only lines are ignored.
pub fn (mut editor Editor) fold_at_current_indentation_level(mut host Host) {
	buffer := host.snapshot(&editor, .buffer)
	if !buffer.singleton { return }
	display := host.snapshot(&editor, .display)
	row := display.newest.head().row
	if host.line_blank(&buffer, row) { return }
	mut level := u32(1)
	mut current_row := u32(0)
	for current_row < row {
		snapshot := host.snapshot(&editor, .editor)
		if crease := host.crease(&snapshot, current_row, false) {
			range := host.range_to_points(&snapshot, crease.range)
			if row > range.end.row {
				current_row = max_u32(current_row + 1, range.end.row)
			} else if row < range.end.row {
				current_row++
				level++
			} else if host.raw_indent(&buffer, row) > host.raw_indent(&buffer, range.start.row) {
				current_row++
				level++
			} else {
				current_row = max_u32(current_row + 1, range.end.row)
			}
		} else {
			current_row++
		}
	}
	editor.fold_at_level(level, mut host)
}

pub fn (mut editor Editor) fold_all(mut host Host) {
	buffer := host.snapshot(&editor, .buffer)
	if !buffer.singleton {
		editor.toggle_multiple_tasks = [host.spawn(Work{ kind: .fold_all, editor: editor.identity.clone() })]
		return
	}
	mut creases := []Crease{}
	for row := u32(0); row < buffer.max_point.row; row++ {
		snapshot := host.snapshot(&editor, .editor)
		if crease := host.crease(&snapshot, row, false) { creases << crease }
	}
	editor.fold_creases(creases, true, mut host)
}

pub fn (mut editor Editor) fold_function_bodies(mut host Host) {
	buffer := host.snapshot(&editor, .buffer)
	mut creases := []Crease{}
	for object in buffer.text_objects {
		if object.inside_function {
			creases << Crease{ range: object.range, placeholder: host.placeholder(&editor.display_map) }
		}
	}
	editor.fold_creases(creases, true, mut host)
}

pub fn (mut editor Editor) fold_recursive(mut host Host) {
	snapshot := host.snapshot(&editor, .display)
	mut creases := []Crease{}
	for selection in snapshot.adjusted {
		range := selection.range().sorted()
		if range.start.row != range.end.row {
			mut found := false
			for row := range.start.row; row <= range.end.row; row++ {
				if crease := host.crease(&snapshot, row, false) {
					found = true
					creases << crease
				}
			}
			if found { continue }
		}
		for row := i64(range.start.row); row >= 0; row-- {
			if crease := host.crease(&snapshot, u32(row), false) {
				if host.range_to_points(&snapshot, crease.range).end.row >= range.start.row {
					creases << crease
				} else {
					break
				}
			}
		}
	}
	editor.fold_creases(creases, true, mut host)
}

fn selection_overlaps(snapshot &Snapshot, range PointRange) bool {
	for selection in snapshot.selections { if range.overlaps(selection.range()) { return true } }
	return false
}

pub fn (mut editor Editor) fold_at(row u32, mut host Host) {
	snapshot := host.snapshot(&editor, .display)
	if crease := host.crease(&snapshot, row, false) {
		autoscroll := selection_overlaps(&snapshot, host.range_to_points(&snapshot, crease.range))
		editor.fold_creases([crease.clone()], autoscroll, mut host)
	}
}

pub fn (mut editor Editor) unfold_lines(mut host Host) {
	buffer := host.snapshot(&editor, .buffer)
	if !buffer.item_singleton {
		for id in selected_buffer_ids(&buffer, false, mut host) {
			editor.unfold_buffer(id, mut host)
		}
		return
	}
	snapshot := host.snapshot(&editor, .display)
	mut ranges := []TextRange{}
	for selection in snapshot.selections {
		display_range := selection.display_range.sorted()
		start := host.to_buffer(&snapshot, display_range.start)
		end := host.to_buffer(&snapshot, display_range.end)
		ranges << PointRange{ start: Point{ row: start.row }, end: Point{ row: end.row, column: host.line_length(&snapshot, end.row, false) } }
	}
	editor.unfold_ranges(&ranges, true, true, mut host)
}

pub fn (mut editor Editor) unfold_recursive(mut host Host) {
	snapshot := host.snapshot(&editor, .display)
	mut ranges := []TextRange{}
	for selection in snapshot.selections {
		range := selection.display_range.sorted()
		ranges << PointRange{
			start: host.to_buffer(&snapshot, Point{ row: range.start.row })
			end:   host.to_buffer(&snapshot, Point{ row: range.end.row, column: host.line_length(&snapshot, range.end.row, true) })
		}
	}
	editor.unfold_ranges(&ranges, true, true, mut host)
}

pub fn (mut editor Editor) unfold_at(row u32, mut host Host) {
	snapshot := host.snapshot(&editor, .display)
	range := PointRange{ start: Point{ row: row }, end: Point{ row: row, column: host.line_length(&snapshot, row, false) } }
	autoscroll := selection_overlaps(&snapshot, range)
	ranges := [TextRange(range)]
	editor.unfold_ranges(&ranges, true, autoscroll, mut host)
}

pub fn (mut editor Editor) unfold_all(mut host Host) {
	buffer := host.snapshot(&editor, .buffer)
	if !buffer.singleton {
		editor.toggle_multiple_tasks = [host.spawn(Work{ kind: .unfold_all, editor: editor.identity.clone() })]
		return
	}
	snapshot := host.snapshot(&editor, .display)
	ranges := [TextRange(OffsetRange{ end: u64(snapshot.text.len) })]
	editor.unfold_ranges(&ranges, true, true, mut host)
}

pub fn (mut editor Editor) fold_selected_ranges(mut host Host) {
	snapshot := host.snapshot(&editor, .display)
	mut creases := []Crease{}
	for selection in snapshot.adjusted {
		creases << Crease{ range: selection.range(), placeholder: snapshot.placeholder.clone() }
	}
	editor.fold_creases(creases, true, mut host)
}

pub fn (mut editor Editor) fold_ranges(ranges []TextRange, autoscroll bool, mut host Host) {
	snapshot := host.snapshot(&editor, .display)
	mut creases := []Crease{}
	for range in ranges {
		creases << Crease{ range: range, placeholder: snapshot.placeholder.clone() }
	}
	editor.fold_creases(creases, autoscroll, mut host)
}

pub fn (mut editor Editor) fold_creases(creases []Crease, autoscroll bool, mut host Host) {
	if creases.len == 0 { return }
	host.map_fold(&editor.display_map, creases)
	if autoscroll { host.autoscroll_fit(&editor) }
	host.notify()
	editor.scrollbar_dirty = true
	host.update_data_on_scroll(&editor, false)
	editor.folds_did_change(mut host)
	host.inlay_visibility_changed(&editor)
}

/// Removes any folds whose ranges intersect any of the given ranges.
pub fn (mut editor Editor) unfold_ranges(ranges &[]TextRange, inclusive bool, autoscroll bool, mut host Host) {
	editor.remove_folds_with(ranges, autoscroll, .unfold, inclusive, '', mut host)
	editor.folds_did_change(mut host)
	host.inlay_visibility_changed(&editor)
}

pub fn (mut editor Editor) fold_buffer(id u64, mut host Host) {
	editor.fold_buffers([id], mut host)
}

pub fn (mut editor Editor) fold_buffers(ids []u64, mut host Host) {
	buffer := host.snapshot(&editor, .buffer)
	if buffer.singleton { return }
	mut to_fold := []u64{}
	for id in ids { if !editor.is_buffer_folded(id, mut host) { to_fold << id } }
	if to_fold.len == 0 { return }
	host.map_fold_buffers(&editor.display_map, to_fold.clone())
	snapshot := host.snapshot(&editor, .display)
	if host.remove_buffer_selections(&editor, &snapshot, &to_fold) {
		host.invalidate_selection_goals(&editor, &snapshot)
	}
	host.emit(BufferFoldEvent{ ids: to_fold, folded: true })
	host.inlay_visibility_changed(&editor)
	host.notify()
}

pub fn (mut editor Editor) unfold_buffer(id u64, mut host Host) {
	buffer := host.snapshot(&editor, .buffer)
	if buffer.singleton || !editor.is_buffer_folded(id, mut host) { return }
	host.map_unfold_buffers(&editor.display_map, [id])
	host.emit(BufferFoldEvent{ ids: [id], folded: false })
	host.inlay_visibility_changed(&editor)
	host.notify()
}

pub fn (editor &Editor) is_buffer_folded(id u64, mut host Host) bool {
	view := host.folded_buffers(&editor.display_map)
	return id in view.ids()
}

pub fn (editor &Editor) has_any_buffer_folded(mut host Host) bool {
	buffer := host.snapshot(editor, .buffer)
	if buffer.singleton { return false }
	view := editor.folded_buffers(mut host)
	return view.ids().len > 0
}

pub fn (editor &Editor) folded_buffers(mut host Host) FoldedBuffers {
	return host.folded_buffers(&editor.display_map)
}

pub fn (mut editor Editor) disable_header_for_buffer(id u64, mut host Host) {
	host.disable_header(&editor.display_map, id)
	host.notify()
}

/// Removes any folds with the given ranges.
pub fn (mut editor Editor) remove_folds_with_type(ranges &[]TextRange, type_tag string, autoscroll bool, mut host Host) {
	editor.remove_folds_with(ranges, autoscroll, .typed, false, type_tag, mut host)
	editor.folds_did_change(mut host)
	host.inlay_visibility_changed(&editor)
}

pub fn (mut editor Editor) update_renderer_widths(widths []RendererWidth, mut host Host) bool {
	return host.update_widths(&editor.display_map, widths)
}

pub fn (editor &Editor) default_fold_placeholder(mut host Host) Placeholder {
	return host.placeholder(&editor.display_map)
}

pub fn (mut editor Editor) insert_creases(creases []Crease, mut host Host) []u64 {
	return host.insert_creases(&editor.display_map, creases)
}

pub fn (mut editor Editor) remove_creases(ids []u64, mut host Host) []RemovedCrease {
	return host.remove_creases(&editor.display_map, ids)
}

struct Level {
	start u32
	end   u32
	depth u32
}

pub fn (mut editor Editor) fold_at_level(target_level u32, mut host Host) {
	buffer := host.snapshot(&editor, .buffer)
	if !buffer.singleton { return }
	display := host.snapshot(&editor, .display)
	mut creases := []Crease{}
	mut stack := [Level{ end: buffer.max_point.row, depth: 1 }]
	for stack.len > 0 {
		level := stack.pop()
		mut row := level.start
		for row < level.end {
			snapshot := host.snapshot(&editor, .editor)
			if crease := host.crease(&snapshot, row, false) {
				range := host.range_to_points(&snapshot, crease.range)
				nested_start := range.start.row + 1
				nested_end := range.end.row
				if level.depth < target_level {
					stack << Level{ start: nested_start, end: nested_end, depth: level.depth + 1 }
				} else if level.depth == target_level {
					// Fold if and only if there is no selection completely contained within the fold region
					mut keep := false
					for selection in display.selections {
						if selection.end.row >= nested_start && selection.start.row <= nested_end {
							keep = true
							break
						}
					}
					if !keep { creases << crease }
				}
				row = max_u32(row + 1, nested_end)
			} else {
				row++
			}
		}
	}
	editor.fold_creases(creases, true, mut host)
}

pub fn (mut editor Editor) unfold_buffers_with_selections(mut host Host) {
	buffer := host.snapshot(&editor, .buffer)
	if buffer.singleton { return }
	for id in selected_buffer_ids(&buffer, true, mut host) { editor.unfold_buffer(id, mut host) }
}

enum Removal {
	unfold
	typed
}

fn (mut editor Editor) remove_folds_with(ranges &[]TextRange, autoscroll bool, removal Removal, inclusive bool, type_tag string, mut host Host) {
	if ranges.len == 0 { return }
	match removal {
		.unfold { host.map_unfold(&editor.display_map, ranges.clone(), inclusive) }
		.typed { host.map_remove_type(&editor.display_map, ranges.clone(), type_tag) }
	}
	if autoscroll { host.autoscroll_fit(&editor) }
	host.notify()
	editor.scrollbar_dirty = true
	editor.indent_guides_dirty = true
}
