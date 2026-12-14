// SPDX-License-Identifier: GPL-3.0-or-later
module acpmention

import net.urllib
import json2

struct QueryPair implements IClone {
	key   string
	value string
}

struct ParsedUrl {
	scheme       string
	path         string
	pairs        []QueryPair
	has_fragment bool
	fragment     string
}

fn parse_url(input &string) !ParsedUrl {
	url := urllib.parse(*input)!
	if url.scheme == '' { return error('relative URL without a base') }
	if url.scheme in ['http', 'https'] && url.host == '' { return error('empty URL host') }
	mut pairs := []QueryPair{}
	for pair in url.raw_query.split('&') {
		if pair == '' { continue }
		split := pair.index('=') or { pair.len }
		key := pair[..split]
		value := if split < pair.len { pair[split + 1..] } else { '' }
		pairs << QueryPair{
			key:   urllib.query_unescape(key.clone()) or { key.clone() }
			value: urllib.query_unescape(value.clone()) or { value.clone() }
		}
	}
	encoded_path := url.escaped_path()
	// net.urllib retains the two empty-authority slashes for file/zed URIs;
	// Rust url::Url exposes only the absolute path after that authority.
	path := if encoded_path.starts_with('///') && input.starts_with('${url.scheme}://') {
		encoded_path[2..].clone()
	} else {
		encoded_path.clone()
	}
	return ParsedUrl{
		scheme:       url.scheme.clone()
		path:         path
		pairs:        pairs
		has_fragment: input.contains('#')
		fragment:     url.fragment.clone()
	}
}

struct QueryValue {
	found bool
	text  string
}

fn (value &QueryValue) required(message string) !string {
	if !value.found { return error(message) }
	return value.text.clone()
}

fn (value &QueryValue) value_or(fallback string) string {
	if value.found { return value.text.clone() }
	return fallback
}

fn query_param(url &ParsedUrl, name string) QueryValue {
	for pair in url.pairs {
		if pair.key == name { return QueryValue{ found: true, text: pair.value.clone() } }
	}
	return QueryValue{}
}

fn single_query_param(url &ParsedUrl, name string) !QueryValue {
	if url.pairs.len == 0 { return QueryValue{} }
	if url.pairs.len > 1 { return error('too many query pairs') }
	if url.pairs[0].key != name { return error('invalid query parameter') }
	return QueryValue{ found: true, text: url.pairs[0].value.clone() }
}

fn validate_query_params(url &ParsedUrl, allowed []string) ! {
	for pair in url.pairs {
		if pair.key !in allowed { return error('invalid query parameter') }
	}
}

fn parse_column(input QueryValue) ?u32 {
	if input.found {
		if column := unsigned(&input.text) {
			if column > 0 { return column - 1 }
		}
	}
	return none
}

pub fn parse(input &string, style PathStyle) !MentionUri {
	target := strip_backticks(input)
	if style.has_root(&target) && !target.contains('://') {
		return parse_absolute_path(&target) or {
			return error('Invalid absolute path mention URI: ${target}: ${err}')
		}
	}
	url := parse_url(&target)!
	match url.scheme {
		'file' { return parse_file_uri(&url, &target, style) }
		'zed' { return parse_zed_uri(&url, &target) }
		'http', 'https' { return MentionUri{ kind: .fetch, url: target.clone() } }
		else { return error('unrecognized scheme ${url.scheme}') }
	}
}

fn (url &ParsedUrl) required_fragment(message string) !string {
	if !url.has_fragment { return error(message) }
	return url.fragment.clone()
}

fn normalized_file_path(path &string, style PathStyle) string {
	trimmed := if style == .windows { path.trim_left('/') } else { path.clone() }
	decoded := urllib.path_unescape(trimmed.clone()) or { trimmed.clone() }
	if style == .windows {
		return to_native_windows_path(&decoded) or { decoded.clone() }
	}
	return decoded.clone()
}

// Keep the result in one owner through the branch and return once. This avoids
// duplicated cleanup emitted by current V for nested early returns with owned
// locals, while preserving the Rust parse decisions and borrow boundaries.
fn parse_file_uri(url &ParsedUrl, target &string, style PathStyle) !MentionUri {
	mut result := MentionUri{
		kind:     if target.ends_with('/') { MentionKind.directory } else { MentionKind.file }
		path:     normalized_file_path(&url.path, style)
		has_path: true
	}
	if url.has_fragment {
		validate_query_params(url, ['symbol', 'column'])!
		result.kind = .selection
		result.line_range = parse_line_range(&url.fragment) or { LineRange{1, 1} }
		result.column = parse_column(query_param(url, 'column'))
		symbol := query_param(url, 'symbol')
		if symbol.found {
			result.kind = .symbol
			result.label = symbol.text.clone()
			result.column = none
		}
	}
	return result
}

fn parse_zed_uri(url &ParsedUrl, target &string) !MentionUri {
	path := &url.path
	mut result := MentionUri{}
	if path.starts_with('/agent/thread/') {
		name := single_query_param(url, 'name')!.required('Missing thread name')!
		result = MentionUri{ kind: .thread, thread_id: (*path)['/agent/thread/'.len..].clone(), label: name.clone() }
	} else if path.starts_with('/agent/rule/') {
		// Deprecated: parse legacy rule mentions.
		name := single_query_param(url, 'name')!.required('Missing rule name')!
		id := (*path)['/agent/rule/'.len..].clone()
		result = MentionUri{
			kind:         .rule
			label:        name.clone()
			rule_id_json: if id == '' {
				default_deprecated_rule_id()
			} else {
				'{"User":{"uuid":${json2.encode(id)}}}'
			}
		}
	} else if *path == '/agent/diagnostics' {
		mut errors := default_include_errors()
		mut warnings := false
		for pair in url.pairs {
			match pair.key {
				'include_warnings' { warnings = pair.value == 'true' }
				'include_errors' { errors = pair.value == 'true' }
				else { return error('invalid query parameter') }
			}
		}
		result = MentionUri{ kind: .diagnostics, include_errors: errors, include_warnings: warnings }
	} else if path.starts_with('/agent/pasted-image') {
		name := single_query_param(url, 'name')!.value_or('Image')
		result = MentionUri{ kind: .pasted_image, label: name.clone() }
	} else if path.starts_with('/agent/untitled-buffer') {
		fragment := url.required_fragment('Missing fragment for untitled buffer selection')!
		range := parse_line_range(&fragment)!
		validate_query_params(url, ['column'])!
		result = MentionUri{ kind: .selection, line_range: range, column: parse_column(query_param(url, 'column')) }
	} else if path.starts_with('/agent/symbol/') {
		fragment := url.required_fragment('Missing fragment for untitled buffer selection')!
		range := parse_line_range(&fragment)!
		absolute := single_query_param(url, 'path')!.required('Missing path for symbol')!
		result = MentionUri{
			kind:       .symbol
			label:      (*path)['/agent/symbol/'.len..].clone()
			path:       absolute
			has_path:   true
			line_range: range
		}
	} else if path.starts_with('/agent/file') {
		absolute := single_query_param(url, 'path')!.required('Missing path for file')!
		result = MentionUri{ kind: .file, path: absolute, has_path: true }
	} else if path.starts_with('/agent/directory') {
		absolute := single_query_param(url, 'path')!.required('Missing path for directory')!
		result = MentionUri{ kind: .directory, path: absolute, has_path: true }
	} else if path.starts_with('/agent/selection') {
		validate_query_params(url, ['path', 'column'])!
		fragment := url.required_fragment('Missing fragment for selection')!
		range := parse_line_range(&fragment)!
		absolute := query_param(url, 'path').required('Missing path for selection')!
		result = MentionUri{
			kind:       .selection
			path:       absolute
			has_path:   true
			line_range: range
			column:     parse_column(query_param(url, 'column'))
		}
	} else if path.starts_with('/agent/terminal-selection') {
		lines := single_query_param(url, 'lines')!.value_or('0')
		count := unsigned(&lines) or { u32(0) }
		result = MentionUri{ kind: .terminal_selection, line_count: count }
	} else if path.starts_with('/agent/git-diff') {
		base := single_query_param(url, 'base')!.value_or('main')
		result = MentionUri{ kind: .git_diff, base_ref: base }
	} else if path.starts_with('/agent/merge-conflict') {
		file := single_query_param(url, 'path')!.value_or('')
		result = MentionUri{ kind: .merge_conflict, path: file }
	} else if path.starts_with('/agent/skill') {
		mut name := ?string(none)
		mut source := ?string(none)
		mut file := ?string(none)
		for pair in url.pairs {
			match pair.key {
				'name' {
					if name != none { return error('duplicate skill name query parameter') }
					name = pair.value.clone()
				}
				'source' {
					if source != none { return error('duplicate skill source query parameter') }
					source = pair.value.clone()
				}
				'path' {
					if file != none { return error('duplicate skill file path query parameter') }
					file = pair.value.clone()
				}
				else { return error('invalid query parameter') }
			}
		}
		result = MentionUri{
			kind:     .skill
			label:    name or { return error('missing skill name') }
			source:   source or { return error('missing skill source') }
			path:     file or { return error('missing skill file path') }
			has_path: true
		}
	} else {
		return error('invalid zed url: ${target}')
	}
	return result
}
