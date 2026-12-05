// SPDX-License-Identifier: Apache-2.0
module iostextinput

import sync.arc

pub struct Range implements Copy {
pub:
	start u64
	end   u64
}

pub fn (range Range) is_empty() bool { return range.start >= range.end }

pub struct Point {
pub:
	x f64
	y f64
}

pub struct Rect {
pub:
	x      f64
	y      f64
	width  f64
	height f64
}

pub struct PixelBounds {
pub:
	x      f32
	y      f32
	width  f32
	height f32
}

pub struct NativeRange {
pub:
	location u64
	length   u64
}

pub enum Direction {
	left
	right
	up
	down
}

pub enum WritingDirection {
	natural
	left_to_right
	right_to_left
}

pub enum Comparison {
	ascending
	same
	descending
}

pub enum Autocapitalize {
	none
	words
	sentences
	characters
}

pub enum InputAction {
	unspecified
	enter
	previous
	done
	go
	next
	search
	send
}

pub enum ReturnKey {
	default_key
	done
	go
	next
	search
	send
}

pub enum Capitalization {
	none
	words
	sentences
	all_characters
}

pub enum StateChange {
	focus_gained
	focus_lost
	selection_changed
	content_changed
}

pub struct Configuration {
pub:
	autocorrect    bool
	suggestions    bool
	autocapitalize Autocapitalize
	input_action   InputAction
}

pub struct ReadResult {
pub:
	text     string
	adjusted ?Range
}

pub struct DocumentText {
pub:
	range Range
	text  string
}

@[noinit]
pub struct NativeObject implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn no_release(_ u64) {}

fn (mut object NativeObject) drop() { object.release(object.id) }

pub fn native_object(id u64, release fn (u64)) arc.Arc[NativeObject] {
	return arc.new(NativeObject{ id: id, release: release })
}

// Rc<()> identity from Rust. This is never used as an integer generation;
// retained positions keep the old allocation alive across focus changes.
pub struct SessionToken {}

pub struct TextPosition {
pub:
	offset  u64
	is_gpui bool = true
	session arc.Arc[SessionToken]
}

pub struct TextRange {
pub:
	range   Range
	is_gpui bool = true
	session arc.Arc[SessionToken]
}

pub fn new_text_position(offset u64, session arc.Arc[SessionToken]) TextPosition {
	return TextPosition{ offset: offset, session: session }
}

pub fn new_text_range(range Range, session arc.Arc[SessionToken]) TextRange {
	return TextRange{ range: range, session: session }
}

pub fn (range &TextRange) start() TextPosition {
	return new_text_position(range.range.start, range.session.clone())
}

pub fn (range &TextRange) end() TextPosition {
	return new_text_position(range.range.end, range.session.clone())
}

pub fn (range &TextRange) is_empty() bool { return range.range.is_empty() }

pub struct SelectionRect {
pub:
	rectangle Rect
	starts    bool
	ends      bool
}

pub fn (r &SelectionRect) rect() Rect { return r.rectangle }

pub fn (r &SelectionRect) contains_start() bool { return r.starts }

pub fn (r &SelectionRect) contains_end() bool { return r.ends }

pub fn (_ &SelectionRect) is_vertical() bool { return false }

pub fn (_ &SelectionRect) writing_direction() WritingDirection { return .natural }

// UIKit/Window/PlatformInputHandler primitive calls missing from this module.
// Every call occurs on the main thread; Native host implementations must enforce
// that contract. Returned owners release actual Objective-C resources via Drop.
pub interface Host {
mut:
	assert_main_thread()
	create_view(frame Rect) arc.Arc[NativeObject]
	is_first_responder(view u64) bool
	resign_first_responder(view u64) bool
	become_first_responder(view u64) bool
	reload_input_views(view u64)
	defer_reconcile(view arc.Arc[NativeObject])
	text_will_change(delegate u64, view u64)
	selection_will_change(delegate u64, view u64)
	selection_did_change(delegate u64, view u64)
	text_did_change(delegate u64, view u64)
	superview(view u64) ?arc.Arc[NativeObject]
	create_tokenizer(view u64) arc.Arc[NativeObject]
	copy_marked_style(style u64) arc.Arc[NativeObject]
	handler_for_window(window u64) ?u64
	accepts_focused_text_input(handler u64) bool
	selected_text_range(handler u64) ?Range
	marked_text_range(handler u64) ?Range
	editable_range(handler u64) ?Range
	text_length_utf16(handler u64) ?u64
	text_for_range(handler u64, range Range) ?ReadResult
	replace_text(handler u64, range ?Range, text &string)
	set_selected_text_range(handler u64, range Range)
	replace_and_mark_text(handler u64, text &string, selection ?Range)
	unmark_text(handler u64)
	bounds_for_range(handler u64, range Range) ?PixelBounds
	selection_bounds_for_range(handler u64, range Range) []PixelBounds
	character_index_for_point(handler u64, point Point) ?u64
	// NSString's Unicode grapheme segmentation; source wrapper validates bounds.
	composed_sequence_at_utf16(text &string, offset u64) NativeRange
	warn(message &string)
}

pub struct HandlerLease implements Drop {
mut:
	window arc.Arc[NativeObject]
pub:
	id u64
}

pub enum EditKind {
	insert
	delete_backward
	replace
	select
	mark
	unmark
}

pub struct EditAction {
pub:
	kind      EditKind
	range     ?Range
	text      string
	selection ?Range
}

fn (mut lease HandlerLease) drop() { lease.window.drop() }
