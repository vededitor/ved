// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed surrounds.rs, revision
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module vimsurround

import sync.arc

pub enum Bias {
	left
	right
}

pub enum Mode {
	normal
	insert
	replace
	visual
	visual_line
	visual_block
}

pub enum ObjectKind {
	word
	subword
	sentence
	paragraph
	quotes
	back_quotes
	any_quotes
	mini_quotes
	double_quotes
	vertical_bars
	any_brackets
	mini_brackets
	any_pair
	parentheses
	square_brackets
	curly_brackets
	angle_brackets
	argument
	indent_obj
	tag
	method
	class
	comment
	entire_file
}

// The foreign Object enum's scalar payloads are retained for its range adapter.
pub struct Object implements Copy {
pub:
	kind               ObjectKind
	ignore_punctuation bool
	include_below      bool
}

pub enum MotionKind {
	current_line
	other
}

pub struct NativeMotion implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

@[markused]
fn (mut motion NativeMotion) drop() { motion.release(motion.id) }

pub struct Motion implements Owned, Drop {
pub:
	kind   MotionKind
	native arc.Arc[NativeMotion]
}

@[markused]
fn (mut motion Motion) drop() { motion.native.drop() }

pub struct ForcedMotion implements Copy {
pub:
	id u64
}

pub struct MotionTarget implements Owned, Drop {
pub:
	motion Motion
}

@[markused]
fn (mut target MotionTarget) drop() { target.motion.native.drop() }

pub struct ObjectTarget {
pub:
	object Object
	around bool
}

pub struct SelectionTarget {}

pub type SurroundsType = MotionTarget | ObjectTarget | SelectionTarget

struct TargetOwner implements Owned, Drop {
mut:
	values []SurroundsType
}

@[markused]
fn (mut owner TargetOwner) drop() {
	for owner.values.len > 0 { drop_owned(owner.values.pop()) }
	owner.values.clear()
	unsafe { owner.values.free() }
}

pub struct DisplayPoint implements Copy {
pub:
	row    u32
	column u32
}

pub struct DisplayRange implements Copy {
pub mut:
	start DisplayPoint
	end   DisplayPoint
}

pub struct Selection implements Copy {
pub:
	id       u64
	start    DisplayPoint
	end      DisplayPoint
	reversed bool
}

fn (selection &Selection) head() DisplayPoint {
	return if selection.reversed { selection.start } else { selection.end }
}

fn (selection &Selection) range() DisplayRange {
	return DisplayRange{ start: selection.start, end: selection.end }
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end   int
}

// A by-value token for a persistent native text anchor, not a raw pointer to a
// temporary snapshot. The adapter preserves buffer identity, timestamp, offset
// and bias when encoding/decoding it. Native bindings may extend this layout.
pub struct Anchor implements Copy {
pub:
	buffer_id u64
	version   u64
	offset    int
	bias      Bias
	native_id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct BracketAnchors implements Copy {
pub:
	open  Anchor
	close Anchor
}

pub struct AnchorSelection implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct Edit {
pub:
	range OffsetRange
	text  string
	order int
}

pub struct LayoutDetails implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

@[markused]
fn (mut layout LayoutDetails) drop() { layout.release(layout.id) }

pub struct SnapshotServices {
pub:
	to_offset            fn (u64, DisplayPoint, Bias) int                       = missing_offset
	anchor_before        fn (u64, int) Anchor                                   = missing_anchor
	anchor_to_offset     fn (u64, Anchor) int                                   = missing_anchor_offset
	anchor_bias_left     fn (u64, Anchor) Anchor                                = missing_anchor_bias
	object_range         fn (u64, Object, Selection, bool, ?uint) ?DisplayRange = missing_object_range
	object_is_multiline  fn (Object) bool = missing_multiline
	motion_range         fn (u64, &Motion, Selection, ?uint, &LayoutDetails, ?ForcedMotion) ?DisplayRange = missing_motion_range
	first_non_whitespace fn (u64, bool, DisplayPoint) DisplayPoint                    = missing_first
	last_non_whitespace  fn (u64, DisplayPoint, uint) DisplayPoint                    = missing_last
	saturating_right     fn (u64, DisplayPoint) DisplayPoint                          = missing_right
	surrounding_markers  fn (u64, DisplayPoint, bool, bool, rune, rune) ?DisplayRange = missing_markers
	release              fn (u64) = no_release
}

pub struct DisplaySnapshot implements Owned, Drop {
	text     string
pub:
	id       u64
	services SnapshotServices
}

pub fn new_display_snapshot(id u64, text string, services SnapshotServices) DisplaySnapshot {
	return DisplaySnapshot{ id: id, text: text, services: services }
}

// The native snapshot retains the backing text for this whole borrow.
pub fn (snapshot &'a DisplaySnapshot) borrowed_text['a]() &'a string {
	return &snapshot.text
}

@[markused]
fn (mut snapshot DisplaySnapshot) drop() {
	snapshot.services.release(snapshot.id)
	unsafe { snapshot.text.free() }
}

struct Character {
	ch     rune
	offset int
}

fn (snapshot &DisplaySnapshot) characters_at(offset int) []Character {
	mut output := []Character{}
	mut at := offset
	for ch in snapshot.text[offset..].runes() {
		output << Character{ ch: ch, offset: at }
		at += ch.str().len
	}
	return output
}

fn (snapshot &DisplaySnapshot) reverse_characters_at(offset int) []Character {
	mut output := []Character{}
	mut at := 0
	for ch in snapshot.text[..offset].runes() {
		output << Character{ ch: ch, offset: at }
		at += ch.str().len
	}
	output.reverse_in_place()
	return output
}

// All native hooks are stateless. They run synchronously inside the owning UI
// executor's entity update and transaction; state belongs to the native editor.
pub struct EditorServices {
pub:
	begin_transaction     fn (u64)                                     = missing_begin
	end_transaction       fn (u64)                                     = missing_end
	set_clip_at_line_ends fn (u64, bool)                               = missing_clip
	text_layout_details   fn (u64) LayoutDetails                       = missing_layout
	display_snapshot      fn (u64) DisplaySnapshot                     = missing_snapshot
	selections            fn (u64, &DisplaySnapshot, bool) []Selection = missing_selections
	disjoint_anchors      fn (u64) []AnchorSelection                   = missing_disjoint
	edit                  fn (u64, []Edit)        = missing_edit
	select_ranges         fn (u64, []OffsetRange) = missing_select_ranges
	select_anchor_ranges  fn (u64, []AnchorRange) = missing_select_anchors
	release               fn (u64)                = no_release
}

pub struct Editor implements Owned, Drop {
pub:
	id       u64
	services EditorServices
}

@[markused]
fn (mut editor Editor) drop() { editor.services.release(editor.id) }

pub struct VimServices {
pub:
	stop_recording     fn (u64)               = missing_stop
	take_count         fn (u64) ?uint         = missing_count
	take_forced_motion fn (u64) ?ForcedMotion = missing_forced
	switch_mode        fn (u64, Mode, bool)   = missing_mode
}

pub struct Vim implements Owned, Drop {
pub:
	id       u64
	editor   arc.Weak[Editor]
	services VimServices
pub mut:
	mode Mode
}

@[markused]
fn (mut vim Vim) drop() { vim.editor.drop() }

fn no_release(_ u64) {}

fn missing_offset(_ u64, _ DisplayPoint, _ Bias) int {
	panic('DisplayPoint.to_offset is not connected')
}

fn missing_anchor(_ u64, _ int) Anchor { panic('BufferSnapshot.anchor_before is not connected') }

fn missing_anchor_offset(_ u64, _ Anchor) int { panic('Anchor.to_offset is not connected') }

fn missing_anchor_bias(_ u64, _ Anchor) Anchor { panic('Anchor.bias_left is not connected') }

fn missing_object_range(_ u64, _ Object, _ Selection, _ bool, _ ?uint) ?DisplayRange {
	panic('Object.range is not connected')
}

fn missing_multiline(_ Object) bool { panic('Object.is_multiline is not connected') }

fn missing_motion_range(_ u64, _ &Motion, _ Selection, _ ?uint, _ &LayoutDetails, _ ?ForcedMotion) ?DisplayRange {
	panic('Motion.range is not connected')
}

fn missing_first(_ u64, _ bool, _ DisplayPoint) DisplayPoint {
	panic('motion.first_non_whitespace is not connected')
}

fn missing_last(_ u64, _ DisplayPoint, _ uint) DisplayPoint {
	panic('motion.last_non_whitespace is not connected')
}

fn missing_right(_ u64, _ DisplayPoint) DisplayPoint {
	panic('movement.saturating_right is not connected')
}

fn missing_markers(_ u64, _ DisplayPoint, _ bool, _ bool, _ rune, _ rune) ?DisplayRange {
	panic('object.surrounding_markers is not connected')
}

fn missing_begin(_ u64) { panic('Editor.transact begin is not connected') }

fn missing_end(_ u64) { panic('Editor.transact end is not connected') }

fn missing_clip(_ u64, _ bool) { panic('Editor.set_clip_at_line_ends is not connected') }

fn missing_layout(_ u64) LayoutDetails { panic('Editor.text_layout_details is not connected') }

fn missing_snapshot(_ u64) DisplaySnapshot { panic('Editor.display_snapshot is not connected') }

fn missing_selections(_ u64, _ &DisplaySnapshot, _ bool) []Selection {
	panic('Editor.selections is not connected')
}

fn missing_disjoint(_ u64) []AnchorSelection {
	panic('Editor.disjoint_anchors_arc is not connected')
}

fn missing_edit(_ u64, _ []Edit) { panic('Editor.edit is not connected') }

fn missing_select_ranges(_ u64, _ []OffsetRange) { panic('Editor.select_ranges is not connected') }

fn missing_select_anchors(_ u64, _ []AnchorRange) {
	panic('Editor.select_anchor_ranges is not connected')
}

fn missing_stop(_ u64) { panic('Vim.stop_recording is not connected') }

fn missing_count(_ u64) ?uint { panic('Vim.take_count is not connected') }

fn missing_forced(_ u64) ?ForcedMotion { panic('Vim.take_forced_motion is not connected') }

fn missing_mode(_ u64, _ Mode, _ bool) { panic('Vim.switch_mode is not connected') }
