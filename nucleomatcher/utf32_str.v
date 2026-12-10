// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/utf32_str.rs.
module nucleomatcher

// Utf32Kind selects which representation a `Utf32Str` uses.
pub enum Utf32Kind {
	// A string represented as ASCII encoded bytes (`bytes`).
	ascii
	// A string represented as an array of unicode codepoints (`codepoints`).
	unicode
}

// Utf32Str is a UTF32 encoded (char array) string that is used as an input to
// (fuzzy) matching. It is the V form of both the borrowed Rust `Utf32Str<'a>`
// and the owned `Utf32String`: it owns its data, and every matcher function
// borrows it (`&Utf32Str`).
//
// Matching operates on codepoints, and all indices reported by the matcher are
// indices into this string (codepoint indices, or byte indices for the ASCII
// form). Converting a V string once and reusing it avoids re-segmenting it on
// every match.
//
// Converting a V string:
//
// ```v
// text := 'Danço'
// haystack := nucleomatcher.Utf32Str.new(&text) // Rust `Utf32Str::new(&text, &mut buf)`
// needle := nucleomatcher.Utf32Str.from_str(&text) // Rust `Utf32String::from(text)`
// ```
//
// Both store an all-ASCII string as its bytes and any other string as the
// first codepoint of each grapheme cluster (see `graphemes`).
// They differ only like the crate: `new` falls back to the string's UTF-8
// bytes in the ASCII form when every grapheme starts with an ASCII codepoint
// (for example `e` followed by a combining accent).
pub struct Utf32Str {
pub:
	kind Utf32Kind
	// The ASCII form. Correctness invariant: should only contain ASCII (<=127);
	// `Utf32Str.new` can break it exactly as the crate does (see above).
	bytes []u8
	// The unicode form.
	codepoints []rune
}

// Utf32Str.new mirrors Rust `Utf32Str::new`: it returns the ASCII form for
// ASCII strings and otherwise segments `text` into graphemes. When the first
// codepoint of every grapheme is ASCII, it returns the ASCII form built from
// the string's bytes, as the crate does.
pub fn Utf32Str.new(text &string) Utf32Str {
	if is_ascii_string(text) {
		return Utf32Str{
			kind:  .ascii
			bytes: text.bytes()
		}
	}
	buf := graphemes(text)
	mut all_ascii := true
	for c in buf {
		if c >= 0x80 {
			all_ascii = false
			break
		}
	}
	if all_ascii {
		return Utf32Str{
			kind:  .ascii
			bytes: text.bytes()
		}
	}
	return Utf32Str{
		kind:       .unicode
		codepoints: buf
	}
}

// Utf32Str.from_str mirrors Rust `Utf32String::from(&str)`: the ASCII form for
// ASCII strings and the first codepoint of each grapheme otherwise.
pub fn Utf32Str.from_str(text &string) Utf32Str {
	if is_ascii_string(text) {
		return Utf32Str{
			kind:  .ascii
			bytes: text.bytes()
		}
	}
	return Utf32Str{
		kind:       .unicode
		codepoints: graphemes(text)
	}
}

// Utf32Str.from_ascii builds the ASCII form from bytes, which must be <= 127.
pub fn Utf32Str.from_ascii(bytes &[]u8) Utf32Str {
	return Utf32Str{
		kind:  .ascii
		bytes: bytes.clone()
	}
}

// Utf32Str.from_codepoints builds the unicode form from codepoints.
pub fn Utf32Str.from_codepoints(codepoints &[]rune) Utf32Str {
	return Utf32Str{
		kind:       .unicode
		codepoints: codepoints.clone()
	}
}

fn is_ascii_string(text_ &string) bool {
	text := *text_
	for i in 0 .. text.len {
		if text[i] >= 0x80 {
			return false
		}
	}
	return true
}

pub fn (s &Utf32Str) clone() Utf32Str {
	return Utf32Str{
		kind:       s.kind
		bytes:      s.bytes.clone()
		codepoints: s.codepoints.clone()
	}
}

// len returns the number of characters in this string.
@[inline]
pub fn (s &Utf32Str) len() int {
	return if s.kind == .ascii { s.bytes.len } else { s.codepoints.len }
}

// is_empty returns whether this string is empty.
@[inline]
pub fn (s &Utf32Str) is_empty() bool {
	return s.len() == 0
}

// slice returns a copy of the characters in the **character range** `start..end`.
pub fn (s &Utf32Str) slice(start int, end int) Utf32Str {
	if s.kind == .ascii {
		return Utf32Str{
			kind:  .ascii
			bytes: s.bytes[start..end].clone()
		}
	}
	return Utf32Str{
		kind:       .unicode
		codepoints: s.codepoints[start..end].clone()
	}
}

// slice_u32 is the same as `slice` but accepts u32 bounds for convenience
// since those are the indices returned by the matcher.
pub fn (s &Utf32Str) slice_u32(start u32, end u32) Utf32Str {
	return s.slice(int(start), int(end))
}

// leading_white_space returns the number of leading whitespaces in this string
// (0 when the string is all whitespace, like the crate).
fn (s &Utf32Str) leading_white_space() int {
	if s.kind == .ascii {
		for i, b in s.bytes {
			if !is_ascii_whitespace(b) {
				return i
			}
		}
		return 0
	}
	for i, c in s.codepoints {
		if !rune_is_whitespace(c) {
			return i
		}
	}
	return 0
}

// trailing_white_space returns the number of trailing whitespaces in this
// string (0 when the string is all whitespace, like the crate).
fn (s &Utf32Str) trailing_white_space() int {
	n := s.len()
	if s.kind == .ascii {
		for i in 0 .. n {
			if !is_ascii_whitespace(s.bytes[n - 1 - i]) {
				return i
			}
		}
		return 0
	}
	for i in 0 .. n {
		if !rune_is_whitespace(s.codepoints[n - 1 - i]) {
			return i
		}
	}
	return 0
}

// is_ascii returns whether this string uses the ASCII form.
pub fn (s &Utf32Str) is_ascii() bool {
	return s.kind == .ascii
}

// get returns the `n`th character in this string.
pub fn (s &Utf32Str) get(n u32) rune {
	return s.at(int(n))
}

fn (s &Utf32Str) last() rune {
	return s.at(s.len() - 1)
}

fn (s &Utf32Str) first() rune {
	return s.at(0)
}

// chars returns the characters in this string.
pub fn (s &Utf32Str) chars() []rune {
	if s.kind == .ascii {
		mut out := []rune{cap: s.bytes.len}
		for b in s.bytes {
			out << rune(b)
		}
		return out
	}
	return s.codepoints.clone()
}

// str formats the characters like the crate's `Display` implementation.
pub fn (s &Utf32Str) str() string {
	chars := s.chars()
	return chars.string()
}

// --- character access used by the matcher (the crate's `Char` trait) ---

@[inline]
fn (s &Utf32Str) at(i int) rune {
	return if s.kind == .ascii { rune(s.bytes[i]) } else { s.codepoints[i] }
}

@[inline]
fn (s &Utf32Str) char_class_at(i int, config &Config) CharClass {
	if s.kind == .ascii {
		return ascii_char_class(s.bytes[i], config)
	}
	return char_char_class(s.codepoints[i], config)
}

@[inline]
fn (s &Utf32Str) char_class_and_normalize_at(i int, config &Config) (rune, CharClass) {
	if s.kind == .ascii {
		c, class := ascii_char_class_and_normalize(s.bytes[i], config)
		return rune(c), class
	}
	return char_class_and_normalize(s.codepoints[i], config)
}

@[inline]
fn (s &Utf32Str) normalize_at(i int, config &Config) rune {
	if s.kind == .ascii {
		return rune(ascii_normalize(s.bytes[i], config))
	}
	return char_normalize(s.codepoints[i], config)
}
