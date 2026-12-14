// SPDX-License-Identifier: GPL-3.0-or-later
module editablecontext

import math
import sync.arc

pub fn collect_editable_context[H](input CollectionInput, mut host H) !RelatedFiles {
	mut ranges := RangesByBuffer{}
	if ContextSource.cursor_excerpt in input.context_sources {
		collect_cursor_excerpt_context(mut ranges, input.active_buffer.clone(), input.cursor_position, mut host)
	}
	if ContextSource.current_file in input.context_sources {
		collect_current_file_context(mut ranges, input.active_buffer.clone(), mut host)
	}
	if ContextSource.edit_history in input.context_sources {
		collect_edit_history_context(mut ranges, &input.edit_history, mut host)
	}
	if ContextSource.edit_history_file in input.context_sources {
		collect_edit_history_file_context(mut ranges, &input.edit_history, mut host)
	}
	if ContextSource.git_log in input.context_sources {
		collect_git_log_context(mut ranges, &input.project, &input.active_buffer, mut host)
	}
	// Oracle snippets precede BM25 so a byte budget retains expected edit sites.
	if ContextSource.oracle_snippet in input.context_sources {
		collect_oracle_snippet_context(mut ranges, &input.project, &input.oracle_targets, mut host)
	}
	if ContextSource.bm25 in input.context_sources {
		collect_bm25_context_ranges(mut ranges, &input.project, &input.active_buffer, input.cursor_position, &input.edit_history, mut host)
	}
	if ContextSource.oracle_file in input.context_sources {
		collect_oracle_file_context(mut ranges, &input.project, &input.oracle_targets, mut host)
	}
	mut files := []RelatedFile{}
	for index in 0 .. ranges.entries.len {
		if file := related_file_for_ranges(&input.project, ranges.entries[index].buffer, ranges.entries[index].ranges.clone(), mut host) {
			files << file
		}
	}
	files.sort_with_compare(fn (a &RelatedFile, b &RelatedFile) int {
		mut a_order := ~u64(0)
		mut b_order := ~u64(0)
		for excerpt in a.excerpts { a_order = math.min(a_order, excerpt.order) }
		for excerpt in b.excerpts { b_order = math.min(b_order, excerpt.order) }
		return if a_order < b_order {
			-1
		} else if a_order > b_order {
			1
		} else {
			0
		}
	})
	// Release the collector's retained captures at completion, as the Rust
	// async frame does when its owned arguments leave scope.
	drop_owned(ranges)
	drop_owned(input)
	return RelatedFiles{ files: files }
}

pub fn collect_cursor_excerpt_context[H](mut ranges RangesByBuffer, active arc.Arc[BufferHandle], cursor Anchor, mut host H) {
	snapshot := host.snapshot(&active)
	range := expanded_anchor_range(&snapshot, AnchorRange{ start: cursor, end: cursor }, cursor_context_line_count)
	drop_owned(snapshot)
	push_context_range(mut ranges, active, range, 0, .cursor_excerpt)
}

pub fn collect_current_file_context[H](mut ranges RangesByBuffer, active arc.Arc[BufferHandle], mut host H) {
	collect_full_buffer_context(mut ranges, active, 0, .current_file, mut host)
}

pub fn collect_edit_history_context[H](mut ranges RangesByBuffer, history &[]EditHistoryContextEntry, mut host H) {
	for index, entry in history {
		snapshot := host.snapshot(&entry.buffer)
		range := expanded_anchor_range(&snapshot, entry.edited_range, edit_history_context_line_count)
		drop_owned(snapshot)
		push_context_range(mut ranges, entry.buffer.clone(), range, u64(index) + 1, .edit_history)
	}
}

pub fn collect_edit_history_file_context[H](mut ranges RangesByBuffer, history &[]EditHistoryContextEntry, mut host H) {
	next := next_context_order(&ranges)
	mut seen := map[u64]bool{}
	mut index := u64(0)
	for entry in history {
		id := entry.buffer.get().id
		if id in seen { continue }
		seen[id] = true
		collect_full_buffer_context(mut ranges, entry.buffer.clone(), next + index, .edit_history_file, mut host)
		index++
	}
	drop_owned(seen)
}

pub fn collect_bm25_context_ranges[H](mut ranges RangesByBuffer, project &arc.Arc[ProjectHandle], active &arc.Arc[BufferHandle], cursor Anchor, history &[]EditHistoryContextEntry, mut host H) {
	next := next_context_order(&ranges)
	candidates := host.await_bm25(project, active, cursor, history, next)
	for candidate in &candidates.values {
		collect_bm25_candidate_context(mut ranges, project, candidate.clone(), mut host)
	}
	drop_owned(candidates)
}

pub fn collect_bm25_candidate_context[H](mut ranges RangesByBuffer, project &arc.Arc[ProjectHandle], candidate Bm25Candidate, mut host H) {
	defer { drop_owned(candidate) }
	opened := open_buffer_for_path(project, &candidate.path, mut host) or {
		message := 'failed to open BM25 context path ${candidate.path}: ${err}'
		host.debug(&message)
		return
	}
	if opened.values.len == 0 {
		message := 'failed to find BM25 context path: ${candidate.path}'
		host.debug(&message)
		drop_owned(opened)
		return
	}
	buffer := opened.values[0].clone()
	drop_owned(opened)
	snapshot := host.snapshot(&buffer)
	range := anchor_range_for_row_range(&snapshot, candidate.row_range) or {
		drop_owned(snapshot)
		drop_owned(buffer)
		return
	}
	drop_owned(snapshot)
	push_context_range(mut ranges, buffer, range, candidate.order, .bm25)
}

pub fn collect_oracle_file_context[H](mut ranges RangesByBuffer, project &arc.Arc[ProjectHandle], targets &[]OracleTarget, mut host H) {
	next := next_context_order(&ranges)
	mut seen := map[u64]bool{}
	mut index := u64(0)
	for target in targets {
		path := &target.path.get().value
		opened := open_buffer_for_path(project, path, mut host) or {
			message := 'failed to open oracle file path ${*path}: ${err}'
			host.debug(&message)
			continue
		}
		if opened.values.len == 0 {
			message := 'failed to find oracle file path: ${*path}'
			host.debug(&message)
			drop_owned(opened)
			continue
		}
		buffer := opened.values[0].clone()
		drop_owned(opened)
		id := buffer.get().id
		if id in seen {
			drop_owned(buffer)
			continue
		}
		seen[id] = true
		collect_full_buffer_context(mut ranges, buffer, next + index, .oracle_file, mut host)
		index++
	}
	drop_owned(seen)
}

pub fn collect_oracle_snippet_context[H](mut ranges RangesByBuffer, project &arc.Arc[ProjectHandle], targets &[]OracleTarget, mut host H) {
	next := next_context_order(&ranges)
	mut index := u64(0)
	for target in targets {
		if target.row_ranges.len == 0 { continue }
		path := &target.path.get().value
		opened := open_buffer_for_path(project, path, mut host) or {
			message := 'failed to open oracle snippet path ${*path}: ${err}'
			host.debug(&message)
			continue
		}
		if opened.values.len == 0 {
			message := 'failed to find oracle snippet path: ${*path}'
			host.debug(&message)
			drop_owned(opened)
			continue
		}
		buffer := opened.values[0].clone()
		drop_owned(opened)
		for rows in target.row_ranges {
			snapshot := host.snapshot(&buffer)
			above := oracle_snippet_padding(path, rows.start, 0, mut host)
			below := oracle_snippet_padding(path, rows.end, 1, mut host)
			start := snap_start_row_to_block_boundary(&snapshot, saturating_sub(rows.start, above), rows.start)
			// Pure insertions still cover one core row; end is exclusive.
			core_end := math.max(rows.end, rows.start + 1)
			end := snap_end_row_to_block_boundary(&snapshot, saturating_sub(saturating_add(core_end, below), 1), saturating_sub(core_end, 1)) + 1
			range := anchor_range_for_row_range(&snapshot, RowRange{ start: start, end: end }) or {
				drop_owned(snapshot)
				continue
			}
			drop_owned(snapshot)
			push_context_range(mut ranges, buffer.clone(), range, next + index, .oracle_snippet)
			index++
		}
		drop_owned(buffer)
	}
}

pub fn oracle_snippet_padding[H](path &string, row u32, salt u32, mut host H) u32 {
	// std::Path::hash and collections::FxHasher remain a typed dependency.
	hash := host.hash_path_row_salt(path, row, salt)
	span := u64(oracle_snippet_max_context_line_count - oracle_snippet_min_context_line_count)
	return oracle_snippet_min_context_line_count + u32(hash % (span + 1))
}

pub fn open_buffer_for_path[H](project &arc.Arc[ProjectHandle], path &string, mut host H) !OptionalBuffer {
	owned_path := path.clone()
	defer { drop_owned(owned_path) }
	without_prefix := host.path_without_first_component(&owned_path)
	defer { drop_owned(without_prefix) }
	mut found := host.find_project_path(project, &owned_path)
	defer { drop_owned(found) }
	if found.values.len == 0 && without_prefix.len > 0 {
		found = host.find_project_path(project, &without_prefix)
	}
	if found.values.len == 0 { return OptionalBuffer{} }
	buffer := host.await_open_buffer(project, found.values[0].clone())!
	return OptionalBuffer{ values: [buffer] }
}

pub fn collect_full_buffer_context[H](mut ranges RangesByBuffer, buffer arc.Arc[BufferHandle], order u64, source ContextSource, mut host H) {
	snapshot := host.snapshot(&buffer)
	range := full_file_anchor_range(&snapshot)
	drop_owned(snapshot)
	push_context_range(mut ranges, buffer, range, order, source)
}

pub fn next_context_order(ranges &RangesByBuffer) u64 {
	mut found := false
	mut maximum := u64(0)
	for index in 0 .. ranges.entries.len {
		for range in ranges.entries[index].ranges {
			maximum = math.max(maximum, range.order)
			found = true
		}
	}
	return if found { maximum + 1 } else { 0 }
}

pub fn collect_git_log_context[H](mut ranges RangesByBuffer, project &arc.Arc[ProjectHandle], active &arc.Arc[BufferHandle], mut host H) {
	context := host.git_log_context(project, active) or { return }
	defer { drop_owned(context) }
	if !context.project_is_local || !context.worktree_is_local { return }
	index := host.await_git_log_index(&context.worktree_abs_path) or {
		message := 'failed to build git log context index: ${err}'
		host.debug(&message)
		return
	}
	defer { drop_owned(index) }
	next := next_context_order(&ranges)
	related := host.git_log_related(&index, &context.active_path, git_log_context_file_count)
	defer { drop_owned(related) }
	for offset, path in &related.paths {
		relative := host.relative_unix_path(path) or { continue }
		project_path := ProjectPath{ worktree_id: context.worktree_id, path: relative }
		buffer := host.await_open_buffer(project, project_path) or {
			message := 'failed to open git log related buffer: ${err}'
			host.debug(&message)
			continue
		}
		snapshot := host.snapshot(&buffer)
		max_row := math.min(git_log_context_line_count, snapshot.max_point().row)
		range := AnchorRange{ start: snapshot.anchor_before(Point{}), end: snapshot.anchor_after(Point{ row: max_row, column: snapshot.line_len(max_row) }) }
		drop_owned(snapshot)
		push_context_range(mut ranges, buffer, range, next + u64(offset), .git_log)
	}
}

pub fn push_context_range(mut ranges RangesByBuffer, buffer arc.Arc[BufferHandle], range AnchorRange, order u64, source ContextSource) {
	id := buffer.get().id
	for mut entry in ranges.entries {
		if entry.buffer.get().id == id {
			entry.ranges << EditableContextRange{ range: range, order: order, context_source: source }
			drop_owned(buffer)
			return
		}
	}
	ranges.entries << BufferRanges{ buffer: buffer, ranges: [EditableContextRange{ range: range, order: order, context_source: source }] }
}

pub fn related_file_for_ranges[H](project &arc.Arc[ProjectHandle], buffer &arc.Arc[BufferHandle], ranges []EditableContextRange, mut host H) ?RelatedFile {
	snapshot := host.snapshot(buffer)
	defer { drop_owned(snapshot) }
	location := host.file_location(project, buffer) or { return none }
	defer { drop_owned(location) }
	path := shared_text('${location.root_name}/${location.relative_path}')
	mut resolved := resolved_context_ranges(ranges, &snapshot)
	split_overlapping_ranges(mut resolved)
	mut excerpts := []RelatedExcerpt{}
	for range in resolved {
		excerpts << RelatedExcerpt{ row_range: RowRange{ start: range.range.start.row, end: range.range.end.row }, text: shared_text(snapshot.text_for_range(range.range)), order: range.order, context_source: range.context_source }
	}
	return RelatedFile{ path: path, max_row: snapshot.max_point().row, excerpts: excerpts, in_open_source_repo: false }
}
