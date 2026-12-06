// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed's crates/vim/src/replace.rs.
module vimreplace

import sync.arc

pub enum Action {
	toggle_replace
	undo_replace
}

pub enum Mode {
	normal
	replace
	visual
}

pub enum Operator {
	none
	replace
}

pub struct Anchor {
pub:
	revision u64
	offset   int
	after    bool
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct Selection {
pub:
	start    int
	end      int
	reversed bool
}

pub struct Snapshot {
pub:
	revision     u64
	text         string
	selections   []Selection
	newest_index int = -1
}

pub struct DisplayPoint {
pub:
	row    int
	column int
}

pub struct Object {
pub:
	name string
}

pub struct Motion {
pub:
	name string
}

pub enum ClipboardKind {
	text
	other
}

pub struct ClipboardEntry {
pub:
	kind ClipboardKind
	text string
}

pub struct Replacement {
pub:
	range   AnchorRange
	inverse string
}

pub struct Edit implements Drop {
pub:
	range AnchorRange
mut:
	text arc.Arc[string] @[required]
}

fn (mut edit Edit) drop() { edit.text.drop() }

pub fn new_edit(range AnchorRange, text arc.Arc[string]) Edit {
	return Edit{ range: range, text: text }
}

pub fn (edit &Edit) text_value() string { return edit.text.get().clone() }

pub fn (edit &Edit) text_len() int { return edit.text.get().len }

pub struct Vim {
pub mut:
	replacements       []Replacement
	mode               Mode
	operator           Operator
	count              ?int
	forced_motion      bool
	recording          bool
	stopped_recordings int
	operator_pushes    int
}

pub interface EditorHost {
mut:
	begin_transaction()
	end_transaction()
	set_clip_at_line_ends(enabled bool)
	snapshot() !Snapshot
	resolve(anchor Anchor, snapshot &Snapshot) int
	next_column(snapshot &Snapshot, offset int) int
	wrapping_left(snapshot &Snapshot, offset int, count int) int
	edit(edits []Edit, block_indent bool) !
	select_anchor_ranges(ranges []AnchorRange)
	expand_object(snapshot &Snapshot, selection Selection, object Object, around bool) Selection
	expand_motion(snapshot &Snapshot, selection Selection, motion Motion, times ?int, forced bool) Selection
	clear_background_highlights() ?[]AnchorRange
	highlight_background(ranges []AnchorRange)
	display_point(snapshot &Snapshot, offset int) DisplayPoint
	collapse_selections(position DisplayPoint)
	read_clipboard() []ClipboardEntry
	normal_replace(text arc.Arc[string]) !
}

fn before(snapshot &Snapshot, offset int) Anchor { return Anchor{snapshot.revision, offset, false} }

fn after(snapshot &Snapshot, offset int) Anchor { return Anchor{snapshot.revision, offset, true} }

fn head(selection Selection) int {
	return if selection.reversed { selection.start } else { selection.end }
}

fn text_for(range AnchorRange, snapshot &Snapshot, mut host EditorHost) string {
	start := host.resolve(range.start, snapshot)
	end := host.resolve(range.end, snapshot)
	return snapshot.text[start..end]
}

pub struct UnavailableHost {}

pub fn (mut host UnavailableHost) begin_transaction() {}

pub fn (mut host UnavailableHost) end_transaction() {}

pub fn (mut host UnavailableHost) set_clip_at_line_ends(enabled bool) {}

pub fn (mut host UnavailableHost) snapshot() !Snapshot {
	return error('native editor snapshot unavailable')
}

pub fn (mut host UnavailableHost) resolve(anchor Anchor, snapshot &Snapshot) int {
	return anchor.offset
}

pub fn (mut host UnavailableHost) next_column(snapshot &Snapshot, offset int) int { return offset }

pub fn (mut host UnavailableHost) wrapping_left(snapshot &Snapshot, offset int, count int) int {
	return offset
}

pub fn (mut host UnavailableHost) edit(edits []Edit, block_indent bool) ! {
	drop_owned(edits)
	return error('native editor edit unavailable')
}

pub fn (mut host UnavailableHost) select_anchor_ranges(ranges []AnchorRange) {}

pub fn (mut host UnavailableHost) expand_object(snapshot &Snapshot, selection Selection, object Object, around bool) Selection {
	return selection
}

pub fn (mut host UnavailableHost) expand_motion(snapshot &Snapshot, selection Selection, motion Motion, times ?int, forced bool) Selection {
	return selection
}

pub fn (mut host UnavailableHost) clear_background_highlights() ?[]AnchorRange { return none }

pub fn (mut host UnavailableHost) highlight_background(ranges []AnchorRange) {}

pub fn (mut host UnavailableHost) display_point(snapshot &Snapshot, offset int) DisplayPoint {
	return DisplayPoint{0, offset}
}

pub fn (mut host UnavailableHost) collapse_selections(position DisplayPoint) {}

pub fn (mut host UnavailableHost) read_clipboard() []ClipboardEntry { return []ClipboardEntry{} }

pub fn (mut host UnavailableHost) normal_replace(text arc.Arc[string]) ! {
	mut owner := text
	owner.drop()
	return error('native normal replace unavailable')
}

fn newest(snapshot &Snapshot) Selection {
	return if snapshot.newest_index >= 0 {
		snapshot.selections[snapshot.newest_index]
	} else {
		snapshot.selections.last()
	}
}
