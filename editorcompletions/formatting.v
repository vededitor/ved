// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

import encoding.utf8

// The executor owns the formatting future and its buffer. Only the editor is
// weak, so waiting for either native operation cannot keep the editor alive.
pub struct FormatJob implements Owned {
	editor                 WeakEditor
	api                    Api
	buffer                 Entity
	cursor_heads           []Anchor
	push_to_client_history bool
mut:
	on_type_formatting Operation
}

// Anchor equality is the source HashMap's key equality. An owned pair array
// preserves that behavior without substituting numeric offsets for anchors.
struct FormatCursorPin implements Copy {
	head   Anchor
	cursor Anchor
}

pub fn (editor &Editor) trigger_on_type_formatting(input string) ?Task {
	_, character_width := utf8.decode_rune_at(input, 0)
	if character_width == 0 || character_width != input.len {
		return none
	}
	job := editor.capture_format_job(input) or { return none }
	mut api_owner := job.api.clone()
	defer { api_owner.drop() }
	// capture_format_job has released its editor guard before the executor takes
	// the owning job. Native waits therefore never occur under that guard.
	return api_owner.borrow().spawn(Job(job))
}

fn (editor &Editor) capture_format_job(input string) ?FormatJob {
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	state := guard.get()
	if state.project.len == 0 {
		return none
	}
	project := &state.project[0]
	selection := state.newest_selection() or { return none }
	position := selection.head()
	mut snapshot := state.api.borrow().multi_snapshot(&state.context)
	defer { snapshot.drop() }
	mapped := snapshot.borrow().map_anchor(position) or { return none }
	defer { drop_owned(mapped) }
	mut buffer := state.api.borrow().buffer_for_id(&state.context,
		mapped.snapshot.borrow().remote_id()) or { return none }
	defer { buffer.drop() }
	settings := mapped.snapshot.borrow().settings_at(mapped.anchor)
	if !settings.use_on_type_format {
		return none
	}

	// OnTypeFormatting returns a list of edits, no need to pass them between Zed instances,
	// hence we do LSP request & edit on host side only — add formats to host's history.
	push_to_lsp_host_history := true
	// If this is not the host, append its history with new edits.
	push_to_client_history := state.api.borrow().project_is_via_collab(project)
	on_type_formatting := state.api.borrow().on_type_format(project, buffer.clone(),
		mapped.anchor, input, push_to_lsp_host_history) or { return none }

	// Cursors are right-biased, so an edit inserting text at one drags it along. Pin a
	// left-biased copy, keyed by the current anchor so cursors the user moves are skipped.
	mut cursor_heads := []Anchor{}
	for current in state.selections {
		if current.start == current.end {
			cursor_heads << current.head()
		}
	}
	return FormatJob{
		editor:                 editor.downgrade()
		api:                    state.api.clone()
		buffer:                 buffer.clone()
		cursor_heads:           cursor_heads
		push_to_client_history: push_to_client_history
		on_type_formatting:     on_type_formatting
	}
}

pub fn (mut job FormatJob) run() ! {
	// This also releases/cancels the captured future if autoindent or upgrading
	// the weak editor fails before the formatting operation is awaited.
	defer { job.on_type_formatting.drop() }
	if mut waiter := job.api.borrow().wait_for_autoindent(&job.buffer) {
		defer { waiter.drop() }
		output := waiter.wait()!
		drop_owned(output)
	}
	// The short-lived upgrade, snapshot, and read guard all end before wait().
	cursors_to_pin := job.pin_format_cursors()!
	output := job.on_type_formatting.wait()!
	defer { drop_owned(output) }
	if transaction := output.transaction {
		formatted_ranges := job.api.borrow().edited_ranges(&job.buffer, Transaction{ id: transaction.id })
		if job.push_to_client_history {
			// The native history adapter records Instant::now() for this push.
			job.api.borrow().push_transaction(&job.buffer, Transaction{ id: transaction.id })
			job.api.borrow().finalize_buffer_transaction(&job.buffer)
		}
		mut buffer_snapshot := job.api.borrow().buffer_snapshot(&job.buffer)
		defer { buffer_snapshot.drop() }
		formatted_buffer_id := buffer_snapshot.borrow().remote_id()
		job.restore_format_cursors(&cursors_to_pin, formatted_buffer_id, &formatted_ranges)!
	}
}

fn (job &FormatJob) pin_format_cursors() ![]FormatCursorPin {
	mut editor := job.editor.upgrade() or { return error('editor dropped before formatting cursor pinning') }
	defer { editor.drop() }
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	state := guard.get()
	mut snapshot := job.api.borrow().multi_snapshot(&state.context)
	defer { snapshot.drop() }
	mut pins := []FormatCursorPin{}
	for head in job.cursor_heads {
		cursor := snapshot.borrow().anchor_before(head)
		mut previous := -1
		for index in 0 .. pins.len {
			if pins[index].head == head {
				previous = index
				break
			}
		}
		pin := FormatCursorPin{ head: head, cursor: cursor }
		if previous >= 0 {
			pins[previous] = pin
		} else {
			pins << pin
		}
	}
	return pins
}

fn (job &FormatJob) restore_format_cursors(cursors_to_pin &[]FormatCursorPin, formatted_buffer_id u64, formatted_ranges &[]ByteRange) ! {
	mut editor := job.editor.upgrade() or { return error('editor dropped during formatting') }
	defer { editor.drop() }
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	mut snapshot := job.api.borrow().multi_snapshot(&state.context)
	defer { snapshot.drop() }
	mut restored_any_cursor := false
	mut pinned := []Selection{cap: state.selections.len}
	for selection in state.selections {
		if cursor := format_pinned_cursor(&snapshot, &selection, cursors_to_pin,
			formatted_buffer_id, formatted_ranges) {
			restored_any_cursor = true
			pinned << Selection{
				...selection
				start: cursor
				end:   cursor
				goal:  none
			}
		} else {
			pinned << selection
		}
	}
	if restored_any_cursor {
		state.selections = pinned.clone()
		job.api.borrow().effect(&state.context, Effect{
			kind:       .select_anchors_no_scroll
			selections: pinned
		})
	}
	job.api.borrow().effect(&state.context, Effect{ kind: .refresh_document_highlights })
}

fn format_pinned_cursor(snapshot &Snapshot, selection &Selection, cursors_to_pin &[]FormatCursorPin, formatted_buffer_id u64, formatted_ranges &[]ByteRange) ?Anchor {
	if selection.start != selection.end {
		return none
	}
	head := selection.head()
	mut saved_cursor := ?Anchor(none)
	for pin in *cursors_to_pin {
		if pin.head == head {
			saved_cursor = pin.cursor
			break
		}
	}
	cursor := saved_cursor or { return none }
	cursor_mapping := snapshot.borrow().map_anchor(cursor) or { return none }
	defer { drop_owned(cursor_mapping) }
	head_mapping := snapshot.borrow().map_anchor(head) or { return none }
	defer { drop_owned(head_mapping) }
	if cursor_mapping.snapshot.borrow().remote_id() != formatted_buffer_id
		|| head_mapping.snapshot.borrow().remote_id() != formatted_buffer_id {
		return none
	}
	cursor_offset := cursor_mapping.snapshot.borrow().offset(cursor_mapping.anchor)
	head_offset := head_mapping.snapshot.borrow().offset(head_mapping.anchor)
	if cursor_offset == head_offset {
		return none
	}
	// A gap in the formatter's edits means something else, such as a user edit
	// while the request was in flight, moved the cursor.
	mut formatted_end := cursor_offset
	for range in *formatted_ranges {
		if range.end <= formatted_end {
			continue
		}
		if range.start > formatted_end || range.end > head_offset {
			break
		}
		formatted_end = range.end
	}
	if formatted_end == head_offset {
		return cursor
	}
	return none
}
