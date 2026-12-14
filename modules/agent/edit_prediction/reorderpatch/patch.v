// SPDX-License-Identifier: GPL-3.0-or-later
module reorderpatch

import strconv
import encoding.utf8

// Rust String/Vec fields are owners; borrowing receivers preserve the patch.
pub struct Patch implements Owned, IClone {
pub mut:
	header string
	hunks  []Hunk
}

pub struct DiffStats {
pub:
	added   int
	removed int
}

pub struct Hunk implements Owned, IClone {
pub mut:
	old_start             int
	old_count             int
	new_start             int
	new_count             int
	comment               string
	filename              string
	is_filename_inherited bool
	lines                 []PatchLine
}

pub enum LineKind {
	context
	addition
	deletion
	hunk_header
	file_start_minus
	file_start_plus
	garbage
}

pub struct PatchLine implements Owned, IClone {
pub mut:
	kind      LineKind
	text      string
	old_start int
	old_count int
	new_start int
	new_count int
}

pub struct EditLocation implements Owned, IClone {
pub:
	filename               string
	source_line_number     int
	target_line_number     int
	patch_line             PatchLine
	hunk_index             int
	line_index_within_hunk int
}

// Rust str::lines semantics, including CRLF and no trailing empty line.
pub fn source_lines(text &string) []string {
	if text.len == 0 { return []string{} }
	mut lines := text.split('\n')
	if text.ends_with('\n') { lines.delete_last() }
	for i in 0 .. lines.len {
		if lines[i].ends_with('\r') && (i < lines.len - 1 || text.ends_with('\n')) {
			lines[i] = lines[i][..lines[i].len - 1]
		}
	}
	return lines
}

pub fn (patch &Patch) to_string() string {
	mut result := patch.header.clone()
	for hunk in patch.hunks {
		if hunk.is_file_creation() {
			result += '--- /dev/null\n'
		} else {
			result += '--- a/${hunk.filename}\n'
		}
		if hunk.is_file_deletion() {
			result += '+++ /dev/null\n'
		} else {
			result += '+++ b/${hunk.filename}\n'
		}
		result += hunk.to_string()
	}
	return result
}

pub fn parse_unified_diff(unified_diff &string) Patch {
	mut current_file := ''.to_owned()
	mut inherited := false
	mut hunk := Hunk{}
	mut header := ''.to_owned()
	mut hunks := []Hunk{}
	mut in_header := true
	for line in source_lines(unified_diff) {
		if line.starts_with('--- ') || line.starts_with('+++ ') || line.starts_with('@@') {
			in_header = false
		}
		if in_header {
			header += '${line}\n'
			continue
		}
		if line.starts_with('@@') {
			if hunk.lines.len > 0 { hunks << hunk.clone() }
			hunk = hunk_from_header(&line, &current_file, inherited)
			inherited = true
		} else if line.starts_with('--- ') || line.starts_with('+++ ') {
			inherited = false
			path := line[4..]
			trimmed := rust_trim(&path)
			prefix := if line.starts_with('--- ') { 'a/' } else { 'b/' }
			name := if trimmed.starts_with(prefix) { trimmed[2..] } else { path.clone() }
			if name != '/dev/null' { current_file = name }
		} else {
			hunk.lines << parse_patch_line(&line)
		}
	}
	if hunk.lines.len > 0 { hunks << hunk.clone() }
	header_copy := header.clone()
	header_lines := source_lines(&header_copy)
	count := header_lines.len
	if count >= 2 && header_lines[count - 2].starts_with('diff --git') && header_lines[count - 1].starts_with('index ') {
		header = header_lines[..count - 2].join('\n') + '\n'
	}
	if rust_is_blank(&header) { header = '' }
	return Patch{ header: header, hunks: hunks }
}

pub fn (mut patch Patch) remove_empty_hunks() {
	mut retained := []Hunk{}
	for hunk in patch.hunks {
		mut changed := false
		for line in hunk.lines {
			if line.kind in [.addition, .deletion] {
				changed = true
				break
			}
		}
		if changed { retained << hunk.clone() }
	}
	patch.hunks = retained
}

pub fn (mut patch Patch) normalize_hunks(context_lines int) {
	for mut hunk in patch.hunks {
		mut changes := []int{}
		for i, line in hunk.lines { if line.kind in [.addition, .deletion] { changes << i } }
		if changes.len == 0 {
			hunk.lines.clear()
			hunk.old_count = 0
			hunk.new_count = 0
			continue
		}
		start := int_max(0, changes[0] - context_lines)
		end := int_min(changes.last() + context_lines + 1, hunk.lines.len)
		prefix := hunk.lines[..start].clone()
		old_before, new_before := count_lines(&prefix)
		mut lines := []PatchLine{}
		for i, line in hunk.lines {
			if (i >= start && i < end) || line.kind == .garbage { lines << line.clone() }
		}
		hunk.lines = lines
		old_count, new_count := count_lines(&hunk.lines)
		hunk.old_start += old_before
		hunk.new_start += new_before
		hunk.old_count = old_count
		hunk.new_count = new_count
	}
}

pub fn (patch &Patch) stats() DiffStats {
	mut added := 0
	mut removed := 0
	for hunk in patch.hunks {
		for line in hunk.lines {
			if line.kind == .addition { added++ }
			if line.kind == .deletion { removed++ }
		}
	}
	return DiffStats{ added: added, removed: removed }
}

pub fn (hunk &Hunk) to_string() string {
	mut result := hunk.header_string() + '\n'
	for line in hunk.lines { result += line.to_string() + '\n' }
	return result
}

pub fn (hunk &Hunk) is_file_creation() bool { return hunk.old_start == 0 && hunk.old_count == 0 }

pub fn (hunk &Hunk) is_file_deletion() bool { return hunk.new_start == 0 && hunk.new_count == 0 }

pub fn (hunk &Hunk) header_string() string {
	value := '@@ -${hunk.old_start},${hunk.old_count} +${hunk.new_start},${hunk.new_count} @@ ${hunk.comment}'
	return rust_trim_end(&value)
}

pub fn hunk_from_header(header &string, filename &string, inherited bool) Hunk {
	old_start, old_count, new_start, new_count, comment := parse_hunk_header(header)
	return Hunk{
		old_start:             old_start
		old_count:             old_count
		new_start:             new_start
		new_count:             new_count
		comment:               comment
		filename:              filename.clone()
		is_filename_inherited: inherited
	}
}

pub fn parse_hunk_header(line &string) (int, int, int, int, string) {
	mut header := line.clone()
	for header.starts_with('@@') { header = header[2..] }
	parts := rust_fields(&header)
	if parts.len < 2 { return 0, 0, 0, 0, '' }
	old_part := parts[0].trim_left('-')
	new_part := parts[1].trim_left('+')
	old_start, old_count := parse_hunk_header_range(&old_part)
	new_start, new_count := parse_hunk_header_range(&new_part)
	mut comment := if parts.len > 2 { parts[2..].join(' ') } else { ''.to_owned() }
	for comment.starts_with('@@') { comment = comment[2..] }
	return old_start, old_count, new_start, new_count, rust_trim(&comment)
}

pub fn parse_hunk_header_range(part &string) (int, int) {
	parts := part.split(',')
	start := parse_index(&parts[0]) or { 0 }
	count := if parts.len > 1 { parse_index(&parts[1]) or { 0 } } else { 1 }
	return start, count
}

fn parse_index(text &string) ?int {
	value := strconv.parse_uint(*text, 10, 64) or { return none }
	if value > u64(0x7fffffff) { return none }
	return int(value)
}

pub fn parse_patch_line(line &string) PatchLine {
	if line.starts_with('+') { return PatchLine{ kind: .addition, text: line[1..] } }
	if line.starts_with('-') { return PatchLine{ kind: .deletion, text: line[1..] } }
	if line.starts_with(' ') { return PatchLine{ kind: .context, text: line[1..] } }
	return PatchLine{ kind: .garbage, text: line.clone() }
}

pub fn (line &PatchLine) to_string() string {
	return match line.kind {
		.context { ' ${line.text}' }
		.addition { '+${line.text}' }
		.deletion { '-${line.text}' }
		.hunk_header {
			value := '@@ -${line.old_start},${line.old_count} +${line.new_start},${line.new_count} @@ ${line.text}'
			rust_trim_end(&value)
		}
		.file_start_minus { '--- ${line.text}' }
		.file_start_plus { '+++ ${line.text}' }
		.garbage { line.text.clone() }
	}
}

pub fn remove_edits(mut patch Patch, edit_indexes []int) {
	mut current := -1
	mut deltas := map[string]int{}
	for mut hunk in patch.hunks {
		if !hunk.is_filename_inherited { deltas[hunk.filename] = 0 }
		mut delta := deltas[hunk.filename]
		hunk.new_start += delta
		mut lines := []PatchLine{}
		for line in hunk.lines {
			if line.kind in [.addition, .deletion] {
				current++
				if current !in edit_indexes {
					lines << line.clone()
					continue
				}
			}
			match line.kind {
				.addition {
					hunk.new_count--
					delta--
				}
				.deletion {
					hunk.new_count++
					delta++
					lines << PatchLine{ kind: .context, text: line.text.clone() }
				}
				else { lines << line.clone() }
			}
		}
		hunk.lines = lines
		deltas[hunk.filename] = delta
	}
	patch.normalize_hunks(3)
	patch.remove_empty_hunks()
}

pub fn apply_edits(mut patch Patch, edit_indexes []int) {
	mut current := -1
	mut deltas := map[string]int{}
	for mut hunk in patch.hunks {
		if !hunk.is_filename_inherited { deltas[hunk.filename] = 0 }
		mut delta := deltas[hunk.filename]
		hunk.old_start += delta
		mut lines := []PatchLine{}
		for line in hunk.lines {
			if line.kind in [.addition, .deletion] {
				current++
				if current !in edit_indexes {
					lines << line.clone()
					continue
				}
			}
			match line.kind {
				.addition {
					hunk.old_count++
					delta++
					lines << PatchLine{ kind: .context, text: line.text.clone() }
				}
				.deletion {
					hunk.old_count--
					delta--
				}
				else { lines << line.clone() }
			}
		}
		hunk.lines = lines
		deltas[hunk.filename] = delta
	}
	patch.normalize_hunks(3)
	patch.remove_empty_hunks()
}

pub fn extract_edits(patch &Patch, edit_indexes &[]int) (Patch, Patch) {
	mut extracted := patch.clone()
	mut remainder := patch.clone()
	stats := patch.stats()
	mut other := []int{}
	for i in 0 .. stats.added + stats.removed { if i !in *edit_indexes { other << i } }
	remove_edits(mut extracted, other)
	apply_edits(mut remainder, edit_indexes.clone())
	return extracted, remainder
}

pub fn reorder_edits(patch &Patch, edits_order [][]int) Patch {
	mut result := Patch{ header: patch.header.clone() }
	mut remainder := patch.clone()
	stats := patch.stats()
	total := stats.added + stats.removed
	mut indexes := []int{len: total, init: index}
	for group in edits_order {
		mut originals := []int{}
		for i in group {
			assert i >= 0 && i < total, 'Edit index ${i} is outside the source patch'
			if indexes[i] >= 0 && i !in originals { originals << i }
		}
		if originals.len == 0 { continue }
		originals.sort()
		mut order := []int{}
		for i in originals { order << indexes[i] }
		extracted, rest := extract_edits(&remainder, &order)
		remainder = rest
		for hunk in extracted.hunks { result.hunks << hunk.clone() }
		for index in originals {
			indexes[index] = -1
			for j in index + 1 .. total { if indexes[j] >= 0 { indexes[j]-- } }
		}
	}
	return result
}

pub fn parse_order_spec(spec &string) [][]int {
	mut order := [][]int{}
	for line in source_lines(spec) {
		trimmed := rust_trim(&line)
		if trimmed.len == 0 || trimmed.starts_with('//') { continue }
		mut set := []int{}
		for raw in trimmed.split(',') {
			part := rust_trim(&raw)
			if part.contains('-') {
				range_parts := part.split('-')
				if range_parts.len != 2 {
					eprintln("Warning: Invalid range format '${part}'")
					continue
				}
				start := parse_index(&range_parts[0]) or {
					eprintln("Warning: Invalid range format '${part}'")
					continue
				}
				end := parse_index(&range_parts[1]) or {
					eprintln("Warning: Invalid range format '${part}'")
					continue
				}
				if start <= end {
					for i in start .. end + 1 { if i !in set { set << i } }
				}
			} else {
				i := parse_index(&part) or {
					eprintln("Warning: Invalid number format '${part}'")
					continue
				}
				if i !in set { set << i }
			}
		}
		set.sort()
		if set.len > 0 { order << set }
	}
	return order
}

pub fn edit_locations(patch &Patch) []EditLocation {
	mut locations := []EditLocation{}
	for hunk_index, hunk in patch.hunks {
		mut old_line := hunk.old_start
		mut new_line := hunk.new_start
		for line_index, line in hunk.lines {
			if line.kind == .context {
				old_line++
				new_line++
				continue
			}
			if line.kind !in [.addition, .deletion] { continue }
			locations << EditLocation{
				filename:               hunk.filename.clone()
				source_line_number:     old_line
				target_line_number:     new_line
				patch_line:             line.clone()
				hunk_index:             hunk_index
				line_index_within_hunk: line_index
			}
			if line.kind == .addition { new_line++ } else { old_line++ }
		}
	}
	return locations
}

pub fn locate_edited_line(patch &Patch, edit_index int) ?EditLocation {
	locations := edit_locations(patch)
	index := if edit_index < 0 { edit_index + locations.len } else { edit_index }
	if index < 0 || index >= locations.len { return none }
	return locations[index].clone()
}

pub fn count_lines(lines &[]PatchLine) (int, int) {
	mut old := 0
	mut new := 0
	for line in *lines {
		match line.kind {
			.context {
				old++
				new++
			}
			.deletion { old++ }
			.addition { new++ }
			else {}
		}
	}
	return old, new
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

// Rust str::trim and split_whitespace use Unicode White_Space, unlike
// V's ASCII-only trim_space and fields helpers.
pub fn rust_trim(text &string) string {
	chars := text.runes()
	mut start := 0
	mut end := chars.len
	for start < end && utf8.is_space(chars[start]) { start++ }
	for end > start && utf8.is_space(chars[end - 1]) { end-- }
	return chars[start..end].string()
}

pub fn rust_trim_end(text &string) string {
	chars := text.runes()
	mut end := chars.len
	for end > 0 && utf8.is_space(chars[end - 1]) { end-- }
	return chars[..end].string()
}

pub fn rust_is_blank(text &string) bool {
	for c in text.runes() { if !utf8.is_space(c) { return false } }
	return true
}

pub fn rust_fields(text &string) []string {
	chars := text.runes()
	mut fields := []string{}
	mut index := 0
	for index < chars.len {
		for index < chars.len && utf8.is_space(chars[index]) { index++ }
		start := index
		for index < chars.len && !utf8.is_space(chars[index]) { index++ }
		if start < index { fields << chars[start..index].string() }
	}
	return fields
}
