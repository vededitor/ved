module editorscroll

import math

pub const scrollbar_show_interval_ms = i64(1000)

pub type ScrollOffset = f64
pub type ScrollPixelOffset = f64

pub struct WasScrolled implements Copy {
pub:
	value bool
}

pub enum Axis {
	horizontal
	vertical
}

pub enum TouchPhase {
	started
	moved
	ended
	momentum
}

pub enum ScrollBeyondLastLine {
	one_page
	off
	vertical_scroll_margin
}

pub enum EditorMode {
	minimap
	full_default
	full_other
	single_line
	auto_height
}

pub enum Ordering {
	less
	equal
	greater
}

pub enum ScrollbarThumbState {
	idle
	hovered
	dragging
}

pub enum AutoscrollStrategy {
	fit
	newest
	center
	focused
	top
	bottom
	top_relative
}

pub struct FloatPoint implements Copy {
pub mut:
	x f64
	y f64
}

pub struct DisplayPoint implements Copy {
pub:
	row    u32
	column u32
}

pub struct BufferPoint implements Copy {
pub:
	row    u32
	column u32
}

pub enum AnchorKind {
	minimum
	position
}

pub struct Anchor implements Copy {
pub:
	kind     AnchorKind
	point    BufferPoint
	identity u64
}

pub struct Autoscroll implements Copy {
pub:
	next     bool
	strategy AutoscrollStrategy
	offset   f64
	anchor   ?DisplayPoint
}

pub struct AutoscrollRequest implements Copy {
pub:
	autoscroll Autoscroll
	local      bool
}

pub struct LastAutoscroll implements Copy {
pub:
	position FloatPoint
	top      f64
	bottom   f64
	strategy AutoscrollStrategy
}

pub struct ScrollAnchor implements Copy {
pub mut:
	offset FloatPoint
	anchor Anchor
}

pub struct SharedScrollAnchor implements Copy {
pub:
	scroll_anchor  ScrollAnchor
	display_map_id ?u64
}

pub struct ActiveScrollbarState implements Copy {
pub:
	axis        Axis
	thumb_state ScrollbarThumbState
}

pub struct OngoingScroll implements Copy {
pub mut:
	phase      TouchPhase
	last_delta FloatPoint
}

pub struct ScrollEvent implements Copy {
pub:
	local      bool
	autoscroll bool
}

pub struct SavedScrollPosition implements Copy {
pub:
	item_id      u64
	workspace_id u64
	top_row      u32
	x            f64
	y            f64
}

pub struct StoredScrollResult implements Copy {
pub:
	value ?SavedScrollPosition
}

pub struct PendingSave implements Copy {
pub:
	deadline_ms i64
	position    SavedScrollPosition
}

pub struct Selection implements Copy {
pub mut:
	start      DisplayPoint
	end        DisplayPoint
	head       DisplayPoint
	goal       f64
	generation u64
}

pub struct SelectionEffects implements Copy {
pub:
	scroll             bool
	navigation_history bool
}

pub struct PositionMap implements Copy {
pub:
	em_advance f64
}

pub struct ScrollAmount implements Copy {
pub:
	horizontal       f64
	vertical         f64
	horizontal_pages f64
	vertical_pages   f64
	columns_fn       fn (&ScrollAmount, f64) f64 = amount_columns
	lines_fn         fn (&ScrollAmount, f64) f64 = amount_lines
}

fn amount_columns(amount &ScrollAmount, visible f64) f64 {
	return amount.horizontal + amount.horizontal_pages * visible
}

fn amount_lines(amount &ScrollAmount, visible f64) f64 {
	return amount.vertical + amount.vertical_pages * visible
}

pub fn (amount &ScrollAmount) columns(visible f64) f64 { return amount.columns_fn(amount, visible) }

pub fn (amount &ScrollAmount) lines(visible f64) f64 { return amount.lines_fn(amount, visible) }

// Snapshot adapters expose every operation used by the original display map.
// Tables provide deterministic identity/folded-row behavior; callbacks integrate
// a live multibuffer, stable CRDT anchors, clipping and proportional text layout.
pub struct BufferSnapshot implements IClone {
pub:
	line_lengths     []u32
	anchors          map[u64]BufferPoint
	anchor_before_fn fn (&BufferSnapshot, BufferPoint) Anchor = identity_anchor_before
	anchor_point_fn  fn (&BufferSnapshot, Anchor) BufferPoint = identity_anchor_point
	valid_anchor_fn  fn (&BufferSnapshot, Anchor) bool        = identity_anchor_valid
}

pub struct SnapshotCore implements IClone {
pub:
	display_map_id       u64
	max_point            DisplayPoint
	buffer               BufferSnapshot
	display_rows         []u32
	display_line_lengths []u32
	anchor_display_fn    fn (&SnapshotCore, Anchor) DisplayPoint       = identity_anchor_display
	display_to_buffer_fn fn (&SnapshotCore, DisplayPoint) BufferPoint  = identity_display_to_buffer
	clip_point_fn        fn (&SnapshotCore, DisplayPoint) DisplayPoint = identity_clip_point
	x_for_point_fn       fn (&SnapshotCore, DisplayPoint, f64) f64     = identity_x_for_point
}

pub struct DisplaySnapshot implements IClone {
pub:
	native    SnapshotCore
	companion []SnapshotCore
}

fn identity_anchor_before(buffer &BufferSnapshot, point BufferPoint) Anchor {
	return Anchor{ kind: .position, point: clip_buffer_point(buffer, point) }
}

fn identity_anchor_point(buffer &BufferSnapshot, anchor Anchor) BufferPoint {
	if anchor.kind == .minimum { return BufferPoint{} }
	if anchor.identity != 0 {
		if point := buffer.anchors[anchor.identity] { return point }
	}
	return clip_buffer_point(buffer, anchor.point)
}

fn identity_anchor_valid(buffer &BufferSnapshot, anchor Anchor) bool {
	return anchor.kind == .minimum || anchor.identity == 0 || anchor.identity in buffer.anchors
}

fn clip_buffer_point(buffer &BufferSnapshot, point BufferPoint) BufferPoint {
	if buffer.line_lengths.len == 0 { return point }
	row := u32(math.min(point.row, u32(buffer.line_lengths.len - 1)))
	return BufferPoint{row, u32(math.min(point.column, buffer.line_lengths[int(row)]))}
}

fn identity_anchor_display(snapshot &SnapshotCore, anchor Anchor) DisplayPoint {
	point := snapshot.buffer.anchor_point_fn(&snapshot.buffer, anchor)
	if snapshot.display_rows.len > 0 {
		for row, buffer_row in snapshot.display_rows {
			if buffer_row >= point.row { return DisplayPoint{u32(row), point.column} }
		}
		return DisplayPoint{u32(snapshot.display_rows.len - 1), point.column}
	}
	return DisplayPoint{point.row, point.column}
}

fn identity_display_to_buffer(snapshot &SnapshotCore, point DisplayPoint) BufferPoint {
	clipped := snapshot.clip_point_fn(snapshot, point)
	row := if int(clipped.row) < snapshot.display_rows.len {
		snapshot.display_rows[int(clipped.row)]
	} else {
		clipped.row
	}
	return clip_buffer_point(&snapshot.buffer, BufferPoint{row, clipped.column})
}

fn identity_clip_point(snapshot &SnapshotCore, point DisplayPoint) DisplayPoint {
	row := u32(math.min(point.row, snapshot.max_point.row))
	max_column := if int(row) < snapshot.display_line_lengths.len {
		snapshot.display_line_lengths[int(row)]
	} else if row == snapshot.max_point.row {
		snapshot.max_point.column
	} else {
		u32(0xffffffff)
	}
	return DisplayPoint{row, u32(math.min(point.column, max_column))}
}

fn identity_x_for_point(_ &SnapshotCore, point DisplayPoint, em_advance f64) f64 {
	return f64(point.column) * em_advance
}

pub fn (snapshot &'a DisplaySnapshot) resolve_core['a](map_id ?u64) &'a SnapshotCore {
	if id := map_id {
		if id != snapshot.native.display_map_id {
			assert snapshot.companion.len > 0, 'shared scroll anchor references a non native display map, but snapshot has no companion'
			assert snapshot.companion[0].display_map_id == id, "shared scroll anchor display map should match the snapshot's split companion"
			return &snapshot.companion[0]
		}
	}
	return &snapshot.native
}

fn point_before(left DisplayPoint, right DisplayPoint) bool {
	return left.row < right.row || (left.row == right.row && left.column < right.column)
}

fn saturating_sub(left u32, right u32) u32 { return if left > right { left - right } else { 0 } }

fn float_to_u32(value f64) u32 {
	if math.is_nan(value) || value <= 0 { return 0 }
	if value >= f64(0xffffffff) { return u32(0xffffffff) }
	return u32(value)
}

// Rust f64::min/max ignore a single NaN operand rather than propagating it.
fn float_max(left f64, right f64) f64 {
	if math.is_nan(left) { return right }
	if math.is_nan(right) { return left }
	return math.max(left, right)
}

fn float_min(left f64, right f64) f64 {
	if math.is_nan(left) { return right }
	if math.is_nan(right) { return left }
	return math.min(left, right)
}

fn float_to_uint(value f64) uint {
	if math.is_nan(value) || value <= 0 { return 0 }
	maximum := ~uint(0)
	if value >= f64(maximum) { return maximum }
	return uint(value)
}
