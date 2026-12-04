// SPDX-License-Identifier: GPL-3.0-or-later
// crates/vim/src/visual.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module vimvisual

import sync.arc

pub enum Mode {
	normal
	insert
	replace
	visual
	visual_line
	visual_block
	helix_normal
	helix_select
}

pub fn (mode Mode) is_visual() bool { return mode in [.visual, .visual_line, .visual_block] }
pub fn (mode Mode) is_helix() bool { return mode in [.helix_normal, .helix_select] }

pub enum Bias {
	left
	right
}
pub enum Direction {
	next
	prev
}
pub fn (direction Direction) opposite() Direction { return if direction == .next { .prev } else { .next } }
pub enum MotionKind {
	linewise
	exclusive
}
pub enum GoalKind {
	none
	horizontal_position
	horizontal_range
	wrapped_horizontal_position
}

pub struct SelectionGoal implements Copy {
pub:
	kind GoalKind
	start f64
	end f64
	wrapped_row int
}

pub struct Point implements Copy {
pub mut:
	row u32
	column u32
}

pub struct DisplayPoint implements Copy {
pub mut:
	row u32
	column u32
}

pub fn point_lt(a Point, b Point) bool { return a.row < b.row || (a.row == b.row && a.column < b.column) }
pub fn display_lt(a DisplayPoint, b DisplayPoint) bool { return a.row < b.row || (a.row == b.row && a.column < b.column) }
fn display_le(a DisplayPoint, b DisplayPoint) bool { return !display_lt(b, a) }

pub struct Selection implements Copy {
pub mut:
	id u64
	start DisplayPoint
	end DisplayPoint
	reversed bool
	goal SelectionGoal
}

pub fn (selection &Selection) head() DisplayPoint { return if selection.reversed { selection.start } else { selection.end } }
pub fn (selection &Selection) tail() DisplayPoint { return if selection.reversed { selection.end } else { selection.start } }
pub fn (selection &Selection) is_empty() bool { return selection.start == selection.end }
pub fn (mut selection Selection) set_head(head DisplayPoint, goal SelectionGoal) {
	tail := selection.tail()
	selection.reversed = display_lt(head, tail)
	selection.start = if selection.reversed { head } else { tail }
	selection.end = if selection.reversed { tail } else { head }
	selection.goal = goal
}
pub fn (mut selection Selection) collapse_to(point DisplayPoint, goal SelectionGoal) {
	selection.start = point
	selection.end = point
	selection.reversed = false
	selection.goal = goal
}

pub struct Anchor implements Copy {
pub:
	id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end Anchor
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end u64
}

pub struct DisplayRange implements Copy {
pub:
	start DisplayPoint
	end DisplayPoint
}

pub struct NativeResource implements Drop {
pub:
	id u64
	release fn (u64) = ignore_release
}
fn (mut resource NativeResource) drop() { if resource.id != 0 { resource.release(resource.id) } }
fn ignore_release(_ u64) {}

pub struct Snapshot implements IClone {
pub:
	owners []arc.Arc[NativeResource]
}

pub struct TextLayoutDetails implements IClone {
pub:
	owners []arc.Arc[NativeResource]
}

pub struct LaidOutLine implements IClone {
pub:
	owner []arc.Arc[NativeResource]
	width f32
}

pub enum Movement {
	left
	right
	saturating_left
	saturating_right
	next_line_end
	first_non_whitespace
	start_of_line
}
pub enum MotionTag {
	up
	down
	end_of_line
	other
}
pub struct Motion implements Copy {
pub:
	tag MotionTag
	display_lines bool
	id u64
}
pub struct MoveResult implements Copy {
pub:
	point DisplayPoint
	goal SelectionGoal
}
pub struct Mover implements Copy {
pub:
	motion Motion
	times ?int
	callback fn (&Snapshot, DisplayPoint, SelectionGoal, Motion, ?int, &TextLayoutDetails, &Host) ?MoveResult = move_motion
}
fn move_motion(snapshot &Snapshot, point DisplayPoint, goal SelectionGoal, motion Motion, times ?int, layout &TextLayoutDetails, host &Host) ?MoveResult {
	return host.motion_move(snapshot, motion, point, goal, times, layout)
}

pub enum ObjectTag {
	tag
	paragraph
	other
}
pub struct Object implements Copy {
pub:
	tag ObjectTag
	id u64
}

pub enum OperatorKind {
	object
	change
	delete
	yank
	other
}
pub struct Operator implements Copy {
pub:
	kind OperatorKind
	around bool
}

pub struct StoredVisualMode implements IClone {
pub:
	mode Mode
	reversed []bool
}

pub enum MarkKind {
	local
	global
}
pub struct Mark implements IClone {
pub:
	kind MarkKind
	anchors []Anchor
}

pub struct TextEdit implements IClone {
pub:
	range OffsetRange
	text string
}

pub struct Editor implements Owned {
pub mut:
	available bool = true
	owners []arc.Arc[NativeResource]
	snapshot Snapshot
	layout TextLayoutDetails
	selections []Selection
	line_mode bool
	clip_at_line_ends bool = true
	collapse_matches bool = true
	next_selection_id u64 = 1
	no_scroll bool
}

pub struct Vim implements Owned {
pub mut:
	mode Mode
	editor Editor
	count ?int
	forced_motion ?Motion
	operators []Operator
	stored_visual_mode ?StoredVisualMode
}

fn (mut vim Vim) take_count() ?int {
	count := vim.count
	vim.count = none
	return count
}
fn (mut vim Vim) take_forced_motion() { vim.forced_motion = none }
fn (vim &Vim) active_operator() ?Operator {
	if vim.operators.len == 0 { return none }
	return vim.operators.last()
}
fn (mut vim Vim) pop_operator() ?Operator {
	if vim.operators.len == 0 { return none }
	return vim.operators.pop()
}
fn (mut editor Editor) new_selection_id() u64 {
	id := editor.next_selection_id
	editor.next_selection_id++
	return id
}
fn (editor &Editor) newest() ?Selection {
	if editor.selections.len == 0 { return none }
	mut newest := editor.selections[0]
	for selection in editor.selections { if selection.id > newest.id { newest = selection } }
	return newest
}
fn (editor &Editor) oldest() ?Selection {
	if editor.selections.len == 0 { return none }
	mut oldest := editor.selections[0]
	for selection in editor.selections { if selection.id < oldest.id { oldest = selection } }
	return oldest
}
