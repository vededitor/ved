// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

pub struct TableSnapshot implements IClone {
pub:
	graph                     WeakEntity
	selected_entry_idx        ?int
	hovered_entry_idx         ?int
	context_menu_target_index ?int
	focus_id                  u64
	table_focus_id            u64
	row_height                f32
}

pub fn (snapshot &TableSnapshot) map_table_row(index int, cells []UiElement, mut cx Host) UiElement {
	selected := index_is(snapshot.selected_entry_idx, index)
	hovered := index_is(snapshot.hovered_entry_idx, index)
	target := index_is(snapshot.context_menu_target_index, index)
	focused := cx.focused_handle == snapshot.focus_id || cx.focused_handle == snapshot.table_focus_id
	mut row := UiElement{
		kind:     'table_row'
		index:    index
		styles:   {
			'height': '${snapshot.row_height}'
			'cursor': 'pointer'
		}
		children: cells.clone()
		bindings: [
			UiBinding{ event: 'hover', action: 'table_row_hover', weak: snapshot.graph, index: index },
			UiBinding{ event: 'click', action: 'table_row_click', weak: snapshot.graph, index: index, focus_id: snapshot.table_focus_id },
			UiBinding{ event: 'right_mouse_down', action: 'table_row_context_menu', weak: snapshot.graph, index: index },
		]
	}
	if selected || target {
		row.background = if focused { cx.element_selected } else { cx.element_hover }
	} else if hovered {
		row.background = cx.element_hover.opacity(0.6)
	}
	for id in [snapshot.focus_id, snapshot.table_focus_id] {
		if lease := cx.retain(id) { row.strong_dependencies << lease }
	}
	return row.clone()
}

pub fn (graph &GitGraph) render_table_range(table UiElement, start int, end int, mut cx Host) []UiElement {
	snapshot := table.table_snapshot or { return []UiElement{} }
	mut rows := []UiElement{}
	for offset, cells in graph.render_table_rows(start, end, mut cx) {
		rows << snapshot.map_table_row(start + offset, cells, mut cx)
	}
	return rows
}

// Rust: git_graph.rs:4407 Render for GitGraph::render
pub fn (mut graph GitGraph) render(mut cx Host) UiElement {
	// A branch change turns confirmed queries pending; refresh them on render.
	if graph.search_state.state.kind == .pending {
		query := graph.search_state.state.query.clone()
		graph.search_state.state = QueryState{ kind: .empty }
		graph.search(query, mut cx)
	}
	loading := graph.commit_count_and_loading_state(mut cx)
	mut failure := ?string(none)
	if repo := graph.get_repository(cx) {
		if data := cx.graph_snapshot(repo.id, graph.log_source, graph.log_order) {
			failure = data.error
		}
	}
	mut content := UiElement{}
	if loading.count == 0 {
		message := if error_text := failure {
			'Error loading: ${error_text}'
		} else if loading.loading {
			'Loading'
		} else {
			'No commits found'
		}
		content = UiElement{
			kind:     'h_flex'
			styles:   {
				'size':    'full'
				'gap':     '1'
				'justify': 'center'
			}
			children: [UiElement{
				kind:   'label'
				text:   message
				styles: {
					'color': 'muted'
					'size':  'large'
				}
			}]
		}
		if loading.loading && failure == none { content.children << graph.render_loading_spinner() }
	} else {
		// Refs and graph occupy independent columns, synchronized with table scroll.
		refs_visible := graph.is_refs_column_visible()
		graph_visible := graph.is_graph_column_visible()
		offset := graph.table_column_offset()
		mut table_filter := []bool{len: table_column_count}
		if offset + table_column_count <= graph.column_visibility.len {
			table_filter = graph.column_visibility[offset..offset + table_column_count].clone()
		}
		fractions := graph.preview_column_fractions()
		table_fraction := fractions[2] + fractions[3] + fractions[4] + fractions[5]
		collapsed := table_fraction <= f32(1.1920928955078125e-7)
		table_widths := graph.table_column_width_config()
		names := if graph.is_path_history() {
			['Description', 'Date', 'Author', 'Commit']
		} else {
			['Refs', 'Graph', 'Description', 'Date', 'Author', 'Commit']
		}
		mut header := UiElement{
			kind:      'table_header'
			entity_id: graph.column_widths_id
			styles:    {
				'resizable':       'true'
				'redistributable': 'true'
			}
		}
		raw := graph.column_widths.clone()
		mut total := f32(0)
		mut visible_total := f32(0)
		for ix, value in raw {
			total += value
			if graph.is_column_visible(ix) { visible_total += value }
		}
		scale := if visible_total > 0 { total / visible_total } else { f32(1) }
		if lease := cx.retain(graph.column_widths_id) { header.strong_dependencies << lease }
		for ix, name in names {
			width := if graph.is_column_visible(ix) { raw[ix] * scale } else { raw[ix] }
			header.children << UiElement{
				kind:   'label'
				text:   name.clone()
				styles: {
					'color':    'muted'
					'truncate': if ix < 2 && !graph.is_path_history() { 'true' } else { 'false' }
					'hidden':   '${!graph.is_column_visible(ix)}'
					'fraction': '${width}'
				}
			}
		}
		graph_canvas := UiElement{
			kind:     'div'
			id:       'graph-canvas'
			styles:   {
				'size':     'full'
				'overflow': 'hidden'
			}
			children: [UiElement{
				kind:     'div'
				styles:   {
					'size': 'full'
				}
				children: [graph.render_graph_canvas(cx)]
			}]
		}
		snapshot := TableSnapshot{
			graph:                     WeakEntity{ id: graph.id, kind: .graph }
			selected_entry_idx:        graph.selected_entry_idx
			hovered_entry_idx:         graph.hovered_entry_idx
			context_menu_target_index: graph.context_menu_target_index()
			focus_id:                  graph.focus_id
			table_focus_id:            graph.table_interaction_state.focus_id
			row_height:                row_height(cx)
		}
		mut table := UiElement{
			kind:           'table_uniform_list'
			id:             'git-graph-commits'
			index:          loading.count
			entity_id:      graph.table_interaction_state.id
			table_snapshot: snapshot
			styles:         {
				'columns':         '4'
				'row_borders':     'false'
				'row_hover':       'false'
				'width_fractions': '${table_widths}'
				'column_filter':   '${table_filter}'
				'render_callback': 'GitGraph.render_table_range'
			}
		}
		for id in [graph.table_interaction_state.id, graph.focus_id,
			graph.table_interaction_state.focus_id] {
			if lease := cx.retain(id) { table.strong_dependencies << lease }
		}
		mut columns := UiElement{
			kind:   'h_flex'
			styles: {
				'size': 'full'
			}
		}
		if refs_visible {
			mut refs := graph.with_graph_row_interactions(UiElement{
				kind:     'div'
				id:       'refs-column'
				styles:   {
					'position':       'relative'
					'width_fraction': '${fractions[0]}'
					'height':         'full'
					'min_width':      '0'
					'overflow':       'hidden'
				}
				children: [graph.render_graph_ref_labels(cx)]
			})
			columns.children << refs
		}
		if graph_visible {
			mut column := graph.with_graph_row_interactions(UiElement{
				kind:     'div'
				id:       'graph-column'
				styles:   {
					'position':  'relative'
					'height':    'full'
					'min_width': '0'
					'overflow':  'hidden'
				}
				children: [graph_canvas]
			})
			if collapsed {
				column.styles['width'] = '${graph.graph_canvas_content_width()}'
			} else {
				column.styles['width_fraction'] = '${fractions[1]}'
			}
			columns.children << column
		}
		mut table_wrapper := UiElement{
			kind:     'div'
			styles:   {
				'tab_index': '2'
				'tab_group': 'true'
				'tab_stop':  'false'
				'height':    'full'
				'min_width': '0'
			}
			children: [table]
		}
		if collapsed {
			table_wrapper.styles['flex'] = '1'
		} else {
			table_wrapper.styles['width_fraction'] = '${table_fraction}'
		}
		columns.children << table_wrapper
		mut body := UiElement{
			kind:      'redistributable_columns'
			entity_id: graph.column_widths_id
			styles:    {
				'position':       'relative'
				'flex':           '1'
				'width':          'full'
				'overflow':       'hidden'
				'hidden_columns': '${graph.column_visibility}'
			}
			children:  [columns, UiElement{
				kind:      'redistributable_columns_resize_handles'
				entity_id: graph.column_widths_id
				styles:    {
					'hidden_columns': '${graph.column_visibility}'
				}
			}]
		}
		if lease := cx.retain(graph.column_widths_id) { body.strong_dependencies << lease }
		left := UiElement{
			kind:     'v_flex'
			styles:   {
				'flex':      '1'
				'min_width': '0'
				'size':      'full'
			}
			children: [
				UiElement{ kind: 'div', bindings: [graph.binding('right_mouse_down', 'header_context_menu')], children: [header] },
				body,
			]
		}
		content = UiElement{
			kind:     'h_flex'
			styles:   {
				'size': 'full'
			}
			children: [left]
			bindings: [
				graph.binding('drag_move:DraggedSplitHandle', 'split_drag_move'),
				graph.binding('drop:DraggedSplitHandle', 'split_drop'),
			]
		}
		// The drop target ends the drag; dragging has already applied its ratio.
		if graph.selected_entry_idx != none {
			content.children << graph.render_commit_view_resize_handle(cx)
			content.children << graph.render_commit_detail_panel(mut cx)
		}
	}
	mut root := UiElement{
		kind:       'div'
		entity_id:  graph.focus_id
		background: cx.editor_background
		styles:     {
			'key_context': 'GitGraph'
			'track_focus': 'true'
			'size':        'full'
		}
	}
	if lease := cx.retain(graph.focus_id) { root.strong_dependencies << lease }
	for pair in [
		['OpenCommitView', 'open_selected_commit_view'],
		['CopyCommitSha', 'copy_selected_commit_sha'],
		['CopyCommitTag', 'copy_selected_commit_tag'],
		['Cancel', 'cancel'],
		['FocusSearch', 'focus_search'],
		['SelectFirst', 'select_first'],
		['SelectPrevious', 'select_previous'],
		['SelectNext', 'select_next'],
		['SelectLast', 'select_last'],
		['ScrollUp', 'scroll_up'],
		['ScrollDown', 'scroll_down'],
		['Confirm', 'confirm'],
		['ToggleChangedFilesView', 'toggle_changed_files_view'],
		['FocusNextTabStop', 'focus_next_tab_stop'],
		['FocusPreviousTabStop', 'focus_previous_tab_stop'],
		['SelectNextMatch', 'select_next_match'],
		['SelectPreviousMatch', 'select_previous_match'],
		['ToggleCaseSensitive', 'toggle_case_sensitive'],
		['buffer_search::Deploy', 'buffer_search_deploy'],
	] {
		root.bindings << graph.binding('action:' + pair[0], pair[1])
	}
	root.children << UiElement{
		kind:     'v_flex'
		styles:   {
			'size': 'full'
		}
		children: [graph.render_search_bar(mut cx), UiElement{
			kind:     'div'
			styles:   {
				'flex': '1'
			}
			children: [content]
		}]
	}
	if context := graph.context_menu {
		mut menu_frame := cx.clone_ui_retained(context.menu)
		menu_frame.entity_id = context.id
		if lease := cx.retain(context.id) { menu_frame.strong_dependencies << lease }
		root.children << UiElement{
			kind:     'deferred'
			styles:   {
				'priority': '1'
			}
			children: [UiElement{
				kind:     'anchored'
				bounds:   Bounds{ x: context.position.x, y: context.position.y }
				styles:   {
					'anchor': 'top_left'
				}
				children: [menu_frame]
			}]
		}
	}
	return root.clone()
}
