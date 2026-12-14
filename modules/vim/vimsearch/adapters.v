// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

import sync.arc

pub enum BarCommand {
	select_query
	focus_self
	focus_editor
	select_all_matches
	focus_replace
	select_first_match
	select_last_match
	replace_all
}

pub enum VimCommand {
	store_visual_marks
	sync_settings
	move_start_of_line
	clear_operator
	propagate
}

pub struct RangeResolution implements Copy {
pub:
	available bool
	range     RowRange
}

// Each operation below is imported from GPUI, Editor, BufferSearchBar, the
// command-range resolver, settings or task execution. Source-local branching,
// state mutation, scanning and async continuation remain in this module.
pub struct Host implements Copy {
pub:
	find_entity             fn (&Resource, EntityKind) ?arc.Arc[vimsearch.Entity] = missing_entity
	search_bar              fn (&Entity) ?arc.Arc[vimsearch.Entity]               = missing_bar
	take_count              fn () ?u64                                              = missing_count
	take_forced_motion      fn ()                                                   = missing_forced
	settings                fn () Settings                                          = missing_settings
	selections              fn (&Resource) []AnchorRange                            = missing_selections
	anchor_valid            fn (&Resource, Anchor) ?bool                            = missing_valid
	restore_selections      fn (&Resource, []AnchorRange)                           = missing_restore
	query_snapshot          fn (&Resource) ?Snapshot                                = missing_query_snapshot
	classify                fn (&Snapshot, rune) CharKind                           = missing_classify
	surrounding_word        fn (&Snapshot, int) OffsetRange                         = missing_word
	text_for_range          fn (&Snapshot, OffsetRange) string                      = missing_text
	select_offset_no_scroll fn (&Resource, int)                                     = missing_offset
	vim_command             fn (&Resource, VimCommand)                              = missing_vim_command
	switch_mode             fn (&Resource, Mode, bool)                              = missing_mode
	push_operator           fn (&Resource, &Operator)                               = missing_operator
	search_motion           fn (&Resource, SearchMotion)                            = missing_motion
	set_register            fn (rune, string)                                       = missing_register
	bind_action             fn (&Resource, ActionKind)                              = missing_bind
	bar_show                fn (&Entity) bool                                       = missing_show
	bar_command             fn (&Entity, BarCommand)                                = missing_bar_command
	bar_replacement         fn (&Entity, bool, &string)                             = missing_replacement
	bar_options             fn (&Entity, SearchOptions)                             = missing_options
	bar_active              fn (&Entity) bool                                       = missing_active
	bar_select              fn (&Entity, Direction, u64)                            = missing_select
	bar_query               fn (&Entity) string                                     = missing_query
	bar_suggestion          fn (&Entity) ?string                                    = missing_suggestion
	bar_smartcase           fn (&Entity) bool                                       = missing_smartcase
	bar_uppercase           fn (&Entity, &string) bool                              = missing_uppercase
	bar_search              fn (&Entity, &string, ?SearchOptions, bool) Resource    = missing_search
	subscribe_dismissed     fn (&Entity, DismissHandler) Resource                   = missing_subscription
	resolve_range           fn (&Resource, &Entity, &CommandRange) !RangeResolution = missing_range
	snapshot                fn (&Entity) Snapshot              = missing_snapshot
	line_len                fn (&Snapshot, u32) u32            = missing_line_len
	anchor                  fn (&Snapshot, Point, Bias) Anchor = missing_anchor
	set_search_ranges       fn (&Entity, &[]AnchorRange)       = missing_ranges
	clear_search_ranges     fn (&Entity)                       = missing_clear_ranges
	notify_error            fn (&Entity, &string)              = missing_notify
	poll_search             fn (&Resource) !bool               = missing_poll
	schedule                fn (Job)     = missing_schedule
	log_error               fn (&string) = missing_log
}

fn missing_entity(_ &Resource, _ EntityKind) ?arc.Arc[vimsearch.Entity] {
	panic('missing Vim entity adapter')
}

fn missing_bar(_ &Entity) ?arc.Arc[vimsearch.Entity] { panic('missing pane toolbar adapter') }

fn missing_count() ?u64 { panic('missing Vim count adapter') }

fn missing_forced() { panic('missing forced-motion adapter') }

fn missing_settings() Settings { panic('missing Vim/editor settings adapter') }

fn missing_selections(_ &Resource) []AnchorRange { panic('missing editor selections adapter') }

fn missing_valid(_ &Resource, _ Anchor) ?bool { panic('missing editor anchor-validity adapter') }

fn missing_restore(_ &Resource, _ []AnchorRange) {
	panic('missing editor selection mutation adapter')
}

fn missing_query_snapshot(_ &Resource) ?Snapshot {
	panic('missing editor display snapshot adapter')
}

fn missing_classify(_ &Snapshot, _ rune) CharKind { panic('missing buffer classifier adapter') }

fn missing_word(_ &Snapshot, _ int) OffsetRange { panic('missing surrounding-word adapter') }

fn missing_text(_ &Snapshot, _ OffsetRange) string { panic('missing buffer text adapter') }

fn missing_offset(_ &Resource, _ int) { panic('missing no-scroll selection adapter') }

fn missing_vim_command(_ &Resource, _ VimCommand) { panic('missing Vim command adapter') }

fn missing_mode(_ &Resource, _ Mode, _ bool) { panic('missing Vim switch-mode adapter') }

fn missing_operator(_ &Resource, _ &Operator) { panic('missing Vim operator adapter') }

fn missing_motion(_ &Resource, _ SearchMotion) { panic('missing Vim search-motion adapter') }

fn missing_register(_ rune, _ string) { panic('missing Vim registers adapter') }

fn missing_bind(_ &Resource, _ ActionKind) { panic('missing Vim action registration adapter') }

fn missing_show(_ &Entity) bool { panic('missing search-bar show adapter') }

fn missing_bar_command(_ &Entity, _ BarCommand) { panic('missing search-bar action adapter') }

fn missing_replacement(_ &Entity, _ bool, _ &string) {
	panic('missing search-bar replacement adapter')
}

fn missing_options(_ &Entity, _ SearchOptions) { panic('missing search-bar options adapter') }

fn missing_active(_ &Entity) bool { panic('missing search-bar active-match adapter') }

fn missing_select(_ &Entity, _ Direction, _ u64) {
	panic('missing search-bar select-match adapter')
}

fn missing_query(_ &Entity) string { panic('missing search-bar query adapter') }

fn missing_suggestion(_ &Entity) ?string { panic('missing selection query-suggestion adapter') }

fn missing_smartcase(_ &Entity) bool { panic('missing search-bar smartcase adapter') }

fn missing_uppercase(_ &Entity, _ &string) bool {
	panic('missing search-bar Unicode uppercase adapter')
}

fn missing_search(_ &Entity, _ &string, _ ?SearchOptions, _ bool) Resource {
	panic('missing search future adapter')
}

fn missing_subscription(_ &Entity, _ DismissHandler) Resource {
	panic('missing GPUI dismissed subscription adapter')
}

fn missing_range(_ &Resource, _ &Entity, _ &CommandRange) !RangeResolution {
	return error('missing command-range adapter')
}

fn missing_snapshot(_ &Entity) Snapshot { panic('missing buffer snapshot adapter') }

fn missing_line_len(_ &Snapshot, _ u32) u32 { panic('missing buffer line-length adapter') }

fn missing_anchor(_ &Snapshot, _ Point, _ Bias) Anchor { panic('missing buffer anchor adapter') }

fn missing_ranges(_ &Entity, _ &[]AnchorRange) { panic('missing editor search-ranges adapter') }

fn missing_clear_ranges(_ &Entity) { panic('missing editor clear-ranges adapter') }

fn missing_notify(_ &Entity, _ &string) { panic('missing workspace error notification adapter') }

fn missing_poll(_ &Resource) !bool { return error('missing search future polling adapter') }

fn missing_schedule(_ Job) { panic('missing detached GPUI task scheduler') }

fn missing_log(_ &string) { panic('missing detached-task logging adapter') }
