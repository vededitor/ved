module predictionmetricscli

import modules.agent.edit_prediction.reorderpatch
import strconv

pub enum HunkLineKind {
	context
	addition
	deletion
}

pub struct HunkLine implements IClone {
pub:
	kind HunkLineKind
	text string
}

pub struct ParsedHunk implements IClone {
pub:
	old_start u32
	filename  ?string
pub mut:
	lines []HunkLine
}

pub struct HunkHeader {
pub:
	old_start u32
	old_count u32
	new_start u32
	new_count u32
}

pub struct HunkRange {
pub:
	start u32
	count u32
}

pub fn apply_patch_to_excerpt(base &string, patch &string, excerpt_start_row u32, target_path ?&string) !string {
	parsed := parse_diff_hunks(patch)
	hunks := filter_hunks(&parsed, target_path)
	mut failed := false
	mut message := ''.to_owned()
	result := try_apply_hunks(base, &hunks, excerpt_start_row) or {
		failed = true
		message = err.msg()
		''
	}
	// Predicted patches may use excerpt-relative line numbers instead of
	// file-global ones. When all hunks fall outside the excerpt window the
	// result is identical to the base text. Retry with a zero offset so the
	// line numbers are interpreted relative to the excerpt.
	if excerpt_start_row > 0 && hunks.len > 0 && (failed || result == *base) {
		if fallback := try_apply_hunks(base, &hunks, 0) {
			if fallback != *base { return fallback }
		}
	}
	if failed { return error(message) }
	return result
}

fn filter_hunks(parsed &[]ParsedHunk, target_path ?&string) []ParsedHunk {
	mut hunks := []ParsedHunk{}
	for hunk in parsed {
		if path := target_path {
			if filename := hunk.filename {
				if filename != *path { continue }
			}
		}
		hunks << hunk.clone()
	}
	return hunks
}

pub fn try_apply_hunks(base &string, hunks &[]ParsedHunk, excerpt_start_row u32) !string {
	has_newline := base.ends_with('\n')
	mut lines := split_preserving_final_empty_line(base)
	excerpt_end := excerpt_start_row + u32(lines.len)
	mut delta := i64(0)
	for hunk in hunks {
		filtered := filter_hunk_to_excerpt(hunk, excerpt_start_row, excerpt_end) or { continue }
		relative := if filtered.old_start > excerpt_start_row {
			filtered.old_start - excerpt_start_row
		} else {
			u32(0)
		}
		local_start := i64(relative) + delta
		if local_start < 0 {
			return error('patch application moved before excerpt start at source row ${filtered.old_start}')
		}
		if local_start > lines.len {
			return error('patch application starts past excerpt end at local line ${local_start + 1}')
		}
		mut old_segment := []string{}
		mut new_segment := []string{}
		for line in filtered.lines {
			if line.kind != .addition { old_segment << line.text.clone() }
			if line.kind != .deletion { new_segment << line.text.clone() }
		}
		start := int(local_start)
		old_len := old_segment.len
		new_len := new_segment.len
		if start + old_len > lines.len {
			return error('patch application exceeds excerpt bounds near source row ${filtered.old_start}')
		}
		current := lines[start..start + old_len].clone()
		if current != old_segment {
			return error('patch context mismatch near source row ${filtered.old_start}: expected ${debug_lines(&old_segment)}, found ${debug_lines(&current)}')
		}
		mut replaced := []string{cap: lines.len - old_len + new_len}
		for line in lines[..start] { replaced << line.clone() }
		for line in new_segment { replaced << line.clone() }
		for line in lines[start + old_len..] { replaced << line.clone() }
		lines = replaced.clone()
		delta += i64(new_len) - i64(old_len)
	}
	return join_lines(&lines, has_newline)
}

pub fn split_preserving_final_empty_line(text &string) []string {
	mut lines := reorderpatch.source_lines(text)
	if text.ends_with('\n') && (lines.len == 0 || lines[lines.len - 1].len > 0) {
		lines << ''.to_owned()
	}
	return lines
}

pub fn join_lines(lines &[]string, had_trailing_newline bool) string {
	if lines.len == 0 { return ''.to_owned() }
	mut joined := lines.join('\n')
	if had_trailing_newline && !joined.ends_with('\n') { joined += '\n' }
	if !had_trailing_newline && joined.ends_with('\n') { joined = joined[..joined.len - 1] }
	return joined
}

pub fn filter_hunk_to_excerpt(hunk &ParsedHunk, excerpt_start_row u32, excerpt_end_row u32) ?ParsedHunk {
	mut lines := []HunkLine{}
	mut current := if hunk.old_start > 0 { hunk.old_start - 1 } else { u32(0) }
	mut start := ?u32(none)
	for line in hunk.lines {
		inside := current >= excerpt_start_row && if line.kind == .addition {
			current <= excerpt_end_row
		} else {
			current < excerpt_end_row
		}
		if inside {
			if start == none { start = current }
			lines << line.clone()
		}
		if line.kind != .addition { current++ }
	}
	if lines.len == 0 { return none }
	return ParsedHunk{ old_start: start or { excerpt_start_row }, filename: clone_optional_string(hunk.filename), lines: lines }
}

pub fn parse_diff_hunks(diff &string) []ParsedHunk {
	mut hunks := []ParsedHunk{}
	mut current := ParsedHunk{}
	mut have_current := false
	mut filename := ?string(none)
	for line in reorderpatch.source_lines(diff) {
		if path := parse_diff_filename(&line) {
			filename = path
			continue
		}
		if header := parse_hunk_header(&line) {
			if have_current { hunks << current.clone() }
			current = ParsedHunk{ old_start: header.old_start, filename: clone_optional_string(filename) }
			have_current = true
			continue
		}
		if !have_current { continue }
		if line.starts_with('+') {
			if !line.starts_with('+++') {
				current.lines << HunkLine{ kind: .addition, text: line[1..] }
			}
		} else if line.starts_with('-') {
			if !line.starts_with('---') {
				current.lines << HunkLine{ kind: .deletion, text: line[1..] }
			}
		} else if line.starts_with(' ') {
			current.lines << HunkLine{ kind: .context, text: line[1..] }
		} else if line.len == 0 {
			current.lines << HunkLine{ kind: .context, text: ''.to_owned() }
		}
	}
	if have_current { hunks << current.clone() }
	return hunks
}

pub fn parse_hunk_header(line &string) ?HunkHeader {
	if !line.starts_with('@@ -') { return none }
	rest := &(*line)[4..]
	space := rest.index(' ')?
	old_part := &(*rest)[..space]
	right := &(*rest)[space + 1..]
	if !right.starts_with('+') { return none }
	marker := right.index(' @@')?
	new_part := &(*right)[1..marker]
	old := parse_hunk_range(old_part)?
	new := parse_hunk_range(new_part)?
	return HunkHeader{ old_start: old.start, old_count: old.count, new_start: new.start, new_count: new.count }
}

pub fn parse_hunk_range(part &string) ?HunkRange {
	if comma := part.index(',') {
		first := &(*part)[..comma]
		last := &(*part)[comma + 1..]
		return HunkRange{ start: parse_u32(first)?, count: parse_u32(last)? }
	}
	return HunkRange{ start: parse_u32(part)?, count: 1 }
}

fn parse_u32(value &string) ?u32 {
	if value.len == 0 || value.trim_space() != *value || value.starts_with('-') { return none }
	return u32(strconv.parse_uint(*value, 10, 32) or { return none })
}

pub fn parse_diff_filename(line &string) ?string {
	if !line.starts_with('--- ') && !line.starts_with('+++ ') { return none }
	path := (*line)[4..]
	return normalize_diff_path(&path)
}

pub fn normalize_diff_path(path &string) ?string {
	mut text := path.trim_space()
	if text.starts_with('a/') || text.starts_with('b/') { text = text[2..] }
	if text == '/dev/null' { return none }
	return text.clone()
}

fn clone_optional_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn debug_lines(lines &[]string) string {
	mut items := []string{cap: lines.len}
	for line in lines {
		items << '"' + line.replace('\\', '\\\\').replace('"', '\\"').replace('\t', '\\t').replace('\r', '\\r').replace('\n', '\\n') + '"'
	}
	return '[' + items.join(', ') + ']'
}
