// SPDX-License-Identifier: GPL-3.0-or-later
module editablecontext

import math
import sync.arc

pub const cursor_context_line_count = u32(20)
pub const edit_history_context_line_count = u32(20)
pub const git_log_context_line_count = u32(10000)
pub const git_log_context_file_count = 10
pub const oracle_snippet_min_context_line_count = u32(10)
pub const oracle_snippet_max_context_line_count = u32(40)
pub const boundary_snap_line_count = u32(5)
pub const bridged_gap_line_count = u32(3)

pub enum ContextSource {
	lsp
	cursor_excerpt
	current_file
	edit_history
	edit_history_file
	git_log
	bm25
	oracle_snippet
	oracle_file
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub fn (a Point) < (b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

pub struct RowRange {
pub:
	start u32
	end   u32
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub enum AnchorBias {
	before
	after
}

// The CRDT boundary supplies stable anchor identities and their snapshot positions.
pub struct Anchor {
pub:
	point Point
	bias  AnchorBias
	id    u64
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct BufferHandle {
pub:
	id u64
}

pub struct ProjectHandle {
pub:
	id u64
}

pub struct SharedText implements Owned {
	value string
}

pub struct EditHistoryContextEntry implements Owned, IClone {
pub:
	buffer       arc.Arc[BufferHandle]
	edited_range AnchorRange
}

pub struct OracleTarget implements Owned, IClone {
pub:
	path       arc.Arc[SharedText]
	row_ranges []RowRange
}

pub struct EditableContextRange {
pub:
	range          AnchorRange
	order          u64
	context_source ContextSource
}

pub struct ResolvedEditableContextRange {
pub mut:
	range          PointRange
	order          u64
	context_source ContextSource
}

pub struct BufferRanges implements Owned, IClone, Drop {
pub mut:
	buffer arc.Arc[BufferHandle]
	ranges []EditableContextRange
}

pub struct RangesByBuffer implements Owned, Drop {
pub mut:
	entries []BufferRanges
}

pub struct RelatedExcerpt implements Owned, IClone {
pub:
	row_range      RowRange
	text           arc.Arc[SharedText]
	order          u64
	context_source ContextSource
}

pub struct RelatedFile implements Owned, IClone {
pub:
	path                arc.Arc[SharedText]
	max_row             u32
	excerpts            []RelatedExcerpt
	in_open_source_repo bool
}

pub struct RelatedFiles implements Owned, IClone {
pub:
	files []RelatedFile
}

pub struct CollectionInput implements Owned, Drop {
pub mut:
	project         arc.Arc[ProjectHandle]
	active_buffer   arc.Arc[BufferHandle]
	cursor_position Anchor
	edit_history    []EditHistoryContextEntry
	oracle_targets  []OracleTarget
	context_sources []ContextSource
}

pub fn (mut input CollectionInput) drop() {
	input.project.drop()
	input.active_buffer.drop()
	input.edit_history = []EditHistoryContextEntry{}
	input.oracle_targets = []OracleTarget{}
	input.context_sources = []ContextSource{}
}

pub fn (mut ranges RangesByBuffer) drop() {
	ranges.entries = []BufferRanges{}
}

pub fn (mut ranges BufferRanges) drop() {
	ranges.buffer.drop()
	ranges.ranges = []EditableContextRange{}
}

pub struct BufferSnapshot implements Owned, IClone {
pub:
	text             string
	line_starts      []int
	anchor_positions map[u64]Point
}

pub struct Bm25Candidate implements Owned, IClone {
pub:
	path      string
	row_range RowRange
	order     u64
}

pub struct Bm25Candidates implements Owned {
pub:
	values []Bm25Candidate
}

pub struct GitLogContext implements Owned {
pub:
	project_is_local  bool
	worktree_is_local bool
	worktree_id       u64
	active_path       string
	worktree_abs_path string
}

pub struct GitLogIndex implements Owned {
pub:
	id u64
}

pub struct RelatedPaths implements Owned {
pub:
	paths []string
}

pub struct ProjectPath implements Owned, IClone {
pub:
	worktree_id u64
	path        string
}

pub struct OptionalProjectPath implements Owned {
pub:
	values []ProjectPath
}

pub struct OptionalBuffer implements Owned {
pub:
	values []arc.Arc[BufferHandle]
}

pub struct FileLocation implements Owned {
pub:
	root_name     string
	relative_path string
}

// Missing GPUI/project/BM25/git-log operations are explicit typed boundaries.
// Calls named await_* resume with the completed task result; hosts may suspend.
// Generic collectors use concrete hosts so mutable interface boxing cannot
// introduce an extra retained entity owner.
pub interface ContextHost {
mut:
	snapshot(buffer &arc.Arc[BufferHandle]) BufferSnapshot
	find_project_path(project &arc.Arc[ProjectHandle], path &string) OptionalProjectPath
	await_open_buffer(project &arc.Arc[ProjectHandle], path ProjectPath) !arc.Arc[BufferHandle]
	await_bm25(project &arc.Arc[ProjectHandle], active &arc.Arc[BufferHandle], cursor Anchor, history &[]EditHistoryContextEntry, next_order u64) Bm25Candidates
	git_log_context(project &arc.Arc[ProjectHandle], active &arc.Arc[BufferHandle]) ?GitLogContext
	await_git_log_index(path &string) !GitLogIndex
	git_log_related(index &GitLogIndex, active_path &string, limit int) RelatedPaths
	file_location(project &arc.Arc[ProjectHandle], buffer &arc.Arc[BufferHandle]) ?FileLocation
	hash_path_row_salt(path &string, row u32, salt u32) u64
	path_without_first_component(path &string) string
	relative_unix_path(path &string) !string
	debug(message &string)
}

pub fn shared_text(value string) arc.Arc[SharedText] { return arc.new(SharedText{ value: value }) }

// Borrow the Arc-owned bytes through the handle that keeps them alive.
pub fn shared_text_value['a](owner &'a arc.Arc[SharedText]) &'a string {
	return &owner.get().value
}

pub fn new_snapshot(text string) BufferSnapshot {
	mut starts := [0]
	for index, byte in text { if byte == `\n` { starts << index + 1 } }
	return BufferSnapshot{ text: text, line_starts: starts }
}

pub fn (snapshot &BufferSnapshot) max_point() Point {
	row := u32(snapshot.line_starts.len - 1)
	return Point{ row: row, column: snapshot.line_len(row) }
}

pub fn (snapshot &BufferSnapshot) line_len(row u32) u32 {
	if int(row) >= snapshot.line_starts.len { return 0 }
	start := snapshot.line_starts[row]
	end := if int(row) + 1 < snapshot.line_starts.len {
		snapshot.line_starts[row + 1] - 1
	} else {
		snapshot.text.len
	}
	return u32(end - start)
}

fn (snapshot &BufferSnapshot) offset(point Point) int {
	if int(point.row) >= snapshot.line_starts.len { return snapshot.text.len }
	return snapshot.line_starts[point.row] + int(math.min(point.column, snapshot.line_len(point.row)))
}

pub fn (snapshot &BufferSnapshot) text_for_range(range PointRange) string {
	return snapshot.text[snapshot.offset(range.start)..snapshot.offset(range.end)].clone()
}

pub fn (snapshot &BufferSnapshot) resolve(anchor Anchor) Point {
	if anchor.id != 0 {
		if point := snapshot.anchor_positions[anchor.id] { return point }
	}
	return anchor.point
}

pub fn (snapshot &BufferSnapshot) anchor_before(point Point) Anchor {
	return Anchor{ point: point, bias: .before }
}

pub fn (snapshot &BufferSnapshot) anchor_after(point Point) Anchor {
	return Anchor{ point: point, bias: .after }
}

pub fn (snapshot &BufferSnapshot) is_line_blank(row u32) bool {
	return trim_rust_space(line_text(snapshot, row)).len == 0
}

fn trim_rust_space(text string) string {
	chars := text.runes()
	mut first := 0
	mut last := chars.len
	for first < last && rust_whitespace(chars[first]) { first++ }
	for last > first && rust_whitespace(chars[last - 1]) { last-- }
	return chars[first..last].string()
}

fn rust_whitespace(character rune) bool {
	return character in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (character >= 0x2000 && character <= 0x200a)
}

// Narrow zeta_prompt::multi_region adapter, using the pinned block predicate.
fn is_good_block_start(text &string) bool {
	if text.len == 0 || (*text)[0] in [`}`, `]`, `)`] { return false }
	trimmed := text.trim_right(';')
	return trimmed !in ['break', 'continue', 'return', 'throw', 'end']
}

fn saturating_add(a u32, b u32) u32 { return if b > ~u32(0) - a { ~u32(0) } else { a + b } }

fn saturating_sub(a u32, b u32) u32 { return if a < b { 0 } else { a - b } }
