// SPDX-License-Identifier: GPL-3.0-or-later
module acpmention

import json2

// Preserve serde's externally tagged enum shape, including Rule's opaque id
// and Selection's omitted optional fields. Fields retain independently owned
// storage on deserialization.
pub fn (mention &MentionUri) to_json() string {
	range := '{"start":${mention.line_range.start},"end":${mention.line_range.end}}'
	match mention.kind {
		.file { return '{"File":{"abs_path":${json2.encode(mention.path)}}}' }
		.directory { return '{"Directory":{"abs_path":${json2.encode(mention.path)}}}' }
		.pasted_image { return '{"PastedImage":{"name":${json2.encode(mention.label)}}}' }
		.symbol {
			return '{"Symbol":{"abs_path":${json2.encode(mention.path)},"name":${json2.encode(mention.label)},"line_range":${range}}}'
		}
		.thread {
			return '{"Thread":{"id":${json2.encode(mention.thread_id)},"name":${json2.encode(mention.label)}}}'
		}
		.rule {
			id := if mention.rule_id_json == '' {
				default_deprecated_rule_id()
			} else {
				mention.rule_id_json.clone()
			}
			return '{"Rule":{"id":${id},"name":${json2.encode(mention.label)}}}'
		}
		.diagnostics {
			return '{"Diagnostics":{"include_errors":${mention.include_errors},"include_warnings":${mention.include_warnings}}}'
		}
		.selection {
			mut fields := ['"line_range":${range}']
			if mention.has_path { fields << '"abs_path":${json2.encode(mention.path)}' }
			if column := mention.column { fields << '"column":${column}' }
			return '{"Selection":{${fields.join(',')}}}'
		}
		.fetch { return '{"Fetch":{"url":${json2.encode(mention.url)}}}' }
		.terminal_selection { return '{"TerminalSelection":{"line_count":${mention.line_count}}}' }
		.git_diff { return '{"GitDiff":{"base_ref":${json2.encode(mention.base_ref)}}}' }
		.merge_conflict { return '{"MergeConflict":{"file_path":${json2.encode(mention.path)}}}' }
		.skill {
			return '{"Skill":{"name":${json2.encode(mention.label)},"source":${json2.encode(mention.source)},"skill_file_path":${json2.encode(mention.path)}}}'
		}
	}
}

fn required_string(fields &map[string]json2.Any, name string) !string {
	value := fields[name] or { return error('missing field ${name}') }
	if value is string { return value.clone() }
	return error('expected string ${name}')
}

fn required_u32(fields &map[string]json2.Any, name string) !u32 {
	value := fields[name] or { return error('missing field ${name}') }
	text := value.json_str()
	return unsigned(&text)
}

fn optional_bool(fields &map[string]json2.Any, name string, fallback bool) !bool {
	value := fields[name] or { return fallback }
	if value is bool { return value }
	return error('expected boolean ${name}')
}

pub fn from_json(text &string) !MentionUri {
	value := json2.decode[json2.Any](*text)!
	if value !is map[string]json2.Any { return error('expected mention object') }
	object := value.as_map()
	if object.len != 1 { return error('expected one mention variant') }
	for kind, payload in object {
		if payload !is map[string]json2.Any { return error('expected mention payload') }
		fields := payload.as_map()
		mut mention := MentionUri{}
		match kind {
			'File', 'Directory', 'Symbol', 'Selection' {
				mention.kind = match kind {
					'File' { MentionKind.file }
					'Directory' { MentionKind.directory }
					'Symbol' { MentionKind.symbol }
					else { MentionKind.selection }
				}
				if path := fields['abs_path'] {
					if path is string {
						mention.path = path.clone()
						mention.has_path = true
					} else if path !is json2.Null {
						return error('expected path string')
					}
				}
				if mention.kind != .selection && !mention.has_path {
					return error('missing abs_path')
				}
				if mention.kind == .symbol { mention.label = required_string(&fields, 'name')! }
				if mention.kind in [.symbol, .selection] {
					range_value := fields['line_range'] or { return error('missing line_range') }
					range := range_value.as_map()
					mention.line_range = LineRange{required_u32(&range, 'start')!, required_u32(&range, 'end')!}
				}
				if mention.kind == .selection {
					if column := fields['column'] {
						if column !is json2.Null {
							mention.column = required_u32(&fields, 'column')!
						}
					}
				}
			}
			'PastedImage' {
				mention.kind = .pasted_image
				mention.label = required_string(&fields, 'name')!
			}
			'Thread' {
				mention.kind = .thread
				mention.thread_id = required_string(&fields, 'id')!
				mention.label = required_string(&fields, 'name')!
			}
			'Rule' {
				mention.kind = .rule
				mention.label = required_string(&fields, 'name')!
				mention.rule_id_json = if id := fields['id'] {
					id.json_str()
				} else {
					default_deprecated_rule_id()
				}
			}
			'Diagnostics' {
				mention.kind = .diagnostics
				mention.include_errors = optional_bool(&fields, 'include_errors', true)!
				mention.include_warnings = optional_bool(&fields, 'include_warnings', false)!
			}
			'Fetch' {
				mention.kind = .fetch
				mention.url = required_string(&fields, 'url')!
			}
			'TerminalSelection' {
				mention.kind = .terminal_selection
				mention.line_count = required_u32(&fields, 'line_count')!
			}
			'GitDiff' {
				mention.kind = .git_diff
				mention.base_ref = required_string(&fields, 'base_ref')!
			}
			'MergeConflict' {
				mention.kind = .merge_conflict
				mention.path = required_string(&fields, 'file_path')!
			}
			'Skill' {
				mention.kind = .skill
				mention.label = required_string(&fields, 'name')!
				mention.source = required_string(&fields, 'source')!
				mention.path = required_string(&fields, 'skill_file_path')!
				mention.has_path = true
			}
			else { return error('unknown mention variant ${kind}') }
		}
		return mention
	}
	return error('empty mention object')
}
