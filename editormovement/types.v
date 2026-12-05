// SPDX-License-Identifier: GPL-3.0-or-later
module editormovement

import encoding.utf8
import sync.arc

pub enum Bias {
	left
	right
}

pub enum Direction {
	next
	prev
}

pub enum FindRange {
	single_line
	multi_line
}

pub struct Point implements Copy {
pub mut:
	row    u32
	column u32
}

pub type DisplayPoint = Point

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct DisplayRange implements Copy {
pub:
	start DisplayPoint
	end   DisplayPoint
}

pub struct ByteRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct BracketPair implements Copy {
pub:
	left  ByteRange
	right ByteRange
}

pub struct Anchor implements Copy {
pub:
	buffer_id  u64
	excerpt_id u64
	offset     u64
}

pub struct ExcerptRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub enum GoalKind {
	none
	horizontal_position
	wrapped_horizontal_position
	horizontal_range
}

pub struct SelectionGoal implements Copy {
pub:
	kind        GoalKind
	x           f32
	wrapped_row u32
	range_start f32
	range_end   f32
}

pub enum CharKind {
	whitespace
	word
	punctuation
}

// Native owners retain complete foreign values instead of substituting IDs.
pub interface NativeResource {
	identity() u64
mut:
	drop()
}

struct NativeBox {
	value NativeResource
}

pub struct NativeOwner implements Owned, IClone, Drop {
	owner arc.Arc[NativeBox] @[required]
}

pub fn native_owner(value NativeResource) NativeOwner {
	return NativeOwner{ owner: arc.new(NativeBox{ value: value }) }
}

pub fn (value &NativeOwner) clone() NativeOwner { return NativeOwner{ owner: value.owner.clone() } }

pub fn (value &NativeOwner) identity() u64 { return value.owner.get().value.identity() }

pub fn (value &NativeOwner) strong_count() u64 { return value.owner.strong_count() }

pub fn (mut value NativeOwner) drop() { value.owner.drop() }

// Rust Rc<WindowTextSystem> and SharedScrollAnchor use shared Arc owners;
// native layout calls still run on their original UI thread.
pub struct TextLayoutDetails implements Owned, IClone {
pub:
	text_system            NativeOwner @[required]
	editor_style           NativeOwner @[required]
	rem_size               f32
	scroll_anchor          NativeOwner @[required]
	visible_rows           ?f64
	vertical_scroll_margin NativeOwner @[required]
}

pub interface ClassifierApi {
	kind(ch rune) CharKind
	is_whitespace(ch rune) bool
	is_punctuation(ch rune) bool
	is_word(ch rune) bool
mut:
	drop()
}

struct ClassifierBox {
	api ClassifierApi
}

pub struct CharClassifier implements Owned, IClone, Drop {
	owner arc.Arc[ClassifierBox] @[required]
}

pub fn char_classifier(api ClassifierApi) CharClassifier {
	return CharClassifier{ owner: arc.new(ClassifierBox{ api: api }) }
}

pub fn (value &CharClassifier) clone() CharClassifier {
	return CharClassifier{ owner: value.owner.clone() }
}

pub fn (mut value CharClassifier) drop() { value.owner.drop() }

pub fn (value &CharClassifier) kind(ch rune) CharKind { return value.owner.get().api.kind(ch) }

pub fn (value &CharClassifier) is_whitespace(ch rune) bool {
	return value.owner.get().api.is_whitespace(ch)
}

pub fn (value &CharClassifier) is_punctuation(ch rune) bool {
	return value.owner.get().api.is_punctuation(ch)
}

pub fn (value &CharClassifier) is_word(ch rune) bool { return value.owner.get().api.is_word(ch) }

// Required imports from MultiBufferSnapshot and language metadata. All native
// projections must describe the same immutable UTF-8 text passed to the owner.
pub interface BufferApi {
	point_to_offset(point Point) u64
	offset_to_point(offset u64) Point
	max_row() u32
	line_len(row u32) u32
	indent_size(row u32) u32
	is_line_blank(row u32) bool
	char_classifier_at(point Point) CharClassifier
	scope_override(point Point) ?string
	bracket_ranges(range ByteRange) []BracketPair
	excerpt_containing(range PointRange) ?ExcerptRange
	excerpt_before(anchor Anchor) ?ExcerptRange
mut:
	drop()
}

struct BufferData {
	api  BufferApi
	text string
}

pub struct BufferSnapshot implements Owned, IClone, Drop {
	owner arc.Arc[BufferData] @[required]
}

pub fn buffer_snapshot(text string, api BufferApi) !BufferSnapshot {
	if !utf8.validate_str(text) { return error('buffer snapshots require valid UTF-8') }
	return BufferSnapshot{ owner: arc.new(BufferData{ api: api, text: text }) }
}

pub fn (value &BufferSnapshot) clone() BufferSnapshot {
	return BufferSnapshot{ owner: value.owner.clone() }
}

pub fn (mut value BufferSnapshot) drop() { value.owner.drop() }

pub fn (value &'a BufferSnapshot) text['a]() &'a string { return &value.owner.get().text }

pub fn (value &BufferSnapshot) strong_count() u64 { return value.owner.strong_count() }

// DisplayMap performs folding, soft wrapping, inlay/block clipping and native
// text layout. Its methods are imported; all movement decisions stay local.
pub interface DisplayApi {
	line_len(row u32) u32
	max_point() DisplayPoint
	clip_point(point DisplayPoint, bias Bias) DisplayPoint
	display_point_to_fold_column(point DisplayPoint, bias Bias) u32
	to_point(point DisplayPoint) Point
	display_point_to_point(point DisplayPoint, bias Bias) Point
	to_display_point(point Point) DisplayPoint
	point_to_display_point(point Point, bias Bias) DisplayPoint
	prev_line_boundary(point Point) DisplayPoint
	next_line_boundary(point Point) DisplayPoint
	x_for_display_point(point DisplayPoint, details &TextLayoutDetails) f32
	display_column_for_x(row u32, x f32, details &TextLayoutDetails) u32
	anchor_in_excerpt(anchor Anchor) ?Anchor
	anchor_to_display_point(anchor Anchor) DisplayPoint
mut:
	drop()
}

struct DisplayData {
	api DisplayApi
}

pub struct DisplaySnapshot implements Owned, IClone, Drop {
	buffer BufferSnapshot       @[required]
	owner  arc.Arc[DisplayData] @[required]
}

pub fn display_snapshot(buffer BufferSnapshot, api DisplayApi) DisplaySnapshot {
	return DisplaySnapshot{ buffer: buffer, owner: arc.new(DisplayData{ api: api }) }
}

pub fn (value &DisplaySnapshot) clone() DisplaySnapshot {
	return DisplaySnapshot{ buffer: value.buffer.clone(), owner: value.owner.clone() }
}

pub fn (mut value DisplaySnapshot) drop() {
	value.buffer.drop()
	value.owner.drop()
}

pub fn (value &'a DisplaySnapshot) buffer_snapshot['a]() &'a BufferSnapshot { return &value.buffer }

pub fn (value &DisplaySnapshot) to_offset(point DisplayPoint, bias Bias) u64 {
	return value.buffer.owner.get().api.point_to_offset(value.owner.get().api.display_point_to_point(point, bias))
}

pub fn (value &DisplaySnapshot) offset_to_display(offset u64) DisplayPoint {
	return value.owner.get().api.to_display_point(value.buffer.owner.get().api.offset_to_point(offset))
}

pub fn point_less(a Point, b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

pub fn point_greater(a Point, b Point) bool { return point_less(b, a) }

pub struct Character implements Copy {
pub:
	ch    rune
	range ByteRange
}

pub struct CharIterator['a] {
	text     &'a string
	reversed bool
mut:
	offset u64
}

fn buffer_chars['a](buffer &'a BufferSnapshot, offset u64, reversed bool) CharIterator['a] {
	assert offset <= u64(buffer.owner.get().text.len)
	return CharIterator['a]{ text: buffer.text(), offset: offset, reversed: reversed }
}

pub fn (mut iter CharIterator['a]) next['a]() ?Character {
	text := iter.text
	if iter.reversed {
		if iter.offset == 0 { return none }
		end := iter.offset
		mut start := end - 1
		for start > 0 && (*text)[int(start)] & 0xc0 == 0x80 { start-- }
		ch, _ := utf8.decode_rune_at(*text, int(start))
		iter.offset = start
		return Character{ ch: ch, range: ByteRange{start, end} }
	}
	if iter.offset >= u64(text.len) { return none }
	start := iter.offset
	ch, size := utf8.decode_rune_at(*text, int(start))
	iter.offset += u64(size)
	return Character{ ch: ch, range: ByteRange{start, iter.offset} }
}

pub fn chars_after['a](display &'a DisplaySnapshot, offset u64) CharIterator['a] {
	return buffer_chars(&display.buffer, offset, false)
}

pub fn chars_before['a](display &'a DisplaySnapshot, offset u64) CharIterator['a] {
	return buffer_chars(&display.buffer, offset, true)
}
