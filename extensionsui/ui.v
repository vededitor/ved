// SPDX-License-Identifier: GPL-3.0-or-later
module extensionsui

import sync.arc

pub fn (page &ExtensionsPage) render_extensions(start int, end int) []ExtensionCard {
	mut result := []ExtensionCard{}
	for index in start .. end {
		if index < 0 || index >= page.displayed_extensions.len { continue }
		card := page.render_extension(page.displayed_extensions[index]) or { continue }
		result << card
	}
	return result
}

pub fn (page &ExtensionsPage) render_extension(row DisplayedExtension) ?ExtensionCard {
	mut remote_index := row.index
	if row.installed {
		if index := row.remote_index {
			remote_index = index
		} else {
			if row.index < 0 || row.index >= page.installed_search_results.len { return none }
			extension := &page.installed_search_results[row.index]
			manifest := extension.manifest.get()
			mut icon := ?string(none)
			if repository := manifest.repository { icon = page.get_repository_icon(&repository) }
			return ExtensionCard{
				kind:            if extension.dev { .dev } else { .installed }
				manifests:       [extension.manifest.clone()]
				repository_icon: icon
				store:           [page.store.clone()]
			}
		}
	}
	if remote_index < 0 || remote_index >= page.remote_extensions.len { return none }
	extension := &page.remote_extensions[remote_index]
	return ExtensionCard{
		kind:            .remote
		metadata:        [extension.clone()]
		store:           [page.store.clone()]
		repository_icon: page.get_repository_icon(&extension.repository)
		context_openers: [RemoteContextOpener{ runtime: page.runtime.clone(), page: page.identity.downgrade() }]
	}
}

pub fn render_remote_extension_context_menu(runtime &arc.Arc[Runtime], page &arc.Arc[Entity], extension_id string, authors string) UiNode {
	version := UiCallback{ runtime: runtime.clone(), owner: [page.downgrade()], action: PageAction{ kind: .version, text: extension_id.clone() } }
	copy_id := UiCallback{ kind: .clipboard, runtime: runtime.clone(), text: extension_id }
	copy_author := UiCallback{ kind: .clipboard, runtime: runtime.clone(), text: authors }
	return UiNode{
		kind:     .column
		children: [
			UiNode{ kind: .button, text: 'Install Another Version...', callbacks: [version] },
			UiNode{ kind: .button, text: 'Copy Extension ID', callbacks: [copy_id] },
			UiNode{ kind: .button, text: 'Copy Author Info', callbacks: [copy_author] },
		]
	}
}

pub fn (page &ExtensionsPage) render_search() UiNode {
	mut children := [UiNode{ kind: .icon, icon: 'MagnifyingGlass', color: .muted },
		UiNode{ kind: .div, style: UiStyle{ flags: [.flex_1] }, children: [page.render_text_input()] }]
	if page.fetch_state == .fetching {
		children << UiNode{ kind: .icon, icon: 'LoadCircle', color: .muted, icon_size: 'small', rotation_seconds: 2 }
	}
	return UiNode{
		kind:           .row
		key_context_os: page.runtime.get().api.platform_os()
		key_contexts:   ['BufferSearchBar']
		style:          UiStyle{
			flags:               [.flex_1, .rounded_md]
			height_spacing:      f32(8)
			min_width_px_to_rem: f32(384)
			pl:                  f32(1.5)
			pr:                  f32(2)
			gap:                 2
			border_width:        1
			border:              if page.query_contains_error { .error } else { .border }
		}
		children:       children
	}
}

pub fn (page &ExtensionsPage) retry_button() UiNode {
	return UiNode{
		kind:         .button
		id:           'retry-fetch-extensions'
		text:         'Retry'
		button_style: .outlined
		callbacks:    [page.callback(PageAction{ kind: .retry })]
	}
}

pub fn (page &ExtensionsPage) render_text_input() UiNode {
	defaults := page.runtime.get().api.text_input_defaults()
	style := TextInputStyle{
		color:          if page.runtime.get().api.query_read_only(page.query_editor.get().id) {
			.disabled
		} else {
			.text
		}
		font_family:    defaults.font_family.clone()
		font_features:  defaults.font_features.clone()
		font_fallbacks: defaults.font_fallbacks.clone()
		font_weight:    defaults.font_weight
		local_player:   defaults.local_player.clone()
	}
	drop_owned(defaults)
	return UiNode{ kind: .editor, text_styles: [style], entities: [page.query_editor.clone()] }
}

pub fn (page &ExtensionsPage) render_empty_state() UiNode {
	search := page.search_query()
	has_search := search != none
	drop_owned(search)
	fetch_relevant := page.filter != .installed
	failed := page.fetch_state == .failed && fetch_relevant
	loading := page.fetch_state == .fetching && fetch_relevant
	message := if loading {
		'Loading extensions…'
	} else if failed {
		'Failed to load extensions. Please check your connection and try again.'
	} else {
		match page.filter {
			.all {
				if has_search { 'No extensions that match your search.' } else { 'No extensions.' }
			}
			.installed {
				if has_search {
					'No installed extensions that match your search.'
				} else {
					'No installed extensions.'
				}
			}
			.not_installed {
				if has_search {
					'No not installed extensions that match your search.'
				} else {
					'No not installed extensions.'
				}
			}
		}
	}
	mut row := []UiNode{}
	if loading {
		row << UiNode{ kind: .icon, icon: 'LoadCircle', color: .accent, icon_size: 'small', rotation_seconds: 3 }
	}
	if failed { row << UiNode{ kind: .icon, icon: 'Warning', color: .warning, icon_size: 'small' } }
	row << UiNode{ kind: .label, text: message }
	mut children := [UiNode{ kind: .row, style: UiStyle{ gap: 1.5 }, children: row }]
	if failed { children << page.retry_button() }
	return UiNode{ kind: .column, style: UiStyle{ flags: [.size_full, .items_center, .justify_center], gap: 3 }, children: children }
}

pub fn (page &ExtensionsPage) render_feature_upsell_banner(label &string, docs_url &string, vim bool) UiNode {
	docs := UiNode{
		kind:        .button
		id:          'open_docs'
		text:        'View Documentation'
		icon:        'ArrowUpRight'
		icon_size:   'small'
		icon_at_end: true
		callbacks:   [UiCallback{ kind: .docs, runtime: page.runtime.clone(), text: docs_url.clone() }]
	}
	mut actions := []UiNode{}
	if vim {
		actions << UiNode{
			kind:     .row
			style:    UiStyle{ gap: 1 }
			children: [docs, UiNode{ kind: .divider, color: .border, text: 'vertical' }, UiNode{
				kind:     .row
				style:    UiStyle{ pl: f32(1), gap: 1 }
				children: [
					UiNode{ kind: .label, text: 'Enable Vim mode' },
					UiNode{
						kind:      .switch_
						id:        'enable-vim'
						toggle:    if page.runtime.get().api.vim_enabled() {
							.selected
						} else {
							.unselected
						}
						callbacks: [page.callback(PageAction{ kind: .vim })]
					},
				]
			}]
		}
	} else {
		actions << docs
	}
	mut content := [UiNode{ kind: .label, text: label.clone(), style: UiStyle{ mt: f32(0.5) } }]
	content << actions[0].clone()
	drop_owned(actions)
	return UiNode{ kind: .div, style: UiStyle{ pt: f32(4), px: f32(4) }, children: [UiNode{ kind: .banner, severity: .success, children: content }] }
}

pub fn (page &ExtensionsPage) render_feature_upsells() UiNode {
	mut children := []UiNode{}
	for feature in page.upsells {
		spec := feature.banner()
		children << page.render_feature_upsell_banner(&spec.label, &spec.docs_url, spec.vim)
	}
	return UiNode{ kind: .column, children: children }
}

pub fn (page &ExtensionsPage) render() UiNode {
	install := UiNode{
		kind:         .button
		id:           'install-dev-extension'
		text:         'Install Dev Extension'
		button_style: .outlined
		button_size:  'medium'
		callbacks:    [UiCallback{ kind: .install, runtime: page.runtime.clone() }]
	}
	mut filter_buttons := []UiNode{}
	for index, label in ['All', 'Installed', 'Not Installed'] {
		filter := [ExtensionFilter.all, .installed, .not_installed][index]
		filter_buttons << UiNode{ kind: .toggle_button, text: label.clone(), callbacks: [page.callback(PageAction{ kind: .filter, filter: filter })] }
	}
	header := UiNode{
		kind:     .column
		style:    UiStyle{ gap: 4, pt: f32(4), px: f32(4), background: .editor_background }
		children: [
			UiNode{
				kind:     .row
				style:    UiStyle{ flags: [.width_full, .justify_between], gap: 1.5 }
				children: [
					UiNode{ kind: .headline, text: 'Extensions', label_size: 'large' },
					install,
				]
			},
			UiNode{
				kind:     .row
				style:    UiStyle{ flags: [.width_full, .flex_wrap], gap: 2 }
				children: [page.render_search(), UiNode{
					kind:     .div
					children: [UiNode{
						kind:           .toggle_group
						id:             'filter-buttons'
						button_style:   .outlined
						style:          UiStyle{ height_px_to_rem: f32(30) }
						label_size:     'default'
						auto_width:     true
						selected_index: match page.filter {
							.all { 0 }
							.installed { 1 }
							.not_installed { 2 }
						}
						children:       filter_buttons
					}]
				}]
			},
		]
	}
	mut categories := [UiNode{
		kind:         .button
		id:           'filter-all-categories'
		text:         'All'
		selected:     page.provides_filter == none
		button_style: if page.provides_filter == none { .filled } else { .subtle }
		callbacks:    [page.callback(PageAction{ kind: .provides })]
	}]
	provides_values := page.runtime.get().api.provides_values()
	for provides in provides_values {
		if provides in [.agent_servers, .grammars, .indexed_docs_providers, .slash_commands] {
			continue
		}
		label := page.runtime.get().api.category_label(provides)
		selected := if active := page.provides_filter { active == provides } else { false }
		categories << UiNode{
			kind:         .button
			id:           'filter-category-${label}'
			text:         label
			selected:     selected
			button_style: if selected { .filled } else { .subtle }
			callbacks:    [page.callback(PageAction{ kind: .provides, provides: provides })]
		}
	}
	drop_owned(provides_values)
	category_row := UiNode{ kind: .row, id: 'filter-row', style: UiStyle{ flags: [.overflow_x_scroll], gap: 2, py: f32(2.5), px: f32(4), border_bottom_width: 1, border: .border_variant }, children: categories }
	mut body := []UiNode{}
	if page.displayed_extensions.len == 0 {
		body << page.render_empty_state()
	} else {
		if page.fetch_state == .failed && page.filter == .all {
			body << UiNode{
				kind:     .div
				style:    UiStyle{ pt: f32(4) }
				children: [UiNode{
					kind:     .banner
					severity: .warning
					children: [
						UiNode{ kind: .label, text: 'Failed to load extensions. Showing installed extensions only.', style: UiStyle{ mt: f32(0.5) } },
						page.retry_button(),
					]
				}]
			}
		}
		body << UiNode{
			kind:               .list
			id:                 'entries'
			list_count:         page.displayed_extensions.len
			style:              UiStyle{ flags: [.flex_grow_1], pb: f32(4) }
			entities:           [page.list.clone()]
			vertical_scrollbar: true
			processors:         [ListProcessor{ runtime: page.runtime.clone(), page: page.identity.downgrade() }]
		}
	}
	return UiNode{
		kind:     .column
		style:    UiStyle{ flags: [.size_full], background: .editor_background }
		children: [header, category_row, page.render_feature_upsells(),
			UiNode{ kind: .column, style: UiStyle{ flags: [.size_full, .overflow_y_hidden], px: f32(4) }, children: body }]
	}
}
