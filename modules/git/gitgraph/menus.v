// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

// Rust: git_graph.rs:1403 RefMenuEntry::add_entries
pub fn (entry &RefMenuEntry) add_entries(menu UiElement, graph_id u64) UiElement {
	mut result := menu.clone()
	if name := entry.ref_name {
		result.children << UiElement{ kind: 'menu_item', text: 'Copy Ref Name', bindings: [UiBinding{ event: 'click', action: 'copy_text', text: name.clone() }] }
	}
	result.children << UiElement{ kind: 'separator' }
	result.children << UiElement{ kind: 'header', text: 'Custom Commands' }
	if entry.git_tasks.len == 0 {
		result.children << UiElement{
			kind:     'menu_item'
			text:     'Learn More'
			icon:     'arrow_up_right'
			styles:   {
				'icon_color':    'muted'
				'icon_position': 'end'
			}
			bindings: [UiBinding{ event: 'click', action: 'custom_commands_docs' }]
		}
		return result.clone()
	}
	for task in entry.git_tasks {
		result.children << UiElement{
			kind:     'menu_item'
			text:     task.label.clone()
			bindings: [UiBinding{
				event:  'click'
				action: 'schedule_git_task'
				weak:   WeakEntity{ id: graph_id, kind: .graph }
				task:   task.clone()
			}]
		}
	}
	return result.clone()
}

// Rust: git_graph.rs:2717 GitGraph::deploy_ref_context_menu
pub fn (mut graph GitGraph) deploy_ref_context_menu(position Point, index int, name string, mut cx Host) {
	if index < 0 || index >= graph.graph_data.commits.len { return }
	entry := graph.ref_menu_entry(graph.graph_data.commits[index].data.sha, name, cx)
	mut menu := entry.add_entries(UiElement{ kind: 'context_menu', children: [UiElement{ kind: 'header', text: 'Ref ${name}' }] }, graph.id)
	if lease := cx.retain(graph.id) { menu.strong_dependencies << lease }
	graph.set_context_menu(menu, position, index, mut cx)
}

// Rust: git_graph.rs:2739 GitGraph::deploy_hidden_refs_context_menu
// Each hidden ref has its own submenu, preserving actions on +N overflow refs.
pub fn (mut graph GitGraph) deploy_hidden_refs_context_menu(position Point, index int, hidden_refs []string, mut cx Host) {
	if index < 0 || index >= graph.graph_data.commits.len { return }
	sha := graph.graph_data.commits[index].data.sha.clone()
	mut menu := UiElement{ kind: 'context_menu', children: [UiElement{ kind: 'header', text: 'Refs' }] }
	for name in hidden_refs {
		entry := graph.ref_menu_entry(sha.clone(), name.clone(), cx)
		mut submenu := entry.add_entries(UiElement{ kind: 'submenu', text: name.clone() }, graph.id)
		if lease := cx.retain(graph.id) { submenu.strong_dependencies << lease }
		menu.children << submenu
	}
	graph.set_context_menu(menu, position, index, mut cx)
}

// Rust: git_graph.rs:2774 GitGraph::ref_menu_entry
// Native git_task_context/git_context_menu_tasks resolve the exact context key;
// this local function retains decoration parsing and ref-specific menu assembly.
pub fn (graph &GitGraph) ref_menu_entry(sha string, name string, cx &Host) RefMenuEntry {
	ref_name := ref_name_from_decoration(name)
	value := if name_value := ref_name { name_value.clone() } else { '' }
	key := '${graph.workspace.id}:${graph.repo_id}:${sha}:${value}'
	tasks := (cx.git_tasks[key] or { []ResolvedGitTask{} }).clone()
	return RefMenuEntry{ ref_name: if value == '' { none } else { ?string(value.clone()) }, git_tasks: tasks }
}

// Rust: git_graph.rs:2793 GitGraph::deploy_entry_context_menu
pub fn (mut graph GitGraph) deploy_entry_context_menu(position Point, index int, ref_name ?string, mut cx Host) {
	if index < 0 || index >= graph.graph_data.commits.len { return }
	commit := graph.graph_data.commits[index].data.clone()
	mut tags := []string{}
	for name in commit.ref_names { if name.starts_with('tag: ') { tags << name[5..].clone() } }
	name := ref_name or { '' }
	key := '${graph.repo_id}:${commit.sha}:${name}'
	menu := (cx.commit_context_menus[key] or { UiElement{ kind: 'external_commit_context_menu' } }).clone()
	cx.request(NativeRequest{
		operation:       .create_context_menu
		graph_id:        graph.id
		repository_id:   graph.repo_id
		sha:             commit.sha.clone()
		strings:         tags
		text:            name.clone()
		object_id:       graph.focus_id
		weak_repository: cx.repository_weak(graph.repo_id)
		weak_workspace:  graph.workspace
		callback:        'commit_context_menu(source=GitGraph)'
	})
	graph.set_context_menu(menu, position, index, mut cx)
}

// Rust: git_graph.rs:2828 GitGraph::set_context_menu
pub fn (mut graph GitGraph) set_context_menu(menu UiElement, position Point, target_entry_index ?int, mut cx Host) {
	graph.drop_context_menu(mut cx)
	id := cx.create_local_entity(.context_menu, 'ContextMenu::build', []StrongLease{})
	focus := cx.create_local_entity(.focus, 'ContextMenu::focus_handle', []StrongLease{})
	mut native_dependencies := []StrongLease{}
	if lease := cx.attach_dependency(id, focus) { native_dependencies << lease }
	cx.request(NativeRequest{ operation: .create_context_menu, object_id: id, item_id: focus, graph_id: graph.id, menu: menu.clone(), constructor_dependencies: native_dependencies, callback: 'ContextMenu::build_from_local_elements' })
	cx.focus(focus)
	subscription := cx.request(NativeRequest{ operation: .subscribe_dismiss, graph_id: graph.id, object_id: id, callback: 'GitGraph.on_context_menu_dismissed' })
	mut leases := []StrongLease{}
	for dependency in [id, focus] { if lease := cx.retain(dependency) { leases << lease } }
	graph.context_menu = GitGraphContextMenu{
		menu:               menu.clone()
		id:                 id
		focus_id:           focus
		position:           position
		target_entry_index: target_entry_index
		subscription:       subscription
		leases:             leases
	}
	cx.notify(graph.id)
}

pub fn (mut graph GitGraph) on_context_menu_dismissed(mut cx Host) {
	if menu := graph.context_menu {
		if cx.focused_handle == menu.focus_id || (cx.menu_focus_contains[menu.id] or { false }) {
			cx.focus(graph.focus_id)
		}
	}
	graph.drop_context_menu(mut cx)
	cx.notify(graph.id)
}

pub fn (mut graph GitGraph) drop_context_menu(mut cx Host) {
	if menu := graph.context_menu {
		cx.release_ui(menu.menu)
		for lease in menu.leases {
			cx.drop_local_entity(lease.object_id)
			cx.release(lease)
		}
		cx.finish_request(menu.subscription, true)
	}
	graph.context_menu = none
}

pub fn (mut cx Host) release_ui(element UiElement) {
	for child in element.children { cx.release_ui(child) }
	for lease in element.strong_dependencies { cx.release(lease) }
}

// Rust: git_graph.rs:2863 GitGraph::toggle_column_visibility
pub fn (mut graph GitGraph) toggle_column_visibility(col_idx int, mut cx Host) {
	if col_idx >= 0 && col_idx < graph.column_visibility.len {
		graph.column_visibility[col_idx] = !graph.column_visibility[col_idx]
		// Visibility persists per item, so schedule workspace serialization.
		cx.emit(.edit, graph.id)
	}
}

// Rust: git_graph.rs:2871 GitGraph::deploy_header_context_menu
pub fn (mut graph GitGraph) deploy_header_context_menu(position Point, mut cx Host) {
	columns := if graph.is_path_history() {
		['Description', 'Date', 'Author', 'Commit']
	} else {
		['Refs', 'Graph', 'Description', 'Date', 'Author', 'Commit']
	}
	visible_count := graph.column_visibility.filter(!it).len
	mut menu := UiElement{ kind: 'context_menu', entity_id: graph.focus_id, children: [UiElement{ kind: 'header', text: 'Columns' }] }
	for index, label in columns {
		is_visible := graph.is_column_visible(index)
		// The final visible column cannot be hidden through the context menu.
		can_toggle := !is_visible || visible_count > 1
		menu.children << UiElement{
			kind:     'menu_toggle'
			text:     label.clone()
			selected: is_visible
			disabled: !can_toggle
			styles:   {
				'icon_position': 'end'
			}
			bindings: [UiBinding{ event: 'click', action: 'toggle_column_visibility', index: index, weak: WeakEntity{ id: graph.id, kind: .graph } }]
		}
		if lease := cx.retain(graph.id) { menu.strong_dependencies << lease }
	}
	graph.set_context_menu(menu, position, none, mut cx)
}

pub fn (mut cx Host) clone_ui_retained(element UiElement) UiElement {
	mut result := element.clone()
	result.strong_dependencies.clear()
	for captured in element.strong_dependencies {
		if lease := cx.retain(captured.object_id) { result.strong_dependencies << lease }
	}
	result.children.clear()
	for child in element.children { result.children << cx.clone_ui_retained(child) }
	return result.clone()
}
