// SPDX-License-Identifier: GPL-3.0-or-later
module blockmap

import modules.text.multibuffer

pub struct Highlight {
pub:
	range    multibuffer.PointRange
	style_id u64
}

@[heap]
pub struct Highlights implements IClone {
pub:
	values []Highlight
}

pub struct WrapLine implements IClone {
pub:
	text string
	info multibuffer.RowInfo
}

// Wrap/fold/tab/inlay maps are separate Rust source modules. Their native host
// supplies the actual projection functions and styled chunks for this snapshot.
// Required projections fail explicitly when the host has not supplied them.
@[heap]
pub struct WrapSnapshot implements IClone {
pub:
	buffer            multibuffer.MultiBufferSnapshot
	lines             []WrapLine
	make_wrap         fn (&WrapSnapshot, multibuffer.Point, multibuffer.Bias) WrapPoint = missing_make_wrap
	to_buffer         fn (&WrapSnapshot, WrapPoint, multibuffer.Bias) multibuffer.Point = missing_to_buffer
	previous_boundary fn (&WrapSnapshot, WrapPoint) int          = missing_previous_boundary
	next_boundary     fn (&WrapSnapshot, WrapPoint) ?int         = missing_next_boundary
	fold_intersection fn (&WrapSnapshot, multibuffer.Point) bool = missing_fold_intersection
	styled_chunks     fn (&WrapSnapshot, RowRange, multibuffer.LanguageAwareStyling, &Highlights) []multibuffer.Chunk = missing_styled_chunks
}

fn missing_make_wrap(_ &WrapSnapshot, _ multibuffer.Point, _ multibuffer.Bias) WrapPoint {
	panic('blockmap: missing wrap-map point projection')
}

fn missing_to_buffer(_ &WrapSnapshot, _ WrapPoint, _ multibuffer.Bias) multibuffer.Point {
	panic('blockmap: missing wrap-map inverse projection')
}

fn missing_previous_boundary(_ &WrapSnapshot, _ WrapPoint) int {
	panic('blockmap: missing wrap-map previous boundary')
}

fn missing_next_boundary(_ &WrapSnapshot, _ WrapPoint) ?int {
	panic('blockmap: missing wrap-map next boundary')
}

fn missing_fold_intersection(_ &WrapSnapshot, _ multibuffer.Point) bool {
	panic('blockmap: missing fold-map intersection adapter')
}

fn missing_styled_chunks(_ &WrapSnapshot, _ RowRange, _ multibuffer.LanguageAwareStyling, _ &Highlights) []multibuffer.Chunk {
	panic('blockmap: missing styled wrap-chunk adapter')
}

pub fn (snapshot &'a WrapSnapshot) buffer_snapshot['a]() &'a multibuffer.MultiBufferSnapshot {
	return &snapshot.buffer
}

pub fn (snapshot &WrapSnapshot) max_point() WrapPoint {
	if snapshot.lines.len == 0 { return WrapPoint{} }
	return WrapPoint{ row: snapshot.lines.len - 1, column: snapshot.lines.last().text.len }
}

pub fn (snapshot &WrapSnapshot) line_len(row int) int {
	if row < 0 || row >= snapshot.lines.len { return 0 }
	return snapshot.lines[row].text.len
}

pub fn (snapshot &WrapSnapshot) make_wrap_point(point multibuffer.Point, bias multibuffer.Bias) WrapPoint {
	return snapshot.make_wrap(snapshot, point, bias)
}

pub fn (snapshot &WrapSnapshot) to_point(point WrapPoint, bias multibuffer.Bias) multibuffer.Point {
	return snapshot.to_buffer(snapshot, point, bias)
}

pub fn (snapshot &WrapSnapshot) prev_row_boundary(point WrapPoint) int {
	return snapshot.previous_boundary(snapshot, point)
}

pub fn (snapshot &WrapSnapshot) next_row_boundary(point WrapPoint) ?int {
	return snapshot.next_boundary(snapshot, point)
}

pub fn (snapshot &WrapSnapshot) intersects_fold(point multibuffer.Point) bool {
	return snapshot.fold_intersection(snapshot, point)
}

pub fn (snapshot &WrapSnapshot) text_summary_for_range(range RowRange) TransformSummary {
	mut summary := TransformSummary{}
	for row in max(0, range.start) .. min(range.end, snapshot.lines.len) {
		length := snapshot.lines[row].text.runes().len
		if length > summary.longest_row_chars {
			summary.longest_row = row - range.start
			summary.longest_row_chars = length
		}
	}
	return summary
}

pub fn (snapshot &WrapSnapshot) clip_point(point WrapPoint, bias multibuffer.Bias) WrapPoint {
	row := min(max(point.row, 0), max(0, snapshot.lines.len - 1))
	mut column := min(max(point.column, 0), snapshot.line_len(row))
	if row < snapshot.lines.len {
		text := &snapshot.lines[row].text
		for column > 0 && column < text.len && ((*text)[column] & 0xc0) == 0x80 {
			column += if bias == .left { -1 } else { 1 }
		}
	}
	return WrapPoint{ row: row, column: column }
}

pub struct CompanionPatch implements IClone {
pub:
	edited_range         multibuffer.PointRange
	source_excerpt_range multibuffer.PointRange
	target_excerpt_range multibuffer.PointRange
	edits                []PointEdit
}

// Patch::edit_for_old_position is an external language::Patch operation. The
// host supplies fully specified edits; unchanged intervals map linearly here.
pub fn (patch &CompanionPatch) edit_for_old_position(point multibuffer.Point) PointEdit {
	mut previous_old := multibuffer.Point{}
	mut previous_new := multibuffer.Point{}
	for edit in patch.edits {
		if point_cmp(point, edit.old.start) < 0 { break }
		if point_cmp(point, edit.old.end) <= 0 { return edit }
		previous_old = edit.old.end
		previous_new = edit.new.end
	}
	mapped := point_add(previous_new, point_sub(point, previous_old))
	return PointEdit{ old: multibuffer.PointRange{ start: point, end: point }, new: multibuffer.PointRange{ start: mapped, end: mapped } }
}

@[heap]
pub struct Companion {
pub:
	context_id         u64
	is_rhs             fn (u64, u64) bool = missing_is_rhs
	convert_to         fn (u64, u64, &multibuffer.MultiBufferSnapshot, &multibuffer.MultiBufferSnapshot, multibuffer.Point) multibuffer.PointRange = missing_companion_point
	convert_from       fn (u64, u64, &multibuffer.MultiBufferSnapshot, &multibuffer.MultiBufferSnapshot, multibuffer.Point) multibuffer.PointRange = missing_companion_point
	convert_rows       fn (u64, u64, &multibuffer.MultiBufferSnapshot, &multibuffer.MultiBufferSnapshot, multibuffer.PointRange) []CompanionPatch  = missing_companion_rows
	counterpart_buffer fn (u64, u64, u64, &multibuffer.MultiBufferSnapshot) ?u64 = missing_counterpart_buffer
pub mut:
	balancing_blocks map[string]u64
}

fn missing_is_rhs(_ u64, _ u64) bool { panic('blockmap: missing companion side adapter') }

fn missing_companion_point(_ u64, _ u64, _ &multibuffer.MultiBufferSnapshot, _ &multibuffer.MultiBufferSnapshot, _ multibuffer.Point) multibuffer.PointRange {
	panic('blockmap: missing companion point conversion')
}

fn missing_companion_rows(_ u64, _ u64, _ &multibuffer.MultiBufferSnapshot, _ &multibuffer.MultiBufferSnapshot, _ multibuffer.PointRange) []CompanionPatch {
	panic('blockmap: missing companion row patch conversion')
}

fn missing_counterpart_buffer(_ u64, _ u64, _ u64, _ &multibuffer.MultiBufferSnapshot) ?u64 {
	panic('blockmap: missing companion diff buffer adapter')
}

pub struct CompanionView['a] {
pub:
	display_map_id          u64
	companion_wrap_snapshot &'a WrapSnapshot
	companion_wrap_edits    &'a []RowEdit
	companion               &'a Companion
}

pub fn companion_view['a](display_map_id u64, snapshot &'a WrapSnapshot, edits &'a []RowEdit, companion &'a Companion) CompanionView['a] {
	return CompanionView['a]{ display_map_id: display_map_id, companion_wrap_snapshot: snapshot, companion_wrap_edits: edits, companion: companion }
}

fn point_cmp(a multibuffer.Point, b multibuffer.Point) int {
	if a.row != b.row { return if a.row < b.row { -1 } else { 1 } }
	return if a.column < b.column {
		-1
	} else if a.column > b.column {
		1
	} else {
		0
	}
}

fn point_min(a multibuffer.Point, b multibuffer.Point) multibuffer.Point {
	return if point_cmp(a, b) < 0 { a } else { b }
}

fn point_add(a multibuffer.Point, b multibuffer.Point) multibuffer.Point {
	return multibuffer.Point{ row: a.row + b.row, column: if b.row == 0 {
		a.column + b.column
	} else {
		b.column
	} }
}

fn point_sub(a multibuffer.Point, b multibuffer.Point) multibuffer.Point {
	return multibuffer.Point{ row: max(0, a.row - b.row), column: if a.row == b.row {
		max(0, a.column - b.column)
	} else {
		a.column
	} }
}

fn row_range_contains(range RowRange, row int) bool { return row >= range.start && row < range.end }

pub fn (block &CustomBlock) start() multibuffer.Anchor { return block.placement.first }

pub fn (block &CustomBlock) end() multibuffer.Anchor {
	return if block.placement.kind == .replace {
		block.placement.last
	} else {
		block.placement.first
	}
}

pub fn (block &CustomBlock) style() BlockStyle { return block.block_style }

pub fn (block &CustomBlock) properties() BlockProperties {
	return BlockProperties{
		placement: block.placement.clone()
		height:    block.height
		style:     block.block_style
		render:    new_renderer(RenderResource{ callback: empty_renderer })
		priority:  block.priority
	}
}

pub fn (block &CustomBlock) render['a, 'b](mut context BlockContext['a, 'b]) !Element {
	slot := block.renderer.get()
	rlock slot.state {
		resource := slot.state.renderer.resource.get()
		return resource.callback(resource.id, mut context.window, mut context.app, RenderInput{
			anchor_x:             context.anchor_x
			max_width:            context.max_width
			margins:              *context.margins
			em_width:             context.em_width
			line_height:          context.line_height
			block_id:             context.block_id
			height:               context.height
			selected:             context.selected
			indent_guide_padding: context.indent_guide_padding
			editor_style:         context.editor_style.clone()
		})
	}
}

pub fn (block &CustomBlock) debug() string {
	return 'Block { id: ${block.id}, placement: ${block.placement}, height: ${block.height}, style: ${block.block_style}, priority: ${block.priority}, .. }'
}

pub fn placement_anchor_cmp(a &BlockPlacement[multibuffer.Anchor], b &BlockPlacement[multibuffer.Anchor], buffer &multibuffer.MultiBufferSnapshot) int {
	start := a.first.cmp(b.first, buffer)
	if start != 0 { return start }
	end := b.end().cmp(*a.end(), buffer)
	if end != 0 { return end }
	return a.tie_break() - b.tie_break()
}

pub fn placement_to_wrap_row(placement &BlockPlacement[multibuffer.Anchor], snapshot &WrapSnapshot) ?BlockPlacement[int] {
	mut start := placement.first.to_point(&snapshot.buffer)
	match placement.kind {
		.above { start.column = 0 }
		.near, .below { start.column = snapshot.buffer.line_len(start.row) }
		.replace {
			mut end := placement.last.to_point(&snapshot.buffer)
			if start == end { return none }
			start.column = 0
			end.column = snapshot.buffer.line_len(end.row)
			return BlockPlacement[int]{ kind: .replace, first: snapshot.make_wrap_point(start, .left).row, last: snapshot.make_wrap_point(end, .left).row }
		}
	}
	return BlockPlacement[int]{ kind: placement.kind, first: snapshot.make_wrap_point(start, .left).row }
}

fn min(a int, b int) int { return if a < b { a } else { b } }

fn max(a int, b int) int { return if a > b { a } else { b } }
