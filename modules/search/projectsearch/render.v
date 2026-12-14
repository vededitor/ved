// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

import modules.search.search as controls

pub fn render_landing_action_button(id string, label string, icon string, action Action, focus_id u64, view ProjectSearchView) Element {
	return Element{
		id:       id
		kind:     'button'
		label:    label
		icon:     icon
		styles:   ['icon.small', 'key_binding.in_focus']
		focus_id: focus_id
		callback: Callback{ weak_target: view.id, action: action, focus_id: focus_id }
	}
}

pub fn (view ProjectSearchView) render(cx &SearchContext) Element {
	state := cx.view(view.id) or { return Element{ kind: 'div' } }
	root_action := Callback{ weak_target: view.id, action: .open_text_finder }
	if view.has_matches(cx) {
		return Element{
			kind:        'div'
			key_context: ['ProjectSearchView']
			styles:      ['flex_1', 'size_full']
			focus_id:    view.id
			actions:     [root_action]
			children:    [Element{ kind: 'editor', editor_id: state.results_editor }]
		}
	}
	model := cx.model(state.model_id) or { return Element{ kind: 'div' } }
	mut heading := 'Search All Files'
	if model.search_state.kind == .running {
		if model.search_state.no_results_so_far() {
			heading = 'No Results'
		} else if model.search_state.activity == .waiting_for_scan {
			heading = 'Loading project…'
		} else {
			heading = 'Searching…'
		}
	} else if model.search_state.kind == .completed && model.search_state.no_results_so_far() {
		heading = 'No Results'
	}
	mut page_children := [Element{ kind: 'div', styles: ['justify_center'], children: [Element{ kind: 'label', label: heading, styles: ['large'] }] }]
	if model.search_state.kind == .idle {
		page_children << Element{ kind: 'div', children: [view.landing_text_minor(cx)] }
	} else if model.search_state.no_results_so_far() {
		page_children << Element{ kind: 'div', children: [Element{ kind: 'label', label: 'No results found in this project for the provided query', styles: ['small'] }] }
	}
	return Element{
		kind:        'h_flex'
		key_context: ['ProjectSearchView']
		focus_id:    view.id
		actions:     [root_action]
		color:       'editor_background'
		styles:      ['size_full', 'items_center', 'justify_center', 'overflow_hidden']
		children:    [Element{
			id:       'project-search-landing-page'
			kind:     'v_flex'
			styles:   ['overflow_y_scroll', 'gap_1']
			children: page_children
		}]
	}
}

pub fn (view ProjectSearchView) landing_text_minor(cx &SearchContext) Element {
	label := if cx.settings.search_on_type {
		'Start typing to search. For more options:'
	} else {
		'Hit enter to search. For more options:'
	}
	return Element{
		kind:     'v_flex'
		styles:   ['gap_1']
		children: [
			Element{ kind: 'label', label: label, color: 'muted', styles: ['mb_2'] },
			render_landing_action_button('filter-paths', 'Include/exclude specific paths', 'filter', .toggle_filters, view.id, view),
			render_landing_action_button('find-replace', 'Find and replace', 'replace', .toggle_replace, view.id, view),
			render_landing_action_button('regex', 'Match with regex', 'regex', .toggle_regex, view.id, view),
			render_landing_action_button('match-case', 'Match case', 'case_sensitive', .toggle_case_sensitive, view.id, view),
			render_landing_action_button('match-whole-words', 'Match whole words', 'whole_word', .toggle_whole_word, view.id, view),
		]
	}
}

fn bar_callback(bar ProjectSearchBar, action Action, focus_id u64) Callback {
	return Callback{ weak_target: bar.id, bar: true, action: action, focus_id: focus_id }
}

fn local_button(bar ProjectSearchBar, id string, icon string, label string, action Action, focus_id u64, disabled bool, toggled bool) Element {
	return Element{
		id:       id
		kind:     'icon_button'
		icon:     icon
		tooltip:  label
		focus_id: focus_id
		styles:   ['square', 'key_binding.in_focus']
		disabled: disabled
		toggled:  toggled
		callback: bar_callback(bar, action, focus_id)
	}
}

fn option_button(bar ProjectSearchBar, option SearchOptions, options SearchOptions, focus_id u64) Element {
	kind := if option == .whole_word {
		controls.SearchOption.whole_word
	} else if option == .regex {
		controls.SearchOption.regex
	} else if option == .include_ignored {
		controls.SearchOption.include_ignored
	} else {
		controls.SearchOption.case_sensitive
	}
	control := kind.as_button(u8(options), .project, focus_id)
	action := match control.action {
		.toggle_whole_word { Action.toggle_whole_word }
		.toggle_regex { Action.toggle_regex }
		.toggle_include_ignored { Action.toggle_include_ignored }
		else { Action.toggle_case_sensitive }
	}
	mut result := local_button(bar, control.id(), control.icon.clone(), control.label.clone(), action, control.focus, false, control.toggled)
	result.callback = bar_callback(bar, action, 0)
	return result
}

fn input_node(editor_id u64, color string, cx &SearchContext) Element {
	editor := cx.editor(editor_id) or { return Element{ kind: 'text_input', editor_id: editor_id, color: color } }
	return Element{ kind: 'text_input', editor_id: editor_id, label: editor.text.clone(), tooltip: editor.placeholder.clone(), color: color }
}

fn panel_element(view ProjectSearchView, panel InputPanel, width f32, cx &SearchContext) Element {
	return Element{
		kind:   'input_panel'
		color:  view.border_color_for(panel, cx)
		width:  if panel in [.query, .replacement] { width } else { 0 }
		styles: if panel in [.query, .replacement] {
			['input_base_styles', 'fixed_width']
		} else {
			['input_base_styles', 'flex_grow_1']
		}
	}
}

pub fn (bar ProjectSearchBar) render(cx &SearchContext) !Element {
	view := bar.active_view(cx) or { return Element{ kind: 'div' } }
	state := cx.view(view.id) or { return Element{ kind: 'div' } }
	model := cx.model(state.model_id) or { return Element{ kind: 'div' } }
	results_editor := cx.editor(state.results_editor) or { return Element{ kind: 'div' } }
	input_width := cx.host.input_width(cx.viewport_width)!
	limit_reached := model.search_state.limit_reached()
	pending := model.pending_search != none
	mut color_override := ''
	if query := model.active_query {
		if previous := model.last_search_query_text {
			if query.text == previous && model.search_state.no_results_so_far() && model.match_ranges.len == 0 {
				color_override = 'error'
			}
		}
	}
	mut match_text := '0/0'
	if index := state.active_match_index {
		quantity := model.match_ranges.len
		if quantity > 0 {
			assert quantity >= index + 1
			match_text = '${index + 1}/${quantity}' + if limit_reached { '+' } else { '' }
		}
	}
	mut query_column := panel_element(view, .query, input_width, cx)
	query_column.actions = [bar_callback(bar, .confirm, 0),
		bar_callback(bar, .previous_history_query, 0), bar_callback(bar, .next_history_query, 0)]
	query_column.children = [
		Element{ kind: 'div', styles: ['flex_1', 'py_1'], children: [input_node(state.query_editor, color_override, cx)] },
		Element{
			kind:     'h_flex'
			styles:   ['gap_1']
			children: [
				option_button(bar, .case_sensitive, state.search_options, view.id),
				option_button(bar, .whole_word, state.search_options, view.id),
				option_button(bar, .regex, state.search_options, view.id),
			]
		},
	]
	mut counter_children := [Element{
		kind:   'label'
		label:  match_text
		styles: ['small']
		color:  if state.active_match_index != none { 'disabled' } else { '' }
	}]
	if pending {
		counter_children << Element{
			kind:     'icon'
			icon:     'arrow_circle'
			color:    'accent'
			spinning: true
			styles:   [
				'small',
				'rotate_2_seconds',
			]
		}
	}
	counter := Element{
		id:       'matches'
		kind:     'div'
		styles:   ['ml_2', 'min_width_40px']
		tooltip:  if limit_reached {
			'Search Limits Reached\nTry narrowing your search'
		} else {
			''
		}
		children: [Element{ kind: 'h_flex', styles: ['gap_1p5'], children: counter_children }]
	}
	matches_column := Element{
		kind:     'h_flex'
		color:    'border_variant'
		styles:   ['ml_1', 'pl_1p5', 'border_l_1']
		children: [
			local_button(bar, 'project-search-nav-button', 'chevron_left', 'Select Previous Match', .select_previous_match, state.query_editor, state.active_match_index == none, false),
			local_button(bar, 'project-search-nav-button', 'chevron_right', 'Select Next Match', .select_next_match, state.query_editor, state.active_match_index == none, false),
			counter,
		]
	}
	mode_column := Element{
		kind:     'h_flex'
		styles:   ['gap_1', 'min_w_64']
		children: [
			local_button(bar, 'project-search-filter-button', 'filter', 'Toggle Filters', .toggle_filters, view.id, false, state.filters_enabled),
			local_button(bar, 'project-search', 'replace', 'Toggle Replace', .toggle_replace, view.id, false, state.replace_enabled),
			matches_column,
		]
	}
	expand := local_button(bar, 'project-search-collapse-expand',
		if results_editor.folded { 'chevron_up_down' } else { 'chevron_down_up' },
		if results_editor.folded {
			'Expand All Search Results'
		} else {
			'Collapse All Search Results'
		},
		.toggle_all_search_results, state.query_editor, false, false)
	mut children := [Element{
		kind:     'h_flex'
		styles:   ['pl_0p5', 'w_full', 'gap_2']
		children: [expand, query_column, mode_column]
	}]
	if error := state.panels_with_errors[InputPanel.query] {
		children << Element{
			kind:   'label'
			label:  error.clone()
			color:  'error'
			styles: [
				'small',
				'mt_neg_1',
				'ml_2',
			]
		}
	}
	if state.replace_enabled {
		mut replacement := panel_element(view, .replacement, input_width, cx)
		replacement.children = [Element{ kind: 'div', styles: ['flex_1', 'py_1'], children: [input_node(state.replacement_editor, '', cx)] }]
		children << Element{
			kind:     'h_flex'
			styles:   ['w_full', 'gap_2']
			children: [
				Element{ kind: 'alignment_element' },
				replacement,
				Element{
					kind:     'h_flex'
					styles:   ['min_w_64', 'gap_1']
					children: [
						local_button(bar, 'project-search-replace-button', 'replace_next', 'Replace Next Match', .replace_next, state.replacement_editor, pending, false),
						local_button(bar, 'project-search-replace-button', 'replace_all', 'Replace All Matches', .replace_all, state.replacement_editor, false, false),
					]
				},
			]
		}
	}
	if state.filters_enabled {
		mut include := panel_element(view, .include, input_width, cx)
		include.actions = [bar_callback(bar, .previous_history_query, 0),
			bar_callback(bar, .next_history_query, 0)]
		include.children = [input_node(state.include_editor, '', cx)]
		mut exclude := panel_element(view, .exclude, input_width, cx)
		exclude.actions = [bar_callback(bar, .previous_history_query, 0),
			bar_callback(bar, .next_history_query, 0)]
		exclude.children = [input_node(state.exclude_editor, '', cx)]
		children << Element{
			kind:     'h_flex'
			styles:   ['w_full', 'gap_2']
			children: [
				Element{ kind: 'alignment_element' },
				Element{
					kind:     'h_flex'
					width:    input_width
					styles:   ['gap_2']
					children: [include, exclude]
				},
				Element{
					kind:     'h_flex'
					styles:   ['gap_1', 'min_w_64']
					children: [
						local_button(bar, 'project-search-opened-only', 'folder_search', 'Only Search Open Files', .toggle_opened_only, 0, false, bar.is_opened_only_enabled(cx)),
						option_button(bar, .include_ignored, state.search_options, view.id),
					]
				},
			]
		}
	}
	mut filter_error := ''
	if error := state.panels_with_errors[InputPanel.include] {
		filter_error = error.clone()
	} else if error := state.panels_with_errors[InputPanel.exclude] {
		filter_error = error.clone()
	}
	if filter_error != '' {
		children << Element{
			kind:   'label'
			label:  filter_error
			color:  'error'
			styles: [
				'small',
				'mt_neg_1',
				'ml_2',
			]
		}
	}
	mut contexts := ['ProjectSearchBar']
	if cx.focused_id == state.replacement_editor { contexts << 'in_replace' }
	mut actions := []Callback{}
	for action in [Action.toggle_focus, .toggle_filters, .tab, .backtab, .confirm, .toggle_replace,
		.toggle_whole_word, .toggle_case_sensitive, .replace_next, .replace_all, .select_next_match,
		.select_previous_match, .open_text_finder] {
		actions << bar_callback(bar, action, 0)
	}
	if state.filters_enabled { actions << bar_callback(bar, .toggle_include_ignored, 0) }
	return Element{
		kind:        'v_flex'
		styles:      ['gap_2', 'w_full', 'capture_tab', 'capture_backtab']
		key_context: contexts
		actions:     actions
		children:    children
	}
}

pub fn (mut cx SearchContext) activate_element(element &Element) bool {
	if element.disabled { return false }
	callback := element.callback or { return false }
	return cx.dispatch_callback(&callback)
}

pub fn (mut cx SearchContext) dispatch_callback(callback &Callback) bool {
	if !cx.alive(callback.weak_target) { return false }
	if callback.focus_id != 0 { cx.focus(callback.focus_id) }
	if callback.bar {
		return ProjectSearchBar{ id: callback.weak_target }.dispatch(callback.action, mut cx)
	}
	view := ProjectSearchView{ id: callback.weak_target }
	match callback.action {
		.open_text_finder { view.open_text_finder(mut cx) }
		.toggle_filters { view.toggle_filters_ui(mut cx) }
		.toggle_replace { view.toggle_replace(mut cx) }
		.toggle_regex { view.toggle_search_option_ui(.regex, mut cx) }
		.toggle_case_sensitive { view.toggle_search_option_ui(.case_sensitive, mut cx) }
		.toggle_whole_word { view.toggle_search_option_ui(.whole_word, mut cx) }
		else { return false }
	}
	return true
}

fn missing_input_width(_ f32) !f32 {
	return error('Native SearchInputWidth adapter is unavailable')
}
