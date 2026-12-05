// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/zed/src/zed/quick_action_bar.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top400 rank 355).
module quickactionbar

import sync.arc

pub const max_code_action_menu_lines = u32(16)

pub struct ItemRef['a] {
pub:
	handle &'a arc.Arc[NativeLease]
}

pub struct QuickActionBar implements Owned {
mut:
	inlay_subscription []NativeLease
	ai_subscription NativeLease @[required]
	view NativeLease @[required]
	active_item []arc.Arc[NativeLease]
	buffer_search_bar arc.Arc[NativeLease] @[required]
	show bool = true
	toggle_selections_handle arc.Arc[NativeLease] @[required]
	toggle_settings_handle arc.Arc[NativeLease] @[required]
	workspace arc.Weak[NativeLease] @[required]
	was_agent_enabled bool
	was_agent_button bool
	observed_editor_id u64
	inlay_hints_enabled bool
	supports_inlay_hints bool
	supports_semantic_tokens bool
}

pub fn new_quick_action_bar(buffer_search_bar arc.Arc[NativeLease],
	workspace &arc.Arc[NativeLease], view NativeLease, mut host Host) QuickActionBar {
	settings := host.settings()
	id := view.id
	ai_subscription := host.observe_global(id, .agent_settings)
	mut bar := QuickActionBar{buffer_search_bar: buffer_search_bar, workspace: workspace.downgrade(),
		view: view, ai_subscription: ai_subscription, was_agent_enabled: settings.agent_enabled,
		was_agent_button: settings.agent_button, toggle_selections_handle: host.new_popover(),
		toggle_settings_handle: host.new_popover()}
	bar.apply_settings(mut host)
	subscription := host.observe_global(id, .toolbar_settings)
	host.detach_subscription(subscription)
	return bar
}

pub fn (bar &QuickActionBar) active_editor() ?arc.Arc[NativeLease] {
	if bar.active_item.len > 0 && bar.active_item[0].get().kind == .editor {
		return bar.active_item[0].clone()
	}
	return none
}

pub fn (mut bar QuickActionBar) apply_settings(mut host Host) {
	new_show := host.settings().quick_actions
	if new_show != bar.show {
		bar.show = new_show
		host.emit_location(bar.view.id, bar.get_toolbar_item_location())
	}
}

pub fn (bar &QuickActionBar) get_toolbar_item_location() ToolbarLocation {
	if bar.show && bar.active_item.len > 0 && bar.active_item[0].get().kind == .editor {
		return .primary_right
	}
	return .hidden
}

// The two SettingsStore observations are independent, as in new().
pub fn (mut bar QuickActionBar) settings_changed(observation Observation, mut host Host) {
	if observation == .toolbar_settings {
		bar.apply_settings(mut host)
	} else if observation == .agent_settings {
		settings := host.settings()
		if settings.agent_enabled != bar.was_agent_enabled || settings.agent_button != bar.was_agent_button {
			bar.was_agent_enabled = settings.agent_enabled
			bar.was_agent_button = settings.agent_button
			host.notify(bar.view.id)
		}
	}
}

pub fn (mut bar QuickActionBar) editor_changed(editor &arc.Arc[NativeLease], mut host Host) {
	if bar.inlay_subscription.len == 0 || editor.get().id != bar.observed_editor_id { return }
	state := host.editor_snapshot(editor)
	changed := bar.inlay_hints_enabled != state.inlay_hints_enabled
		|| bar.supports_inlay_hints != state.supports_inlay_hints
		|| bar.supports_semantic_tokens != state.supports_semantic_tokens
	bar.inlay_hints_enabled = state.inlay_hints_enabled
	bar.supports_inlay_hints = state.supports_inlay_hints
	bar.supports_semantic_tokens = state.supports_semantic_tokens
	if changed { host.notify(bar.view.id) }
}

pub fn (mut bar QuickActionBar) set_active_pane_item['a](item ?ItemRef['a], mut host Host) ToolbarLocation {
	bar.active_item.clear()
	if active := item {
		bar.active_item << active.handle.clone()
		bar.inlay_subscription.clear()
		if mut editor := bar.active_editor() {
			state := host.editor_snapshot(&editor)
			bar.inlay_hints_enabled = state.inlay_hints_enabled
			bar.supports_inlay_hints = state.supports_inlay_hints
			bar.supports_semantic_tokens = state.supports_semantic_tokens
			bar.observed_editor_id = editor.get().id
			bar.inlay_subscription << host.observe_editor(bar.view.id, &editor)
			editor.drop()
		}
	}
	// None deliberately retains the previous observation: the Rust take() is
	// inside if let Some(active_item), not before it.
	return bar.get_toolbar_item_location()
}

pub fn (mut bar QuickActionBar) render(mut host Host) Node {
	mut editor := bar.active_editor() or { return Node{kind: .empty, id: 'empty quick action bar'} }
	state := host.editor_snapshot(&editor)
	settings := host.settings()
	mut focus := host.focus_handle(&editor)
	mut children := []Node{}
	mut repl := host.render_repl_menu(&editor, &bar.workspace)
	for repl.len > 0 { children << repl.pop_left() }
	mut previews := host.render_preview_button(&editor, &bar.workspace)
	for previews.len > 0 { children << previews.pop_left() }
	if state.singleton_buffer {
		children << new_button('toggle buffer search', .search,
			!host.search_dismissed(&bar.buffer_search_bar), Action{kind: .find}, focus.clone(), 'Buffer Search',
			Handler{kind: .search, action: Action{kind: .find}, strong: [bar.buffer_search_bar.clone()]}).render()
	}
	if settings.agent_enabled && settings.agent_button {
		children << new_button('toggle inline assistant', .zed_assistant, false,
			Action{kind: .inline_assist}, focus.clone(), 'Inline Assist',
			Handler{kind: .dispatch, action: Action{kind: .inline_assist}}).render()
	}
	if state.code_actions_enabled { children << code_actions_dropdown(&editor, &state, mut host) }
	if state.selection_menu_enabled {
		children << selection_dropdown(&focus, &bar.toggle_selections_handle, &state, settings.disable_ai, mut host)
	}
	mut weak_editor := editor.downgrade()
	mut filesystem := []arc.Arc[NativeLease]{}
	if mut workspace := bar.workspace.upgrade() {
		if fs := host.workspace_filesystem(&workspace) { filesystem << fs }
		workspace.drop()
	}
	children << settings_dropdown(&weak_editor, &focus, &bar.toggle_settings_handle,
		&filesystem, &state, &settings, mut host)
	// Release the temporary clones after their callback environments have taken
	// their own owners. Explicit drops also cover promoted/if-let temporaries.
	weak_editor.drop()
	focus.drop()
	editor.drop()
	for filesystem.len > 0 {
		mut fs := filesystem.pop()
		fs.drop()
	}
	return Node{kind: .row, id: 'quick action bar', gap_rems: host.base01_spacing_rems(), children: children}
}

fn code_actions_dropdown(editor &arc.Arc[NativeLease], state &EditorSnapshot, mut host Host) Node {
	deployed := state.code_actions_menu_open && state.code_actions_from_quick_bar
	mut tooltips := []Tooltip{}
	if !deployed {
		text := if state.has_available_code_actions { 'Code Actions' } else { 'No Code Actions Available' }
		tooltips << Tooltip{text: text, action: Action{kind: .toggle_code_actions}, for_action: true}
	}
	mut children := []Node{}
	children << Node{kind: .icon_button, id: 'toggle_code_actions_icon', icon: .bolt_outlined,
		small_icon: true, style: .subtle, disabled: !state.has_available_code_actions,
		toggled: deployed, tooltip: tooltips,
		click: [Handler{kind: .code_actions, strong: [editor.clone()],
			action: Action{kind: .toggle_code_actions, deployed_from_quick_action_bar: true, quick_launch: false}}]}
	if deployed {
		if menu := host.render_context_menu(editor, max_code_action_menu_lines) {
			children << Node{kind: .deferred, children: [Node{kind: .anchored,
				local_position: true, x_px: 20, y_px: 20, anchor_top_right: true, children: [menu]}]}
		}
	}
	return Node{kind: .column, children: children}
}

fn separator() MenuEntry { return MenuEntry{separator: true} }

fn selection_entry(label string, action Action, disabled bool, focus &arc.Arc[NativeLease]) MenuEntry {
	return MenuEntry{label: label, disabled: disabled, action: action.clone(),
		handler: Handler{kind: .dispatch, action: action, focus_id: focus.get().id, strong: [focus.clone()]}}
}

fn selection_dropdown(focus &arc.Arc[NativeLease], popover &arc.Arc[NativeLease],
	state &EditorSnapshot, disable_ai bool, mut host Host) Node {
	mut entries := []MenuEntry{}
	entries << selection_entry('Select All', Action{kind: .select_all}, false, focus)
	entries << selection_entry('Select Next Occurrence', Action{kind: .select_next, replace_newest: false}, false, focus)
	entries << selection_entry('Expand Selection', Action{kind: .expand_selection}, false, focus)
	entries << selection_entry('Shrink Selection', Action{kind: .shrink_selection}, false, focus)
	entries << selection_entry('Add Cursor Above', Action{kind: .add_cursor_above, skip_soft_wrap: true}, false, focus)
	entries << selection_entry('Add Cursor Below', Action{kind: .add_cursor_below, skip_soft_wrap: true}, false, focus)
	if !disable_ai {
		entries << separator()
		entries << selection_entry('Add to Agent Thread', Action{kind: .add_selection_to_thread}, !state.has_selection, focus)
	}
	entries << separator()
	entries << selection_entry('Go to Symbol', Action{kind: .toggle_outline}, false, focus)
	entries << selection_entry('Go to Line/Column', Action{kind: .toggle_go_to_line}, false, focus)
	entries << separator()
	entries << selection_entry('Next Problem', Action{kind: .next_diagnostic}, false, focus)
	entries << selection_entry('Previous Problem', Action{kind: .previous_diagnostic}, false, focus)
	entries << separator()
	entries << selection_entry('Next Hunk', Action{kind: .next_hunk}, !state.has_diff_hunks, focus)
	entries << selection_entry('Previous Hunk', Action{kind: .previous_hunk}, !state.has_diff_hunks, focus)
	entries << separator()
	entries << selection_entry('Move Line Up', Action{kind: .move_line_up}, false, focus)
	entries << selection_entry('Move Line Down', Action{kind: .move_line_down}, false, focus)
	entries << selection_entry('Duplicate Selection', Action{kind: .duplicate_line_down}, false, focus)
	return Node{kind: .popover, id: 'editor-selections-dropdown', anchor_top_right: true,
		popover_handles: [popover.clone()], focus_handles: [focus.clone()], menu_entries: entries,
		children: [Node{kind: .icon_button, id: 'toggle_editor_selections_icon', icon: .cursor_i_beam,
			small_icon: true, style: .subtle, toggled: host.popover_deployed(popover),
			tooltip: [Tooltip{text: 'Selection Controls'}]}]}
}

fn editor_toggle(label string, toggled bool, kind ActionKind, editor &arc.Weak[NativeLease],
	disabled bool, documentation string) MenuEntry {
	return MenuEntry{label: label, toggleable: true, toggled: toggled, icon_at_start: true,
		disabled: disabled, action: Action{kind: kind}, documentation: documentation,
		documentation_on_left: documentation.len > 0,
		handler: Handler{kind: .editor_action, action: Action{kind: kind}, weak: [editor.clone()]}}
}

fn settings_dropdown(editor &arc.Weak[NativeLease], focus &arc.Arc[NativeLease],
	popover &arc.Arc[NativeLease], filesystem &[]arc.Arc[NativeLease],
	state &EditorSnapshot, settings &Settings, mut host Host) Node {
	mut entries := []MenuEntry{}
	if state.supports_inlay_hints {
		entries << editor_toggle('Inlay Hints', state.inlay_hints_enabled, .toggle_inlay_hints, editor, false, '')
		entries << editor_toggle('Inline Values', state.inline_values_enabled, .toggle_inline_values, editor, false, '')
	}
	if state.supports_semantic_tokens {
		entries << editor_toggle('Semantic Highlights', state.semantic_highlights_enabled, .toggle_semantic_highlights, editor, false, '')
	}
	if state.supports_code_lens { entries << editor_toggle('Code Lens', state.code_lens_enabled, .toggle_code_lens, editor, false, '') }
	if state.supports_minimap { entries << editor_toggle('Minimap', state.has_minimap, .toggle_minimap, editor, false, '') }
	if state.has_edit_prediction_provider {
		documentation := if state.edit_predictions_enabled_at_cursor { '' } else {
			"You can't toggle edit predictions for this file as it is within the excluded files list."
		}
		entries << editor_toggle('Edit Predictions', state.edit_predictions_enabled_at_cursor && state.show_edit_predictions,
			.toggle_edit_predictions, editor, !state.edit_predictions_enabled_at_cursor, documentation)
	}
	entries << separator()
	if state.is_full {
		diagnostics := state.diagnostics_enabled && !state.diagnostics_severity_off
		entries << editor_toggle('Diagnostics', diagnostics, .toggle_diagnostics, editor, false, '')
		if state.supports_inline_diagnostics {
			documentation := if diagnostics { '' } else {
				'Inline diagnostics are not available until regular diagnostics are enabled.'
			}
			entries << editor_toggle('Inline Diagnostics', diagnostics && state.inline_diagnostics_enabled,
				.toggle_inline_diagnostics, editor, !diagnostics, documentation)
		}
		entries << separator()
	}
	entries << editor_toggle('Line Numbers', state.show_line_numbers, .toggle_line_numbers, editor, false, '')
	entries << editor_toggle('Selection Menu', state.selection_menu_enabled, .toggle_selection_menu, editor, false, '')
	entries << editor_toggle('Auto Signature Help', state.auto_signature_help_enabled, .toggle_auto_signature_help, editor, false, '')
	entries << separator()
	entries << editor_toggle('Inline Git Blame', state.git_blame_inline_enabled, .toggle_git_blame_inline, editor, false, '')
	entries << editor_toggle('Column Git Blame', state.show_git_blame_gutter, .toggle_git_blame_gutter, editor, false, '')
	if filesystem.len > 0 {
		toggled := settings.diff_base == .default_branch
		entries << MenuEntry{label: 'Diff Against Default Branch', toggleable: true,
			toggled: toggled, icon_at_start: true,
			handler: Handler{kind: .diff_base, captured_toggle: toggled, strong: [filesystem[0].clone()]}}
	}
	entries << separator()
	entries << MenuEntry{label: 'Vim Mode', toggleable: true, toggled: settings.vim_mode, icon_at_start: true,
		handler: Handler{kind: .vim_mode, captured_toggle: settings.vim_mode}}
	entries << MenuEntry{label: 'Helix Mode', toggleable: true, toggled: settings.helix_mode, icon_at_start: true,
		handler: Handler{kind: .helix_mode, captured_toggle: settings.helix_mode}}
	return Node{kind: .popover, id: 'editor-settings', anchor_top_right: true,
		popover_handles: [popover.clone()], focus_handles: [focus.clone()], menu_entries: entries,
		children: [Node{kind: .icon_button, id: 'toggle_editor_settings_icon', icon: .filter,
			small_icon: true, toggled: host.popover_deployed(popover), tooltip: [Tooltip{text: 'Editor Controls'}]}]}
}
