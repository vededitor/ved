// SPDX-License-Identifier: GPL-3.0-or-later
module hyperlinks

import sync.arc

pub fn default_searches(host &Host) RegexSearches {
	patterns := []string{}
	return new_searches(host, &patterns, 0)
}

pub fn new_searches(host &Host, patterns &[]string, timeout_ns u64) RegexSearches {
	mut urls := []Handle{}
	pattern := url_regex
	if regex := compile_regex(host, &pattern, .url_regex) { urls << regex }
	return RegexSearches{ host: host.clone(), url_regex: urls,
		path_hyperlink_regexes: compile_path_hyperlink_regexes(host, patterns),
		path_hyperlink_timeout_ns: timeout_ns }
}

fn compile_path_hyperlink_regexes(host &Host, patterns &[]string) []Handle {
	mut result := []Handle{}
	for pattern in patterns {
		if compiled := compile_regex(host, pattern, .path_regex) {
			result << compiled
		} else {
			emit_log(host, .warning, 'Ignoring path hyperlink regex specified in `terminal.path_hyperlink_regexes`:\n\n\t${pattern}\n\nError: ${err.msg()}')
		}
	}
	return result
}

pub fn find_from_grid_point(term &Term, point Point, mut searches RegexSearches, style PathStyle) !FindResult {
	if !arc.ptr_eq(&term.resource.host.core, &searches.host.core) {
		return error('terminal and regexes must belong to the same native host')
	}
	link := cell_at(term, point)!
	if link.hyperlink_present {
		mut first := point
		for {
			previous := move_point(term, first, .cursor, .left, 1)!
			if previous == first { break }
			candidate := cell_at(term, previous)!
			if !same_link(&candidate, &link) { break }
			first = previous
		}
		mut last := point
		for {
			next := move_point(term, last, .cursor, .right, 1)!
			if next == last { break }
			candidate := cell_at(term, next)!
			if !same_link(&candidate, &link) { break }
			last = next
		}
		return FindResult{ present: true,
			value: normalize_found_word(link.hyperlink_uri.clone(), true, Range{ start: first, end: last }, style, &searches.host) }
	}
	bounds := line_bounds(term, point)!
	if searches.url_regex.len != 0 {
		cursor := url_matches(term, &searches.url_regex[0], bounds)!
		for {
			next := next_match(&cursor)!
			if !next.present { break }
			range := next.range
			if range.contains(point) {
				url := bounds_to_string(term, range)!
				found := sanitize_url_punctuation(url, range, term)!
				// The source checks hover containment before sanitation, not after it.
				return FindResult{ present: true,
					value: normalize_found_word(found.text.clone(), true, found.range, style, &searches.host) }
			}
		}
	}
	found := path_match(term, bounds.start, bounds.end, point, &searches)!
	if !found.present { return FindResult{} }
	return FindResult{ present: true,
		value: normalize_found_word(found.value.text.clone(), false, found.value.range, style, &searches.host) }
}

fn same_link(a &Cell, b &Cell) bool {
	return a.hyperlink_present == b.hyperlink_present && (!a.hyperlink_present ||
		(a.hyperlink_id == b.hyperlink_id && a.hyperlink_uri == b.hyperlink_uri))
}

pub fn normalize_found_word(text string, is_url bool, range Range, style PathStyle, host &Host) HyperlinkMatch {
	return normalize_hyperlink_match(text, is_url, range, style, host)
}

pub fn normalize_hyperlink_match(text string, is_url bool, range Range, style PathStyle, host &Host) HyperlinkMatch {
	if is_url && text.starts_with('file://') {
		// Treat "file://" IRIs like file paths to ensure
		// that line numbers at the end of the path are
		// handled correctly.
		// Use Url::to_file_path() to properly handle Windows drive letters
		// (e.g., file:///C:/path -> C:\path)
		if url := parse_url(host, &text) {
			if path := url_to_file_path(host, &url, style) {
				return from_parts(path, false, range)
			} else {
				if path := try_osc8_url_to_path(url) {
					if style == .posix { return from_parts(path, false, range) }
				}
			}
		}
		// Fallback: strip file:// prefix if URL parsing fails
		return from_parts(text[7..], false, range)
	}
	return from_parts(text, is_url, range)
}

pub fn sanitize_url_punctuation(url string, range Range, term &Term) !HyperlinkMatch {
	mut opens := 0
	mut closes := 0
	// Count parentheses in the URL
	for c in url.runes() {
		if c == `(` { opens++ } else if c == `)` { closes++ }
	}
	mut end := url.len
	mut trimmed := 0
	// Remove trailing characters that shouldn't be at the end of URLs
	for end > 0 {
		last := url[end - 1]
		mut remove := false
		// These may be part of a URL but not at the end. It's not that the spec
		// doesn't allow them, but they are frequently used in plain text as delimiters
		// where they're not meant to be part of the URL.
		if last in [`.`, `,`, `:`, `;`, `(`] { remove = true }
		if last == `)` && closes > opens { closes--; remove = true }
		if !remove { break }
		end--
		trimmed++
	}
	if trimmed > 0 {
		last := move_point(term, range.end, .grid, .left, trimmed)!
		return from_parts(url[..end], true, Range{ start: range.start, end: last })
	}
	return from_parts(url, true, range)
}

pub fn example_summary() string {
	input := 'Update(.claude/SKILL.md'
	assert (first_unbalanced_open_paren(&input) or { -1 }) == 7
	match_value := from_parts('src/main.v:12'.to_owned(), false, Range{ start: Point{}, end: Point{ column: 12 } })
	retained := match_value.clone()
	assert match_value.equal(&retained)
	return 'hyperlinks: balanced delimiters, owned matches, typed native adapters'
}

