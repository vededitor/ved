// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

import sync.arc

// Rust Arc<str> is an actual shared allocation with checked borrowed access.
pub struct SharedText implements Owned, Drop {
	empty string
mut:
	owners []arc.Arc[openairesponses.TextData]
}

pub struct TextData implements Owned {
	text string
}

pub fn shared_text(text string) SharedText {
	return SharedText{ owners: [arc.new(TextData{ text: text })] }
}

pub fn (text &SharedText) clone() SharedText {
	if text.owners.len == 0 { return SharedText{} }
	return SharedText{ owners: [text.owners[0].clone()] }
}

pub fn (text &'a SharedText) get['a]() &'a string {
	if text.owners.len == 0 { return &text.empty }
	return &text.owners[0].get().text
}

pub fn (text &SharedText) strong_count() u64 {
	if text.owners.len == 0 { return 0 }
	return text.owners[0].strong_count()
}

pub fn (text &SharedText) downgrade() arc.Weak[openairesponses.TextData] {
	if text.owners.len == 0 { return arc.Weak[openairesponses.TextData]{} }
	return text.owners[0].downgrade()
}

fn (mut text SharedText) drop() {
	// A concrete Drop boundary emits the generic Arc release in every build.
	for text.owners.len > 0 {
		mut owner := text.owners.pop()
		owner.drop()
	}
	release_text_owners(mut text.owners)
}

fn release_text_owners(mut owners []arc.Arc[openairesponses.TextData]) { drop_owned(owners) }
