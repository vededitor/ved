module projectsearchquery

import unicode

fn normalize(text &string) string { return text.replace('\r\n', '\n').replace('\r', '\n') }

fn make_inputs(query string, options &QueryOptions) SearchInputs {
	copied := options.clone()
	buffers := if values := copied.buffers { values.clone() } else { []BufferHandle{} }
	return SearchInputs{ query: query, include_matcher: copied.files_to_include, exclude_matcher: copied.files_to_exclude, full_paths: copied.match_full_paths, opened_buffers: buffers, opened_only: copied.buffers != none }
}

pub fn text(query string, options QueryOptions) !SearchQuery {
	normalized := normalize(&query)
	if !options.case_sensitive && !normalized.is_ascii() {
		return escaped_regex(normalized, options)
	}
	return SearchQuery{ kind: .text, inner: make_inputs(normalized, &options), whole_word_value: options.whole_word, case_sensitive_value: options.case_sensitive, include_ignored_value: options.include_ignored }
}

pub fn regex(query string, options QueryOptions) !SearchQuery {
	return build_regex(query.clone(), options.whole_word, options.case_sensitive, options.include_ignored, options.one_match_per_line, make_inputs(query, &options), false)
}

pub fn escaped_regex(query string, options QueryOptions) !SearchQuery {
	normalized := normalize(&query)
	return build_regex(regex_escape(&normalized), options.whole_word, options.case_sensitive, options.include_ignored, false, make_inputs(normalized, &options), true)
}

pub fn build_regex(pattern string, whole_word bool, case_sensitive bool, include_ignored bool, one_match_per_line bool, inner SearchInputs, escaped bool) !SearchQuery {
	mut effective_pattern := pattern.clone()
	mut sensitive := case_sensitive
	if override := case_sensitive_from_pattern(&pattern) {
		effective_pattern = override.pattern.clone()
		sensitive = override.case_sensitive
	}
	if whole_word {
		mut wrapped := ''.to_owned()
		if effective_pattern.len > 0 && ascii_word(effective_pattern[0]) { wrapped += '\\b' }
		wrapped += effective_pattern
		if effective_pattern.len > 0 && ascii_word(effective_pattern[effective_pattern.len - 1]) {
			wrapped += '\\b'
		}
		effective_pattern = wrapped
	}
	compiled := compile_regex(&effective_pattern, sensitive)!
	return SearchQuery{ kind: .regex, inner: inner, whole_word_value: whole_word, case_sensitive_value: sensitive, include_ignored_value: include_ignored, one_match_per_line: one_match_per_line, escaped: escaped, compiled: [compiled] }
}

pub struct CaseOverride {
pub:
	case_sensitive bool
	pattern        string
}

pub fn case_sensitive_from_pattern(query &string) ?CaseOverride {
	if !query.contains(r'\c') && !query.contains(r'\C') { return none }
	mut escaped := false
	mut result := ''.to_owned()
	mut sensitive := ?bool(none)
	for character in query.runes() {
		if escaped {
			if character == `c` {
				sensitive = false
			} else if character == `C` {
				sensitive = true
			} else {
				result += '\\' + character.str()
			}
			escaped = false
		} else if character == `\\` {
			escaped = true
		} else {
			result += character.str()
		}
	}
	if value := sensitive { return CaseOverride{value, result} }
	return none
}

fn legacy_patterns(patterns &[]string, legacy &string) []string {
	if patterns.len > 0 { return patterns.clone() }
	mut result := []string{}
	for item in legacy.split(',') {
		trimmed := item.trim_space()
		if trimmed != '' { result << trimmed.clone() }
	}
	return result
}

pub fn from_proto(message ProtoSearchQuery, style PathStyle) !SearchQuery {
	included := legacy_patterns(&message.files_to_include, &message.files_to_include_legacy)
	excluded := legacy_patterns(&message.files_to_exclude, &message.files_to_exclude_legacy)
	options := QueryOptions{ whole_word: message.whole_word, case_sensitive: message.case_sensitive, include_ignored: message.include_ignored, files_to_include: path_matcher(included, style)!, files_to_exclude: path_matcher(excluded, style)!, match_full_paths: message.match_full_paths }
	// Opened-only searches stay local and do not request remote buffers.
	if message.regex { return regex(message.query.clone(), options) }
	return text(message.query.clone(), options)
}

pub fn (query &SearchQuery) to_proto() ProtoSearchQuery {
	return ProtoSearchQuery{ query: query.inner.query.clone(), regex: query.is_regex(), whole_word: query.whole_word(), case_sensitive: query.case_sensitive(), include_ignored: query.include_ignored(), files_to_include: query.inner.include_matcher.patterns.clone(), files_to_exclude: query.inner.exclude_matcher.patterns.clone(), files_to_include_legacy: query.inner.include_matcher.patterns.join(','), files_to_exclude_legacy: query.inner.exclude_matcher.patterns.join(','), match_full_paths: query.match_full_paths() }
}

pub fn (query SearchQuery) with_replacement(replacement string) SearchQuery {
	mut result := query.clone()
	if result.kind == .regex && !result.escaped {
		if result.compiled.len == 0 { panic('missing compiled regex') }
		compiled := &result.compiled[0]
		result.replacement_template = prepare_replacement_template(compiled.get(), &replacement)
		result.has_template = true
	}
	result.replacement_value = replacement
	result.has_replacement = true
	return result
}

pub fn (query &'a SearchQuery) replacement['a]() ?&'a string {
	if query.has_replacement { return &query.replacement_value }
	return none
}

pub fn (query &SearchQuery) replacement_for(line &string, hit ByteRange) ?string {
	if hit.start < 0 || hit.end < hit.start || hit.end > line.len || !is_boundary(line, hit.start) || !is_boundary(line, hit.end) {
		return none
	}
	if query.kind == .text || query.escaped {
		if query.has_replacement { return query.replacement_value.clone() }
		return none
	}
	if !query.has_template { return none }
	template := &query.replacement_template
	if query.compiled.len == 0 { return none }
	compiled := &query.compiled[0]
	found := compiled.get().captures(line, hit.start) or { CaptureResult{} }
	if captures := found.value {
		if range := captures.ranges[0] {
			if range == hit { return expand_captures(compiled.get(), line, &captures, template) }
		}
	}
	// Selection boundaries can prevent a context-sensitive match. Retry the hit
	// alone, preserving regex::replace's unchanged text when no match is found.
	slice := (*line)[hit.start..hit.end]
	retry := compiled.get().captures(&slice, 0) or { CaptureResult{} }
	if captures := retry.value {
		if range := captures.ranges[0] {
			return slice[..range.start] + expand_captures(compiled.get(), &slice, &captures, template) + slice[range.end..]
		}
	}
	return slice.clone()
}

pub fn (query &SearchQuery) is_empty() bool { return query.inner.query.len == 0 }

pub fn (query &'a SearchQuery) as_str['a]() &'a string { return &query.inner.query }

pub fn (query &SearchQuery) whole_word() bool { return query.whole_word_value }

pub fn (query &SearchQuery) case_sensitive() bool { return query.case_sensitive_value }

pub fn (query &SearchQuery) include_ignored() bool { return query.include_ignored_value }

pub fn (query &SearchQuery) is_regex() bool { return query.kind == .regex }

pub fn (query &SearchQuery) replacement_requires_context() bool {
	return query.kind == .regex && !query.escaped
}

pub fn (query &'a SearchQuery) files_to_include['a]() &'a PathMatcher {
	return &query.inner.include_matcher
}

pub fn (query &'a SearchQuery) files_to_exclude['a]() &'a PathMatcher {
	return &query.inner.exclude_matcher
}

pub fn (query &'a SearchQuery) buffers['a]() ?&'a []BufferHandle { return query.inner.buffers() }

pub fn (query &SearchQuery) is_opened_only() bool { return query.inner.opened_only }

pub fn (query &SearchQuery) filters_path() bool {
	return query.inner.include_matcher.patterns.len > 0 || query.inner.exclude_matcher.patterns.len > 0
}

pub fn (query &SearchQuery) match_full_paths() bool { return query.inner.full_paths }

pub fn (query &'a SearchQuery) as_inner['a]() &'a SearchInputs { return &query.inner }

pub fn (query &SearchQuery) match_path(file_path &string) bool {
	mut path := file_path.clone()
	for {
		if query.inner.exclude_matcher.is_match(&path) { return false }
		if query.inner.include_matcher.patterns.len == 0 || query.inner.include_matcher.is_match(&path) {
			return true
		}
		if path == '' { return false }
		if index := path.last_index('/') { path = path[..index] } else { path = ''.to_owned() }
	}
	return false
}

fn ascii_word(byte u8) bool {
	return (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) || (byte >= `0` && byte <= `9`) || byte == `_`
}

fn word_character(character rune) bool {
	return unicode.is_letter(character) || unicode.is_number(character) || character == `_`
}

fn classify_character(character rune, _ int) CharKind {
	return if word_character(character) {
		.word
	} else if unicode.is_space(character) {
		.whitespace
	} else {
		.punctuation
	}
}

fn is_boundary(text &string, index int) bool {
	return index == 0 || index == text.len || ((*text)[index] & 0xc0) != 0x80
}

fn next_boundary(text &string, index int) int {
	mut cursor := index + 1
	for cursor < text.len && !is_boundary(text, cursor) { cursor++ }
	return cursor
}

fn previous_character(text &string, index int) ?rune {
	if index <= 0 { return none }
	chars := (*text)[..index].runes()
	return chars[chars.len - 1]
}

fn following_character(text &string, index int) ?rune {
	if index >= text.len { return none }
	chars := (*text)[index..].runes()
	return chars[0]
}

fn find_literal(text &[]u8, pattern &string, start int, case_sensitive bool) ?ByteRange {
	if pattern.len == 0 { return ByteRange{start, start} }
	if pattern.len > text.len - start { return none }
	for index in start .. text.len - pattern.len + 1 {
		mut matched := true
		for offset in 0 .. pattern.len {
			mut left := (*text)[index + offset]
			mut right := (*pattern)[offset]
			if !case_sensitive {
				if left >= `A` && left <= `Z` { left += 32 }
				if right >= `A` && right <= `Z` { right += 32 }
			}
			if left != right {
				matched = false
				break
			}
		}
		if matched { return ByteRange{index, index + pattern.len} }
	}
	return none
}

fn (query &SearchQuery) raw_matches(input &string) []ByteRange {
	mut result := []ByteRange{}
	if query.is_empty() { return result }
	if query.kind == .text {
		bytes := input.bytes()
		mut start := 0
		for start <= bytes.len {
			if found := find_literal(&bytes, &query.inner.query, start, query.case_sensitive_value) {
				result << found
				start = found.end
			} else {
				break
			}
		}
	} else {
		if query.compiled.len == 0 { return result }
		compiled := &query.compiled[0]
		mut offset := 0
		for offset <= input.len {
			found := compiled.get().captures(input, offset) or { break }
			if captures := found.value {
				if range := captures.ranges[0] {
					offset = if range.end > range.start {
						range.end
					} else {
						next_boundary(input, range.end)
					}
					result << range
				} else {
					break
				}
			} else {
				break
			}
		}
	}
	return result
}

pub fn (query &SearchQuery) search_str(input &string) []ByteRange {
	mut result := []ByteRange{}
	for range in query.raw_matches(input) {
		if query.kind == .text && query.whole_word_value {
			if before := previous_character(input, range.start) {
				if word_character(before) { continue }
			}
			if after := following_character(input, range.end) {
				if word_character(after) { continue }
			}
		}
		result << range
	}
	return result
}

pub fn (query &SearchQuery) search(buffer &BufferSnapshot, subrange ?ByteRange) []ByteRange {
	if query.is_empty() { return []ByteRange{} }
	range := subrange or { ByteRange{0, buffer.text.len} }
	if range.start < 0 || range.end > buffer.text.len || range.start > range.end {
		return []ByteRange{}
	}
	input := buffer.text[range.start..range.end]
	mut result := []ByteRange{}
	mut seen := map[int]bool{}
	for index, hit in query.raw_matches(&input) {
		if (index + 1) % 20000 == 0 { buffer.yield_now() }
		if query.kind == .text && query.whole_word_value {
			first := following_character(&input, hit.start) or { continue }
			last := previous_character(&input, hit.end) or { continue }
			start_kind := buffer.classify(first, range.start + hit.start)
			end_kind := buffer.classify(last, range.start + hit.start)
			if before := previous_character(&input, hit.start) {
				if start_kind == .word && buffer.classify(before, range.start + hit.start) == start_kind {
					continue
				}
			}
			if after := following_character(&input, hit.end) {
				if end_kind == .word && buffer.classify(after, range.start + hit.start) == end_kind {
					continue
				}
			}
		}
		if query.kind == .regex && query.one_match_per_line {
			bytes := buffer.text[..range.start + hit.start].bytes()
			line := count_newlines(&bytes)
			if line in seen { continue }
			seen[line] = true
		}
		result << hit
	}
	return result
}
