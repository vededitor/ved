// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/ui/src/utils/control_characters.rs at 1ee5d079.
module controlcharacters

import strings
import sync.arc

// A retained immutable input preserves Cow's shared-storage fast path without
// relying on the current compiler's incomplete returned-aggregate loan tracking.
// Creating the input moves its string; an unchanged result shares that storage.
pub struct TextOwner implements IClone {
	storage arc.Arc[string]
}

pub fn text_owner(text string) TextOwner {
	return TextOwner{storage: arc.new(text)}
}

pub struct Text {
	storage arc.Arc[string]
	replaced bool
}

pub fn (text &Text) is_borrowed() bool {
	return !text.replaced
}

// Obtain an independent owned string when the caller needs to retain the text.
pub fn (text &Text) str() string {
	return text.storage.get().clone()
}

pub fn (text &Text) shares_input(owner &TextOwner) bool {
	return arc.ptr_eq(&text.storage, &owner.storage)
}

pub fn printable_substitute(character rune) ?rune {
	return match character {
		`\n` { `⏎` }
		0x7f { `␡` }
		else {
			if character >= 0 && character < 0x20 {
				rune(0x2400 + character)
			} else {
				return none
			}
		}
	}
}

pub fn replace_control_characters(owner &TextOwner) Text {
	text := owner.storage.get()
	mut first := -1
	for i in 0 .. text.len {
		b := (*text)[i]
		if b < 0x20 || b == 0x7f {
			first = i
			break
		}
	}
	if first < 0 {
		return Text{storage: owner.storage.clone()}
	}
	mut replaced := strings.new_builder(text.len)
	replaced.write_string(text[..first])
	for character in text[first..].runes() {
		if substitute := printable_substitute(character) {
			replaced.write_rune(substitute)
		} else {
			replaced.write_rune(character)
		}
	}
	return Text{storage: arc.new(replaced.str()), replaced: true}
}

pub fn replace_control_characters_remapping_offsets(text &string, mut offsets []int) ?string {
	mut found := false
	for i in 0 .. text.len {
		b := (*text)[i]
		if b < 0x20 || b == 0x7f { found = true; break }
	}
	if !found { return none }
	mut moved := []int{len: text.len + 1}
	mut boundaries := []bool{len: text.len + 1}
	mut replaced := strings.new_builder(text.len)
	mut offset := 0
	for character in text.runes() {
		moved[offset] = replaced.len
		boundaries[offset] = true
		if substitute := printable_substitute(character) {
			replaced.write_rune(substitute)
		} else {
			replaced.write_rune(character)
		}
		offset += character.length_in_bytes()
	}
	moved[text.len] = replaced.len
	boundaries[text.len] = true
	for i, old in offsets {
		assert old >= 0, 'byte offsets must be nonnegative'
		assert old > text.len || boundaries[old], 'offset must be on a UTF-8 character boundary'
		offsets[i] = if old > text.len { replaced.len } else { moved[old] }
	}
	return replaced.str()
}
