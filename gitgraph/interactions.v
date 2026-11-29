// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import math

// Rust: git_graph.rs:4087 GitGraph::row_at_position
pub fn (graph &GitGraph) row_at_position(position_y f32, cx &Host) ?int {
	bounds := if graph.is_graph_column_visible() {
		graph.graph_canvas_bounds or { return none }
	} else {
		graph.ref_labels_bounds or { return none }
	}
	scroll_offset := -graph.table_interaction_state.scroll_offset.y
	local_y := position_y - bounds.y
	if local_y >= 0 && local_y < bounds.height {
		absolute_y := local_y + scroll_offset
		// Rust's saturating float-to-usize conversion also maps negative rows to zero.
		row := imax(0, int(math.floor(f64(absolute_y / row_height(cx)))))
		if row < graph.graph_data.commits.len { return row }
	}
	return none
}

// Rust: git_graph.rs:4116 GitGraph::handle_graph_mouse_move
pub fn (mut graph GitGraph) handle_graph_mouse_move(position Point, mut cx Host) {
	if row := graph.row_at_position(position.y, cx) {
		if !index_is(graph.hovered_entry_idx, row) {
			graph.hovered_entry_idx = row
			cx.notify(graph.id)
		}
	} else if graph.hovered_entry_idx != none {
		graph.hovered_entry_idx = none
		cx.notify(graph.id)
	}
}

// Rust: git_graph.rs:4133 GitGraph::handle_entry_click
pub fn (mut graph GitGraph) handle_entry_click(index int, event ClickEvent, strategy ScrollStrategy, focus_handle ?u64, mut cx Host) {
	// A right click opens a context menu without opening the details panel.
	if event.right { return }
	if handle := focus_handle { cx.focus(handle) }
	graph.select_entry(index, strategy, mut cx)
	if event.click_count >= 2 { graph.open_commit_view(index, mut cx) }
}

// Rust: git_graph.rs:4158 GitGraph::handle_graph_click
pub fn (mut graph GitGraph) handle_graph_click(event ClickEvent, mut cx Host) {
	if row := graph.row_at_position(event.position.y, cx) {
		graph.handle_entry_click(row, event, .nearest, none, mut cx)
	}
}

// Rust: git_graph.rs:4169 GitGraph::handle_entry_secondary_mouse_down
pub fn (mut graph GitGraph) handle_entry_secondary_mouse_down(index int, position Point, mut cx Host) {
	graph.deploy_entry_context_menu(position, index, none, mut cx)
	cx.stop_propagation()
}

// Rust: git_graph.rs:4180 GitGraph::handle_graph_secondary_mouse_down
pub fn (mut graph GitGraph) handle_graph_secondary_mouse_down(position Point, mut cx Host) {
	row := graph.row_at_position(position.y, cx) or { return }
	graph.handle_entry_secondary_mouse_down(row, position, mut cx)
}

// Rust: git_graph.rs:4193 GitGraph::with_graph_row_interactions
pub fn (graph &GitGraph) with_graph_row_interactions(column UiElement) UiElement {
	mut result := column.clone()
	result.styles['cursor'] = 'pointer'
	for pair in [['scroll', 'graph_scroll'], ['mouse_move', 'graph_mouse_move'],
		['click', 'graph_click'], ['right_mouse_down', 'graph_secondary_mouse_down'],
		['hover', 'graph_hover']] {
		result.bindings << UiBinding{ event: pair[0].clone(), action: pair[1].clone(), weak: WeakEntity{ id: graph.id, kind: .graph } }
	}
	return result
}

// Rust: git_graph.rs:4215 GitGraph::handle_graph_scroll
pub fn (mut graph GitGraph) handle_graph_scroll(event ScrollEvent, mut cx Host) {
	delta := if event.in_lines { event.delta.y * cx.window_line_height } else { event.delta.y }
	current := graph.table_interaction_state.scroll_offset
	viewport_height := graph.table_interaction_state.viewport.height
	count := if graph.graph_data.max_commit_count.state == .not_loaded {
		graph.graph_data.commits.len
	} else {
		graph.graph_data.max_commit_count.count
	}
	content_height := row_height(cx) * f32(count)
	max_scroll := fmin(viewport_height - content_height, 0)
	new_y := clamp(current.y + delta, max_scroll, 0)
	if new_y != current.y {
		graph.table_interaction_state.scroll_offset = Point{current.x, new_y}
		cx.notify(graph.id)
	}
}

// Rust: git_graph.rs:4246 GitGraph::commit_count_and_loading_state
pub fn (mut graph GitGraph) commit_count_and_loading_state(mut cx Host) CountAndLoading {
	match graph.graph_data.max_commit_count.state {
		.fully_loaded { return CountAndLoading{graph.graph_data.max_commit_count.count, false} }
		.loading {
			mut loading := false
			if repo := graph.get_repository(cx) {
				response := cx.repository_graph_data(repo.id, graph.log_source, graph.log_order, 0, 0)
				loading = response.is_loading
			}
			return CountAndLoading{graph.graph_data.max_commit_count.count, loading}
		}
		.not_loaded {
			if repo := graph.get_repository(cx) {
				// Begin graph loading if it has not started yet.
				response := cx.repository_graph_data(repo.id, graph.log_source, graph.log_order, 0, unfinished_segment)
				graph.graph_data.add_commits(response.commits)
				return CountAndLoading{response.commits.len, response.is_loading}
			}
			return CountAndLoading{}
		}
	}
}

pub struct CountAndLoading {
pub:
	count   int
	loading bool
}

// All UI closures in this module resolve to this dispatcher or named helpers;
// the native UI adapter only routes real events and owns element dependencies.
pub fn (mut graph GitGraph) dispatch_ui(binding UiBinding, event UiEvent, mut cx Host) {
	mut lease := ?StrongLease(none)
	if binding.weak.id != 0 && binding.weak.kind == .graph {
		if binding.weak.id != graph.id { return }
		lease = cx.upgrade(binding.weak)
		if lease == none { return }
	}
	graph.handle_ui_binding(binding, event, mut cx)
	if strong := lease { cx.release(strong) }
}

fn (mut graph GitGraph) handle_ui_binding(binding UiBinding, event UiEvent, mut cx Host) {
	match binding.action {
		'cancel' { graph.cancel(mut cx) }
		'close_detail' {
			graph.clear_selection(mut cx)
			cx.notify(graph.id)
		}
		'select_first' { graph.select_first(mut cx) }
		'select_previous' { graph.select_prev(mut cx) }
		'select_next' { graph.select_next(mut cx) }
		'select_last' { graph.select_last(mut cx) }
		'scroll_up' { graph.scroll_up(mut cx) }
		'scroll_down' { graph.scroll_down(mut cx) }
		'confirm' { graph.confirm(mut cx) }
		'open_selected_commit_view' { graph.open_selected_commit_view(mut cx) }
		'copy_selected_commit_sha' { graph.copy_selected_commit_sha(mut cx) }
		'copy_selected_commit_tag' { graph.copy_selected_commit_tag(mut cx) }
		'toggle_changed_files_view' { graph.toggle_changed_files_view(mut cx) }
		'confirm_search' { graph.confirm_search(mut cx) }
		'focus_next_tab_stop' { graph.focus_next_tab_stop(mut cx) }
		'focus_previous_tab_stop' { graph.focus_previous_tab_stop(mut cx) }
		'focus_search' {
			cx.focus(graph.search_state.focus_id)
			graph.activate_search_editor_if_focused(mut cx)
		}
		'buffer_search_deploy' {
			cx.request(NativeRequest{ operation: .dispatch_action, text: 'git_graph::FocusSearch' })
			cx.stop_propagation()
		}
		'search_text_changed' { graph.search_state.text = event.text.clone() }
		'select_previous_match' { graph.select_previous_match(mut cx) }
		'select_next_match' { graph.select_next_match(mut cx) }
		'click_case_sensitive' {
			if cx.focused_handle != graph.search_state.focus_id {
				cx.focus(graph.search_state.focus_id)
			}
			cx.request(NativeRequest{ operation: .dispatch_action, text: 'search::ToggleCaseSensitive' })
		}
		'toggle_case_sensitive' {
			graph.search_state.case_sensitive = !graph.search_state.case_sensitive
			graph.search_state.state.next_state(mut cx)
			cx.emit(.edit, graph.id)
			cx.notify(graph.id)
		}
		'toggle_directory' {
			graph.changed_files_expanded_dirs[binding.path] = binding.flag
			cx.notify(graph.id)
		}
		'open_changed_file' {
			entry := ChangedFileEntry{ repo_path: binding.path.clone() }
			entry.open_in_commit_view(binding.text, binding.weak, WeakEntity{ id: binding.focus_id, kind: .workspace }, mut cx)
		}
		'copy_text' {
			cx.request(NativeRequest{ operation: .clipboard, text: binding.text.clone() })
		}
		'copy_feedback' { graph.copy_with_feedback(binding.path, binding.text, mut cx) }
		'open_url' { cx.request(NativeRequest{ operation: .open_url, text: binding.text.clone() }) }
		'custom_commands_docs' {
			cx.request(NativeRequest{ operation: .open_url, text: cx.docs_base_url + '/tasks#custom-git-commands' })
		}
		'schedule_git_task' { graph.schedule_git_task(binding.task, mut cx) }
		'ref_context_menu' {
			cx.stop_propagation()
			graph.deploy_ref_context_menu(event.position, binding.index, binding.text, mut cx)
		}
		'hidden_refs_context_menu' {
			cx.stop_propagation()
			graph.deploy_hidden_refs_context_menu(event.position, binding.index, binding.strings, mut cx)
		}
		'header_context_menu' {
			graph.deploy_header_context_menu(event.position, mut cx)
			cx.stop_propagation()
		}
		'toggle_column_visibility' {
			graph.toggle_column_visibility(binding.index, mut cx)
			cx.notify(graph.id)
		}
		'dismiss_context_menu' { graph.on_context_menu_dismissed(mut cx) }
		'graph_scroll' { graph.handle_graph_scroll(event.scroll, mut cx) }
		'graph_mouse_move' { graph.handle_graph_mouse_move(event.position, mut cx) }
		'graph_click' { graph.handle_graph_click(event.click, mut cx) }
		'graph_secondary_mouse_down' {
			graph.handle_graph_secondary_mouse_down(event.position, mut cx)
		}
		'graph_hover' {
			if !event.hovered && graph.hovered_entry_idx != none {
				graph.hovered_entry_idx = none
				cx.notify(graph.id)
			}
		}
		'table_row_hover' {
			if event.hovered {
				if !index_is(graph.hovered_entry_idx, binding.index) {
					graph.hovered_entry_idx = binding.index
					cx.notify(graph.id)
				}
			} else if index_is(graph.hovered_entry_idx, binding.index) {
				graph.hovered_entry_idx = none
				cx.notify(graph.id)
			}
		}
		'table_row_click' {
			graph.handle_entry_click(binding.index, event.click, .center, binding.focus_id, mut cx)
		}
		'table_row_context_menu' {
			graph.handle_entry_secondary_mouse_down(binding.index, event.position, mut cx)
		}
		'record_ref_labels_bounds' { graph.ref_labels_bounds = event.bounds }
		'record_graph_canvas_bounds' { graph.graph_canvas_bounds = event.bounds }
		'toggle_commit_metadata' {
			graph.commit_details_metadata_collapsed = !graph.commit_details_metadata_collapsed
			cx.notify(graph.id)
		}
		'toggle_commit_message' {
			graph.commit_details_message_collapsed = !graph.commit_details_message_collapsed
			cx.notify(graph.id)
		}
		'split_double_click' {
			if event.click.click_count >= 2 { graph.commit_details_split_state.on_double_click() }
			cx.stop_propagation()
		}
		'split_drag' {
			cx.request(NativeRequest{ operation: .begin_drag, text: 'DraggedSplitHandle', callback: 'gpui::Empty' })
		}
		'split_drag_move' {
			graph.commit_details_split_state.on_drag_move(event.position, event.bounds)
		}
		'split_drop' {
			cx.request(NativeRequest{ operation: .end_drag, text: 'DraggedSplitHandle' })
		}
		else {}
	}
}
