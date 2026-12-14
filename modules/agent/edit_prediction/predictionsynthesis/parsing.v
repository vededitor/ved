// SPDX-License-Identifier: GPL-3.0-or-later
module predictionsynthesis

import modules.agent.edit_prediction.reorderpatch
import strings

pub fn repo_name_from_url(url &string) string {
	parts := url.split('/')
	last := if parts.len > 0 { parts[parts.len - 1] } else { *url }
	mut end := last.len
	for end >= 4 && last[end - 4..end] == '.git' { end -= 4 }
	return last[..end].clone()
}

pub fn truncate_message(message &string, max_len int) string {
	lines := reorderpatch.source_lines(message)
	if lines.len == 0 { return '' }
	first := &lines[0]
	if first.len <= max_len { return first.clone() }
	assert max_len >= 3
	end := max_len - 3
	assert end == first.len || ((*first)[end] & 0xc0) != 0x80, 'Rust string slice must end at a UTF-8 boundary'
	return '${(*first)[..end]}...'
}

pub fn should_skip_commit(commit &CommitInfo) bool {
	mut count := 0
	for line in reorderpatch.source_lines(&commit.diff) {
		if line.starts_with('+') || line.starts_with('-') { count++ }
	}
	return count < 30 || count > 1000 || is_non_code_commit(commit) || is_rename_commit(commit)
}

pub fn is_non_code_commit(commit &CommitInfo) bool {
	extensions := ['.md', '.txt', '.json', '.yaml', '.yml', '.toml', '.lock', '.svg', '.png', '.jpg',
		'.gif', '.ico', '.woff', '.ttf', '.eot']
	mut found := false
	for line in reorderpatch.source_lines(&commit.diff) {
		if !line.starts_with('+++ b/') && !line.starts_with('--- a/') { continue }
		found = true
		path := &line[6..]
		mut non_code := false
		for extension in extensions {
			if path.ends_with(extension) {
				non_code = true
				break
			}
		}
		if !non_code { return false }
	}
	return found
}

pub fn is_rename_commit(commit &CommitInfo) bool {
	return commit.diff.contains('similarity index') || commit.diff.contains('rename from') || commit.diff.contains('rename to')
}

pub fn parse_claude_response(response &string) !OptionalClaudeResponse {
	// Check for NO_PATTERN
	if response.contains('NO_PATTERN:') { return OptionalClaudeResponse{} }
	// Parse NAME
	mut name := 'unnamed example'.to_owned()
	for line in reorderpatch.source_lines(response) {
		if line.starts_with('NAME:') {
			name = line[5..].trim_space()
			break
		}
	}
	// Parse ANALYSIS section (Claude's planning) - this is the primary reasoning
	start := 'ANALYSIS:'
	ends := ['NAME:', 'REASONING:', 'EDIT_HISTORY:', 'EXPECTED_PATCH:']
	reasoning := extract_section(response, &start, &ends) or { ''.to_owned() }
	history_marker := 'EDIT_HISTORY:'
	patch_marker := 'EXPECTED_PATCH:'
	// Parse EDIT_HISTORY diff block
	history := extract_diff_block(response, &history_marker)!
	// Parse EXPECTED_PATCH diff block
	patch := extract_diff_block(response, &patch_marker)!
	if history.len == 0 { return error('No edit history hunks found in response') }
	if patch.len == 0 { return error('No expected patch hunks found in response') }
	return OptionalClaudeResponse{ values: [ClaudeResponse{ name: name, reasoning: reasoning, edit_history_hunks: history, expected_patch_hunks: patch }] }
}

pub fn extract_section(text &string, start_marker &string, end_markers &[]string) ?string {
	start := text.index(*start_marker)? + start_marker.len
	mut end := text.len
	rest := &(*text)[start..]
	for marker in *end_markers {
		if index := rest.index(marker) {
			if start + index < end { end = start + index }
		}
	}
	return (*text)[start..end].trim_space()
}

pub fn extract_diff_block(text &string, section_marker &string) ![]string {
	start := text.index(*section_marker) or { return error('Section ${*section_marker} not found') }
	after := &(*text)[start + section_marker.len..]
	// Find where the next major section starts (to bound our search)
	mut end := after.len
	for marker in ['EXPECTED_PATCH:', '## '] {
		if marker == *section_marker { continue }
		if index := after.index(marker) {
			if index < end { end = index }
		}
	}
	content := &(*after)[..end]
	// Collect all ```diff blocks in this section
	mut hunks := []string{}
	mut search := 0
	for search <= content.len {
		rest := &(*content)[search..]
		relative := rest.index('```diff') or { break }
		absolute := search + relative
		block := &(*content)[absolute..]
		block_start := if newline := block.index('\n') { absolute + newline + 1 } else { absolute }
		block_content := &(*content)[block_start..]
		if closing := block_content.index('```') {
			block_end := block_start + closing
			body := (*content)[block_start..block_end].trim_space()
			// Split this block into hunks (in case multiple hunks in one block)
			hunks << split_into_hunks(&body)
			search = block_end + 3
		} else {
			break
		}
	}
	if hunks.len == 0 { return error('No diff blocks found in section ${*section_marker}') }
	return hunks
}

/// Split a diff block into individual hunks, preserving file headers
pub fn split_into_hunks(diff &string) []string {
	mut hunks := []string{}
	mut header := ''
	mut have_header := false
	mut current := []string{}
	mut in_hunk := false
	for line in reorderpatch.source_lines(diff) {
		if line.starts_with('--- a/') || line.starts_with('--- /') {
			// Start of file header - flush previous hunk
			if in_hunk && current.len > 0 {
				hunks << joined_hunk(&header, have_header, &current)
				current.clear()
			}
			header = line.clone()
			have_header = true
			in_hunk = false
		} else if line.starts_with('+++ b/') || line.starts_with('+++ /') {
			if have_header { header += '\n' + line }
		} else if line.starts_with('@@ ') {
			// New hunk - flush previous
			if in_hunk && current.len > 0 {
				hunks << joined_hunk(&header, have_header, &current)
				current.clear()
			}
			current << line.clone()
			in_hunk = true
		} else if in_hunk {
			current << line.clone()
		}
	}
	// Flush final hunk
	if current.len > 0 { hunks << joined_hunk(&header, have_header, &current) }
	return hunks
}

fn joined_hunk(header &string, present bool, lines &[]string) string {
	joined := lines.join('\n')
	return if present { '${*header}\n${joined}' } else { joined.clone() }
}

/// Extract file path from a hunk (looks for --- a/path or +++ b/path)
pub fn extract_file_from_hunk(hunk &string) ?string {
	for line in reorderpatch.source_lines(hunk) {
		if line.starts_with('+++ b/') { return line[6..].clone() }
		if line.starts_with('--- a/') { return line[6..].clone() }
	}
	return none
}

/// Ensure a hunk has proper file headers
pub fn ensure_diff_header(hunk &string, path &string) string {
	if hunk.contains('--- a/') || hunk.contains('+++ b/') { return hunk.clone() }
	return '--- a/${*path}\n+++ b/${*path}\n${*hunk}'
}

/// Extract hunks for a specific file from a combined diff
pub fn extract_file_diff_from_combined(diff &string, target &string) string {
	mut output := strings.new_builder(diff.len)
	mut in_target := false
	mut have_header := false
	for line in reorderpatch.source_lines(diff) {
		if line.starts_with('--- a/') {
			in_target = line[6..] == *target
			if in_target {
				output.writeln(line)
				have_header = false
			}
		} else if line.starts_with('+++ b/') && in_target {
			output.writeln(line)
			have_header = true
		} else if in_target && have_header {
			if line.starts_with('--- a/') { break }
			output.writeln(line)
		}
	}
	return output.str()
}

/// Extract a cursor position excerpt from content around a byte offset.
/// Returns the excerpt and the cursor offset within the excerpt.
pub fn extract_cursor_excerpt(content &string, offset int) !(string, int) {
	assert offset >= 0 && offset <= content.len
	assert offset == content.len || ((*content)[offset] & 0xc0) != 0x80, 'Rust string slice must end at a UTF-8 boundary'
	// Find the line containing the cursor
	before := &(*content)[..offset]
	line_start := if newline := before.last_index('\n') { newline + 1 } else { 0 }
	after_cursor := &(*content)[offset..]
	line_end := if newline := after_cursor.index('\n') { offset + newline } else { content.len }
	// Get context lines before
	before_text := &(*content)[..line_start]
	lines_before := reorderpatch.source_lines(before_text)
	start := if lines_before.len > 3 { lines_before.len - 3 } else { 0 }
	// Get context lines after
	after_start := if line_end < content.len { line_end + 1 } else { line_end }
	after_text := &(*content)[after_start..]
	lines_after := reorderpatch.source_lines(after_text)
	end := if lines_after.len < 4 { lines_after.len } else { 4 }
	// The line containing the cursor
	line := &(*content)[line_start..line_end]
	column := offset - line_start
	// Build the excerpt
	mut excerpt := strings.new_builder(content.len)
	for index in start .. lines_before.len { excerpt.writeln(lines_before[index]) }
	// Track where cursor will be in the excerpt
	cursor := excerpt.len + column
	// Line containing cursor
	excerpt.writeln(*line)
	for index in 0 .. end { excerpt.writeln(lines_after[index]) }
	// Trim trailing newline
	joined := excerpt.str()
	return joined[..joined.len - 1].clone(), cursor
}

/// Get the line comment prefix for a file based on its extension
pub fn line_comment_prefix(path &string) string {
	parts := path.split('.')
	extension := if parts.len > 0 { parts[parts.len - 1] } else { '' }
	return match extension {
		'rs', 'c', 'cpp', 'cc', 'h', 'hpp', 'js', 'ts', 'tsx', 'jsx', 'go', 'java', 'swift', 'kt',
		'kts', 'scala', 'cs', 'm', 'mm', 'zig', 'v', 'd' {
			'//'
		}
		'py', 'rb', 'sh', 'bash', 'zsh', 'pl', 'pm', 'r', 'jl', 'yaml', 'yml', 'toml', 'coffee',
		'cr', 'ex', 'exs', 'elixir' {
			'#'
		}
		'lua', 'hs', 'sql' { '--' }
		'lisp', 'clj', 'cljs', 'scm', 'rkt', 'el' { ';' }
		'erl', 'hrl' { '%' }
		else { '//' }
	}
}

pub fn format_rejected_example(response &ClaudeResponse, reason &string) string {
	mut output := strings.new_builder(512)
	output.write_string('# Rejected Example\n\n')
	output.write_string('## Name\n\n${response.name}\n\n')
	output.write_string('## Reasoning\n\n${response.reasoning}\n\n')
	output.write_string('## Edit History Hunks\n\n```diff\n')
	for hunk in response.edit_history_hunks {
		output.write_string(hunk)
		output.write_string('\n\n')
	}
	output.write_string('```\n\n## Expected Patch Hunks\n\n```diff\n')
	for hunk in response.expected_patch_hunks {
		output.write_string(hunk)
		output.write_string('\n\n')
	}
	output.write_string('```\n\n## Rejection Reason\n\n${*reason}\n')
	return output.str()
}
