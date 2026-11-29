// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from git_panel.rs:1183-1271,4567-4759.
module gitpanel

pub struct TruncatedPatch implements IClone {
pub mut:
	header        string
	hunks         []string
	hunks_to_keep int
}

pub fn TruncatedPatch.from_unified_diff(patch_str string) ?TruncatedPatch {
	lines := patch_str.split_into_lines()
	if lines.len < 2 { return none }
	header := '${lines[0]}\n${lines[1]}\n'
	mut hunks := []string{}
	mut current := ''
	for line in lines[2..] {
		if line.starts_with('@@') {
			if current.len > 0 { hunks << current.clone() }
			current = '${line}\n'
		} else if current.len > 0 {
			current += '${line}\n'
		}
	}
	if current.len > 0 { hunks << current.clone() }
	if hunks.len == 0 { return none }
	count := hunks.len
	return TruncatedPatch{ header: header, hunks: hunks, hunks_to_keep: count }
}

pub fn (p &TruncatedPatch) calculate_size() int {
	mut size := p.header.len
	for i, hunk in p.hunks { if i < p.hunks_to_keep { size += hunk.len } }
	return size
}

pub fn (p &TruncatedPatch) to_string() string {
	mut out := p.header.clone()
	for i, hunk in p.hunks { if i < p.hunks_to_keep { out += hunk } }
	skipped := p.hunks.len - p.hunks_to_keep
	if skipped > 0 {
		out += '[...skipped ${skipped} hunks...]\n'
	}
	return out
}

pub struct EntryMenuTitles implements IClone {
pub mut:
	copy_path          string
	copy_relative_path string
	open_diff          string
	open_file_diff     string
	view_file          string
	view_file_history  string
}

pub fn EntryMenuTitles.new(file_count int) EntryMenuTitles {
	plural := file_count > 1
	return EntryMenuTitles{
		copy_path:          if plural { 'Copy Paths' } else { 'Copy Path' }
		copy_relative_path: if plural { 'Copy Relative Paths' } else { 'Copy Relative Path' }
		open_diff:          if plural { 'Open Diffs' } else { 'Open Diff' }
		open_file_diff:     if plural { 'Open File Diffs' } else { 'Open File Diff' }
		view_file:          if plural { 'View Files' } else { 'View File' }
		view_file_history:  if plural { 'View File Histories' } else { 'View File History' }
	}
}

pub fn GitPanel.split_patch(patch string) []string {
	mut result := []string{}
	mut current := ''
	for line in patch.split_into_lines() {
		if line.starts_with('---') && current.len > 0 {
			result << current.trim_right('\n')
			current = ''
		}
		current += '${line}\n'
	}
	if current.len > 0 { result << current.trim_right('\n') }
	return result
}

pub fn GitPanel.truncate_iteratively(patch string, max_bytes int) string {
	if patch.len <= max_bytes { return patch.clone() }
	mut infos := []TruncatedPatch{}
	for piece in GitPanel.split_patch(patch) {
		if parsed := TruncatedPatch.from_unified_diff(piece) { infos << parsed.clone() }
	}
	if infos.len == 0 { return patch.clone() }
	mut current_size := 0
	for info in infos { current_size += info.calculate_size() }
	for current_size > max_bytes {
		mut index := -1
		mut maximum := 1
		for i, info in infos {
			// Rust Iterator::max_by_key retains the last equally large entry.
			if info.hunks_to_keep > 1 && info.hunks_to_keep >= maximum {
				index = i
				maximum = info.hunks_to_keep
			}
		}
		if index < 0 { break }
		before := infos[index].calculate_size()
		infos[index].hunks_to_keep--
		after := infos[index].calculate_size()
		current_size -= if before > after { before - after } else { 0 }
	}
	mut pieces := []string{}
	for info in infos { pieces << info.to_string() }
	return pieces.join('\n')
}

pub fn GitPanel.compress_commit_diff(diff_text string, max_bytes int) string {
	if diff_text.len <= max_bytes { return diff_text.clone() }
	mut compressed := ''
	for line in diff_text.split_into_lines() {
		if line.len > 256 {
			mut boundary := 256
			// Match floor_char_boundary: never split a UTF-8 continuation byte.
			for boundary > 0 && (line[boundary] & 0xc0) == 0x80 { boundary-- }
			compressed += '${line[..boundary]}...[truncated]\n'
		} else {
			compressed += '${line}\n'
		}
	}
	if compressed.len <= max_bytes { return compressed }
	return GitPanel.truncate_iteratively(compressed, max_bytes)
}

pub fn GitPanel.build_commit_message_prompt(prompt string, user_agents_md ?string, rules_content ?string, instructions ?string, recent_commit_messages []string, subject string, diff_text string) string {
	mut result := prompt.clone()
	if rules := user_agents_md {
		result += '\n\nThe user has provided the following rules that you should follow when writing the commit message. Project-specific rules may override these instructions when they conflict:\n<rules>\n${rules}\n</rules>\n'
	}
	if rules := rules_content {
		result += '\n\nThe user has provided the following rules specific to this project that you should follow when writing the commit message:\n<project_rules>\n${rules}\n</project_rules>\n'
	}
	if value := instructions {
		if value.trim_space().len > 0 {
			result += '\n\nThe user has provided the following instructions for writing commit messages that you should follow:\n<commit_message_instructions>\n${value}\n</commit_message_instructions>\n'
		}
	}
	if recent_commit_messages.len > 0 {
		mut messages := []string{}
		for index, message in recent_commit_messages {
			messages << 'Commit ${index + 1}:\n${message.trim_space()}'
		}
		result += '\n\nUse the following recent commit messages only as style examples. Keep the generated message consistent with them:\n<recent_commit_messages>\n${messages.join('\n\n---\n\n')}\n</recent_commit_messages>\n'
	}
	if subject.trim_space().len > 0 { result += "\nHere is the user's subject line:\n${subject}" }
	return '${result}\nHere are the changes in this commit:\n${diff_text}'
}
