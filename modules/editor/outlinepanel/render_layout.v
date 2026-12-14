// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

pub fn find_active_indent_guide_ix(panel &OutlinePanel, candidates []IndentGuideLayout) ?int {
	if panel.selection.kind != .valid { return none }
	mut target_index := panel.selection.index
	if target_index < 0 || target_index >= panel.cached_entries.len { return none }
	mut target_depth := panel.cached_entries[target_index].depth
	if target_index + 1 < panel.cached_entries.len && panel.cached_entries[target_index + 1].depth > target_depth {
		target_index++
		target_depth = panel.cached_entries[target_index].depth
	}
	target_depth = if target_depth > 0 { target_depth - 1 } else { 0 }
	for i, guide in candidates {
		if guide.offset.y <= target_index && target_index < guide.offset.y + guide.length && guide.offset.x == target_depth {
			return i
		}
	}
	return none
}

// Called by the native indent-guide decorator for the exact requested range.
// Rust slice::get returns None for an invalid whole range; it does not clamp it.
pub fn (panel &OutlinePanel) compute_indents(start int, end int) []int {
	if start < 0 || end < start || end > panel.cached_entries.len { return []int{} }
	mut depths := []int{cap: end - start}
	for index in start .. end { depths << panel.cached_entries[index].depth }
	return depths
}

pub fn (panel &OutlinePanel) render_indent_guides(layouts []IndentGuideLayout, indent_size f32, item_height f32, left_offset f32) []RenderedIndentGuide {
	active := find_active_indent_guide_ix(panel, layouts.clone())
	mut guides := []RenderedIndentGuide{cap: layouts.len}
	for index, layout in layouts {
		guides << RenderedIndentGuide{
			bounds:    UiBounds{ origin: UiPoint{ x: f32(layout.offset.x) * indent_size + left_offset, y: f32(layout.offset.y) * item_height }, width: 1, height: f32(layout.length) * item_height }
			layout:    layout
			is_active: (active or { -1 }) == index
		}
	}
	return guides
}

// The native list invokes this translated processor using the snapshot captured
// in the uniform-list node. It must not substitute a later active editor's text.
pub fn (mut panel OutlinePanel) render_list_range(start int, end int, snapshot ?MultiBufferSnapshot, mut window Window, mut cx OutlineContext) []UiNode {
	capture := UiListSnapshotCapture{ snapshot: snapshot }
	panel.rendered_entries_len = end - start
	if start < 0 || end < start || end > panel.cached_entries.len { return []UiNode{} }
	entries := (&panel).cached_entries[start..end].clone()
	mut nodes := []UiNode{cap: entries.len}
	for cached in entries {
		entry := &cached.entry
		match entry.kind {
			.fs {
				nodes << panel.render_entry(&entry.fs, cached.depth, cached.string_match, mut window, mut cx)
			}
			.folded_dirs {
				nodes << panel.render_folded_dirs(&entry.folded, cached.depth, cached.string_match, mut window, mut cx)
			}
			.outline {
				if entry.outline.kind == .excerpt {
					if node := panel.render_excerpt(&entry.outline.excerpt, cached.depth, mut window, mut cx) {
						nodes << node
					}
				} else {
					nodes << panel.render_outline(&entry.outline.outline, cached.depth, cached.string_match, mut window, mut cx)
				}
			}
			.search {
				if node := panel.render_search_match(capture.value(), entry.search.match_range, entry.search.render_data_id, entry.search.kind, cached.depth, cached.string_match, mut window, mut cx) {
					nodes << node
				}
			}
		}
	}
	return nodes
}

pub fn (mut panel OutlinePanel) render_main_contents(query ?string, show_indent_guides bool, indent_size f64, mut window Window, mut cx OutlineContext) UiNode {
	mut contents := UiNode{}
	if panel.cached_entries.len == 0 {
		header := if query != none { 'No matches for query' } else { 'No outlines available' }
		mut children := [ui_parent(.h_flex, [ui_label(header, UiColor{})])]
		children[0].styles['justify'] = 'center'
		if text := query {
			mut query_label := ui_parent(.h_flex, [ui_label(text, UiColor{})])
			query_label.styles = {
				'padding_x':          '0.5'
				'justify':            'center'
				'background':         'theme.element_selected'
				'background_opacity': '0.2'
			}
			children << query_label
		}
		action := match panel.position(&window, &cx) {
			.left { 'ToggleLeftDock' }
			.bottom { 'ToggleBottomDock' }
			.right { 'ToggleRightDock' }
		}
		mut shortcut := ui_parent(.h_flex, [
			ui_label('Toggle Panel With', UiColor{ name: 'Muted' }),
			UiNode{
				kind: .key_binding
				data: {
					'action': action
				}
			},
		])
		shortcut.styles = {
			'gap':     '1'
			'justify': 'center'
		}
		children << shortcut
		contents = ui_parent(.v_flex, children)
		contents.id = 'empty-outline-state'
		contents.styles = {
			'gap':     '0.5'
			'flex':    '1'
			'justify': 'center'
			'size':    'full'
		}
	} else {
		mut snapshot := ?MultiBufferSnapshot(none)
		if panel.mode.kind == .search {
			if editor_id := panel.active_editor() {
				if editor := cx.editor(editor_id) { snapshot = editor.buffer.clone() }
			}
		}
		mut list := UiNode{
			kind:          .uniform_list
			id:            'entries'
			list_snapshot: snapshot
			styles:        {
				'size':                       'full'
				'flex_shrink':                '1'
				'sizing_behavior':            'infer'
				'horizontal_sizing_behavior': 'unconstrained'
			}
			data:          {
				'items_len':       panel.cached_entries.len.str()
				'processor':       'render_list_range'
				'width_from_item': (panel.max_width_item_index or { -1 }).str()
				'scroll_handle':   panel.scroll_handle.id.str()
			}
		}
		if show_indent_guides {
			list.data['indent_size_px'] = indent_size.str()
			list.data['indent_colors'] = 'panel'
			list.data['compute_indents'] = 'compute_indents'
			list.data['render_indents'] = 'render_indent_guides'
			list.data['indent_left_offset'] = 'LIST_ITEM_INDENT_GUIDE_LEFT_OFFSET'
		}
		contents = ui_parent(.v_flex, [list])
		contents.styles = {
			'flex_shrink': '1'
			'size':        'full'
		}
		contents.data = {
			'scrollbars':        'OutlinePanelSettingsScrollbarProxy'
			'scroll_handle':     panel.scroll_handle.id.str()
			'track_along_axis':  'horizontal'
			'track_along_color': 'theme.panel_background'
			'tracked_entity':    panel.id.str()
		}
	}
	if menu := (&panel).context_menu {
		mut anchor := ui_parent(.anchored, [UiNode{ kind: .entity, entity_id: menu.menu_id }])
		anchor.position = menu.position
		anchor.data = {
			'anchor': 'top_left'
		}
		mut deferred := ui_parent(.deferred, [anchor])
		deferred.data['priority'] = '1'
		contents.children << deferred
	}
	mut parent := ui_parent(.v_flex, [contents])
	parent.styles = {
		'width':    'full'
		'flex':     '1'
		'overflow': 'hidden'
	}
	return parent
}

fn footer_button(id string, icon string, tooltip string, callback UiCallbackKind, action string, focus u64) UiNode {
	mut node := UiNode{
		kind:      .icon_button
		id:        id
		styles:    {
			'shape': 'square'
		}
		data:      {
			'icon':    icon
			'tooltip': tooltip
		}
		callbacks: [UiCallback{ kind: callback }]
	}
	if action.len > 0 {
		node.data['tooltip_kind'] = 'for_action_title_in'
		node.data['action'] = action
		node.data['focus_handle'] = focus.str()
	} else {
		node.data['tooltip_kind'] = 'text'
	}
	return node
}

pub fn (mut panel OutlinePanel) render_filter_footer(pinned bool, mut cx OutlineContext) UiNode {
	has_query := panel.query(&cx) != none
	show_symbols := panel.multi_buffer_active(&cx)
	hide_symbols := panel.hide_symbols_active(&cx)
	mut field := ui_parent(.h_flex, [
		UiNode{
			kind:   .icon
			data:   {
				'name': 'MagnifyingGlass'
			}
			styles: {
				'size': 'small'
			}
			color:  UiColor{ name: 'Muted' }
		},
		UiNode{ kind: .entity, entity_id: panel.filter_editor },
	])
	field.styles = {
		'width': 'full'
		'gap':   '1.5'
	}
	mut buttons := []UiNode{}
	if has_query {
		buttons << footer_button('clear_filter', 'Close', 'Clear Filter', .clear_filter, '', 0)
	}
	if show_symbols {
		buttons << footer_button('toggle_symbols', if hide_symbols {
			'FileCodeOff'
		} else {
			'FileCode'
		}, if hide_symbols { 'Show Symbols' } else { 'Hide Symbols' }, .toggle_symbols, 'ToggleSymbols', panel.focus_handle)
	}
	buttons << footer_button(if pinned { 'unpin_button' } else { 'pin_button' }, if pinned {
		'Unpin'
	} else {
		'Pin'
	}, if pinned { 'Unpin Outline' } else { 'Pin Active Outline' }, .toggle_active_editor_pin, 'ToggleActiveEditorPin', panel.focus_handle)
	mut footer := ui_parent(.h_flex, [field, ui_parent(.h_flex, buttons)])
	footer.styles = {
		'padding':       '2'
		'height':        'tab_container_height'
		'justify':       'between'
		'border_bottom': '1'
		'border_color':  'theme.border'
	}
	return footer
}

pub fn (mut panel OutlinePanel) render(mut window Window, mut cx OutlineContext) UiNode {
	is_local := cx.project.is_local
	is_via_ssh := cx.project.is_via_remote_server
	query := panel.query(&cx)
	pinned := panel.pinned
	indent_size := cx.settings.indent_size
	show_indent_guides := cx.settings.indent_guides.show == .always
	search_query := if panel.mode.kind == .search {
		?string(panel.mode.search.query.clone())
	} else {
		?string(none)
	}
	key_context := panel.dispatch_context(mut window, mut cx)
	focus := panel.focus_handle
	mut actions := ['OpenSelectedEntry', 'Cancel', 'ScrollUp', 'ScrollDown', 'SelectNext',
		'ScrollCursorCenter', 'ScrollCursorTop', 'ScrollCursorBottom', 'SelectPrevious', 'SelectFirst',
		'SelectLast', 'SelectParent', 'ExpandSelectedEntry', 'CollapseSelectedEntry', 'ExpandAllEntries',
		'CollapseAllEntries', 'CopyPath', 'CopyRelativePath', 'ToggleActiveEditorPin', 'ToggleSymbols',
		'UnfoldDirectory', 'FoldDirectory', 'OpenExcerpts', 'OpenExcerptsSplit']
	if is_local { actions << 'RevealInFileManager' }
	if is_local || is_via_ssh { actions << 'OpenInTerminal' }
	footer := panel.render_filter_footer(pinned, mut cx)
	mut ready := footer.ready
	mut children := [footer]
	if text := search_query {
		mut searching := ui_parent(.h_flex, [
			ui_label('Searching:', UiColor{ name: 'Muted' }),
			ui_label(text, UiColor{}),
		])
		searching.styles = {
			'padding_y':     '1.5'
			'padding_x':     '2'
			'height':        'tab_container_height'
			'gap':           '0.5'
			'border_bottom': '1'
			'border_color':  'theme.border_variant'
		}
		children << searching
	}
	main_contents := panel.render_main_contents(query, show_indent_guides, indent_size, mut window, mut cx)
	ready = ready && main_contents.ready
	children << main_contents
	return UiNode{
		kind:        .v_flex
		id:          'outline-panel'
		styles:      {
			'size':     'full'
			'overflow': 'hidden'
			'position': 'relative'
		}
		key_context: key_context
		actions:     actions
		callbacks:   [UiCallback{ kind: .root_context_menu, event: 'right_mouse_down' }]
		data:        {
			'focus_handle': focus.str()
		}
		children:    children
		ready:       ready
	}
}
