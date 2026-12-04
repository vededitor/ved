// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/editor/src/selections_collection.rs.
module selectionscollection

import sync.arc

pub enum Bias {
	left
	right
}

pub enum AnchorKind {
	min
	position
	max
}

pub enum SelectModeKind {
	character
	word
	line
	all
}

pub struct SelectMode {
pub:
	kind           SelectModeKind
	original_range Range[Anchor]
}

pub enum GoalKind {
	none
	horizontal_position
	horizontal_range
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub struct DisplayPoint {
pub:
	row    u32
	column u32
}

pub struct Anchor {
pub:
	kind       AnchorKind
	value      u64
	buffer_id  u64
	excerpt_id u64
	bias       Bias
}

pub struct SelectionGoal {
pub:
	kind  GoalKind
	start f32
	end   f32
}

pub struct Range[T] {
pub:
	start T
	end   T
}

pub struct Selection[T] {
pub mut:
	id       u64
	start    T
	end      T
	reversed bool
	goal     SelectionGoal
}

pub fn (s &Selection[T]) head() T { return if s.reversed { s.start } else { s.end } }

pub fn (s &Selection[T]) tail() T { return if s.reversed { s.end } else { s.start } }

pub fn (s &Selection[T]) range() Range[T] { return Range[T]{s.start, s.end} }

pub fn set_display_head(mut s Selection[DisplayPoint], head DisplayPoint, goal SelectionGoal) {
	tail := s.tail()
	s.reversed = less(head, tail)
	s.start = if s.reversed { head } else { tail }
	s.end = if s.reversed { tail } else { head }
	s.goal = goal
}

pub fn collapse_display_to(mut s Selection[DisplayPoint], point DisplayPoint, goal SelectionGoal) {
	s.start = point
	s.end = point
	s.reversed = false
	s.goal = goal
}

pub struct PendingSelection {
pub:
	selection Selection[Anchor]
	mode      SelectMode
}

// The Arc owns the immutable, non-pending selection slice. Mutation replaces
// this owner; previously returned Arc snapshots remain valid.
pub struct SelectionSlice implements Owned {
pub:
	items []Selection[Anchor]
}

pub struct SelectionsCollection implements IClone {
mut:
	next_id           u64
	line_mode_value   bool
	disjoint          arc.Arc[selectionscollection.SelectionSlice]
	pending_value     ?PendingSelection
	select_mode_value SelectMode
	extending         bool
}

// The shortest common lifetime bounds the exclusive collection borrow and
// immutable display snapshot borrow for one synchronous edit transaction.
pub struct MutableSelectionsCollection['a] {
mut:
	collection         &'a SelectionsCollection
	snapshot           &'a DisplaySnapshot
	selections_changed bool
	preserve_positions bool
}

// A native snapshot handle is destroyed exactly when the final Arc is dropped.
// Only missing cross-module operations are delegated through SnapshotApi.
pub struct SnapshotHandle implements Drop {
pub:
	id  u64
	api SnapshotApi
}

pub fn (mut handle SnapshotHandle) drop() { (handle.api.release)(handle.id) }

@[heap]
pub struct DisplaySnapshot implements IClone {
	handle arc.Arc[selectionscollection.SnapshotHandle]
}

pub fn new_snapshot(id u64, api SnapshotApi) DisplaySnapshot {
	return DisplaySnapshot{ handle: arc.new(SnapshotHandle{ id: id, api: api }) }
}

pub fn (snapshot &DisplaySnapshot) clone() DisplaySnapshot {
	return DisplaySnapshot{ handle: snapshot.handle.clone() }
}

pub struct Excerpt {
pub:
	buffer_id     u64
	context_start Anchor
}

pub struct RowQuery {
pub:
	row     u32
	columns Range[u32]
}

pub struct ColumnarQuery {
pub:
	row      u32
	columns  Range[u32]
	reversed bool
}

pub struct NextColumnarQuery {
pub:
	selection Selection[Point]
	columns   Range[u32]
}

pub struct OptionalPointRange {
pub:
	value ?Range[Point]
}

pub struct OptionalSelection {
pub:
	value ?Selection[Point]
}

pub struct HeadUpdate {
pub:
	point DisplayPoint
	goal  SelectionGoal
}

pub struct TextLayoutDetails {
pub:
	native_id u64
}

// ColumnarSelectionRows belongs to editor/columnar_selection. Its mutable
// batching cache remains borrowed for the complete sequence of row queries.
pub interface ColumnarRows {
mut:
	points_for_rows(queries &[]RowQuery) []OptionalPointRange
}

pub struct SnapshotApi {
pub:
	release                 fn (u64)                                  = missing_release
	anchor_to_point         fn (u64, Anchor) Point                    = missing_anchor_to_point
	point_to_offset         fn (u64, Point) u64                       = missing_point_to_offset
	offset_to_point         fn (u64, u64) Point                       = missing_offset_to_point
	anchor_at               fn (u64, u64, Bias) Anchor                = missing_anchor_at
	compare_anchors         fn (u64, Anchor, Anchor) int              = missing_compare_anchors
	point_to_display        fn (u64, Point, Bias) DisplayPoint        = missing_point_to_display
	display_to_point        fn (u64, DisplayPoint, Bias) Point        = missing_display_to_point
	expand_to_line          fn (u64, Range[Point]) Range[Point]       = missing_expand_to_line
	has_collapsed_content   fn (u64) bool                             = missing_has_collapsed
	can_resolve             fn (u64, Anchor) bool                     = missing_can_resolve
	anchor_buffer           fn (u64, Anchor) ?u64                     = missing_anchor_buffer
	excerpts                fn (u64) []Excerpt                        = missing_excerpts
	anchor_in_excerpt       fn (u64, Anchor) ?Anchor                  = missing_anchor_in_excerpt
	is_block_line           fn (u64, u32) bool                        = missing_is_block
	line_len                fn (u64, u32) u32                         = missing_line_len
	closest_index_for_x     fn (u64, u32, f32, TextLayoutDetails) u32 = missing_closest_index
	max_tab_row             fn (u64) u32              = missing_max_tab_row
	point_to_tab_row        fn (u64, Point, Bias) u32 = missing_point_to_tab_row
	fully_replaced_tab_rows fn (u64, u32) ?Range[u32] = missing_replaced_rows
}

fn missing_release(_ u64) { panic('selectionscollection: connect snapshot release') }

fn missing_anchor_to_point(_ u64, _ Anchor) Point {
	panic('selectionscollection: connect anchor resolution')
}

fn missing_point_to_offset(_ u64, _ Point) u64 {
	panic('selectionscollection: connect point to offset')
}

fn missing_offset_to_point(_ u64, _ u64) Point {
	panic('selectionscollection: connect offset to point')
}

fn missing_anchor_at(_ u64, _ u64, _ Bias) Anchor {
	panic('selectionscollection: connect anchor_at')
}

fn missing_compare_anchors(_ u64, _ Anchor, _ Anchor) int {
	panic('selectionscollection: connect anchor comparison')
}

fn missing_point_to_display(_ u64, _ Point, _ Bias) DisplayPoint {
	panic('selectionscollection: connect display mapping')
}

fn missing_display_to_point(_ u64, _ DisplayPoint, _ Bias) Point {
	panic('selectionscollection: connect buffer mapping')
}

fn missing_expand_to_line(_ u64, _ Range[Point]) Range[Point] {
	panic('selectionscollection: connect line expansion')
}

fn missing_has_collapsed(_ u64) bool { panic('selectionscollection: connect collapsed content') }

fn missing_can_resolve(_ u64, _ Anchor) bool {
	panic('selectionscollection: connect anchor validity')
}

fn missing_anchor_buffer(_ u64, _ Anchor) ?u64 {
	panic('selectionscollection: connect buffer identity')
}

fn missing_excerpts(_ u64) []Excerpt { panic('selectionscollection: connect excerpts') }

fn missing_anchor_in_excerpt(_ u64, _ Anchor) ?Anchor {
	panic('selectionscollection: connect excerpt anchor')
}

fn missing_is_block(_ u64, _ u32) bool { panic('selectionscollection: connect block row') }

fn missing_line_len(_ u64, _ u32) u32 { panic('selectionscollection: connect row length') }

fn missing_closest_index(_ u64, _ u32, _ f32, _ TextLayoutDetails) u32 {
	panic('selectionscollection: connect text layout')
}

fn missing_max_tab_row(_ u64) u32 { panic('selectionscollection: connect maximum tab row') }

fn missing_point_to_tab_row(_ u64, _ Point, _ Bias) u32 {
	panic('selectionscollection: connect tab mapping')
}

fn missing_replaced_rows(_ u64, _ u32) ?Range[u32] {
	panic('selectionscollection: connect replaced rows')
}

fn less[T](a T, b T) bool {
	$if T is Point {
		return a.row < b.row || (a.row == b.row && a.column < b.column)
	} $else $if T is DisplayPoint {
		return a.row < b.row || (a.row == b.row && a.column < b.column)
	} $else {
		$if T is u64 {
			return u64(a) < u64(b)
		} $else {
			panic('unsupported selection coordinate ${typeof(a).name}')
		}
	}
}

fn to_point[T](value T, snapshot &DisplaySnapshot) Point {
	h := snapshot.handle.get()
	$if T is Point {
		return value
	} $else $if T is Anchor {
		return (h.api.anchor_to_point)(h.id, value)
	} $else $if T is DisplayPoint {
		return (h.api.display_to_point)(h.id, value, .left)
	} $else {
		return (h.api.offset_to_point)(h.id, u64(value))
	}
}

fn to_offset[T](value T, snapshot &DisplaySnapshot) u64 {
	$if T is u64 {
		return value
	} $else {
		h := snapshot.handle.get()
		return (h.api.point_to_offset)(h.id, to_point(value, snapshot))
	}
}

fn from_point[T](value Point, snapshot &DisplaySnapshot) T {
	$if T is Point {
		return value
	} $else {
		h := snapshot.handle.get()
		return T((h.api.point_to_offset)(h.id, value))
	}
}

fn point_to_display(value Point, bias Bias, snapshot &DisplaySnapshot) DisplayPoint {
	h := snapshot.handle.get()
	return (h.api.point_to_display)(h.id, value, bias)
}

fn display_to_point(value DisplayPoint, bias Bias, snapshot &DisplaySnapshot) Point {
	h := snapshot.handle.get()
	return (h.api.display_to_point)(h.id, value, bias)
}

fn compare_anchors(a Anchor, b Anchor, snapshot &DisplaySnapshot) int {
	h := snapshot.handle.get()
	return (h.api.compare_anchors)(h.id, a, b)
}

fn minimum[T](a T, b T) T { return if a < b { a } else { b } }

fn maximum[T](a T, b T) T { return if a > b { a } else { b } }
