// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. and contributors.
module editreversal

import strconv
import sync.arc

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct TokenHunk {
pub:
	before ByteRange
	after  ByteRange
}

pub struct DiffChange {
pub:
	old_bytes ByteRange
	new_bytes ByteRange
	old_rows  ByteRange
	new_rows  ByteRange
}

pub struct ReplacementEdit {
pub:
	range       ByteRange
	replacement arc.Arc[string]
}

pub struct BorrowedEdit['a] {
pub:
	range       ByteRange
	replacement &'a string
}

// Explicit placeholders for missing imara_diff, crate::tokenize and udiff
// services. Local callbacks, hunk transforms, overlap counting and history
// selection are translated below. The embedding application supplies exactly
// these dependency operations; default placeholders return a clear failure.
pub struct Hooks {
pub:
	lines      fn (&string) []string                 = missing_lines
	tokenize   fn (&string) []string                 = missing_tokenize
	histogram  fn (&[]string, &[]string) []TokenHunk = missing_histogram
	apply_diff fn (&string, &string) !string         = missing_apply_diff
}

pub struct Engine {
pub:
	hooks Hooks
}

fn missing_lines(_ &string) []string { panic('TODO external imara_diff.sources.lines') }

fn missing_tokenize(_ &string) []string { panic('TODO external crate.tokenize.tokenize') }

fn missing_histogram(_ &[]string, _ &[]string) []TokenHunk {
	panic('TODO external imara_diff.Diff.compute(Histogram)')
}

fn missing_apply_diff(_ &string, _ &string) !string {
	return error('TODO external zeta_prompt.udiff.apply_diff_to_string')
}

pub fn (engine &Engine) text_diff(old_text &string, new_text &string) []ReplacementEdit {
	empty := arc.new(''.to_owned())
	mut edits := []ReplacementEdit{}
	before := engine.hooks.lines(old_text)
	after := engine.hooks.lines(new_text)
	for hunk in engine.diff_internal(&before, &after) {
		if should_perform_token_diff_within_hunk(hunk.old_bytes, hunk.new_bytes, hunk.old_rows, hunk.new_rows) {
			old_offset := hunk.old_bytes.start
			new_offset := hunk.new_bytes.start
			old_tokens := engine.hooks.tokenize(&(*old_text)[hunk.old_bytes.start..hunk.old_bytes.end])
			new_tokens := engine.hooks.tokenize(&(*new_text)[hunk.new_bytes.start..hunk.new_bytes.end])
			for change in engine.diff_internal(&old_tokens, &new_tokens) {
				old_range := ByteRange{ start: old_offset + change.old_bytes.start, end: old_offset + change.old_bytes.end }
				new_range := ByteRange{ start: new_offset + change.new_bytes.start, end: new_offset + change.new_bytes.end }
				replacement := if new_range.start == new_range.end {
					empty.clone()
				} else {
					arc.new((*new_text)[new_range.start..new_range.end])
				}
				edits << ReplacementEdit{ range: old_range, replacement: replacement }
			}
		} else {
			replacement := if hunk.new_bytes.start == hunk.new_bytes.end {
				empty.clone()
			} else {
				arc.new((*new_text)[hunk.new_bytes.start..hunk.new_bytes.end])
			}
			edits << ReplacementEdit{ range: hunk.old_bytes, replacement: replacement }
		}
	}
	return edits
}

pub fn (engine &Engine) char_diff['a](old_text &'a string, new_text &'a string) []BorrowedEdit['a] {
	before := tokenize_chars(old_text)
	after := tokenize_chars(new_text)
	mut edits := []BorrowedEdit['a]{}
	for change in engine.diff_internal(&before, &after) {
		// The empty replacement is an empty view into new_text, with the same safe
		// lifetime as the other replacement slices.
		replacement := &(*new_text)[change.new_bytes.start..change.new_bytes.end]
		edits << BorrowedEdit['a]{ range: change.old_bytes, replacement: replacement }
	}
	return edits
}

pub fn should_perform_token_diff_within_hunk(old_bytes ByteRange, new_bytes ByteRange, old_rows ByteRange, new_rows ByteRange) bool {
	return old_bytes.start != old_bytes.end && new_bytes.start != new_bytes.end && old_bytes.end - old_bytes.start <= 512 && new_bytes.end - new_bytes.start <= 512 && old_rows.end - old_rows.start <= 8 && new_rows.end - new_rows.start <= 8
}

// Interned tokens are represented by their owned string values at the external
// boundary. Offsets and callback order are identical to Rust's interned input.
pub fn (engine &Engine) diff_internal(before &[]string, after &[]string) []DiffChange {
	mut old_offset := 0
	mut new_offset := 0
	mut old_token_ix := 0
	mut new_token_ix := 0
	mut changes := []DiffChange{}
	for hunk in engine.hooks.histogram(before, after) {
		old_tokens := hunk.before
		new_tokens := hunk.after
		old_offset += token_len(before, old_token_ix, old_tokens.start)
		new_offset += token_len(after, new_token_ix, new_tokens.start)
		old_len := token_len(before, old_tokens.start, old_tokens.end)
		new_len := token_len(after, new_tokens.start, new_tokens.end)
		old_bytes := ByteRange{ start: old_offset, end: old_offset + old_len }
		new_bytes := ByteRange{ start: new_offset, end: new_offset + new_len }
		old_token_ix = old_tokens.end
		new_token_ix = new_tokens.end
		old_offset = old_bytes.end
		new_offset = new_bytes.end
		changes << DiffChange{ old_bytes: old_bytes, new_bytes: new_bytes, old_rows: old_tokens, new_rows: new_tokens }
	}
	return changes
}

pub fn tokenize_chars(text &string) []string {
	mut result := []string{}
	mut start := 0
	for character in text.runes() {
		len := character.str().len
		result << (*text)[start..start + len]
		start += len
	}
	return result
}

pub fn token_len(tokens &[]string, start int, end int) int {
	mut result := 0
	for i in start .. end { result += (*tokens)[i].len }
	return result
}

pub fn (engine &Engine) apply_diff_to_string_lenient(diff &string, text &string) string {
	hunks := parse_diff_hunks(diff)
	mut result := text.clone()
	for hunk in hunks {
		hunk_diff := '--- a/file\n+++ b/file\n' + format_hunk(&hunk)
		if updated := engine.hooks.apply_diff(&hunk_diff, &result) { result = updated }
	}
	return result
}

pub struct ParsedHunk {
pub mut:
	old_start u32
	old_count u32
	new_start u32
	new_count u32
	lines     []HunkLine
}

pub enum HunkKind {
	context
	addition
	deletion
}

pub struct HunkLine {
pub:
	kind HunkKind
	text string
}

pub struct HunkHeader {
pub:
	old_start u32
	old_count u32
	new_start u32
	new_count u32
}

pub fn parse_hunk_header(line &string) ?HunkHeader {
	if !line.starts_with('@@ -') { return none }
	rest := (*line)[4..]
	old_end := rest.index(' ') or { return none }
	old_part := rest[..old_end]
	new_rest := rest[old_end + 1..]
	if !new_rest.starts_with('+') { return none }
	new_end := new_rest.index(' @@') or { return none }
	new_part := new_rest[1..new_end]
	old_start, old_count := parse_hunk_range(&old_part) or { return none }
	new_start, new_count := parse_hunk_range(&new_part) or { return none }
	return HunkHeader{ old_start: old_start, old_count: old_count, new_start: new_start, new_count: new_count }
}

fn parse_hunk_range(part &string) ?(u32, u32) {
	if comma := part.index(',') {
		start := parse_u32(&(*part)[..comma]) or { return none }
		count := parse_u32(&(*part)[comma + 1..]) or { return none }
		return start, count
	}
	start := parse_u32(part) or { return none }
	return start, u32(1)
}

fn parse_u32(text &string) ?u32 {
	if text.len == 0 { return none }
	start := if text.starts_with('+') { 1 } else { 0 }
	if start == text.len { return none }
	for c in (*text)[start..] { if c < `0` || c > `9` { return none } }
	value := strconv.parse_uint(*text, 10, 32) or { return none }
	return u32(value)
}

pub fn parse_diff_hunks(diff &string) []ParsedHunk {
	mut hunks := []ParsedHunk{}
	mut current := ParsedHunk{}
	mut active := false
	for line in rust_lines(diff) {
		if header := parse_hunk_header(&line) {
			if active { hunks << take_hunk(mut current) }
			current = ParsedHunk{ old_start: header.old_start, old_count: header.old_count, new_start: header.new_start, new_count: header.new_count }
			active = true
		} else if active {
			if line.starts_with('+') {
				current.lines << HunkLine{ kind: .addition, text: line[1..] }
			} else if line.starts_with('-') {
				current.lines << HunkLine{ kind: .deletion, text: line[1..] }
			} else if line.starts_with(' ') {
				current.lines << HunkLine{ kind: .context, text: line[1..] }
			} else if line.len == 0 {
				current.lines << HunkLine{ kind: .context }
			}
		}
	}
	if active { hunks << take_hunk(mut current) }
	return hunks
}

fn take_hunk(mut source ParsedHunk) ParsedHunk {
	mut lines := []HunkLine{cap: source.lines.len}
	for line in source.lines { lines << HunkLine{ kind: line.kind, text: line.text.clone() } }
	return ParsedHunk{ old_start: source.old_start, old_count: source.old_count, new_start: source.new_start, new_count: source.new_count, lines: lines }
}

pub fn format_hunk(hunk &ParsedHunk) string {
	mut result := '@@ -${hunk.old_start},${hunk.old_count} +${hunk.new_start},${hunk.new_count} @@\n'
	for line in hunk.lines {
		prefix := match line.kind {
			.context { ' ' }
			.addition { '+' }
			.deletion { '-' }
		}
		result += prefix + line.text + '\n'
	}
	return result
}

pub fn filter_diff_hunks_by_excerpt(diff &string, excerpt_start_row u32, excerpt_row_count u32) (string, int) {
	hunks := parse_diff_hunks(diff)
	excerpt_start := excerpt_start_row
	excerpt_end := excerpt_start_row + excerpt_row_count
	mut filtered_hunks := []ParsedHunk{}
	mut cumulative_line_offset := 0
	for hunk in hunks {
		hunk_start := saturating_sub(hunk.new_start, 1)
		hunk_end := hunk_start + hunk.new_count
		additions, deletions := count_changes(&hunk)
		delta := int(additions) - int(deletions)
		if hunk_end <= excerpt_start {
			cumulative_line_offset += delta
			continue
		}
		if hunk_start >= excerpt_end { continue }
		mut filtered_lines := []HunkLine{}
		mut current_row := hunk_start
		mut old_count := u32(0)
		mut new_count := u32(0)
		mut first_row := ?u32(none)
		for line in hunk.lines {
			if current_row >= excerpt_start && current_row < excerpt_end {
				if first_row == none { first_row = current_row }
				filtered_lines << HunkLine{ kind: line.kind, text: line.text.clone() }
				match line.kind {
					.context {
						old_count++
						new_count++
					}
					.addition { new_count++ }
					.deletion { old_count++ }
				}
			}
			if line.kind != .deletion { current_row++ }
		}
		if filtered_lines.len > 0 {
			first := first_row or { excerpt_start }
			start := first - excerpt_start + 1
			filtered_hunks << ParsedHunk{ old_start: start, old_count: old_count, new_start: start, new_count: new_count, lines: filtered_lines }
		}
		cumulative_line_offset += delta
	}
	mut result := ''
	for hunk in filtered_hunks { result += format_hunk(&hunk) }
	return result, cumulative_line_offset
}

pub fn (engine &Engine) compute_excerpt_aware_reversal_overlap(edit_history_diffs &[]string, excerpt_content &string, excerpt_start_row u32, predicted_content &string) ReversalOverlap {
	mut current_content := excerpt_content.clone()
	mut current_excerpt_start_row := excerpt_start_row
	for i := edit_history_diffs.len - 1; i >= 0; i-- {
		diff := &(*edit_history_diffs)[i]
		if diff.len == 0 { continue }
		current_rows := u32(rust_lines(&current_content).len)
		filtered, _ := filter_diff_hunks_by_excerpt(diff, current_excerpt_start_row, if current_rows > 0 {
			current_rows
		} else {
			u32(1)
		})
		if filtered.len == 0 {
			current_excerpt_start_row = shift_excerpt_start(diff, current_excerpt_start_row)
			continue
		}
		with_headers := '--- a/file\n+++ b/file\n' + filtered
		reversed := reverse_diff(&with_headers)
		if updated := engine.hooks.apply_diff(&reversed, &current_content) {
			current_content = updated
		} else {
			continue
		}
		current_excerpt_start_row = shift_excerpt_start(diff, current_excerpt_start_row)
	}
	return engine.compute_reversal_overlap(&current_content, excerpt_content, predicted_content)
}

fn shift_excerpt_start(diff &string, starting_row u32) u32 {
	mut row := starting_row
	for hunk in parse_diff_hunks(diff) {
		hunk_end := saturating_sub(hunk.new_start, 1) + hunk.new_count
		if hunk_end <= row {
			additions, deletions := count_changes(&hunk)
			if additions >= deletions {
				row = saturating_sub(row, additions - deletions)
			} else {
				row += deletions - additions
			}
		}
	}
	return row
}

fn count_changes(hunk &ParsedHunk) (u32, u32) {
	mut additions := u32(0)
	mut deletions := u32(0)
	for line in hunk.lines {
		if line.kind == .addition {
			additions++
		} else if line.kind == .deletion {
			deletions++
		}
	}
	return additions, deletions
}

pub fn reverse_diff(diff &string) string {
	mut result_lines := []string{}
	for line in rust_lines(diff) {
		if line.starts_with('--- ') {
			result_lines << '+++ ' + line[4..]
		} else if line.starts_with('+++ ') {
			result_lines << '--- ' + line[4..]
		} else if line.starts_with('+') && !line.starts_with('+++') {
			result_lines << '-' + line[1..]
		} else if line.starts_with('-') && !line.starts_with('---') {
			result_lines << '+' + line[1..]
		} else {
			result_lines << line.clone()
		}
	}
	mut result := result_lines.join('\n')
	if diff.ends_with('\n') { result += '\n' }
	return result
}

pub struct GranularEdit {
pub:
	range    ByteRange
	old_text string
	new_text string
}

pub fn (engine &Engine) compute_granular_edits(old_text &string, new_text &string) []GranularEdit {
	mut result := []GranularEdit{}
	for edit in engine.text_diff(old_text, new_text) {
		result << GranularEdit{ range: edit.range, old_text: (*old_text)[edit.range.start..edit.range.end], new_text: edit.replacement.get().clone() }
	}
	return result
}

pub struct HistoryAdditionRange {
pub:
	range_in_current ByteRange
}

pub struct HistoryDeletionRange {
pub:
	deleted_text        string
	position_in_current int
}

pub fn compute_history_addition_ranges(history_edits &[]GranularEdit) []HistoryAdditionRange {
	mut result := []HistoryAdditionRange{}
	mut offset_delta := 0
	for edit in history_edits {
		if edit.new_text.len > 0 {
			start := edit.range.start + offset_delta
			result << HistoryAdditionRange{ range_in_current: ByteRange{ start: start, end: start + edit.new_text.len } }
		}
		offset_delta += edit.new_text.len - edit.old_text.len
	}
	return result
}

pub fn compute_history_deletion_ranges(history_edits &[]GranularEdit) []HistoryDeletionRange {
	mut result := []HistoryDeletionRange{}
	mut offset_delta := 0
	for edit in history_edits {
		if edit.old_text.len > 0 {
			result << HistoryDeletionRange{ deleted_text: edit.old_text.clone(), position_in_current: edit.range.start + offset_delta }
		}
		offset_delta += edit.new_text.len - edit.old_text.len
	}
	return result
}

pub struct ReversalOverlap {
pub:
	chars_reversing_user_edits int
	total_chars_in_prediction  int
}

pub fn (overlap &ReversalOverlap) ratio() f32 {
	return if overlap.total_chars_in_prediction == 0 {
		f32(0)
	} else {
		f32(overlap.chars_reversing_user_edits) / f32(overlap.total_chars_in_prediction)
	}
}

// Normalize edits where old_text appears as a subsequence within new_text (extension),
// or where new_text appears as a subsequence within old_text (reduction).
// For extensions: when the user's text is preserved (in order) within the prediction,
// we only count the newly inserted characters, not the preserved ones.
// E.g., "epr" → "eprintln!()" becomes 8 inserted chars ("intln!()")
// E.g., "test_my_function" → "a_test_for_my_special_function_plz" becomes 18 inserted chars
// For reductions: when the prediction's text is preserved (in order) within the original,
// we only count the deleted characters, not the preserved ones.
// E.g., "ifrom" → "from" becomes 1 deleted char ("i")
pub fn (engine &Engine) normalize_extension_edits(edits []GranularEdit) []GranularEdit {
	mut result := []GranularEdit{}
	for index in 0 .. edits.len {
		edit := &edits[index]
		if edit.old_text.len == 0 || edit.new_text.len == 0 {
			result << GranularEdit{ range: edit.range, old_text: edit.old_text.clone(), new_text: edit.new_text.clone() }
			continue
		}
		if normalized := engine.normalized_character_edits(edit) {
			result << normalized
		} else {
			// Otherwise, keep the original edit (mixed changes).
			result << GranularEdit{ range: edit.range, old_text: edit.old_text.clone(), new_text: edit.new_text.clone() }
		}
	}
	return result
}

fn (engine &Engine) normalized_character_edits(edit &GranularEdit) ?[]GranularEdit {
	// Use character-wise diff to find exact byte ranges of changes.
	char_edits := engine.char_diff(&edit.old_text, &edit.new_text)
	mut all_deletions := char_edits.len > 0
	mut all_insertions := char_edits.len > 0
	for change in char_edits {
		if change.range.start == change.range.end || change.replacement.len != 0 {
			all_deletions = false
		}
		if change.range.start != change.range.end || change.replacement.len == 0 {
			all_insertions = false
		}
	}
	if !all_deletions && !all_insertions { return none }
	mut result := []GranularEdit{}
	for change in char_edits {
		result << GranularEdit{ range: ByteRange{ start: edit.range.start + change.range.start, end: edit.range.start + change.range.end }, old_text: edit.old_text[change.range.start..change.range.end], new_text: change.replacement.clone() }
	}
	return result
}

pub fn (engine &Engine) compute_reversal_overlap(original_content &string, current_content &string, predicted_content &string) ReversalOverlap {
	history_edits := engine.normalize_extension_edits(engine.compute_granular_edits(original_content, current_content))
	prediction_edits := engine.normalize_extension_edits(engine.compute_granular_edits(current_content, predicted_content))
	additions := compute_history_addition_ranges(&history_edits)
	deletions := compute_history_deletion_ranges(&history_edits)
	reversed_additions := compute_reversed_additions(&additions, &prediction_edits)
	restored_deletions := compute_restored_deletions(&deletions, &prediction_edits)
	mut total := 0
	for edit in prediction_edits { total += edit.new_text.runes().len + edit.old_text.runes().len }
	return ReversalOverlap{ chars_reversing_user_edits: reversed_additions + restored_deletions, total_chars_in_prediction: total }
}

pub fn compute_reversed_additions(history_addition_ranges &[]HistoryAdditionRange, prediction_edits &[]GranularEdit) int {
	mut reversed_chars := 0
	for pred_edit in prediction_edits {
		for addition in history_addition_ranges {
			start := max_int(pred_edit.range.start, addition.range_in_current.start)
			end := min_int(pred_edit.range.end, addition.range_in_current.end)
			if start < end {
				relative_start := start - pred_edit.range.start
				relative_end := end - pred_edit.range.start
				reversed_chars += pred_edit.old_text[relative_start..relative_end].runes().len
			}
		}
	}
	return reversed_chars
}

pub fn compute_restored_deletions(history_deletion_ranges &[]HistoryDeletionRange, prediction_edits &[]GranularEdit) int {
	mut restored := 0
	for pred_edit in prediction_edits {
		if pred_edit.new_text.len == 0 { continue }
		for deletion in history_deletion_ranges {
			if (deletion.position_in_current >= pred_edit.range.start && deletion.position_in_current < pred_edit.range.end) || deletion.position_in_current == pred_edit.range.start {
				restored += compute_lcs_length(&deletion.deleted_text, &pred_edit.new_text)
			}
		}
	}
	return restored
}

pub fn compute_lcs_length(a &string, b &string) int {
	a_chars := a.runes()
	b_chars := b.runes()
	m := a_chars.len
	n := b_chars.len
	if m == 0 || n == 0 { return 0 }
	mut rows := [][]int{len: 2, init: []int{len: n + 1}}
	mut previous := 0
	mut current := 1
	for i in 1 .. m + 1 {
		for j in 1 .. n + 1 {
			rows[current][j] = if a_chars[i - 1] == b_chars[j - 1] {
				rows[previous][j - 1] + 1
			} else {
				max_int(rows[previous][j], rows[current][j - 1])
			}
		}
		// Swap row roles by scalar index; each row retains its independent owner.
		previous, current = current, previous
		for j in 0 .. n + 1 { rows[current][j] = 0 }
	}
	return rows[previous][n]
}

// External zeta_prompt Event currently has the BufferChange variant used here.
pub struct Event {
pub:
	path      string
	diff      string
	predicted bool
}

pub struct EventRef['a] {
pub:
	event &'a Event
}

pub fn filter_edit_history_by_path['a](history &'a []arc.Arc[Event], cursor_path &string) []EventRef['a] {
	mut result := []EventRef['a]{}
	cursor_components := path_components(cursor_path)
	for i in 0 .. history.len {
		event := (*history)[i].get()
		components := path_components(&event.path)
		matches := components == cursor_components || (components.len > 0 && components[1..] == cursor_components)
		if matches { result << EventRef['a]{ event: event } }
	}
	return result
}

pub fn extract_diff_from_event['a](event &'a Event) &'a string { return &event.diff }

pub fn is_predicted_event(event &Event) bool { return event.predicted }

pub fn (engine &Engine) compute_prediction_reversal_ratio_from_history(current_content &string, edit_history &[]arc.Arc[Event], excerpt_start_row ?u32, predicted_content &string, cursor_path &string) f32 {
	events := filter_edit_history_by_path(edit_history, cursor_path)
	if events.len == 0 { return 0 }
	most_recent := events[events.len - 1].event
	if is_predicted_event(most_recent) { return 0 }
	diff := extract_diff_from_event(most_recent)
	if diff.len == 0 { return 0 }
	if row := excerpt_start_row {
		diffs := [diff.clone()]
		overlap := engine.compute_excerpt_aware_reversal_overlap(&diffs, current_content, row, predicted_content)
		return overlap.ratio()
	}
	reversed := reverse_diff(diff)
	with_headers := '--- a/file\n+++ b/file\n' + reversed
	original := engine.hooks.apply_diff(&with_headers, current_content) or { engine.apply_diff_to_string_lenient(&reversed, current_content) }
	overlap := engine.compute_reversal_overlap(&original, current_content, predicted_content)
	return overlap.ratio()
}

// Rust str.lines() skips a trailing newline and strips CR only as part of CRLF.
fn rust_lines(text &string) []string {
	if text.len == 0 { return []string{} }
	mut result := []string{}
	mut start := 0
	for i, byte in *text {
		if byte == `\n` {
			end := if i > start && (*text)[i - 1] == `\r` { i - 1 } else { i }
			result << (*text)[start..end]
			start = i + 1
		}
	}
	if start < text.len { result << (*text)[start..] }
	return result
}

// The standalone Path adapter follows Unix std::path::Components: repeated
// separators and interior '.' components disappear, a leading root/dot remains.
fn path_components(path &string) []string {
	mut result := []string{}
	if path.starts_with('/') {
		result << '/'
	} else if *path == '.' || path.starts_with('./') {
		result << '.'
	}
	for part in path.split('/') {
		if part.len == 0 || part == '.' { continue }
		result << part.clone()
	}
	return result
}

fn min_int(a int, b int) int { return if a < b { a } else { b } }

fn max_int(a int, b int) int { return if a > b { a } else { b } }

fn saturating_sub(a u32, b u32) u32 { return if a < b { u32(0) } else { a - b } }
