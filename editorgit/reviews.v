// SPDX-License-Identifier: GPL-3.0-or-later
module editorgit

pub fn drag_row_range(drag DiffReviewDragState, host &Host, snapshot &Snapshot) RowRange {
	start := anchor_display_point(host, snapshot, drag.start_anchor).row
	end := anchor_display_point(host, snapshot, drag.current_anchor).row
	return RowRange{
		start: if start < end { start } else { end }
		end:   if start > end {
			start
		} else {
			end
		}
	}
}

pub fn stored_review_comment_new(id u64, comment string, range AnchorRange) StoredReviewComment {
	return StoredReviewComment{ id: id, comment: comment.clone(), range: range, is_editing: false }
}

pub fn hunk_keys_match(host &Host, snapshot &Snapshot, a &DiffHunkKey, b &DiffHunkKey) bool {
	return a.file_path == b.file_path && anchor_point(host, snapshot, a.hunk_start_anchor) == anchor_point(host, snapshot, b.hunk_start_anchor)
}

pub fn total_review_comment_count(editor &Editor) u64 {
	mut count := u64(0)
	for group in editor.comments { count += u64(group.comments.len) }
	return count
}

fn review_changed(editor &Editor) {
	command(&editor.host, Command{ kind: .review_comments_changed, target: editor.entity.id, number: total_review_comment_count(editor) })
}

pub fn comments_for_hunk(editor &Editor, key &DiffHunkKey, snapshot &Snapshot) Comments {
	for group in editor.comments {
		if hunk_keys_match(&editor.host, snapshot, &group.key, key) {
			return Comments{ values: group.comments.clone() }
		}
	}
	return Comments{}
}

pub fn hunk_comment_count(editor &Editor, key &DiffHunkKey, snapshot &Snapshot) u64 {
	for group in editor.comments {
		if hunk_keys_match(&editor.host, snapshot, &group.key, key) {
			return u64(group.comments.len)
		}
	}
	return 0
}

pub fn add_review_comment(mut editor Editor, key DiffHunkKey, comment string, range AnchorRange) u64 {
	id := editor.next_comment_id
	editor.next_comment_id++
	stored := stored_review_comment_new(id, comment, range)
	snapshot := editor_snapshot(editor)
	mut found := -1
	for i, group in editor.comments {
		if hunk_keys_match(&editor.host, &snapshot, &group.key, &key) {
			found = i
			break
		}
	}
	if found >= 0 {
		editor.comments[found].comments << stored.clone()
	} else {
		editor.comments << CommentGroup{ key: key.clone(), comments: [stored.clone()] }
	}
	review_changed(editor)
	notify(editor)
	return id
}

pub fn remove_review_comment(mut editor Editor, id u64) bool {
	for i, group in editor.comments {
		for j, comment in group.comments {
			if comment.id != id { continue }
			editor.comments[i].comments.delete(j)
			review_changed(editor)
			notify(editor)
			return true
		}
	}
	return false
}

pub fn update_review_comment(mut editor Editor, id u64, text string) bool {
	for i, group in editor.comments {
		for j, comment in group.comments {
			if comment.id != id { continue }
			editor.comments[i].comments[j].comment = text.clone()
			editor.comments[i].comments[j].is_editing = false
			review_changed(editor)
			notify(editor)
			return true
		}
	}
	return false
}

pub fn set_comment_editing(mut editor Editor, id u64, editing bool) {
	for i, group in editor.comments {
		for j, comment in group.comments {
			if comment.id != id { continue }
			editor.comments[i].comments[j].is_editing = editing
			notify(editor)
			return
		}
	}
}

fn anchor_valid(host &Host, snapshot &Snapshot, anchor Anchor) bool {
	reply := query(host, Query{ kind: .anchor_valid, target: snapshot.owner.id, anchor: anchor })
	return reply.flag
}

pub fn cleanup_orphaned_review_comments(mut editor Editor) {
	snapshot := editor_snapshot(editor)
	original := total_review_comment_count(editor)
	mut kept := []CommentGroup{}
	for group in editor.comments {
		if !anchor_valid(&editor.host, &snapshot, group.key.hunk_start_anchor) { continue }
		mut comments := []StoredReviewComment{}
		for comment in group.comments {
			if anchor_valid(&editor.host, &snapshot, comment.range.start) && anchor_valid(&editor.host, &snapshot, comment.range.end) {
				comments << comment.clone()
			}
		}
		if comments.len > 0 {
			kept << CommentGroup{ key: group.key.clone(), comments: comments.clone() }
		}
	}
	editor.comments = kept.clone()
	if total_review_comment_count(editor) != original {
		review_changed(editor)
		notify(editor)
	}
}

pub fn show_diff_review_button(editor &Editor) bool { return editor.show_review_button }

pub fn start_diff_review_drag(mut editor Editor, display_row u32) {
	snapshot := editor_snapshot(editor)
	point := display_to_point(&editor.host, &snapshot, Point{ row: display_row }, .left)
	anchor := make_anchor(&editor.host, &snapshot, point, false)
	editor.review_drag = [DiffReviewDragState{ start_anchor: anchor, current_anchor: anchor }]
	notify(editor)
}

pub fn update_diff_review_drag(mut editor Editor, display_row u32) {
	if editor.review_drag.len == 0 { return }
	snapshot := editor_snapshot(editor)
	point := display_to_point(&editor.host, &snapshot, Point{ row: display_row }, .left)
	anchor := make_anchor(&editor.host, &snapshot, point, false)
	editor.review_drag[0] = DiffReviewDragState{ start_anchor: editor.review_drag[0].start_anchor, current_anchor: anchor }
	notify(editor)
}

pub fn end_diff_review_drag(mut editor Editor) {
	if editor.review_drag.len > 0 {
		drag := editor.review_drag[0]
		editor.review_drag.clear()
		snapshot := editor_snapshot(editor)
		rows := drag_row_range(drag, &editor.host, &snapshot)
		show_diff_review_overlay(mut editor, rows)
	}
	notify(editor)
}

pub fn cancel_diff_review_drag(mut editor Editor) {
	editor.review_drag.clear()
	notify(editor)
}

pub fn diff_review_prompt_editor(editor &Editor) Natives {
	if editor.overlays.len == 0 { return Natives{} }
	return Natives{ values: [clone_native(&editor.overlays[0].prompt_editor)] }
}

pub fn set_diff_review_comments_expanded(mut editor Editor, expanded bool) {
	for i in 0 .. editor.overlays.len { editor.overlays[i].comments_expanded = expanded }
	notify(editor)
}

pub fn dismiss_all_diff_review_overlays(mut editor Editor) {
	if editor.overlays.len == 0 { return }
	mut ids := []u64{}
	for overlay in editor.overlays { if overlay.block_id !in ids { ids << overlay.block_id } }
	editor.overlays.clear()
	command(&editor.host, Command{ kind: .remove_blocks, target: editor.entity.id, ids: ids.clone() })
}

pub fn dismiss_overlays_without_comments(mut editor Editor) {
	snapshot := editor_snapshot(editor)
	mut keep := []bool{}
	for overlay in editor.overlays {
		keep << (hunk_comment_count(editor, &overlay.key, &snapshot) > 0)
	}
	mut kept := []DiffReviewOverlay{}
	mut removed := []u64{}
	for i, overlay in editor.overlays {
		if keep[i] {
			kept << overlay.clone()
		} else if overlay.block_id !in removed {
			removed << overlay.block_id
		}
	}
	editor.overlays = kept.clone()
	if removed.len > 0 {
		command(&editor.host, Command{ kind: .remove_blocks, target: editor.entity.id, ids: removed.clone() })
	}
}

fn overlay_callback(editor &Editor, prompt &Native, key &DiffHunkKey) Callback {
	return Callback{ kind: .render_overlay, weak_editor: [weak_editor(editor)], natives: [clone_native(prompt)], key: [key.clone()], host: editor.host.clone() }
}

pub fn calculate_overlay_height(editor &Editor, key &DiffHunkKey, expanded bool, snapshot &Snapshot) u32 {
	count := hunk_comment_count(editor, key, snapshot)
	if count == 0 { return 2 }
	if expanded { return 2 + 1 + u32(count) * 2 }
	return 3
}

pub fn show_diff_review_overlay(mut editor Editor, display_rows RowRange) {
	start_row := if display_rows.start < display_rows.end {
		display_rows.start
	} else {
		display_rows.end
	}
	end_row := if display_rows.start > display_rows.end {
		display_rows.start
	} else {
		display_rows.end
	}
	snapshot := editor_snapshot(editor)
	start := display_to_point(&editor.host, &snapshot, Point{ row: start_row }, .left)
	end := display_to_point(&editor.host, &snapshot, Point{ row: end_row }, .left)
	last := Point{ row: end.row, column: line_len(&editor.host, &snapshot, end.row) }
	range := AnchorRange{ start: make_anchor(&editor.host, &snapshot, start, true), end: make_anchor(&editor.host, &snapshot, last, false) }
	path := query(&editor.host, Query{ kind: .range_to_buffers, target: snapshot.owner.id, points: PointRange{ start: start, end: start }, text: 'file_path_at' })
	key := DiffHunkKey{ file_path: path.text.clone(), hunk_start_anchor: make_anchor(&editor.host, &snapshot, start, false) }
	for overlay in editor.overlays {
		if hunk_keys_match(&editor.host, &snapshot, &overlay.key, &key) {
			command(&editor.host, Command{ kind: .focus, target: overlay.prompt_editor.id })
			return
		}
	}
	dismiss_overlays_without_comments(mut editor)
	mut avatar := []string{}
	if editor.project.len > 0 {
		reply := query(&editor.host, Query{ kind: .avatar_uri, target: editor.project[0].id })
		if reply.present { avatar << reply.text.clone() }
	}
	block_anchor := make_anchor(&editor.host, &snapshot, last, true)
	prompt := create(&editor.host, CreateRequest{ kind: .prompt_editor, text: 'Add a review comment...', flag: true })
	assert prompt.natives.len == 1
	subscription := subscribe(&editor.host, Callback{ kind: .submit_review, weak_editor: [weak_editor(editor)], natives: [clone_native(&prompt.natives[0])], host: editor.host.clone() })
	height := calculate_overlay_height(editor, &key, true, &snapshot)
	block := create(&editor.host, CreateRequest{ kind: .insert_block, target: editor.entity.id, anchor: block_anchor, sticky: true, below: true, priority: 0, height: height, callbacks: [overlay_callback(editor, &prompt.natives[0], &key)] })
	if block.ids.len == 0 {
		log_error(&editor.host, 'Failed to insert diff review overlay block')
		return
	}
	editor.overlays << DiffReviewOverlay{ range: range, block_id: block.ids[0], prompt_editor: clone_native(&prompt.natives[0]), key: key.clone(), comments_expanded: true, avatar_uri: avatar.clone(), subscription: clone_native(&subscription) }
	command(&editor.host, Command{ kind: .focus, target: prompt.natives[0].id })
	notify(editor)
}

fn is_focused(host &Host, editor &Native) bool {
	reply := query(host, Query{ kind: .is_focused, target: editor.id })
	return reply.flag
}

fn editor_text(host &Host, editor &Native) string {
	reply := query(host, Query{ kind: .text, target: editor.id })
	return reply.text.clone()
}

pub fn rust_trim(text string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && rust_whitespace(runes[start]) { start++ }
	for end > start && rust_whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn rust_whitespace(c rune) bool {
	return c in [rune(9), 10, 11, 12, 13, 32, 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f,
		0x3000] || (c >= 0x2000 && c <= 0x200a)
}

pub fn submit_diff_review_comment(mut editor Editor) {
	mut focused := -1
	for i, overlay in editor.overlays {
		if is_focused(&editor.host, &overlay.prompt_editor) {
			focused = i
			break
		}
	}
	if focused < 0 { return }
	raw := editor_text(&editor.host, &editor.overlays[focused].prompt_editor)
	text := rust_trim(raw)
	if text.len == 0 { return }
	key := editor.overlays[focused].key.clone()
	range := editor.overlays[focused].range
	add_review_comment(mut editor, key.clone(), text.clone(), range)
	if focused < editor.overlays.len {
		command(&editor.host, Command{ kind: .clear_editor, target: editor.overlays[focused].prompt_editor.id })
	}
	refresh_diff_review_overlay_height(mut editor, &key)
	notify(editor)
}

pub fn submit_diff_review_comment_action(mut editor Editor) {
	submit_diff_review_comment(mut editor)
}

pub fn toggle_review_comments_expanded(mut editor Editor) {
	mut focused := -1
	for i, overlay in editor.overlays {
		if is_focused(&editor.host, &overlay.prompt_editor) {
			focused = i
			break
		}
	}
	if focused < 0 && editor.overlays.len > 0 { focused = 0 }
	if focused < 0 { return }
	editor.overlays[focused].comments_expanded = !editor.overlays[focused].comments_expanded
	key := editor.overlays[focused].key.clone()
	refresh_diff_review_overlay_height(mut editor, &key)
	notify(editor)
}

fn key_for_comment(editor &Editor, id u64) Keys {
	for group in editor.comments {
		for comment in group.comments {
			if comment.id == id { return Keys{ values: [group.key.clone()] } }
		}
	}
	return Keys{}
}

fn text_for_comment(editor &Editor, id u64) string {
	for group in editor.comments {
		for comment in group.comments { if comment.id == id { return comment.comment.clone() } }
	}
	return ''
}

pub fn edit_review_comment(mut editor Editor, id u64) {
	set_comment_editing(mut editor, id, true)
	keys := key_for_comment(editor, id)
	if keys.values.len > 0 {
		snapshot := editor_snapshot(editor)
		for i, overlay in editor.overlays {
			if !hunk_keys_match(&editor.host, &snapshot, &overlay.key, &keys.values[0]) { continue }
			mut present := false
			for inline_edit in overlay.inline_edits {
				if inline_edit.id == id {
					present = true
					break
				}
			}
			if present { break }
			text := text_for_comment(editor, id)
			inline_editor := create(&editor.host, CreateRequest{ kind: .inline_editor, flag: true })
			assert inline_editor.natives.len == 1
			command(&editor.host, Command{ kind: .set_text, target: inline_editor.natives[0].id, text: text.clone() })
			command(&editor.host, Command{ kind: .select_all, target: inline_editor.natives[0].id })
			subscription := subscribe(&editor.host, Callback{ kind: .confirm_edit, id: id, weak_editor: [weak_editor(editor)], natives: [clone_native(&inline_editor.natives[0])], host: editor.host.clone() })
			command(&editor.host, Command{ kind: .focus, target: inline_editor.natives[0].id })
			editor.overlays[i].inline_edits << InlineEdit{ id: id, editor: clone_native(&inline_editor.natives[0]), subscription: clone_native(&subscription) }
			break
		}
	}
	notify(editor)
}

fn remove_inline_editor(mut editor Editor, id u64, key &DiffHunkKey, snapshot &Snapshot) {
	for i, overlay in editor.overlays {
		if !hunk_keys_match(&editor.host, snapshot, &overlay.key, key) { continue }
		for j, inline_edit in overlay.inline_edits {
			if inline_edit.id == id {
				editor.overlays[i].inline_edits.delete(j)
				break
			}
		}
		break
	}
}

pub fn confirm_edit_review_comment(mut editor Editor, id u64) {
	keys := key_for_comment(editor, id)
	snapshot := editor_snapshot(editor)
	if keys.values.len > 0 {
		mut texts := []string{}
		for overlay in editor.overlays {
			if !hunk_keys_match(&editor.host, &snapshot, &overlay.key, &keys.values[0]) { continue }
			for inline_edit in overlay.inline_edits {
				if inline_edit.id == id {
					raw := editor_text(&editor.host, &inline_edit.editor)
					texts << rust_trim(raw)
					break
				}
			}
			break
		}
		if texts.len > 0 && texts[0].len > 0 {
			update_review_comment(mut editor, id, texts[0].clone())
		}
		remove_inline_editor(mut editor, id, &keys.values[0], &snapshot)
	}
	set_comment_editing(mut editor, id, false)
}

pub fn cancel_edit_review_comment(mut editor Editor, id u64) {
	keys := key_for_comment(editor, id)
	if keys.values.len > 0 {
		snapshot := editor_snapshot(editor)
		remove_inline_editor(mut editor, id, &keys.values[0], &snapshot)
	}
	set_comment_editing(mut editor, id, false)
}

pub fn confirm_edit_review_comment_action(mut editor Editor, id u64) {
	confirm_edit_review_comment(mut editor, id)
}

pub fn cancel_edit_review_comment_action(mut editor Editor, id u64) {
	cancel_edit_review_comment(mut editor, id)
}

pub fn delete_review_comment(mut editor Editor, id u64) {
	keys := key_for_comment(editor, id)
	mut refresh := Keys{ values: keys.values.clone() }
	if refresh.values.len == 0 && editor.overlays.len > 0 {
		refresh.values << editor.overlays[0].key.clone()
	}
	remove_review_comment(mut editor, id)
	if refresh.values.len > 0 { refresh_diff_review_overlay_height(mut editor, &refresh.values[0]) }
}

pub fn refresh_diff_review_overlay_height(mut editor Editor, key &DiffHunkKey) {
	snapshot := editor_snapshot(editor)
	for overlay in editor.overlays {
		if !hunk_keys_match(&editor.host, &snapshot, &overlay.key, key) { continue }
		height := calculate_overlay_height(editor, key, overlay.comments_expanded, &snapshot)
		command(&editor.host, Command{ kind: .resize_block, target: editor.entity.id, auxiliary: overlay.block_id, number: height })
		command(&editor.host, Command{ kind: .replace_block, target: editor.entity.id, auxiliary: overlay.block_id, callbacks: [overlay_callback(editor, &overlay.prompt_editor, key)] })
		return
	}
}
