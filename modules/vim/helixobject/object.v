// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/vim/src/helix/object.rs.
module helixobject

pub struct Point implements Copy {
pub:
	row u32
	column u32
}
pub struct Range implements Copy {
pub:
	start Point
	end Point
}
pub struct Selection implements Copy {
pub:
	start Point
	end Point
	reversed bool
}
pub fn (selection Selection) is_empty() bool { return selection.start == selection.end }
pub fn (selection Selection) head() Point { return if selection.reversed { selection.start } else { selection.end } }
pub fn (selection Selection) range() Range { return Range{start: selection.start, end: selection.end} }

// The real editor supplies its complete immutable display snapshot and the
// movement/boundary operations below. Text is owned here, borrowed by every
// selected-source operation; the adapter must retain fold/wrap information.
pub struct DisplaySnapshot implements Owned {
	text string
pub:
	native_id u64
}
pub fn snapshot(text string, native_id u64) DisplaySnapshot { return DisplaySnapshot{text: text, native_id: native_id} }
pub fn (snapshot &'a DisplaySnapshot) text['a]() &'a string { return &snapshot.text }

pub enum ObjectKind {
	angle_brackets
	any_pair
	back_quotes
	curly_brackets
	double_quotes
	paragraph
	parentheses
	quotes
	sentence
	square_brackets
	subword
	vertical_bars
	word
	unimplemented
}
pub struct VimObject implements Copy {
pub:
	kind ObjectKind
	ignore_punctuation bool
}
pub enum BoundaryKind {
	angle_brackets
	nearest_pair
	back_quotes
	curly_brackets
	double_quotes
	paragraph
	parentheses
	single_quotes
	sentence
	square_brackets
	subword
	vertical_bars
	word
}
pub struct HelixObject implements Copy {
pub:
	kind BoundaryKind
	ignore_punctuation bool
}
// A Copy result represents Option<Range<DisplayPoint>> without heap storage.
pub struct RangeResult implements Copy {
pub:
	found bool
	value Range
}
pub enum Direction { current next previous }
pub interface BoundaryHost {
mut:
	right(snapshot &DisplaySnapshot, point Point) Point
	left(snapshot &DisplaySnapshot, point Point) Point
	resolve(object HelixObject, snapshot &DisplaySnapshot, relative_to Range, around bool, direction Direction) RangeResult
}

pub fn (object HelixObject) range(snapshot &DisplaySnapshot, relative_to Range, around bool, mut host BoundaryHost) RangeResult {
	return host.resolve(object, snapshot, relative_to, around, .current)
}
pub fn (object HelixObject) next_range(snapshot &DisplaySnapshot, relative_to Range, around bool, mut host BoundaryHost) RangeResult {
	return host.resolve(object, snapshot, relative_to, around, .next)
}
pub fn (object HelixObject) previous_range(snapshot &DisplaySnapshot, relative_to Range, around bool, mut host BoundaryHost) RangeResult {
	return host.resolve(object, snapshot, relative_to, around, .previous)
}
pub fn (object VimObject) helix_range(snapshot &DisplaySnapshot, selection Selection, around bool, mut host BoundaryHost) !RangeResult {
	relative_to := if object.kind == .any_pair && !selection.is_empty() {
		selection.range()
	} else {
		cursor_range(&selection, snapshot, mut host)
	}
	helix := object.to_helix_object() or { return VimToHelixError{} }
	return helix.range(snapshot, relative_to, around, mut host)
}
pub fn (object VimObject) helix_next_range(snapshot &DisplaySnapshot, selection Selection, around bool, mut host BoundaryHost) !RangeResult {
	cursor := cursor_range(&selection, snapshot, mut host)
	helix := object.to_helix_object() or { return VimToHelixError{} }
	return helix.next_range(snapshot, cursor, around, mut host)
}
pub fn (object VimObject) helix_previous_range(snapshot &DisplaySnapshot, selection Selection, around bool, mut host BoundaryHost) !RangeResult {
	cursor := cursor_range(&selection, snapshot, mut host)
	helix := object.to_helix_object() or { return VimToHelixError{} }
	return helix.previous_range(snapshot, cursor, around, mut host)
}

pub struct VimToHelixError {}
pub fn (_ VimToHelixError) msg() string { return 'Not all vim text objects have an implemented helix equivalent' }
pub fn (_ VimToHelixError) code() int { return 0 }

pub fn (object VimObject) to_helix_object() ?HelixObject {
	kind := match object.kind {
		.angle_brackets { BoundaryKind.angle_brackets }
		.any_pair { BoundaryKind.nearest_pair }
		.back_quotes { BoundaryKind.back_quotes }
		.curly_brackets { BoundaryKind.curly_brackets }
		.double_quotes { BoundaryKind.double_quotes }
		.paragraph { BoundaryKind.paragraph }
		.parentheses { BoundaryKind.parentheses }
		.quotes { BoundaryKind.single_quotes }
		.sentence { BoundaryKind.sentence }
		.square_brackets { BoundaryKind.square_brackets }
		.subword { BoundaryKind.subword }
		.vertical_bars { BoundaryKind.vertical_bars }
		.word { BoundaryKind.word }
		.unimplemented { return none }
	}
	return HelixObject{kind: kind, ignore_punctuation: if object.kind in [.subword, .word] { object.ignore_punctuation } else { false }}
}

pub fn cursor_range(selection &Selection, snapshot &DisplaySnapshot, mut host BoundaryHost) Range {
	head := selection.head()
	if selection.is_empty() || selection.reversed {
		return Range{start: head, end: host.right(snapshot, head)}
	}
	return Range{start: host.left(snapshot, head), end: head}
}
