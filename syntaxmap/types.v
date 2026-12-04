// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

pub const max_bytes_to_query = u64(16 * 1024)
pub const max_offset = ~u64(0)

pub struct ByteRange implements Copy {
pub mut:
	start u64
	end   u64
}

pub struct IndexRange implements Copy {
pub mut:
	start int
	end   int
}

pub struct Point implements Copy {
pub mut:
	row    u64
	column u64
}

pub fn (p Point) add(other Point) Point {
	return Point{
		row:    p.row + other.row
		column: if other.row == 0 {
			p.column + other.column
		} else {
			other.column
		}
	}
}

pub fn (p Point) sub(other Point) Point {
	assert p.row >= other.row
	return Point{
		row:    p.row - other.row
		column: if p.row == other.row {
			p.column - other.column
		} else {
			p.column
		}
	}
}

pub fn (p Point) to_ts_point() Point { return p }

pub fn from_ts_point(p Point) Point {
	return Point{ row: u64(u32(p.row)), column: u64(u32(p.column)) }
}

pub fn saturating_sub(a u64, b u64) u64 { return if a > b { a - b } else { 0 } }

pub fn saturating_add(a u64, b u64) u64 {
	return if a > max_offset - b { max_offset } else { a + b }
}

pub struct TsRange implements Copy {
pub mut:
	start_byte  u64
	end_byte    u64
	start_point Point
	end_point   Point
}

pub enum AnchorBoundary {
	ordinary
	minimum
	maximum
}

pub enum Bias {
	before
	after
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	token     u64
	bias      Bias
	boundary  AnchorBoundary
}

pub struct AnchorRange implements Copy {
pub mut:
	start Anchor
	end   Anchor
}

pub fn min_anchor(buffer_id u64) Anchor {
	return Anchor{ buffer_id: buffer_id, boundary: .minimum }
}

pub fn max_anchor(buffer_id u64) Anchor {
	return Anchor{ buffer_id: buffer_id, boundary: .maximum }
}

pub fn full_anchor_range(buffer_id u64) AnchorRange {
	return AnchorRange{ start: min_anchor(buffer_id), end: max_anchor(buffer_id) }
}

pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

@[markused]
pub fn (mut r NativeResource) drop() { r.release(r.id) }

// A zero-or-one owner preserves an absent native value without cloning a nil Arc.
pub struct NativeHandle implements Owned, IClone, Drop {
	owners []Shared[NativeResource]
}

pub fn native_handle(resource NativeResource) NativeHandle {
	return NativeHandle{ owners: [shared(resource)] }
}

pub fn (h &NativeHandle) clone() NativeHandle {
	if h.owners.len == 0 { return NativeHandle{} }
	return NativeHandle{ owners: [h.owners[0].clone()] }
}

pub fn (h &NativeHandle) id() u64 {
	return if h.owners.len == 0 { 0 } else { h.owners[0].get().id }
}

pub fn (h &NativeHandle) strong_count() u64 {
	return if h.owners.len == 0 { 0 } else { h.owners[0].strong_count() }
}

pub fn (h &'a NativeHandle) resource['a]() &'a NativeResource { return h.owners[0].get() }

@[markused]
pub fn (mut h NativeHandle) drop() {
	for i in 0 .. h.owners.len { h.owners[i].drop() }
	h.owners.clear()
	unsafe { h.owners.free() }
}

pub struct Tree implements Owned, IClone, Drop {
pub:
	native NativeHandle
}

pub struct Node implements Owned, IClone, Drop {
pub:
	native      NativeHandle
	range       TsRange
	parent_kind []string
}

pub struct Capture implements Owned, IClone, Drop {
pub:
	node  Node
	index u32
}

pub enum PredicateArgKind {
	capture
	text
}

pub struct PredicateArg implements Owned, IClone {
pub:
	kind    PredicateArgKind
	capture u32
	text    string
}

pub struct Predicate implements Owned, IClone {
pub:
	operator string
	args     []PredicateArg
}

pub struct PatternPredicates implements Owned, IClone {
pub:
	predicates []Predicate
}

pub struct Query implements Owned, IClone, Drop {
pub:
	native   NativeHandle
	patterns []PatternPredicates
}

pub struct QueryMatch implements Owned, IClone, Drop {
pub:
	pattern_index int
	captures      []Capture
}

pub struct InjectionPattern implements Owned, IClone {
pub:
	language []string
	combined bool
}

pub struct InjectionConfig implements Owned, IClone, Drop {
pub:
	query               Query
	patterns            []InjectionPattern
	content_capture_ix  u32
	host_capture_ix     ?u32
	language_capture_ix ?u32
}

pub struct OverrideEntry implements Copy {
pub:
	capture            u32
	range_is_inclusive bool
}

pub struct OverrideConfig implements Owned, IClone, Drop {
pub:
	query  Query
	values []OverrideEntry
}

pub struct Grammar implements Owned, IClone, Drop {
pub:
	id         u64
	native     NativeHandle
	injections []InjectionConfig
	overrides  []OverrideConfig
	queries    []Query
}

pub struct Language implements Owned, IClone, Drop {
pub:
	id                  u64
	name                string
	hidden              bool
	has_wrap_characters bool
	grammars            []Shared[Grammar]
	native              NativeHandle
}

pub struct BufferSnapshot implements Owned, IClone, Drop {
pub:
	native    NativeHandle
	version   NativeHandle
	remote_id u64
	bytes     []u8
	max_point Point
}

pub struct Edit implements Copy {
pub:
	old_bytes ByteRange
	new_bytes ByteRange
	old_start Point
	old_end   Point
	new_start Point
	new_end   Point
	anchors   AnchorRange
}

pub struct InputEdit implements Copy {
pub:
	start_byte       u64
	old_end_byte     u64
	new_end_byte     u64
	start_position   Point
	old_end_position Point
	new_end_position Point
}

pub enum LayerKind {
	parsed
	pending
}

pub struct LayerEntry implements Owned, IClone, Drop {
pub mut:
	depth                   u64
	range                   AnchorRange
	kind                    LayerKind
	parsed_tree             Tree
	languages               []Shared[Language]
	pending_name            string
	has_included_sub_ranges bool
	included_sub_ranges     []AnchorRange
}

pub fn (entry &LayerEntry) language_id() ?u64 {
	if entry.kind == .parsed && entry.languages.len > 0 { return entry.languages[0].get().id }
	return none
}

pub fn (entry &'a LayerEntry) tree['a]() ?&'a Tree {
	if entry.kind == .parsed { return &entry.parsed_tree }
	return none
}

pub fn (entry &LayerEntry) language_name() string {
	return if entry.kind == .pending {
		entry.pending_name.clone()
	} else {
		entry.languages[0].get().name.clone()
	}
}

pub struct Layers implements Owned, IClone, Drop {
pub:
	entries []LayerEntry
}

@[markused]
pub fn (mut layers Layers) drop() {
	layers.entries.clear()
	unsafe { layers.entries.free() }
}

pub struct SyntaxSnapshot implements Owned, IClone, Drop {
mut:
	alive                bool
	layers               Shared[Layers]
	parsed_version       NativeHandle
	interpolated_version NativeHandle
	registry_version     u64
	updates              u64
pub:
	host Shared[Host]
}

pub struct SyntaxMap implements Owned, Drop {
mut:
	snapshot_value SyntaxSnapshot
	registry       []NativeHandle
}

// Retain the real immutable entry and host because current V does not keep a
// source loan through an array of borrowed records returned by a fallible call.
// entry() exposes a lifetime-bound borrow of this view's stored owner.
pub struct SyntaxLayer implements Owned, IClone, Drop {
	entry_value LayerEntry
	host        Shared[Host]
pub:
	offset_byte  u64
	offset_point Point
}

pub struct OwnedSyntaxLayer implements Owned, IClone, Drop {
pub:
	language     Shared[Language]
	tree         Tree
	offset_byte  u64
	offset_point Point
	host         Shared[Host]
}

pub struct LayerSummary implements Copy {
pub mut:
	min_depth                   u64
	max_depth                   u64
	range                       AnchorRange
	last_layer_range            AnchorRange
	last_layer_language         ?u64
	contains_unknown_injections bool
	contains_wrap_characters    bool
}

pub struct LayerPosition implements Copy {
pub:
	depth    u64
	range    AnchorRange
	language ?u64
}

pub struct ChangeStartPosition implements Copy {
pub:
	depth    u64
	position Anchor
}

pub struct LayerPositionBeforeChange implements Copy {
pub:
	position LayerPosition
	change   ChangeStartPosition
}

pub enum ParseMode {
	single
	combined
}

pub struct ParseStep implements Owned, IClone, Drop {
pub mut:
	depth                       u64
	languages                   []Shared[Language]
	pending_name                string
	range                       AnchorRange
	included_ranges             []TsRange
	mode                        ParseMode
	parent_layer_range          ByteRange
	parent_layer_changed_ranges []ByteRange
}

pub fn (step &ParseStep) name() string {
	return if step.languages.len > 0 {
		step.languages[0].get().name.clone()
	} else {
		step.pending_name.clone()
	}
}

pub fn (step &ParseStep) id() ?u64 {
	if step.languages.len > 0 { return step.languages[0].get().id }
	return none
}

pub fn (step &ParseStep) byte_range() ByteRange {
	if step.mode == .combined { return step.parent_layer_range }
	if step.included_ranges.len == 0 { return ByteRange{} }
	return ByteRange{ start: step.included_ranges[0].start_byte, end: step.included_ranges.last().end_byte }
}

pub fn (step &ParseStep) equals(_ &ParseStep) bool { return false }

pub struct ChangedRegion implements Copy {
pub:
	depth u64
	range AnchorRange
}

pub struct ChangeRegionSet implements Owned {
pub mut:
	regions []ChangedRegion
}

pub struct HighlightCaptureRef implements Copy {
pub:
	grammar_index int
	capture_id    u32
}

pub struct CaptureRange implements Copy {
pub:
	range     ByteRange
	reference HighlightCaptureRef
}

pub struct HighlightRegion implements Owned, IClone {
pub:
	range ByteRange
	stack []HighlightCaptureRef
}

pub struct TreeSitterOptions implements Copy {
pub:
	max_start_depth    ?u32
	max_bytes_to_query ?u64
}

pub fn options_max_start_depth(depth u32) TreeSitterOptions {
	return TreeSitterOptions{ max_start_depth: depth }
}

pub struct ParseTimeout implements IError {}

pub fn (e ParseTimeout) msg() string { return 'parse timeout' }

pub fn (e ParseTimeout) code() int { return 1 }
