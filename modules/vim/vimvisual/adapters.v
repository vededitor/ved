// SPDX-License-Identifier: GPL-3.0-or-later
module vimvisual

import sync.arc

// Static callbacks borrow inputs unless their arguments are explicitly by value.
// Native hosts must synchronize Editor.selections after every editing/selection
// operation and return a fresh display snapshot. Defaults expose missing APIs.
pub struct Host {
pub:
	snapshot fn (&Editor) Snapshot = model_snapshot
	layout fn (&Editor) TextLayoutDetails = model_layout
	motion_move fn (&Snapshot, Motion, DisplayPoint, SelectionGoal, ?int, &TextLayoutDetails) ?MoveResult = missing_motion
	movement fn (&Snapshot, Movement, DisplayPoint) DisplayPoint = missing_movement
	to_point fn (&Snapshot, DisplayPoint) Point = missing_point
	to_display fn (&Snapshot, Point) DisplayPoint = missing_display
	anchor_display fn (&Snapshot, Anchor) DisplayPoint = missing_anchor_display
	x_for_point fn (&Snapshot, DisplayPoint, &TextLayoutDetails) f32 = missing_x
	line_len fn (&Snapshot, u32) u32 = missing_line_len
	buffer_line_len fn (&Snapshot, u32) u32 = missing_line_len
	buffer_max_point fn (&Snapshot) Point = missing_max_point
	relative_buffer_row fn (&Snapshot, DisplayPoint, int) DisplayPoint = missing_relative_row
	layout_row fn (&Snapshot, u32, &TextLayoutDetails) LaidOutLine = missing_layout_row
	closest_index fn (&LaidOutLine, f32) u32 = missing_closest_index
	object_target_mode fn (Object, Mode, bool) Mode = missing_object_mode
	object_range fn (&Snapshot, Object, Selection, bool, ?int) ?DisplayRange = missing_object_range
	object_expands_both fn (Object) bool = missing_expands
	// Native selection collection handles pending selections, canonical order and merging.
	newest_selection fn (&Editor) ?Selection = missing_newest_selection
	oldest_selection fn (&Editor) ?Selection = missing_oldest_selection
	first_selection fn (&Editor, &[]Selection) ?Selection = missing_first_selection
	select fn (mut Editor, []Selection, bool) = missing_select
	sync_vim_settings fn (mut Vim) = missing_sync_settings
	reverse_selections fn (mut Editor) = missing_reverse_selections
	split_selection_lines fn (mut Editor) = missing_split
	switch_mode fn (mut Vim, Mode, bool) = missing_switch
	record_action fn (mut Vim) = missing_record
	store_visual_marks fn (mut Vim) = missing_store_marks
	create_visual_marks fn (mut Vim, Mode) = missing_create_marks
	get_mark fn (&Vim, &string) ?Mark = missing_get_mark
	set_clip fn (mut Editor, bool) = model_clip
	set_line_mode fn (mut Editor, bool) = model_line_mode
	begin_transaction fn (mut Editor) = missing_begin
	end_transaction fn (mut Editor) ?u64 = missing_end
	copy_selections fn (mut Vim, MotionKind) = missing_copy
	yank_selections fn (mut Vim, MotionKind) = missing_yank
	delete_linked fn (mut Editor) = missing_delete
	prev_line_boundary fn (&Snapshot, Point) DisplayPoint = missing_boundary
	next_line_boundary fn (&Snapshot, Point) DisplayPoint = missing_boundary
	clip_point fn (&Snapshot, DisplayPoint, Bias) DisplayPoint = missing_clip
	adjusted_selections fn (&Editor, &Snapshot) []Selection = missing_adjusted
	disjoint_anchor_ranges fn (&Editor) []AnchorRange = missing_anchor_ranges
	bias_left fn (&Snapshot, Anchor) Anchor = missing_bias_left
	split_display_lines fn (&Snapshot, DisplayRange) []DisplayRange = missing_split_display
	offset fn (&Snapshot, DisplayPoint, Bias) u64 = missing_offset
	grapheme_count fn (&Snapshot, OffsetRange) int = missing_graphemes
	edit fn (mut Editor, []TextEdit) = missing_edit
	select_anchor_ranges fn (mut Editor, []AnchorRange, bool) = missing_select_anchors
	select_occurrence fn (mut Editor, Direction) ! = missing_select_occurrence
	log_error fn (&string) = default_log_error
	pane fn (&Vim) ?arc.Arc[NativeResource] = missing_pane
	search_bar fn (&NativeResource) ?arc.Arc[NativeResource] = missing_search_bar
	search_active fn (&NativeResource) bool = missing_search_active
	search_show fn (&NativeResource) bool = missing_search_show
	update_match_index fn (&NativeResource, &Editor) = missing_match_index
	select_match fn (&NativeResource, Direction, int, mut Editor) = missing_select_match
	match_exists fn (&NativeResource) bool = missing_match_exists
	newest_offsets fn (&Editor) OffsetRange = missing_offsets
	select_offsets fn (mut Editor, OffsetRange) = missing_select_offsets
	set_collapse_matches fn (mut Editor, bool) = model_collapse_matches
	clear_operator fn (mut Vim) = missing_clear_operator
	stop_replaying fn (mut Vim) = missing_stop_replaying
	stop_recording fn (mut Vim) = missing_stop_recording
	substitute fn (mut Vim, ?int, bool) = missing_substitute
	syntax_select fn (mut Editor, Action) = missing_syntax
	register_action fn (Action) = missing_register
}

fn model_snapshot(editor &Editor) Snapshot { return editor.snapshot.clone() }
fn model_layout(editor &Editor) TextLayoutDetails { return editor.layout.clone() }
fn missing_select(mut _ Editor, _ []Selection, _ bool) { panic('vimvisual: implement native selection canonicalization and pending state') }
fn model_clip(mut editor Editor, clip bool) { editor.clip_at_line_ends = clip }
fn model_line_mode(mut editor Editor, mode bool) { editor.line_mode = mode }
fn model_collapse_matches(mut editor Editor, collapse bool) { editor.collapse_matches = collapse }
fn missing_clear_operator(mut _ Vim) { panic('vimvisual: implement native operator/count/forced-motion/register/jump-UI cleanup and settings sync') }
fn default_log_error(message &string) { eprintln(*message) }
fn missing_motion(_ &Snapshot, _ Motion, _ DisplayPoint, _ SelectionGoal, _ ?int, _ &TextLayoutDetails) ?MoveResult { panic('vimvisual: implement Host.motion_move') }
fn missing_movement(_ &Snapshot, _ Movement, _ DisplayPoint) DisplayPoint { panic('vimvisual: implement Host.movement') }
fn missing_point(_ &Snapshot, _ DisplayPoint) Point { panic('vimvisual: implement Host.to_point') }
fn missing_display(_ &Snapshot, _ Point) DisplayPoint { panic('vimvisual: implement Host.to_display') }
fn missing_anchor_display(_ &Snapshot, _ Anchor) DisplayPoint { panic('vimvisual: implement Host.anchor_display') }
fn missing_x(_ &Snapshot, _ DisplayPoint, _ &TextLayoutDetails) f32 { panic('vimvisual: implement Host.x_for_point') }
fn missing_line_len(_ &Snapshot, _ u32) u32 { panic('vimvisual: implement native line length') }
fn missing_max_point(_ &Snapshot) Point { panic('vimvisual: implement Host.buffer_max_point') }
fn missing_relative_row(_ &Snapshot, _ DisplayPoint, _ int) DisplayPoint { panic('vimvisual: implement Host.relative_buffer_row') }
fn missing_layout_row(_ &Snapshot, _ u32, _ &TextLayoutDetails) LaidOutLine { panic('vimvisual: implement Host.layout_row') }
fn missing_closest_index(_ &LaidOutLine, _ f32) u32 { panic('vimvisual: implement Host.closest_index') }
fn missing_object_mode(_ Object, _ Mode, _ bool) Mode { panic('vimvisual: implement Host.object_target_mode') }
fn missing_object_range(_ &Snapshot, _ Object, _ Selection, _ bool, _ ?int) ?DisplayRange { panic('vimvisual: implement Host.object_range') }
fn missing_expands(_ Object) bool { panic('vimvisual: implement Host.object_expands_both') }
fn missing_split(mut _ Editor) { panic('vimvisual: implement Host.split_selection_lines') }
fn missing_switch(mut _ Vim, _ Mode, _ bool) { panic('vimvisual: implement Host.switch_mode') }
fn missing_record(mut _ Vim) { panic('vimvisual: implement Host.record_action') }
fn missing_store_marks(mut _ Vim) { panic('vimvisual: implement Host.store_visual_marks') }
fn missing_create_marks(mut _ Vim, _ Mode) { panic('vimvisual: implement Host.create_visual_marks') }
fn missing_get_mark(_ &Vim, _ &string) ?Mark { panic('vimvisual: implement Host.get_mark') }
fn missing_begin(mut _ Editor) { panic('vimvisual: implement Host.begin_transaction') }
fn missing_end(mut _ Editor) ?u64 { panic('vimvisual: implement Host.end_transaction') }
fn missing_copy(mut _ Vim, _ MotionKind) { panic('vimvisual: implement Host.copy_selections') }
fn missing_yank(mut _ Vim, _ MotionKind) { panic('vimvisual: implement Host.yank_selections') }
fn missing_delete(mut _ Editor) { panic('vimvisual: implement Host.delete_linked') }
fn missing_boundary(_ &Snapshot, _ Point) DisplayPoint { panic('vimvisual: implement native line boundary') }
fn missing_clip(_ &Snapshot, _ DisplayPoint, _ Bias) DisplayPoint { panic('vimvisual: implement Host.clip_point') }
fn missing_anchor_ranges(_ &Editor) []AnchorRange { panic('vimvisual: implement Host.disjoint_anchor_ranges') }
fn missing_bias_left(_ &Snapshot, _ Anchor) Anchor { panic('vimvisual: implement Host.bias_left') }
fn missing_split_display(_ &Snapshot, _ DisplayRange) []DisplayRange { panic('vimvisual: implement Host.split_display_lines') }
fn missing_offset(_ &Snapshot, _ DisplayPoint, _ Bias) u64 { panic('vimvisual: implement Host.offset') }
fn missing_graphemes(_ &Snapshot, _ OffsetRange) int { panic('vimvisual: implement Host.grapheme_count') }
fn missing_edit(mut _ Editor, _ []TextEdit) { panic('vimvisual: implement Host.edit') }
fn missing_select_anchors(mut _ Editor, _ []AnchorRange, _ bool) { panic('vimvisual: implement Host.select_anchor_ranges') }
fn missing_select_occurrence(mut _ Editor, _ Direction) ! { return error('vimvisual: implement Host.select_occurrence') }
fn missing_pane(_ &Vim) ?arc.Arc[NativeResource] { panic('vimvisual: implement Host.pane') }
fn missing_search_bar(_ &NativeResource) ?arc.Arc[NativeResource] { panic('vimvisual: implement Host.search_bar') }
fn missing_search_active(_ &NativeResource) bool { panic('vimvisual: implement Host.search_active') }
fn missing_search_show(_ &NativeResource) bool { panic('vimvisual: implement Host.search_show') }
fn missing_match_index(_ &NativeResource, _ &Editor) { panic('vimvisual: implement Host.update_match_index') }
fn missing_select_match(_ &NativeResource, _ Direction, _ int, mut _ Editor) { panic('vimvisual: implement Host.select_match') }
fn missing_match_exists(_ &NativeResource) bool { panic('vimvisual: implement Host.match_exists') }
fn missing_offsets(_ &Editor) OffsetRange { panic('vimvisual: implement Host.newest_offsets') }
fn missing_select_offsets(mut _ Editor, _ OffsetRange) { panic('vimvisual: implement Host.select_offsets') }
fn missing_stop_replaying(mut _ Vim) { panic('vimvisual: implement Host.stop_replaying') }
fn missing_stop_recording(mut _ Vim) { panic('vimvisual: implement Host.stop_recording') }
fn missing_substitute(mut _ Vim, _ ?int, _ bool) { panic('vimvisual: implement Host.substitute') }
fn missing_syntax(mut _ Editor, _ Action) { panic('vimvisual: implement Host.syntax_select') }
fn missing_register(_ Action) { panic('vimvisual: implement Host.register_action') }

fn missing_adjusted(_ &Editor, _ &Snapshot) []Selection { panic('vimvisual: implement Host.adjusted_selections') }

fn missing_reverse_selections(mut _ Editor) { panic('vimvisual: implement native selection-ID reversal') }

fn missing_newest_selection(_ &Editor) ?Selection { panic('vimvisual: implement native newest selection including pending selection') }
fn missing_oldest_selection(_ &Editor) ?Selection { panic('vimvisual: implement native oldest disjoint selection or pending fallback') }
fn missing_first_selection(_ &Editor, _ &[]Selection) ?Selection { panic('vimvisual: implement native first anchor after selection transformation') }
fn missing_sync_settings(mut _ Vim) { panic('vimvisual: implement Vim.sync_vim_settings') }
