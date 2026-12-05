// SPDX-License-Identifier: GPL-3.0-or-later
module rulesskillsmigration

pub fn format_default_rules_section(rules &[]RuleText) string {
	mut out := ''
	for rule in rules {
		if out.len > 0 {
			out += '\n\n'
		}
		out += '## ' + rule.title + '\n\n' + rust_trim(&rule.body)
	}
	return out
}

pub fn format_skill_file(name &string, body &string) string {
	mut output := '---\nname: ${*name}\ndescription: ${placeholder_description}\ndisable-model-invocation: true\n---\n'
	trimmed := rust_trim(body)
	if trimmed.len > 0 {
		output += '\n' + trimmed + '\n'
	}
	return output
}

pub fn slugify_skill_name(input &string) ?string {
	replaced := input.replace('&', '-and-')
	mut slug := []u8{}
	mut last_was_dash := true
	for ch in replaced.bytes() {
		mut mapped := ch
		if ch >= `A` && ch <= `Z` {
			mapped = ch + 32
		} else if !((ch >= `a` && ch <= `z`) || (ch >= `0` && ch <= `9`)) {
			if ch == ` ` || ch == `-` {
				mapped = `-`
			} else {
				continue
			}
		}
		if mapped == `-` {
			if last_was_dash {
				continue
			}
			last_was_dash = true
		} else {
			last_was_dash = false
		}
		slug << mapped
	}
	if slug.len > 0 && slug.last() == `-` {
		slug.delete_last()
	}
	if slug.len > 64 {
		slug.trim(64)
		for slug.len > 0 && slug.last() == `-` {
			slug.delete_last()
		}
	}
	if slug.len == 0 {
		return none
	}
	return slug.bytestr().clone()
}

fn rust_trim(text &string) string {
	chars := text.runes()
	mut first := 0
	mut last := chars.len
	for first < last && rust_whitespace(chars[first]) {
		first++
	}
	for last > first && rust_whitespace(chars[last - 1]) {
		last--
	}
	return chars[first..last].string()
}

fn rust_whitespace(ch rune) bool {
	return ch in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2000, 0x2001,
		0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028, 0x2029,
		0x202f, 0x205f, 0x3000]
}
