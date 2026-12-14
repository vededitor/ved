// SPDX-License-Identifier: GPL-3.0-or-later
module recentprojects

pub struct WslPath implements IClone {
pub:
	distro string
	path   Path
}

pub struct WslConnection implements IClone {
pub:
	distro_name string
	user        Text
	projects    [][]Path
}

pub struct WslSettingsUpdate implements Owned {
pub:
	filesystem  Entity
	distro_name string
	user        Text
}

pub fn (update &WslSettingsUpdate) apply(mut connections []WslConnection) {
	for connection in connections {
		if connection.distro_name == update.distro_name && connection.user == update.user { return }
	}
	connections << WslConnection{ distro_name: update.distro_name.clone(), user: update.user.clone() }
}

pub fn add_wsl_distro(host &Host, filesystem Entity, connection &Connection) ! {
	update := WslSettingsUpdate{ filesystem: filesystem, distro_name: connection.distro_name.clone(), user: connection.user.clone() }
	core := host.core.get()
	core.api.update_wsl_settings(core.id, update)!
}

pub struct GlobalAction implements IClone {
pub:
	action                   Action
	create_new_window        ?bool
	from_existing_connection bool
	connection               Connection
	paths                    []Path
}

pub struct GlobalDeferred implements Owned {
pub:
	host   Host
	action GlobalAction
	window u64
}

pub fn (job &GlobalDeferred) run() ! {
	core := job.host.core.get()
	window := core.api.window_for_handle(core.id, job.window)!
	if window.multi_workspace != ?u64(job.window) { return }
	if id := window.active_workspace {
		workspace := retain_entity(&job.host, .workspace, id)!
		open_recent_in_workspace(&job.host, &workspace, &job.action, window.groups.clone(), window.active_modal)!
	}
}

pub enum ExternalModalKind {
	remote
	wsl
	dev_container
	wsl_paths
}

pub struct DevContainerContext implements IClone {
pub:
	configs         []Path
	encoded_context string
}

pub struct ExternalModal implements Owned {
pub:
	kind              ExternalModalKind
	create_new_window bool
	workspace         WeakEntity
	filesystem        []Entity
	app_state         []Entity
	paths             []Path
	dev_container     DevContainerContext
}

// init registers retained, capture-free entry points. GlobalAction values own the
// cloned Rust action payload until dispatch/deferral has completed.
pub enum RegistrationKind {
	action
	disconnected_overlay
	workspace_observer
	worktree_updates
}

pub struct Registration implements Owned {
pub:
	host       Host
	kind       RegistrationKind
	action     Action
	is_windows bool
	workspace  []WeakEntity
	project_id u64
}

pub fn (registration &Registration) dispatch(action GlobalAction) ! {
	if registration.kind != .action || action.action != registration.action {
		return error('action does not match registered handler')
	}
	dispatch_global(&registration.host, action, registration.is_windows)!
}

pub fn init(host &Host, is_windows bool) ! {
	core := host.core.get()
	for action in [Action.open_recent, .open_remote, .open_dev_container] {
		core.api.register(core.id, Registration{ host: host.clone(), kind: .action, action: action, is_windows: is_windows })!
	}
	if is_windows {
		for action in [Action.open_folder_in_wsl, .open_wsl, .open_wsl_path] {
			core.api.register(core.id, Registration{ host: host.clone(), kind: .action, action: action, is_windows: true })!
		}
	}
	core.api.register(core.id, Registration{ host: host.clone(), kind: .disconnected_overlay })!
	// Subscribe to worktree additions so projects can suggest a dev container.
	core.api.register(core.id, Registration{ host: host.clone(), kind: .workspace_observer })!
}

pub fn workspace_created(host &Host, workspace &Entity, has_window bool) ! {
	if !has_window { return }
	current := workspace_snapshot(host, workspace)!
	// --dev-container worktrees may scan before this observer is installed, so
	// their entry updates cannot be relied upon to initiate the CLI auto-open.
	if current.open_in_dev_container {
		notice(host, Notice{ kind: .open_dev_container_cli, target: workspace.id() })!
	}
	core := host.core.get()
	core.api.register(core.id, Registration{ host: host.clone(), kind: .worktree_updates, workspace: [workspace.downgrade()!], project_id: current.project_id })!
}

pub fn worktree_updated(host &Host, workspace &Entity, worktree_id u64, updated_entries []Path) ! {
	notice(host, Notice{ kind: .suggest_dev_container, target: workspace.id(), value: worktree_id, paths: updated_entries })!
}

fn open_recent_in_workspace(host &Host, workspace &Entity, action &GlobalAction, groups []ProjectGroupKey, active_modal ?u64) ! {
	if picker := active_modal {
		notice(host, Notice{ kind: .cycle_selection, target: picker })!
		return
	}
	core := host.core.get()
	focus_id := core.api.workspace_focus(core.id, workspace.id())!
	focus := adopt_entity(host, .focus, focus_id)
	list := open(host, workspace, action.create_new_window, groups, focus)!
	core.api.install_recent_modal(core.id, list)!
}

pub fn dispatch_global(host &Host, action GlobalAction, is_windows bool) ! {
	core := host.core.get()
	if action.action == .open_recent {
		window := window_snapshot(host)!
		if handle := window.multi_workspace {
			core.api.defer_global(core.id, GlobalDeferred{ host: host.clone(), action: action.clone(), window: handle })!
			return
		}
	}
	mut new_window := false
	if action.action in [.open_remote, .open_wsl, .open_folder_in_wsl] {
		new_window = action.create_new_window or { default_open_in_new_window(default_behavior(host)!) }
	}
	id := core.api.active_or_new_workspace(core.id)!
	workspace := adopt_entity(host, .workspace, id)
	match action.action {
		.open_recent {
			window := window_snapshot(host)!
			open_recent_in_workspace(host, &workspace, &action, []ProjectGroupKey{}, window.active_modal)!
		}
		.open_remote {
			if action.from_existing_connection {
				notice(host, Notice{ kind: .propagate })!
				return
			}
			current := workspace_snapshot(host, &workspace)!
			fs := retain_entity(host, .filesystem, current.fs_id)!
			core.api.open_external_modal(core.id, ExternalModal{ kind: .remote, create_new_window: new_window, workspace: workspace.downgrade()!, filesystem: [fs] })!
		}
		.open_dev_container {
			current := workspace_snapshot(host, &workspace)!
			if !current.is_local {
				detach_operation(host, Operation{ kind: .prompt_critical, prompt: 'Cannot open Dev Container from remote project', buttons: ['OK'] }, '', false)!
				return
			}
			fs := retain_entity(host, .filesystem, current.fs_id)!
			app := retain_entity(host, .app_state, current.app_state_id)!
			context := core.api.dev_container_context(core.id, workspace.id())!
			core.api.open_external_modal(core.id, ExternalModal{ kind: .dev_container, workspace: workspace.downgrade()!, filesystem: [fs], app_state: [app], dev_container: context })!
		}
		.open_wsl {
			if !is_windows { return error('OpenWsl is registered only on Windows') }
			current := workspace_snapshot(host, &workspace)!
			fs := retain_entity(host, .filesystem, current.fs_id)!
			core.api.open_external_modal(core.id, ExternalModal{ kind: .wsl, create_new_window: new_window, workspace: workspace.downgrade()!, filesystem: [fs] })!
		}
		.open_wsl_path {
			if !is_windows { return error('OpenWslPath is registered only on Windows') }
			current := workspace_snapshot(host, &workspace)!
			fs := retain_entity(host, .filesystem, current.fs_id)!
			add_wsl_distro(host, fs, &action.connection)!
			app := retain_entity(host, .app_state, current.app_state_id)!
			behavior := default_behavior(host)!
			window := window_snapshot(host)!
			request_window := if behavior == .existing_window {
				window.multi_workspace
			} else {
				none
			}
			detach_operation(host, Operation{ kind: .open_remote, connection: action.connection.clone(), paths: action.paths.clone(), window: request_window, captures: [app] }, '', false)!
		}
		.open_folder_in_wsl {
			if !is_windows { return error('OpenFolderInWsl is registered only on Windows') }
			current := workspace_snapshot(host, &workspace)!
			window := window_snapshot(host)!
			project := retain_entity(host, .project, current.project_id)!
			fs := retain_entity(host, .filesystem, current.fs_id)!
			app := retain_entity(host, .app_state, current.app_state_id)!
			task := start_task(host, Operation{
				kind:        .prompt_paths
				workspace:   workspace.id()
				files:       true
				directories: true
				multiple:    false
				captures:    [
					project,
					fs,
				]
			})!
			job := WslFolderJob{ task: task, workspace: workspace.downgrade()!, app_state: app, window: window.multi_workspace, create_new_window: new_window }
			core.api.enqueue_wsl_folder(core.id, job)!
		}
		else { return error('not a recent-project global action') }
	}
}

pub struct WslFolderJob implements Owned {
pub mut:
	task Task
pub:
	workspace         WeakEntity
	app_state         Entity
	window            ?u64
	create_new_window bool
}

pub fn (mut job WslFolderJob) run() ! {
	host := job.task.host.clone()
	core := host.core.get()
	reply := job.task.wait() or {
		notice(&host, Notice{ kind: .log_error, text: err.msg() })!
		return
	}
	if reply.cancelled { return }
	for p in reply.paths {
		if wsl := core.api.wsl_path(core.id, &p) {
			// Native RemoteConnectionOptions construction preserves its full external value.
			connection := core.api.new_wsl_connection(core.id, &wsl.distro)!
			detach_operation(&host, Operation{
				kind:       .open_remote
				connection: connection
				paths:      [wsl.path.clone()]
				window:     if job.create_new_window {
					none
				} else {
					job.window
				}
				captures:   [job.app_state.clone()]
			}, '', false)!
			return
		}
	}
	mut paths := []Path{}
	for p in reply.paths { if mapped := core.api.local_to_wsl(core.id, &p) { paths << mapped } }
	if paths.len == 0 {
		detach_operation(&host, Operation{ kind: .prompt_critical, prompt: 'Invalid path', message: 'Invalid path specified when trying to open a folder inside WSL.\n\nPlease note that Zed currently does not support opening network share folders inside wsl.\n', buttons: ['OK'] }, '', false)!
		return
	}
	if _ := job.workspace.upgrade() {
		core.api.open_external_modal(core.id, ExternalModal{ kind: .wsl_paths, workspace: job.workspace.clone(), paths: paths, create_new_window: job.create_new_window })!
	}
}
