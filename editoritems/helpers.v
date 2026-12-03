// SPDX-License-Identifier: GPL-3.0-or-later
module editoritems

pub fn entry_label_color(selected bool) Color {
	return if selected { .default_color } else { .muted }
}

pub fn entry_diagnostic_aware_icon_name_and_color(severity ?DiagnosticSeverity) ?DiagnosticIcon {
	if value := severity {
		if value == .error { return DiagnosticIcon{ icon: .close, color: .error } }
		if value == .warning { return DiagnosticIcon{ icon: .triangle, color: .warning } }
	}
	return none
}

pub fn entry_diagnostic_aware_icon_decoration_and_color(severity ?DiagnosticSeverity) ?DiagnosticDecoration {
	if value := severity {
		if value == .error { return DiagnosticDecoration{ decoration: .x, color: .error } }
		if value == .warning {
			return DiagnosticDecoration{ decoration: .triangle, color: .warning }
		}
	}
	return none
}

pub fn entry_git_aware_label_color(status GitSummary, ignored bool, selected bool) Color {
	if status.conflict > 0 { return .conflict }
	if status.index_deleted + status.worktree_deleted > 0 { return .deleted }
	if status.index_modified + status.worktree_modified > 0 { return .modified }
	if status.index_added + status.worktree_added > 0 || status.untracked > 0 { return .created }
	if ignored { return .ignored }
	return entry_label_color(selected)
}

pub fn path_for_buffer(snapshot &Snapshot, height int, include_filename bool) ?string {
	if !snapshot.singleton || snapshot.buffers.len != 1 { return none }
	return path_for_file(&snapshot.buffers[0].file, height, include_filename)
}

pub fn path_for_file(file &FileInfo, height int, include_filename bool) ?string {
	if !file.present || !file.is_project_file { return none }
	// Ensure we always render at least the filename.
	mut remaining := height + 1
	mut prefix := file.path.clone()
	for remaining > 0 {
		if parent := relative_parent(&prefix) {
			prefix = parent
			remaining--
		} else {
			break
		}
	}
	// The full_path method allocates, so avoid calling it if height is zero.
	mut result := if remaining > 0 {
		file.full_path.clone()
	} else if prefix.len == 0 {
		file.path.clone()
	} else {
		file.path[prefix.len..].trim_left('/').clone()
	}
	if !include_filename {
		result = relative_parent(&result) or { return none }
	}
	if file.windows_paths { return result.replace('/', '\\') }
	return result
}

fn relative_parent(path &string) ?string {
	if path.len == 0 { return none }
	trimmed := path.trim_right('/')
	if trimmed.len == 0 { return none }
	if index := trimmed.last_index('/') {
		if index == 0 { return '/'.to_owned() }
		return trimmed[..index].clone()
	}
	return ''.to_owned()
}

fn point_less(a Point, b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

// Rust str::trim uses Unicode White_Space, rather than ASCII-only trimming.
fn trim_unicode(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && rust_whitespace(runes[start]) { start++ }
	for end > start && rust_whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn rust_whitespace(r rune) bool {
	return (r >= 9 && r <= 13) || r in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f,
		0x205f, 0x3000] || (r >= 0x2000 && r <= 0x200a)
}

fn (editor &Editor) newest_selection() ?Selection {
	if editor.pending_selection.len > 0 { return editor.pending_selection[0] }
	if editor.selections.len == 0 { return none }
	mut newest := editor.selections[0]
	for selection in editor.selections { if selection.id >= newest.id { newest = selection } }
	return newest
}

fn clamp_offset(text &string, offset int, bias Bias) int {
	mut value := if offset < 0 {
		0
	} else if offset > text.len {
		text.len
	} else {
		offset
	}
	for value > 0 && value < text.len && ((*text)[value] & 0xc0) == 0x80 {
		if bias == .left { value-- } else { value++ }
	}
	return value
}

pub fn offset_to_point(text &string, offset int) Point {
	end := clamp_offset(text, offset, .left)
	mut row := u32(0)
	mut start := 0
	for i in 0 .. end {
		if (*text)[i] == `\n` {
			row++
			start = i + 1
		}
	}
	return Point{ row: row, column: u32(end - start) }
}

pub fn point_to_offset(text &string, point Point, bias Bias) int {
	mut row := u32(0)
	mut start := 0
	for row < point.row && start < text.len {
		if next := text.index_after('\n', start) {
			start = next + 1
			row++
		} else {
			return text.len
		}
	}
	end := text.index_after('\n', start) or { text.len }
	wanted := start + int(point.column)
	return clamp_offset(text, if wanted > end { end } else { wanted }, bias)
}

pub fn clip_ranges(original &[]PointRange, snapshot &BufferSnapshot) []PointRange {
	mut result := []PointRange{cap: original.len}
	for range in original {
		start := point_to_offset(&snapshot.text, range.start, .left)
		end := point_to_offset(&snapshot.text, range.end, .right)
		result << PointRange{ start: offset_to_point(&snapshot.text, start), end: offset_to_point(&snapshot.text, end) }
	}
	return result
}

pub fn chunk_search_range(buffer &BufferSnapshot, query &SearchQuery, num_cpus int, initial_range OffsetRange) []OffsetRange {
	start := clamp_offset(&buffer.text, initial_range.start, .left)
	end := clamp_offset(&buffer.text, initial_range.end, .right)
	if start >= end { return []OffsetRange{} }
	mut rows := 1
	for i in start .. end { if buffer.text[i] == `\n` { rows++ } }
	cpus := if num_cpus < 1 { 1 } else { num_cpus }
	chunks := if !query.regex && !query.text.contains('\n') {
		if rows < cpus { rows } else { cpus }
	} else {
		1
	}
	average := (end - start + chunks - 1) / chunks
	mut result := []OffsetRange{}
	mut chunk_start := start
	for chunk_start < end {
		candidate := clamp_offset(&buffer.text, chunk_start + average, .right)
		point := offset_to_point(&buffer.text, candidate)
		next := point_to_offset(&buffer.text, Point{ row: point.row + 1 }, .left)
		chunk_end := if next > end { end } else { next }
		if chunk_end <= chunk_start { break }
		result << OffsetRange{ start: chunk_start, end: chunk_end }
		chunk_start = chunk_end
	}
	return result
}

// Expand unstaged changes to full lines, then merge adjacent hunks. An empty
// result means no formatable modifications. The host creates CRDT text anchors.
pub fn compute_modified_ranges(host &Host, buffer &BufferSnapshot) ![]TextAnchorRange {
	mut merged := []PointRange{}
	for range in buffer.diff_hunks {
		// Deletion-only hunks produce no buffer content to format.
		if range.start == range.end { continue }
		end_row := if range.end.column == 0 && range.end.row > range.start.row {
			range.end.row - 1
		} else {
			range.end.row
		}
		line_start := Point{ row: range.start.row }
		line_start_offset := point_to_offset(&buffer.text, Point{ row: end_row }, .left)
		line_end_offset := buffer.text.index_after('\n', line_start_offset) or { buffer.text.len }
		line_end := offset_to_point(&buffer.text, line_end_offset)
		if merged.len > 0 && range.start.row <= merged.last().end.row + 1 {
			last := merged.last()
			if point_less(last.end, line_end) {
				merged[merged.len - 1] = PointRange{ start: last.start, end: line_end }
			}
			continue
		}
		merged << PointRange{ start: line_start, end: line_end }
	}
	core := host.core.get()
	mut result := []TextAnchorRange{}
	for range in merged {
		start := core.api.text_anchor_at(core.id, buffer, point_to_offset(&buffer.text, range.start, .left), .left)!
		end := core.api.text_anchor_at(core.id, buffer, point_to_offset(&buffer.text, range.end, .right), .right)!
		result << TextAnchorRange{ start: start, end: end }
	}
	return result
}

// Modifications modes format only unstaged lines. Missing diffs either skip or
// fall back to all buffers; a present empty diff never triggers a fallback.
pub fn compute_format_target(host &Host, buffers &[]BufferSnapshot, trigger FormatTrigger, snapshot &Snapshot) ![]FormatTarget {
	mut ids := []u64{}
	for buffer in buffers { ids << buffer.id }
	if trigger == .manual { return [FormatTarget{ kind: .buffers, buffer_ids: ids }] }
	mut fallback := false
	mut ranges := []PointRange{}
	core := host.core.get()
	for buffer in buffers {
		if buffer.format_on_save in [.on, .off] {
			return [FormatTarget{ kind: .buffers, buffer_ids: ids }]
		}
		if !buffer.has_diff {
			if buffer.format_on_save == .modifications_if_available { fallback = true }
			continue
		}
		modified := compute_modified_ranges(host, buffer)!
		mut anchors := []TextAnchor{}
		for range in modified {
			anchors << range.start
			anchors << range.end
		}
		visible := core.api.visible_text_anchors(core.id, snapshot, &anchors)!
		mut index := 0
		for index + 1 < visible.len {
			if start := deserialize_anchor(host, visible[index], snapshot) {
				if end := deserialize_anchor(host, visible[index + 1], snapshot) {
					a := anchor_offset(host, snapshot, start)!
					b := anchor_offset(host, snapshot, end)!
					ranges << PointRange{ start: offset_to_point(&snapshot.text, a), end: offset_to_point(&snapshot.text, b) }
				}
			}
			index += 2
		}
	}
	if fallback { return [FormatTarget{ kind: .buffers, buffer_ids: ids }] }
	if ranges.len == 0 { return []FormatTarget{} }
	return [FormatTarget{ kind: .ranges, ranges: ranges }]
}

fn anchor_offset(host &Host, snapshot &Snapshot, anchor Anchor) !int {
	if anchor.kind == .min { return 0 }
	if anchor.kind == .max { return snapshot.text.len }
	core := host.core.get()
	return core.api.anchor_offset(core.id, snapshot, anchor) or { return error('anchor no longer resolves in snapshot') }
}

fn anchor_at(host &Host, snapshot &Snapshot, offset int, bias Bias) !Anchor {
	core := host.core.get()
	return core.api.anchor_at(core.id, snapshot, offset, bias)
}

pub fn serialize_path_key(key &PathKey) PathKey { return key.clone() }

pub fn deserialize_path_key(host &Host, key PathKey) ?PathKey {
	core := host.core.get()
	path := core.api.relative_path(core.id, &key.path) or { return none }
	return PathKey{ sort_prefix: key.sort_prefix, path: path }
}
