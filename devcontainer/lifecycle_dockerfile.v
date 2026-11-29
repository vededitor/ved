// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import log

pub struct ParsedFromLine implements IClone {
pub mut:
	image string
	alias ?string
}

fn dockerfile_whitespace(character rune) bool {
	return (character >= 0x9 && character <= 0xd)
		|| character in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000]
		|| (character >= 0x2000 && character <= 0x200a)
}

pub fn dockerfile_trim(text string) string {
	mut start := 0
	mut end := 0
	mut offset := 0
	mut leading := true
	for character in text.runes() {
		length := character.str().len
		if leading && dockerfile_whitespace(character) {
			start = offset + length
		} else {
			leading = false
		}
		if !dockerfile_whitespace(character) { end = offset + length }
		offset += length
	}
	if end <= start { return '' }
	return text[start..end].clone()
}

pub fn dockerfile_lines(text string) []string {
	if text.len == 0 { return []string{} }
	mut result := []string{}
	mut start := 0
	for index, character in text {
		if character != `\n` { continue }
		end := if index > start && text[index - 1] == `\r` { index - 1 } else { index }
		result << text[start..end].clone()
		start = index + 1
	}
	if start < text.len { result << text[start..].clone() }
	return result
}

fn dockerfile_words(text string) []string {
	mut result := []string{}
	mut offset := 0
	mut start := 0
	mut in_word := false
	for character in text.runes() {
		length := character.str().len
		if dockerfile_whitespace(character) {
			if in_word { result << text[start..offset].clone() }
			in_word = false
		} else if !in_word {
			start = offset
			in_word = true
		}
		offset += length
	}
	if in_word { result << text[start..].clone() }
	return result
}

fn dockerfile_ascii_equal(left string, right string) bool {
	if left.len != right.len { return false }
	for index, value in left {
		other := right[index]
		a := if value >= `A` && value <= `Z` { value + u8(32) } else { value }
		b := if other >= `A` && other <= `Z` { other + u8(32) } else { other }
		if a != b { return false }
	}
	return true
}

// Parse FROM case-insensitively, ignoring --platform-like flag tokens before
// the first image token. The next two tokens may name an AS alias.
pub fn parse_from_line(line string) ?ParsedFromLine {
	tokens := dockerfile_words(line)
	if tokens.len == 0 || !dockerfile_ascii_equal(tokens[0].clone(), 'FROM') { return none }
	mut image_index := 1
	for image_index < tokens.len && tokens[image_index].starts_with('--') { image_index++ }
	if image_index >= tokens.len { return none }
	mut alias := ?string(none)
	if image_index + 2 < tokens.len && dockerfile_ascii_equal(tokens[image_index + 1].clone(), 'as') {
		alias = tokens[image_index + 2].clone()
	}
	return ParsedFromLine{ image: tokens[image_index].clone(), alias: alias }
}

pub fn dockerfile_inject_alias(content string, alias string, build_target ?string) string {
	lines := dockerfile_lines(content.clone())
	mut selected_line := -1
	mut selected := ParsedFromLine{}
	for index, line in lines {
		if parsed := parse_from_line(line.clone()) {
			if target := build_target {
				if existing := parsed.alias {
					if dockerfile_ascii_equal(existing.clone(), target.clone()) {
						selected_line = index
						selected = parsed.clone()
					}
				}
			} else {
				selected_line = index
				selected = parsed.clone()
			}
		}
	}
	if selected_line < 0 {
		if target := build_target {
			log.warn('Build target stage "${target}" not found in Dockerfile; leaving it unmodified')
		} else {
			log.warn('No FROM instruction found in Dockerfile; leaving it unmodified')
		}
		return content.clone()
	}
	if existing := selected.alias { return '${content}\nFROM ${existing} AS ${alias}' }
	// Appending an alias to a continued FROM instruction corrupts the statement.
	if dockerfile_trim(lines[selected_line].clone()).ends_with('\\') {
		log.warn('FROM instruction spans multiple lines via `\\` continuation; cannot inject stage alias, leaving Dockerfile unmodified')
		return content.clone()
	}
	mut result := []string{}
	for index, line in lines {
		result << if index == selected_line { '${line} AS ${alias}' } else { line.clone() }
	}
	return result.join('\n') + if content.ends_with('\n') { '\n' } else { '' }
}

pub fn image_from_dockerfile(content string, target ?string) ?string {
	mut stages := []ParsedFromLine{}
	for line in dockerfile_lines(content) {
		if stage := parse_from_line(line) { stages << stage.clone() }
	}
	mut index := stages.len - 1
	if selected := target {
		index = -1
		for position, stage in stages {
			if alias := stage.alias {
				if dockerfile_ascii_equal(alias.clone(), selected.clone()) { index = position }
			}
		}
	}
	if index < 0 { return none }
	// Only preceding stages are eligible aliases, so following links always
	// moves backwards and cannot form a cycle.
	for {
		image := stages[index].image.clone()
		mut previous := -1
		for position in 0 .. index {
			if alias := stages[position].alias {
				if dockerfile_ascii_equal(alias.clone(), image.clone()) { previous = position }
			}
		}
		if previous < 0 { return image }
		index = previous
	}
	return none
}
