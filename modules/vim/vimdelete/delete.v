module vimdelete

import modules.vim.vimchange as vc

// Re-export the shared owning selection type used by the newline helpers.
pub type Selection = vc.Selection

pub fn delete_motion(mut vim vc.Vim, motion vc.Motion, times ?u64, forced_motion bool, mut cx vc.Context) {
	cx.app.stop_recording()
	if mut editor := cx.app.update_editor() {
		details := editor.text_layout_details()
		editor.begin_transaction()
		editor.set_clip_at_line_ends(false)
		mut original_columns := map[u64]u32{}
		mut motion_kind := ?vc.MotionKind(none)
		mut ranges := []vc.PointRange{}
		snapshot := editor.snapshot()
		mut selections := editor.selections()
		for mut selection in selections {
			original_columns[selection.id] = selection.head().column
			kind := cx.motions.expand_selection(&motion, &snapshot, mut selection, times, &details, forced_motion)
			ranges << vc.PointRange{start: snapshot.to_point(selection.start), end: snapshot.to_point(selection.end)}
			linewise := if found_kind := kind { found_kind == .linewise } else { false }
			if linewise {
				start := snapshot.to_point(selection.start)
				end := snapshot.to_point(selection.end)
				if end.row < snapshot.max_point().row {
					selection.end = snapshot.point_to_display(vc.Point{row: end.row + 1})
				} else if start.row > 0 {
					selection.start = snapshot.point_to_display(vc.Point{row: start.row - 1, column: snapshot.line_len(start.row - 1)})
				}
			}
			if found := kind { if motion_kind == none { motion_kind = found } }
		}
		editor.change_selections(selections, .default_effects)
		if kind := motion_kind {
			editor.copy_ranges(kind, false, ranges)
			editor.delete_selections_with_linked_edits()
			editor.set_clip_at_line_ends(true)
			updated_snapshot := editor.snapshot()
			mut cursors := editor.selections()
			for mut selection in cursors {
				mut cursor := selection.head()
				if kind == .linewise {
					if column := original_columns[selection.id] { cursor.column = column }
				}
				cursor = updated_snapshot.clip_display(cursor, .left)
				selection.collapse_to(cursor, selection.goal.clone())
			}
			editor.change_selections(cursors, .default_effects)
			editor.refresh_edit_prediction(true, false, .buffer_edit)
		}
		editor.end_transaction()
		drop_owned(editor)
	}
}

pub fn delete_object(mut vim vc.Vim, object vc.Object, around bool, times ?u64, mut cx vc.Context) {
	cx.app.stop_recording()
	if mut editor := cx.app.update_editor() {
		editor.begin_transaction()
		editor.set_clip_at_line_ends(false)
		mut should_move_to_start := map[u64]bool{}
		mut column_before_move := map[u64]u32{}
		target_mode := cx.objects.target_visual_mode(&object, vim.mode, around)
		snapshot := editor.snapshot()
		mut selections := editor.selections()
		for mut selection in selections {
			cursor_point := snapshot.to_point(selection.head())
			if target_mode == .visual_line { column_before_move[selection.id] = cursor_point.column }
			cx.objects.expand_selection(&object, &snapshot, mut selection, around, times)
			offset_start := snapshot.to_offset(selection.start, .left)
			offset_end := snapshot.to_offset(selection.end, .left)
			range_start := snapshot.to_offset(selection.start, .left)
			range_end := snapshot.to_offset(selection.end, .right)
			mut contains_only_newlines := offset_start != offset_end
			for entry in snapshot.chars_at(range_start) {
				if entry.offset >= range_end { break }
				if entry.ch != `\n` { contains_only_newlines = false; break }
			}
			end_chars := snapshot.chars_at(range_end)
			end_at_newline := end_chars.len > 0 && end_chars[0].ch == `\n`
			if (around || object.kind == .sentence) && contains_only_newlines {
				if end_at_newline { move_selection_end_to_next_line(&snapshot, mut selection) }
				else { move_selection_start_to_previous_line(&snapshot, mut selection, mut should_move_to_start) }
			}
			cancelled := around && selection.start == selection.end
			if object.kind == .paragraph && !cancelled {
				if ends_at_eof(&snapshot, &selection) { move_selection_start_to_previous_line(&snapshot, mut selection, mut should_move_to_start) }
				if end_at_newline { move_selection_end_to_next_line(&snapshot, mut selection) }
			}
		}
		editor.change_selections(selections, .default_effects)
		editor.copy_selections_content(.exclusive)
		editor.delete_selections_with_linked_edits()
		editor.set_clip_at_line_ends(true)
		updated_snapshot := editor.snapshot()
		mut cursors := editor.selections()
		for mut selection in cursors {
			mut cursor := selection.head()
			if should_move_to_start[selection.id] {
				cursor.column = 0
			} else if column := column_before_move[selection.id] {
				if column > 0 {
					mut point := updated_snapshot.to_point(cursor)
					point.column = column
					cursor = updated_snapshot.point_to_display(updated_snapshot.clip_point(point, .left))
				}
			}
			cursor = updated_snapshot.clip_display(cursor, .left)
			selection.collapse_to(cursor, selection.goal.clone())
		}
		editor.change_selections(cursors, .default_effects)
		editor.refresh_edit_prediction(true, false, .buffer_edit)
		editor.end_transaction()
		drop_owned(editor)
	}
}

fn move_selection_start_to_previous_line(snapshot &vc.Snapshot, mut selection vc.Selection, mut should_move map[u64]bool) {
	start := snapshot.to_offset(selection.start, .left)
	if selection.start.row > 0 {
		should_move[selection.id] = true
		selection.start = snapshot.offset_to_display(start - 1)
	}
}

pub fn move_selection_end_to_next_line(snapshot &vc.Snapshot, mut selection vc.Selection) {
	end := snapshot.to_offset(selection.end, .left)
	selection.end = snapshot.offset_to_display(end + 1)
}

pub fn ends_at_eof(snapshot &vc.Snapshot, selection &vc.Selection) bool {
	return snapshot.to_point(selection.end) == snapshot.max_point()
}
