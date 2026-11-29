// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

import strconv

// A parsed line reference such as 3:c3 (index 3, byte checksum 0xc3).
pub struct LineRef {
pub:
	index u64
	hash  u8
}

pub fn (line LineRef) str() string { return '${line.index}:${line.hash:02x}' }

pub fn hash_line(line &[]u8) u8 {
	mut sum := u32(0)
	for byte in line { sum = (sum + u32(byte)) & 0xff }
	return u8(sum)
}

fn hash_text_line(line &string) u8 {
	bytes := line.bytes()
	return hash_line(&bytes)
}

// Each line has a {line_index}:{hash}| prefix; only interior cursor offsets
// insert the marker, exactly as in the source's strict > / < checks.
pub fn hashline_write_editable_region(mut out TextBuffer, text &string, cursor int) {
	mut offset := 0
	for i, line in rust_lines(text) {
		out.text += '\n${LineRef{u64(i), hash_text_line(&line)}}|'
		if cursor > offset && cursor < offset + line.len {
			position := cursor - offset
			out.text += line[..position] + cursor_marker + line[position..]
		} else {
			out.text += line
		}
		offset += line.len + 1
	}
}

pub enum EditCommandKind {
	set
	insert
}

pub struct EditCommand {
pub:
	kind    EditCommandKind
	start   LineRef
	end     LineRef
	after   ?LineRef
	content ByteRange
}

// Command contents borrow model_output: scalar ranges never manufacture a
// second owner of the same string. The lifetime travels with the parsed list.
pub struct ParsedCommands[^a] {
pub:
	source   &^a string
	commands []EditCommand
}

pub fn parse_line_ref(text &string) ?LineRef {
	colon := text.index(':') or { return none }
	index_start := if text.starts_with('+') { 1 } else { 0 }
	index_text := text[index_start..colon]
	hash_start := colon + 1 + (if text[colon + 1..].starts_with('+') { 1 } else { 0 })
	hash_text := text[hash_start..]
	index := strconv.parse_uint(index_text, 10, 64) or { return none }
	checksum := strconv.parse_uint(hash_text, 16, 8) or { return none }
	return LineRef{index, u8(checksum)}
}

pub fn parse_edit_commands[^a](output &^a string) ParsedCommands[^a] {
	mut commands := []EditCommand{}
	mut offset := 0
	for offset < output.len {
		next_nl := offset + (output[offset..].index('\n') or { output.len - offset })
		line_end := if next_nl < output.len { next_nl + 1 } else { next_nl }
		line := *trim_rust_whitespace(&output[offset..next_nl], false)
		is_set := line.starts_with(set_command_marker)
		is_insert := line.starts_with(insert_command_marker)
		if !is_set && !is_insert {
			offset = line_end
			continue
		}
		specifier := if is_set {
			line[set_command_marker.len..]
		} else {
			line[insert_command_marker.len..]
		}
		mut content_end := line_end
		mut scan := line_end
		for scan < output.len {
			body_nl := scan + (output[scan..].index('\n') or { output.len - scan })
			body := trim_rust_whitespace(&output[scan..body_nl], false)
			if body.starts_with(set_command_marker) || body.starts_with(insert_command_marker) {
				break
			}
			scan = if body_nl < output.len { body_nl + 1 } else { body_nl }
			content_end = scan
		}
		content := ByteRange{line_end, content_end}
		if is_set {
			if dash := specifier.index('-') {
				if start := parse_line_ref(&specifier[..dash]) {
					if end := parse_line_ref(&specifier[dash + 1..]) {
						commands << EditCommand{ kind: .set, start: start, end: end, content: content }
					}
				}
			} else if target := parse_line_ref(&specifier) {
				commands << EditCommand{ kind: .set, start: target, end: target, content: content }
			}
		} else {
			commands << EditCommand{ kind: .insert, after: parse_line_ref(&specifier), content: content }
		}
		offset = scan
	}
	return ParsedCommands[^a]{ source: output, commands: commands }
}

// Remove {line_num}:{hash}| prefixes, preserving trailing newline behavior.
pub fn strip_hashline_prefixes(region &string) string {
	mut lines := []string{}
	for line in rust_lines(region) {
		if pipe := line.index('|') { lines << line[pipe + 1..] } else { lines << line.clone() }
	}
	mut decoded := lines.join('\n')
	if region.ends_with('\n') { decoded += '\n' }
	return decoded
}

pub fn output_has_edit_commands(output &string) bool {
	return output.contains(set_command_marker) || output.contains(insert_command_marker) || output.contains(no_edits_command_marker)
}

struct SetOperation {
	present bool
	end     int
	content ByteRange
}

struct InsertOperations {
mut:
	ranges []ByteRange
}

fn append_command_content(mut result TextBuffer, source &string, range ByteRange, allow_empty_newline bool) {
	text := &source[range.start..range.end]
	result.text += *text
	if (allow_empty_newline || text.len > 0) && !text.ends_with('\n') { result.text += '\n' }
}

// Apply validated hashes against original coordinates; replacements and
// insertions are accumulated separately so earlier edits cannot shift targets.
pub fn apply_edit_commands(region &string, output &string) string {
	if trim_rust_whitespace(output, true).starts_with(no_edits_command_marker) {
		return region.clone()
	}
	lines := rust_lines(region)
	mut hashes := []u8{}
	for line in lines { hashes << hash_text_line(&line) }
	parsed := parse_edit_commands(output)
	mut sets := []SetOperation{len: lines.len}
	mut before := []ByteRange{}
	mut after := []InsertOperations{len: lines.len}
	for command in parsed.commands {
		if command.kind == .set {
			start := command.start
			end := command.end
			if start.index < u64(hashes.len) && end.index < u64(hashes.len) && start.index <= end.index && hashes[start.index] == start.hash && hashes[end.index] == end.hash {
				sets[start.index] = SetOperation{true, int(end.index), command.content}
			}
		} else if target := command.after {
			if target.index < u64(hashes.len) && hashes[target.index] == target.hash {
				after[target.index].ranges << command.content
			}
		} else {
			before << command.content
		}
	}
	mut result := TextBuffer{}
	// Emit insertions before the first line.
	for range in before { append_command_content(mut result, parsed.source, range, true) }
	mut i := 0
	for i < lines.len {
		if sets[i].present {
			operation := sets[i]
			// Replace i..=end, then insert after the end of that entire range.
			append_command_content(mut result, parsed.source, operation.content, false)
			if operation.end < after.len {
				for range in after[operation.end].ranges {
					append_command_content(mut result, parsed.source, range, true)
				}
			}
			i = operation.end + 1
		} else {
			result.text += lines[i] + '\n'
			for range in after[i].ranges {
				append_command_content(mut result, parsed.source, range, true)
			}
			i++
		}
	}
	// Preserve whether the original had a final newline; remove only one.
	if !region.ends_with('\n') && result.text.ends_with('\n') {
		result.text = result.text[..result.text.len - 1]
	}
	return result.text
}

struct HashlineHunk {
mut:
	line_range     ByteRange
	new_text_lines []ByteRange
	cursor_line    ?int
	cursor_column  int
}

// Flush one maximal deletion/addition group into commands. Content ranges
// borrow patch in the caller; no borrowed string is stored in an owning field.
fn hashline_flush_hunk(hunk HashlineHunk, last_old ?int, mut result TextBuffer, hashes &[]u8, patch &string) {
	if hunk.line_range.start == hunk.line_range.end {
		mut reference := ''
		if after := last_old {
			if after < hashes.len { reference = LineRef{u64(after), hashes[after]}.str() }
		}
		result.text += '${insert_command_marker}${reference}\n'
	} else {
		start := hunk.line_range.start
		count := sat_sub(hunk.line_range.end, start)
		mut reference := ''
		if count == 1 {
			if start < hashes.len { reference = LineRef{u64(start), hashes[start]}.str() }
		} else {
			end := hunk.line_range.end - 1
			if start < hashes.len && end < hashes.len {
				reference = '${LineRef{u64(start), hashes[start]}}-${LineRef{u64(end), hashes[end]}}'
			}
		}
		result.text += '${set_command_marker}${reference}\n'
	}
	for line_offset, range in hunk.new_text_lines {
		line := &patch[range.start..range.end]
		if cursor_line := hunk.cursor_line {
			if line_offset == cursor_line {
				result.text += line[..hunk.cursor_column] + cursor_marker + line[hunk.cursor_column..]
				continue
			}
		}
		result.text += *line
	}
}

// Unified diff line numbers may address a larger file. Advance local indices
// only from parsed lines; do not trust the hunk header as a local old-text index.
pub fn patch_to_edit_commands(old_text &string, patch &string, cursor_offset ?int) !string {
	mut hashes := []u8{}
	for line in rust_lines(old_text) { hashes << hash_text_line(&line) }
	mut result := TextBuffer{}
	mut first_hunk := true
	mut old_index := 0
	mut active := false
	mut current := HashlineHunk{}
	mut new_offset := 0
	mut last_old := ?int(none)
	for range in inclusive_line_ranges(patch) {
		line := &patch[range.start..range.end]
		if line.starts_with('@@') {
			if active {
				hashline_flush_hunk(current, last_old, mut result, &hashes, patch)
				current = HashlineHunk{}
				active = false
			}
			if first_hunk {
				new_offset = 0
				first_hunk = false
			}
			continue
		}
		if line.starts_with('---') || line.starts_with('+++') || line.starts_with('\\ No newline') {
			continue
		}
		if line.starts_with('-') {
			if active {
				current.line_range = ByteRange{current.line_range.start, old_index + 1}
			} else {
				current = HashlineHunk{ line_range: ByteRange{old_index, old_index + 1} }
				active = true
			}
			old_index++
		} else if line.starts_with('+') {
			content_range := ByteRange{range.start + 1, range.end}
			content := &patch[content_range.start..content_range.end]
			mut cursor_column := ?int(none)
			if cursor := cursor_offset {
				if first_hunk || (cursor >= new_offset && cursor <= new_offset + content.len) {
					cursor_column = floor_char_boundary(content, min_int(sat_sub(cursor, new_offset), content.len))
				}
			}
			new_offset += content.len
			if !active {
				current = HashlineHunk{ line_range: ByteRange{old_index, old_index} }
				active = true
			}
			current.new_text_lines << content_range
			// Preserve source behavior: every addition updates the optional cursor,
			// including resetting it when a later addition has no cursor.
			if column := cursor_column {
				current.cursor_line = current.new_text_lines.len - 1
				current.cursor_column = column
			} else {
				current.cursor_line = none
			}
		} else {
			if active {
				hashline_flush_hunk(current, last_old, mut result, &hashes, patch)
				current = HashlineHunk{}
				active = false
			}
			last_old = old_index
			old_index++
			new_offset += line.len - (if line.starts_with(' ') { 1 } else { 0 })
		}
	}
	if active { hashline_flush_hunk(current, last_old, mut result, &hashes, patch) }
	if result.text.ends_with('\n') { result.text = result.text[..result.text.len - 1] }
	if result.text.len == 0 { return no_edits_command_marker }
	return result.text
}
