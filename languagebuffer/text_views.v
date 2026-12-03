// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

// Keep the snapshot itself borrowed, not only the Arc payload reached through it.
// This explicit aggregate loan is checked across both moves and reassignment by
// the pinned ownership compiler. No raw string pointer escapes this public view.
pub struct TextView['a] {
	owner &'a TextSnapshot
	range OffsetRange
}

pub fn (text &'a TextSnapshot) borrow_bytes['a]() TextView['a] {
	return TextView['a]{owner: text, range: OffsetRange{0, text.len()}}
}

// Endpoints use the same UTF-8 clipping as the internal borrowed string range.
pub fn (text &'a TextSnapshot) borrow_range['a](range OffsetRange) TextView['a] {
	start := text.clip_offset(range.start, .left)
	end := text.clip_offset(max(start, range.end), .right)
	return TextView['a]{owner: text, range: OffsetRange{start, end}}
}

pub fn (view &TextView) len() int {
	return view.range.len()
}

// Indexing returns a scalar byte; the owning snapshot remains borrowed by view.
pub fn (view &TextView) at(index int) u8 {
	assert index >= 0 && index < view.len()
	return (*view.owner.bytes())[view.range.start + index]
}

// An explicit copy may outlive the borrowed snapshot.
pub fn (view &TextView) to_owned() string {
	return view.owner.view(view.range).clone()
}
