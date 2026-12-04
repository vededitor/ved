// SPDX-License-Identifier: GPL-3.0-or-later
module patchmetrics

import encoding.utf8
import reorderpatch
import strconv

// Typed implementation of the missing metrics::patch sibling. It uses the
// already translated owning Patch/Hunk payloads while preserving this parser's
// distinct header detection and discard behavior.
fn parse_metrics_patch(diff &string) reorderpatch.Patch {
	mut hunks := []reorderpatch.Hunk{}
	mut hunk := reorderpatch.Hunk{}
	mut current_file := ''.to_owned()
	mut in_header := true
	for line in reorderpatch.source_lines(diff) {
		if line.starts_with('--- ') || line.starts_with('+++') || line.starts_with('@@') {
			in_header = false
		}
		if in_header { continue }
		if line.starts_with('@@') {
			if hunk.lines.len > 0 { hunks << hunk.clone() }
			mut header := line.clone()
			for header.starts_with('@@') { header = header[2..] }
			parts := reorderpatch.rust_fields(&header)
			mut old_start := 0
			mut new_start := 0
			if parts.len >= 2 {
				old_text := parts[0].trim_left('-').all_before(',')
				new_text := parts[1].trim_left('+').all_before(',')
				old_start = int(strconv.parse_uint(old_text, 10, 64) or { 0 })
				new_start = int(strconv.parse_uint(new_text, 10, 64) or { 0 })
			}
			hunk = reorderpatch.Hunk{ old_start: old_start, new_start: new_start, filename: current_file.clone() }
		} else if line.starts_with('--- ') || line.starts_with('+++ ') {
			path := line[4..]
			trimmed := reorderpatch.rust_trim(&path)
			prefix := if line.starts_with('--- ') { 'a/' } else { 'b/' }
			name := if trimmed.starts_with(prefix) { trimmed[2..] } else { path.clone() }
			if name != '/dev/null' { current_file = name }
		} else {
			hunk.lines << reorderpatch.parse_patch_line(&line)
		}
	}
	if hunk.lines.len > 0 { hunks << hunk.clone() }
	return reorderpatch.Patch{ hunks: hunks }
}

enum CharClass {
	identifier
	newline
	whitespace
	punctuation
}

const multi_char_punctuation = ['>>>=', '<<=', '>>=', '...', '..=', '??=', '**=', '>>>', '::',
	'->', '=>', '==', '!=', '<=', '>=', '&&', '||', '<<', '>>', '..', '+=', '-=', '*=', '/=', '%=',
	'&=', '|=', '^=', '++', '--', '**', '??', '?.', ':=', '<-', '//', '/*', '*/']

fn char_class(character rune) CharClass {
	if character == `\n` || character == `\r` { return .newline }
	if utf8.is_space(character) { return .whitespace }
	if utf8.is_letter(character) || utf8.is_number(character) || character == `_` {
		return .identifier
	}
	return .punctuation
}

fn is_upper(character rune) bool {
	text := character.str()
	return utf8.to_lower(text.clone()) != text
}

fn is_lower(character rune) bool {
	text := character.str()
	return utf8.to_upper(text.clone()) != text
}

fn identifier_boundary(previous rune, current rune, next ?rune) bool {
	if !is_upper(current) { return false }
	if is_lower(previous) || utf8.is_number(previous) { return true }
	if is_upper(previous) {
		if following := next { return is_lower(following) }
	}
	return false
}

// Missing tokenize sibling port: returned tokens deliberately own their copies.
// This keeps temporary joined lines alive independently of token consumers.
pub fn tokenize(text &string) []string {
	chars := text.runes()
	mut tokens := []string{}
	mut i := 0
	for i < chars.len {
		start := i
		class := char_class(chars[i])
		i++
		if class == .punctuation {
			remaining := chars[start..].string()
			mut matched := false
			for punctuation in multi_char_punctuation {
				if remaining.starts_with(punctuation) {
					tokens << punctuation.clone()
					i = start + punctuation.len
					matched = true
					break
				}
			}
			if !matched { tokens << chars[start].str() }
			continue
		}
		for i < chars.len && char_class(chars[i]) == class { i++ }
		if class != .identifier {
			tokens << chars[start..i].string()
			continue
		}
		mut segment := start
		mut j := start
		for j < i {
			if chars[j] == `_` {
				if segment < j { tokens << chars[segment..j].string() }
				underscore_start := j
				for j < i && chars[j] == `_` { j++ }
				tokens << chars[underscore_start..j].string()
				segment = j
				continue
			}
			if j > segment {
				next := if j + 1 < i { ?rune(chars[j + 1]) } else { ?rune(none) }
				if identifier_boundary(chars[j - 1], chars[j], next) {
					tokens << chars[segment..j].string()
					segment = j
				}
			}
			j++
		}
		if segment < i { tokens << chars[segment..i].string() }
	}
	return tokens
}
