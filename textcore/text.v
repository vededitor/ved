// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/text/src/text.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module textcore

// The Rope sibling is a shared UTF-8 string adapter. Coordinate arithmetic and
// all text.rs decisions remain here; the adapter can later use a persistent rope.
pub fn default_line_ending() LineEnding {
	$if windows { return .windows }
	return .unix
}
pub fn (e LineEnding) as_str() string { return if e == .unix { '\n' } else { '\r\n' } }
pub fn (e LineEnding) label() string { return if e == .unix { 'LF' } else { 'CRLF' } }
pub fn detect_line_ending(text &string) LineEnding {
	mut end := min(text.len, 1000)
	for end > 0 && end < text.len && (text[end] & 0xc0) == 0x80 { end-- }
	for i in 0 .. end {
		if text[i] == 10 { return if i > 0 && text[i - 1] == 13 { .windows } else { .unix } }
	}
	return default_line_ending()
}
pub fn normalize_line_endings(mut text string) {
	if !text.contains('\r') { return }
	text = text.replace('\r\n', '\n').replace('\r', '\n')
}
pub fn normalize_arc(text SharedText) SharedText {
	if !text.as_str().contains('\r') { return text }
	mut owned := text.text()
	normalize_line_endings(mut owned)
	return shared_text(owned)
}
pub fn normalize_cow(text string) string {
	if !text.contains('\r') { return text }
	mut owned := text
	normalize_line_endings(mut owned)
	return owned
}
// Detection intentionally uses the first newline, as the source does. Mixed
// endings are not normalized when that first newline already has this style.
pub fn (ending LineEnding) apply(text string) string {
	if detect_line_ending(&text) == ending { return text }
	if ending == .windows { return text.replace('\n', '\r\n') }
	return normalize_cow(text)
}
pub struct LineEndingChunks['a] {
	text &'a string
	ending LineEnding
mut:
	offset int
	pending_ending bool
}
pub fn chunks_with_line_ending['a](text &'a Rope, ending LineEnding) LineEndingChunks['a] {
	return LineEndingChunks['a]{text:text.as_str(),ending:ending}
}
pub fn (mut chunks LineEndingChunks['a]) next['a]() ?string {
	if chunks.pending_ending { chunks.pending_ending=false;return chunks.ending.as_str() }
	if chunks.offset>=chunks.text.len { return none }
	mut end:=chunks.offset
	for end<chunks.text.len && chunks.text[end]!=10 { end++ }
	value:=chunks.text[chunks.offset..end]
	chunks.pending_ending=end<chunks.text.len
	chunks.offset=if chunks.pending_ending { end+1 } else { end }
	return value
}
pub fn utf8_boundary(text &string, offset int) bool {
	return offset >= 0 && offset <= text.len && (offset == text.len || (text[offset] & 0xc0) != 0x80)
}
pub fn clip_utf8(text &string, offset int, bias Bias) int {
	mut result := max(0, min(offset, text.len))
	for !utf8_boundary(text, result) {
		if bias == .left { result-- } else { result++ }
	}
	return result
}
pub fn summarize(text &string) TextSummary {
	mut summary := TextSummary{}
	for ch in text.runes() {
		bytes := ch.length_in_bytes()
		units := if ch > 0xffff { 2 } else { 1 }
		summary.bytes += bytes
		summary.utf16 += units
		if ch == 10 {
			summary.point.row++
			summary.point.column = 0
			summary.point_utf16.row++
			summary.point_utf16.column = 0
		} else {
			summary.point.column += u32(bytes)
			summary.point_utf16.column += u32(units)
		}
	}
	return summary
}
fn row_start(text &string, row u32) int {
	mut current := u32(0)
	if row == 0 { return 0 }
	for i in 0 .. text.len {
		if text[i] == 10 {
			current++
			if current == row { return i + 1 }
		}
	}
	return text.len
}
fn row_end(text &string, start int) int {
	for i in start .. text.len { if text[i] == 10 { return i } }
	return text.len
}
fn utf16_to_byte(text &string, units int, bias Bias) int {
	mut count := 0
	mut offset := 0
	for ch in text.runes() {
		if count >= units { break }
		width := if ch > 0xffff { 2 } else { 1 }
		if count + width > units && bias == .left { break }
		count += width
		offset += ch.length_in_bytes()
	}
	return offset
}
// The rope's raw UTF-16 offset conversion represents the middle of a
// surrogate pair by the second byte of its four-byte UTF-8 encoding. Clipping
// is a separate operation; raw byte/point conversions must not silently clip.
fn byte_to_utf16(text &string,offset int) int {
	mut units:=0
	end:=max(0,min(offset,text.len))
	for i in 0 .. end {
		if (text[i]&0xc0)!=0x80 { units++ }
		if i>0 && text[i-1]>=0xf0 { units++ }
	}
	return units
}
fn utf16_to_raw_byte(text &string,target int) int {
	if target<=0 { return 0 }
	mut units:=0
	mut bytes:=0
	for ch in text.runes() {
		width:=if ch>0xffff { 2 } else { 1 }
		if width==2 && target==units+1 { return bytes+1 }
		units+=width
		bytes+=ch.length_in_bytes()
		if units>=target { return bytes }
	}
	return text.len
}
fn unicode_whitespace(ch rune) bool {
	return ch == 9 || ch == 10 || ch == 11 || ch == 12 || ch == 13 || ch == 32 ||
		ch == 0x85 || ch == 0xa0 || ch == 0x1680 || (ch >= 0x2000 && ch <= 0x200a) ||
		ch == 0x2028 || ch == 0x2029 || ch == 0x202f || ch == 0x205f || ch == 0x3000
}
fn unicode_lower(text &string) string {
	mut chars := []rune{}
	for ch in text.runes() {
		// Unicode's full lowercase mapping for dotted capital I expands.
		if ch == 0x130 { chars << rune(0x69); chars << rune(0x307) }
		else { chars << ch.to_lower() }
	}
	return chars.string()
}

pub struct LineIndent implements Copy {
pub:
	tabs u32
	spaces u32
	line_blank bool
}
pub fn line_indent(text &string) LineIndent { return line_indent_from_iter(text.runes()) }
pub fn line_indent_from_iter(chars []rune) LineIndent {
	mut tabs := u32(0)
	mut spaces := u32(0)
	mut blank := true
	for ch in chars {
		if ch == 9 { tabs++ } else if ch == 32 { spaces++ }
		else { if ch != 10 { blank = false }; break }
	}
	return LineIndent{tabs:tabs,spaces:spaces,line_blank:blank}
}
pub fn indent_spaces(n u32) LineIndent { return LineIndent{spaces:n,line_blank:true} }
pub fn indent_tabs(n u32) LineIndent { return LineIndent{tabs:n,line_blank:true} }
pub fn (i LineIndent) is_line_empty() bool { return i.tabs == 0 && i.spaces == 0 && i.line_blank }
pub fn (i LineIndent) is_line_blank() bool { return i.line_blank }
pub fn (i LineIndent) raw_len() u32 { return i.tabs + i.spaces }
pub fn (i LineIndent) len(tab_size u32) u32 { return i.tabs * tab_size + i.spaces }
pub struct RowIndent implements Copy {
pub:
	row u32
	indent LineIndent
}

// Unlike an owned snapshot, this cursor cannot outlive the original UTF-8 data.
pub struct TextView['a] {
	data &'a string
mut:
	start int
	end int
	reversed bool
}
pub fn (view &TextView['a]) remaining['a]() int { return view.end - view.start }
pub fn (mut view TextView['a]) next['a]() ?rune {
	if view.start >= view.end { return none }
	if view.reversed {
		mut start := view.end - 1
		for start > view.start && (view.data[start] & 0xc0) == 0x80 { start-- }
		part := view.data[start .. view.end]
		ch := part.runes()[0]
		view.end = start
		return ch
	}
	mut end := view.start + 1
	for end < view.end && (view.data[end] & 0xc0) == 0x80 { end++ }
	part := view.data[view.start .. end]
	ch := part.runes()[0]
	view.start = end
	return ch
}
pub fn (mut view TextView['a]) next_byte['a]() ?u8 {
	if view.start >= view.end { return none }
	if view.reversed { view.end--; return view.data[view.end] }
	value := view.data[view.start]
	view.start++
	return value
}
pub fn (mut view TextView['a]) next_chunk['a]() ?string {
	if view.start >= view.end { return none }
	value := view.data[view.start .. view.end]
	view.start = view.end
	return value
}
pub fn (mut view TextView['a]) next_line['a]() bool {
	for view.start < view.end {
		value := view.data[view.start]
		view.start++
		if value == 10 { return view.start < view.end }
	}
	return false
}
pub fn line_indent_from_chunks['a](mut chunks TextView['a]) LineIndent {
	// The source peeks without consuming the first non-indentation chunk.
	part := chunks.data[chunks.start .. chunks.end]
	indent := line_indent(&part)
	if int(indent.raw_len()) == part.len { chunks.start = chunks.end }
	return indent
}

pub fn (s &BufferSnapshot) as_rope() &Rope { return &s.visible }
pub fn (s &BufferSnapshot) remote_id() BufferId { return s.remote }
pub fn (s &BufferSnapshot) replica_id() u16 { return s.replica }
pub fn (s &BufferSnapshot) row_count() u32 { return s.max_point().row + 1 }
pub fn (s &BufferSnapshot) len() int { return s.visible.len() }
pub fn (s &BufferSnapshot) is_empty() bool { return s.len() == 0 }
pub fn (s &BufferSnapshot) text() string { return s.visible.text() }
pub fn (s &BufferSnapshot) text_with_line_endings() string {
	raw := s.text()
	return if s.line_ending == .unix { raw } else { raw.replace('\n','\r\n') }
}
pub fn (s &BufferSnapshot) get_line_ending() LineEnding { return s.line_ending }
pub fn (s &BufferSnapshot) deleted_text() string { return s.deleted.text() }
pub fn (s &BufferSnapshot) text_summary() TextSummary { return summarize(s.visible.as_str()) }
pub fn (s &BufferSnapshot) max_point() Point { return s.text_summary().point }
pub fn (s &BufferSnapshot) max_point_utf16() PointUtf16 { return s.text_summary().point_utf16 }
pub fn (s &BufferSnapshot) get_version() &Global { return &s.version }

pub fn (s &BufferSnapshot) clip_offset(offset int, bias Bias) int { return clip_utf8(s.visible.as_str(),offset,bias) }
pub fn (s &BufferSnapshot) offset_to_point(offset int) Point {
	raw:=s.visible.as_str()
	end:=max(0,min(offset,raw.len))
	mut row:=u32(0)
	mut start:=0
	for i in 0 .. end { if raw[i]==10 { row++;start=i+1 } }
	return Point{row,u32(end-start)}
}
pub fn (s &BufferSnapshot) offset_to_point_utf16(offset int) PointUtf16 {
	raw:=s.visible.as_str()
	point:=s.offset_to_point(offset)
	start:=row_start(raw,point.row)
	part:=raw[start..]
	return PointUtf16{point.row,u32(byte_to_utf16(&part,int(point.column)))}
}
pub fn (s &BufferSnapshot) offset_to_offset_utf16(offset int) OffsetUtf16 {
	return OffsetUtf16{byte_to_utf16(s.visible.as_str(),offset)}
}
pub fn (s &BufferSnapshot) offset_utf16_to_offset(offset OffsetUtf16) int {
	return utf16_to_raw_byte(s.visible.as_str(),offset.value)
}
pub fn (s &BufferSnapshot) point_to_offset(point Point) int {
	raw := s.visible.as_str()
	start := row_start(raw,point.row)
	end := row_end(raw,start)
	return min(end,start+int(point.column))
}
pub fn (s &BufferSnapshot) point_utf16_to_offset(point PointUtf16) int {
	raw := s.visible.as_str()
	start := row_start(raw,point.row)
	end := row_end(raw,start)
	part := raw[start..end]
	return start + utf16_to_byte(&part,int(point.column),.left)
}
pub fn (s &BufferSnapshot) unclipped_point_utf16_to_offset(point PointUtf16) int { return s.point_utf16_to_offset(point) }
pub fn (s &BufferSnapshot) unclipped_point_utf16_to_point(point PointUtf16) Point { return s.offset_to_point(s.point_utf16_to_offset(point)) }
pub fn (s &BufferSnapshot) point_to_offset_utf16(point Point) OffsetUtf16 { return s.offset_to_offset_utf16(s.point_to_offset(point)) }
pub fn (s &BufferSnapshot) point_utf16_to_offset_utf16(point PointUtf16) OffsetUtf16 { return s.offset_to_offset_utf16(s.point_utf16_to_offset(point)) }
pub fn (s &BufferSnapshot) point_to_point_utf16(point Point) PointUtf16 { return s.offset_to_point_utf16(s.point_to_offset(point)) }
pub fn (s &BufferSnapshot) point_utf16_to_point(point PointUtf16) Point { return s.offset_to_point(s.point_utf16_to_offset(point)) }
pub fn (s &BufferSnapshot) clip_point(point Point,bias Bias) Point {
	raw:=s.visible.as_str()
	start:=row_start(raw,point.row)
	end:=row_end(raw,start)
	line:=raw[start..end]
	column:=min(int(point.column),line.len)
	mut boundary:=0
	for cluster in line.graphemes() {
		next:=boundary+cluster.len
		if column==boundary { return s.offset_to_point(start+boundary) }
		if column<next {
			return s.offset_to_point(start+if bias==.left { boundary } else { next })
		}
		boundary=next
	}
	return s.offset_to_point(end)
}
pub fn (s &BufferSnapshot) clip_offset_utf16(offset OffsetUtf16,bias Bias) OffsetUtf16 {
	return s.offset_to_offset_utf16(utf16_to_byte(s.visible.as_str(),offset.value,bias))
}
pub fn (s &BufferSnapshot) clip_point_utf16(point PointUtf16,bias Bias) PointUtf16 {
	raw := s.visible.as_str()
	start := row_start(raw,point.row)
	end := row_end(raw,start)
	part := raw[start..end]
	return s.offset_to_point_utf16(start+utf16_to_byte(&part,int(point.column),bias))
}
pub fn (s &BufferSnapshot) to_next_offset(offset int) int { return s.clip_offset(offset+1,.right) }
pub fn (s &BufferSnapshot) to_previous_offset(offset int) int { return s.clip_offset(max(0,offset-1),.left) }
pub fn (s &BufferSnapshot) line_len(row u32) u32 {
	raw := s.visible.as_str()
	start := row_start(raw,row)
	return u32(row_end(raw,start)-start)
}
pub fn (s &BufferSnapshot) point_from_external_input(row u32, characters u32) Point {
	clipped_row := min(row,s.max_point().row)
	raw := s.visible.as_str()
	start := row_start(raw,clipped_row)
	end := row_end(raw,start)
	part := raw[start..end]
	mut column := u32(0)
	mut count := u32(0)
	for ch in part.runes() { if count == characters { break }; column += u32(ch.length_in_bytes()); count++ }
	return Point{clipped_row,column}
}
pub fn (s &BufferSnapshot) line_indent_for_row(row u32) LineIndent {
	raw := s.visible.as_str()
	start := row_start(raw,row)
	part := raw[start..]
	return line_indent(&part)
}
pub fn (s &BufferSnapshot) is_line_blank(row u32) bool {
	raw := s.visible.as_str()
	start := row_start(raw,row)
	end := row_end(raw,start)
	part := raw[start..end]
	for ch in part.runes() { if !unicode_whitespace(ch) { return false } }
	return true
}
pub fn (s &BufferSnapshot) line_indents_in_row_range(rows Range) []RowIndent {
	mut result := []RowIndent{}
	last := min(rows.end,int(s.max_point().row))
	if rows.start > last { return result }
	for row in rows.start .. last+1 { result << RowIndent{row:u32(row),indent:s.line_indent_for_row(u32(row))} }
	return result
}
pub fn (s &BufferSnapshot) reversed_line_indents_in_row_range(rows Range) []RowIndent {
	mut result := []RowIndent{}
	mut row := if rows.end > rows.start { rows.end-1 } else { rows.start }
	row = min(row,int(s.max_point().row))
	for row >= rows.start {
		result << RowIndent{row:u32(row),indent:s.line_indent_for_row(u32(row))}
		row--
	}
	return result
}
pub fn (s &BufferSnapshot) text_summary_for_range(range Range) TextSummary {
	raw := s.visible.as_str()
	start := s.clip_offset(range.start,.left)
	end := s.clip_offset(max(range.end,start),.left)
	part := raw[start..end]
	return summarize(&part)
}
pub fn (s &BufferSnapshot) contains_str_at(position int, needle &string) bool {
	if position != s.clip_offset(position,.left) || position+needle.len > s.len() { return false }
	raw := s.visible.as_str()
	return raw[position..position+needle.len] == *needle
}
pub fn (s &BufferSnapshot) common_prefix_at(position int,needle &string) Range {
	offset := s.clip_offset(position,.left)
	raw := s.visible.as_str()
	mut common := 0
	for n in 0 .. min(offset,needle.len)+1 {
		if !utf8_boundary(needle,n) || !utf8_boundary(raw,offset-n) { continue }
		left := raw[offset-n..offset]
		right := needle[..n]
		if unicode_lower(&left) == unicode_lower(&right) { common = n }
	}
	return Range{offset-common,offset}
}
pub fn (s &'a BufferSnapshot) text_for_range['a](range Range) TextView['a] {
	return TextView['a]{data:s.visible.as_str(),start:s.clip_offset(range.start,.left),end:s.clip_offset(range.end,.left)}
}
pub fn (s &'a BufferSnapshot) chars['a]() TextView['a] { return s.text_for_range(Range{0,s.len()}) }
pub fn (s &'a BufferSnapshot) chars_for_range['a](range Range) TextView['a] { return s.text_for_range(range) }
pub fn (s &'a BufferSnapshot) chars_at['a](offset int) TextView['a] { return s.text_for_range(Range{offset,s.len()}) }
pub fn (s &'a BufferSnapshot) reversed_chars_for_range['a](range Range) TextView['a] {
	return TextView['a]{data:s.visible.as_str(),start:s.clip_offset(range.start,.left),end:s.clip_offset(range.end,.left),reversed:true}
}
pub fn (s &'a BufferSnapshot) reversed_chars_at['a](offset int) TextView['a] { return s.reversed_chars_for_range(Range{0,offset}) }
pub fn (s &'a BufferSnapshot) reversed_chunks_in_range['a](range Range) TextView['a] { return s.reversed_chars_for_range(range) }
pub fn (s &'a BufferSnapshot) bytes_in_range['a](range Range) TextView['a] { return s.text_for_range(range) }
pub fn (s &'a BufferSnapshot) reversed_bytes_in_range['a](range Range) TextView['a] { return s.reversed_chars_for_range(range) }

// These explicit variants replace the Rust conversion traits' blanket impls.
pub enum PositionKind { offset point point_utf16 offset_utf16 anchor }
pub struct Position implements Copy {
pub:
	kind PositionKind
	offset int
	point Point
	point_utf16 PointUtf16
	anchor Anchor
}
pub fn (p Position) to_offset(s &BufferSnapshot) int {
	return match p.kind {
		.offset { s.clip_offset(p.offset,.left) }
		.point { s.point_to_offset(p.point) }
		.point_utf16 { s.point_utf16_to_offset(p.point_utf16) }
		.offset_utf16 { s.offset_utf16_to_offset(OffsetUtf16{p.offset}) }
		.anchor { s.offset_for_anchor(p.anchor) }
	}
}
pub fn (p Position) to_next_offset(s &BufferSnapshot) int { return s.to_next_offset(p.to_offset(s)) }
pub fn (p Position) to_previous_offset(s &BufferSnapshot) int { return s.to_previous_offset(p.to_offset(s)) }
pub fn (p Position) to_point(s &BufferSnapshot) Point { return if p.kind == .point { p.point } else { s.offset_to_point(p.to_offset(s)) } }
pub fn (p Position) to_point_utf16(s &BufferSnapshot) PointUtf16 { return if p.kind == .point_utf16 { p.point_utf16 } else { s.offset_to_point_utf16(p.to_offset(s)) } }
pub fn (p Position) to_offset_utf16(s &BufferSnapshot) OffsetUtf16 { return if p.kind == .offset_utf16 { OffsetUtf16{p.offset} } else { s.offset_to_offset_utf16(p.to_offset(s)) } }
pub fn position_from_anchor(anchor Anchor) Position { return Position{kind:.anchor,anchor:anchor} }
