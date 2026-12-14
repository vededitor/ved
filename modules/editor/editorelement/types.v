// SPDX-License-Identifier: GPL-3.0-or-later
// Shared value types and native-host boundaries for element.rs.
module editorelement

import math

pub struct PixelPoint {
pub mut:
	x f32
	y f32
}

pub struct PixelSize {
pub mut:
	width  f32
	height f32
}

pub struct Bounds {
pub mut:
	origin PixelPoint
	size   PixelSize
}

pub fn (p PixelPoint) add(other PixelPoint) PixelPoint {
	return PixelPoint{p.x + other.x, p.y + other.y}
}

pub fn (p PixelPoint) sub(other PixelPoint) PixelPoint {
	return PixelPoint{p.x - other.x, p.y - other.y}
}

pub fn (p PixelPoint) scale(factor f32) PixelPoint { return PixelPoint{p.x * factor, p.y * factor} }

pub fn (s PixelSize) along(axis Axis) f32 {
	return if axis == .horizontal { s.width } else { s.height }
}

pub fn (p PixelPoint) along(axis Axis) f32 { return if axis == .horizontal { p.x } else { p.y } }

pub fn (b Bounds) left() f32 { return b.origin.x }

pub fn (b Bounds) top() f32 { return b.origin.y }

pub fn (b Bounds) right() f32 { return b.origin.x + b.size.width }

pub fn (b Bounds) bottom() f32 { return b.origin.y + b.size.height }

pub fn (b Bounds) top_right() PixelPoint { return PixelPoint{b.right(), b.top()} }

pub fn (b Bounds) bottom_left() PixelPoint { return PixelPoint{b.left(), b.bottom()} }

pub fn (b Bounds) bottom_right() PixelPoint { return PixelPoint{b.right(), b.bottom()} }

pub fn (b Bounds) center() PixelPoint {
	return PixelPoint{b.origin.x + b.size.width / 2, b.origin.y + b.size.height / 2}
}

pub fn (b Bounds) is_empty() bool { return b.size.width <= 0 || b.size.height <= 0 }

pub fn (b Bounds) contains(p PixelPoint) bool {
	return p.x >= b.left() && p.x < b.right() && p.y >= b.top() && p.y < b.bottom()
}

pub fn (b Bounds) intersect(other Bounds) Bounds {
	x := f32(math.max(b.left(), other.left()))
	y := f32(math.max(b.top(), other.top()))
	return Bounds{ origin: PixelPoint{x, y}, size: PixelSize{f32(math.max(0, math.min(b.right(), other.right()) - x)), f32(math.max(0, math.min(b.bottom(), other.bottom()) - y))} }
}

pub fn (b Bounds) translate(offset PixelPoint) Bounds {
	return Bounds{ origin: b.origin.add(offset), size: b.size }
}

pub struct DisplayPoint {
pub mut:
	row    int
	column int
}

pub fn (p DisplayPoint) before(other DisplayPoint) bool {
	return p.row < other.row || (p.row == other.row && p.column < other.column)
}

pub fn (p DisplayPoint) before_or_equal(other DisplayPoint) bool {
	return p == other || p.before(other)
}

pub fn point_min(a DisplayPoint, b DisplayPoint) DisplayPoint {
	return if a.before(b) { a } else { b }
}

pub fn point_max(a DisplayPoint, b DisplayPoint) DisplayPoint {
	return if a.before(b) { b } else { a }
}

pub struct RowRange {
pub mut:
	start int
	end   int
}

pub fn (r RowRange) contains(row int) bool { return row >= r.start && row < r.end }

pub fn (r RowRange) len() int { return if r.end > r.start { r.end - r.start } else { 0 } }

pub fn (r RowRange) is_empty() bool { return r.start >= r.end }

pub struct PointRange {
pub mut:
	start DisplayPoint
	end   DisplayPoint
}

pub fn (r PointRange) is_empty() bool { return r.start == r.end }

pub fn (r PointRange) contains(point DisplayPoint) bool {
	return r.start.before_or_equal(point) && point.before(r.end)
}

pub struct PixelRange {
pub mut:
	start f32
	end   f32
}

pub struct Color {
pub mut:
	h f32
	s f32
	l f32
	a f32
}

pub fn (c Color) with_alpha(alpha f32) Color { return Color{ h: c.h, s: c.s, l: c.l, a: alpha } }

pub fn (c Color) opacity(alpha f32) Color { return c.with_alpha(c.a * alpha) }

pub enum Axis {
	horizontal
	vertical
}

pub enum Bias {
	left
	right
}

pub enum TextAlign {
	left
	center
	right
}

pub enum CursorShape {
	bar
	block
	underline
	hollow
}

pub enum EditorMode {
	single_line
	auto_height
	full
	minimap
}

pub enum SplitSide {
	left
	right
}

pub enum SizingBehavior {
	fill
	size_by_content
}

pub enum DispatchPhase {
	capture
	bubble
}

pub enum DiffKind {
	added
	modified
	deleted
}

pub enum DiffSecondaryStatus {
	none
	added
	modified
	deleted
}

pub struct DiffHunkStatus {
pub mut:
	kind      DiffKind
	secondary DiffSecondaryStatus
}

pub struct EditorTextStyle implements IClone {
pub mut:
	font_id          int
	font_family      string
	font_features    map[string]int
	font_size        f32 = 14
	font_size_is_rem bool
	line_height      f32 = 20
	font_weight      int = 400
	italic           bool
	color            Color
	background_color ?Color
	underline        ?UnderlineStyle
	strikethrough    ?UnderlineStyle
	text_align       TextAlign
}

pub struct EditorStyle implements IClone {
pub mut:
	text            EditorTextStyle
	background      Color
	scrollbar_width f32 = 12
}

pub struct FontMetrics {
pub mut:
	available        bool
	font_id          int
	font_size        f32 = 14
	line_height      f32 = 20
	em_width         f32 = 8
	em_advance       f32 = 8
	em_layout_width  f32 = 8
	ascent           f32 = 14
	descent          f32 = 4
	underline_offset f32 = 18
}

pub struct Hitbox {
pub mut:
	id      u64
	bounds  Bounds
	hovered bool
}

pub struct UiElement implements IClone {
pub mut:
	id            string
	kind          string
	text          string
	icon          string
	action        string
	data          map[string]string
	styles        map[string]string
	children      []UiElement
	bounds        Bounds
	measured_size ?PixelSize
	disabled      bool
	selected      bool
	visible       bool = true
}

pub struct PaintCommand implements IClone {
pub mut:
	request_id    u64
	kind          string
	bounds        Bounds
	color         Color
	border_color  Color
	border_width  f32
	border_top    f32
	border_right  f32
	border_bottom f32
	border_left   f32
	corner_radius f32
	points        []PixelPoint
	path          []PathStep
	text          string
	font_id       int
	font_size     f32
	line_height   f32
	clip          ?Bounds
	data          map[string]string
	element       ?UiElement
}

pub struct HostEffect implements IClone {
pub mut:
	id        u64
	kind      string
	editor_id u64
	entity_id u64
	action    string
	text      string
	data      map[string]string
	bounds    Bounds
	position  PixelPoint
	values    []f64
	points    []DisplayPoint
	ranges    []PointRange
	widths    map[u64]f32
	heights   map[u64]int
	style     ?EditorStyle
	flag      bool
	cancelled bool
}

pub struct Modifiers {
pub mut:
	shift    bool
	control  bool
	alt      bool
	platform bool
}

pub struct ElementContext {
pub mut:
	editor               EditorState
	text                 TextHost
	geometry             GeometryHost
	layout               LayoutHost
	frame                FrameHost
	metrics              FontMetrics
	colors               map[string]Color
	scale_factor         f32 = 1
	rem_size             f32 = 16
	window_bounds        Bounds
	content_mask         Bounds
	mouse_position       PixelPoint
	modifiers            Modifiers
	effects              []HostEffect
	paint_commands       []PaintCommand
	line_number_paints   map[u64]LineNumberPaintContinuation
	measurements         map[string]PixelSize
	missing_measurements bool
	next_id              u64 = 1
}

pub fn (mut cx ElementContext) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (mut cx ElementContext) emit(effect HostEffect) u64 {
	mut owned := effect
	if owned.id == 0 { owned.id = cx.allocate_id() }
	id := owned.id
	cx.effects << owned
	return id
}

pub fn (mut cx ElementContext) paint(command PaintCommand) {
	mut owned := command
	if owned.clip == none { owned.clip = cx.content_mask }
	cx.paint_commands << owned
}

pub fn (mut cx ElementContext) paint_command(command PaintCommand) { cx.paint(command) }

pub fn (cx &ElementContext) color(name string) Color { return cx.colors[name] or { Color{} } }

// Native measurement belongs to GPUI. A missing sample makes the frame
// incomplete and records a request; zero is never reported as a native result.
pub fn (mut cx ElementContext) measure_element(element &UiElement, available PixelSize) PixelSize {
	if measured := element.measured_size { return measured }
	if measured := cx.measurements[element.id] { return measured }
	cx.missing_measurements = true
	cx.emit(HostEffect{ kind: 'element.measure', text: element.id.clone(), values: [
		f64(available.width),
		f64(available.height),
	] })
	return PixelSize{}
}

pub fn (mut cx ElementContext) prepaint_element(mut element UiElement, origin PixelPoint) {
	element.bounds.origin = origin
	cx.emit(HostEffect{ kind: 'element.prepaint', text: element.id.clone(), bounds: element.bounds })
}

pub fn (mut cx ElementContext) paint_element(element &UiElement) {
	if element.visible {
		cx.paint(PaintCommand{ kind: 'element', bounds: element.bounds, element: element.clone() })
	}
}

pub fn (mut cx ElementContext) insert_hitbox(bounds Bounds) Hitbox {
	id := cx.emit(HostEffect{ kind: 'window.insert_hitbox', bounds: bounds })
	return Hitbox{ id: id, bounds: bounds, hovered: bounds.contains(cx.mouse_position) }
}

pub fn (cx &ElementContext) pixel_snap(value f32) f32 {
	scale := if cx.scale_factor > 0 { cx.scale_factor } else { f32(1) }
	return f32(math.round(value * scale)) / scale
}

pub struct EditorElement implements IClone {
pub mut:
	editor_id  u64
	style      EditorStyle
	split_side ?SplitSide
}
