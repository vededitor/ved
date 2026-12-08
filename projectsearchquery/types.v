module projectsearchquery

import sync.arc

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub enum SearchInputKind {
	query
	include
	exclude
}

pub enum HintKind {
	line
	byte_offset
}

pub struct MatchPositionHint implements Copy {
pub:
	kind  HintKind
	value u64
}

pub struct MatchDetection {
pub:
	hint ?MatchPositionHint
}

pub fn default_match_position_hint() MatchPositionHint { return MatchPositionHint{.line, 0} }

pub struct BufferHandle implements Copy {
pub:
	id u64
}

pub enum PathStyle {
	posix
	windows
}

// PathMatcher is a sibling-module adapter. Applications can supply their
// globset-compatible matcher; the default covers conventional *, **, ?, [] globs.
pub struct PathMatcher implements IClone {
pub:
	patterns   []string
	path_style PathStyle
	matches    fn (&[]string, &string, PathStyle) bool = glob_match
}

pub fn path_matcher(patterns []string, style PathStyle) !PathMatcher {
	for pattern in patterns { if pattern.contains('\x00') { return error('NUL in glob pattern') } }
	return PathMatcher{ patterns: patterns, path_style: style }
}

pub fn (matcher &PathMatcher) is_match(path &string) bool {
	return matcher.matches(&matcher.patterns, path, matcher.path_style)
}

fn glob_match(patterns &[]string, path &string, style PathStyle) bool {
	normalized := if style == .windows { path.replace('\\', '/') } else { path.clone() }
	for pattern in patterns {
		raw := if style == .windows { pattern.replace('\\', '/') } else { pattern.clone() }
		mut expression := '^'.to_owned()
		mut index := 0
		for index < raw.len {
			c := raw[index]
			if c == `*` {
				if index + 1 < raw.len && raw[index + 1] == `*` {
					index++
					if index + 1 < raw.len && raw[index + 1] == `/` {
						expression += '(?:.*/)?'
						index++
					} else {
						expression += '.*'
					}
				} else {
					expression += '[^/]*'
				}
			} else if c == `?` {
				expression += '[^/]'
			} else if c == `[` {
				if end := raw[index + 1..].index(']') {
					expression += raw[index..index + end + 2]
					index += end + 1
				} else {
					expression += '\\['
				}
			} else {
				if c in [`\\`, `.`, `+`, `(`, `)`, `|`, `{`, `}`, `^`, `$`] { expression += '\\' }
				expression += c.ascii_str()
			}
			index++
		}
		expression += '$'
		compiled := compile_regex(&expression, style != .windows) or { continue }
		found := compiled.get().captures(&normalized, 0) or { continue }
		if _ := found.value { return true }
	}
	return false
}

pub struct SearchInputs implements IClone {
pub:
	query           string
	include_matcher PathMatcher
	exclude_matcher PathMatcher
	full_paths      bool
	opened_buffers  []BufferHandle
	opened_only     bool
}

pub fn (inputs &'a SearchInputs) as_str['a]() &'a string { return &inputs.query }

pub fn (inputs &'a SearchInputs) files_to_include['a]() &'a PathMatcher {
	return &inputs.include_matcher
}

pub fn (inputs &'a SearchInputs) files_to_exclude['a]() &'a PathMatcher {
	return &inputs.exclude_matcher
}

pub fn (inputs &'a SearchInputs) buffers['a]() ?&'a []BufferHandle {
	if inputs.opened_only { return &inputs.opened_buffers }
	return none
}

pub enum QueryKind {
	text
	regex
}

pub struct SearchQuery implements IClone {
pub:
	kind                  QueryKind
	inner                 SearchInputs
	whole_word_value      bool
	case_sensitive_value  bool
	include_ignored_value bool
	one_match_per_line    bool
	escaped               bool
	compiled              []arc.Arc[NativeRegex]
pub mut:
	replacement_value    string
	has_replacement      bool
	replacement_template string
	has_template         bool
}

pub struct QueryOptions implements IClone {
pub:
	whole_word         bool
	case_sensitive     bool
	include_ignored    bool
	one_match_per_line bool
	files_to_include   PathMatcher
	files_to_exclude   PathMatcher
	match_full_paths   bool
	buffers            ?[]BufferHandle
}

pub struct ProtoSearchQuery implements IClone {
pub:
	query                   string
	regex                   bool
	whole_word              bool
	case_sensitive          bool
	include_ignored         bool
	files_to_include        []string
	files_to_exclude        []string
	files_to_include_legacy string
	files_to_exclude_legacy string
	match_full_paths        bool
}

pub enum CharKind {
	word
	punctuation
	whitespace
}

pub struct BufferSnapshot implements IClone {
pub:
	text      string
	classify  fn (rune, int) CharKind = classify_character
	yield_now fn ()                   = no_yield
}

fn no_yield() {}

pub interface Reader {
mut:
	read(mut destination []u8) !int
	yield_now()
}

pub struct BytesReader {
pub:
	bytes      []u8
	max_chunk  int = 65536
	fail_after int = -1
pub mut:
	position int
	yields   int
}

pub fn (mut reader BytesReader) read(mut destination []u8) !int {
	if reader.fail_after >= 0 && reader.position >= reader.fail_after {
		return error('reader failed')
	}
	count := int_min(int_min(destination.len, reader.max_chunk), reader.bytes.len - reader.position)
	if count <= 0 { return 0 }
	for i in 0 .. count { destination[i] = reader.bytes[reader.position + i] }
	reader.position += count
	return count
}

pub fn (mut reader BytesReader) yield_now() { reader.yields++ }

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }
