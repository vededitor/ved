// SPDX-License-Identifier: GPL-3.0-or-later
module titlebar

import sync.arc

pub fn init(host &Host) {
	host.platform_init()
	update_layout_action_filter(host)
	host.detach(host.observe(.global_layout, &Resource{}, &Window{}))
	host.detach(host.observe(.workspace_new, &Resource{}, &Window{}))
}

pub fn on_workspace_created(workspace &arc.Arc[titlebar.Resource], window ?Window, host &Host) {
	w := window or { return }
	host.set_window_tabs(workspace.get(), host.new_window_tabs())
	apply_title_bar_visibility(workspace, &w, host)
	host.detach(host.observe(.global_visibility, workspace.get(), &w))
	host.detach(host.observe(.window_bounds, workspace.get(), &w))
	for action in [ActionKind.classic_layout, .agentic_layout, .simulate_update] {
		host.register_action(workspace.get(), action)
	}
	if host.platform() != .mac {
		for action in [ActionKind.open_application_menu, .activate_menu_right, .activate_menu_left] {
			host.register_action(workspace.get(), action)
		}
	}
}

pub fn on_workspace_action(workspace &Resource, action &RegisteredAction, window &Window, host &Host) {
	if action.kind == .classic_layout {
		set_window_layout(.editor, host)
		return
	}
	if action.kind == .agentic_layout {
		set_window_layout(.agent, host)
		return
	}
	if bar := host.titlebar_item(workspace) {
		host.update_titlebar_action(bar.get(), action, window)
		drop_owned(bar)
	}
}

pub fn (mut bar TitleBar) on_registered_action(action &RegisteredAction, window &Window, host &Host) {
	if action.kind == .simulate_update {
		bar.toggle_update_simulation(host)
		return
	}
	if action.kind in [.open_application_menu, .activate_menu_right, .activate_menu_left] && bar.application_menu.len > 0 {
		host.application_menu_action(bar.application_menu[0].get(), action.kind, &action.menu_name, window)
	}
}

pub fn apply_title_bar_visibility(workspace &arc.Arc[titlebar.Resource], window &Window, host &Host) {
	visible := host.titlebar_visible(window)
	if !visible {
		host.clear_titlebar(workspace.get(), window)
	} else {
		if item := host.titlebar_item(workspace.get()) {
			drop_owned(item)
		} else {
			mut multi := []arc.Weak[titlebar.Resource]{}
			if mw := host.workspace_multi(workspace.get()) { multi << mw }
			host.set_titlebar(workspace.get(), new_titlebar('title-bar', workspace, multi, window, host), window)
		}
	}
	if host.platform() == .mac { host.native_titlebar_visibility(window, visible) }
}

// Hides or shows the panel layout actions in the command palette based on
// whether AI is currently disabled.
pub fn update_layout_action_filter(host &Host) { host.filter_layout_actions(host.disable_ai()) }

pub fn set_window_layout(layout WindowLayout, host &Host) {
	task := host.set_layout(layout, host.global_fs())
	drop_owned(task)
}

pub fn new_titlebar(id string, workspace &arc.Arc[titlebar.Resource], multi_workspace []arc.Weak[titlebar.Resource], window &Window, host &Host) TitleBar {
	data := host.workspace_data(workspace.get())
	active_call := host.active_call()
	mut menu := []arc.Arc[titlebar.Resource]{}
	if host.platform() != .mac || host.cross_platform_menu() {
		menu << host.new_application_menu(window)
	}
	mut subscriptions := []Resource{}
	subscriptions << host.observe(.workspace, workspace.get(), window)
	subscriptions << host.observe(.active_call, active_call.get(), window)
	subscriptions << host.observe(.git_store, data.git_store.get(), window)
	subscriptions << host.observe(.user_store, data.user_store.get(), window)
	subscriptions << host.observe(.workspace_events, workspace.get(), window)
	subscriptions << host.observe(.button_layout, &Resource{}, window)
	if trusted := host.trusted_worktrees() {
		subscriptions << host.observe(.trusted_worktrees, trusted.get(), window)
		drop_owned(trusted)
	}
	update_version := host.new_update_version()
	platform_titlebar := host.new_platform_titlebar(&id, &multi_workspace)
	drop_owned(active_call)
	mut bar := TitleBar{ owner: host.new_owner(), platform_titlebar: platform_titlebar, application_menu: menu, workspace: workspace.downgrade(), multi_workspace: multi_workspace, project: data.project.clone(), user_store: data.user_store.clone(), client: data.client.clone(), subscriptions: subscriptions, update_version: update_version, screen_share_popover_handle: host.new_popover_handle() }
	bar.observe_diagnostics(host)
	return bar
}

pub fn (mut bar TitleBar) on_observed(kind ObserveKind, event ObservedEvent, host &Host) {
	match kind {
		.active_call { bar.active_call_changed(host) }
		.git_store {
			if event in [.active_repository_changed, .repository_updated_status] { host.notify() }
		}
		.workspace_events {
			if event == .worktree_creation_changed { host.notify() }
		}
		.workspace, .user_store, .button_layout, .trusted_worktrees, .diagnostics { host.notify() }
		.global_layout { update_layout_action_filter(host) }
		else {}
	}
}

pub fn (bar &TitleBar) worktree_count(host &Host) int {
	snapshot := host.project_snapshot(bar.project.get())
	return snapshot.worktrees.len
}

pub fn (mut bar TitleBar) toggle_update_simulation(host &Host) {
	host.update_simulation(bar.update_version.get())
	host.notify()
}

pub fn (mut bar TitleBar) active_call_changed(host &Host) {
	bar.observe_diagnostics(host)
	host.notify()
}

pub fn (mut bar TitleBar) observe_diagnostics(host &Host) {
	if diagnostics := host.diagnostics() {
		bar.diagnostics_subscription = [host.observe(.diagnostics, diagnostics.get(), &Window{})]
		drop_owned(diagnostics)
	} else {
		bar.diagnostics_subscription = []Resource{}
	}
}

pub fn (bar &TitleBar) share_project(host &Host) {
	active_call := host.active_call()
	task := host.share(active_call.get(), bar.project.clone())
	drop_owned(active_call)
	host.spawn_native(NativeJob{ kind: .share, task: task })
}

pub fn (bar &TitleBar) unshare_project(host &Host) {
	active_call := host.active_call()
	defer { drop_owned(active_call) }
	host.unshare(active_call.get(), bar.project.clone()) or {
		message := err.msg()
		host.log_error(&message)
	}
}

pub fn (job &NativeJob) finish(host &Host) {
	host.await_unit(&job.task) or {
		message := err.msg()
		if job.kind == .share {
			host.log_error(&message)
		} else if job.workspace.len > 0 {
			host.notify_workspace_error(&job.workspace[0], &message)
		}
	}
}

pub fn (job &SignInJob) run(host &Host) {
	host.sign_in(job.client.get(), true) or {
		message := err.msg()
		host.notify_workspace_error(&job.workspace, &message)
	}
}
