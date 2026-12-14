// SPDX-License-Identifier: Apache-2.0
module gpuitext

import sync.arc
import modules.gpui.gpuistyle
import modules.gpui.gpuiscene

pub type SharedString = gpuistyle.SharedString
pub type TextStyle = gpuistyle.TextStyle
pub type TextRun = gpuistyle.TextRun
pub type HighlightRange = gpuistyle.HighlightRange
pub type IndexRange = gpuiscene.IndexRange
pub type Bounds = gpuiscene.Bounds
pub type Point = gpuiscene.Point
pub type Size = gpuiscene.Size
pub type ElementId = u64
pub type LayoutId = u64

pub enum AccessibilityRole {
	label
}

pub struct AccessibilityNode {
pub mut:
	value string
}

pub enum SpaceKind {
	definite
	min_content
	max_content
}

pub struct AvailableSpace {
pub:
	kind  SpaceKind
	value f32
}

pub struct AvailableSize {
pub:
	width  AvailableSpace
	height AvailableSpace
}

pub struct KnownSize {
pub:
	width  ?f32
	height ?f32
}

pub struct TextIndex {
pub:
	index  int
	inside bool
}

pub enum TruncateFrom {
	end
	start
	middle
}

pub enum TextPaintPass {
	all
	background
	foreground
}

pub struct FontFamilyOverride {
pub:
	range  IndexRange
	family SharedString
}

pub struct RunList {
pub mut:
	values []TextRun
}

pub struct HighlightList {
pub:
	values []HighlightRange
}

pub struct OverrideList {
pub:
	values []FontFamilyOverride
}

pub struct TruncatedText {
pub:
	text SharedString
	runs []TextRun
}

// Required external text-system geometry. Native shaping owns the immutable
// geometry behind this interface. UTF-8 boundary offsets below are the source
// glyph-index projection, already resolved by that backend.
pub interface LineGeometry {
	len() int
	size(line_height f32) Size
	index_for_position(position Point, line_height f32) TextIndex
	position_for_index(index int, line_height f32) ?Point
}

pub struct WrappedLineLayout {
pub:
	geometry        LineGeometry
	wrap_boundaries []int
}

pub struct WrappedLine {
pub:
	layout          arc.Arc[WrappedLineLayout]
	text            SharedString
	decoration_runs []TextRun
}

pub fn (line &WrappedLine) clone() WrappedLine {
	return WrappedLine{line.layout.clone(), line.text.clone(), clone_runs(&line.decoration_runs)}
}

pub fn (line &WrappedLine) size(line_height f32) Size {
	return line.layout.get().geometry.size(line_height)
}

pub fn (line &WrappedLine) len() int { return line.layout.get().geometry.len() }

pub fn (line &WrappedLine) index_for_position(point Point, height f32) TextIndex {
	return line.layout.get().geometry.index_for_position(point, height)
}

pub fn (line &WrappedLine) position_for_index(index int, height f32) ?Point {
	return line.layout.get().geometry.position_for_index(index, height)
}

pub fn clone_runs(runs &[]TextRun) []TextRun {
	mut result := []TextRun{cap: runs.len}
	for i in 0 .. runs.len { result << runs[i].clone() }
	return result
}

pub fn char_boundary(text &string, index int) bool {
	return index >= 0 && index <= text.len && (index == text.len || ((*text)[index] & 0xc0) != 0x80)
}

fn in_range(range IndexRange, index int) bool { return index >= range.start && index < range.end }

pub struct TextLayoutInner {
pub mut:
	len            int
	lines          []WrappedLine
	line_height    f32
	wrap_width     ?f32
	truncate_width ?f32
	size           ?Size
	bounds         ?Bounds
}

struct LayoutState {
mut:
	values []TextLayoutInner
}

struct LayoutCell implements Drop {
	borrowed arc.Atomic[i64]
	state    shared LayoutState
}

pub struct TextLayout {
	cell arc.Arc[LayoutCell]
}

pub fn new_text_layout() TextLayout {
	return TextLayout{arc.new(LayoutCell{ borrowed: arc.new_atomic(i64(0)), state: LayoutState{} })}
}

pub fn (layout &TextLayout) clone() TextLayout { return TextLayout{layout.cell.clone()} }

fn (mut cell LayoutCell) drop() {
	lock cell.state {
		cell.state.values.clear()
		cell.state.values = []TextLayoutInner{}
	}
	cell.borrowed.drop()
}

fn (layout &TextLayout) enter_read() {
	borrowed := &layout.cell.get().borrowed
	for {
		count := borrowed.load()
		assert count >= 0, 'TextLayout RefCell is mutably borrowed'
		if borrowed.compare_and_swap(count, count + 1) { return }
	}
}

fn (layout &TextLayout) leave_read() { layout.cell.get().borrowed.sub(1) }

fn (layout &TextLayout) enter_write() {
	assert layout.cell.get().borrowed.compare_and_swap(0, -1), 'TextLayout RefCell is already borrowed'
}

fn (layout &TextLayout) leave_write() { layout.cell.get().borrowed.store(0) }

pub fn (layout &TextLayout) strong_count() u64 { return layout.cell.strong_count() }

pub struct TextMeasure {
pub:
	text            SharedString
	runs            []TextRun
	text_style      TextStyle
	font_size       f32
	line_height     f32
	scale_factor    f32
	font_generation u64
	element_state   TextLayout
}

// Typed Window/App integration boundary. Implementations must own retained
// TextMeasure and interaction handlers and evaluate native glyph shaping.
pub interface TextHost {
	text_style() TextStyle
	rem_size() f32
	scale_factor() f32
	font_generation() u64
	pixel_snap(value f32) f32
mut:
	request_keyed_measure(measure TextMeasure) LayoutId
	shape_text(text SharedString, font_size f32, runs &[]TextRun, wrap_width ?f32, line_clamp ?int) ![]WrappedLine
	truncate_line(text SharedString, font gpuistyle.Font, font_size f32, width f32, affix &SharedString, runs &[]TextRun, from TruncateFrom) TruncatedText
	truncate_wrapped_line(text SharedString, font gpuistyle.Font, font_size f32, width f32, max_lines int, affix &SharedString, runs &[]TextRun, from TruncateFrom) TruncatedText
	paint_line(line &WrappedLine, origin Point, line_height f32, align gpuistyle.TextAlign, bounds Bounds, pass TextPaintPass) !
	log_error(message string)
}

pub struct Hitbox {
pub:
	id     u64
	bounds Bounds
}

pub enum DispatchPhase {
	capture
	bubble
}

pub struct MouseEvent {
pub:
	position Point
	button   int
}

pub struct TooltipView {
pub:
	id u64
}

struct InteractionData {
mut:
	mouse_down     ?int
	hovered        ?int
	active_tooltip []TooltipView
	long_press     bool
}

struct InteractionCell implements Drop {
	state shared InteractionData
}

fn (mut cell InteractionCell) drop() {
	lock cell.state {
		cell.state.active_tooltip.clear()
		cell.state.active_tooltip = []TooltipView{}
	}
}

pub struct InteractiveTextState {
	cell arc.Arc[InteractionCell]
}

pub fn new_interactive_state() InteractiveTextState {
	return InteractiveTextState{arc.new(InteractionCell{ state: InteractionData{} })}
}

pub fn (state &InteractiveTextState) clone() InteractiveTextState {
	return InteractiveTextState{state.cell.clone()}
}

pub fn (state &InteractiveTextState) mouse_down_index() ?int {
	core := state.cell.get()
	rlock core.state {
		return core.state.mouse_down
	}
}

pub fn (state &InteractiveTextState) hovered_index() ?int {
	core := state.cell.get()
	rlock core.state {
		return core.state.hovered
	}
}

pub interface ClickListener {
	click(range_index int, mut host InteractionHost)
}

pub interface HoverListener {
	hover(index ?int, event MouseEvent, mut host InteractionHost)
}

pub interface TooltipBuilder {
	build(index int, mut host InteractionHost) ?TooltipView
}

pub interface MouseHandler {
	handle(event MouseEvent, phase DispatchPhase, mut host InteractionHost)
}

pub interface InteractionHost {
	interactive_state(id ElementId) InteractiveTextState
	mouse_position() Point
	current_view() u64
	is_hovered(hitbox Hitbox) bool
mut:
	insert_hitbox(bounds Bounds) Hitbox
	set_cursor_pointing_hand(hitbox Hitbox)
	on_mouse_down(handler MouseHandler)
	on_mouse_up(handler MouseHandler)
	on_mouse_move(handler MouseHandler)
	refresh()
	notify(view u64)
	set_tooltip_on_window(state &InteractiveTextState) ?u64
	register_tooltip(handler TooltipHandlers)
}
