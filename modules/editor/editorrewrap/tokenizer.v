// SPDX-License-Identifier: GPL-3.0-or-later
module editorrewrap

import encoding.utf8
import modules.text.textrope

pub fn char_len_with_expanded_tabs(offset int, text &string, tab_size u32) int {
	assert tab_size > 0
	mut width := offset
	for ch in text.runes() { width += if ch == `\t` { int(tab_size) - width % int(tab_size) } else { 1 } }
	return width - offset
}

pub struct WordBreakingTokenizer['a] implements Owned {
	input &'a string
mut:
	offset int
}

pub fn new_tokenizer['a](input &'a string) WordBreakingTokenizer['a] {
	return WordBreakingTokenizer['a]{input: input}
}

pub fn is_char_ideographic(ch rune) bool {
	for range in ideographic_script_ranges { if ch >= range.start && ch <= range.end { return true } }
	return false
}
pub fn is_grapheme_ideographic(text &string) bool {
	for ch in text.runes() { if is_char_ideographic(ch) { return true } }
	return false
}
pub fn is_non_breaking_whitespace(ch rune) bool { return ch in [rune(0x00a0), 0x2007, 0x202f] }
pub fn is_grapheme_whitespace(text &string) bool {
	for ch in text.runes() { if utf8.is_space(ch) && !is_non_breaking_whitespace(ch) { return true } }
	return false
}
pub fn should_stay_with_preceding_ideograph(text &string) bool {
	characters := text.runes()
	return characters.len > 0 && characters[0] in [`。`, `、`, `，`, `？`, `！`, `：`, `；`, `…`]
}

pub enum WordBreakKind { word inline_whitespace newline }
pub struct WordBreakToken['a] {
pub:
	kind WordBreakKind
	token &'a string
	grapheme_len int
}

struct WordTokenExtent {
	kind WordBreakKind
	start int
	end int
	grapheme_len int
}

pub fn (mut tokenizer WordBreakingTokenizer['a]) next['a]() ?WordBreakToken['a] {
	extent := next_word_extent(tokenizer.input, tokenizer.offset) or { return none }
	tokenizer.offset = extent.end
	return WordBreakToken['a]{extent.kind, &tokenizer.input[extent.start..extent.end], extent.grapheme_len}
}

fn next_word_extent(input &string, start int) ?WordTokenExtent {
	if start >= input.len { return none }
	remaining := &(*input)[start..]
	boundaries := textrope.grapheme_boundaries(remaining)
	if boundaries.len < 2 { return none }
	first := &remaining[..boundaries[1]]
	newline := *first == '\n'
	whitespace := is_grapheme_whitespace(first)
	mut end := boundaries[1]
	mut count := 1
	if is_grapheme_ideographic(first) && !whitespace {
		if boundaries.len > 2 {
			next := &remaining[boundaries[1]..boundaries[2]]
			if should_stay_with_preceding_ideograph(next) { end = boundaries[2]; count++ }
		}
	} else {
		// The pinned Rust code retains the first split_word_bound_indices item
		// (whose index is zero) without advancing it in the loop. Since end is
		// already positive, that check never truncates this run. Preserve that
		// behavior, including punctuation attached to a preceding Latin word.
		for index in 1 .. boundaries.len - 1 {
			grapheme := &remaining[boundaries[index]..boundaries[index + 1]]
			if is_grapheme_whitespace(grapheme) != whitespace || (*grapheme == '\n') != newline { break }
			end = boundaries[index + 1]
			count++
		}
	}
	kind := if end == 1 && (*remaining)[0] == `\n` { WordBreakKind.newline }
		else if whitespace { WordBreakKind.inline_whitespace } else { WordBreakKind.word }
	return WordTokenExtent{kind, start, start + end, count}
}

fn trim_end(text &string) string {
	mut end := text.len
	for ch in text.runes().reverse() { if !utf8.is_space(ch) { break }; end -= ch.str().len }
	return (*text)[..end]
}
fn trim_start(text &string) string {
	mut start := 0
	for ch in text.runes() { if !utf8.is_space(ch) { break }; start += ch.str().len }
	return (*text)[start..]
}

pub fn wrap_with_prefix(first_line_prefix string, subsequent_lines_prefix string, unwrapped_text string,
	wrap_column int, tab_size u32, preserve_existing_whitespace bool) string {
	assert wrap_column >= 0
	first_length := char_len_with_expanded_tabs(0, &first_line_prefix, tab_size)
	subsequent_length := char_len_with_expanded_tabs(0, &subsequent_lines_prefix, tab_size)
	mut wrapped := ''.to_owned()
	mut current := first_line_prefix
	mut first_line := true
	mut tokenizer := new_tokenizer(&unwrapped_text)
	mut current_length := first_length
	mut in_whitespace := false
	for {
		token := tokenizer.next() or { break }
		preceding_whitespace := in_whitespace
		prefix_length := if first_line { first_length } else { subsequent_length }
		match token.kind {
			.word {
				in_whitespace = false
				if current_length + token.grapheme_len > wrap_column && current_length != prefix_length {
					wrapped += trim_end(&current) + '\n'
					first_line = false
					current = subsequent_lines_prefix.clone()
					current_length = subsequent_length
				}
				current += *token.token
				current_length += token.grapheme_len
			}
			.inline_whitespace {
				in_whitespace = true
				if preceding_whitespace && !preserve_existing_whitespace { continue }
				mut text := token.token.clone()
				mut length := token.grapheme_len
				if !preserve_existing_whitespace {
					bounds := textrope.grapheme_boundaries(&text)
					text = if bounds.len > 1 { text[..bounds[1]] } else { ' '.to_owned() }
					length = 1
				}
				if current_length + length > wrap_column {
					wrapped += trim_end(&current) + '\n'
					first_line = false
					current = subsequent_lines_prefix.clone()
					current_length = subsequent_length
				} else if current_length != prefix_length || preserve_existing_whitespace {
					current += text
					current_length += length
				}
			}
			.newline {
				in_whitespace = true
				if preserve_existing_whitespace {
					wrapped += trim_end(&current) + '\n'
					first_line = false
					current = subsequent_lines_prefix.clone()
					current_length = subsequent_length
				} else if preceding_whitespace { continue }
				else if current_length + 1 > wrap_column && current_length != prefix_length {
					wrapped += trim_end(&current) + '\n'
					first_line = false
					current = subsequent_lines_prefix.clone()
					current_length = subsequent_length
				} else if current_length != prefix_length { current += ' '; current_length++ }
			}
		}
	}
	if current.len > 0 { wrapped += current }
	return wrapped
}
