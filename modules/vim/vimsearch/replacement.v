// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

// convert a vim query into something more usable by zed.
// we don't attempt to fully convert between the two regex syntaxes,
// but we do flip \( and \) to ( and ) (and vice-versa) in the pattern,
// convert \+, \{ and \} to +, { and } in the pattern,
// convert \0..\9 to $0..$9 in the replacement so that common idioms work,
// and escape literal `$` to `$$` in the replacement so vim's literal `$`
// is not interpreted as a Rust regex capture-group reference.
pub fn parse_replacement(text &string) ?Replacement {
	chars := text.runes()
	if chars.len == 0 { return none }
	delimiter := chars[0]
	if is_unicode_alphanumeric(delimiter) || delimiter in [`"`, `|`, `'`] { return none }
	mut pattern := []rune{}
	mut replacement := []rune{}
	mut flags := []rune{}
	mut escaped := false
	// 0 - parsing search
	// 1 - parsing replacement
	// 2 - parsing flags
	mut phase := 0
	for i in 1 .. chars.len {
		c := chars[i]
		if escaped {
			escaped = false
			if phase == 1 && c >= `0` && c <= `9` {
				append_phase(phase, `$`, mut pattern, mut replacement, mut flags)
			} else if phase == 1 && c == `$` {
				// Second '$' escapes by fallthrough
				append_phase(phase, `$`, mut pattern, mut replacement, mut flags)
				// Vim's default regex syntax escapes grouping and repetition operators,
				// while Zed's regex syntax uses them unescaped.
			} else if phase == 0 && c in [`(`, `)`, `+`, `{`, `}`] {
			} else if c != delimiter {
				append_phase(phase, `\\`, mut pattern, mut replacement, mut flags)
			}
			append_phase(phase, c, mut pattern, mut replacement, mut flags)
		} else if c == `\\` {
			escaped = true
		} else if c == delimiter {
			if phase < 2 { phase++ } else { break }
		} else {
			// escape unescaped parens
			if phase == 0 && c in [`(`, `)`] {
				append_phase(phase, `\\`, mut pattern, mut replacement, mut flags)
			} else if phase == 1 && c == `$` {
				// '$' is not special in the replacement clause,
				// so we also escape here.
				append_phase(phase, `$`, mut pattern, mut replacement, mut flags)
			}
			append_phase(phase, c, mut pattern, mut replacement, mut flags)
		}
	}
	mut case_sensitive := ?bool(none)
	mut flag_g := false
	mut flag_n := false
	mut flag_c := false
	for c in flags {
		match c {
			`g` { flag_g = !flag_g }
			`n` { flag_n = true }
			`c` { flag_c = true }
			`i` { case_sensitive = false }
			`I` { case_sensitive = true }
			else {}
		}
	}
	return Replacement{ search: pattern.string(), replacement: replacement.string(), case_sensitive: case_sensitive, flag_g: flag_g, flag_n: flag_n, flag_c: flag_c }
}

fn append_phase(phase int, c rune, mut search []rune, mut replacement []rune, mut flags []rune) {
	match phase {
		0 { search << c }
		1 { replacement << c }
		else { flags << c }
	}
}

// regex::escape's ASCII metacharacters, including verbose/set-syntax markers.
pub fn escape_regex(text &string) string {
	mut result := []u8{cap: text.len * 2}
	for c in text.bytes() {
		if c in [`\\`, `.`, `+`, `*`, `?`, `(`, `)`, `|`, `[`, `]`, `{`, `}`, `^`, `$`, `#`, `&`,
			`-`, `~`] {
			result << `\\`
		}
		result << c
	}
	return result.bytestr()
}
