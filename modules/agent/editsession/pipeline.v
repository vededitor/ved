// SPDX-License-Identifier: GPL-3.0-or-later
module editsession

import modules.project.lsplogstore as native
import modules.agent.streamingeditparser as parser
import modules.agent.streamingfuzzymatcher as fuzzy
import modules.text.streamingdiff as diff

pub fn agent_edit_buffer(buffer &native.Entity, edits []BufferEdit, action_log &native.Entity, mut host Host) {
	// Edits a buffer and reports the edit to the action log in the same effect
	// cycle. This ensures the action log's subscription handler sees the version
	// already updated by `buffer_edited`, so it does not misattribute the agent's
	// edit as a user edit.
	effect := host.begin_effect()
	host.start_transaction(buffer)
	host.edit_buffer(buffer, edits)
	host.end_transaction_agent(buffer)
	host.log_buffer(action_log, buffer, .edited)
	_ = effect.id()
}

pub fn (mut pipeline WritePipeline) process_event(event &parser.WriteEvent, buffer &native.Entity, context &EditSessionContext, mut host Host) {
	snapshot := host.buffer_snapshot(buffer)
	start := if pipeline.content_written { snapshot.text.len } else { 0 }
	agent_edit_buffer(buffer, [BufferEdit{ range: snapshot.range(start, snapshot.text.len, false), text: event.chunk.clone() }], &context.action_log, mut host)
	context.set_agent_location(buffer.downgrade(), Anchor{ buffer_id: snapshot.buffer_id, bias: .maximum }, mut host)
	pipeline.content_written = true
}

pub fn (mut pipeline EditPipeline) ensure_resolving_old_text(buffer &native.Entity, mut host Host) {
	if pipeline.streaming.len > 0 { return }
	snapshot := host.buffer_snapshot(buffer)
	if pipeline.matcher.len == 0 {
		pipeline.matcher << fuzzy.new_matcher(snapshot.fuzzy_snapshot())
	} else {
		pipeline.matcher[0].refresh(snapshot.fuzzy_snapshot())
	}
}

pub fn extract_match(matches fuzzy.SearchMatches, snapshot &Snapshot, edit_index int, file_changed_since_last_read bool) !ResolvedMatch {
	if matches.matches.len == 0 {
		changed := if file_changed_since_last_read {
			' The file has changed on disk since you last read it.'
		} else {
			''
		}
		return error('Could not find matching text for edit at index ${edit_index}. The old_text did not match any content in the file.${changed} Please read the file again to get the current content.')
	}
	if matches.matches.len == 1 {
		return ResolvedMatch{ search_match: matches.matches[0].clone(), is_exact: matches.kind == .exact }
	}
	mut lines := []string{}
	for search_match in matches.matches {
		lines << (snapshot.row(search_match.range.start) + 1).str()
	}
	return error('Edit ${edit_index} matched multiple locations in the file at lines: ${lines.join(', ')}. Please provide more context in old_text to uniquely identify the location.')
}

pub fn apply_char_operations(operations &[]diff.CharOperation, buffer &native.Entity, snapshot &Snapshot, start_cursor int, action_log &native.Entity, mut host Host) int {
	mut edit_cursor := start_cursor
	mut edits := []BufferEdit{}
	for operation in operations {
		match operation.kind {
			.insert {
				anchor := snapshot.anchor(edit_cursor, .after)
				edits << BufferEdit{ range: AnchorRange{ start: anchor, end: anchor }, text: operation.text.clone() }
			}
			.delete {
				delete_end := edit_cursor + operation.bytes
				edits << BufferEdit{ range: snapshot.range(edit_cursor, delete_end, true), text: '' }
				edit_cursor = delete_end
			}
			.keep { edit_cursor += operation.bytes }
		}
	}
	if edits.len > 0 { agent_edit_buffer(buffer, edits, action_log, mut host) }
	return edit_cursor
}

pub fn (mut pipeline EditPipeline) process_event(event &parser.EditEvent, buffer &native.Entity, diff_entity &native.Entity, abs_path &string, context &EditSessionContext, event_stream &native.Entity, mut host Host) ! {
	if event.kind == .old_text {
		host.log_debug("old_text_chunk: done=${event.done}, chunk='${event.chunk}'")
		pipeline.ensure_resolving_old_text(buffer, mut host)
		if pipeline.matcher.len == 0 { return }
		if !event.done {
			if event.chunk.len > 0 {
				if range := pipeline.matcher[0].push(&event.chunk, none) {
					snapshot := host.buffer_snapshot(buffer)
					host.reveal_diff(diff_entity, snapshot.range(range.start, range.end, false))
					context.set_agent_location(buffer.downgrade(), snapshot.anchor(range.end, .before), mut host)
				}
			}
			return
		}
		if event.chunk.len > 0 { pipeline.matcher[0].push(&event.chunk, none) }
		matches := pipeline.matcher[0].finish()
		snapshot := host.buffer_snapshot(buffer)
		resolved := extract_match(matches, &snapshot, event.edit_index, pipeline.file_changed_since_last_read)!
		range := resolved.search_match.range
		host.reveal_diff(diff_entity, snapshot.range(range.start, range.end, false))
		line := snapshot.row(range.start)
		// ACP numbers lines from 1.
		host.update_location(event_stream, abs_path, line + 1)
		buffer_line := snapshot.line(line)
		query_lines := pipeline.matcher[0].query_lines()
		query_line := if query_lines.len > 0 { query_lines[0].clone() } else { '' }
		contextual_delta := compute_indent_delta(line_indent(&buffer_line), line_indent(&query_line))
		// An exact range may start mid-line, where the retained prefix already
		// provides the first replacement line's indentation.
		first_delta := if resolved.is_exact { IndentDelta{} } else { contextual_delta }
		// Query row 0 is excluded: its delta is `first_line_delta`,
		// which intentionally differs when the model stripped the
		// first line's indentation.
		mut pairs := []IndentPair{}
		for pair in resolved.search_match.line_pairs {
			if pair.query_row == 0 || int(pair.query_row) >= query_lines.len { continue }
			text := snapshot.line(pair.buffer_row)
			pairs << IndentPair{ buffer: line_indent(&text), query: line_indent(&query_lines[int(pair.query_row)]) }
		}
		rest_delta := compute_rest_indent_delta(contextual_delta, &pairs)
		strip := range.end < snapshot.text.len && snapshot.text[range.end] == `\n`
		old_text := snapshot.text[range.start..range.end].clone()
		host.log_debug('edit[${event.edit_index}] old_text matched at ${range.start}..${range.end}: ${old_text}')
		pipeline.streaming = [StreamingEdit{ streaming_diff: diff.new_diff(old_text), edit_cursor: range.start, reindenter: new_reindenter(first_delta, rest_delta), original_snapshot: host.buffer_snapshot(buffer), strip_trailing_newline: strip }]
		pipeline.matcher = []fuzzy.StreamingFuzzyMatcher{}
		context.set_agent_location(buffer.downgrade(), snapshot.anchor(range.end, .before), mut host)
		return
	}
	host.log_debug("new_text_chunk: done=${event.done}, chunk='${event.chunk}'")
	if pipeline.streaming.len == 0 {
		// The source takes current_edit even when it is still resolving old text.
		if event.done { pipeline.matcher = []fuzzy.StreamingFuzzyMatcher{} }
		return
	}
	if event.done {
		finish_streaming_edit(pipeline.streaming.pop(), &event.chunk, buffer, context, mut host)
		return
	}
	mut current := &pipeline.streaming[0]
	reindented := current.reindenter.push(&event.chunk)
	if reindented.len == 0 { return }
	operations := current.streaming_diff.push_new(&reindented)
	mut cursor := current.edit_cursor
	cursor = apply_char_operations(&operations, buffer, &current.original_snapshot, cursor, &context.action_log, mut host)
	current.edit_cursor = cursor
	context.set_agent_location(buffer.downgrade(), current.original_snapshot.anchor(cursor, .before), mut host)
}

fn finish_streaming_edit(value StreamingEdit, chunk &string, buffer &native.Entity, context &EditSessionContext, mut host Host) {
	mut current := value
	text := if current.strip_trailing_newline && chunk.ends_with('\n') {
		chunk[..chunk.len - 1].clone()
	} else {
		chunk.clone()
	}
	mut final_text := current.reindenter.push(&text)
	final_text += current.reindenter.finish()
	host.log_debug("new_text_chunk: done=true, final_text='${final_text}'")
	mut operations := if final_text.len == 0 {
		[]diff.CharOperation{}
	} else {
		current.streaming_diff.push_new(&final_text)
	}
	mut cursor := current.edit_cursor
	snapshot := current.original_snapshot.clone()
	operations << current.streaming_diff.finish()
	cursor = apply_char_operations(&operations, buffer, &snapshot, cursor, &context.action_log, mut host)
	context.set_agent_location(buffer.downgrade(), snapshot.anchor(cursor, .before), mut host)
}

pub fn (mut session EditSession) finalize_edit(edits []parser.Edit, event_stream &native.Entity, mut host Host) ! {
	match mut session.pipeline {
		EditPipeline {
			events := session.parser.finalize_edits(&edits)
			for event in events {
				session.pipeline.process_event(&event, &session.buffer, &session.diff, &session.abs_path, session.context.get(), event_stream, mut host)!
			}
			host.log_debug('Got edits:')
			for edit in edits {
				host.log_debug("  old_text: '${edit.old_text.replace('\n', '\\n')}', new_text: '${edit.new_text.replace('\n', '\\n')}'")
			}
		}
		else { return error('Cannot finalize edits on a write session') }
	}
}

pub fn (mut session EditSession) finalize_write(content &string, mut host Host) ! {
	match mut session.pipeline {
		WritePipeline {
			events := session.parser.finalize_content(content)
			for event in events {
				session.pipeline.process_event(&event, &session.buffer, session.context.get(), mut host)
			}
		}
		else { return error('Cannot finalize a write on an edit session') }
	}
}

pub fn (mut session EditSession) process_edit(edits ?&[]parser.PartialEdit, event_stream &native.Entity, mut host Host) ! {
	match mut session.pipeline {
		EditPipeline {
			if entries := edits {
				events := session.parser.push_edits(entries)
				for event in events {
					session.pipeline.process_event(&event, &session.buffer, &session.diff, &session.abs_path, session.context.get(), event_stream, mut host)!
				}
			}
		}
		else { return error('Cannot apply partial edits on a write session') }
	}
}

pub fn (mut session EditSession) process_write(content ?&string, mut host Host) ! {
	match mut session.pipeline {
		WritePipeline {
			if text := content {
				events := session.parser.push_content(text)
				for event in events {
					session.pipeline.process_event(&event, &session.buffer, session.context.get(), mut host)
				}
			}
		}
		else { return error('Cannot apply partial content on an edit session') }
	}
}
