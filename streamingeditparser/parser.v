// SPDX-License-Identifier: GPL-3.0-or-later
module streamingeditparser

// Missing edit_session DTOs are represented locally; none and an empty string
// remain distinct. Inputs are borrowed and output chunks own independent bytes.
pub struct PartialEdit {
pub:
	old_text ?string
	new_text ?string
}

pub struct Edit {
pub:
	old_text string
	new_text string
}

pub enum EditEventKind {
	old_text
	new_text
}

// Events emitted by StreamingParser for edit-mode input.
pub struct EditEvent {
pub:
	kind       EditEventKind
	edit_index int
	chunk      string
	done       bool
}

// Events emitted by StreamingParser for write-mode input.
pub struct WriteEvent {
pub:
	chunk string
}

// Tracks the streaming state of a single edit to detect deltas.
struct EditStreamState {
mut:
	old_text_emitted_len                int
	old_text_done                       bool
	new_text_emitted_len                int
	new_text_done                       bool
	hold_until_complete                 bool
	buffer_new_text_until_old_text_done bool
}

// Converts incrementally-growing tool call JSON into a stream of chunk events.
// The JSON fixer can temporarily close an incomplete escape with a backslash.
// Delay that trailing byte until a later partial confirms its meaning.
pub struct StreamingParser implements Owned {
mut:
	edit_states         []EditStreamState
	content_emitted_len int
}

// Push the entire current edits array and emit only newly confirmed chunks.
pub fn (mut parser StreamingParser) push_edits(edits &[]PartialEdit) []EditEvent {
	mut events := []EditEvent{}
	for index in 0 .. edits.len {
		partial := edits[index]
		if index >= parser.edit_states.len {
			// A new edit appeared: finalize the previous one if there was one.
			if index > 0 {
				previous := edits[index - 1]
				old_text := previous.old_text or { '' }
				new_text := previous.new_text or { '' }
				events << parser.finalize_previous_edit(index, &old_text, &new_text)
			}
			parser.edit_states << EditStreamState{}
		}
		mut state := parser.edit_states[index]
		if state.old_text_emitted_len == 0 && state.new_text_emitted_len == 0
			&& !state.old_text_done && partial.new_text != none
			&& !state.buffer_new_text_until_old_text_done {
			old_text := partial.old_text or { '' }
			if old_text.len > 0 {
				state.hold_until_complete = true
			} else {
				state.buffer_new_text_until_old_text_done = true
			}
		}
		if state.hold_until_complete {
			parser.edit_states[index] = state
			continue
		}
		// Process old_text changes.
		if old_text := partial.old_text {
			if !state.old_text_done {
				if partial.new_text != none && !state.buffer_new_text_until_old_text_done {
					// new_text appeared after old_text, so emit the remainder as done.
					start := find_char_boundary(&old_text, state.old_text_emitted_len)
					state.old_text_done = true
					state.old_text_emitted_len = old_text.len
					events << EditEvent{ kind: .old_text, edit_index: index, chunk: old_text[start..].clone(), done: true }
				} else {
					safe_end := safe_emit_end_for_edit_text(&old_text)
					safe_start := find_char_boundary(&old_text, state.old_text_emitted_len)
					if safe_end > safe_start {
						state.old_text_emitted_len = safe_end
						events << EditEvent{ kind: .old_text, edit_index: index, chunk: old_text[safe_start..safe_end].clone() }
					}
				}
			}
		}
		// Process new_text changes only after old_text is complete.
		if new_text := partial.new_text {
			if state.old_text_done && !state.new_text_done {
				safe_end := safe_emit_end_for_edit_text(&new_text)
				safe_start := find_char_boundary(&new_text, state.new_text_emitted_len)
				if safe_end > safe_start {
					state.new_text_emitted_len = safe_end
					events << EditEvent{ kind: .new_text, edit_index: index, chunk: new_text[safe_start..safe_end].clone() }
				}
			}
		}
		parser.edit_states[index] = state
	}
	return events
}

// Pass the entire current content string; only its new safe suffix is emitted.
pub fn (mut parser StreamingParser) push_content(content &string) []WriteEvent {
	mut events := []WriteEvent{}
	safe_end := safe_emit_end(content)
	safe_start := find_char_boundary(content, parser.content_emitted_len)
	if safe_end > safe_start {
		parser.content_emitted_len = safe_end
		events << WriteEvent{ chunk: (*content)[safe_start..safe_end].clone() }
	}
	return events
}

// Finalize fully deserialized edits, including unseen edits and held partials.
pub fn (mut parser StreamingParser) finalize_edits(edits &[]Edit) []EditEvent {
	mut events := []EditEvent{}
	for index in 0 .. edits.len {
		edit := edits[index]
		if index >= parser.edit_states.len {
			// This edit was never seen in partials: emit it fully.
			if index > 0 {
				events << parser.finalize_previous_edit(index, &edits[index - 1].old_text, &edits[index - 1].new_text)
			}
			parser.edit_states << EditStreamState{}
		}
		mut state := parser.edit_states[index]
		if state.hold_until_complete {
			state.old_text_done = true
			state.old_text_emitted_len = edit.old_text.len
			state.new_text_done = true
			state.new_text_emitted_len = edit.new_text.len
			state.hold_until_complete = false
			state.buffer_new_text_until_old_text_done = false
			events << EditEvent{ kind: .old_text, edit_index: index, chunk: edit.old_text.clone(), done: true }
			events << EditEvent{ kind: .new_text, edit_index: index, chunk: edit.new_text.clone(), done: true }
			parser.edit_states[index] = state
			continue
		}
		if !state.old_text_done {
			start := find_char_boundary(&edit.old_text, state.old_text_emitted_len)
			state.old_text_done = true
			state.old_text_emitted_len = edit.old_text.len
			events << EditEvent{ kind: .old_text, edit_index: index, chunk: edit.old_text[start..].clone(), done: true }
		}
		if !state.new_text_done {
			start := find_char_boundary(&edit.new_text, state.new_text_emitted_len)
			state.new_text_done = true
			state.new_text_emitted_len = edit.new_text.len
			events << EditEvent{ kind: .new_text, edit_index: index, chunk: edit.new_text[start..].clone(), done: true }
		}
		parser.edit_states[index] = state
	}
	return events
}

// Finalized content no longer needs a trailing escape-byte holdback.
pub fn (mut parser StreamingParser) finalize_content(content &string) []WriteEvent {
	mut events := []WriteEvent{}
	start := find_char_boundary(content, parser.content_emitted_len)
	if content.len > start {
		parser.content_emitted_len = content.len
		events << WriteEvent{ chunk: (*content)[start..].clone() }
	}
	return events
}

// Finalize index - 1 when a new edit appears; an empty result replaces Rust's
// private Option<SmallVec> because callers only append the produced events.
fn (mut parser StreamingParser) finalize_previous_edit(new_index int, old_text &string, new_text &string) []EditEvent {
	mut events := []EditEvent{}
	if new_index == 0 || parser.edit_states.len == 0 { return events }
	previous_index := new_index - 1
	if previous_index >= parser.edit_states.len { return events }
	mut state := parser.edit_states[previous_index]
	if state.hold_until_complete {
		state.old_text_done = true
		state.old_text_emitted_len = old_text.len
		state.new_text_done = true
		state.new_text_emitted_len = new_text.len
		state.hold_until_complete = false
		state.buffer_new_text_until_old_text_done = false
		events << EditEvent{ kind: .old_text, edit_index: previous_index, chunk: old_text.clone(), done: true }
		events << EditEvent{ kind: .new_text, edit_index: previous_index, chunk: new_text.clone(), done: true }
		parser.edit_states[previous_index] = state
		return events
	}
	if !state.old_text_done {
		start := find_char_boundary(old_text, state.old_text_emitted_len)
		state.old_text_done = true
		state.old_text_emitted_len = old_text.len
		events << EditEvent{ kind: .old_text, edit_index: previous_index, chunk: (*old_text)[start..].clone(), done: true }
	}
	if !state.new_text_done {
		start := find_char_boundary(new_text, state.new_text_emitted_len)
		state.new_text_done = true
		state.new_text_emitted_len = new_text.len
		state.buffer_new_text_until_old_text_done = false
		events << EditEvent{ kind: .new_text, edit_index: previous_index, chunk: (*new_text)[start..].clone(), done: true }
	}
	parser.edit_states[previous_index] = state
	return events
}

// Hold back the trailing backslash introduced by incomplete JSON escape repair.
fn safe_emit_end(text &string) int {
	return if text.ends_with('\\') { text.len - 1 } else { text.len }
}

fn safe_emit_end_for_edit_text(text &string) int {
	safe_end := safe_emit_end(text)
	// Inspect the ASCII newline byte at a known UTF-8 boundary.
	return if safe_end > 0 && (*text)[safe_end - 1] == u8(10) { safe_end - 1 } else { safe_end }
}

// A corrected escape may change byte boundaries between partial JSON values.
fn find_char_boundary(text &string, target int) int {
	if target >= text.len { return text.len }
	mut pos := target
	// UTF-8 continuation bytes never start a character.
	for pos > 0 && (*text)[pos] & 0xc0 == 0x80 { pos-- }
	return pos
}
