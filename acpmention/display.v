// SPDX-License-Identifier: GPL-3.0-or-later
module acpmention

import json2
import strings

fn basename(path &string) string {
	normal := path.replace('\\', '/').trim_right('/')
	if at := normal.last_index('/') { return normal[at + 1..] }
	return normal.clone()
}

pub fn (mention &MentionUri) name() string {
	return match mention.kind {
		.file, .directory { basename(&mention.path) }
		.pasted_image, .symbol, .thread, .rule, .skill { mention.label.clone() }
		.diagnostics { 'Diagnostics' }
		.terminal_selection {
			if mention.line_count == 1 {
				'Terminal (1 line)'
			} else {
				'Terminal (${mention.line_count} lines)'
			}
		}
		.git_diff { 'Branch Diff (${mention.base_ref})' }
		.merge_conflict { 'Merge Conflict (${basename(&mention.path)})' }
		.selection {
			selection_name(if mention.has_path { ?string(mention.path.clone()) } else { none }, mention.line_range)
		}
		.fetch { mention.url.clone() }
	}
}

// detail 0 returns the base name. Higher levels reveal parent path components
// or the skill source until the display reaches a fixed point; the caller's
// disambiguation utility determines the necessary level.
pub fn (mention &MentionUri) disambiguated_name(detail int, host &PathHost) string {
	if detail == 0 { return mention.name() }
	if mention.kind == .skill {
		// Must match SkillSource.display_label() in agent_skills.
		return '${mention.label} (${if mention.source == '' { 'global' } else { mention.source }})'
	}
	if mention.kind in [.file, .directory] { return host.path_suffix(&mention.path, detail) }
	return mention.name()
}

pub fn (mention &MentionUri) tooltip_text() ?string {
	if mention.kind in [.file, .directory, .skill] { return mention.path.clone() }
	if mention.kind == .symbol || (mention.kind == .selection && mention.has_path) {
		return '${mention.path}:${mention.line_range.start}-${mention.line_range.end}'
	}
	return none
}

pub fn (mention &MentionUri) icon_path(host &IconHost) string {
	icon := match mention.kind {
		.file {
			if path := host.file_icon(&mention.path) { return path }
			IconName.file
		}
		.directory {
			if path := host.folder_icon(false, &mention.path) { return path }
			IconName.folder
		}
		.pasted_image { IconName.image }
		.symbol { IconName.code }
		.thread { IconName.thread }
		.rule, .selection { IconName.reader }
		.diagnostics { IconName.warning }
		.terminal_selection { IconName.terminal }
		.fetch { IconName.tool_web }
		.git_diff { IconName.git_branch }
		.merge_conflict { IconName.git_merge_conflict }
		.skill { IconName.sparkle }
	}
	return host.icon_path(icon)
}

fn encode_query(text &string) string {
	mut output := strings.new_builder(text.len)
	for byte in text.bytes() {
		if byte.is_alnum() || byte in [`*`, `-`, `.`, `_`] {
			output.write_u8(byte)
		} else if byte == ` ` {
			output.write_u8(`+`)
		} else {
			output.write_string('%${byte:02X}')
		}
	}
	return output.str()
}

fn encode_path(text &string, file bool) string {
	mut output := strings.new_builder(text.len + 1)
	if !text.starts_with('/') { output.write_u8(`/`) }
	for byte in text.bytes() {
		if byte == `\\` && file {
			output.write_u8(`/`)
		} else if byte <= 32 || byte >= 127 || byte in [`"`, `#`, `<`, `>`, `?`, u8(96), `{`, `}`] {
			output.write_string('%${byte:02X}')
		} else {
			output.write_u8(byte)
		}
	}
	return output.str()
}

fn rule_uuid(raw &string) string {
	value := json2.decode[json2.Any](*raw) or { return '' }
	object := value.as_map()
	user := object['User'] or { return '' }
	user_object := user.as_map()
	uuid := user_object['uuid'] or { return '' }
	if uuid is string { return uuid.clone() }
	return ''
}

pub fn (mention &MentionUri) to_uri() string {
	match mention.kind {
		.file { return 'file://${encode_path(&mention.path, true)}' }
		.directory {
			mut path := mention.path.clone()
			if !path.ends_with('/') && !path.ends_with('\\') { path += '/' }
			return 'file://${encode_path(&path, true)}'
		}
		.pasted_image { return 'zed:///agent/pasted-image?name=${encode_query(&mention.label)}' }
		.symbol {
			return 'file://${encode_path(&mention.path, true)}?symbol=${encode_query(&mention.label)}#L${mention.line_range.start + 1}:${mention.line_range.end + 1}'
		}
		.selection {
			mut url := if mention.has_path {
				'file://${encode_path(&mention.path, true)}'
			} else {
				'zed:///agent/untitled-buffer'
			}
			if column := mention.column { url += '?column=${column + 1}' }
			return '${url}#L${mention.line_range.start + 1}:${mention.line_range.end + 1}'
		}
		.thread {
			path := '/agent/thread/${mention.thread_id}'
			return 'zed://${encode_path(&path, false)}?name=${encode_query(&mention.label)}'
		}
		.rule {
			path := '/agent/rule/${rule_uuid(&mention.rule_id_json)}'
			return 'zed://${encode_path(&path, false)}?name=${encode_query(&mention.label)}'
		}
		.diagnostics {
			mut pairs := []string{}
			if mention.include_warnings { pairs << 'include_warnings=true' }
			if !mention.include_errors { pairs << 'include_errors=false' }
			return 'zed:///agent/diagnostics' + if pairs.len > 0 {
				'?' + pairs.join('&')
			} else {
				''
			}
		}
		.fetch { return mention.url.clone() }
		.terminal_selection { return 'zed:///agent/terminal-selection?lines=${mention.line_count}' }
		.git_diff { return 'zed:///agent/git-diff?base=${encode_query(&mention.base_ref)}' }
		.merge_conflict { return 'zed:///agent/merge-conflict?path=${encode_query(&mention.path)}' }
		.skill {
			return 'zed:///agent/skill?name=${encode_query(&mention.label)}&source=${encode_query(&mention.source)}&path=${encode_query(&mention.path)}'
		}
	}
}

pub fn selection_name(path ?string, range LineRange) string {
	name := if value := path { basename(&value) } else { 'Untitled' }
	return '${name} (${range.start + 1}:${range.end + 1})'
}

// A zero-based inclusive range becomes a one-based path suffix (:5 or :5-9).
pub fn line_range_suffix(range LineRange) string {
	if range.start == range.end { return ':${range.start + 1}' }
	return ':${range.start + 1}-${range.end + 1}'
}
