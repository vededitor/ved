// SPDX-License-Identifier: GPL-3.0-or-later
module markdownparser

import math

fn (mut state ParseState) push_event(range SourceRange, event MarkdownEvent) {
	match event.kind {
		.start {
			if state.depth == 0 {
				state.root_block_starts << range.start
				state.events << SpannedEvent{range: range, event: MarkdownEvent{kind: .root_start}}
			}
			state.depth++
			state.events << SpannedEvent{range: range, event: event}
		}
		.end {
			state.events << SpannedEvent{range: range, event: event}
			if state.depth > 0 {
				state.depth--
				if state.depth == 0 {
					state.events << SpannedEvent{range: range, event: MarkdownEvent{
						kind: .root_end
						root_index: state.root_block_starts.len - 1
					}}
				}
			}
		}
		.rule {
			if state.depth == 0 && !range.is_empty() {
				state.root_block_starts << range.start
				state.events << SpannedEvent{range: range, event: MarkdownEvent{kind: .root_start}}
				state.events << SpannedEvent{range: range, event: event}
				state.events << SpannedEvent{range: range, event: MarkdownEvent{
					kind: .root_end
					root_index: state.root_block_starts.len - 1
				}}
			} else {
				state.events << SpannedEvent{range: range, event: event}
			}
		}
		else { state.events << SpannedEvent{range: range, event: event} }
	}
}

pub fn build_heading_slugs(source &string, events &[]SpannedEvent, host &ParserHost) !map[string]int {
	mut slugs := map[string]int{}
	mut slug_counts := map[string]int{}
	mut inside_heading := false
	mut heading_text := ''
	mut heading_source_start := ?int(none)
	for item in events {
		event := &item.event
		if event.kind == .start && event.tag.kind == .heading {
			inside_heading = true
			heading_text = ''
			heading_source_start = none
		} else if event.kind == .end && event.end_tag.kind == .heading {
			if inside_heading {
				source_offset := heading_source_start or { item.range.start }
				base_slug := host.heading_slug(&heading_text)!
				count := slug_counts[base_slug]
				mut slug := if count == 0 { base_slug.clone() } else { '${base_slug}-${count}' }
				slug_counts[base_slug] = count + 1
				for (slug in slugs) {
					if next_count := slug_counts[base_slug] {
						if next_count >= max_duplicate_heading_slugs {
							slug = ''
							break
						}
						slug = '${base_slug}-${next_count}'
						slug_counts[base_slug] = next_count + 1
					} else {
						slug = ''
						break
					}
				}
				if slug.len > 0 { slugs[slug] = source_offset }
				inside_heading = false
			}
		} else if inside_heading {
			match event.kind {
				.text, .code {
					if heading_source_start == none { heading_source_start = int(item.range.start) }
					heading_text += source[item.range.start..item.range.end]
				}
				.substituted_text, .substituted_code {
					if heading_source_start == none { heading_source_start = int(item.range.start) }
					heading_text += event.text
				}
				else {}
			}
		}
	}
	return slugs
}

// Rust char::is_whitespace uses Unicode White_Space, not ASCII trim_space.
fn unicode_whitespace(character rune) bool {
	code := u32(character)
	return (code >= 0x09 && code <= 0x0d) || code == 0x20 || code == 0x85
		|| code == 0xa0 || code == 0x1680 || (code >= 0x2000 && code <= 0x200a)
		|| code == 0x2028 || code == 0x2029 || code == 0x202f
		|| code == 0x205f || code == 0x3000
}

fn rune_bytes(character rune) int {
	code := u32(character)
	if code <= 0x7f { return 1 }
	if code <= 0x7ff { return 2 }
	if code <= 0xffff { return 3 }
	return 4
}

fn ascii_whitespace(character u8) bool {
	return character == 32 || (character >= 9 && character <= 13)
}

pub fn trim_metadata_range(source &string, range SourceRange) SourceRange {
	text := source[range.start..range.end]
	characters := text.runes()
	mut start_offset := 0
	for character in characters {
		if !unicode_whitespace(character) { break }
		start_offset += rune_bytes(character)
	}
	mut end_offset := text.len
	mut index := characters.len
	for index > 0 {
		index--
		if !unicode_whitespace(characters[index]) { break }
		end_offset -= rune_bytes(characters[index])
	}
	start := range.start + start_offset
	return SourceRange{start: start, end: math.max(start, range.start + end_offset)}
}

pub fn parse_metadata_table_rows(source &string, source_range SourceRange) ?[]MetadataRow {
	mut rows := []MetadataRow{}
	mut line_start := source_range.start
	for line_start < source_range.end {
		mut line_end := line_start
		for line_end < source_range.end && (*source)[line_end] != 10 { line_end++ }
		if line_end < source_range.end { line_end++ }
		mut content_end := line_end
		for content_end > line_start && (*source)[content_end - 1] in [u8(13), 10] { content_end-- }
		line_text := source[line_start..content_end]
		if line_text.len == 0 { return none }
		first := line_text.runes()[0]
		if unicode_whitespace(first) { return none }
		delimiter := line_text.index(':') or { return none }
		key := trim_metadata_range(source, SourceRange{start: line_start, end: line_start + delimiter})
		value := trim_metadata_range(source, SourceRange{start: line_start + delimiter + 1, end: content_end})
		if key.is_empty() || value.is_empty() { return none }
		rows << MetadataRow{key: key, value: value}
		line_start = line_end
	}
	if rows.len == 0 { return none }
	return rows
}

pub fn is_br_tag(html &string) bool {
	trimmed := trim_metadata_range(html, SourceRange{end: html.len})
	if trimmed.end - trimmed.start < 2 || (*html)[trimmed.start] != 60 || (*html)[trimmed.end - 1] != 62 {
		return false
	}
	mut start := trimmed.start + 1
	mut end := trimmed.end - 1
	if end > start && (*html)[end - 1] == 47 { end-- }
	for start < end && ascii_whitespace((*html)[start]) { start++ }
	mut token_end := start
	for token_end < end && !ascii_whitespace((*html)[token_end]) { token_end++ }
	return html[start..token_end].to_lower() == 'br'
}

// The candidate is returned as a range into the caller's borrowed source.
// It therefore cannot escape as a reference to temporary slice storage.
pub fn yaml_frontmatter_candidate(text &string) ?SourceRange {
	if !text.starts_with('---') { return none }
	mut opening_end := 3
	for opening_end < text.len && (*text)[opening_end] != 10 && ascii_whitespace((*text)[opening_end]) {
		opening_end++
	}
	if opening_end >= text.len || (*text)[opening_end] != 10 { return none }
	after_opening := opening_end + 1
	mut first_content := after_opening
	for first_content < text.len && (*text)[first_content] in [u8(32), 9, 11, 12] { first_content++ }
	if first_content >= text.len || (*text)[first_content] in [u8(13), 10] { return none }
	mut line_start := after_opening
	for line_start < text.len {
		mut line_end := line_start
		for line_end < text.len && (*text)[line_end] != 10 { line_end++ }
		if line_end < text.len { line_end++ }
		if line_end - line_start >= 3
			&& (text[line_start..line_start + 3] == '---' || text[line_start..line_start + 3] == '...') {
			mut suffix := line_start + 3
			for suffix < line_end && (*text)[suffix] == 32 { suffix++ }
			if suffix + 1 < line_end && (*text)[suffix] == 13 && (*text)[suffix + 1] == 10 {
				return SourceRange{end: suffix + 2}
			} else if suffix < line_end && (*text)[suffix] in [u8(13), 10] {
				return SourceRange{end: suffix + 1}
			} else if suffix == line_end {
				return SourceRange{end: suffix}
			}
		}
		line_start = line_end
	}
	return none
}

pub fn extract_code_content_range(text &string) SourceRange {
	if text.len == 0 { return SourceRange{} }
	mut start_ticks := 0
	for start_ticks < text.len && (*text)[start_ticks] == 96 { start_ticks++ }
	if start_ticks == 0 || start_ticks > text.len { return SourceRange{end: text.len} }
	mut end_ticks := 0
	for end_ticks < text.len && (*text)[text.len - end_ticks - 1] == 96 { end_ticks++ }
	if end_ticks != start_ticks || text.len < start_ticks + end_ticks {
		return SourceRange{end: text.len}
	}
	return SourceRange{start: start_ticks, end: text.len - end_ticks}
}

pub fn extract_code_block_content_range(text &string) SourceRange {
	mut range := SourceRange{end: text.len}
	if text.len == 0 || (*text)[0] !in [u8(96), 126] { return range }
	fence_character := (*text)[0]
	mut opening_fence_len := 0
	for opening_fence_len < text.len && (*text)[opening_fence_len] == fence_character {
		opening_fence_len++
	}
	if opening_fence_len < 3 { return range }
	range.start += opening_fence_len
	mut newline_index := range.start
	for newline_index < text.len && (*text)[newline_index] != 10 { newline_index++ }
	if newline_index < text.len { range.start = newline_index + 1 }
	mut trimmed_end := text.len
	for trimmed_end > 0 && (*text)[trimmed_end - 1] in [u8(13), 10] { trimmed_end-- }
	mut closing_line_start := trimmed_end
	for closing_line_start > 0 && (*text)[closing_line_start - 1] != 10 { closing_line_start-- }
	if closing_line_start >= range.start {
		mut closing_fence_start := closing_line_start
		for closing_fence_start < trimmed_end && (*text)[closing_fence_start] == 32 { closing_fence_start++ }
		indentation_len := closing_fence_start - closing_line_start
		mut closing_fence_end := closing_fence_start
		for closing_fence_end < trimmed_end && (*text)[closing_fence_end] == fence_character {
			closing_fence_end++
		}
		mut trailing_whitespace := true
		for index in closing_fence_end .. trimmed_end {
			if (*text)[index] !in [u8(32), 9] { trailing_whitespace = false; break }
		}
		if indentation_len <= 3 && closing_fence_end - closing_fence_start >= opening_fence_len
			&& trailing_whitespace {
			range.end = closing_line_start
		}
	}
	if range.start > range.end { range.end = range.start }
	return range
}

fn event_for(text &string, range SourceRange, parsed &string) SpannedEvent {
	if *parsed == text[range.start..range.end] {
		return SpannedEvent{range: range, event: MarkdownEvent{kind: .text}}
	}
	return SpannedEvent{range: range, event: MarkdownEvent{kind: .substituted_text, text: parsed.clone()}}
}

pub fn build_footnote_definitions(events &[]SpannedEvent) map[string]int {
	mut definitions := map[string]int{}
	mut current_label := ''
	mut has_label := false
	for item in events {
		if item.event.kind == .start && item.event.tag.kind == .footnote_definition {
			current_label = item.event.tag.label.copy_text()
			has_label = true
		} else if item.event.kind == .end && item.event.end_tag.kind == .footnote_definition {
			has_label = false
		} else if item.event.kind == .text && has_label {
			if current_label !in definitions { definitions[current_label] = item.range.start }
			has_label = false
		}
	}
	return definitions
}
