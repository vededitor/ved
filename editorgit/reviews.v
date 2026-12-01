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

// git.rs:L2478:C125 translated
// Compares two DiffHunkKeys for equality by resolving their anchors.
pub fn hunk_keys_match(host &Host, snapshot &Snapshot, a &DiffHunkKey, b &DiffHunkKey) bool {
	return a.file_path == b.file_path && anchor_point(host, snapshot, a.hunk_start_anchor) == anchor_point(host, snapshot, b.hunk_start_anchor)
}

// git.rs:L747:C059 translated
// Returns the total count of stored review comments across all hunks.
pub fn total_review_comment_count(editor &Editor) u64 {
	mut count := u64(0)
	for group in editor.comments { count += u64(group.comments.len) }
	return count
}

fn review_changed(editor &Editor) {
	command(&editor.host, Command{ kind: .review_comments_changed, target: editor.entity.id, number: total_review_comment_count(editor) })
}

// git.rs:L1132:C067 translated
// Returns comments for a specific hunk, ordered by creation time.
pub fn comments_for_hunk(editor &Editor, key &DiffHunkKey, snapshot &Snapshot) Comments {
	for group in editor.comments {
		if hunk_keys_match(&editor.host, snapshot, &group.key, key) {
			return Comments{ values: group.comments.clone() }
		}
	}
	return Comments{}
}

// git.rs:L1148:C068 translated
// Returns the count of comments for a specific hunk.
pub fn hunk_comment_count(editor &Editor, key &DiffHunkKey, snapshot &Snapshot) u64 {
	for group in editor.comments {
		if hunk_keys_match(&editor.host, snapshot, &group.key, key) {
			return u64(group.comments.len)
		}
	}
	return 0
}

// git.rs:L755:C060 translated
// Adds a new review comment to a specific hunk.
pub fn add_review_comment(mut editor Editor, key DiffHunkKey, comment string, range AnchorRange) u64 {
	id := editor.next_comment_id
	editor.next_comment_id++
	stored := stored_review_comment_new(id, comment, range)
	snapshot := editor_snapshot(editor)
	// git.rs:L771:C061 translated
	// Find existing entry for this hunk or add a new one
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

// git.rs:L1164:C069 translated
// Removes a review comment by ID from any hunk.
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

// git.rs:L1179:C070 translated
// Updates a review comment's text by ID.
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

// git.rs:L1200:C071 translated
// Sets a comment's editing state.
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

// git.rs:L1216:C072 translated
// Removes review comments whose anchors are no longer valid or whose
// git.rs:L1217:C073 translated
// associated diff hunks no longer exist.
// git.rs:L1218:C074 translated
//
// git.rs:L1219:C075 translated
// This should be called when the buffer changes to prevent orphaned comments
// git.rs:L1220:C076 translated
// from accumulating.
pub fn cleanup_orphaned_review_comments(mut editor Editor) {
	snapshot := editor_snapshot(editor)
	original := total_review_comment_count(editor)
	mut kept := []CommentGroup{}
	for group in editor.comments {
		// git.rs:L1225:C077 translated
		// Remove comments with invalid hunk anchors
		if !anchor_valid(&editor.host, &snapshot, group.key.hunk_start_anchor) { continue }
		mut comments := []StoredReviewComment{}
		// git.rs:L1229:C078 translated
		// Also clean up individual comments with invalid anchor ranges
		for comment in group.comments {
			if anchor_valid(&editor.host, &snapshot, comment.range.start) && anchor_valid(&editor.host, &snapshot, comment.range.end) {
				comments << comment.clone()
			}
		}
		// git.rs:L1236:C079 translated
		// Remove empty hunk entries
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

// git.rs:L730:C055 translated
// Returns the prompt editor for the diff review overlay, if one is active.
// git.rs:L731:C056 translated
// This is primarily used for testing.
pub fn diff_review_prompt_editor(editor &Editor) Natives {
	if editor.overlays.len == 0 { return Natives{} }
	return Natives{ values: [clone_native(&editor.overlays[0].prompt_editor)] }
}

// git.rs:L738:C057 translated
// Sets whether the comments section is expanded in the diff review overlay.
// git.rs:L739:C058 translated
// This is primarily used for testing.
pub fn set_diff_review_comments_expanded(mut editor Editor, expanded bool) {
	for i in 0 .. editor.overlays.len { editor.overlays[i].comments_expanded = expanded }
	notify(editor)
}

// git.rs:L1109:C065 translated
// Dismisses all diff review overlays.
pub fn dismiss_all_diff_review_overlays(mut editor Editor) {
	if editor.overlays.len == 0 { return }
	mut ids := []u64{}
	for overlay in editor.overlays { if overlay.block_id !in ids { ids << overlay.block_id } }
	editor.overlays.clear()
	command(&editor.host, Command{ kind: .remove_blocks, target: editor.entity.id, ids: ids.clone() })
}

// git.rs:L2397:C115 translated
// Dismisses overlays that have no comments stored for their hunks.
// git.rs:L2398:C116 translated
// Keeps overlays that have at least one comment.
pub fn dismiss_overlays_without_comments(mut editor Editor) {
	snapshot := editor_snapshot(editor)
	// git.rs:L2402:C117 translated
	// First, compute which overlays have comments (to avoid borrow issues with retain)
	mut keep := []bool{}
	for overlay in editor.overlays {
		keep << (hunk_comment_count(editor, &overlay.key, &snapshot) > 0)
	}
	// git.rs:L2409:C118 translated
	// Now collect block IDs to remove and retain overlays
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

// git.rs:L2061:C109 translated
// Calculates the appropriate block height for the diff review overlay.
// git.rs:L2062:C110 translated
// Height is in lines: 2 for input row, 1 for header when comments exist,
// git.rs:L2063:C111 translated
// and 2 lines per comment when expanded.
pub fn calculate_overlay_height(editor &Editor, key &DiffHunkKey, expanded bool, snapshot &Snapshot) u32 {
	count := hunk_comment_count(editor, key, snapshot)
	// git.rs:L2071:C112 translated
	// Input row with avatar and buttons
	if count == 0 { return 2 }
	// git.rs:L2076:C113 translated
	// Header (1 line) + 2 lines per comment
	if expanded { return 2 + 1 + u32(count) * 2 }
	// git.rs:L2079:C114 translated
	// Just header when collapsed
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
	// git.rs:L567:C035 translated
	// Convert display rows to multibuffer points
	start := display_to_point(&editor.host, &snapshot, Point{ row: start_row }, .left)
	end := display_to_point(&editor.host, &snapshot, Point{ row: end_row }, .left)
	last := Point{ row: end.row, column: line_len(&editor.host, &snapshot, end.row) }
	// git.rs:L576:C036 translated
	// Create anchor range for the selected lines (start of first line to end of last line)
	range := AnchorRange{ start: make_anchor(&editor.host, &snapshot, start, true), end: make_anchor(&editor.host, &snapshot, last, false) }
	// git.rs:L584:C037 translated
	// Compute the hunk key for this display row
	path := query(&editor.host, Query{ kind: .range_to_buffers, target: snapshot.owner.id, points: PointRange{ start: start, end: start }, text: 'file_path_at' })
	key := DiffHunkKey{ file_path: path.text.clone(), hunk_start_anchor: make_anchor(&editor.host, &snapshot, start, false) }
	// git.rs:L595:C038 translated
	// Check if we already have an overlay for this hunk
	for overlay in editor.overlays {
		if hunk_keys_match(&editor.host, &snapshot, &overlay.key, &key) {
			// git.rs:L599:C039 translated
			// Just focus the existing overlay's prompt editor
			command(&editor.host, Command{ kind: .focus, target: overlay.prompt_editor.id })
			return
		}
	}
	// git.rs:L605:C040 translated
	// Dismiss overlays that have no comments for their hunks
	dismiss_overlays_without_comments(mut editor)
	// git.rs:L608:C041 translated
	// Get the current user's avatar URI from the project's user_store
	mut avatar := []string{}
	if editor.project.len > 0 {
		reply := query(&editor.host, Query{ kind: .avatar_uri, target: editor.project[0].id })
		if reply.present { avatar << reply.text.clone() }
	}
	// git.rs:L617:C042 translated
	// Create anchor at the end of the last row so the block appears immediately below it
	// git.rs:L618:C043 translated
	// Use multibuffer coordinates for anchor creation
	block_anchor := make_anchor(&editor.host, &snapshot, last, true)
	// git.rs:L625:C045 translated
	// Create the prompt editor for the review input
	prompt := create(&editor.host, CreateRequest{ kind: .prompt_editor, text: 'Add a review comment...', flag: true })
	assert prompt.natives.len == 1
	// git.rs:L632:C046 translated
	// Register the Newline action on the prompt editor to submit the review
	subscription := subscribe(&editor.host, Callback{ kind: .submit_review, weak_editor: [weak_editor(editor)], natives: [clone_native(&prompt.natives[0])], host: editor.host.clone() })
	// git.rs:L647:C047 translated
	// Calculate initial height based on existing comments for this hunk
	height := calculate_overlay_height(editor, &key, true, &snapshot)
	// git.rs:L650:C048 translated
	// Create the overlay block
	block := create(&editor.host, CreateRequest{ kind: .insert_block, target: editor.entity.id, anchor: block_anchor, sticky: true, below: true, priority: 0, height: height, callbacks: [overlay_callback(editor, &prompt.natives[0], &key)] })
	if block.ids.len == 0 {
		log_error(&editor.host, 'Failed to insert diff review overlay block')
		return
	}
	// git.rs:L622:C044 translated
	// Retain the hunk key already computed for this overlay.
	editor.overlays << DiffReviewOverlay{ range: range, block_id: block.ids[0], prompt_editor: clone_native(&prompt.natives[0]), key: key.clone(), comments_expanded: true, avatar_uri: avatar.clone(), subscription: clone_native(&subscription) }
	// git.rs:L687:C049 translated
	// Focus the prompt editor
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

// git.rs:L694:C050 translated
// Stores the diff review comment locally.
// git.rs:L695:C051 translated
// Comments are stored per-hunk and can later be batch-submitted to the Agent panel.
pub fn submit_diff_review_comment(mut editor Editor) {
	// git.rs:L697:C052 translated
	// Find the overlay that currently has focus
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
	// git.rs:L717:C053 translated
	// Clear the prompt editor but keep the overlay open
	if focused < editor.overlays.len {
		command(&editor.host, Command{ kind: .clear_editor, target: editor.overlays[focused].prompt_editor.id })
	}
	// git.rs:L724:C054 translated
	// Refresh the overlay to update the block height for the new comment
	refresh_diff_review_overlay_height(mut editor, &key)
	notify(editor)
}

// git.rs:L1122:C066 translated
// Action handler for SubmitDiffReviewComment.
pub fn submit_diff_review_comment_action(mut editor Editor) {
	submit_diff_review_comment(mut editor)
}

// git.rs:L1249:C080 translated
// Toggles the expanded state of the comments section in the overlay.
pub fn toggle_review_comments_expanded(mut editor Editor) {
	// git.rs:L1256:C081 translated
	// Find the overlay that currently has focus, or use the first one
	mut focused := -1
	for i, overlay in editor.overlays {
		if is_focused(&editor.host, &overlay.prompt_editor) {
			focused = i
			break
		}
	}
	// git.rs:L1266:C082 translated
	// If no focused overlay found, toggle the first one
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

// git.rs:L1280:C083 translated
// Handles the EditReviewComment action - sets a comment into editing mode.
pub fn edit_review_comment(mut editor Editor, id u64) {
	// git.rs:L1289:C084 translated
	// Set the comment to editing mode
	set_comment_editing(mut editor, id, true)
	// git.rs:L1292:C085 translated
	// Find the overlay for this comment and create its inline editor if needed.
	// git.rs:L1293:C086 translated
	// First, find which hunk this comment belongs to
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
			// git.rs:L1315:C087 translated
			// Find the comment text
			text := text_for_comment(editor, id)
			// git.rs:L1324:C088 translated
			// Create inline editor
			inline_editor := create(&editor.host, CreateRequest{ kind: .inline_editor, flag: true })
			assert inline_editor.natives.len == 1
			command(&editor.host, Command{ kind: .set_text, target: inline_editor.natives[0].id, text: text.clone() })
			// git.rs:L1329:C089 translated
			// Select all text for easy replacement
			command(&editor.host, Command{ kind: .select_all, target: inline_editor.natives[0].id })
			// git.rs:L1334:C090 translated
			// Register the Newline action to confirm the edit
			subscription := subscribe(&editor.host, Callback{ kind: .confirm_edit, id: id, weak_editor: [weak_editor(editor)], natives: [clone_native(&inline_editor.natives[0])], host: editor.host.clone() })
			// git.rs:L1353:C092 translated
			// Focus the inline editor
			command(&editor.host, Command{ kind: .focus, target: inline_editor.natives[0].id })
			// git.rs:L1348:C091 translated
			// Store the subscription beside the inline editor to keep its action handler alive.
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

// git.rs:L1365:C093 translated
// Confirms an inline edit of a review comment.
pub fn confirm_edit_review_comment(mut editor Editor, id u64) {
	// git.rs:L1372:C094 translated
	// Get the new text from the inline editor
	// git.rs:L1373:C095 translated
	// Find the overlay containing this comment's inline editor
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
		// git.rs:L1403:C096 translated
		// Remove the inline editor and its subscription
		remove_inline_editor(mut editor, id, &keys.values[0], &snapshot)
	}
	// git.rs:L1415:C097 translated
	// Clear editing state
	set_comment_editing(mut editor, id, false)
}

// git.rs:L1419:C098 translated
// Cancels an inline edit of a review comment.
pub fn cancel_edit_review_comment(mut editor Editor, id u64) {
	// git.rs:L1426:C099 translated
	// Find which hunk this comment belongs to
	keys := key_for_comment(editor, id)
	if keys.values.len > 0 {
		snapshot := editor_snapshot(editor)
		// git.rs:L1438:C100 translated
		// Remove the inline editor and its subscription
		remove_inline_editor(mut editor, id, &keys.values[0], &snapshot)
	}
	// git.rs:L1451:C101 translated
	// Clear editing state
	set_comment_editing(mut editor, id, false)
}

// git.rs:L1455:C102 translated
// Action handler for ConfirmEditReviewComment.
pub fn confirm_edit_review_comment_action(mut editor Editor, id u64) {
	confirm_edit_review_comment(mut editor, id)
}

// git.rs:L1465:C103 translated
// Action handler for CancelEditReviewComment.
pub fn cancel_edit_review_comment_action(mut editor Editor, id u64) {
	cancel_edit_review_comment(mut editor, id)
}

// git.rs:L1475:C104 translated
// Handles the DeleteReviewComment action - removes a comment.
pub fn delete_review_comment(mut editor Editor, id u64) {
	// git.rs:L1482:C105 translated
	// Get the hunk key before removing the comment
	// git.rs:L1483:C106 translated
	// Find the hunk key from the comment itself
	keys := key_for_comment(editor, id)
	// git.rs:L1496:C107 translated
	// Also get it from the overlay for refresh purposes
	mut refresh := Keys{ values: keys.values.clone() }
	if refresh.values.len == 0 && editor.overlays.len > 0 {
		refresh.values << editor.overlays[0].key.clone()
	}
	remove_review_comment(mut editor, id)
	// git.rs:L1504:C108 translated
	// Refresh the overlay height after removing a comment
	if refresh.values.len > 0 { refresh_diff_review_overlay_height(mut editor, &refresh.values[0]) }
}

// git.rs:L2426:C119 translated
// Refreshes the diff review overlay block to update its height and renderer.
// git.rs:L2427:C120 translated
// Resizes and replaces the existing block to avoid the flicker of removing and inserting it.
pub fn refresh_diff_review_overlay_height(mut editor Editor, key &DiffHunkKey) {
	snapshot := editor_snapshot(editor)
	// git.rs:L2434:C121 translated
	// Borrow the matching overlay and clone the prompt/key into its replacement renderer.
	for overlay in editor.overlays {
		if !hunk_keys_match(&editor.host, &snapshot, &overlay.key, key) { continue }
		// git.rs:L2452:C122 translated
		// Calculate new height
		height := calculate_overlay_height(editor, key, overlay.comments_expanded, &snapshot)
		// git.rs:L2455:C123 translated
		// Resize the existing block to update its height without flicker.
		command(&editor.host, Command{ kind: .resize_block, target: editor.entity.id, auxiliary: overlay.block_id, number: height })
		// git.rs:L2460:C124 translated
		// Replace the existing render callback to update its content without flicker.
		command(&editor.host, Command{ kind: .replace_block, target: editor.entity.id, auxiliary: overlay.block_id, callbacks: [overlay_callback(editor, &overlay.prompt_editor, key)] })
		return
	}
}
