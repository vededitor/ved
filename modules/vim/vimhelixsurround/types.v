// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed's crates/vim/src/helix/surround.rs.
module vimhelixsurround

pub struct Range {
pub:
	start int
	end   int
}

pub struct Selection {
pub:
	start    int
	end      int
	reversed bool
}

pub struct SourcePoint {
pub:
	buffer_id u64
	offset    int
}

pub struct Anchor {
pub:
	revision u64
	offset   int
	after    bool
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct DelimiterRange {
pub:
	open  Range
	close Range
}

pub struct CharPair {
pub:
	open  rune
	close rune
}

pub struct Pair {
pub:
	start string
	end   string
}

pub struct Edit {
pub:
	range Range
	text  string
	order int
}

pub struct Snapshot {
pub:
	revision      u64
	selections    []Selection
	continuous    bool = true
	source_points map[int]SourcePoint
	left_offsets  map[int]int
	right_offsets map[int]int
}

pub struct Vim {
pub mut:
	recording          bool = true
	stopped_recordings int
}

pub interface SurroundHost {
mut:
	begin_transaction()
	end_transaction()
	set_clip_at_line_ends(enabled bool)
	snapshot() !Snapshot
	edit(edits []Edit) !
	resolve(anchor Anchor) int
	select_ranges(ranges []Range)
	select_anchor_ranges(ranges []AnchorRange)
	bracket_pair_for_str_helix(text &string) Pair
	surround_pair_for_char_helix(character rune) ?CharPair
	surrounding_markers(snapshot &Snapshot, cursor int, open rune, close rune) ?Range
	innermost_surrounding_pair(snapshot &Snapshot, range Range) ?DelimiterRange
	right(snapshot &Snapshot, cursor int) int
	left(snapshot &Snapshot, cursor int) int
}

fn anchor_before(snapshot &Snapshot, offset int) Anchor {
	return Anchor{snapshot.revision, offset, false}
}

fn anchor_after(snapshot &Snapshot, offset int) Anchor {
	return Anchor{snapshot.revision, offset, true}
}

fn left_offset(snapshot &Snapshot, point int) int {
	return snapshot.left_offsets[point] or { point }
}

fn right_offset(snapshot &Snapshot, point int) int {
	return snapshot.right_offsets[point] or { point }
}

fn insertion_key(snapshot &Snapshot, offset int) string {
	if snapshot.continuous { return '0:${offset}' }
	if point := snapshot.source_points[offset] { return '${point.buffer_id}:${point.offset}' }
	return 'none'.to_owned()
}

pub fn surrounding_markers_containing_cursor(snapshot &Snapshot, cursor int, open rune, close rune, mut host SurroundHost) ?Range {
	range := host.surrounding_markers(snapshot, cursor, open, close) or { return none }
	if left_offset(snapshot, cursor) >= left_offset(snapshot, range.start) && left_offset(snapshot, cursor) <= right_offset(snapshot, range.end) {
		return range
	}
	return none
}

pub fn surrounding_pair_ranges(snapshot &Snapshot, cursor int, target rune, mut host SurroundHost) ?DelimiterRange {
	if pair := host.surround_pair_for_char_helix(target) {
		range := surrounding_markers_containing_cursor(snapshot, cursor, pair.open, pair.close, mut host) or { return none }
		open_start := left_offset(snapshot, range.start)
		close_end := left_offset(snapshot, range.end)
		return DelimiterRange{Range{open_start, open_start + pair.open.str().len}, Range{close_end - pair.close.str().len, close_end}}
	}
	return host.innermost_surrounding_pair(snapshot, Range{cursor, host.right(snapshot, cursor)})
}

pub fn selection_cursor(snapshot &Snapshot, selection Selection, mut host SurroundHost) int {
	if selection.reversed || selection.start == selection.end {
		return if selection.reversed { selection.start } else { selection.end }
	}
	return host.left(snapshot, selection.end)
}

pub fn preserved_selection_anchors(snapshot &Snapshot, selection Selection) AnchorRange {
	start := anchor_before(snapshot, left_offset(snapshot, selection.start))
	end := anchor_before(snapshot, left_offset(snapshot, selection.end))
	return if selection.reversed { AnchorRange{end, start} } else { AnchorRange{start, end} }
}

pub struct SurroundedEdge implements Owned {
pub:
	before Anchor
	after  Anchor
	skip   int
}

pub fn new_edge(snapshot &Snapshot, offset int, skip int) SurroundedEdge {
	return SurroundedEdge{anchor_before(snapshot, offset), anchor_after(snapshot, offset), skip}
}

pub fn (edge &SurroundedEdge) resolve(mut host SurroundHost) int {
	before := host.resolve(edge.before)
	after := host.resolve(edge.after)
	// The multi buffer does not always grow by the requested amount: the
	// editor can be read-only, or an excerpt can end at the insertion
	// point. Only move over text that was actually inserted.
	return before + if edge.skip < after - before { edge.skip } else { after - before }
}

struct EdgeRange {
	start SurroundedEdge
	end   SurroundedEdge
}

pub enum OperationKind {
	add
	replace
	delete
}

pub struct Operation {
pub:
	kind   OperationKind
	pair   Pair
	target rune
}

pub struct UnavailableHost {}

pub fn (mut host UnavailableHost) begin_transaction() {}

pub fn (mut host UnavailableHost) end_transaction() {}

pub fn (mut host UnavailableHost) set_clip_at_line_ends(enabled bool) {}

pub fn (mut host UnavailableHost) snapshot() !Snapshot {
	return error('native editor snapshot unavailable')
}

pub fn (mut host UnavailableHost) edit(edits []Edit) ! {
	return error('native editor edit unavailable')
}

pub fn (mut host UnavailableHost) resolve(anchor Anchor) int { return anchor.offset }

pub fn (mut host UnavailableHost) select_ranges(ranges []Range) {}

pub fn (mut host UnavailableHost) select_anchor_ranges(ranges []AnchorRange) {}

pub fn (mut host UnavailableHost) bracket_pair_for_str_helix(text &string) Pair {
	return Pair{text.clone(), text.clone()}
}

pub fn (mut host UnavailableHost) surround_pair_for_char_helix(character rune) ?CharPair {
	return none
}

pub fn (mut host UnavailableHost) surrounding_markers(snapshot &Snapshot, cursor int, open rune, close rune) ?Range {
	return none
}

pub fn (mut host UnavailableHost) innermost_surrounding_pair(snapshot &Snapshot, range Range) ?DelimiterRange {
	return none
}

pub fn (mut host UnavailableHost) right(snapshot &Snapshot, cursor int) int { return cursor }

pub fn (mut host UnavailableHost) left(snapshot &Snapshot, cursor int) int { return cursor }
