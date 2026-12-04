// SPDX-License-Identifier: GPL-3.0-or-later
module editablecontext

import sync.arc

fn resolved(start u32, end u32, order u64, source ContextSource) ResolvedEditableContextRange {
	return ResolvedEditableContextRange{ range: PointRange{ start: Point{ row: start }, end: Point{ row: end } }, order: order, context_source: source }
}

fn test_overlaps_coalesce_equal_orders_and_keep_priority_snippets() {
	mut full := [resolved(6, 46, 1, .edit_history), resolved(0, 281, 0, .current_file),
		resolved(17, 79, 2, .edit_history), resolved(85, 125, 3, .edit_history)]
	split_overlapping_ranges(mut full)
	assert full == [resolved(0, 281, 0, .current_file)]
	mut nested := [resolved(0, 200, 8, .git_log), resolved(50, 60, 2, .oracle_snippet)]
	split_overlapping_ranges(mut nested)
	assert nested == [resolved(0, 50, 8, .git_log), resolved(50, 60, 2, .oracle_snippet),
		resolved(60, 200, 8, .git_log)]
	mut disjoint := [resolved(50, 60, 1, .edit_history), resolved(0, 10, 0, .cursor_excerpt),
		resolved(5, 12, 2, .edit_history)]
	split_overlapping_ranges(mut disjoint)
	assert disjoint == [resolved(0, 10, 0, .cursor_excerpt), resolved(10, 12, 2, .edit_history),
		resolved(50, 60, 1, .edit_history)]
}

fn test_gap_bridging_adjacent_priority_and_midline_ends() {
	mut gap := [resolved(0, 10, 0, .edit_history), resolved(13, 20, 1, .bm25)]
	split_overlapping_ranges(mut gap)
	assert gap == [resolved(0, 13, 0, .edit_history), resolved(13, 20, 1, .bm25)]
	mut equal := [resolved(0, 10, 1, .edit_history), resolved(12, 20, 1, .edit_history)]
	split_overlapping_ranges(mut equal)
	assert equal == [resolved(0, 20, 1, .edit_history)]
	mut large := [resolved(0, 10, 0, .edit_history), resolved(14, 20, 1, .bm25)]
	split_overlapping_ranges(mut large)
	assert large == [resolved(0, 10, 0, .edit_history), resolved(14, 20, 1, .bm25)]
	mut mid := [
		ResolvedEditableContextRange{ range: PointRange{ start: Point{}, end: Point{ row: 10, column: 5 } }, order: 1, context_source: .edit_history },
		resolved(5, 20, 1, .edit_history),
	]
	split_overlapping_ranges(mut mid)
	assert mid == [resolved(0, 20, 1, .edit_history)]
	mut ties := [resolved(0, 10, 3, .bm25), resolved(0, 10, 3, .edit_history),
		resolved(10, 20, 3, .oracle_file)]
	split_overlapping_ranges(mut ties)
	assert ties == [resolved(0, 20, 3, .edit_history)]
}

fn test_block_snapping_core_limits_and_unicode_blank_lines() {
	snapshot := new_snapshot('    body\n}\n\nfn bar() {\n    body\n    core\n')
	assert snap_start_row_to_block_boundary(&snapshot, 1, 5) == 3
	assert snap_start_row_to_block_boundary(&snapshot, 1, 2) == 1
	assert snap_start_row_to_block_boundary(&snapshot, 3, 5) == 3
	fallback := new_snapshot('}\nlet x = 1;\nlet y = 2;\ncore\n')
	assert snap_start_row_to_block_boundary(&fallback, 0, 3) == 1
	end := new_snapshot('core\na\nb\n\nc\nd\n')
	assert snap_end_row_to_block_boundary(&end, 4, 0) == 2
	assert snap_end_row_to_block_boundary(&end, 4, 4) == 4
	assert snap_end_row_to_block_boundary(&end, end.max_point().row, 0) == end.max_point().row
	unicode := new_snapshot('}\n\u00a0\u2003\nfn next()\ncore')
	assert snap_start_row_to_block_boundary(&unicode, 0, 3) == 2
}

fn test_anchor_conversion_full_files_and_snapshot_resolution() {
	snapshot := new_snapshot('a\n界\nlast')
	assert snapshot.max_point() == Point{ row: 2, column: 4 }
	assert snapshot.line_len(1) == 3
	assert anchor_range_for_row_range(&snapshot, RowRange{ start: 2, end: 2 }) == none
	assert anchor_range_for_row_range(&snapshot, RowRange{ start: 3, end: 4 }) == none
	range := anchor_range_for_row_range(&snapshot, RowRange{ start: 1, end: 9 }) or { panic('range') }
	assert range.start.point == Point{ row: 1 } && range.end.point == Point{ row: 2, column: 4 }
	assert range.start.bias == .before && range.end.bias == .after
	whole := full_file_anchor_range(&snapshot)
	assert snapshot.text_for_range(PointRange{ start: whole.start.point, end: whole.end.point }) == snapshot.text
	resolved_snapshot := BufferSnapshot{ text: 'a\nb', line_starts: [0, 2], anchor_positions: {
		u64(4): Point{ row: 1 }
	} }
	assert resolved_snapshot.resolve(Anchor{ id: 4, point: Point{} }) == Point{ row: 1 }
	entries := [EditableContextRange{ range: AnchorRange{ start: Anchor{ point: Point{} }, end: Anchor{ point: Point{} } }, order: 1 }]
	assert resolved_context_ranges(entries, &snapshot).len == 0
}

fn make_excerpt(start u32, end u32, order u64, source ContextSource) RelatedExcerpt {
	return RelatedExcerpt{ row_range: RowRange{ start: start, end: end }, text: shared_text('0123456789\n'.repeat(int(end - start))), order: order, context_source: source }
}

fn test_byte_budget_priorities_and_shared_ownership() {
	files := RelatedFiles{ files: [RelatedFile{ path: shared_text('root/file.rs'), max_row: 200, excerpts: [
		make_excerpt(0, 50, 8, .git_log),
		make_excerpt(50, 60, 2, .oracle_snippet),
		make_excerpt(60, 200, 8, .git_log),
	] }] }
	limited := limit_retrieved_context_to_bytes(&files, 220)
	assert limited.files.len == 1 && limited.files[0].excerpts.len == 1
	assert limited.files[0].excerpts[0].row_range == RowRange{ start: 50, end: 60 }
	assert limited.files[0].excerpts[0].context_source == .oracle_snippet
	assert limited.files[0].path.get() == files.files[0].path.get()
	assert limited.files[0].excerpts[0].text.get() == files.files[0].excerpts[1].text.get()
	assert *shared_text_value(&limited.files[0].excerpts[0].text) == '0123456789\n'.repeat(10)
	assert files.files[0].path.strong_count() == 2
	assert files.files[0].excerpts[1].text.strong_count() == 2
	assert files.files[0].excerpts[0].text.strong_count() == 1
	assert limit_retrieved_context_to_bytes(&files, 0).files.len == 0
	drop_owned(limited)
	assert files.files[0].path.strong_count() == 1
	assert files.files[0].excerpts[1].text.strong_count() == 1
}

fn test_budget_counts_only_uncovered_rows_and_utf8_bytes() {
	files := RelatedFiles{ files: [RelatedFile{ path: shared_text('a'), excerpts: [
		make_excerpt(0, 2, 0, .cursor_excerpt),
		make_excerpt(1, 3, 1, .bm25),
		make_excerpt(0, 1, 2, .oracle_file),
	] }] }
	limited := limit_retrieved_context_to_bytes(&files, 33)
	assert limited.files[0].excerpts.len == 2
	unicode := RelatedExcerpt{ row_range: RowRange{ start: 4, end: 6 }, text: shared_text('界\nx'), order: 0 }
	assert uncovered_excerpt_bytes(&unicode, &[]RowRange{}) == 5
	covered := [RowRange{ start: 4, end: 5 }]
	assert uncovered_excerpt_bytes(&unicode, &covered) == 1
	mut ranges := [RowRange{ start: 5, end: 7 }, RowRange{ start: 1, end: 3 }]
	push_covered_range(mut ranges, RowRange{ start: 3, end: 5 })
	assert ranges == [RowRange{ start: 1, end: 7 }]
}

struct TestHost implements Owned {
mut:
	buffers           []arc.Arc[BufferHandle]
	texts             map[u64]string
	paths             map[string]u64
	events            []string
	bm25              []Bm25Candidate
	git_paths         []string
	git_local         bool = true
	git_error         bool
	open_errors       map[string]bool
	missing_locations map[u64]bool
}

fn (mut host TestHost) snapshot(buffer &arc.Arc[BufferHandle]) BufferSnapshot {
	return new_snapshot(host.texts[buffer.get().id].clone())
}

fn (mut host TestHost) find_project_path(project &arc.Arc[ProjectHandle], path &string) OptionalProjectPath {
	_ = project
	host.events << 'find:${*path}'
	if *path !in host.paths { return OptionalProjectPath{} }
	return OptionalProjectPath{ values: [ProjectPath{ worktree_id: 1, path: path.clone() }] }
}

fn (mut host TestHost) await_open_buffer(project &arc.Arc[ProjectHandle], path ProjectPath) !arc.Arc[BufferHandle] {
	_ = project
	host.events << 'open:${path.path}'
	if path.path in host.open_errors { return error('open failed') }
	id := host.paths[path.path]
	for buffer in &host.buffers { if buffer.get().id == id { return buffer.clone() } }
	return error('missing buffer')
}

fn (mut host TestHost) await_bm25(project &arc.Arc[ProjectHandle], active &arc.Arc[BufferHandle], cursor Anchor, history &[]EditHistoryContextEntry, next_order u64) Bm25Candidates {
	_ = project
	_ = active
	_ = cursor
	_ = history
	host.events << 'bm25:${next_order}'
	mut values := []Bm25Candidate{}
	for offset, candidate in host.bm25 {
		values << Bm25Candidate{ path: candidate.path.clone(), row_range: candidate.row_range, order: next_order + u64(offset) }
	}
	return Bm25Candidates{ values: values }
}

fn (mut host TestHost) git_log_context(project &arc.Arc[ProjectHandle], active &arc.Arc[BufferHandle]) ?GitLogContext {
	_ = project
	_ = active
	return GitLogContext{ project_is_local: host.git_local, worktree_is_local: true, worktree_id: 1, active_path: 'a', worktree_abs_path: '/root' }
}

fn (mut host TestHost) await_git_log_index(path &string) !GitLogIndex {
	_ = path
	host.events << 'git-index'
	if host.git_error { return error('index failed') }
	return GitLogIndex{ id: 1 }
}

fn (mut host TestHost) git_log_related(index &GitLogIndex, active_path &string, limit int) RelatedPaths {
	_ = index
	_ = active_path
	assert limit == 10
	return RelatedPaths{ paths: host.git_paths.clone() }
}

fn (mut host TestHost) file_location(project &arc.Arc[ProjectHandle], buffer &arc.Arc[BufferHandle]) ?FileLocation {
	_ = project
	if buffer.get().id in host.missing_locations { return none }
	return FileLocation{ root_name: 'root', relative_path: buffer.get().id.str() }
}

fn (mut host TestHost) hash_path_row_salt(path &string, row u32, salt u32) u64 {
	_ = path
	return u64(row) + u64(salt)
}

fn (mut host TestHost) path_without_first_component(path &string) string {
	parts := path.split('/')
	return if parts.len > 1 { parts[1..].join('/') } else { '' }
}

fn (mut host TestHost) relative_unix_path(path &string) !string {
	if path.starts_with('/') || path.starts_with('../') { return error('invalid relative path') }
	return path.clone()
}

fn (mut host TestHost) debug(message &string) { host.events << 'debug:${*message}' }

fn host_fixture() TestHost {
	return TestHost{ buffers: [arc.new(BufferHandle{ id: 1 }), arc.new(BufferHandle{ id: 2 }),
		arc.new(BufferHandle{ id: 3 })], texts: {
		u64(1): 'active\nbody\nend'
		u64(2): 'target\n'.repeat(100)
		u64(3): 'related\n'.repeat(12000)
	}, paths: {
		'a': u64(1)
		'b': u64(2)
		'c': u64(3)
	} }
}

fn test_collectors_preserve_source_order_dedup_and_git_limit() {
	mut host := host_fixture()
	project := arc.new(ProjectHandle{ id: 9 })
	mut ranges := RangesByBuffer{}
	active := host.buffers[0].clone()
	collect_cursor_excerpt_context(mut ranges, active.clone(), Anchor{ point: Point{ row: 1 } }, mut host)
	collect_current_file_context(mut ranges, active.clone(), mut host)
	history := [
		EditHistoryContextEntry{ buffer: host.buffers[1].clone(), edited_range: AnchorRange{} },
		EditHistoryContextEntry{ buffer: host.buffers[1].clone(), edited_range: AnchorRange{} },
	]
	collect_edit_history_context(mut ranges, &history, mut host)
	collect_edit_history_file_context(mut ranges, &history, mut host)
	assert ranges.entries.len == 2 && ranges.entries[1].ranges.len == 3
	assert ranges.entries[1].ranges[2].order == 3
	host.git_paths = ['../bad', 'missing', 'c']
	collect_git_log_context(mut ranges, &project, &active, mut host)
	assert ranges.entries[2].ranges[0].range.end.point.row == 10000
	assert ranges.entries[2].ranges[0].order == 6
	targets := [OracleTarget{ path: shared_text('b'), row_ranges: [RowRange{ start: 50, end: 50 }] }]
	collect_oracle_snippet_context(mut ranges, &project, &targets, mut host)
	assert ranges.entries[1].ranges.last().context_source == .oracle_snippet
	assert ranges.entries[1].ranges.last().range.start.point.row <= 50
	assert ranges.entries[1].ranges.last().range.end.point.row > 50
	host.bm25 = [Bm25Candidate{ path: 'b', row_range: RowRange{ start: 70, end: 71 } }]
	collect_bm25_context_ranges(mut ranges, &project, &active, Anchor{}, &history, mut host)
	assert 'bm25:8' in host.events
	assert ranges.entries[1].ranges.last().order == 8
	collect_oracle_file_context(mut ranges, &project, &targets, mut host)
	assert ranges.entries[1].ranges.last().order == 9
}

fn test_open_path_fallback_errors_and_missing_candidates() {
	mut host := host_fixture()
	project := arc.new(ProjectHandle{ id: 9 })
	path := '/b'
	opened := open_buffer_for_path(&project, &path, mut host) or { panic(err) }
	assert opened.values[0].get().id == 2
	assert host.events[0..3] == ['find:/b', 'find:b', 'open:b']
	missing := 'missing'
	assert (open_buffer_for_path(&project, &missing, mut host) or { panic(err) }).values.len == 0
	host.open_errors['b'] = true
	if _ := open_buffer_for_path(&project, &path, mut host) {
		assert false
	}
	mut ranges := RangesByBuffer{}
	collect_bm25_candidate_context(mut ranges, &project, Bm25Candidate{ path: 'missing', row_range: RowRange{ end: 1 } }, mut host)
	collect_bm25_candidate_context(mut ranges, &project, Bm25Candidate{ path: 'b', row_range: RowRange{ end: 1 } }, mut host)
	assert ranges.entries.len == 0
	assert host.events.filter(it.starts_with('debug:')).len == 2
	host.git_local = false
	active := host.buffers[0].clone()
	collect_git_log_context(mut ranges, &project, &active, mut host)
	assert 'git-index' !in host.events
}

fn test_full_collection_owns_results_and_releases_entity_captures() {
	mut host := host_fixture()
	project := arc.new(ProjectHandle{ id: 9 })
	active := host.buffers[0].clone()
	input := CollectionInput{ project: project.clone(), active_buffer: active.clone(), context_sources: [ContextSource.current_file] }
	files := collect_editable_context(input, mut host) or { panic(err) }
	assert files.files.len == 1 && files.files[0].path.get().value == 'root/1'
	assert files.files[0].excerpts[0].text.get().value == 'active\nbody\nend'
	assert !files.files[0].in_open_source_repo
	assert project.strong_count() == 1
	assert active.strong_count() == 2
	assert files.files[0].max_row == 2
}

fn test_context_sources_are_unique_and_priority_sorted() {
	mut sources := []ContextSource{}
	push_context_source(mut sources, .oracle_file)
	push_context_source(mut sources, .bm25)
	push_context_source(mut sources, .cursor_excerpt)
	push_context_source(mut sources, .bm25)
	assert sources == [ContextSource.cursor_excerpt, .bm25, .oracle_file]
	mut host := host_fixture()
	path := 'a'
	assert oracle_snippet_padding(&path, 0, 0, mut host) == 10
	assert oracle_snippet_padding(&path, 30, 0, mut host) == 40
	assert oracle_snippet_padding(&path, 30, 1, mut host) == 10
}

fn all_sources_result_after_owners_drop() RelatedFiles {
	mut host := host_fixture()
	host.git_paths = ['b', 'c']
	host.bm25 = [Bm25Candidate{ path: 'b', row_range: RowRange{ start: 50, end: 51 } }]
	project := arc.new(ProjectHandle{ id: 9 })
	active := host.buffers[0].clone()
	target_path := shared_text('b')
	input := CollectionInput{
		project:         project.clone()
		active_buffer:   active.clone()
		cursor_position: Anchor{ point: Point{ row: 1 } }
		edit_history:    [EditHistoryContextEntry{
			buffer:       host.buffers[1].clone()
			edited_range: AnchorRange{ start: Anchor{ point: Point{ row: 50 } }, end: Anchor{ point: Point{ row: 51 } } }
		}]
		oracle_targets:  [OracleTarget{ path: target_path.clone(), row_ranges: [RowRange{ start: 50, end: 51 }] }]
		context_sources: [.cursor_excerpt, .current_file, .edit_history, .edit_history_file, .git_log,
			.oracle_snippet, .bm25, .oracle_file]
	}
	files := collect_editable_context(input, mut host) or { panic(err) }
	assert files.files.len == 3
	assert project.strong_count() == 1
	assert active.strong_count() == 2
	assert target_path.strong_count() == 1
	assert host.buffers[1].strong_count() == 1
	assert host.buffers[2].strong_count() == 1
	return files
}

fn test_all_collectors_release_captures_and_results_outlive_host() {
	files := all_sources_result_after_owners_drop()
	assert files.files.len == 3
	assert files.files[0].path.get().value == 'root/1'
	assert files.files[0].excerpts[0].text.get().value == 'active\nbody\nend'
	assert files.files[2].excerpts[0].text.get().value.starts_with('related\n')
}

fn test_failed_and_duplicate_collectors_release_transient_entities() {
	mut host := host_fixture()
	project := arc.new(ProjectHandle{ id: 9 })
	active := host.buffers[0].clone()
	mut ranges := RangesByBuffer{}
	targets := [OracleTarget{ path: shared_text('b') }, OracleTarget{ path: shared_text('b') }]
	collect_oracle_file_context(mut ranges, &project, &targets, mut host)
	assert ranges.entries.len == 1 && ranges.entries[0].ranges.len == 1
	assert host.buffers[1].strong_count() == 2
	// A successfully opened buffer with an invalid row range is immediately released.
	collect_bm25_candidate_context(mut ranges, &project, Bm25Candidate{ path: 'b', row_range: RowRange{ start: 200, end: 201 } }, mut host)
	assert host.buffers[1].strong_count() == 2
	host.open_errors['b'] = true
	host.git_error = true
	collect_oracle_file_context(mut ranges, &project, &targets, mut host)
	collect_git_log_context(mut ranges, &project, &active, mut host)
	host.missing_locations[u64(2)] = true
	missing_buffer := host.buffers[1].clone()
	assert related_file_for_ranges(&project, &missing_buffer, ranges.entries[0].ranges.clone(), mut host) == none
	drop_owned(missing_buffer)
	assert host.events.filter(it.starts_with('debug:')).len == 3
	assert project.strong_count() == 1 && active.strong_count() == 2
	drop_owned(ranges)
	assert host.buffers[1].strong_count() == 1
}
