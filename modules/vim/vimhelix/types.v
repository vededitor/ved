// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/vim/src/helix.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module vimhelix

import modules.vim.vimmotion as motion

// Selection coordinates are UTF-8 byte columns, exactly as in the shared motion
// snapshot. IDs retain Editor's creation order independently of spatial order.
pub struct Selection {
pub mut:
	id       u64
	start    motion.Point
	end      motion.Point
	reversed bool
	goal     motion.SelectionGoal
}

pub fn selection_head(selection &Selection) motion.Point {
	return if selection.reversed { selection.start } else { selection.end }
}

pub fn selection_tail(selection &Selection) motion.Point {
	return if selection.reversed { selection.end } else { selection.start }
}

fn set_head_tail(mut selection Selection, head motion.Point, tail motion.Point, goal motion.SelectionGoal) {
	selection.reversed = motion.point_lt(head, tail)
	selection.start = if selection.reversed { head } else { tail }
	selection.end = if selection.reversed { tail } else { head }
	selection.goal = goal
}

fn set_head(mut selection Selection, head motion.Point, goal motion.SelectionGoal) {
	set_head_tail(mut selection, head, selection_tail(&selection), goal)
}

fn collapse_to(mut selection Selection, point motion.Point, goal motion.SelectionGoal) {
	selection.start = point
	selection.end = point
	selection.goal = goal
	selection.reversed = false
}

fn cursor_start(snapshot &motion.DisplaySnapshot, selection &Selection) motion.Point {
	head := selection_head(selection)
	if selection.reversed || selection.start == selection.end { return head }
	return movement_left(snapshot, head)
}

pub struct TextEdit implements Owned, IClone {
pub:
	range motion.OffsetRange
	text  string
}

pub struct EditOutcome implements Owned {
pub:
	snapshot       motion.DisplaySnapshot
	anchor_offsets []int
}

pub struct EditorAdapters {
pub:
	context_id     u64
	edit           fn (u64, &motion.DisplaySnapshot, []TextEdit, []motion.Anchor) !EditOutcome = missing_edit
	grapheme_count fn (u64, &motion.DisplaySnapshot, motion.OffsetRange) !int                  = missing_grapheme_count
	anchor         fn (u64, &motion.DisplaySnapshot, int, motion.Bias) motion.Anchor           = plain_anchor
}

pub struct TextStyle {
pub:
	font_id     u64
	font_size   f32 = 14
	label_color Hsla
	text_system TextSystem
}

pub struct Editor implements Owned {
pub mut:
	snapshot           motion.DisplaySnapshot
	selections         []Selection
	newest_id          u64
	next_selection_id  u64
	available          bool = true
	read_only          bool
	layout             motion.TextLayoutDetails
	visible_range      motion.PointRange
	visible_line_count ?int
	scroll_y           f64
	style              TextStyle
	adapters           EditorAdapters
	last_no_scroll     bool
	transaction_count  int
}

pub enum JumpBehaviour {
	move
	extend
	move_to_word_start
	extend_to_word_start
}

pub enum OperatorKind {
	other
	helix_surround_add
	helix_surround_replace
	helix_surround_delete
	helix_jump
}

pub struct Operator implements Owned, IClone {
pub:
	kind          OperatorKind
	replaced_char ?rune
	first_char    ?rune
	behaviour     JumpBehaviour
	labels        []HelixJumpLabel
}

pub struct HelixAppendState implements Owned, IClone {
pub:
	selections_before_append []motion.AnchorRange
	cursors_after_append     []motion.AnchorRange
}

pub struct SearchState implements Owned, IClone {
pub:
	direction            motion.Direction
	count                int = 1
	cmd_f_search         bool
	prior_selections     []motion.AnchorRange
	prior_operator       []Operator
	prior_mode           motion.Mode
	helix_select         bool
	dismiss_subscription []SearchLease
}

pub struct ClipboardSelection {
pub:
	len            int
	is_entire_line bool
}

pub struct Register implements Owned, IClone {
pub:
	text                 string
	clipboard_selections []ClipboardSelection
}

pub enum NativeCommandKind {
	yank
	copy
	read_register
	paste
	duplicate_below
	duplicate_above
	jump_mark
	clear_jump_ui
	apply_jump_ui
}

pub struct NativeCommand implements Owned {
pub:
	kind              NativeCommandKind
	selections        []Selection
	motion_kind       motion.MotionKind
	selected_register ?rune
	count             ?int
	mark              string
	line              bool
	record_jump       bool
	before            bool
	overlays          []NavigationTargetOverlay
}

pub struct NativeReply implements Owned {
pub:
	applied   bool
	registers []Register
}

pub struct Host {
pub:
	context_id       u64
	command          fn (u64, NativeCommand) !NativeReply = missing_native_command
	register_actions fn (u64, []ActionDescriptor) !       = missing_action_registration
}

pub struct Vim implements Owned {
pub mut:
	editor               Editor
	mode                 motion.Mode = .helix_normal
	count                ?int
	forced_motion        bool
	operator_stack       []Operator
	search               []SearchState
	append_state         []HelixAppendState
	selected_register    ?rune
	recording            bool
	recorded_actions     int
	last_mode_preserve   bool
	search_continuations []SearchContinuation
pub:
	host                  Host
	search_adapter        SearchAdapter
	pane_available        bool = true
	search_case_sensitive bool
}

pub fn new_vim(editor Editor, host Host, search_adapter SearchAdapter) Vim {
	$if !ownership ? {
		$compile_error('vimhelix requires V -ownership')
	}
	return Vim{ editor: editor, host: host, search_adapter: search_adapter }
}

fn missing_native_command(_ u64, command NativeCommand) !NativeReply {
	return error('missing native Vim/Editor adapter for ${command.kind}')
}

// A common adapter reply can contain owners even when the caller needs no
// result. A consuming function preserves the compiler's cleanup metadata for
// this explicit discard; an unnamed result binding does not reliably do so.
fn discard_native_reply(reply NativeReply) { _ = reply.applied }

fn missing_action_registration(_ u64, _ []ActionDescriptor) ! {
	return error('missing GPUI Helix action-registration adapter')
}

fn take_count(mut vim Vim) ?int {
	count := vim.count
	vim.count = none
	return count
}

fn switch_mode(mut vim Vim, mode motion.Mode, preserve bool) {
	vim.mode = mode
	vim.last_mode_preserve = preserve
}

fn count_or_one(count ?int) int { return count or { 1 } }

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn float_min(a f32, b f32) f32 { return if a < b { a } else { b } }

fn float_max(a f32, b f32) f32 { return if a > b { a } else { b } }
