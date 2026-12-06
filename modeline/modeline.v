// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/language/src/modeline.rs.
module modeline

import encoding.utf8

pub struct EmacsVariable implements IClone {
pub:
	name  string
	value string
}

pub struct VimVariable implements IClone {
pub:
	name  string
	value ?string
}

pub struct ModelineSettings implements IClone {
pub mut:
	mode                     ?string
	tab_size                 ?u32
	hard_tabs                ?bool
	indent_size              ?u32
	auto_indent              ?bool
	preferred_line_length    ?u32
	ensure_final_newline     ?bool
	show_trailing_whitespace ?bool
	emacs_extra_variables    []EmacsVariable
	vim_extra_variables      []VimVariable
}

pub fn (settings &ModelineSettings) has_settings() bool {
	return settings.mode != none || settings.tab_size != none || settings.hard_tabs != none
		|| settings.indent_size != none || settings.auto_indent != none
		|| settings.preferred_line_length != none || settings.ensure_final_newline != none
		|| settings.show_trailing_whitespace != none || settings.emacs_extra_variables.len > 0
		|| settings.vim_extra_variables.len > 0
}

pub fn parse_modeline(first_lines &[]string, last_lines &[]string) ?ModelineSettings {
	mut settings := ModelineSettings{}
	parse_modelines(first_lines, mut settings)
	parse_emacs_local_variables(last_lines, mut settings)
	if !settings.has_settings() { parse_vim_modelines(last_lines, mut settings) }
	if settings.has_settings() { return settings }
	return none
}

fn parse_modelines(lines &[]string, mut settings ModelineSettings) {
	for line in lines {
		parse_emacs_modeline(line, mut settings)
		if settings.has_settings() { return }
	}
	parse_vim_modelines(lines, mut settings)
}

// Rust trim/split_whitespace and regex \s use Unicode White_Space.
fn trim_unicode(text &string) string {
	runes := text.runes()
	mut first := 0
	mut last := runes.len
	for first < last && utf8.is_space(runes[first]) { first++ }
	for last > first && utf8.is_space(runes[last - 1]) { last-- }
	return runes[first..last].string()
}

fn split_whitespace(text &string) []string {
	chars := text.runes()
	mut output := []string{}
	mut start := 0
	for start < chars.len {
		for start < chars.len && utf8.is_space(chars[start]) { start++ }
		mut end := start
		for end < chars.len && !utf8.is_space(chars[end]) { end++ }
		if end > start { output << chars[start..end].string() }
		start = end
	}
	return output
}

fn parse_emacs_modeline(line &string, mut settings ModelineSettings) {
	mut opening_search := 0
	for opening_search + 3 <= line.len {
		start := line.index_after('-*-', opening_search) or { return }
		body_start := start + 3
		mut closing_search := body_start
		for closing_search + 3 <= line.len {
			end := line.index_after('-*-', closing_search) or { break }
			body := (*line)[body_start..end]
			trimmed := trim_unicode(&body)
			// Leading/trailing regex \s* may consume newlines; the capture may not.
			// Empty captures fail, but an all-whitespace non-newline character can be captured.
			if body.len > 0 && !trimmed.contains('\n') && (trimmed.len > 0 || body.runes().any(it != `\n`)) {
				for part in trimmed.split(';') { parse_emacs_key_value(&part, mut settings, true) }
				return
			}
			closing_search = end + 1
		}
		opening_search = body_start
	}
}

fn parse_emacs_local_variables(lines &[]string, mut settings ModelineSettings) {
	marker := 'Local Variables:'
	mut start := -1
	mut prefix := ''
	mut suffix := ''
	for i, line in lines {
		if index := line.index(marker) {
			start = i
			prefix = line[..index]
			suffix = line[index + marker.len..]
			break
		}
	}
	if start < 0 { return }
	mut continuation := ''
	for i, line in lines {
		if i <= start { continue }
		if !line.starts_with(prefix) || line.len < prefix.len + suffix.len { return }
		after_prefix := line[prefix.len..]
		if !after_prefix.ends_with(suffix) { return }
		body := after_prefix[..after_prefix.len - suffix.len]
		content := trim_unicode(&body)
		if content.ends_with('\\') {
			continuation += content[..content.len - 1]
			continue
		}
		to_parse := if continuation.len == 0 { content.clone() } else { continuation + content }
		if to_parse == 'End:' { return }
		parse_emacs_key_value(&to_parse, mut settings, false)
		continuation = ''
	}
}

fn nonzero_u32(text &string) ?u32 {
	if text.len == 0 { return none }
	mut start := 0
	if (*text)[0] == `+` { start = 1 }
	if start == text.len { return none }
	mut result := u64(0)
	for i in start .. text.len {
		if (*text)[i] < `0` || (*text)[i] > `9` { return none }
		result = result * 10 + u64((*text)[i] - `0`)
		if result > u64(4294967295) { return none }
	}
	if result == 0 { return none }
	return u32(result)
}

fn parse_emacs_key_value(raw &string, mut settings ModelineSettings, bare bool) {
	part := trim_unicode(raw)
	if part.len == 0 { return }
	if index := part.index(':') {
		key_part := part[..index]
		value_part := part[index + 1..]
		key_trimmed := trim_unicode(&key_part)
		key := utf8.to_lower(key_trimmed)
		value := trim_unicode(&value_part)
		match key {
			'mode' { settings.mode = value.clone() }
			'c-basic-offset', 'python-indent-offset' {
				if size := nonzero_u32(&value) { settings.indent_size = size }
			}
			'fill-column' {
				if size := nonzero_u32(&value) { settings.preferred_line_length = size }
			}
			'tab-width' {
				if size := nonzero_u32(&value) { settings.tab_size = size }
			}
			'indent-tabs-mode' { settings.hard_tabs = value != 'nil' }
			'electric-indent-mode' { settings.auto_indent = value != 'nil' }
			'require-final-newline' { settings.ensure_final_newline = value != 'nil' }
			'show-trailing-whitespace' { settings.show_trailing_whitespace = value != 'nil' }
			else { settings.emacs_extra_variables << EmacsVariable{key.clone(), value.clone()} }
		}
	} else if bare {
		settings.mode = part.clone()
	}
}

fn parse_vim_modelines(lines &[]string, mut settings ModelineSettings) {
	for line in lines { parse_vim_modeline(line, mut settings) }
}

// Scan the two source regex alternatives in their original precedence order.
// Rune offsets preserve Unicode whitespace boundaries without byte guessing.
fn vim_options(line &string, second_form bool) ?string {
	chars := line.runes()
	for i in 0 .. chars.len {
		if i > 0 && !utf8.is_space(chars[i - 1]) { continue }
		mut marker_len := 0
		if i + 3 <= chars.len && chars[i] == `v` && chars[i + 1] == `i` && chars[i + 2] == `:` {
			marker_len = 3
		}
		if i + 4 <= chars.len && (chars[i] == `v` || (second_form && chars[i] == `V`))
			&& chars[i + 1] == `i` && chars[i + 2] == `m` && chars[i + 3] == `:` {
			marker_len = 4
		}
		if i > 0 && i + 3 <= chars.len && chars[i] == `e` && chars[i + 1] == `x` && chars[i + 2] == `:` {
			marker_len = 3
		}
		if marker_len == 0 { continue }
		mut begin := i + marker_len
		for begin < chars.len && utf8.is_space(chars[begin]) { begin++ }
		if second_form {
			if begin + 2 > chars.len || chars[begin] != `s` || chars[begin + 1] != `e` { continue }
			begin += 2
			if begin < chars.len && chars[begin] == `t` { begin++ }
			if begin >= chars.len || !utf8.is_space(chars[begin]) { continue }
			for begin < chars.len && utf8.is_space(chars[begin]) { begin++ }
			mut end := begin
			for end < chars.len {
				if chars[end] == `:` { return chars[begin..end].string() }
				if chars[end] == `\\` {
					if end + 1 >= chars.len || chars[end + 1] == `\n` { break }
					end += 2
				} else {
					end++
				}
			}
		} else {
			mut end := begin
			for end < chars.len && chars[end] != `\n` { end++ }
			if end > begin { return chars[begin..end].string() }
		}
	}
	return none
}

fn parse_vim_modeline(line &string, mut settings ModelineSettings) {
	if options := vim_options(line, true) {
		parse_vim_settings(&options, mut settings)
		return
	}
	if options := vim_options(line, false) { parse_vim_settings(&options, mut settings) }
}

fn split_colon_unescape(input &string) []string {
	chars := input.runes()
	mut split := []string{}
	mut current := []rune{}
	mut i := 0
	for i < chars.len {
		c := chars[i]
		if c == `\\` {
			i++
			current << if i < chars.len { chars[i] } else { `\\` }
		} else if c == `:` {
			split << rune_text(&current)
			current.clear()
		} else {
			current << c
		}
		i++
	}
	split << rune_text(&current)
	return split
}

fn parse_vim_settings(content &string, mut settings ModelineSettings) {
	parts := split_colon_unescape(content)
	for colon_part in parts {
		for part in split_whitespace(&colon_part) {
			if index := part.index('=') {
				key := part[..index]
				value := part[index + 1..]
				match key {
					'ft', 'filetype' { settings.mode = value.clone() }
					'ts', 'tabstop' {
						if size := nonzero_u32(&value) { settings.tab_size = size }
					}
					'sw', 'shiftwidth' {
						if size := nonzero_u32(&value) { settings.indent_size = size }
					}
					'tw', 'textwidth' {
						if size := nonzero_u32(&value) { settings.preferred_line_length = size }
					}
					else { settings.vim_extra_variables << VimVariable{key.clone(), value.clone()} }
				}
			} else {
				match part {
					'ai', 'autoindent' { settings.auto_indent = true }
					'noai', 'noautoindent' { settings.auto_indent = false }
					'et', 'expandtab' { settings.hard_tabs = false }
					'noet', 'noexpandtab' { settings.hard_tabs = true }
					'eol', 'endofline' { settings.ensure_final_newline = true }
					'noeol', 'noendofline' { settings.ensure_final_newline = false }
					'set' {}
					else { settings.vim_extra_variables << VimVariable{ name: part.clone() } }
				}
			}
		}
	}
}

fn rune_text(chars &[]rune) string {
	mut result := ''
	for value in chars { result += (*value).str() }
	return result
}
