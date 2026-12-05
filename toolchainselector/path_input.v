// SPDX-License-Identifier: GPL-3.0-or-later
module toolchainselector

pub struct WaitForPath implements Owned {
pub:
	owner WeakEntity @[required]
pub mut:
	receivers []Entity
	complete  bool
}

pub struct ResolvePath implements Owned {
pub:
	owner         WeakEntity @[required]
	path          AbsPath    @[required]
	root_path     ProjectPath
	language_name SharedText
	project       Entity @[required]
pub mut:
	tasks    []Entity
	complete bool
}

pub fn wait_for_path(receiver Entity, owner WeakEntity) PathInputState {
	return PathInputState{ kind: .waiting, waiting: [WaitForPath{ owner: owner, receivers: [receiver] }] }
}

pub fn resolve_path(path AbsPath, root_path ProjectPath, language_name SharedText, project Entity, owner WeakEntity) PathInputState {
	return PathInputState{ kind: .resolving, resolving: [ResolvePath{ owner: owner, path: path, root_path: root_path, language_name: language_name, project: project }] }
}

pub fn (mut state AddToolchainState) poll_path(mut host Host) bool {
	if state.kind != .path { return true }
	if state.paths[0].input.kind == .waiting {
		if state.paths[0].input.waiting[0].complete { return true }
		mut result := host.poll_paths(&state.paths[0].input.waiting[0].receivers[0])
		defer { result.release() }
		if result.state == .pending { return false }
		state.paths[0].input.waiting[0].receivers = []Entity{}
		state.paths[0].input.waiting[0].complete = true
		if result.state == .failed {
			host.log_error(result.error.clone())
			return true
		}
		if result.paths.len == 0 { return true }
		state.apply_selected_path(&result, mut host)
		return state.paths[0].input.kind != .resolving
	}
	if state.paths[0].input.resolving[0].complete { return true }
	if state.paths[0].input.resolving[0].tasks.len == 0 {
		request := state.begin_resolution(mut host)
		state.paths[0].input.resolving[0].tasks = [request]
	}
	mut result := host.poll_resolve_toolchain(&state.paths[0].input.resolving[0].tasks[0])
	defer { result.release() }
	if result.state == .pending { return false }
	state.apply_resolution(&result, mut host)
	return state.kind == .name || (state.paths.len > 0 && state.paths[0].input.kind == .resolving && state.paths[0].input.resolving[0].complete)
}

fn (state &AddToolchainState) begin_resolution(mut host Host) Entity {
	resolve := &state.paths[0].input.resolving[0]
	return host.begin_resolve_toolchain(&resolve.project, resolve.path.clone(), resolve.language_name.clone())
}

fn (mut state AddToolchainState) apply_selected_path(result &PathPoll, mut host Host) {
	mut owner := state.paths[0].input.waiting[0].owner.upgrade() or { return }
	defer { owner.drop() }
	if state.kind != .path || state.paths[0].input.kind != .waiting { return }
	state.paths[0].error = []SharedText{}
	state.paths[0].input = resolve_path(result.paths[0].clone(), state.root_path.clone(), state.language_name.clone(), state.project.clone(), state.identity.clone())
	host.schedule_add_poll(state.identity.clone())
}

fn (mut state AddToolchainState) apply_resolution(result &ToolchainPoll, mut host Host) {
	if result.state == .failed {
		// Go back to the path input state
		mut owner := state.paths[0].input.resolving[0].owner.upgrade() or {
			state.paths[0].input.resolving[0].tasks = []Entity{}
			state.paths[0].input.resolving[0].complete = true
			return
		}
		defer { owner.drop() }
		if state.kind == .path && state.paths[0].input.kind == .resolving {
			query := host.path_lossy(&state.paths[0].input.resolving[0].path)
			state.paths[0].error = [shared_text(result.error.clone())]
			mut browser := create_path_browser_delegate(state.project.clone(), state.root_path.worktree_id, state.identity.clone(), mut host)
			host.replace_path_picker(&state.paths[0].picker, browser.delegates.pop())
			host.set_picker_query(&state.paths[0].picker, query)
			state.paths[0].input = wait_for_path(browser.receivers.pop(), state.identity.clone())
			mut focus := state.focus_handle(mut host)
			host.focus(&focus)
			focus.drop()
			host.schedule_add_poll(state.identity.clone())
		}
		return
	}
	state.finish_resolution(result, mut host)
}

fn (mut state AddToolchainState) finish_resolution(result &ToolchainPoll, mut host Host) {
	toolchain := &result.values[0]
	mut scope := global_scope()
	defer { scope.drop() }
	resolved_path := host.find_project_path(&state.paths[0].input.resolving[0].project, &toolchain.path)
	// Suggest a default scope based on the applicability.
	if mut path := resolved_path {
		defer { path.drop() }
		if !state.paths[0].input.resolving[0].root_path.path.is_empty() && host.project_path_starts_with(&path, &state.paths[0].input.resolving[0].root_path) {
			mut worktree := host.worktree(&state.paths[0].input.resolving[0].project, state.paths[0].input.resolving[0].root_path.worktree_id) or {
				// The source's contextual error is consumed by maybe! without
				// changing the resolving variant or publishing a form error.
				state.paths[0].input.resolving[0].tasks = []Entity{}
				state.paths[0].input.resolving[0].complete = true
				return
			}
			defer { worktree.drop() }
			scope = subproject_scope(&worktree.abs_path, &state.paths[0].input.resolving[0].root_path.path)
		} else {
			scope = project_scope()
		}
	} else {
		// This path lies outside of the project.
		scope = global_scope()
	}
	mut owner := state.paths[0].input.resolving[0].owner.upgrade() or {
		state.paths[0].input.resolving[0].tasks = []Entity{}
		state.paths[0].input.resolving[0].complete = true
		return
	}
	defer { owner.drop() }
	scope_picker := ScopePickerState{
		entries:        [
			host.new_focus(),
			host.new_focus(),
			host.new_focus(),
		]
		selected_scope: scope.clone()
	}
	name_state := NameState{ toolchain: toolchain.clone(), editor: host.new_single_line_editor(toolchain.name.text()), scope_picker: scope_picker }
	state.names = [name_state]
	state.paths = []PathState{}
	state.kind = .name
	mut focus := state.focus_handle(mut host)
	host.focus(&focus)
	focus.drop()
}
