// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import modules.project.gitstore

// Rust: git_graph.rs:1078 init
pub fn init(mut cx Host) {
	cx.request(NativeRequest{ operation: .register_serializable, text: 'GitGraph' })
	cx.request(NativeRequest{ operation: .observe_workspace, callback: 'on_new_workspace' })
}

pub fn on_new_workspace(workspace_id u64, mut cx Host) {
	cx.request(NativeRequest{ operation: .register_action_renderer, workspace_id: workspace_id, callback: 'render_workspace_actions' })
}

pub fn render_workspace_actions(workspace_id u64, mut cx Host) UiElement {
	workspace := cx.workspaces[workspace_id] or { return UiElement{ kind: 'div' } }
	mut div := UiElement{ kind: 'div' }
	if target := resolve_file_history_target(workspace.clone(), cx) {
		if lease := cx.retain(workspace.git_store_id) {
			div.strong_dependencies << lease
			div.bindings << UiBinding{ event: 'action', action: 'workspace_file_history', weak: WeakEntity{ id: workspace.id, kind: .workspace }, repo_id: target.repo_id, source: target.source.clone(), git_store_id: workspace.git_store_id }
		}
	}
	if workspace.active_repository != none {
		div.bindings << UiBinding{ event: 'action', action: 'workspace_open', weak: WeakEntity{ id: workspace.id, kind: .workspace } }
		div.bindings << UiBinding{ event: 'action', action: 'workspace_open_at_commit', weak: WeakEntity{ id: workspace.id, kind: .workspace } }
	}
	return div.clone()
}

pub fn dispatch_workspace_action(binding UiBinding, sha string, mut cx Host) ?u64 {
	lease := cx.upgrade(binding.weak) or { return none }
	workspace := cx.workspaces[binding.weak.id] or {
		cx.release(lease)
		return none
	}
	mut repo_id := binding.repo_id
	mut source := binding.source.clone()
	mut store_id := binding.git_store_id
	mut selected := ?string(none)
	if binding.action != 'workspace_file_history' {
		repo_id = workspace.active_repository or {
			cx.release(lease)
			return none
		}
		source = gitstore.LogSource{}
		store_id = workspace.git_store_id
		if binding.action == 'workspace_open_at_commit' { selected = sha.clone() }
	}
	id := open_or_reuse_graph(workspace.id, repo_id, store_id, source, selected, mut cx) or {
		cx.log_error(err.msg())
		cx.release(lease)
		return none
	}
	cx.release(lease)
	return id
}

// Rust: git_graph.rs:1169 resolve_file_history_target_from_project_path
// Public callers can resolve a focused project selection without a reverse
// dependency on project_panel.
pub fn resolve_file_history_target_from_project_path(workspace WorkspaceSnapshot, project_path ProjectPath, cx &Host) ?FileHistoryTarget {
	key := '${project_path.worktree_id}:${project_path.path}'
	target := workspace.project_paths[key] or { return none }
	if target.source.value == '' {
		return FileHistoryTarget{ repo_id: target.repo_id, source: gitstore.LogSource{} }
	}
	return FileHistoryTarget{ repo_id: target.repo_id, source: gitstore.LogSource{ kind: .path, value: target.source.value.clone() } }
}

// Rust: git_graph.rs:1189 resolve_file_history_target
pub fn resolve_file_history_target(workspace WorkspaceSnapshot, cx &Host) ?FileHistoryTarget {
	if workspace.panel_focused {
		if target := workspace.panel_file_target {
			return FileHistoryTarget{ repo_id: target.repo_id, source: gitstore.LogSource{ kind: .path, value: target.source.value.clone() } }
		}
	}
	path := workspace.editor_file or { return none }
	key := '${path.worktree_id}:${path.path}'
	target := workspace.project_paths[key] or { return none }
	return FileHistoryTarget{ repo_id: target.repo_id, source: gitstore.LogSource{ kind: .path, value: target.source.value.clone() } }
}

// Rust: git_graph.rs:1218 open_or_reuse_graph
pub fn open_or_reuse_graph(workspace_id u64, repo_id u64, git_store_id u64, source gitstore.LogSource, sha ?string, mut cx Host) !u64 {
	mut workspace := (cx.workspaces[workspace_id] or { return error('Workspace unavailable') }).clone()
	mut found := ?u64(none)
	for item in workspace.graphs {
		if graph := cx.graph_instances[item.id] {
			if graph.repo_id == repo_id && graph.log_source == source {
				found = item.id
				break
			}
		} else if item.repo_id == repo_id && item.log_source == source {
			found = item.id
			break
		}
	}
	mut id := u64(0)
	if existing := found {
		id = existing
		cx.request(NativeRequest{ operation: .activate_item, workspace_id: workspace_id, item_id: existing, flag: true, secondary: true })
	} else {
		graph := new_git_graph(repo_id, git_store_id, WeakEntity{ id: workspace_id, kind: .workspace }, source.clone(), mut cx)!
		id = graph.id
		cx.graph_instances[id] = graph.clone()
		workspace.graphs << GraphItemSnapshot{ id: id, repo_id: repo_id, log_source: source.clone() }
		cx.workspaces[workspace_id] = workspace
		mut leases := []StrongLease{}
		if lease := cx.retain(id) { leases << lease }
		cx.request(NativeRequest{ operation: .add_item, workspace_id: workspace_id, item_id: id, flag: true, leases: leases })
	}
	if selected := sha {
		if lease := cx.retain(id) {
			cx.deferred_selections << DeferredSelection{ graph: lease, sha: selected.clone() }
			cx.request(NativeRequest{ operation: .defer, graph_id: id, sha: selected.clone(), callback: 'advance_deferred_selections' })
		}
	}
	return id
}

pub fn (mut cx Host) advance_deferred_selections() {
	selections := cx.deferred_selections.clone()
	cx.deferred_selections.clear()
	for selected in selections {
		if existing := cx.graph_instances[selected.graph.object_id] {
			mut graph := existing.clone()
			graph.select_commit_by_sha(selected.sha, mut cx)
			cx.graph_instances[graph.id] = graph
		} else {
			cx.request(NativeRequest{ operation: .select_sha, graph_id: selected.graph.object_id, sha: selected.sha.clone(), callback: 'GitGraph.select_commit_by_sha' })
		}
		cx.release(selected.graph)
	}
}

// Rust: git_graph.rs:4811 Focusable::focus_handle
pub fn (graph &GitGraph) focus_handle() u64 { return graph.search_state.focus_id }

// Rust: git_graph.rs:4819 Item::tab_icon
pub fn (graph &GitGraph) tab_icon() ?UiElement {
	return UiElement{ kind: 'icon', icon: 'git_graph' }
}

fn basename(path string) ?string {
	p := path.trim_right('/\\')
	if p == '' { return none }
	parts := p.replace('\\', '/').split('/')
	if parts.len == 0 { return none }
	return parts.last().clone()
}

// Rust: git_graph.rs:4823 Item::tab_tooltip_content
pub fn (graph &GitGraph) tab_tooltip_content(cx &Host) ?UiElement {
	mut result := UiElement{
		kind:     'v_flex'
		children: [UiElement{
			kind: 'label'
			text: if graph.is_path_history() {
				'Path History'
			} else {
				'Git Graph'
			}
		}]
	}
	if graph.is_path_history() {
		result.children << UiElement{
			kind:   'label'
			text:   graph.log_source.value.clone()
			styles: {
				'color': 'muted'
				'size':  'small'
			}
		}
	}
	if repo := graph.get_repository(cx) {
		if name := basename(repo.work_directory_abs_path) {
			result.children << UiElement{
				kind:   'label'
				text:   name
				styles: {
					'color': 'muted'
					'size':  'small'
				}
			}
		}
	}
	return result
}

// Rust: git_graph.rs:4854 Item::tab_content_text
pub fn (graph &GitGraph) tab_content_text(detail int, cx &Host) string {
	if graph.is_path_history() {
		return basename(graph.log_source.value) or { graph.log_source.value.clone() }
	}
	if repo := graph.get_repository(cx) {
		if name := basename(repo.work_directory_abs_path) { return name }
	}
	return 'Git Graph'
}

// Rust: git_graph.rs:4873 Item::show_toolbar
pub fn (graph &GitGraph) show_toolbar() bool { return false }

// Rust: git_graph.rs:4877 Item::to_item_events
pub fn to_item_events(event ItemEvent, callback fn (ItemEvent)) { callback(event) }

// Rust: git_graph.rs:4881 Item::deactivated
pub fn (graph &GitGraph) deactivated(mut cx Host) {
	if history := graph.nav_history {
		cx.request(NativeRequest{ operation: .navigation_push, object_id: history, callback: 'push::<()>(None,None)' })
	}
}

// Rust: git_graph.rs:4887 Item::set_nav_history
pub fn (mut graph GitGraph) set_nav_history(nav_history u64) { graph.nav_history = nav_history }
