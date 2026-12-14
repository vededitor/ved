// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

import modules.project.devcontainer

fn (buffer &BufferSnapshot) metadata_query(request MetadataRequest) MetadataResponse {
	return buffer.metadata.native(buffer, request)
}

fn (classifier &CharClassifier) with_scope_context(context ?CharScopeContext) CharClassifier {
	return CharClassifier{ scope: classifier.scope, context: context, ignore_punctuation: classifier.ignore_punctuation }
}

pub fn (classifier &CharClassifier) kind(c rune) CharKind {
	if devcontainer.is_unicode_alphanumeric(c) || c == `_` { return .word }
	if scope := classifier.scope {
		characters := if context := classifier.context {
			if context == .completion {
				scope.completion_query_characters
			} else {
				scope.linked_edit_characters
			}
		} else {
			scope.word_characters
		}
		if c in characters { return .word }
	}
	if unicode_whitespace(c) { return .whitespace }
	return if classifier.ignore_punctuation { .word } else { .punctuation }
}

pub fn (indent IndentSize) chars() string {
	return if indent.kind == .tab { '\t'.repeat(indent.len) } else { ' '.repeat(indent.len) }
}

fn line_indent_from_text(text string) LineIndent {
	mut result := LineIndent{}
	for c in text.runes() {
		if c == `\t` {
			result.tabs++
		} else if c == ` ` {
			result.spaces++
		} else {
			if c != `\n` { result.line_blank = false }
			break
		}
	}
	return result
}

pub fn (indent LineIndent) is_line_empty() bool {
	return indent.tabs == 0 && indent.spaces == 0 && indent.line_blank
}

pub fn (indent LineIndent) is_line_blank() bool { return indent.line_blank }

pub fn (indent LineIndent) raw_len() int { return indent.tabs + indent.spaces }

pub fn (indent LineIndent) len(tab_size int) int { return indent.tabs * tab_size + indent.spaces }

// Rust 4166..4181: both adjacent scalar values must be word constituents.
pub fn (snapshot &MultiBufferSnapshot) is_inside_word(position int, scope_context ?CharScopeContext) bool {
	classifier := snapshot.char_classifier_at(position).with_scope_context(scope_context)
	next := snapshot.chars_at(position)
	previous := snapshot.reversed_chars_at(position)
	return next.len > 0 && previous.len > 0 && classifier.kind(next[0]) == .word && classifier.kind(previous[0]) == .word
}

pub fn (snapshot &MultiBufferSnapshot) surrounding_word(position int, scope_context ?CharScopeContext) WordRange {
	mut start := position
	mut end := position
	next := snapshot.chars_at(position)
	previous := snapshot.reversed_chars_at(position)
	classifier := snapshot.char_classifier_at(position).with_scope_context(scope_context)
	mut kind := ?CharKind(none)
	if previous.len > 0 { kind = classifier.kind(previous[0]) }
	if next.len > 0 {
		next_kind := classifier.kind(next[0])
		if old := kind {
			if int(next_kind) > int(old) { kind = next_kind }
		} else {
			kind = next_kind
		}
	}
	if chosen := kind {
		for c in previous {
			if c == `\n` || classifier.kind(c) != chosen { break }
			start -= c.str().len
		}
		for c in next {
			if c == `\n` || classifier.kind(c) != chosen { break }
			end += c.str().len
		}
	}
	return WordRange{ range: OffsetRange{ start: start, end: end }, kind: kind }
}

pub fn (snapshot &MultiBufferSnapshot) char_kind_before(position int, scope_context ?CharScopeContext) ?CharKind {
	previous := snapshot.reversed_chars_at(position)
	if previous.len == 0 { return none }
	return snapshot.char_classifier_at(position).with_scope_context(scope_context).kind(previous[0])
}

pub fn (snapshot &MultiBufferSnapshot) suggested_indents(rows []int, context &MetadataContext) map[int]IndentSize {
	mut result := map[int]IndentSize{}
	mut collector := &IndentCollector{}
	snapshot.suggested_indents_callback(rows, fn [mut collector] (row int, indent IndentSize) ControlFlow {
		collector.entries << RowIndent{ row: row, indent: indent }
		return .continue_
	}, context)
	for entry in collector.entries { result[entry.row] = entry.indent }
	return result
}

@[heap]
struct IndentCollector {
mut:
	entries []RowIndent
}

// move this to be a generator once those are a thing
pub fn (snapshot &MultiBufferSnapshot) suggested_indents_callback(rows []int, cb fn (int, IndentSize) ControlFlow, context &MetadataContext) {
	mut cursor := snapshot.cursor()
	mut index := 0
	mut previous_row := 2147483647
	mut previous_indent := IndentSize{}
	for index < rows.len {
		row := rows[index]
		index++
		cursor.seek_point(Point{ row: row })
		region := cursor.region() or { continue }
		buffer := snapshot.region_buffer(region)
		// Retrieve the language and indent size once for each disjoint region being indented.
		single_indent := if sat_sub(row, 1) == previous_row {
			previous_indent
		} else {
			buffer.metadata_query(MetadataRequest{ kind: .language_indent_size, context_id: context.native_id, offset: buffer.point_to_offset(Point{ row: row }) }).indent_size
		}
		previous_indent = single_indent
		previous_row = row
		buffer_start := buffer.offset_to_point(region.buffer_range.start).row
		region_start := snapshot.offset_to_point(region.range.start).row
		region_end := snapshot.offset_to_point(region.range.end).row
		mut buffer_rows := [buffer_start + row - region_start]
		for index < rows.len && region_end > rows[index] {
			buffer_rows << buffer_start + rows[index] - region_start
			index++
		}
		response := buffer.metadata_query(MetadataRequest{ kind: .suggested_indents, rows: buffer_rows, indent_size: single_indent })
		for entry in response.indents {
			if cb(region_start + entry.row - buffer_start, entry.indent) == .break_ { return }
		}
	}
}

pub fn (snapshot &MultiBufferSnapshot) indent_size_for_line(row int) IndentSize {
	line := snapshot.buffer_line_for_row(row) or { return IndentSize{} }
	mut size := line.buffer.metadata_query(MetadataRequest{ kind: .indent_size_for_line, row: line.range.start.row }).indent_size
	size.len = sat_sub(int_min(size.len, line.range.end.column), line.range.start.column)
	return size
}

pub fn (snapshot &MultiBufferSnapshot) line_indent_for_row(row int) LineIndent {
	line := snapshot.buffer_line_for_row(row) or { return LineIndent{} }
	return line_indent_from_text(line.buffer.text_for_range(OffsetRange{ start: line.buffer.point_to_offset(line.range.start), end: line.buffer.point_to_offset(line.range.end) }))
}

pub fn (snapshot &MultiBufferSnapshot) indent_and_comment_for_line(row int, context &MetadataContext) string {
	mut indent := snapshot.indent_size_for_line(row).chars()
	if snapshot.language_settings(context).extend_comment_on_newline {
		if scope := snapshot.language_scope_at(snapshot.point_to_offset(Point{ row: row })) {
			mut delimiters := scope.line_comment_prefixes.clone()
			if name := scope.override_name {
				if name == 'comment' {
					if prefix := scope.documentation_prefix { delimiters << prefix }
				}
			}
			for delimiter in delimiters {
				chars := snapshot.chars_at(snapshot.point_to_offset(Point{ row: row, column: indent.len }))
				count := delimiter.runes().len
				if count <= chars.len && chars[..count].string() == delimiter {
					indent += delimiter
					break
				}
			}
		}
	}
	return indent
}

pub fn (snapshot &MultiBufferSnapshot) is_line_whitespace_upto(position int) bool {
	for c in snapshot.reversed_chars_at(position) {
		if !unicode_whitespace(c) { return false }
		if c == `\n` { return true }
	}
	return true
}

pub fn (snapshot &MultiBufferSnapshot) prev_non_blank_row(start_row int) ?int {
	mut row := start_row
	for row > 0 {
		row--
		if !snapshot.is_line_blank(row) { return row }
	}
	return none
}

pub fn (snapshot &MultiBufferSnapshot) line_len(row int) int {
	line := snapshot.buffer_line_for_row(row) or { return 0 }
	return line.range.end.column - line.range.start.column
}

pub fn (snapshot &MultiBufferSnapshot) line_len_utf16(row int) int {
	return snapshot.clip_point_utf16(PointUtf16{ row: row, column: 2147483647 }, .left).column
}

pub fn (snapshot &'a MultiBufferSnapshot) buffer_line_for_row['a](row int) ?BufferLine['a] {
	mut cursor := snapshot.cursor()
	point := Point{ row: row }
	cursor.seek_point(point)
	region := cursor.region()?
	buffer := snapshot.region_buffer(region)
	region_start := snapshot.offset_to_point(region.range.start)
	region_end := snapshot.offset_to_point(region.range.end)
	buffer_start := buffer.offset_to_point(region.buffer_range.start)
	buffer_end := buffer.offset_to_point(region.buffer_range.end)
	overshoot := point.min(region_end).sub(region_start)
	buffer_point := buffer_start.add(overshoot)
	if buffer_point.row > buffer_end.row { return none }
	line_start := Point{ row: buffer_point.row }.max(buffer_start)
	line_end := Point{ row: buffer_point.row, column: buffer.line_len(buffer_point.row) }.min(buffer_end)
	return BufferLine['a]{ buffer: buffer, range: PointRange{ start: line_start, end: line_end } }
}

pub fn (snapshot &MultiBufferSnapshot) max_point() Point { return snapshot.text_summary().lines }

pub fn (snapshot &MultiBufferSnapshot) max_row() int { return snapshot.text_summary().lines.row }

pub fn (snapshot &MultiBufferSnapshot) file_at(offset int) ?File {
	position := snapshot.metadata_position(offset)?
	return position.buffer.file
}

pub fn (snapshot &MultiBufferSnapshot) language_at(offset int) ?Language {
	position := snapshot.metadata_position(offset)?
	return position.buffer.metadata_query(MetadataRequest{ kind: .language_at, offset: position.offset }).language
}

fn (snapshot &MultiBufferSnapshot) language_settings(context &MetadataContext) LanguageSettings {
	if snapshot.excerpts.len > 0 {
		return snapshot.excerpts[0].buffer_snapshot(snapshot).metadata_query(MetadataRequest{ kind: .settings, context_id: context.native_id }).settings
	}
	return snapshot.language_settings_at(0, context)
}

pub fn (snapshot &MultiBufferSnapshot) language_settings_at(offset int, context &MetadataContext) LanguageSettings {
	if position := snapshot.metadata_position(offset) {
		return position.buffer.metadata_query(MetadataRequest{ kind: .settings_at, offset: position.offset, context_id: context.native_id }).settings
	}
	return context.defaults
}

pub fn (snapshot &MultiBufferSnapshot) language_scope_at(offset int) ?LanguageScope {
	position := snapshot.metadata_position(offset)?
	return position.buffer.metadata_query(MetadataRequest{ kind: .scope_at, offset: position.offset }).scope
}

pub fn (snapshot &MultiBufferSnapshot) char_classifier_at(offset int) CharClassifier {
	if position := snapshot.metadata_position(offset) {
		return position.buffer.metadata_query(MetadataRequest{ kind: .classifier_at, offset: position.offset }).classifier
	}
	return CharClassifier{}
}

pub fn (snapshot &MultiBufferSnapshot) language_indent_size_at(offset int, context &MetadataContext) ?IndentSize {
	position := snapshot.metadata_position(offset)?
	return position.buffer.metadata_query(MetadataRequest{ kind: .language_indent_size, offset: position.offset, context_id: context.native_id }).indent_size
}

// Keep the actual region snapshot: a deleted-hunk base buffer need not be in the
// main-buffer map. This is the borrowed-buffer part of point_to_buffer_offset.
fn (snapshot &'a MultiBufferSnapshot) metadata_position['a](offset int) ?MetadataPosition['a] {
	mut cursor := snapshot.cursor()
	cursor.seek(offset)
	region := cursor.region()?
	buffer := snapshot.region_buffer(region)
	value := region.buffer_range.start + offset - region.range.start
	if value == buffer.len() + 1 && region.has_trailing_newline && !region.is_main_buffer {
		excerpt := cursor.excerpt()?
		return MetadataPosition['a]{ buffer: excerpt.buffer_snapshot(snapshot), offset: cursor.main_buffer_position()? }
	}
	if value > buffer.len() { return none }
	return MetadataPosition['a]{ buffer: buffer, offset: value }
}

pub fn (snapshot &MultiBufferSnapshot) is_dirty() bool {
	return snapshot.buffers.status_counts.dirty > 0
}

pub fn (snapshot &MultiBufferSnapshot) has_deleted_file() bool {
	return snapshot.buffers.status_counts.deleted_file > 0
}

pub fn (snapshot &MultiBufferSnapshot) has_conflict() bool {
	return snapshot.buffers.status_counts.conflict > 0
}

pub fn (snapshot &MultiBufferSnapshot) has_diagnostics() bool {
	for excerpt in snapshot.excerpts {
		if excerpt.buffer_snapshot(snapshot).metadata.has_diagnostics { return true }
	}
	return false
}

pub fn (snapshot &MultiBufferSnapshot) path_for_buffer(buffer_id u64) ?PathKey {
	state := snapshot.buffers.snapshots[buffer_id] or { return none }
	return state.path_key.clone()
}

pub fn (snapshot &MultiBufferSnapshot) path_key_index_for_buffer(buffer_id u64) ?u64 {
	state := snapshot.buffers.snapshots[buffer_id] or { return none }
	return state.path_key_index
}

fn (snapshot &MultiBufferSnapshot) first_excerpt_for_buffer(buffer_id u64) ?&Excerpt {
	state := snapshot.buffers.snapshots[buffer_id] or { return none }
	return snapshot.first_excerpt_for_path(&state.path_key)
}

fn (snapshot &MultiBufferSnapshot) first_excerpt_for_path(path &PathKey) ?&Excerpt {
	for i in 0 .. snapshot.excerpts.len {
		if snapshot.excerpts[i].path_key.cmp(path) >= 0 { return &snapshot.excerpts[i] }
	}
	return none
}

pub fn (snapshot &MultiBufferSnapshot) buffer_for_id(id u64) ?&BufferSnapshot {
	if id !in snapshot.buffers.snapshots { return none }
	// The immutable snapshot borrow prevents rehashing for the returned lifetime.
	state := unsafe { &snapshot.buffers.snapshots[id] }
	return &state.buffer_snapshot
}

fn (snapshot &MultiBufferSnapshot) try_path_for_anchor(anchor Anchor) ?&PathKey {
	if anchor.path >= u64(snapshot.path_keys.len) { return none }
	return &snapshot.path_keys[int(anchor.path)]
}

// Returns the excerpt containing range and its offset start within the multibuffer or none if `range` spans multiple excerpts
pub fn (snapshot &'a MultiBufferSnapshot) excerpt_containing['a](range OffsetRange) ?ExcerptContaining['a] {
	mut cursor := snapshot.cursor()
	cursor.seek(range.start)
	start := cursor.excerpt()?
	if range.end != range.start {
		cursor.seek_forward(range.end)
		end := cursor.excerpt()?
		if !start.equals(end) { return none }
	}
	return ExcerptContaining['a]{ buffer: start.buffer_snapshot(snapshot), range: start.range }
}

pub fn (snapshot &MultiBufferSnapshot) show_headers() bool { return snapshot.show_headers }

pub fn (snapshot &MultiBufferSnapshot) diff_for_buffer_id(buffer_id u64) ?&BufferDiffSnapshot {
	state := snapshot.diff_state(buffer_id)?
	return &state.diff
}

fn (snapshot &MultiBufferSnapshot) diff_state(buffer_id u64) ?&DiffStateSnapshot {
	index := find_diff_state(snapshot.diffs, buffer_id)?
	return &snapshot.diffs[index]
}

pub fn (snapshot &MultiBufferSnapshot) total_changed_lines() (int, int) {
	mut added := 0
	mut removed := 0
	for state in snapshot.diffs {
		added += state.diff.added_rows
		removed += state.diff.removed_rows
	}
	return added, removed
}

pub fn (snapshot &MultiBufferSnapshot) all_diff_hunks_expanded() bool {
	return snapshot.all_diff_hunks_expanded
}

// Returns the smallest enclosing bracket ranges containing the given range or
// None if no brackets contain range or the range is not contained in a single
// excerpt. Can optionally pass a range_filter to filter brackets to consider.
pub fn (snapshot &MultiBufferSnapshot) innermost_enclosing_bracket_ranges(range OffsetRange, range_filter ?fn (&BufferSnapshot, OffsetRange, OffsetRange) bool) ?BracketPair {
	items := snapshot.map_excerpt_ranges[int](range, fn [range_filter] (buffer &BufferSnapshot, excerpt ExcerptOffsetRange, input OffsetRange) []Ranged[int] {
		filter := fn [excerpt, range_filter] (buffer &BufferSnapshot, open OffsetRange, close OffsetRange) bool {
			if excerpt.context.start > open.start || close.end > excerpt.context.end {
				return false
			}
			if custom := range_filter {
				// Preserve the source's outer open.start..close.end filter argument.
				return custom(buffer, OffsetRange{ start: open.start, end: close.end }, close)
			}
			return true
		}
		response := buffer.metadata_query(MetadataRequest{ kind: .innermost_brackets, range: input, bracket_filter: filter })
		if response.brackets.len == 0 { return []Ranged[int]{} }
		pair := response.brackets[0]
		return [Ranged[int]{ range: pair.open }, Ranged[int]{ range: pair.close }]
	})?
	if items.len != 2 { return none }
	return BracketPair{ open: items[0].range, close: items[1].range }
}

// Returns enclosing bracket ranges containing the given range or None if the
// range is not contained in a single excerpt.
pub fn (snapshot &MultiBufferSnapshot) enclosing_bracket_ranges(range OffsetRange) ?[]BracketPair {
	return snapshot.mapped_brackets(range, .enclosing_brackets)
}

pub fn (snapshot &MultiBufferSnapshot) bracket_ranges(range OffsetRange) ?[]BracketPair {
	return snapshot.mapped_brackets(range, .bracket_ranges)
}

fn (snapshot &MultiBufferSnapshot) mapped_brackets(range OffsetRange, kind MetadataQueryKind) ?[]BracketPair {
	items := snapshot.map_excerpt_ranges[int](range, fn [kind] (buffer &BufferSnapshot, excerpt ExcerptOffsetRange, input OffsetRange) []Ranged[int] {
		response := buffer.metadata_query(MetadataRequest{ kind: kind, range: input })
		mut result := []Ranged[int]{}
		for pair in response.brackets {
			if excerpt.context.start <= pair.open.start && pair.close.end <= excerpt.context.end {
				result << Ranged[int]{ range: pair.open }
				result << Ranged[int]{ range: pair.close }
			}
		}
		return result
	})?
	mut result := []BracketPair{}
	mut i := 0
	for i + 1 < items.len {
		result << BracketPair{ open: items[i].range, close: items[i + 1].range }
		i += 2
	}
	return result
}

// Returns enclosing text-object ranges; a range spanning excerpts has no result.
pub fn (snapshot &MultiBufferSnapshot) text_object_ranges(range OffsetRange, options TreeSitterOptions) []Ranged[TextObject] {
	return snapshot.map_excerpt_ranges[TextObject](range, fn [options] (buffer &BufferSnapshot, excerpt ExcerptOffsetRange, input OffsetRange) []Ranged[TextObject] {
		response := buffer.metadata_query(MetadataRequest{ kind: .text_objects, range: input, options: options })
		mut result := []Ranged[TextObject]{}
		for item in response.text_objects {
			if excerpt.context.start <= item.range.start && item.range.end <= excerpt.context.end {
				result << Ranged[TextObject]{ range: item.range, value: item.value.clone() }
			}
		}
		return result
	}) or { []Ranged[TextObject]{} }
}

pub fn (snapshot &MultiBufferSnapshot) redacted_ranges(range OffsetRange, enabled fn (?File) bool) []OffsetRange {
	items := snapshot.lift_buffer_metadata[int](range, fn [enabled] (buffer &BufferSnapshot, input OffsetRange) []Ranged[int] {
		mut result := []Ranged[int]{}
		if enabled(buffer.file) {
			response := buffer.metadata_query(MetadataRequest{ kind: .redacted_ranges, range: input })
			for redacted in response.redacted_ranges { result << Ranged[int]{ range: redacted } }
		}
		return result
	})
	mut result := []OffsetRange{}
	for item in items { result << item.range }
	return result
}

pub fn (snapshot &MultiBufferSnapshot) runnable_ranges(range AnchorRange) []RunnableEntry {
	items := snapshot.lift_buffer_metadata[RunnableRange](range.to_offset(snapshot), fn (buffer &BufferSnapshot, input OffsetRange) []Ranged[RunnableRange] {
		response := buffer.metadata_query(MetadataRequest{ kind: .runnable_ranges, range: input })
		mut result := []Ranged[RunnableRange]{}
		for runnable in response.runnables {
			if runnable.run_range.start >= input.start && runnable.run_range.end < input.end {
				result << Ranged[RunnableRange]{ range: runnable.run_range, value: runnable.clone() }
			}
		}
		return result
	})
	mut result := []RunnableEntry{}
	for item in items {
		result << RunnableEntry{ range: AnchorRange{ start: snapshot.anchor_after(item.range.start), end: snapshot.anchor_before(item.range.end) }, runnable: item.value.clone() }
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) diagnostic_group(buffer_id u64, group_id u64) []DiagnosticPointEntry {
	items := snapshot.lift_buffer_metadata[Diagnostic](OffsetRange{ end: snapshot.len() }, fn [buffer_id, group_id] (buffer &BufferSnapshot, input OffsetRange) []Ranged[Diagnostic] {
		mut result := []Ranged[Diagnostic]{}
		if buffer.id != buffer_id { return result }
		response := buffer.metadata_query(MetadataRequest{ kind: .diagnostics, range: input })
		for item in response.diagnostics {
			if item.diagnostic.group_id == group_id {
				result << Ranged[Diagnostic]{ range: item.range, value: item.diagnostic.clone() }
			}
		}
		return result
	})
	mut result := []DiagnosticPointEntry{}
	for item in items {
		result << DiagnosticPointEntry{ range: PointRange{ start: snapshot.offset_to_point(item.range.start), end: snapshot.offset_to_point(item.range.end) }, diagnostic: item.value.clone() }
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) diagnostics_in_range(range OffsetRange) []DiagnosticEntry {
	mut result := []DiagnosticEntry{}
	for item in snapshot.diagnostics_with_buffer_ids_in_range(range) {
		result << DiagnosticEntry{ range: item.range, diagnostic: item.diagnostic.clone() }
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) diagnostics_with_buffer_ids_in_range(range OffsetRange) []DiagnosticBufferEntry {
	items := snapshot.lift_buffer_metadata[Diagnostic](range, fn (buffer &BufferSnapshot, input OffsetRange) []Ranged[Diagnostic] {
		response := buffer.metadata_query(MetadataRequest{ kind: .diagnostics, range: input })
		mut result := []Ranged[Diagnostic]{}
		for item in response.diagnostics {
			result << Ranged[Diagnostic]{ range: item.range, value: item.diagnostic.clone() }
		}
		return result
	})
	mut result := []DiagnosticBufferEntry{}
	for item in items {
		result << DiagnosticBufferEntry{ range: item.range, diagnostic: item.value.clone(), buffer_id: snapshot.excerpts[item.excerpt_index].buffer_id }
	}
	return result
}

pub fn (snapshot &MultiBufferSnapshot) syntax_ancestor(range OffsetRange) ?SyntaxAncestor {
	items := snapshot.map_excerpt_ranges[SyntaxNode](range, fn (buffer &BufferSnapshot, excerpt ExcerptOffsetRange, input OffsetRange) []Ranged[SyntaxNode] {
		response := buffer.metadata_query(MetadataRequest{ kind: .syntax_ancestor, range: input })
		if node := response.syntax_node {
			if excerpt.context.start <= node.range.start && node.range.end <= excerpt.context.end {
				return [Ranged[SyntaxNode]{ range: node.range, value: node }]
			}
		}
		return []Ranged[SyntaxNode]{}
	})?
	if items.len == 0 { return none }
	return SyntaxAncestor{ node: items[0].value, range: items[0].range }
}

fn mapped_outline_item(path u64, item &NativeOutlineItem) OutlineItem {
	return OutlineItem{
		depth:                 item.depth
		range:                 anchor_range_in_buffer(path, item.range)
		selection_range:       anchor_range_in_buffer(path, item.selection_range)
		source_range_for_text: anchor_range_in_buffer(path, item.source_range_for_text)
		text:                  item.text.clone()
		highlight_ranges:      item.highlight_ranges.clone()
		name_ranges:           item.name_ranges.clone()
		body_range:            if range := item.body_range {
			?AnchorRange(anchor_range_in_buffer(path, range))
		} else {
			none
		}
		annotation_range:      if range := item.annotation_range {
			?AnchorRange(anchor_range_in_buffer(path, range))
		} else {
			none
		}
	}
}

pub fn (snapshot &MultiBufferSnapshot) outline(theme ?SyntaxTheme) ?Outline {
	buffer := snapshot.as_singleton()?
	if snapshot.excerpts.len == 0 { return none }
	path := snapshot.excerpts[0].path_key_index
	response := buffer.metadata_query(MetadataRequest{ kind: .outline, theme: theme })
	mut items := []OutlineItem{}
	for item in response.outline_items { items << mapped_outline_item(path, &item) }
	return Outline{ items: items }
}

pub fn (snapshot &MultiBufferSnapshot) symbols_containing(offset int, theme ?SyntaxTheme) ?Symbols {
	anchor := snapshot.anchor_before(offset)
	if anchor.kind == .normal && snapshot.try_path_for_anchor(anchor) == none { return none }
	index := snapshot.anchor_seek_index(anchor)
	if index >= snapshot.excerpts.len { return none }
	excerpt := &snapshot.excerpts[index]
	buffer := excerpt.buffer_snapshot(snapshot)
	text_anchor := if anchor.kind == .normal {
		anchor.text_anchor
	} else {
		TextAnchor{ buffer_id: buffer.id, kind: .min }
	}
	response := buffer.metadata_query(MetadataRequest{ kind: .symbols, anchor: text_anchor, theme: theme })
	mut items := []OutlineItem{}
	for item in response.outline_items {
		items << mapped_outline_item(excerpt.path_key_index, &item)
	}
	return Symbols{ buffer_id: buffer.id, items: items }
}

pub fn (snapshot &MultiBufferSnapshot) selections_in_range(range AnchorRange, include_local bool) []SelectionEntry {
	mut result := []SelectionEntry{}
	start_index := snapshot.anchor_seek_index(range.start)
	for index in start_index .. snapshot.excerpts.len {
		excerpt := &snapshot.excerpts[index]
		if excerpt.start_anchor().cmp(range.end, snapshot) > 0 { break }
		buffer := excerpt.buffer_snapshot(snapshot)
		mut query := TextAnchorRange{ start: excerpt.range.context.start, end: excerpt.range.context.end }
		if range.start.kind == .normal && excerpt.contains(range.start, snapshot) {
			query.start = range.start.text_anchor
		}
		if range.end.kind == .normal && excerpt.contains(range.end, snapshot) {
			query.end = range.end.text_anchor
		}
		response := buffer.metadata_query(MetadataRequest{ kind: .selections, anchor_range: query, include_local: include_local })
		for selection_set in response.selections {
			for selection in selection_set.selections {
				mut start := anchor_in_buffer(excerpt.path_key_index, selection.start)
				mut end := anchor_in_buffer(excerpt.path_key_index, selection.end)
				if range.start.cmp(start, snapshot) > 0 { start = range.start }
				if range.end.cmp(end, snapshot) < 0 { end = range.end }
				result << SelectionEntry{ replica_id: selection_set.replica_id, line_mode: selection_set.line_mode, cursor_shape: selection_set.cursor_shape, selection: Selection{ id: selection.id, start: start, end: end, reversed: selection.reversed, goal: selection.goal } }
			}
		}
	}
	return result
}

pub fn (snapshot &'a MultiBufferSnapshot) line_indents['a](start_row int, buffer_filter fn (&BufferSnapshot) bool) LineIndentIterator['a] {
	mut cursor := snapshot.cursor()
	cursor.seek_point(Point{ row: start_row })
	return LineIndentIterator['a]{ snapshot: snapshot, cursor: cursor, start_row: start_row, filter: buffer_filter }
}

pub fn (snapshot &'a MultiBufferSnapshot) reversed_line_indents['a](end_row int, buffer_filter fn (&BufferSnapshot) bool) LineIndentIterator['a] {
	mut cursor := snapshot.cursor()
	cursor.seek_point(Point{ row: end_row })
	return LineIndentIterator['a]{ snapshot: snapshot, cursor: cursor, start_row: end_row, reversed: true, filter: buffer_filter }
}

pub fn (mut iterator LineIndentIterator['a]) next['a]() ?IndentRow['a] {
	for !iterator.done {
		if !iterator.loaded {
			region := iterator.cursor.region() or {
				iterator.done = true
				return none
			}
			main_buffer := iterator.snapshot.excerpts[region.excerpt_index].buffer_snapshot(iterator.snapshot)
			if !iterator.filter(main_buffer) {
				if iterator.reversed { iterator.cursor.prev() } else { iterator.cursor.next() }
				continue
			}
			buffer := iterator.snapshot.region_buffer(region)
			region_start := iterator.snapshot.offset_to_point(region.range.start)
			region_end := iterator.snapshot.offset_to_point(region.range.end)
			buffer_start := buffer.offset_to_point(region.buffer_range.start)
			buffer_end := buffer.offset_to_point(region.buffer_range.end)
			includes_end := region.is_main_buffer && (region.has_trailing_newline || region_end == iterator.snapshot.max_point())
			iterator.region = region
			iterator.region_row = region_start.row
			iterator.region_buffer_row = buffer_start.row
			if iterator.reversed {
				iterator.buffer_start_row = buffer_start.row
				end := if includes_end { buffer_end.row + 1 } else { buffer_end.row }
				iterator.buffer_end_row = int_min(buffer_start.row + iterator.start_row - region_start.row + 1, end)
				iterator.buffer_row = if iterator.buffer_end_row > iterator.buffer_start_row {
					iterator.buffer_end_row - 1
				} else {
					iterator.buffer_start_row
				}
				iterator.cursor.prev()
			} else {
				iterator.buffer_start_row = int_min(buffer_start.row + sat_sub(iterator.start_row, region_start.row), buffer_end.row)
				iterator.buffer_end_row = if includes_end {
					buffer_end.row
				} else {
					sat_sub(buffer_end.row, 1)
				}
				iterator.buffer_row = iterator.buffer_start_row
				iterator.cursor.next()
			}
			iterator.loaded = true
		}
		buffer_row := iterator.buffer_row
		buffer := iterator.snapshot.region_buffer(iterator.region)
		start := buffer.point_to_offset(Point{ row: buffer_row })
		end := buffer.point_to_offset(Point{ row: buffer_row, column: buffer.line_len(buffer_row) })
		// text::BufferSnapshot's empty row iterator still yields one blank row.
		empty_range := if iterator.reversed {
			iterator.buffer_end_row <= iterator.buffer_start_row
		} else {
			iterator.buffer_end_row < iterator.buffer_start_row
		}
		indent := if empty_range {
			LineIndent{}
		} else {
			line_indent_from_text(buffer.text_for_range(OffsetRange{ start: start, end: end }))
		}
		row := iterator.region_row + buffer_row - iterator.region_buffer_row
		main_buffer := iterator.snapshot.excerpts[iterator.region.excerpt_index].buffer_snapshot(iterator.snapshot)
		if iterator.reversed {
			iterator.buffer_row--
			if iterator.buffer_row < iterator.buffer_start_row { iterator.loaded = false }
		} else {
			iterator.buffer_row++
			if iterator.buffer_row > iterator.buffer_end_row { iterator.loaded = false }
		}
		return IndentRow['a]{ row: row, indent: indent, buffer: main_buffer }
	}
	return none
}

pub fn (snapshot &'a MultiBufferSnapshot) enclosing_indent['a](initial_row int) EnclosingIndentTask['a] {
	max_row := snapshot.max_point().row
	mut task := EnclosingIndentTask['a]{ snapshot: snapshot, iterator: LineIndentIterator['a]{ snapshot: snapshot, cursor: snapshot.cursor() }, max_row: max_row, target_row: initial_row, phase: .done }
	if initial_row >= max_row { return task }
	task.target_indent = snapshot.line_indent_for_row(initial_row)
	// If the current row is at the start of an indented block, we want to return this
	// block as the enclosing indent.
	if !task.target_indent.is_line_empty() && task.target_row < max_row {
		next := snapshot.line_indent_for_row(task.target_row + 1)
		if !next.is_line_empty() && task.target_indent.raw_len() < next.raw_len() {
			task.target_indent = next
			task.target_row++
		}
	}
	// If there is a blank line at the current row, search for the next non indented lines.
	if task.target_indent.is_line_empty() {
		task.phase = .blank_above
		task.start = sat_sub(task.target_row, 2500)
		task.end = int_min(max_row + 1, task.target_row + 2500)
		task.iterator = snapshot.reversed_line_indents(task.target_row, accept_buffer)
	} else {
		task.begin_boundaries()
	}
	return task
}

fn (mut task EnclosingIndentTask['a]) begin_boundaries['a]() {
	task.start = sat_sub(task.target_row, 25000)
	task.end = int_min(task.max_row + 1, task.target_row + 25000)
	task.phase = .boundary_above
	task.iterator = task.snapshot.reversed_line_indents(task.target_row, accept_buffer)
}

fn (mut task EnclosingIndentTask['a]) advance_indent_phase['a]() {
	match task.phase {
		.blank_above {
			task.phase = .blank_below
			task.iterator = task.snapshot.line_indents(task.target_row, accept_buffer)
		}
		.blank_below {
			mut selected := task.above
			if below := task.below {
				if above := task.above {
					if below.indent.raw_len() > above.indent.raw_len() { selected = below }
				} else {
					selected = below
				}
			}
			if chosen := selected {
				task.target_row = chosen.row
				task.target_indent = chosen.indent
				task.begin_boundaries()
			} else {
				task.phase = .done
			}
		}
		.boundary_above {
			if task.start_indent == none {
				task.phase = .done
			} else {
				task.phase = .boundary_below
				task.iterator = task.snapshot.line_indents(task.target_row, accept_buffer)
			}
		}
		.boundary_below {
			if start := task.start_indent {
				task.result = EnclosingIndentResult{ range: OffsetRange{ start: start.row, end: task.end }, indent: start.indent }
			}
			task.phase = .done
		}
		.done {}
	}
}

// Poll once per executor turn. A pending result is a real scheduling boundary;
// dropping the task cancels the borrowed scan without running later callbacks.
pub fn (mut task EnclosingIndentTask['a]) poll['a]() EnclosingIndentPoll {
	for task.phase != .done {
		mut candidate := ?IndentRow['a](none)
		if row := task.pending_row {
			candidate = row
			task.pending_row = none
		} else {
			candidate = task.iterator.next()
			if row := candidate {
				outside := if task.phase in [.blank_above, .boundary_above] {
					row.row < task.start
				} else {
					row.row > task.end
				}
				if outside {
					task.advance_indent_phase()
					continue
				}
				task.accessed_rows++
				if task.accessed_rows == 100 {
					task.accessed_rows = 0
					task.pending_row = row
					return EnclosingIndentPoll{ pending: true }
				}
			}
		}
		row := candidate or {
			task.advance_indent_phase()
			continue
		}
		if row.indent.is_line_empty() { continue }
		match task.phase {
			.blank_above {
				task.above = IndentCandidate{ row: row.row, indent: row.indent }
				task.advance_indent_phase()
			}
			.blank_below {
				task.below = IndentCandidate{ row: row.row, indent: row.indent }
				task.advance_indent_phase()
			}
			.boundary_above {
				if row.indent.raw_len() < task.target_indent.raw_len() {
					task.start_indent = IndentCandidate{ row: row.row, indent: row.indent }
					task.advance_indent_phase()
				}
			}
			.boundary_below {
				if row.indent.raw_len() < task.target_indent.raw_len() {
					start := task.start_indent or {
						task.phase = .done
						continue
					}
					indent := if start.indent.raw_len() > row.indent.raw_len() {
						start.indent
					} else {
						row.indent
					}
					task.result = EnclosingIndentResult{ range: OffsetRange{ start: start.row, end: sat_sub(row.row, 1) }, indent: indent }
					task.phase = .done
				}
			}
			.done {}
		}
	}
	return EnclosingIndentPoll{ result: task.result }
}

pub fn (snapshot &MultiBufferSnapshot) indent_guides_in_range(range PointRange, ignore_disabled_for_language bool, context &MetadataContext) []IndentGuide {
	start_row := range.start.row
	end_row := range.end.row
	mut rows := snapshot.line_indents(start_row, fn [context, ignore_disabled_for_language] (buffer &BufferSnapshot) bool {
		settings := buffer.metadata_query(MetadataRequest{ kind: .settings, context_id: context.native_id }).settings
		return settings.indent_guides.enabled || ignore_disabled_for_language
	})
	mut result := []IndentGuide{}
	mut stack := []IndentGuide{}
	mut previous_buffer := ?u64(none)
	mut settings := LanguageSettings{}
	for {
		item := rows.next() or { break }
		first_row := item.row
		mut line_indent := item.indent
		if first_row > end_row { break }
		current_depth := stack.len
		// Avoid retrieving the language settings repeatedly for every buffer row.
		if previous := previous_buffer {
			if previous != item.buffer.id { previous_buffer = none }
		}
		if previous_buffer == none {
			settings = item.buffer.metadata_query(MetadataRequest{ kind: .settings, context_id: context.native_id }).settings
			previous_buffer = item.buffer.id
		}
		tab_size := settings.tab_size
		assert tab_size > 0
		// When encountering empty, continue until found useful line indent
		// then add to the indent stack with the depth found.
		mut found_indent := false
		mut last_row := first_row
		if line_indent.is_line_blank() {
			for !found_indent {
				next := rows.next() or { break }
				if next.row > end_row + 25 { break }
				if next.indent.is_line_blank() { continue }
				last_row = int_min(next.row, end_row)
				line_indent = next.indent
				found_indent = true
				break
			}
		} else {
			found_indent = true
		}
		depth := if found_indent { line_indent.len(tab_size) / tab_size } else { 0 }
		if depth < current_depth {
			for _ in 0 .. current_depth - depth {
				mut guide := stack.pop()
				if last_row != first_row {
					// In this case, we landed on an empty row, had to seek forward,
					// and discovered that the indent we were on is ending.
					// Display through the line ending this indent range, up to the
					// first non-empty line.
					guide.end_row = sat_sub(first_row, 1)
				}
				result << guide
			}
		} else if depth > current_depth {
			for next_depth in current_depth .. depth {
				stack << IndentGuide{ buffer_id: item.buffer.id, start_row: first_row, end_row: last_row, depth: next_depth, tab_size: tab_size, settings: settings.indent_guides }
			}
		}
		for mut guide in stack { guide.end_row = last_row }
	}
	result << stack
	return result
}
