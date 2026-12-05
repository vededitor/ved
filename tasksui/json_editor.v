// SPDX-License-Identifier: GPL-3.0-or-later
module tasksui

import sync.arc

// Insert a pretty-printed task object into the top-level JSON array, leaving the
// edit unsaved and moving the cursor to the new task inside the transaction.
pub fn insert_task_json_into_editor(new_task string, mut editor JsonEditor) ! {
	content := arc.new(editor.text())
	parsed := editor.parse_json(content.get())!
	if parsed.trees.len == 0 { return error('could not parse tasks file') }
	// TODO: use "." anchor to only match last object
	mut query := editor.begin_json_query(parsed.trees[0].clone(), content.clone(), .last_object)
	mut last_offset := ?int(none)
	for {
		item := editor.next_json_match(query.get().id) or { break }
		if position := item.first_capture_end { last_offset = position }
	}
	query.drop()
	mut edits := []TextEdit{}
	mut cursor := 0
	if position := last_offset {
		edits << TextEdit{start: position, end: position, text: ',\n${new_task}'}
		cursor = position + ',\n  '.len
	} else {
		mut arrays := editor.begin_json_query(parsed.trees[0].clone(), content.clone(), .array)
		if item := editor.next_json_match(arrays.get().id) {
			if end := item.first_capture_end { position := end - 1; edits << TextEdit{start: position, end: position, text: '\n${new_task}\n'}; cursor = position + '\n  '.len }
		} else {
			edits << TextEdit{start: 0, end: 0, text: '[\n${new_task}\n]'}
			cursor = '[\n  '.len
		}
		arrays.drop()
	}
	editor.transact_task_edit(EditCommand{edits: edits, cursor_offset: cursor})
}
