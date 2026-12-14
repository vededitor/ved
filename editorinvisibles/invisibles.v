// Zed crates/editor/src/display_map/invisibles.rs.
// Invisibility in a Unicode context is not well defined, so we have to guess.
//
// We highlight all ASCII control codes, and unicode whitespace because they are likely
// confused with an ASCII space in a programming context (U+0020).
//
// We also highlight the handful of blank non-space characters:
//   U+2800 BRAILLE PATTERN BLANK - Category: So
//   U+115F HANGUL CHOSEONG FILLER - Category: Lo
//   U+1160 HANGUL JUNGSEONG FILLER - Category: Lo
//   U+3164 HANGUL FILLER - Category: Lo
//   U+FFA0 HALFWIDTH HANGUL FILLER - Category: Lo
//   U+FFFC OBJECT REPLACEMENT CHARACTER - Category: So
//
// For the rest of Unicode, invisibility happens for two reasons:
// * A Format character (like a byte order mark or right-to-left override)
// * An invisible Nonspacing Mark character (like U+034F, or variation selectors)
//
// We don't consider unassigned codepoints invisible as the font renderer already shows
// a replacement character in that case (and there are a lot of them)
//
// Control characters are mostly fine to highlight; except:
// * U+E0020..=U+E007F are used in emoji flags. We don't highlight them right now, but we could if we tightened our heuristics.
// * U+200D is used to join characters. We highlight this but don't replace it. As our font system ignores mid-glyph highlights this mostly works to highlight unexpected uses.
//
// Nonspacing marks are handled like U+200D. This means that mid-glyph we ignore them, but
// probably causes issues with end-of-glyph usage.
//
// ref: https://invisible-characters.com
// ref: https://www.compart.com/en/unicode/category/Cf
// ref: https://gist.github.com/ConradIrwin/f759e1fc29267143c4c7895aa495dca5?h=1
// ref: https://unicode.org/Public/emoji/13.0/emoji-test.txt
// https://github.com/bits/UTF-8-Unicode-Test-Documents/blob/master/UTF-8_sequence_separated/utf8_sequence_0-0x10ffff_assigned_including-unprintable-asis.txt
module editorinvisibles
import encoding.utf8
pub fn is_invisible(c rune) bool {
	if c<=0x1f {return c !in [rune(9),10,13]}
	if c>=0x7f {return c<=0x9f || (utf8.is_space(c) && c!=ideographic_space) || is_format_or_other_invisible_character(c)}
	return false
}
// ASCII control characters have fancy unicode glyphs, everything else
// is replaced by a space - unless it is used in combining characters in
// which case we need to leave it in the string.
pub fn replacement(c rune) ?rune {
	if c<=0x1f {return rune(0x2400+int(c))}
	if c==0x7f {return del}
	if should_preserve_invisible_character(c) {return none}
	return fixed_width_space
}
fn in_range(c rune,lo int,hi int) bool {return int(c)>=lo && int(c)<=hi}
fn is_format_or_other_invisible_character(c rune) bool {
	// Generated using: ucd-generate general-category --include Format --chars ucd-16.0.0
	if c in [rune(0xad),0x61c,0x6dd,0x70f,0x8e2,0x180e,0xfeff,0x110bd,0x110cd,0xe0001]
		|| in_range(c,0x600,0x605) || in_range(c,0x890,0x891) || in_range(c,0x200b,0x200f)
		|| in_range(c,0x202a,0x202e) || in_range(c,0x2060,0x2064) || in_range(c,0x2066,0x206f)
		|| in_range(c,0xfff9,0xfffb) || in_range(c,0x13430,0x1343f) || in_range(c,0x1bca0,0x1bca3)
		|| in_range(c,0x1d173,0x1d17a) || in_range(c,0xe0020,0xe007f) {return true}
	// Hand-made based on https://invisible-characters.com, excluding Cf.
	return c in [rune(0x034f),0x2800,0x3164,0xffa0,0xfffc]
		|| in_range(c,0x115f,0x1160) || in_range(c,0x17b4,0x17b5) || in_range(c,0x180b,0x180d)
		|| in_range(c,0xfe00,0xfe0d) || in_range(c,0xe0100,0xe01ef)
}
fn should_preserve_invisible_character(c rune) bool {
	return c in [rune(0x034f),0x200d,0xe007f] || in_range(c,0x17b4,0x17b5) || in_range(c,0x180b,0x180d) || in_range(c,0xe0061,0xe007a)
}
pub fn is_standalone_grapheme(text &string,start int,end int) bool {
	if start<0 || end<0 || start>text.len || end>text.len {return false}
	mut offset:=0
	mut start_boundary:=start==0
	mut end_boundary:=end==0
	for grapheme in text.graphemes() {
		offset+=grapheme.len
		if offset==start {start_boundary=true}
		if offset==end {end_boundary=true}
		if start_boundary && end_boundary {return true}
	}
	return start_boundary && end_boundary
}
pub const fixed_width_space = rune(0x2007)
// IDEOGRAPHIC SPACE is common alongside Chinese and other wide character sets.
// We don't highlight this for now (as it already shows up wide in the editor),
// but could if we tracked state in the classifier.
pub const ideographic_space = rune(0x3000)
// C0_SYMBOLS is the contiguous range U+2400 through U+241F.
pub const del = rune(0x2421)
