// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

import sync.arc
import strings
import net.urllib
import x.json2
import encoding.utf8

fn no_release(_ u64) {}
// The scalar native lease has its own destructor. Payload aggregates retain
// compiler-generated cleanup for every nested owning field.
struct NativeRegistration implements Owned, Drop {
	id u64
	release fn (u64) = no_release
}
@[markused]
fn (mut registration NativeRegistration) drop() { if registration.id != 0 { registration.release(registration.id) } }
pub fn new_buffer(snapshot Snapshot, native_id u64, release fn (u64)) !BufferHandle {
	$if !ownership ? { $compile_error('lspcommand requires V -ownership') }
	registration := NativeRegistration{id: native_id, release: release}
	if snapshot.id == 0 { return error('invalid buffer id') }
	return BufferHandle{owner: arc.new(BufferData{snapshot: snapshot, registration: registration})}
}
@[markused]
pub fn (mut buffer BufferHandle) drop() { buffer.owner.drop() }
pub fn (buffer &BufferHandle) clone() BufferHandle { return BufferHandle{owner: buffer.owner.clone()} }
fn (buffer &'a BufferHandle) snapshot['a]() &'a Snapshot { return &buffer.owner.get().snapshot }
pub fn (buffer &'a BufferHandle) view['a]() BufferView['a] { return BufferView['a]{owner: buffer, snapshot: buffer.snapshot()} }
pub fn (buffer &BufferHandle) id() u64 { return buffer.snapshot().id }

pub fn (a Point) less(b Point) bool { return a.row < b.row || (a.row == b.row && a.column < b.column) }
pub fn (a Point) less_equal(b Point) bool { return a == b || a.less(b) }
pub fn (range PointRange) is_empty() bool { return range.start == range.end }
pub fn (v &Version) observes(other &Version) bool {
	for required in other.entries {
		mut found := required.timestamp == 0
		for present in v.entries { if present.replica_id == required.replica_id && present.timestamp >= required.timestamp { found = true; break } }
		if !found { return false }
	}
	return true
}
pub fn (mut v Version) join(other &Version) {
	for required in other.entries {
		mut index := -1
		for i, present in v.entries { if present.replica_id == required.replica_id { index = i; break } }
		if index < 0 { v.entries << required } else if v.entries[index].timestamp < required.timestamp { v.entries[index] = required }
	}
}
pub fn (snapshot &Snapshot) max_point() Point { return snapshot.point_at_offset(snapshot.text.len) }
// UTF-16 positions are clipped without splitting a UTF-8 scalar or surrogate pair.
pub fn (snapshot &Snapshot) offset_for_point(point Point, bias Bias) int {
	mut row := u32(0)
	mut col := u32(0)
	mut offset := 0
	for scalar in snapshot.text.runes() {
		if row == point.row {
			if col >= point.column || scalar == `\n` { return offset }
			units := if scalar > 0xffff { u32(2) } else { u32(1) }
			if col + units > point.column { return if bias == .left { offset } else { offset + scalar.str().len } }
			col += units
		} else if scalar == `\n` { row++; col = 0 }
		offset += scalar.str().len
	}
	return snapshot.text.len
}
pub fn (snapshot &Snapshot) point_at_offset(raw_offset int) Point {
	limit := if raw_offset < 0 { 0 } else if raw_offset > snapshot.text.len { snapshot.text.len } else { raw_offset }
	mut offset := 0
	mut row := u32(0)
	mut col := u32(0)
	for scalar in snapshot.text.runes() {
		width := scalar.str().len
		if offset + width > limit { break }
		offset += width
		if scalar == `\n` { row++; col = 0 } else { col += if scalar > 0xffff { u32(2) } else { u32(1) } }
	}
	return Point{row: row, column: col}
}
pub fn (snapshot &Snapshot) clip_point(point Point, bias Bias) Point { return snapshot.point_at_offset(snapshot.offset_for_point(point, bias)) }
pub fn (snapshot &Snapshot) anchor_at_offset(offset int, bias Bias) Anchor {
	clipped := snapshot.offset_for_point(snapshot.point_at_offset(offset), .left)
	return Anchor{buffer_id: snapshot.id, generation: snapshot.generation, offset: u64(clipped), bias: bias}
}
pub fn (snapshot &Snapshot) anchor_before(point Point) Anchor { return snapshot.anchor_at_offset(snapshot.offset_for_point(point, .left), .left) }
pub fn (snapshot &Snapshot) anchor_after(point Point) Anchor { return snapshot.anchor_at_offset(snapshot.offset_for_point(point, .left), .right) }
pub fn (snapshot &Snapshot) anchor_offset(anchor Anchor) !int { return snapshot.anchor_resolver(snapshot, anchor) }
pub fn (snapshot &Snapshot) anchor_point(anchor Anchor) !Point { return snapshot.point_at_offset(snapshot.anchor_offset(anchor)!) }
pub fn (snapshot &Snapshot) can_resolve(anchor Anchor) bool { return snapshot.anchor_validity(snapshot, anchor) }
fn resolve_snapshot_anchor(snapshot &Snapshot, anchor Anchor) !int {
	if anchor.buffer_id != snapshot.id || anchor.generation != snapshot.generation || anchor.offset > u64(snapshot.text.len) {
		return error('missing native anchor resolver for this buffer version')
	}
	return int(anchor.offset)
}
fn snapshot_anchor_validity(snapshot &Snapshot, anchor Anchor) bool { return anchor.buffer_id == snapshot.id && anchor.generation == snapshot.generation && anchor.offset <= u64(snapshot.text.len) }
fn missing_word_classifier(_ &Snapshot, _ rune, _ bool) bool { panic('missing adapter: language char classifier') }
fn missing_surrounding_word(_ &Snapshot, _ int, _ bool) !(ByteRange, bool) { return error('missing adapter: language surrounding_word') }

// Explicit fixture/plain-text adapter; native language integrations supply their
// own syntax-aware classifier instead of silently selecting this policy.
pub fn plain_word_classifier(_ &Snapshot, scalar rune, _ bool) bool {
	return scalar == `_` || (scalar >= `a` && scalar <= `z`) || (scalar >= `A` && scalar <= `Z`) || (scalar >= `0` && scalar <= `9`) || scalar > 127
}
pub fn plain_surrounding_word(snapshot &Snapshot, offset int, completion bool) !(ByteRange, bool) {
	mut starts := []int{}
	mut widths := []int{}
	mut words := []bool{}
	mut total := 0
	for scalar in snapshot.text.runes() { starts << total; widths << scalar.str().len; words << snapshot.word_classifier(snapshot, scalar, completion); total += scalar.str().len }
	mut index := starts.len
	for i, start in starts { if start >= offset { index = i; break } }
	mut seed := -1
	if index > 0 && words[index - 1] { seed = index - 1 } else if index < words.len && words[index] { seed = index }
	if seed < 0 { return ByteRange{start: offset, end: offset}, false }
	mut first := seed
	mut last := seed
	for first > 0 && words[first - 1] { first-- }
	for last + 1 < words.len && words[last + 1] { last++ }
	return ByteRange{start: starts[first], end: starts[last] + widths[last]}, true
}
pub fn anchor_range_from_lsp(range PointRange, snapshot &Snapshot) AnchorRange {
	start := snapshot.clip_point(range.start, .left)
	end := snapshot.clip_point(range.end, .left)
	return AnchorRange{start: snapshot.anchor_after(start), end: snapshot.anchor_before(end)}
}
pub fn range_to_points(range AnchorRange, snapshot &Snapshot) !PointRange { return PointRange{start: snapshot.anchor_point(range.start)!, end: snapshot.anchor_point(range.end)!} }
// Match exact kinds or a descendant separated by a dot.
pub fn code_action_kind_matches(requested &string, actual &string) bool { return *actual == *requested || (actual.starts_with(*requested) && actual.len > requested.len && (*actual)[requested.len] == `.`) }
pub fn lsp_formatting_options(settings &FormattingSettings) FormattingOptions {
	return FormattingOptions{tab_size: settings.tab_size, insert_spaces: !settings.hard_tabs, trim_trailing_whitespace: settings.remove_trailing_whitespace_on_save, trim_final_newlines: settings.ensure_final_newline_on_save, insert_final_newline: settings.ensure_final_newline_on_save}
}
pub fn file_path_to_lsp_url(path &string) !string {
	if !path.starts_with('/') { return error('Invalid file path provided to LSP request: ${path}') }
	mut result := strings.new_builder(path.len + 12)
	result.write_string('file://')
	for byte in path.bytes() {
		if (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) || (byte >= `0` && byte <= `9`) || byte in [`/`, `-`, `_`, `.`, `~`, `:`, `@`, `!`, `$`, `&`, `'`, `(`, `)`, `*`, `+`, `,`, `;`, `=`] {
			result.write_u8(byte)
		} else { result.write_string('%${byte:02X}') }
	}
	return result.str()
}
pub fn validate_uri(uri &string) ! {
	parsed := urllib.parse(uri.clone())!
	if parsed.scheme.len == 0 { return error('invalid URI: ${uri}') }
}
pub fn json_data(encoded string) !JsonData {
	if !utf8.validate_str(encoded) { return error('invalid UTF-8 in JSON data') }
	json2.decode[json2.Any](encoded)!
	return JsonData{encoded: encoded}
}
fn normalize_line_endings(text &string) string { return text.replace('\r\n', '\n').replace('\r', '\n') }
// Rust str::trim uses the Unicode White_Space property. Keep the same rule
// when adapting the already-translated lsp_store::collapse_newlines helper.
fn rust_whitespace(value rune) bool {
    return value in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680), rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (value >= rune(0x2000) && value <= rune(0x200a))
}
fn trim_rust_whitespace(text &string) string {
    mut start := 0
    mut end := 0
    mut offset := 0
    mut seen := false
    for scalar in text.runes() {
        width := scalar.str().len
        if !rust_whitespace(scalar) { if !seen { start = offset; seen = true }; end = offset + width }
        offset += width
    }
    return if seen { text[start..end] } else { ''.to_owned() }
}
fn collapse_newlines(text &string) string {
    mut lines := []string{}
    for line in text.split('\n') { trimmed := trim_rust_whitespace(&line); if trimmed.len > 0 { lines << trimmed } }
    return lines.join(' ')
}

@[markused]
pub fn (mut defaults SharedCompletionDefaults) drop() { defaults.owner.drop() }
pub fn (defaults &SharedCompletionDefaults) clone() SharedCompletionDefaults { return SharedCompletionDefaults{owner: defaults.owner.clone()} }
pub fn shared_completion_defaults(value CompletionDefaults) SharedCompletionDefaults { return SharedCompletionDefaults{owner: arc.new(value)} }
fn (defaults &'a SharedCompletionDefaults) get['a]() &'a CompletionDefaults { return defaults.owner.get() }
