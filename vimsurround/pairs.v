// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed surrounds.rs, revision
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module vimsurround

// A character-based pair is the single definition of supported surrounds.
pub struct SurroundPair implements Copy {
pub:
	open  rune
	close rune
}

pub struct BracketPair {
pub:
	start    string
	end      string
	close    bool = true
	surround bool = true
	newline  bool
}

pub fn new(open rune, close rune) SurroundPair { return SurroundPair{ open: open, close: close } }

pub fn (pair SurroundPair) to_bracket_pair() BracketPair {
	return BracketPair{ start: pair.open.str(), end: pair.close.str() }
}

pub fn (pair SurroundPair) to_object() ?Object {
	kind := match pair.open {
		`'` { ObjectKind.quotes }
		`\x60` { ObjectKind.back_quotes }
		`"` { ObjectKind.double_quotes }
		`|` { ObjectKind.vertical_bars }
		`(` { ObjectKind.parentheses }
		`[` { ObjectKind.square_brackets }
		`{` { ObjectKind.curly_brackets }
		`<` { ObjectKind.angle_brackets }
		else { return none }
	}
	return Object{ kind: kind }
}

pub const surround_pairs = [SurroundPair{ open: `(`, close: `)` },
	SurroundPair{ open: `[`, close: `]` }, SurroundPair{ open: `{`, close: `}` },
	SurroundPair{ open: `<`, close: `>` }, SurroundPair{ open: `"`, close: `"` },
	SurroundPair{ open: `'`, close: `'` }, SurroundPair{ open: `\x60`, close: `\x60` },
	SurroundPair{ open: `|`, close: `|` }]
pub const bracket_pairs = [SurroundPair{ open: `(`, close: `)` },
	SurroundPair{ open: `[`, close: `]` }, SurroundPair{ open: `{`, close: `}` },
	SurroundPair{ open: `<`, close: `>` }]
pub const quote_pairs = [SurroundPair{ open: `"`, close: `"` }, SurroundPair{ open: `'`, close: `'` },
	SurroundPair{ open: `\x60`, close: `\x60` }]

pub fn object_to_surround_pair(object Object) ?SurroundPair {
	open := match object.kind {
		.quotes { rune(`'`) }
		.back_quotes { rune(`\x60`) }
		.double_quotes { rune(`"`) }
		.vertical_bars { rune(`|`) }
		.parentheses { rune(`(`) }
		.square_brackets { rune(`[`) }
		.curly_brackets { rune(`{`) }
		.angle_brackets { rune(`<`) }
		else { return none }
	}
	return surround_pair_for_char_vim(open)
}

// V acquires an independent result for the unchanged borrowed string. Callers
// borrow the input and own the returned alias, so no local view can escape.
pub fn surround_alias(ch &string) string {
	return match *ch {
		'b' { ')' }
		'B' { '}' }
		'a' { '>' }
		'r' { ']' }
		else { ch.clone() }
	}
}

pub fn literal_surround_pair(ch rune) ?SurroundPair {
	for pair in surround_pairs { if pair.open == ch || pair.close == ch { return pair } }
	return none
}

// Vim aliases apply only to a character; m and unknown characters are absent.
pub fn surround_pair_for_char_vim(ch rune) ?SurroundPair {
	resolved := match ch {
		`b` { rune(`)`) }
		`B` { rune(`}`) }
		`r` { rune(`]`) }
		`a` { rune(`>`) }
		`m` { return none }
		else { ch }
	}
	return literal_surround_pair(resolved)
}

// Vim's fallback keeps the entire input string, including empty strings.
pub fn bracket_pair_for_str_vim(text &string) BracketPair {
	chars := text.runes()
	if chars.len > 0 {
		if pair := surround_pair_for_char_vim(chars[0]) { return pair.to_bracket_pair() }
	}
	return BracketPair{ start: text.clone(), end: text.clone() }
}

// Helix has no Vim aliases; every other unknown character is symmetric.
pub fn surround_pair_for_char_helix(ch rune) ?SurroundPair {
	if ch == `m` { return none }
	if pair := literal_surround_pair(ch) { return pair }
	return new(ch, ch)
}

pub fn bracket_pair_for_str_helix(text &string) BracketPair {
	chars := text.runes()
	if chars.len > 0 {
		if pair := surround_pair_for_char_helix(chars[0]) { return pair.to_bracket_pair() }
	}
	return BracketPair{ start: text.clone(), end: text.clone() }
}
