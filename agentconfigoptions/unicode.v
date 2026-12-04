// SPDX-License-Identifier: GPL-3.0-or-later
module agentconfigoptions

// Forward extended-grapheme rules from unicode-segmentation 1.13.3,
// src/grapheme.rs at 66a032fd8d667bc47ac5b640b151dff3f5356d07.
// Grapheme algorithm copyright 2012-2018 The Rust Project Developers; MIT.
// Its Unicode 17 property data and MIT attribution live in unicode_data/.
// Only a whole-string prefix is needed here; no chunked/reverse cursor is exposed.
struct GraphemeScan {
mut:
	started         bool
	previous        GraphemeCategory
	regional_count  int
	emoji_extend    bool
	zwj_after_emoji bool
	incb_consonant  bool
	incb_linker     bool
}

fn (state &GraphemeScan) starts_cluster(after GraphemeCategory) bool {
	if !state.started { return true } // GB1
	before := state.previous
	if before == .cr && after == .lf { return false } // GB3
	if before in [.control, .cr, .lf] { return true } // GB4
	if after in [.control, .cr, .lf] { return true } // GB5
	if before == .l && after in [.l, .v, .lv, .lvt] { return false } // GB6
	if before in [.lv, .v] && after in [.v, .t] { return false } // GB7
	if before in [.lvt, .t] && after == .t { return false } // GB8
	if after in [.extend, .zwj] { return false } // GB9
	if after == .spacing_mark { return false } // GB9a, extended mode
	if before == .prepend { return false } // GB9b, extended mode
	if after == .incb_consonant {
		return !(state.incb_consonant && state.incb_linker) // GB9c
	}
	if before == .zwj && after == .extended_pictographic {
		return !state.zwj_after_emoji // GB11
	}
	if before == .regional_indicator && after == .regional_indicator {
		return state.regional_count % 2 == 0 // GB12, GB13
	}
	return true // GB999
}

fn (mut state GraphemeScan) consume(character rune, category GraphemeCategory) {
	// Keep context across cluster boundaries. In particular, regional indicators
	// are paired within the complete consecutive run, not within a reset cluster.
	state.regional_count = if category == .regional_indicator {
		state.regional_count + 1
	} else {
		0
	}
	state.zwj_after_emoji = category == .zwj && state.emoji_extend
	if category == .extended_pictographic {
		state.emoji_extend = true
	} else if category != .extend {
		state.emoji_extend = false
	}
	// The backward Rust GB9c search is equivalent to retaining a preceding
	// consonant followed only by InCB Extend/Linker, with at least one Linker.
	if grapheme_incb_linker(character) {
		if state.incb_consonant { state.incb_linker = true }
	} else if !grapheme_incb_extend(character) {
		state.incb_consonant = category == .incb_consonant
		state.incb_linker = false
	}
	state.previous = category
	state.started = true
}

fn grapheme_rune_width(character rune) int {
	return if character < 0x80 {
		1
	} else if character < 0x800 {
		2
	} else if character < 0x10000 {
		3
	} else {
		4
	}
}

fn grapheme_prefix_end(text &string, maximum int) int {
	if maximum <= 0 { return 0 }
	mut state := GraphemeScan{}
	mut clusters := 0
	mut offset := 0
	for character in text.runes() {
		category := grapheme_category(character)
		if state.starts_cluster(category) {
			if clusters == maximum { return offset }
			clusters++
		}
		state.consume(character, category)
		offset += grapheme_rune_width(character)
	}
	return offset // GB2
}

pub fn truncate_value_name(value_name &string) string {
	end := grapheme_prefix_end(value_name, 32)
	if end < value_name.len { return value_name[..end] + '…' }
	return value_name.clone()
}
