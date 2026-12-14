// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import regex

// Zed's regex search (SearchQuery::regex) matches within lines unless the
// pattern names a newline, ignores case unless Match Case is on, and with
// Whole Word keeps the matches that start and end at word boundaries. zed.v
// uses V's regex module, whose syntax covers the usual classes, groups,
// alternation and repetition. Ignoring case lowercases the text and the
// pattern's literal letters.

fn regex_search_ranges(text &string, pattern &string, options SearchOptions, limit int, resume_at int) []SelectionRange {
	mut matches := []SelectionRange{}
	// Ownership frees these parameter-derived locals itself.
	parse_error := regex_parse_error(pattern)
	if parse_error.len > 0 { return matches }
	source := regex_source(pattern, options.ignore_case)
	mut re := regex.regex_opt(source) or { return matches }
	lowered := if options.ignore_case { text.to_lower() } else { ''.to_owned() }
	// Lowercasing that changes lengths would misplace matches; search the text
	// as it is then.
	haystack := if options.ignore_case && lowered.len == text.len { &lowered } else { text }
	multiline := source.contains('\n')
	// An unanchored match before the resume point can overlap the next
	// result. A leading ^ still needs the original start of the line.
	mut line_start := if (re.flag & regex.f_ms) != 0 { 0 } else { resume_at }
	for line_start <= haystack.len && matches.len < limit {
		mut line_end := if multiline { haystack.len } else { haystack.index_after('\n', line_start) or { haystack.len } }
		line := (*haystack)[line_start..line_end]
		found := re.find_all(line)
		for index := 0; index + 1 < found.len; index += 2 {
			start := line_start + found[index]
			end := line_start + found[index + 1]
			if end <= start || start < resume_at { continue }
			range := SelectionRange{ start: start, end: end }
			if options.whole_word && !is_whole_word_match(text, range) { continue }
			matches << range
			if matches.len >= limit { break }
		}
		drop_owned(found)
		if line_end >= haystack.len { break }
		line_end++
		line_start = line_end
	}
	return matches
}

// regex_range_matches reports whether a range is one of a pattern's matches
// on its line.
fn regex_range_matches(text &string, range SelectionRange, pattern &string, options SearchOptions) bool {
	mut start := range.start
	for start > 0 && (*text)[start - 1] != `\n` { start-- }
	mut end := range.end
	for end < text.len && (*text)[end] != `\n` { end++ }
	line := (*text)[start..end]
	found := regex_search_ranges(&line, pattern, options, 1, range.start - start)
	defer { drop_owned(found) }
	return found.len == 1 && found[0].start + start == range.start && found[0].end + start == range.end
}

// V regex expects an actual newline for \n. Consume escapes in pairs so
// \\n still matches a literal backslash and n. Case folding skips letters
// that name an escape such as \W or \D, a Unicode property in \p{...}, or
// a group in (?P<name>...).
fn regex_source(pattern &string, ignore_case bool) string {
	if !ignore_case && !pattern.contains(r'\n') { return pattern.clone() }
	mut out := []u8{cap: pattern.len}
	mut at := 0
	for at < pattern.len {
		ch := (*pattern)[at]
		if ch == `\\` && at + 1 < pattern.len {
			if (*pattern)[at + 1] == `n` {
				out << `\n`
				at += 2
				continue
			}
			out << ch
			out << (*pattern)[at + 1]
			at += 2
			// A property's name runs to its brace.
			if (*pattern)[at - 1] in [`p`, `P`] && at < pattern.len && (*pattern)[at] == `{` {
				for at < pattern.len && (*pattern)[at] != `}` {
					out << (*pattern)[at]
					at++
				}
			}
			continue
		}
		rest := (*pattern)[at..]
		if rest.starts_with('(?P<') || (rest.starts_with('(?<') && !rest.starts_with('(?<=') && !rest.starts_with('(?<!')) {
			for at < pattern.len && (*pattern)[at] != `>` {
				out << (*pattern)[at]
				at++
			}
			continue
		}
		out << if ignore_case && ch >= `A` && ch <= `Z` { ch + 32 } else { ch }
		at++
	}
	return out.bytestr()
}

// regex_escape escapes the regex crate's meta characters, as Zed does to
// seed a regex query with literal text.
pub fn regex_escape(text string) string {
	mut out := []u8{cap: text.len}
	for ch in text.bytes() {
		if ch in [`\\`, `.`, `+`, `*`, `?`, `(`, `)`, `|`, `[`, `]`, `{`, `}`, `^`, `$`, `#`, `&`, `-`, `~`] { out << `\\` }
		out << ch
	}
	return out.bytestr()
}

// Zed builds its regex queries with fancy-regex 0.19, and shows a pattern
// that doesn't parse under the query as "Parsing error at position N: ...".
// regex_parse_error follows fancy-regex's parser for the errors its own
// parser reports: an unclosed or unmatched parenthesis, a repetition of
// nothing, a trailing backslash, an unknown escape or group flag, an
// unclosed class, and bad hex and Unicode escapes. It returns '' for a
// pattern that parses. The errors fancy-regex leaves to the regex crate,
// such as a reversed class range, aren't reported.
pub fn regex_parse_error(pattern &string) string {
	parsed := regex_parse_alternation(pattern, 0, 0) or { return regex_error_message(err) }
	if parsed.next < pattern.len {
		return 'Parsing error at position ${parsed.next}: General parsing error: end of string not reached'
	}
	return ''.to_owned()
}

fn regex_error_message(err IError) string {
	return 'Parsing error at position ${err.code()}: ${err.msg()}'
}

// RegexPiece is how far a part of a pattern runs and whether a quantifier
// may follow it: nothing and lookarounds can't repeat.
enum RegexPieceKind {
	empty
	repeatable
	fixed
}

struct RegexPiece {
	next int
	kind RegexPieceKind
}

const regex_max_depth = 64

fn regex_codepoint_len(b u8) int {
	return if b < 0x80 { 1 } else if b < 0xe0 { 2 } else if b < 0xf0 { 3 } else { 4 }
}

fn regex_parse_alternation(re &string, start int, depth int) !RegexPiece {
	mut piece := regex_parse_branch(re, start, depth)!
	if piece.next < re.len && (*re)[piece.next] == `|` {
		mut at := piece.next
		for at < re.len && (*re)[at] == `|` {
			at = regex_parse_branch(re, at + 1, depth)!.next
		}
		return RegexPiece{ next: at, kind: .repeatable }
	}
	return piece
}

fn regex_parse_branch(re &string, start int, depth int) !RegexPiece {
	mut at := start
	mut count := 0
	mut kind := RegexPieceKind.empty
	for at < re.len {
		piece := regex_parse_quantified(re, at, depth)!
		if piece.next == at { break }
		if piece.kind != .empty {
			count++
			kind = piece.kind
		}
		at = piece.next
	}
	return RegexPiece{ next: at, kind: if count > 1 { RegexPieceKind.repeatable } else { kind } }
}

fn regex_parse_quantified(re &string, start int, depth int) !RegexPiece {
	atom := regex_parse_atom(re, start, depth)!
	mut at := atom.next
	if at >= re.len { return atom }
	match (*re)[at] {
		`?`, `*`, `+` {}
		`{` {
			// An invalid count leaves the brace a literal.
			at = regex_repeat_end(re, at) or { return atom } - 1
		}
		else { return atom }
	}
	if atom.kind != .repeatable { return error_with_code('Target of repeat operator is invalid', at) }
	at++
	if at < re.len && (*re)[at] in [`?`, `+`] { at++ }
	return RegexPiece{ next: at, kind: .repeatable }
}

// regex_repeat_end parses a {n}, {n,} or {n,m} count at `{` and returns
// the index after its `}`.
fn regex_repeat_end(re &string, brace int) ?int {
	mut at := brace + 1
	if at >= re.len { return none }
	if (*re)[at] != `,` {
		if !(*re)[at].is_digit() { return none }
		for at < re.len && (*re)[at].is_digit() { at++ }
	}
	if at >= re.len { return none }
	if (*re)[at] == `,` {
		at++
		for at < re.len && (*re)[at].is_digit() { at++ }
	}
	if at >= re.len || (*re)[at] != `}` { return none }
	return at + 1
}

fn regex_parse_atom(re &string, at int, depth int) !RegexPiece {
	if at >= re.len { return RegexPiece{ next: at, kind: .empty } }
	ch := (*re)[at]
	return match ch {
		`(` { regex_parse_group(re, at, depth)! }
		`\\` { regex_parse_escape(re, at, false)! }
		`[` { regex_parse_class(re, at)! }
		`+`, `*`, `?`, `|`, `)` { RegexPiece{ next: at, kind: .empty } }
		else { RegexPiece{ next: at + regex_codepoint_len(ch), kind: .repeatable } }
	}
}

fn regex_parse_escape(re &string, at int, in_class bool) !RegexPiece {
	if at + 1 >= re.len { return error_with_code('Backslash without following character', at) }
	b := (*re)[at + 1]
	end := at + 1 + regex_codepoint_len(b)
	if b.is_digit() {
		// A back reference, which a class can't hold.
		if in_class { return error_with_code('Invalid character class', at) }
		mut next := at + 1
		for next < re.len && (*re)[next].is_digit() { next++ }
		return RegexPiece{ next: next, kind: .repeatable }
	}
	if !in_class {
		match b {
			`k` {
				close := if end < re.len && (*re)[end] == `'` { `'` } else { `>` }
				mut next := end + 1
				for next < re.len && (*re)[next] != close { next++ }
				if next >= re.len { return error_with_code('Invalid back reference', at) }
				return RegexPiece{ next: next + 1, kind: .repeatable }
			}
			`K`, `G` { return RegexPiece{ next: end, kind: .fixed } }
			`A`, `z`, `Z`, `b`, `B`, `<`, `>`, `R`, `O`, `N` { return RegexPiece{ next: end, kind: .repeatable } }
			`g` {
				if end >= re.len { return error_with_code('Invalid escape: \\g', at) }
				mut next := end
				if (*re)[next] in [`<`, `'`] {
					close := if (*re)[next] == `<` { `>` } else { `'` }
					for next < re.len && (*re)[next] != close { next++ }
					next = imin(next + 1, re.len)
				} else {
					for next < re.len && (*re)[next].is_digit() { next++ }
				}
				return RegexPiece{ next: next, kind: .repeatable }
			}
			else {}
		}
	}
	match b {
		`d`, `s`, `w`, `D`, `S`, `W`, `h`, `H` { return RegexPiece{ next: end, kind: .repeatable } }
		`x` { return regex_parse_hex(re, end, 2)! }
		`u` { return regex_parse_hex(re, end, 4)! }
		`U` { return regex_parse_hex(re, end, 8)! }
		`p`, `P` {
			if end < re.len {
				if (*re)[end] != `{` { return RegexPiece{ next: end + regex_codepoint_len((*re)[end]), kind: .repeatable } }
				close := re.index_after('}', end + 1) or { return error_with_code('Unicode escape not closed', at) }
				return RegexPiece{ next: close + 1, kind: .repeatable }
			}
		}
		else {}
	}
	if b.is_letter() && b !in [`a`, `b`, `f`, `n`, `r`, `t`, `v`, `e`, `k`, `A`, `z`, `B`, `K`, `G`, `R`] {
		return error_with_code('Invalid escape: \\${(*re)[at + 1..end]}', at)
	}
	return RegexPiece{ next: end, kind: .repeatable }
}

fn regex_is_hex(b u8) bool {
	return b.is_digit() || (b | 32 >= `a` && b | 32 <= `f`)
}

fn regex_parse_hex(re &string, at int, digits int) !RegexPiece {
	if at >= re.len { return error_with_code('Invalid hex escape', at) }
	if at + digits <= re.len {
		mut all := true
		for index in at .. at + digits {
			if !regex_is_hex((*re)[index]) { all = false }
		}
		if all { return RegexPiece{ next: at + digits, kind: .repeatable } }
	}
	if (*re)[at] == `{` {
		mut next := at + 1
		for next < re.len {
			b := (*re)[next]
			if b == `}` && next > at + 1 { return RegexPiece{ next: next + 1, kind: .repeatable } }
			if !regex_is_hex(b) || next - at - 1 >= 8 { break }
			next++
		}
	}
	return error_with_code('Invalid hex escape', at)
}

fn regex_parse_class(re &string, open int) !RegexPiece {
	mut at := open + 1
	if at < re.len && (*re)[at] == `^` { at++ }
	if at < re.len && (*re)[at] == `]` { at++ }
	mut nest := 1
	for {
		if at >= re.len { return error_with_code('Invalid character class', at) }
		match (*re)[at] {
			`\\` {
				at = regex_parse_escape(re, at, true)!.next
			}
			`[` {
				nest++
				at++
				if at < re.len && (*re)[at] == `^` { at++ }
				if at < re.len && (*re)[at] == `]` { at++ }
			}
			`]` {
				nest--
				at++
				if nest == 0 { break }
			}
			else {
				at += regex_codepoint_len((*re)[at])
			}
		}
	}
	return RegexPiece{ next: at, kind: .repeatable }
}

fn regex_parse_group(re &string, open int, depth int) !RegexPiece {
	if depth + 1 >= regex_max_depth { return error_with_code('Pattern too deeply nested', open) }
	at := open + 1
	rest := (*re)[at..]
	mut skip := 0
	mut kind := RegexPieceKind.repeatable
	if rest.starts_with('?=') || rest.starts_with('?!') {
		skip = 2
		kind = .fixed
	} else if rest.starts_with('?<=') || rest.starts_with('?<!') {
		skip = 3
		kind = .fixed
	} else if rest.starts_with('?<') || rest.starts_with("?'") {
		close := if rest.starts_with('?<') { '>' } else { "'" }
		skip = regex_group_name_len(rest[1..], close) or { return error_with_code('Could not parse group name', at) } + 1
	} else if rest.starts_with('?P<') {
		skip = regex_group_name_len(rest[2..], '>') or { return error_with_code('Could not parse group name', at) } + 2
	} else if rest.starts_with('?P=') || rest.starts_with('?P>') {
		close := re.index_after(')', at) or { return error_with_code('Invalid back reference', at) }
		return RegexPiece{ next: close + 1, kind: .repeatable }
	} else if rest.starts_with('?>') {
		skip = 2
	} else if rest.starts_with('*') {
		for verb in ['*FAIL)', '*F)', '*ACCEPT)', '*COMMIT)', '*SKIP)', '*PRUNE)'] {
			if rest.starts_with(verb) { return RegexPiece{ next: at + verb.len, kind: .fixed } }
		}
		return error_with_code('Target of repeat operator is invalid', at)
	} else if rest.starts_with('?') && !rest.starts_with('?~') && !rest.starts_with('?(') {
		return regex_parse_flags(re, at, depth + 1)!
	}
	inner := regex_parse_alternation(re, at + skip, depth + 1)!
	if inner.next >= re.len { return error_with_code('Opening parenthesis without closing parenthesis', inner.next) }
	if (*re)[inner.next] != `)` { return error_with_code('General parsing error: expected close paren', inner.next) }
	return RegexPiece{ next: inner.next + 1, kind: kind }
}

// regex_group_name_len is the length of `<name>` at the start of s, as
// fancy-regex's parse_unrestricted_name reads it.
fn regex_group_name_len(s string, close string) ?int {
	if s.len <= 1 + close.len { return none }
	end := s[1..].index(close) or { return none }
	if end == 0 { return none }
	return 1 + end + close.len
}

// regex_parse_flags parses (?flags) and (?flags:...) with `?` at `at`.
fn regex_parse_flags(re &string, at int, depth int) !RegexPiece {
	start := at + 1
	mut next := start
	mut negated := false
	for {
		if next >= re.len { return error_with_code('Opening parenthesis without closing parenthesis', next) }
		b := (*re)[next]
		match b {
			`i`, `m`, `R`, `s`, `U`, `x` {}
			`u` {
				if negated { return error_with_code('Changing Unicode mode inline is not supported', next) }
			}
			`-` {
				if negated { return regex_unknown_flag(re, start, next) }
				negated = true
			}
			`)` {
				if next == start || (negated && next == start + 1) { return regex_unknown_flag(re, start, next) }
				return RegexPiece{ next: next + 1, kind: .empty }
			}
			`:` {
				if negated && next == start + 1 { return regex_unknown_flag(re, start, next) }
				inner := regex_parse_alternation(re, next + 1, depth)!
				if inner.next >= re.len { return error_with_code('Opening parenthesis without closing parenthesis', inner.next) }
				if (*re)[inner.next] != `)` { return error_with_code('General parsing error: expected close paren', inner.next) }
				return RegexPiece{ next: inner.next + 1, kind: inner.kind }
			}
			else { return regex_unknown_flag(re, start, next) }
		}
		next++
	}
	return error('unreachable')
}

fn regex_unknown_flag(re &string, start int, end int) IError {
	after := imin(re.len, end + regex_codepoint_len((*re)[end]))
	return error_with_code('Unknown group flag: (?${(*re)[start..after]}', start)
}

// regex_replacement is Zed's replacement for a regex match: the template
// with `\\`, `\n` and `\t` resolved, then fancy-regex's expansion. `$$` is a
// dollar sign, `${name}` and `$name` a group by name or number (`$0` the
// whole match), a missing group nothing, and another `$` itself. An
// undelimited reference ends before its first non-ASCII character unless a
// group has the whole name, as Zed's delimit_capture_references arranges.
fn regex_replacement(text &string, range SelectionRange, pattern &string, options SearchOptions, template &string) string {
	prepared := regex_template_escapes(template)
	if !prepared.contains('$') { return prepared }
	source := regex_source(pattern, options.ignore_case)
	mut re := regex.regex_opt(source) or { return prepared }
	hit := (*text)[range.start..range.end]
	lowered := if options.ignore_case { hit.to_lower() } else { ''.to_owned() }
	subject := if options.ignore_case && lowered.len == hit.len { lowered.clone() } else { hit.clone() }
	subject_length := subject.len
	start, end := re.match_string(subject)
	if start != 0 || end != subject_length { return prepared }
	mut out := []u8{cap: prepared.len}
	mut at := 0
	for at < prepared.len {
		ch := prepared[at]
		if ch != `$` {
			out << ch
			at++
			continue
		}
		at++
		if at < prepared.len && prepared[at] == `$` {
			out << `$`
			at++
			continue
		}
		delimited := at < prepared.len && prepared[at] == `{`
		name_start := if delimited { at + 1 } else { at }
		mut name_end := name_start
		for name_end < prepared.len {
			character := prepared[name_end..].runes()[0] or { break }
			if !is_word_character(character) { break }
			name_end += character.length_in_bytes()
		}
		if name_end == name_start || (delimited && (name_end >= prepared.len || prepared[name_end] != `}`)) {
			// Not a reference: the dollar sign stays.
			out << `$`
			continue
		}
		mut name := prepared[name_start..name_end]
		if !delimited && !regex_has_group(&re, &name) {
			mut ascii := 0
			for ascii < name.len && name[ascii] < 0x80 { ascii++ }
			if ascii > 0 && ascii < name.len {
				name = name[..ascii]
				name_end = name_start + ascii
			}
		}
		out << regex_group_text(&re, &hit, &name).bytes()
		at = if delimited { name_end + 1 } else { name_end }
	}
	return out.bytestr()
}

// regex_template_escapes resolves the escapes Zed allows in a replacement.
fn regex_template_escapes(template &string) string {
	mut out := []u8{cap: template.len}
	mut at := 0
	for at < template.len {
		if (*template)[at] == `\\` && at + 1 < template.len && (*template)[at + 1] in [`\\`, `n`, `t`] {
			out << match (*template)[at + 1] {
				`n` { u8(`\n`) }
				`t` { u8(`\t`) }
				else { u8(`\\`) }
			}
			at += 2
			continue
		}
		out << (*template)[at]
		at++
	}
	return out.bytestr()
}

fn regex_has_group(re &regex.RE, name &string) bool {
	if *name in re.group_map { return true }
	if !name.bytes().all(it.is_digit()) { return false }
	number := name.int()
	return number == 0 || number <= re.group_count
}

// regex_group_text is a group's text in the match: V numbers the groups
// from 0, fancy-regex from 1 after the whole match.
fn regex_group_text(re &regex.RE, hit &string, name &string) string {
	if *name in re.group_map {
		start, end := re.get_group_bounds_by_name(*name)
		return if start >= 0 && end >= start && end <= hit.len { (*hit)[start..end] } else { '' }
	}
	if name.len == 0 || !name.bytes().all(it.is_digit()) { return '' }
	number := name.int()
	if number == 0 { return hit.clone() }
	start, end := re.get_group_bounds_by_id(number - 1)
	return if start >= 0 && end >= start && end <= hit.len { (*hit)[start..end] } else { '' }
}
