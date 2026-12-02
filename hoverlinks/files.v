// SPDX-License-Identifier: GPL-3.0-or-later
module hoverlinks

// After opening a file, navigate to its optional row/column using the editor's
// external-input clipping rules. Both source coordinates are one-based.
// hover_links.rs adapted L890-L890
// After opening a file, navigate the editor to the row/column position if present.
// end hover_links.rs adapted
pub fn (target &ResolvedFileTarget) navigate_item_to_position(item Entity, host &Host) {
	row := target.row or { return }
	column := target.column or { u32(0) }
	c := host.core.get()
	editor := c.api.item_editor(c.id, &item) or { return }
	buffer := c.api.singleton_buffer(c.id, &editor) or { return }
	snapshot := host.buffer_snapshot(&buffer)
	r := if row > 0 { row - 1 } else { u32(0) }
	col := if column > 0 { column - 1 } else { u32(0) }
	point := c.api.point_from_external_input(c.id, &snapshot, r, col)
	c.api.go_to_point_silently(c.id, &editor, point)
}

// Async find_file is a uniquely owned continuation. The caller retains it and
// polls on project/executor wakeups. Its snapshots and buffer/project entities
// survive suspension; dropping it cancels any outstanding native resolve task.
pub fn find_file(buffer &Entity, project Entity, position Anchor, host &Host) ?FileSearch {
	snapshot := host.buffer_snapshot(buffer)
	filename := surrounding_filename(&snapshot, position, host) or { return none }
	candidates := link_pattern_file_candidates(&filename.text)
	return FileSearch{ project: project, buffer: buffer.clone(), snapshot: snapshot, filename: filename, candidates: candidates }
}

fn (mut search FileSearch) next_attempt(host &Host) ?FileAttempt {
	c := host.core.get()
	for search.index < search.candidates.len {
		candidate := &search.candidates[search.index]
		// hover_links.rs adapted L955-L959
		// For each candidate extracted by link_pattern_file_candidates, try resolving in order:
		// 1. The raw candidate string
		// 2. The path portion after stripping `:row:col` suffix
		// 3. With language-specific file extensions appended to raw candidate
		// 4. With language-specific file extensions appended to stripped path
		// end hover_links.rs adapted
		// Try raw, row/column-stripped, raw plus each language suffix, then
		// stripped plus each suffix. Do not inspect later phases before a miss.
		// hover_links.rs adapted L961-L961
		// Try the raw candidate first.
		// end hover_links.rs adapted
		if search.phase == .raw {
			search.phase = .stripped
			return FileAttempt{ path: candidate.path.clone(), range: candidate.range }
		}
		if search.phase == .stripped {
			// hover_links.rs adapted L973-L974
			// Parse row:col suffix once per candidate for use in fallback attempts.
			// This handles patterns like `file.rs:83:1`, `file.rs:83`, and `file.rs:20:in`.
			// end hover_links.rs adapted
			// Parse once, only after the raw candidate failed to resolve to a file.
			// This includes file.rs:83:1, file.rs:83, and file.rs:20:in spellings.
			search.parsed << c.api.parse_path_position(c.id, &candidate.path)
			search.phase = .raw_suffixes
			parsed := &search.parsed[0]
			// hover_links.rs adapted L978-L978
			// Try resolving just the path portion (without :row:col).
			// end hover_links.rs adapted
			if parsed.row != none {
				return FileAttempt{ path: parsed.path.clone(), range: candidate.range, row: parsed.row, column: parsed.column }
			}
		}
		// hover_links.rs adapted L992-L992
		// Try with language-specific suffixes.
		// end hover_links.rs adapted
		if search.phase == .raw_suffixes {
			for search.suffix_index < search.snapshot.path_suffixes.len {
				extension := '.' + search.snapshot.path_suffixes[search.suffix_index]
				search.suffix_index++
				if candidate.path.ends_with(extension) { continue }
				return FileAttempt{ path: candidate.path + extension, range: candidate.range }
			}
			search.phase = .stripped_suffixes
			search.suffix_index = 0
		}
		// hover_links.rs adapted L1014-L1014
		// Try with language-specific suffixes on the stripped path.
		// end hover_links.rs adapted
		if search.phase == .stripped_suffixes {
			parsed := &search.parsed[0]
			if parsed.row != none {
				for search.suffix_index < search.snapshot.path_suffixes.len {
					extension := '.' + search.snapshot.path_suffixes[search.suffix_index]
					search.suffix_index++
					if parsed.path.ends_with(extension) { continue }
					return FileAttempt{ path: parsed.path + extension, range: candidate.range, row: parsed.row, column: parsed.column }
				}
			}
			search.index++
			search.phase = .raw
			search.suffix_index = 0
			search.parsed.clear()
		}
	}
	return none
}

fn check_path(project &Entity, buffer &Entity, path &string, host &Host) TaskLease {
	c := host.core.get()
	return host.adopt_task(c.api.resolve_path(c.id, project, buffer, path))
}

pub fn (mut search FileSearch) poll(host &Host) FilePoll {
	if search.complete { return FilePoll{ ready: true } }
	c := host.core.get()
	for {
		if search.task.len == 0 {
			attempt := search.next_attempt(host) or {
				search.complete = true
				return FilePoll{ ready: true }
			}
			search.task << check_path(&search.project, &search.buffer, &attempt.path, host)
			search.active_attempt << attempt
		}
		result := c.api.poll_path(c.id, search.task[0].task_id())
		if !result.ready { return FilePoll{} }
		search.task[0].finish()
		search.task.clear()
		if path := result.path {
			// Resolving a directory never completes find_file successfully.
			if path.is_file {
				search.complete = true
				attempt := &search.active_attempt[0]
				// hover_links.rs adapted L947-L947
				// Compute the highlight range for a pattern_range within the candidate string.
				// end hover_links.rs adapted
				// Only a successful candidate needs its precise source highlight.
				start := host.offset(&search.snapshot, search.filename.range.start) + attempt.range.start
				end := host.offset(&search.snapshot, search.filename.range.end) - (search.filename.text.len - attempt.range.end)
				range := AnchorRange{ start: host.anchor_at(&search.snapshot, start, .left), end: host.anchor_at(&search.snapshot, end, .right) }
				return FilePoll{ ready: true, found: FoundFile{ range: range, target: ResolvedFileTarget{ resolved_path: path, row: attempt.row, column: attempt.column } } }
			}
		}
		search.active_attempt.clear()
	}
}
