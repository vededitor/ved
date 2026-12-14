// SPDX-License-Identifier: GPL-3.0-or-later
// Executable sibling adapter from edit_prediction_metrics/src/patch.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb; not an additional ranked-source claim.
module predictionjumps

pub enum PatchLineKind { context addition deletion garbage }

pub struct PatchLine implements IClone {
pub:
	kind PatchLineKind
	text string
}

pub struct Hunk implements IClone {
pub:
	old_start i64
	new_start i64
	filename string
pub mut:
	lines []PatchLine
}

pub struct Patch implements IClone {
pub mut:
	hunks []Hunk
}

// Rust str::lines strips one CR only when it precedes an LF delimiter.
fn rust_lines(text &string) []string {
	mut result := []string{}
	mut start := 0
	for i, byte in *text {
		if byte == `\n` {
			end := if i > start && (*text)[i - 1] == `\r` { i - 1 } else { i }
			result << text[start..end].clone()
			start = i + 1
		}
	}
	if start < text.len { result << text[start..].clone() }
	return result
}

fn whitespace(r rune) bool {
	return (r >= 9 && r <= 13) || r in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] || (r >= 0x2000 && r <= 0x200a)
}

fn rust_trim(text &string) string {
	runes := text.runes()
	mut start, mut end := 0, runes.len
	for start < end && whitespace(runes[start]) { start++ }
	for end > start && whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn rust_fields(text &string) []string {
	mut result := []string{}
	mut word := []rune{}
	for r in text.runes() {
		if whitespace(r) {
			if word.len > 0 { result << word.clone().string(); word.clear() }
		} else { word << r }
	}
	if word.len > 0 { result << word.clone().string() }
	return result
}

fn unsigned_or_zero(text &string) u64 {
	mut i := if text.len > 0 && (*text)[0] == `+` { 1 } else { 0 }
	if i == text.len { return 0 }
	mut value := u64(0)
	for i < text.len {
		byte := (*text)[i]
		if byte < `0` || byte > `9` { return 0 }
		digit := u64(byte - `0`)
		if value > (max_u64 - digit) / 10 { return 0 }
		value = value * 10 + digit
		i++
	}
	return value
}

fn header_range(text &string) (u64, u64) {
	for i, byte in *text {
		if byte == `,` { return unsigned_or_zero(&text[..i]), unsigned_or_zero(&text[i + 1..]) }
	}
	return unsigned_or_zero(text), u64(1)
}

fn hunk_from_header(header &string, filename &string) Hunk {
	mut offset := 0
	for offset + 2 <= header.len && header[offset..offset + 2] == '@@' { offset += 2 }
	parts := rust_fields(&header[offset..])
	if parts.len < 2 { return Hunk{filename: filename.clone()} }
	mut old_offset, mut new_offset := 0, 0
	for old_offset < parts[0].len && parts[0][old_offset] == `-` { old_offset++ }
	for new_offset < parts[1].len && parts[1][new_offset] == `+` { new_offset++ }
	old_start, _ := header_range(&parts[0][old_offset..])
	new_start, _ := header_range(&parts[1][new_offset..])
	return Hunk{old_start: i64(old_start), new_start: i64(new_start), filename: filename.clone()}
}

pub fn parse_unified_diff(diff &string) Patch {
	mut current_file := ''
	mut hunk := Hunk{}
	mut patch := Patch{}
	mut in_header := true
	for line in rust_lines(diff) {
		if line.starts_with('--- ') || line.starts_with('+++') || line.starts_with('@@') { in_header = false }
		if in_header { continue }
		if line.starts_with('@@') {
			if hunk.lines.len > 0 { patch.hunks << hunk }
			hunk = hunk_from_header(&line, &current_file)
		} else if line.starts_with('--- ') || line.starts_with('+++ ') {
			prefix := if line.starts_with('--- ') { 'a/' } else { 'b/' }
			trimmed := rust_trim(&line[4..])
			path := if trimmed.starts_with(prefix) { trimmed[2..].clone() } else { line[4..].clone() }
			if path != '/dev/null' { current_file = path }
		} else {
			kind := if line.starts_with('+') { PatchLineKind.addition }
				else if line.starts_with('-') { PatchLineKind.deletion }
				else if line.starts_with(' ') { PatchLineKind.context }
				else { PatchLineKind.garbage }
			text := if kind == .garbage { line.clone() } else { line[1..].clone() }
			hunk.lines << PatchLine{kind: kind, text: text}
		}
	}
	if hunk.lines.len > 0 { patch.hunks << hunk }
	return patch.clone()
}
