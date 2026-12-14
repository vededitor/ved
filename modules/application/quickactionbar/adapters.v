// SPDX-License-Identifier: GPL-3.0-or-later
// Typed boundaries for the GPUI/editor/settings modules imported by quick_action_bar.rs.
module quickactionbar

import sync.arc

pub enum EntityKind {
	editor
	other_item
	search_bar
	workspace
	filesystem
	focus
	popover
	subscription
	view
}

// A native reference or subscription has one concrete release operation. Arc clones
// share this allocation; Weak captures never keep an editor/workspace alive.
pub struct NativeLease implements Drop {
pub:
	id u64
	kind EntityKind
	release fn (u64) @[required]
}

fn (mut lease NativeLease) drop() {
	lease.release(lease.id)
}

pub fn new_handle(id u64, kind EntityKind, release fn (u64)) arc.Arc[NativeLease] {
	return arc.new(NativeLease{id: id, kind: kind, release: release})
}

pub enum Observation {
	agent_settings
	toolbar_settings
	editor_capabilities
}

pub enum ToolbarLocation {
	hidden
	primary_right
}

pub enum DiffBase {
	head
	default_branch
}

pub struct Settings {
pub:
	quick_actions bool = true
	agent_enabled bool
	agent_button bool
	disable_ai bool
	vim_mode bool
	helix_mode bool
	diff_base DiffBase
}

// Each field is the corresponding imported Editor query, evaluated by Host at
// render time. The query implementations themselves belong to the editor module.
pub struct EditorSnapshot {
pub:
	supports_inlay_hints bool
	supports_semantic_tokens bool
	supports_code_lens bool
	selection_menu_enabled bool
	inlay_hints_enabled bool
	inline_values_enabled bool
	semantic_highlights_enabled bool
	code_lens_enabled bool
	is_full bool
	diagnostics_enabled bool
	diagnostics_severity_off bool
	supports_inline_diagnostics bool
	inline_diagnostics_enabled bool
	git_blame_inline_enabled bool
	show_git_blame_gutter bool
	auto_signature_help_enabled bool
	show_line_numbers bool
	has_edit_prediction_provider bool
	show_edit_predictions bool
	edit_predictions_enabled_at_cursor bool
	supports_minimap bool
	has_minimap bool
	has_available_code_actions bool
	code_actions_enabled bool
	singleton_buffer bool
	code_actions_menu_open bool
	code_actions_from_quick_bar bool
	has_diff_hunks bool
	has_selection bool
}

pub enum ActionKind {
	none
	find
	inline_assist
	toggle_code_actions
	select_all
	select_next
	expand_selection
	shrink_selection
	add_cursor_above
	add_cursor_below
	add_selection_to_thread
	toggle_outline
	toggle_go_to_line
	next_diagnostic
	previous_diagnostic
	next_hunk
	previous_hunk
	move_line_up
	move_line_down
	duplicate_line_down
	toggle_inlay_hints
	toggle_inline_values
	toggle_semantic_highlights
	toggle_code_lens
	toggle_minimap
	toggle_edit_predictions
	toggle_diagnostics
	toggle_inline_diagnostics
	toggle_line_numbers
	toggle_selection_menu
	toggle_auto_signature_help
	toggle_git_blame_inline
	toggle_git_blame_gutter
}

pub struct Action implements Owned {
pub:
	kind ActionKind
	replace_newest bool
	skip_soft_wrap bool
	deployed_from_quick_action_bar bool
	quick_launch bool
}

pub fn (action &Action) clone() Action {
	return Action{kind: action.kind, replace_newest: action.replace_newest,
		skip_soft_wrap: action.skip_soft_wrap,
		deployed_from_quick_action_bar: action.deployed_from_quick_action_bar,
		quick_launch: action.quick_launch}
}

// The host must implement imported operations or report their unavailability.
// Observation delivery calls QuickActionBar.settings_changed/editor_changed.
// Detachment transfers a subscription to the host until the target view dies.
pub interface Host {
mut:
	settings() Settings
	editor_snapshot(editor &arc.Arc[NativeLease]) EditorSnapshot
	focus_handle(editor &arc.Arc[NativeLease]) arc.Arc[NativeLease]
	search_dismissed(search &arc.Arc[NativeLease]) bool
	observe_global(view_id u64, observation Observation) NativeLease
	observe_editor(view_id u64, editor &arc.Arc[NativeLease]) NativeLease
	detach_subscription(subscription NativeLease)
	new_popover() arc.Arc[NativeLease]
	popover_deployed(handle &arc.Arc[NativeLease]) bool
	notify(view_id u64)
	emit_location(view_id u64, location ToolbarLocation)
	workspace_filesystem(workspace &arc.Arc[NativeLease]) ?arc.Arc[NativeLease]
	toggle_search(search &arc.Arc[NativeLease], action &Action)
	dispatch_action(action &Action, focus_id u64)
	editor_action(editor &arc.Arc[NativeLease], action &Action)
	update_diff_base(filesystem &arc.Arc[NativeLease], value DiffBase)
	override_vim_mode(enabled bool)
	override_helix_mode(enabled bool)
	refresh_window()
	render_context_menu(editor &arc.Arc[NativeLease], max_lines u32) ?Node
	render_repl_menu(editor &arc.Arc[NativeLease], workspace &arc.Weak[NativeLease]) []Node
	render_preview_button(editor &arc.Arc[NativeLease], workspace &arc.Weak[NativeLease]) []Node
	base01_spacing_rems() f32
}
