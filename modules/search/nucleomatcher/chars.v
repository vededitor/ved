// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/chars.rs.
// Utilities for working with (unicode) characters/codepoints.
//
// The crate's `Char` trait has two implementations: `AsciiChar` (a byte of an
// ASCII haystack or needle) and `char`. The V translation keeps both as plain
// functions (`ascii_*` on `u8` and `char_*` on `rune`); `Utf32Str` dispatches
// to the right one for its form. All three default crate features
// (`unicode-normalization`, `unicode-casefold`, `unicode-segmentation`) are on.
module nucleomatcher

import modules.platform.web.webcanvasfallback

// CharClass orders like the Rust enum; the bonus logic compares classes.
pub enum CharClass {
	whitespace
	non_word
	delimiter
	lower
	upper
	letter
	number
}

// Rust `u8::is_ascii_whitespace`: space, \t, \n, \x0C and \r (not \x0B).
@[inline]
fn is_ascii_whitespace(c u8) bool {
	return c == ` ` || c == `\t` || c == `\n` || c == 0x0c || c == `\r`
}

// --- AsciiChar ---

@[inline]
fn ascii_char_class(c u8, config &Config) CharClass {
	// using manual if conditions instead optimizes better
	if c >= `a` && c <= `z` {
		return .lower
	} else if c >= `A` && c <= `Z` {
		return .upper
	} else if c >= `0` && c <= `9` {
		return .number
	} else if is_ascii_whitespace(c) {
		return .whitespace
	} else if config.is_delimiter(c) {
		return .delimiter
	}
	return .non_word
}

@[inline]
fn ascii_char_class_and_normalize(c u8, config &Config) (u8, CharClass) {
	char_class := ascii_char_class(c, config)
	if config.ignore_case && char_class == .upper {
		return c + 32, char_class
	}
	return c, char_class
}

@[inline]
fn ascii_normalize(c u8, config &Config) u8 {
	if config.ignore_case && c >= `A` && c <= `Z` {
		return c + 32
	}
	return c
}

// --- char ---

fn char_class_non_ascii(c rune) CharClass {
	if rune_is_lowercase(c) {
		return .lower
	} else if is_upper_case(c) {
		return .upper
	} else if rune_is_numeric(c) {
		return .number
	} else if rune_is_alphabetic(c) {
		return .letter
	} else if rune_is_whitespace(c) {
		return .whitespace
	}
	return .non_word
}

@[inline]
fn char_char_class(c rune, config &Config) CharClass {
	if c < 0x80 {
		return ascii_char_class(u8(c), config)
	}
	return char_class_non_ascii(c)
}

@[inline]
fn char_class_and_normalize(c_ rune, config &Config) (rune, CharClass) {
	mut c := c_
	if c < 0x80 {
		a, class := ascii_char_class_and_normalize(u8(c), config)
		return rune(a), class
	}
	char_class := char_class_non_ascii(c)
	mut case_fold := char_class == .upper
	if config.normalize {
		c = normalize(c)
		case_fold = true
	}
	if case_fold && config.ignore_case {
		c = to_lower_case(c)
	}
	return c, char_class
}

@[inline]
fn char_normalize(c_ rune, config &Config) rune {
	mut c := c_
	if config.normalize {
		c = normalize(c)
	}
	if config.ignore_case {
		c = to_lower_case(c)
	}
	return c
}

fn case_fold_index(c rune) int {
	mut lo := 0
	mut hi := case_folding_simple.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		upper := case_folding_simple[mid].upper
		if upper < c {
			lo = mid + 1
		} else if upper > c {
			hi = mid
		} else {
			return mid
		}
	}
	return -1
}

// to_lower_case converts a character to lower case using simple unicode case folding.
pub fn to_lower_case(c rune) rune {
	idx := case_fold_index(c)
	if idx < 0 {
		return c
	}
	return case_folding_simple[idx].lower
}

// is_upper_case checks if a character is upper case according to simple
// unicode case folding.
pub fn is_upper_case(c rune) bool {
	return case_fold_index(c) >= 0
}

// graphemes returns the first codepoint of each extended grapheme cluster in
// `text`. Nucleo cannot match graphemes as single units. To work around that
// only the first codepoint of each grapheme is used. This is how
// `Utf32Str.new` and `Utf32Str.from_str` segment non-ASCII strings.
//
// The crate uses `unicode-segmentation`; the V translation uses the extended
// grapheme rules of `webcanvasfallback.grapheme_boundaries` (unicode-segmentation
// 1.13.3, Unicode 17.0.0).
pub fn graphemes(text &string) []rune {
	boundaries := webcanvasfallback.grapheme_boundaries(text)
	mut out := []rune{cap: boundaries.len}
	mut next := 0
	mut offset := 0
	for c in text.runes() {
		if next < boundaries.len && boundaries[next] == offset {
			out << c
			next++
		}
		offset += utf8_rune_len(c)
	}
	return out
}

@[inline]
fn utf8_rune_len(c rune) int {
	return if c < 0x80 {
		1
	} else if c < 0x800 {
		2
	} else if c < 0x10000 {
		3
	} else {
		4
	}
}
