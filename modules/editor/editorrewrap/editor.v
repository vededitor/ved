// SPDX-License-Identifier: GPL-3.0-or-later
module editorrewrap

import modules.agent.edit_prediction.reorderpatch

pub struct Point { pub: row u32 column u32 }
pub struct PointRange { pub: start Point end Point }
pub struct Selection { pub: start Point end Point reversed bool }
pub fn (selection Selection) head() Point { return if selection.reversed { selection.start } else { selection.end } }
pub fn (selection Selection) is_empty() bool { return selection.start == selection.end }
pub enum IndentKind { space tab }
pub struct IndentSize { pub mut: len u32 kind IndentKind }
pub fn (indent IndentSize) text() string { return (if indent.kind == .tab { '\t' } else { ' ' }).repeat(int(indent.len)) }
pub enum RewrapBehavior { in_comments in_selections anywhere }
pub struct LanguageSettings { pub: tab_size u32 = 4 allow_rewrap RewrapBehavior preferred_line_length int = 80 }
pub struct BlockCommentConfig implements IClone { pub: start string end string prefix string tab_size u32 }
pub struct LanguageScope implements IClone {
pub:
	override_name ?string
	documentation_comment ?BlockCommentConfig
	block_comment ?BlockCommentConfig
	line_comment_prefixes []string
	rewrap_prefixes []string
}
pub struct RegexMatch { pub: start int end int }
pub struct RelativeEdit implements IClone { pub: start int end int text string }
pub struct Anchor { pub: offset int bias_after bool = true }
pub struct AnchoredEdit implements IClone { pub: start Anchor end Anchor text string }
pub struct DiffOptions { pub: max_word_diff_len u64 = max_u64 max_word_diff_line_count u64 = max_u64 }
pub struct RewrapOptions { pub: line_length ?int override_language_settings bool preserve_existing_whitespace bool }
pub struct Editor { pub: read_only bool single_line bool hard_wrap ?int }

// These operations belong to the source's buffer, language, regex, diff and
// editor-context modules. All point-based queries must use the same immutable
// snapshot as snapshot_text, and apply_edits performs one edit transaction.
pub interface Host {
	snapshot_text() string
	selections() []Selection
	language_settings_at(point Point) LanguageSettings
	language_scope_at(point Point) ?LanguageScope
	indent_size_for_line(row u32) IndentSize
	regex_find(pattern &string, text &string) ?RegexMatch
	text_diff(old_text &string, new_text &string, options DiffOptions) []RelativeEdit
	anchor_after(offset int) Anchor
mut:
	apply_edits(edits []AnchoredEdit)
	log_error(message string)
}

struct Snapshot {
	text string
	starts []int
}
fn snapshot(text string) Snapshot {
	mut starts := [0]
	for i, byte in text { if byte == `\n` { starts << i + 1 } }
	return Snapshot{text, starts}
}
fn (s &Snapshot) line_len(row u32) int {
	i := int(row)
	assert i >= 0 && i < s.starts.len
	end := if i + 1 < s.starts.len { s.starts[i + 1] - 1 } else { s.text.len }
	return end - s.starts[i]
}
fn (s &Snapshot) offset(point Point) int { assert int(point.column) <= s.line_len(point.row); return s.starts[int(point.row)] + int(point.column) }
fn (s &Snapshot) range_text(range PointRange) string { return s.text[s.offset(range.start)..s.offset(range.end)] }
fn (s &Snapshot) line(row u32) string { start := s.starts[int(row)]; return s.text[start..start + s.line_len(row)] }
fn (s &Snapshot) blank(row u32) bool { return snapshot_is_blank(s, row) }
fn snapshot_is_blank(s &Snapshot, row u32) bool {
	text := s.line(row)
	return reorderpatch.rust_is_blank(&text)
}
fn (s &Snapshot) contains(point Point, text &string) bool { return snapshot_contains(s, point, text) }
fn snapshot_contains(s &Snapshot, point Point, text &string) bool {
	offset := s.offset(point)
	suffix := &s.text[offset..]
	return suffix.starts_with(*text)
}

enum CommentKind { line block_line block_start block_end }
struct CommentFormat implements IClone { kind CommentKind prefix string config BlockCommentConfig }
struct RowFormat implements IClone {
mut:
	indent IndentSize
	comment ?CommentFormat
	rewrap ?string
}
struct WrapRange implements IClone {
	settings LanguageSettings
	start_row u32
	end_row u32
	format RowFormat
}
struct RowInterval { start u32 end u32 }

fn row_format(row u32, selected_scope ?&LanguageScope, buffer &Snapshot, host &Host) RowFormat {
	indent := host.indent_size_for_line(row)
	mut output := RowFormat{indent: indent}
	if scope := selected_scope {
		point := Point{row, indent.len}
		line := buffer.range_text(PointRange{point, Point{row, u32(buffer.line_len(row))}})
		mut overridden := false
		if local_scope := host.language_scope_at(point) {
			if name := local_scope.override_name { overridden = name == 'comment' }
		}
		mut configurations := []BlockCommentConfig{}
		if config := scope.documentation_comment { configurations << config.clone() }
		else if config := scope.block_comment { configurations << config.clone() }
		available_configurations := configurations
		if overridden && available_configurations.len > 0 {
			config := &available_configurations[0]
			if buffer.contains(point, &config.start) { output.comment = CommentFormat{kind: .block_start, config: config.clone()} }
			else if line.ends_with(config.end) { output.comment = CommentFormat{kind: .block_end, config: config.clone()} }
			else if config.prefix.len > 0 && buffer.contains(point, &config.prefix) { output.comment = CommentFormat{kind: .block_line, prefix: config.prefix.clone()} }
		}
		if output.comment == none {
			for prefix in scope.line_comment_prefixes {
				if buffer.contains(point, &prefix) { output.comment = CommentFormat{kind: .line, prefix: prefix.clone()}; break }
			}
		}
		for pattern in scope.rewrap_prefixes {
			if found := host.regex_find(&pattern, &line) {
				assert found.start >= 0 && found.end >= found.start && found.end <= line.len
				if found.start == 0 { output.rewrap = line[found.start..found.end] }
				// find_map yields Some(None) for the first noninitial match.
				break
			}
		}
	}
	return output
}

fn line_prefix(format &RowFormat) (IndentSize, string, bool) {
	mut indent := format.indent
	mut comment_text := ''.to_owned()
	mut inside := false
	if comment := format.comment {
		inside = true
		match comment.kind {
			.line, .block_line { comment_text = comment.prefix.clone() }
			.block_end { comment_text = comment.config.prefix.clone() }
			.block_start { indent.len += comment.config.tab_size; comment_text = comment.config.prefix.clone() }
		}
	}
	return indent, indent.text() + comment_text, inside
}

fn selection_ranges(selection Selection, buffer &Snapshot, host &Host) []WrapRange {
	settings := host.language_settings_at(selection.head())
	scope := host.language_scope_at(selection.head())
	mut start := selection.start.row
	mut end := selection.end.row
	if selection.is_empty() {
		format := row_format(start, &scope, buffer, host)
		_, prefix, _ := line_prefix(&format)
		for start > 0 {
			row := start - 1
			if buffer.contains(Point{row, 0}, &prefix) && buffer.line_len(row) > prefix.len && !buffer.blank(row) { start = row } else { break }
		}
		for int(end) + 1 < buffer.starts.len {
			row := end + 1
			if buffer.contains(Point{row, 0}, &prefix) && buffer.line_len(row) > prefix.len && !buffer.blank(row) { end = row } else { break }
		}
	}
	mut rows := []u32{}
	for row in start .. end + 1 { if !buffer.blank(row) { rows << row } }
	if rows.len == 0 { return []WrapRange{} }
	mut ranges := []WrapRange{}
	mut current_start := rows[0]
	mut previous := rows[0]
	mut format := row_format(current_start, &scope, buffer, host)
	for index in 1 .. rows.len {
		row := rows[index]
		next := row_format(row, &scope, buffer, host)
		boundary := next.comment != format.comment || next.rewrap != none || (next.indent != format.indent && format.comment != none)
		if row > previous + 1 || boundary {
			ranges << WrapRange{settings, current_start, previous, format.clone()}
			current_start = row
			format = next.clone()
		}
		previous = row
	}
	ranges << WrapRange{settings, current_start, previous, format.clone()}
	return ranges
}

struct StrippedLines {
	lines []string
	first_indent ?string
	first_delimiter ?string
	last_delimiter ?string
}

fn strip_prefixes(text &string, format &RowFormat, indent IndentSize, prefix &string) !StrippedLines {
	mut output := []string{}
	mut first_indent := ?string(none)
	mut first_delimiter := ?string(none)
	mut last_delimiter := ?string(none)
	for index, line in reorderpatch.source_lines(text) {
		mut trimmed := trim_start(&line)
		if format.rewrap != none && index > 0 { output << trimmed; continue }
		if comment := format.comment {
			if comment.kind == .block_start || comment.kind == .block_end {
				config := &comment.config
				if trimmed.starts_with(config.start) {
					mut delimiter_indent := indent
					assert delimiter_indent.len >= config.tab_size
					delimiter_indent.len -= config.tab_size
					first_indent = delimiter_indent.text()
					first_delimiter = config.start.clone()
					rest := trimmed[config.start.len..]
					trimmed = trim_start(&rest)
				}
				if trimmed.ends_with(config.end) {
					last_delimiter = config.end.clone()
					rest := trimmed[..trimmed.len - config.end.len]
					trimmed = trim_end(&rest)
				}
				if trimmed.starts_with(config.prefix) { trimmed = trimmed[config.prefix.len..] }
				output << trimmed
				continue
			} else if comment.kind == .block_line {
				if !trimmed.starts_with(comment.prefix) { return error('line did not start with prefix ${comment.prefix}: ${line}') }
				output << trimmed[comment.prefix.len..]
				continue
			}
		}
		trimmed_prefix := trim_start(prefix)
		if !trimmed.starts_with(trimmed_prefix) { return error('line did not start with prefix ${*prefix}: ${line}') }
		output << trimmed[trimmed_prefix.len..]
	}
	return StrippedLines{output, first_indent, first_delimiter, last_delimiter}
}

pub fn (editor &Editor) rewrap(options RewrapOptions, mut host Host) {
	rewrap_editor(editor, options, mut host)
}

fn rewrap_editor(editor &Editor, options RewrapOptions, mut host Host) {
	if editor.read_only || editor.single_line { return }
	buffer := snapshot(host.snapshot_text())
	selections := host.selections()
	mut collected_ranges := []WrapRange{}
	for selection in selections { collected_ranges << selection_ranges(selection, &buffer, &host) }
	ranges := collected_ranges
	mut edits := []AnchoredEdit{}
	mut rewrapped := []RowInterval{}
	for index in 0 .. ranges.len {
		range := &ranges[index]
		mut overlap := false
		for previous in rewrapped {
			// util::RangeExt for RangeInclusive uses a strict comparison with
			// the query's excluded end and an inclusive comparison at its start.
			if previous.start < range.end_row && previous.end >= range.start_row { overlap = true; break }
		}
		if overlap { continue }
		indent, prefix, inside := line_prefix(&range.format)
		allowed := match range.settings.allow_rewrap {
			.in_comments { inside }
			.in_selections { range.start_row != range.end_row || buffer.line_len(range.end_row) != 0 }
			.anywhere { true }
		}
		if !options.override_language_settings && !allowed && editor.hard_wrap == none { continue }
		start := Point{range.start_row, 0}
		end := Point{range.end_row, u32(buffer.line_len(range.end_row))}
		start_offset := buffer.offset(start)
		selection_text := buffer.range_text(PointRange{start, end})
		stripped := strip_prefixes(&selection_text, &range.format, indent, &prefix) or { host.log_error(err.msg()); continue }
		column := options.line_length or { editor.hard_wrap or { host.language_settings_at(start).preferred_line_length } }
		indent_prefix := indent.text()
		subsequent := if rewrap := range.format.rewrap { indent_prefix + ' '.repeat(rewrap.len) } else { prefix.clone() }
		mut wrapped := wrap_with_prefix(prefix.clone(), subsequent, stripped.lines.join('\n'), column,
			range.settings.tab_size, options.preserve_existing_whitespace)
		if first := stripped.first_delimiter {
			first_indent := stripped.first_indent or { ''.to_owned() }
			wrapped = '${first_indent}${first}\n${wrapped}'
		}
		if last := stripped.last_delimiter { wrapped = '${wrapped}\n${indent_prefix}${last}' }
		diff_options := if options.override_language_settings { DiffOptions{max_word_diff_len: 0, max_word_diff_line_count: 0} } else { DiffOptions{} }
		changes := host.text_diff(&selection_text, &wrapped, diff_options)
		for change in changes {
			edits << AnchoredEdit{host.anchor_after(start_offset + change.start), host.anchor_after(start_offset + change.end), change.text.clone()}
		}
		rewrapped << RowInterval{range.start_row, range.end_row}
	}
	host.apply_edits(edits)
}
