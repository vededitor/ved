// SPDX-License-Identifier: GPL-3.0-or-later
module recentprojects

pub enum PendingKind {
	initial_load
	delete_recent
	add_paths
}

pub struct PendingJob implements Owned {
pub mut:
	task Task
pub:
	kind          PendingKind
	picker        WeakEntity
	deleted_index int
}

pub struct Completion implements Owned {
pub:
	kind          PendingKind
	picker        WeakEntity
	workspaces    []RecentWorkspace
	deleted_ids   []i64
	deleted_index int
}

// The host executor runs this V continuation after its native receiver is ready.
// Source-level DB ordering and error policy live here, not in the host adapter.
pub fn (mut job PendingJob) run() !Completion {
	host := job.task.host.clone()
	mut reply := job.task.wait() or {
		if job.kind != .add_paths { notice(&host, Notice{ kind: .log_error, text: err.msg() })! }
		OperationReply{}
	}
	mut deleted := []i64{}
	if job.kind == .delete_recent {
		deleted = reply.deleted_ids.clone()
		mut refresh := start_task(&host, Operation{ kind: .load_recent, captures: job.task.operation.captures.clone() })!
		// The refresh after deletion deliberately defaults on errors without logging.
		reply = refresh.wait() or { OperationReply{} }
	}
	return Completion{
		kind:          job.kind
		picker:        job.picker.clone()
		workspaces:    reply.workspaces.clone()
		deleted_ids:   deleted
		deleted_index: job.deleted_index
	}
}

pub struct RecentProjects implements Owned {
	host Host
pub:
	picker Entity
pub mut:
	delegate RecentProjectsDelegate
mut:
	subscriptions []Subscription
}

pub fn new_recent_projects(host &Host, delegate RecentProjectsDelegate, filesystem []Entity, rem_width f32) !RecentProjects {
	core := host.core.get()
	identity := core.api.create_picker(core.id, rem_width, true, true)!
	picker := adopt_entity(host, .picker, identity.picker)
	focus := adopt_entity(host, .focus, identity.focus)
	mut state := delegate
	state.focus = focus
	mut subscriptions := [subscribe(host, picker.id(), .dismissal)!]
	if state.style == .popover { subscriptions << subscribe(host, picker.id(), .focus_out)! }
	// Do not block the UI on the database: the detached job owns the filesystem
	// and replaces the workspace list only once the async query has completed.
	if filesystem.len > 0 {
		task := start_task(host, Operation{ kind: .load_recent, captures: filesystem })!
		job := PendingJob{ task: task, kind: .initial_load, picker: picker.downgrade()! }
		core.api.enqueue_pending(core.id, job)!
	}
	return RecentProjects{ host: host.clone(), picker: picker, delegate: state, subscriptions: subscriptions }
}

pub fn open(host &Host, workspace &Entity, create_new_window ?bool, groups []ProjectGroupKey, focus Entity) !RecentProjects {
	current := workspace_snapshot(host, workspace)!
	folders := get_open_folders(host, &current)!
	filesystem := retain_entity(host, .filesystem, current.fs_id)!
	new_window := create_new_window or { default_open_in_new_window(default_behavior(host)!) }
	delegate := new_delegate(workspace.downgrade()!, new_window, focus, folders, groups, .modal)
	list := new_recent_projects(host, delegate, [filesystem], 42)!
	notice(host, Notice{ kind: .toggle_modal, target: workspace.id(), value: list.picker.id() })!
	return list
}

pub fn popover(host &Host, workspace WeakEntity, groups []ProjectGroupKey, create_new_window ?bool, focus Entity) !RecentProjects {
	mut folders := []OpenFolderEntry{}
	mut filesystem := []Entity{}
	if strong := workspace.upgrade() {
		current := workspace_snapshot(host, &strong)!
		folders = get_open_folders(host, &current)!
		filesystem << retain_entity(host, .filesystem, current.fs_id)!
	}
	new_window := create_new_window or { default_open_in_new_window(default_behavior(host)!) }
	delegate := new_delegate(workspace, new_window, focus, folders, groups, .popover)
	list := new_recent_projects(host, delegate, filesystem, 20)!
	notice(host, Notice{ kind: .focus, target: list.delegate.focus.id() })!
	return list
}

pub fn (list &RecentProjects) on_before_dismiss() !bool {
	core := list.host.core.get()
	state := core.api.menu_state(core.id, list.picker.id())!
	return !state.focused
}

pub fn (list &RecentProjects) on_focus_out() ! {
	core := list.host.core.get()
	state := core.api.menu_state(core.id, list.picker.id())!
	if !state.focused {
		notice(&list.host, Notice{ kind: .dismiss, target: list.picker.id() })!
	}
}

pub fn (list &RecentProjects) on_picker_dismiss() ! {
	notice(&list.host, Notice{ kind: .dismiss, target: list.picker.id() })!
}

pub fn (list &RecentProjects) focus_handle() Entity { return list.delegate.focus.clone() }

pub fn (list &RecentProjects) render() RenderPlan {
	return RenderPlan{ picker: list.picker.clone() }
}

pub fn (mut list RecentProjects) handle_toggle_open_menu() ! {
	core := list.host.core.get()
	state := core.api.menu_state(core.id, list.picker.id())!
	if state.deployed {
		notice(&list.host, Notice{ kind: .hide_menu, target: list.picker.id() })!
	} else {
		notice(&list.host, Notice{ kind: .show_menu, target: list.picker.id() })!
	}
}

fn current_snapshot(host &Host, weak &WeakEntity) !WorkspaceSnapshot {
	if workspace := weak.upgrade() { return workspace_snapshot(host, &workspace) }
	return WorkspaceSnapshot{}
}

pub fn (mut list RecentProjects) refresh_matches() ! {
	current := current_snapshot(&list.host, &list.delegate.workspace)!
	query := list.delegate.query.clone()
	list.delegate.update_matches(&list.host, query, &current)!
}

pub fn (mut list RecentProjects) apply_completion(completion Completion, scrolled_to_end bool) ! {
	// A native weak upgrade must preserve identity and generation, preventing a
	// completion from mutating a recycled picker or reviving a closed modal.
	picker := completion.picker.upgrade() or { return }
	if picker.id() != list.picker.id() {
		return error('recent-project completion belongs to another picker')
	}
	match completion.kind {
		.initial_load {
			list.delegate.set_workspaces(completion.workspaces.clone())
			list.refresh_matches()!
		}
		.add_paths {
			workspace := list.delegate.workspace.upgrade() or { return }
			current := workspace_snapshot(&list.host, &workspace)!
			list.delegate.open_folders = get_open_folders(&list.host, &current)!
			query := list.delegate.query.clone()
			list.delegate.update_matches(&list.host, query, &current)!
		}
		.delete_recent {
			current := current_snapshot(&list.host, &list.delegate.workspace)!
			list.delegate.update_picker_after_recent_project_deletion(&list.host, completion.deleted_index,
				completion.workspaces.clone(), &current, scrolled_to_end, list.picker.id())!
			// Deleting recent projects updates HistoryManager. Opening one does not
			// emit this update: workspace.load_workspace already handles that path.
			for id in completion.deleted_ids {
				notice(&list.host, Notice{ kind: .delete_history, ids: [id] })!
			}
		}
	}
}

pub fn (mut list RecentProjects) handle_remove_selected() ! {
	index := list.delegate.selected
	if index < 0 || index >= list.delegate.filtered_entries.len { return }
	entry := list.delegate.filtered_entries[index].clone()
	match entry.kind {
		.open_folder {
			if entry.index >= 0 && entry.index < list.delegate.open_folders.len {
				id := list.delegate.open_folders[entry.index].worktree_id
				list.remove_open_folder(id)!
			}
		}
		.project_group {
			if entry.hit.candidate_id >= 0 && entry.hit.candidate_id < list.delegate.window_project_groups.len {
				key := list.delegate.window_project_groups[entry.hit.candidate_id].clone()
				list.delegate.remove_project_group(&list.host, key)!
				list.refresh_matches()!
			}
		}
		.recent_project { list.delete_recent_project(index)! }
		.header {}
	}
}

pub fn (mut list RecentProjects) handle_add_to_workspace() ! {
	index := list.delegate.selected
	if index < 0 || index >= list.delegate.filtered_entries.len { return }
	entry := &list.delegate.filtered_entries[index]
	if entry.kind != .recent_project { return }
	id := entry.hit.candidate_id
	if id < 0 || id >= list.delegate.workspaces.len { return }
	if list.delegate.workspaces[id].connection.kind == .local {
		paths := list.delegate.workspaces[id].paths.clone()
		list.add_paths_to_project(paths)!
	}
}

pub fn (mut list RecentProjects) remove_open_folder(id u64) ! {
	workspace := list.delegate.workspace.upgrade() or { return }
	before := workspace_snapshot(&list.host, &workspace)!
	core := list.host.core.get()
	core.api.remove_worktree(core.id, workspace.id(), id)!
	after := workspace_snapshot(&list.host, &workspace)!
	for i, key in list.delegate.window_project_groups {
		if key == before.project_group_key {
			list.delegate.window_project_groups[i] = after.project_group_key.clone()
			break
		}
	}
	list.delegate.open_folders = get_open_folders(&list.host, &after)!
	query := list.delegate.query.clone()
	list.delegate.update_matches(&list.host, query, &after)!
}

pub fn (mut list RecentProjects) add_paths_to_project(paths []Path) ! {
	workspace := list.delegate.workspace.upgrade() or { return }
	task := start_task(&list.host, Operation{ kind: .open_paths, workspace: workspace.id(), paths: paths, visible_all: true, captures: [workspace.clone()] })!
	job := PendingJob{ kind: .add_paths, task: task, picker: list.picker.downgrade()! }
	core := list.host.core.get()
	core.api.enqueue_pending(core.id, job)!
}

pub fn (list &RecentProjects) delete_recent_project(index int) ! {
	if index < 0 || index >= list.delegate.filtered_entries.len { return }
	entry := &list.delegate.filtered_entries[index]
	if entry.kind != .recent_project { return }
	id := entry.hit.candidate_id
	if id < 0 || id >= list.delegate.workspaces.len { return }
	workspace := list.delegate.workspace.upgrade() or { return }
	current := workspace_snapshot(&list.host, &workspace)!
	fs := retain_entity(&list.host, .filesystem, current.fs_id)!
	task := start_task(&list.host, Operation{ kind: .delete_recent, recent: list.delegate.workspaces[id].clone(), captures: [fs] })!
	job := PendingJob{ kind: .delete_recent, task: task, picker: list.picker.downgrade()!, deleted_index: index }
	core := list.host.core.get()
	core.api.enqueue_pending(core.id, job)!
}

// This deferred value captures the actual key and modal workspace owner. The
// native scheduler invokes run() after the current entity update has returned.
pub enum DeferredKind {
	activate_group
	move_group
	remove_group
	open_local
}

pub struct Deferred implements Owned {
pub:
	host      Host
	kind      DeferredKind
	window    u64
	key       ProjectGroupKey
	paths     []Path
	workspace []Entity
}

pub fn (job &Deferred) run() ! {
	core := job.host.core.get()
	match job.kind {
		.activate_group {
			// Activate an already-loaded group first, preserving actual worktree
			// paths which may differ from the key's main-git-worktree paths.
			last_active := core.api.last_active_workspace(core.id, job.window, &job.key) or {
				notice(&job.host, Notice{ kind: .log_error, text: err.msg() })!
				OptionalId{}
			}
			if last_active.present {
				core.api.activate_workspace(core.id, job.window, last_active.value)!
			} else {
				window := core.api.window_for_handle(core.id, job.window)!
				modal_id := window.active_workspace or { return error('MultiWorkspace has no active workspace') }
				modal_workspace := retain_entity(&job.host, .workspace, modal_id)!
				detach_operation(&job.host, Operation{
					kind:       .find_or_create_group
					window:     job.window
					group:      job.key.clone()
					paths:      job.key.paths.clone()
					connection: job.key.host.clone()
					captures:   [modal_workspace]
				}, '', false)!
			}
		}
		.move_group {
			detach_operation(&job.host, Operation{ kind: .move_group, window: job.window, group: job.key.clone() }, '', false)!
		}
		.remove_group {
			detach_operation(&job.host, Operation{ kind: .remove_group, window: job.window, group: job.key.clone() }, '', false)!
		}
		.open_local {
			detach_operation(&job.host, Operation{ kind: .open_workspace, window: job.window, paths: job.paths.clone() }, '', false)!
		}
	}
}

fn defer_job(host &Host, job Deferred) ! {
	core := host.core.get()
	core.api.defer_job(core.id, job)!
}

pub fn move_project_group_to_new_window(host &Host, key &ProjectGroupKey) ! {
	window := window_snapshot(host)!
	if handle := window.multi_workspace {
		defer_job(host, Deferred{ host: host.clone(), kind: .move_group, window: handle, key: key.clone() })!
	}
}

pub fn (mut delegate RecentProjectsDelegate) remove_project_group(host &Host, key ProjectGroupKey) ! {
	window := window_snapshot(host)!
	if handle := window.multi_workspace {
		defer_job(host, Deferred{ host: host.clone(), kind: .remove_group, window: handle, key: key.clone() })!
	}
	mut retained := []ProjectGroupKey{}
	for item in delegate.window_project_groups { if item != key { retained << item.clone() } }
	delegate.window_project_groups = retained
}

pub fn open_local_project(host &Host, workspace &WeakEntity, new_window bool) ! {
	strong := workspace.upgrade() or { return }
	current := workspace_snapshot(host, &strong)!
	app_state := retain_entity(host, .app_state, current.app_state_id)!
	// workspace.prompt_for_open_path_and_open owns the prompt and open continuation.
	detach_operation(host, Operation{
		kind:              .prompt_and_open
		workspace:         strong.id()
		files:             true
		directories:       true
		multiple:          true
		create_new_window: new_window
		captures:          [strong.clone(), app_state]
	}, '', false)!
}

pub fn (mut delegate RecentProjectsDelegate) confirm(host &Host, secondary bool, picker_id u64) ! {
	if delegate.selected < 0 || delegate.selected >= delegate.filtered_entries.len { return }
	entry := delegate.filtered_entries[delegate.selected].clone()
	match entry.kind {
		.header {}
		.open_folder {
			if entry.index < 0 || entry.index >= delegate.open_folders.len { return }
			if workspace := delegate.workspace.upgrade() {
				core := host.core.get()
				core.api.set_active_repo(core.id, workspace.id(), delegate.open_folders[entry.index].worktree_id)!
			}
			notice(host, Notice{ kind: .dismiss, target: picker_id })!
		}
		.project_group {
			id := entry.hit.candidate_id
			if id < 0 || id >= delegate.window_project_groups.len { return }
			key := delegate.window_project_groups[id].clone()
			if secondary && key.host.kind == .local && delegate.window_project_groups.len >= 2 {
				move_project_group_to_new_window(host, &key)!
				notice(host, Notice{ kind: .dismiss, target: picker_id })!
				return
			}
			window := window_snapshot(host)!
			if handle := window.multi_workspace {
				defer_job(host, Deferred{ host: host.clone(), kind: .activate_group, window: handle, key: key.clone() })!
			}
			notice(host, Notice{ kind: .dismiss, target: picker_id })!
		}
		.recent_project {
			delegate.open_recent_projects(host, entry.hit.candidate_id, secondary, picker_id)!
		}
	}
}

pub fn (mut delegate RecentProjectsDelegate) open_recent_projects(host &Host, candidate int, secondary bool, picker_id u64) ! {
	workspace := delegate.workspace.upgrade() or { return }
	if candidate < 0 || candidate >= delegate.workspaces.len { return }
	recent := delegate.workspaces[candidate].clone()
	replace_window := delegate.create_new_window == secondary
	current := workspace_snapshot(host, &workspace)!
	if current.database_id != ?i64(recent.workspace_id) {
		window := window_snapshot(host)!
		if recent.connection.kind == .local {
			if replace_window {
				if handle := window.multi_workspace {
					defer_job(host, Deferred{ host: host.clone(), kind: .open_local, window: handle, paths: recent.paths.clone() })!
				}
			} else {
				detach_operation(host, Operation{ kind: .open_workspace, workspace: workspace.id(), paths: recent.paths.clone(), create_new_window: true, captures: [workspace.clone()] }, 'Failed to open project', true)!
			}
		} else {
			app_state := retain_entity(host, .app_state, current.app_state_id)!
			core := host.core.get()
			connection := if recent.connection.kind == .ssh {
				core.api.fill_ssh_options(core.id, &recent.connection)!
			} else {
				recent.connection.clone()
			}
			detach_operation(host, Operation{
				kind:       .open_remote
				paths:      recent.paths.clone()
				connection: connection
				window:     if replace_window { window.multi_workspace } else { none }
				captures:   [app_state]
			}, 'Failed to open project', true)!
		}
	}
	notice(host, Notice{ kind: .dismiss, target: picker_id })!
}
