// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import modules.project.gitstore
import math

fn index_is(value ?int, expected int) bool {
	if n := value { return n == expected }
	return false
}

fn string_is(value ?string, expected string) bool {
	if n := value { return n == expected }
	return false
}

// Rust: git_graph.rs:1494 GitGraph::invalidate_state
pub fn (mut graph GitGraph) invalidate_state(mut cx Host) {
	if graph.pending_select_sha == none { graph.pending_select_sha = graph.selected_commit_sha }
	graph.selected_entry_idx = none
	graph.hovered_entry_idx = none
	graph.graph_data.clear()
	graph.search_state.matches.clear()
	graph.search_state.selected_index = none
	graph.search_state.state.next_state(mut cx)
	graph.drop_context_menu(mut cx)
	cx.emit(.edit, graph.id)
	cx.notify(graph.id)
}

// Rust: git_graph.rs:1509 GitGraph::clear_selection
pub fn (mut graph GitGraph) clear_selection(mut cx Host) {
	graph.pending_select_sha = none
	graph.selected_entry_idx = none
	graph.selected_commit_sha = none
	graph.selected_commit_diff = none
	graph.selected_commit_diff_stats = none
	if task := graph.commit_diff_task { cx.finish_request(task.request_id, true) }
	graph.commit_diff_task = none
	graph.drop_selected_commit_message(mut cx)
	if task := graph.selected_commit_message_task { cx.finish_request(task.request_id, true) }
	graph.selected_commit_message_task = none
	graph.changed_files_expanded_dirs.clear()
}

// Rust: git_graph.rs:1521 GitGraph::pending_selection_not_found
pub fn (mut graph GitGraph) pending_selection_not_found(mut cx Host) {
	graph.pending_select_sha = none
	if graph.selected_entry_idx == none { graph.clear_selection(mut cx) }
}

// Rust: git_graph.rs:1528 GitGraph::row_height
// Snap to physical pixels so the canvas and uniform list agree at fractional font sizes.
pub fn row_height(cx &Host) f32 {
	raw := cx.text_line_height + row_vertical_padding
	return f32(math.round(f64(raw * cx.scale_factor))) / cx.scale_factor
}

// Rust: git_graph.rs:1543 GitGraph::visible_row_count
pub fn (graph &GitGraph) visible_row_count(cx &Host) int {
	height := graph.table_interaction_state.last_item_height or { cx.viewport.height }
	return imin(int(math.ceil(f64(height / row_height(cx)))), graph.graph_data.commits.len)
}

// Rust: git_graph.rs:1557 GitGraph::graph_canvas_content_width
pub fn (graph &GitGraph) graph_canvas_content_width() f32 {
	return lane_width * f32(imax(graph.graph_data.max_lanes, 6)) + left_padding * 2
}

// Rust: git_graph.rs:1561 GitGraph::is_path_history
pub fn (graph &GitGraph) is_path_history() bool { return graph.log_source.kind == .path }

// Rust: git_graph.rs:1565 GitGraph::is_column_visible
pub fn (graph &GitGraph) is_column_visible(col_idx int) bool {
	return col_idx < 0 || col_idx >= graph.column_visibility.len || !graph.column_visibility[col_idx]
}

// Rust: git_graph.rs:1573 GitGraph::is_refs_column_visible
pub fn (graph &GitGraph) is_refs_column_visible() bool {
	return !graph.is_path_history() && graph.is_column_visible(refs_column_index)
}

// Rust: git_graph.rs:1577 GitGraph::is_graph_column_visible
pub fn (graph &GitGraph) is_graph_column_visible() bool {
	return !graph.is_path_history() && graph.is_column_visible(graph_column_index)
}

// Rust: git_graph.rs:1581 GitGraph::table_column_offset
pub fn (graph &GitGraph) table_column_offset() int {
	return if graph.is_path_history() { 0 } else { graph_layout_table_offset }
}

// Rust: git_graph.rs:1589 GitGraph::preview_column_fractions
// Display order: refs, graph, description, date, author, commit. Hidden columns
// report zero even though the resize state retains their stored widths.
pub fn (graph &GitGraph) preview_column_fractions() []f32 {
	mut visible_sum := f32(0)
	mut total := f32(0)
	for ix, width in graph.column_widths {
		total += width
		if graph.is_column_visible(ix) { visible_sum += width }
	}
	mut fractions := []f32{len: graph.column_widths.len}
	for ix, width in graph.column_widths {
		if graph.is_column_visible(ix) {
			fractions[ix] = if visible_sum > 0 { width * total / visible_sum } else { width }
		}
	}
	offset := graph.table_column_offset()
	mut result := []f32{len: 6}
	if !graph.is_path_history() {
		result[0] = fractions[0]
		result[1] = fractions[1]
	}
	for ix in 0 .. 4 { result[ix + 2] = fractions[offset + ix] }
	return result
}

// Rust: git_graph.rs:1626 GitGraph::table_column_width_config
pub fn (graph &GitGraph) table_column_width_config() []f32 {
	values := graph.preview_column_fractions()
	total := values[2] + values[3] + values[4] + values[5]
	if total <= 0 { return [f32(0.25), 0.25, 0.25, 0.25] }
	return [values[2] / total, values[3] / total, values[4] / total, values[5] / total]
}

// Rust: git_graph.rs:1644 GitGraph::new
pub fn new_git_graph(repo_id u64, git_store_id u64, workspace WeakEntity, source ?gitstore.LogSource, mut cx Host) !GitGraph {
	store := cx.retain(git_store_id) or { return error('GitStore entity is unavailable') }
	id := cx.create_local_entity(.graph, 'GitGraph', [store])
	focus := cx.create_local_entity(.focus, 'GitGraph::focus_handle', []StrongLease{})
	editor := cx.create_local_entity(.editor, 'Editor::single_line', []StrongLease{})
	editor_focus := cx.create_local_entity(.focus, 'Editor::focus_handle', []StrongLease{})
	table := cx.create_local_entity(.table, 'TableInteractionState::new', []StrongLease{})
	table_focus := cx.create_local_entity(.focus, 'tab_index=1;tab_stop=true', []StrongLease{})
	columns := cx.create_local_entity(.columns, 'RedistributableColumnsState::new', []StrongLease{})
	scroll := cx.create_local_entity(.scroll, 'UniformListScrollHandle::new', []StrongLease{})
	log_source := (source or { gitstore.LogSource{} }).clone()
	is_path := log_source.kind == .path
	mut graph := GitGraph{
		id:                          id
		focus_id:                    focus
		git_store:                   store
		workspace:                   workspace
		search_state:                SearchState{ editor: editor, focus_id: editor_focus }
		graph_data:                  new_graph_data(accent_colors_count(cx.accents))
		table_interaction_state:     TableInteractionState{ id: table, focus_id: table_focus, viewport: cx.viewport }
		column_widths_id:            columns
		column_widths:               if is_path {
			[f32(0.64), 0.14, 0.12, 0.10]
		} else {
			[f32(0.18), 0.14, 0.35, 0.13, 0.11, 0.09]
		}
		column_visibility:           []bool{len: if is_path { 4 } else { 6 }}
		log_source:                  log_source.clone()
		log_order:                   .date_order
		commit_details_split_state:  new_split_state()
		repo_id:                     repo_id
		changed_files_scroll_handle: scroll
		changed_files_view_mode:     .tree
		was_date_style:              cx.settings.date_style
		was_date_format:             cx.date_format.clone()
		was_row_height:              row_height(cx)
	}
	for dependency in [focus, editor, editor_focus, table, table_focus, columns, scroll] {
		if lease := cx.retain(dependency) { graph.strong_dependencies << lease }
	}
	cx.request(NativeRequest{ operation: .register_focus_observer, graph_id: id, object_id: focus, callback: 'GitGraph.on_focus' })
	cx.request(NativeRequest{ operation: .subscribe_git_store, graph_id: id, object_id: git_store_id, callback: 'GitGraph.on_store_event' })
	cx.request(NativeRequest{ operation: .observe_settings, graph_id: id, callback: 'GitGraph.on_settings_changed' })
	cx.request(NativeRequest{ operation: .set_editor_text, object_id: editor, text: 'Search commits…', flag: true })
	graph.fetch_initial_graph_data(mut cx)
	return graph
}

pub fn (graph &GitGraph) on_focus(mut cx Host) { cx.notify(graph.id) }

pub fn (mut graph GitGraph) on_store_event(updated_repo_id u64, event RepositoryEvent, mut cx Host) {
	if graph.repo_id == updated_repo_id {
		if repo := graph.get_repository(cx) { graph.on_repository_event(repo, event, mut cx) }
	}
}

pub fn (mut graph GitGraph) on_settings_changed(mut cx Host) {
	if cx.settings.date_style != graph.was_date_style || cx.date_format != graph.was_date_format {
		graph.was_date_style = cx.settings.date_style
		graph.was_date_format = cx.date_format.clone()
		cx.notify(graph.id)
	}
	new_height := row_height(cx)
	if new_height != graph.was_row_height {
		// Invalidate the uniform_list's cached item size so the next layout
		// measures the new row height.
		graph.table_interaction_state.last_item_height = none
		cx.request(NativeRequest{ operation: .invalidate_item_size, object_id: graph.table_interaction_state.id })
		graph.was_row_height = new_height
		cx.notify(graph.id)
	}
}

// Rust: git_graph.rs:1794 GitGraph::on_repository_event
pub fn (mut graph GitGraph) on_repository_event(repository RepositorySnapshot, event RepositoryEvent, mut cx Host) {
	if event.kind in [.graph_fully_loaded, .graph_loading_error, .graph_count_updated] {
		if event.source != graph.log_source || event.order != graph.log_order { return }
		match event.kind {
			.graph_fully_loaded {
				if oid := graph.pending_select_sha {
					mut index := ?int(none)
					if data := cx.graph_snapshot(repository.id, event.source, event.order) {
						if found := data.commit_oid_to_index[oid] { index = found }
					}
					if found := index {
						graph.select_entry(found, .nearest, mut cx)
					} else {
						graph.pending_selection_not_found(mut cx)
					}
				}
				count := if graph.graph_data.max_commit_count.state == .not_loaded {
					0
				} else {
					graph.graph_data.max_commit_count.count
				}
				graph.graph_data.max_commit_count = AllCommitCount{ state: .fully_loaded, count: count }
				cx.notify(graph.id)
			}
			.graph_loading_error { cx.notify(graph.id) }
			.graph_count_updated {
				old_count := graph.graph_data.commits.len
				response := cx.repository_graph_data(repository.id, event.source, event.order, old_count, event.count)
				graph.graph_data.add_commits(response.commits)
				mut pending_index := ?int(none)
				if oid := graph.pending_select_sha {
					if data := cx.graph_snapshot(repository.id, event.source, event.order) {
						if found := data.commit_oid_to_index[oid] { pending_index = found }
					}
				}
				if !response.is_loading && pending_index == none {
					graph.pending_selection_not_found(mut cx)
				}
				if index := pending_index { graph.select_entry(index, .nearest, mut cx) }
				cx.notify(graph.id)
			}
			else {}
		}
		return
	}
	match event.kind {
		.tags_changed { graph.invalidate_state(mut cx) }
		.head_changed, .branch_list_changed {
			// Only invalidate after the initial repository scan; this avoids the
			// loading performance regression documented in the source.
			if repository.scan_id > 1 { graph.invalidate_state(mut cx) }
		}
		.stash_entries_changed {
			// The initial stash scan has id 2, and only All includes stash entries.
			if graph.log_source.kind == .all && repository.scan_id > 2 {
				graph.invalidate_state(mut cx)
			}
		}
		else {}
	}
}

// Rust: git_graph.rs:1889 GitGraph::fetch_initial_graph_data
pub fn (mut graph GitGraph) fetch_initial_graph_data(mut cx Host) {
	if repository := graph.get_repository(cx) {
		response := cx.repository_graph_data(repository.id, graph.log_source, graph.log_order, 0, unfinished_segment)
		graph.graph_data.add_commits(response.commits)
	}
}

// Rust: git_graph.rs:1900 GitGraph::get_repository
pub fn (graph &GitGraph) get_repository(cx &Host) ?RepositorySnapshot {
	ids := cx.store_repositories[graph.git_store.object_id] or { return none }
	if graph.repo_id !in ids { return none }
	repo := cx.repositories[graph.repo_id] or { return none }
	return repo.clone()
}

// Rust: git_graph.rs:1905 GitGraph::is_head_ref
pub fn is_head_ref(ref_name string, head_branch_name ?string) bool {
	if head := head_branch_name {
		return ref_name == head || (ref_name.starts_with('HEAD -> ') && ref_name[8..] == head)
	}
	return false
}

// Rust: git_graph.rs:1913 GitGraph::ref_name_from_decoration
pub fn ref_name_from_decoration(decoration string) ?string {
	name := if decoration.starts_with('tag: ') {
		decoration[5..]
	} else if decoration.starts_with('HEAD -> ') {
		decoration[8..]
	} else {
		decoration
	}
	if name == '' || name == 'HEAD' { return none }
	return name.clone()
}

pub fn (mut graph GitGraph) dispose(mut cx Host) {
	graph.clear_selection(mut cx)
	graph.drop_context_menu(mut cx)
	if graph.search_state.state.kind == .confirmed {
		cx.finish_request(graph.search_state.state.task_id, true)
	}
	cx.release(graph.git_store)
	for lease in graph.strong_dependencies {
		cx.drop_local_entity(lease.object_id)
		cx.release(lease)
	}
	graph.strong_dependencies.clear()
	cx.drop_local_entity(graph.id)
}
