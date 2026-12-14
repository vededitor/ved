// SPDX-License-Identifier: GPL-3.0-or-later
module buffersearch

import modules.search.search as controls

pub enum ElementKind {
	horizontal
	vertical
	input
	button
	label
	alignment
	diff_controls
}

// The native GUI renders this owned tree and invokes callbacks through
// activate_element. Styles correspond directly to source builder calls.
pub struct Element implements IClone {
pub mut:
	kind          ElementKind
	id            string
	styles        []string
	children      []Element
	text          string
	icon          string
	color         string
	border        string
	width         f32
	editor_id     u64
	focus_handle  u64
	action        ?Action
	target        []WeakHandle
	disabled      bool
	toggled       bool
	select_option ?SearchOptions
	owner         []NativeHandle
}

pub struct Viewport implements IClone {
pub:
	scroll_width         f32
	rem_size             f32 = 16
	viewport_width       f32
	platform_key_context []string
}

pub struct RenderModel implements IClone {
pub:
	root            Element
	key_context     []string
	capture_actions []Action
	actions         []Action
	track_scroll    bool
	narrow_mode     bool
	match_text      string
	find_in_results bool
}

fn button(bar &BufferSearchBar, id string, action Action, icon string, tooltip string, focus u64, disabled bool, toggled bool) Element {
	return Element{
		kind:         .button
		id:           id
		action:       action
		icon:         icon
		text:         tooltip
		focus_handle: focus
		disabled:     disabled
		toggled:      toggled
		target:       [bar.identity.downgrade()]
		owner:        effect_owner(bar, focus)
	}
}

fn option_button(bar &BufferSearchBar, option SearchOptions, focus u64) Element {
	kind := if option == .whole_word {
		controls.SearchOption.whole_word
	} else if option == .regex {
		controls.SearchOption.regex
	} else {
		controls.SearchOption.case_sensitive
	}
	control := kind.as_button(u8(bar.search_options), .buffer_search_bar, focus)
	action := match control.action {
		.toggle_whole_word { Action.toggle_whole_word }
		.toggle_regex { Action.toggle_regex }
		else { Action.toggle_case_sensitive }
	}
	mut result := button(bar, control.id(), action, control.icon.clone(), control.label.clone(), control.focus, false, control.toggled)
	result.select_option = option
	result.styles = ['square', 'key_binding.in_focus']
	return result
}

fn collapse_button(bar &BufferSearchBar, id string, collapsed bool) Element {
	icon := if collapsed { 'chevron_up_down' } else { 'chevron_down_up' }
	label := if collapsed { 'Expand All Files' } else { 'Collapse All Files' }
	mut result := button(bar, id, .toggle_fold_all, icon, label, bar.query_editor.handle.id, false, false)
	result.styles = ['icon_small']
	return result
}

fn alignment() Element { return Element{ kind: .alignment } }

pub fn render(mut bar BufferSearchBar, viewport &Viewport) !RenderModel {
	search_focus := focus_handle(bar)
	has_splittable_editor := bar.splittable_editor.len > 0
	mut split_buttons := []Element{}
	mut weak_owners_1 := split_handle(bar)
	for weak_owners_1.len > 0 {
		weak := weak_owners_1.pop()
		if owner := weak.upgrade() {
			split_buttons << Element{ kind: .diff_controls, editor_id: owner.id, owner: [owner.clone()] }
		}
	}
	needs_collapse := needs_expand_collapse_option(bar)
	mut collapse_controls := []Element{}
	if needs_collapse {
		mut collapsed := false
		mut item_owners_2 := active_item(bar)
		for item_owners_2.len > 0 {
			mut item := item_owners_2.pop()

			collapsed = item.editor_id != none && item.has_any_buffer_folded
		}
		if bar.dismissed {
			mut children := [collapse_button(bar, 'multibuffer-collapse-expand-empty', collapsed)]
			if has_splittable_editor { children << split_buttons.clone() }
			return RenderModel{ root: Element{ kind: .horizontal, styles: ['pl_0p5', 'gap_1'], children: children } }
		}
		mut children := [collapse_button(bar, 'multibuffer-collapse-expand', collapsed)]
		children << split_buttons.clone()
		collapse_controls << Element{ kind: .horizontal, styles: ['gap_1'], children: children }
	}
	narrow_mode := viewport.scroll_width / viewport.rem_size < f32(340.0 / 16.0)
	options := supported_options(bar)
	if bar.query_editor.placeholder == none {
		bar.query_editor.placeholder = 'Search…'
		emit(mut bar, Effect{ kind: .set_query_placeholder, item_id: bar.query_editor.handle.id, text: 'Search…' })
	}
	bar.replacement_editor.placeholder = 'Replace with…'
	emit(mut bar, Effect{ kind: .set_replacement_placeholder, item_id: bar.replacement_editor.handle.id, text: 'Replace with…' })
	mut color_override := ''
	mut match_text := '0/0'
	mut item_owners_3 := active_item(bar)
	for item_owners_3.len > 0 {
		mut item := item_owners_3.pop()

		if bar.query_editor.text.len != 0 {
			mut count := 0
			mut cached_owners_4 := cached_matches(bar, item.handle.id)
			for cached_owners_4.len > 0 {
				cached := cached_owners_4.pop()
				count = cached.matches.len
			}
			if index := bar.active_match_index {
				match_text = '${index + 1}/${count}'
			} else {
				color_override = 'error'
			} // No matches found.
		}
	}
	show_replace := bar.replace_enabled && options.replacement
	in_replace := bar.focused_handle == bar.replacement_editor.handle.id
	query_border := if bar.query_error != none { 'error' } else { 'border' }
	input_width := bar.host.input_width(viewport.viewport_width)!
	mut option_buttons := []Element{}
	if options.case { option_buttons << option_button(bar, .case_sensitive, search_focus) }
	if options.word { option_buttons << option_button(bar, .whole_word, search_focus) }
	if options.regex { option_buttons << option_button(bar, .regex, search_focus) }
	query_column := Element{
		kind:     .horizontal
		styles:   [if options.find_in_results {
			'filter_search_results_input'
		} else {
			'input_base_styles'
		}]
		border:   query_border
		width:    input_width
		children: [
			Element{
				kind:     .horizontal
				styles:   ['flex_1', 'min_w_0', 'py_1']
				children: [
					Element{ kind: .input, editor_id: bar.query_editor.handle.id, color: color_override, owner: [bar.query_editor.handle.clone()] },
				]
			},
			Element{ kind: .horizontal, styles: ['flex_none', 'gap_1'], children: option_buttons },
		]
	}
	mut mode_children := []Element{}
	if options.replacement {
		mode_children << button(bar, 'buffer-search-bar-toggle', .toggle_replace, 'replace', 'Toggle Replace', search_focus, false, bar.replace_enabled)
	}
	if options.selection {
		mut selection := button(bar, 'buffer-search-bar-toggle-search-selection-button', .toggle_selection,
			'quote', 'Toggle Search Selection', search_focus, false, bar.selection_search_enabled != none)
		selection.styles = ['square',
			if bar.selection_search_enabled != none { 'filled' } else { 'subtle' }]
		mode_children << selection
	}
	if !options.find_in_results {
		query_focus := bar.query_editor.handle.id
		mut matches_children := [
			button(bar, 'buffer-search-nav-button', .select_previous_match, 'chevron_left', 'Select Previous Match', query_focus, bar.active_match_index == none, false),
			button(bar, 'buffer-search-nav-button', .select_next_match, 'chevron_right', 'Select Next Match', query_focus, bar.active_match_index == none, false),
		]
		if !narrow_mode {
			matches_children << Element{
				kind:   .label
				styles: ['ml_2', 'min_w_40px', 'small']
				text:   match_text.clone()
				color:  if bar.active_match_index != none { 'default' } else { 'disabled' }
			}
		}
		if options.select_all {
			mode_children << button(bar, 'buffer-search-nav-button', .select_all_matches, 'select_all', 'Select All Matches', query_focus, false, false)
		}
		mode_children << Element{ kind: .horizontal, styles: ['pl_2', 'ml_2', 'border_l_1'], border: 'border_variant', children: matches_children }
	} else {
		mode_children << button(bar, 'buffer-search', .dismiss, 'close', 'Close Search Bar', search_focus, false, false)
	}
	mode_column := Element{ kind: .horizontal, styles: ['gap_1', 'min_w_64'], children: mode_children }
	mut search_children := []Element{}
	if options.find_in_results { search_children << alignment() }
	mut search_styles := ['w_full', 'gap_2']
	if !options.find_in_results && needs_collapse {
		search_styles << 'pl_0p5'
		search_children << collapse_controls.clone()
	}
	search_children << query_column
	search_children << mode_column
	mut outer_search_children := [Element{ kind: .horizontal, styles: search_styles, children: search_children }]
	if !narrow_mode && !options.find_in_results {
		mut close_styles := ['absolute', 'right_0']
		if needs_collapse { close_styles << ['pr_2', 'border_r_1'] }
		outer_search_children << Element{
			kind:     .horizontal
			styles:   close_styles
			border:   'border_variant'
			children: [
				button(bar, 'buffer-search', .dismiss, 'close', 'Close Search Bar', search_focus, false, false),
			]
		}
	}
	mut children := [Element{ kind: .horizontal, styles: ['relative'], children: outer_search_children }]
	mut errors := query_error_text(bar)
	for errors.len > 0 {
		message := errors.pop()
		children << Element{ kind: .label, text: message.clone(), color: 'error', styles: [
			'small',
			'mt_neg_1',
			'ml_2',
		] }
	}
	if show_replace {
		replacement_focus := bar.replacement_editor.handle.id
		mut replace_children := []Element{}
		if needs_collapse { replace_children << alignment() }
		replace_children << Element{
			kind:     .horizontal
			styles:   ['input_base_styles']
			border:   'border'
			width:    input_width
			children: [
				Element{ kind: .horizontal, styles: ['flex_1', 'py_1'], children: [Element{ kind: .input, editor_id: replacement_focus, owner: [bar.replacement_editor.handle.clone()] }] },
			]
		}
		replace_children << Element{
			kind:     .horizontal
			styles:   ['min_w_64', 'gap_1']
			children: [
				button(bar, 'buffer-search-replace-button', .replace_next, 'replace_next', 'Replace Next Match', replacement_focus, false, false),
				button(bar, 'buffer-search-replace-button', .replace_all, 'replace_all', 'Replace All Matches', replacement_focus, false, false),
			]
		}
		children << Element{ kind: .horizontal, styles: ['w_full', 'gap_2'], children: replace_children }
	}
	mut key_context := viewport.platform_key_context.clone()
	key_context << 'BufferSearchBar'
	if in_replace { key_context << 'in_replace' }
	mut actions := [Action.previous_history_query, .next_history_query, .dismiss, .select_next_match,
		.select_previous_match, .toggle_outline, .copy_path, .copy_relative_path]
	if options.replacement { actions << .toggle_replace }
	if show_replace { actions << [Action.replace_next, .replace_all] }
	if options.case { actions << .toggle_case_sensitive }
	if options.word { actions << .toggle_whole_word }
	if options.regex { actions << .toggle_regex }
	if options.selection { actions << .toggle_selection }
	return RenderModel{
		root:            Element{ kind: .vertical, id: 'buffer_search', styles: [
			'gap_2',
			'w_full',
		], children: children }
		key_context:     key_context
		capture_actions: [.tab, .backtab, .toggle_fold_all, .toggle_soft_wrap]
		actions:         actions
		track_scroll:    true
		narrow_mode:     narrow_mode
		match_text:      match_text
		find_in_results: options.find_in_results
	}
}

pub fn activate_element(mut bar BufferSearchBar, element &Element) bool {
	if element.disabled { return false }
	if element.target.len == 0 { return false }
	weak := element.target[0].clone()
	if weak.id != bar.identity.id || !weak.is_alive() { return false }
	action := element.action or { return false }
	if option := element.select_option {
		focus(mut bar, element.focus_handle)
		toggle_search_option(mut bar, option)
	} else {
		dispatch_action(mut bar, action, &Deploy{})
	}
	return true
}

fn query_error_text(bar &BufferSearchBar) []string {
	if text := bar.query_error { return [text.clone()] }
	return []string{}
}
