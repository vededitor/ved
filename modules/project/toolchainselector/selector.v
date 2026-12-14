// SPDX-License-Identifier: GPL-3.0-or-later
module toolchainselector

pub fn init(mut host Host) { host.observe_new_workspaces() }

pub fn register(workspace &Entity, mut host Host) {
	host.register_workspace_action(workspace, .select)
	host.register_workspace_action(workspace, .add_toolchain)
}

pub fn registered_action(workspace &Entity, action Action, mut host Host) {
	if action == .select {
		toggle(workspace, mut host)
		return
	}
	if action != .add_toolchain { return }
	mut selector := host.active_selector(workspace) or {
		toggle(workspace, mut host)
		return
	}
	defer { selector.drop() }
	host.update_selector(selector.borrowed_resource(), SelectorUpdate{ kind: .add }) or {}
}

pub fn toggle(workspace &Entity, mut host Host) bool {
	mut item := host.active_item(workspace) or { return false }
	defer { item.drop() }
	mut editor := host.as_editor(&item) or { return false }
	defer { editor.drop() }
	mut buffer := host.active_buffer(&editor) or { return false }
	defer { buffer.drop() }
	project := host.workspace_project(workspace)
	language_name := host.buffer_language(&buffer) or { return false }
	file := host.buffer_file(&buffer) or { return false }
	relative_path := host.rel_parent(&file.path) or { return false }
	worktree := host.worktree(&project, file.worktree_id) or { return false }
	host.spawn_toggle(ToggleTask{
		workspace:     workspace.downgrade()
		projects:      [project]
		worktree_id:   file.worktree_id
		roots:         [worktree.abs_path.clone()]
		relative_path: relative_path
		language_name: language_name
	})
	return true
}

pub struct ToggleTask implements Owned {
pub:
	workspace     WeakEntity @[required]
	worktree_id   u64
	relative_path RelPath
	language_name SharedText
pub mut:
	projects []Entity
	roots    []AbsPath
	tasks    []Entity
	complete bool
}

pub fn (mut task ToggleTask) poll(mut host Host) bool {
	if task.complete { return true }
	if task.tasks.len == 0 {
		task.tasks = [host.begin_active_toolchain(&task.projects[0], ProjectPath{ worktree_id: task.worktree_id, path: task.relative_path.clone() }, task.language_name.clone())]
	}
	mut result := host.poll_active_toolchain(&task.tasks[0])
	defer { result.release() }
	if result.state == .pending { return false }
	toggle_ready(&task, &result, mut host)
	task.tasks = []Entity{}
	task.projects = []Entity{}
	task.roots = []AbsPath{}
	task.complete = true
	return true
}

fn toggle_ready(task &ToggleTask, result &ToolchainPoll, mut host Host) {
	mut workspace := task.workspace.upgrade() or { return }
	defer { workspace.drop() }
	host.toggle_modal(workspace.get(), SelectorFactory{
		workspace:         task.workspace.clone()
		project:           task.projects[0].clone()
		active_toolchains: result.values.clone()
		worktree_id:       task.worktree_id
		worktree_root:     task.roots[0].clone()
		relative_path:     task.relative_path.clone()
		language_name:     task.language_name.clone()
	})
}

pub fn (factory &SelectorFactory) build(identity &Entity, mut host Host) ToolchainSelector {
	return new_selector(factory.workspace.clone(), factory.project.clone(), factory.active_toolchains.clone(), factory.worktree_id, factory.worktree_root.clone(), factory.relative_path.clone(), factory.language_name.clone(), identity, mut host)
}

pub fn new_selector(workspace WeakEntity, project Entity, active_toolchain []Toolchain, worktree_id u64, worktree_root AbsPath, relative_path RelPath, language_name SharedText, identity &Entity, mut host Host) ToolchainSelector {
	factory := SearchFactory{
		active_toolchains: active_toolchain
		workspace:         workspace
		worktree_id:       worktree_id
		worktree_root:     worktree_root
		project:           project.clone()
		relative_path:     relative_path.clone()
		language_name:     language_name.clone()
	}
	create_search := search_factory_ref(factory)
	state := create_search.get().create(identity.downgrade(), mut host)
	return ToolchainSelector{ identity: identity.downgrade(), state: state, create_search_state: create_search, project: project, language_name: language_name, worktree_id: worktree_id, relative_path: relative_path }
}

pub fn (factory &SearchFactory) create(selector WeakEntity, mut host Host) State {
	identity := host.new_identity(.search_picker)
	delegate := new_delegate(factory.active_toolchains.clone(), selector, factory.workspace.clone(), factory.worktree_id, factory.worktree_root.clone(), factory.project.clone(), factory.relative_path.clone(), factory.language_name.clone(), &identity, mut host)
	picker := host.new_search_picker(identity, delegate)
	mut focus := host.focus_handle(&picker)
	host.update_picker(picker.borrowed_resource(), PickerUpdate{ kind: .set_focus, focus: [focus.clone()] }) or {}
	focus.drop()
	host.schedule_picker_poll(picker.downgrade())
	return State{ kind: .search, view: picker }
}

pub enum SelectorUpdateKind {
	reset_search
	add
	dismiss
}

pub struct SelectorUpdate {
pub:
	kind SelectorUpdateKind
}

pub fn (update SelectorUpdate) apply(mut selector ToolchainSelector, mut host Host) {
	match update.kind {
		.reset_search { selector.reset_search(mut host) }
		.add { selector.handle_add_toolchain(mut host) }
		.dismiss {
			if mut owner := selector.identity.upgrade() {
				host.emit_dismiss(owner.get())
				owner.drop()
			}
		}
	}
}

pub fn (mut selector ToolchainSelector) reset_search(mut host Host) {
	selector.state = selector.create_search_state.get().create(selector.identity.clone(), mut host)
	mut focus := selector.state.focus_handle(mut host)
	host.focus(&focus)
	focus.drop()
	if mut owner := selector.identity.upgrade() {
		host.notify(owner.get())
		owner.drop()
	}
}

pub fn (mut selector ToolchainSelector) handle_add_toolchain(mut host Host) {
	if selector.state.kind != .search { return }
	state := new_add_toolchain_state(selector.project.clone(), selector.language_name.clone(), ProjectPath{ worktree_id: selector.worktree_id, path: selector.relative_path.clone() }, selector.identity.clone(), mut host) or { return }
	selector.state = State{ kind: .add_toolchain, view: state }
	mut focus := selector.state.focus_handle(mut host)
	host.focus(&focus)
	focus.drop()
	if mut owner := selector.identity.upgrade() {
		host.notify(owner.get())
		owner.drop()
	}
}

pub fn (state &State) focus_handle(mut host Host) Entity { return host.focus_handle(&state.view) }

pub fn (selector &ToolchainSelector) focus_handle(mut host Host) Entity {
	return selector.state.focus_handle(mut host)
}

pub fn new_add_toolchain_state(project Entity, language_name SharedText, root_path ProjectPath, parent WeakEntity, mut host Host) !Entity {
	worktree := host.worktree(&project, root_path.worktree_id) or { return error('Could not find worktree') }
	identity := host.new_identity(.add_toolchain)
	mut browser := create_path_browser_delegate(project.clone(), root_path.worktree_id, identity.downgrade(), mut host)
	style := host.path_style(&project)
	picker := host.new_path_picker(host.new_identity(.path_picker), browser.delegates.pop())
	host.set_picker_query(&picker, host.path_lossy(&worktree.abs_path) + style.primary_separator())
	subscription := host.subscribe_path_dismiss(&picker, identity.downgrade())
	input := wait_for_path(browser.receivers.pop(), identity.downgrade())
	state := AddToolchainState{
		identity:           identity.downgrade()
		kind:               .path
		paths:              [PathState{ picker: picker, subscription: subscription, input: input }]
		project:            project
		language_name:      language_name
		root_path:          root_path
		weak:               parent
		worktree_root_path: worktree.abs_path.clone()
	}
	view := host.new_add_view(identity, state)
	host.schedule_add_poll(view.downgrade())
	return view
}

/// Directory that `./` and `../` resolve against in the path browser: the root of the
/// worktree the toolchain is added for, or its parent directory when that root is a file.
pub fn path_browser_base(project &Entity, worktree_id u64, mut host Host) ?AbsPath {
	worktree := host.worktree(project, worktree_id) or { return none }
	if worktree.root_entry_is_file {
		return host.path_parent(&worktree.abs_path, host.path_style(project))
	}
	return worktree.abs_path.clone()
}

pub fn create_path_browser_delegate(project Entity, worktree_id u64, owner WeakEntity, mut host Host) PathBrowser {
	mut channel := host.one_shot()
	relative_to := path_browser_base(&project, worktree_id, mut host) or {
		host.current_dir() or { host.path_from_string('.') }
	}
	return PathBrowser{ delegates: [PathBrowserDelegate{ sender: channel.senders.pop(), project: project, multiple: false, relative_to: relative_to, show_hidden: true, footer: owner }], receivers: [channel.receivers.pop()] }
}

pub fn path_picker_dismissed(mut host Host) { host.stop_propagation() }

pub fn (state &AddToolchainState) focus_handle(mut host Host) Entity {
	return if state.kind == .path {
		host.focus_handle(&state.paths[0].picker)
	} else {
		host.focus_handle(&state.names[0].editor)
	}
}

pub fn (mut state AddToolchainState) select_scope(scope ToolchainScope, mut host Host) {
	if state.kind != .name { return }
	state.names[0].scope_picker.selected_scope = scope
	if mut owner := state.identity.upgrade() {
		host.notify(owner.get())
		owner.drop()
	}
}

pub fn (mut state AddToolchainState) confirm_toolchain(mut host Host) {
	if state.kind != .name { return }
	text := host.editor_text(&state.names[0].editor)
	if text.len == 0 { return }
	state.names[0].toolchain.name = shared_text(text)
	host.add_toolchain(&state.project, state.names[0].toolchain.clone(), state.names[0].scope_picker.selected_scope.clone())
	if mut selector := state.weak.upgrade() {
		host.update_selector(selector.get(), SelectorUpdate{ kind: .reset_search }) or {}
		selector.drop()
	}
}
