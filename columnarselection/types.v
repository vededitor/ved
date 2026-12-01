// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed columnar_selection.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module columnarselection

pub struct Point {
pub:
	row    u32
	column u32
}

pub fn (a Point) less(b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct ColumnRange {
pub mut:
	start u32
	end   u32
}

pub struct RowQuery {
pub:
	row     u32
	columns ColumnRange
}

pub struct PointPair {
pub:
	start Point
	end   Point
}

// This scalar option keeps result arrays copyable, like Rust Option<(Point, Point)>.
pub struct PointResult {
pub:
	valid bool
	value PointPair
}

pub struct InputChunk {
pub:
	text   string
	is_tab bool
}

// The sibling snapshots supply their cached byte/character summary and lazy chunk list.
// A borrowed RowText never takes ownership of the strings in this row.
@[heap]
pub struct SnapshotRow {
pub:
	length    u32
	ascii     bool
	chunks    []InputChunk
	graphemes GraphemeProvider = MissingGraphemes{}
}

@[heap]
pub struct DisplaySnapshot {
pub:
	tab_rows    []SnapshotRow
	buffer_rows []SnapshotRow
	host        ProjectionHost
}

// All projection functions use Bias::Left, as in the source file. Snapshot creation
// and projection are sibling-module contracts, not selected-source algorithms.
pub struct ProjectionHost {
pub:
	point_to_tab      fn (&DisplaySnapshot, Point) Point       = missing_projection
	tab_to_point      fn (&DisplaySnapshot, Point) Point       = missing_projection
	tab_to_fold       fn (&DisplaySnapshot, Point) Point       = missing_projection
	fold_to_tab       fn (&DisplaySnapshot, Point) Point       = missing_projection
	point_to_display  fn (&DisplaySnapshot, Point) Point       = missing_projection
	display_to_fold   fn (&DisplaySnapshot, Point) Point       = missing_projection
	placeholder_range fn (&DisplaySnapshot, Point) ?PointRange = missing_placeholder
	is_block_line     fn (&DisplaySnapshot, u32) bool          = missing_block_line
}

pub enum BoundaryQuery {
	next
	previous
	check
}

pub enum BoundaryStatus {
	boundary
	none
	pre_context
	next_chunk
	previous_chunk
	invalid
}

pub struct BoundaryResult {
pub:
	status BoundaryStatus
	byte   u32
}

// Scalar, independently cloneable native cursor state. The provider may use the
// payload for unicode-segmentation's categories, pre-context and RI/emoji state.
// It must not store an owning pointer or a reference to a supplied temporary bridge.
pub struct GraphemeState {
pub mut:
	offset  u32
	length  u32
	payload [16]u64
}

// Explicit placeholder for the external unicode_segmentation::GraphemeCursor.
// Each operation borrows supplied UTF-8; no text or context may escape the call.
pub interface GraphemeProvider {
	new_cursor(byte u32, length u32) GraphemeState
	set_cursor(mut cursor GraphemeState, byte u32)
	query(mut cursor GraphemeState, text &string, start u32, kind BoundaryQuery) BoundaryResult
	provide_context(mut cursor GraphemeState, text &string, start u32)
}

pub struct MissingGraphemes {}

pub fn (_ &MissingGraphemes) new_cursor(byte u32, length u32) GraphemeState {
	return GraphemeState{ offset: byte, length: length }
}

pub fn (_ &MissingGraphemes) set_cursor(mut cursor GraphemeState, byte u32) {
	cursor.offset = byte
	cursor.payload = [16]u64{}
}

pub fn (_ &MissingGraphemes) query(mut cursor GraphemeState, text &string, start u32, kind BoundaryQuery) BoundaryResult {
	panic('missing unicode_segmentation GraphemeCursor provider')
}

pub fn (_ &MissingGraphemes) provide_context(mut cursor GraphemeState, text &string, start u32) {
	panic('missing unicode_segmentation GraphemeCursor context provider')
}

fn missing_projection(_ &DisplaySnapshot, _ Point) Point {
	panic('missing display/tab/fold/buffer snapshot projection adapter')
}

fn missing_placeholder(_ &DisplaySnapshot, _ Point) ?PointRange {
	panic('missing fold placeholder-range adapter')
}

fn missing_block_line(_ &DisplaySnapshot, _ u32) bool {
	panic('missing display block-line adapter')
}

pub fn identity_projection(_ &DisplaySnapshot, point Point) Point {
	return point
}

pub fn no_placeholder(_ &DisplaySnapshot, _ Point) ?PointRange {
	return none
}

pub fn no_block_line(_ &DisplaySnapshot, _ u32) bool {
	return false
}

// Explicit identity adapter for callers that have a plain, unprojected snapshot.
pub fn identity_host() ProjectionHost {
	return ProjectionHost{
		point_to_tab:      identity_projection
		tab_to_point:      identity_projection
		tab_to_fold:       identity_projection
		fold_to_tab:       identity_projection
		point_to_display:  identity_projection
		display_to_fold:   identity_projection
		placeholder_range: no_placeholder
		is_block_line:     no_block_line
	}
}

struct ColumnarSelectionRows['a] {
	snapshot &'a DisplaySnapshot
}

struct BoundaryCursor {
pub mut:
	graphemes   GraphemeState
	chunk_index int
}

fn (cursor &BoundaryCursor) byte() u32 {
	return cursor.graphemes.offset
}

struct ForwardCursor {
pub mut:
	boundary BoundaryCursor
	next     BoundaryCursor
	column   u32
}

struct CachedChunk {
	start        u32
	source_index int
	length       u32
	is_tab       bool
}

struct RowChunks['a] {
	row       &'a SnapshotRow
	with_tabs bool
mut:
	chunks    []CachedChunk
	remaining int
}

struct RowText['a] {
	ascii  bool
	length u32
mut:
	chunks RowChunks['a]
}

struct BufferRowCursor['a] {
	row u32
mut:
	text    RowText['a]
	forward ForwardCursor
	reverse ?BoundaryCursor
}

struct Preceding {
	byte  u32
	point ?Point
}

struct Endpoint {
	point Point
	index int
	end   bool
}

fn endpoint_less(a &Endpoint, b &Endpoint) int {
	if a.point.less(b.point) { return -1 }
	if b.point.less(a.point) { return 1 }
	if a.index < b.index { return -1 }
	if a.index > b.index { return 1 }
	if a.end != b.end { return if a.end { 1 } else { -1 } }
	return 0
}

fn query_endpoint_less(a &Endpoint, b &Endpoint) int {
	if a.point.less(b.point) { return -1 }
	if b.point.less(a.point) { return 1 }
	if a.end != b.end { return if a.end { 1 } else { -1 } }
	if a.index < b.index { return -1 }
	if a.index > b.index { return 1 }
	return 0
}
