// Zed crates/edit_prediction_metrics/src/patch.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module patchmetrics

import modules.agent.edit_prediction.reorderpatch
import strconv

// Reuse the sibling owning Patch/Hunk/PatchLine types rather than maintaining
// two incompatible diff trees. This parser intentionally ignores their extra
// header fields, matching the metrics source rather than reorderpatch's parser.
pub fn parse_unified_diff(diff &string) reorderpatch.Patch {
	mut hunks := []reorderpatch.Hunk{}
	mut hunk := reorderpatch.Hunk{}
	mut current_file := ''.to_owned()
	mut is_filename_inherited := false
	mut in_header := true
	for line in reorderpatch.source_lines(diff) {
		if line.starts_with('--- ') || line.starts_with('+++') || line.starts_with('@@') {
			in_header = false
		}
		if in_header { continue }
		if line.starts_with('@@') {
			if hunk.lines.len > 0 { hunks << hunk.clone() }
			hunk = hunk_from_header(&line, &current_file, is_filename_inherited)
			is_filename_inherited = true
		} else if line.starts_with('--- ') || line.starts_with('+++ ') {
			is_filename_inherited = false
			path := line[4..]
			trimmed := reorderpatch.rust_trim(&path)
			prefix := if line.starts_with('--- ') { 'a/' } else { 'b/' }
			name := if trimmed.starts_with(prefix) { trimmed[2..].clone() } else { path.clone() }
			if name != '/dev/null' { current_file = name }
		} else if line.starts_with('+') {
			hunk.lines << reorderpatch.PatchLine{kind: .addition, text: line[1..].clone()}
		} else if line.starts_with('-') {
			hunk.lines << reorderpatch.PatchLine{kind: .deletion, text: line[1..].clone()}
		} else if line.starts_with(' ') {
			hunk.lines << reorderpatch.PatchLine{kind: .context, text: line[1..].clone()}
		} else {
			hunk.lines << reorderpatch.PatchLine{kind: .garbage, text: line.clone()}
		}
	}
	if hunk.lines.len > 0 { hunks << hunk.clone() }
	return reorderpatch.Patch{hunks: hunks}
}

pub fn hunk_from_header(header &string, filename &string, _ bool) reorderpatch.Hunk {
	parsed := parse_hunk_header(header)
	return reorderpatch.Hunk{old_start: parsed.old_start, new_start: parsed.new_start,
		filename: filename.clone()}
}

pub struct HunkHeader {
pub:
	old_start int
	old_count int
	new_start int
	new_count int
	comment string
}

fn strip_header_prefix(value &string) string {
	mut result := value.clone()
	for result.starts_with('@@') { result = result[2..].clone() }
	return reorderpatch.rust_trim(&result)
}

pub fn parse_hunk_header(line &string) HunkHeader {
	header_part := strip_header_prefix(line)
	parts := reorderpatch.rust_fields(&header_part)
	if parts.len < 2 { return HunkHeader{} }
	old_part := parts[0].trim_left('-')
	new_part := parts[1].trim_left('+')
	old_start, old_count := parse_hunk_header_range(&old_part)
	new_start, new_count := parse_hunk_header_range(&new_part)
	comment := if parts.len > 2 {
		joined := parts[2..].join(' ')
		strip_header_prefix(&joined)
	} else { ''.to_owned() }
	return HunkHeader{old_start: int(old_start), old_count: int(old_count),
		new_start: int(new_start), new_count: int(new_count), comment: comment}
}

pub fn parse_hunk_header_range(part &string) (u64, u64) {
	if comma := part.index(',') {
		start := strconv.parse_uint((*part)[..comma], 10, 64) or { 0 }
		count := strconv.parse_uint((*part)[comma + 1..], 10, 64) or { 0 }
		return start, count
	}
	return strconv.parse_uint(*part, 10, 64) or { 0 }, u64(1)
}
