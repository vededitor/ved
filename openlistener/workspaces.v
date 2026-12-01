// SPDX-License-Identifier: GPL-3.0-or-later
module openlistener

pub fn open_behavior_for_default_setting(host &Host) !OpenBehavior {
	reply := call(host, HostRequest{op: .cli_default_open_behavior})!
	return if reply.code == 0 { OpenBehavior.existing_window } else { OpenBehavior.prefer_new_window }
}
pub fn open_options_for_request(behavior BehaviorOption, location &Location, host &Host) !OpenOptions {
	mut selected := behavior.value
	if !behavior.present {
		setting := call(host, HostRequest{op: .default_open_behavior})!
		selected = if setting.code == 0 { OpenBehavior.existing_window } else { OpenBehavior.prefer_new_window }
	}
	return open_options_for_behavior(selected, location, host)!
}
pub fn open_options_for_behavior(behavior OpenBehavior, location &Location, host &Host) !OpenOptions {
	selected := if behavior == .default_behavior { open_behavior_for_default_setting(host)! } else { behavior }
	// If reuse flag is passed, open a new workspace in an existing window.
	mut requesting := []Native{}
	if selected == .reuse {
		reply := call(host, HostRequest{op: .windows_for_location, connection: location.remote.clone()})!
		if reply.handles.len > 0 { requesting << reply.handles[0].clone() }
	}
	return OpenOptions{
		workspace_matching: match selected {
			.always_new, .reuse { .no_match }
			.prefer_new_window { .match_subpaths }
			.add { .match_subdirectory }
			else { .match_exact }
		}
		add_dirs_to_sidebar: selected == .existing_window
		requesting_window: requesting
	}
}

// Resolves the CLI open behavior when no explicit open behavior flag was given.
// May prompt the user interactively on first run.
// Returns no override for absent windows, already visible paths, no directories,
// configured settings, a failed prompt send or a different/disconnected request.
pub fn resolve_open_behavior(paths &[]string, responses &Native, mut requests Receiver, host &Host) !BehaviorOption {
	windows := call(host, HostRequest{op: .all_windows})!
	mut has_existing_windows := false
	for window in windows.windows {
		if window.multi_workspace { has_existing_windows = true; break }
	}
	if !has_existing_windows { return BehaviorOption{} }
	if paths.len > 0 {
		if paths_in_existing_workspace(paths, host)! { return BehaviorOption{} }
		// FuturesUnordered starts every directory query before any() waits. A
		// native any-directory wait returns as soon as one true result is ready.
		mut tasks := []Native{cap: paths.len}
		for path in paths {
			query := call(host, HostRequest{op: .begin_is_directory, text: path.clone()})!
			tasks << one_handle(&query)!
		}
		directory := call(host, HostRequest{op: .any_directory, handles: tasks})!
		if !directory.boolean { return BehaviorOption{} }
	}
	settings := call(host, HostRequest{op: .load_settings}) or { HostReply{} }
	if settings.text.contains('cli_default_open_behavior') { return BehaviorOption{} }
	send_response(host, responses, CliResponse{kind: .prompt_open_behavior}) or { log_error(host, err.msg()); return BehaviorOption{} }
	received := requests.receive()
	if received.present && received.message.kind == .cli && received.message.cli.kind == .set_open_behavior {
		behavior := received.message.cli.behavior
		call(host, HostRequest{op: .save_cli_behavior, behavior: behavior})!
		return BehaviorOption{present: true, value: if behavior == .existing_window { OpenBehavior.existing_window } else { OpenBehavior.prefer_new_window }}
	}
	return BehaviorOption{}
}

fn paths_in_existing_workspace(paths &[]string, host &Host) !bool {
	// The complete source visibility loop runs inside one App::update. The
	// owned guard supplies a coherent foreground snapshot to every native read.
	begin := call(host, HostRequest{op: .begin_app_update})!
	update := one_handle(&begin)!
	candidates := call(host, HostRequest{op: .all_windows, handles: [update.clone()]})!
	for window in candidates.windows {
		if !window.multi_workspace { continue }
		workspaces := call(host, HostRequest{op: .window_workspaces, handles: [window.owner.clone(), update.clone()]}) or { continue }
		for workspace in workspaces.handles {
			visible := call(host, HostRequest{op: .project_visibility, handles: [workspace.clone(), update.clone()], texts: paths.clone()})!
			if visible.available { return true }
		}
	}
	return false
}

fn is_active_local_window(host &Host) !bool {
	begin := call(host, HostRequest{op: .begin_app_update})!
	update := one_handle(&begin)!
	active := call(host, HostRequest{op: .active_window, handles: [update.clone()]})!
	local_windows := call(host, HostRequest{op: .windows_for_location, handles: [update.clone()], connection: RemoteConnection{}})!
	if active.handles.len == 0 { return false }
	for window in local_windows.handles {
		if window.id == active.handles[0].id { return true }
	}
	return false
}

pub fn open_workspaces(request &CliRequest, behavior OpenBehavior, responses &Native, host &Host) ! {
	if request.paths.len == 0 && request.diff_paths.len == 0 && behavior != .always_new {
		call(host, HostRequest{op: .restore_workspace})!
		return
	}
	if request.paths.len == 0 && request.diff_paths.len == 0 {
		// If we have no paths to open, show the welcome screen if this is the first launch
		first_open := call(host, HostRequest{op: .first_open_missing}) or { HostReply{} }
		if first_open.boolean {
			call(host, HostRequest{op: .onboarding}) or { log_error(host, err.msg()) }
		} else {
			// If not the first launch, show an empty window with empty editor
			call(host, HostRequest{op: .open_new, options: OpenOptions{env_present: request.env_present, env: request.env.clone()}}) or { log_error(host, err.msg()) }
		}
		return
	}
	// If there are paths to open, open a workspace for each grouping of paths
	// This source revision constructs exactly one Local grouping. PathList is
	// a sibling type; its path normalization and order remain at that boundary.
	group := call(host, HostRequest{op: .path_list, texts: request.paths.clone()})!
	location := Location{}
	mut options := open_options_for_behavior(behavior, &location, host)!
	options.wait = request.wait
	options.env_present = request.env_present
	options.env = request.env.clone()
	options.open_in_dev_container = request.dev_container
	if open_local_workspace(group.texts.clone(), &request.diff_paths, request.diff_all, &options, &request.cwd, responses, host) {
		return error('failed to open a workspace')
	}
}

// Preserve the Remote arm of open_workspaces even though the pinned grouping
// currently creates only Local locations. Remote work is detached after launch.
pub fn open_remote_group(connection RemoteConnection, paths []string, options OpenOptions, host &Host) ! {
	mut filled := connection.clone()
	if filled.kind == .ssh {
		reply := call(host, HostRequest{op: .fill_remote_options, connection: filled.clone()})!
		filled = reply.connection.clone()
	}
	spawn remote_worker(host.clone(), filled, paths, options)
}
fn remote_worker(host Host, connection RemoteConnection, paths []string, options OpenOptions) {
	call(&host, HostRequest{op: .open_remote, connection: connection, texts: paths, options: options}) or { log_error(&host, err.msg()) }
}

pub fn open_local_workspace(workspace_paths []string, diff_paths &[]DiffPair, diff_all bool, open_config &OpenOptions, cwd &Text, responses &Native, host &Host) bool {
	user_provided_paths := workspace_paths.len > 0
	mut paths := workspace_paths.clone()
	// When only diff paths are provided (no regular paths), add the CLI's
	// working directory so the workspace opens with the right context.
	// Note: must use the CLI process's cwd (forwarded via `cli_cwd`), not
	// `std::env::current_dir()`, since the Zed app process's cwd is typically
	// `/` on macOS bundles or the launch dir of an already-running instance.
	if !user_provided_paths && diff_paths.len > 0 && cwd.present {
		// Avoid adding cwd as a root to the focused window with `--add`.
		// Without a focused local window, retain cwd for workspace matching.
		mut add_to_active_window := false
		if open_config.workspace_matching == .match_subdirectory {
			add_to_active_window = is_active_local_window(host) or { log_error(host, err.msg()); return true }
		}
		if !add_to_active_window { paths << cwd.value.clone() }
	}
	positions := derive_paths_with_position(host, &paths) or {
		log_error(host, err.msg())
		send_logged(host, responses, CliResponse{kind: .stderr, message: err.msg()})
		return true
	}
	mut opened := open_paths_with_positions(&positions, diff_paths, diff_all, open_config.clone(), host) or {
		mut labels := []string{}
		for position in positions { labels << position.path.clone() }
		joined := labels.join(', ')
		log_error(host, 'failed to open workspace [${joined}]: ${err.msg()}')
		send_logged(host, responses, CliResponse{kind: .stderr, message: 'error opening [${joined}]: ${err.msg()}'})
		return true
	}
	mut errored := false
	mut release_receivers := []Native{}
	mut subscriptions := []Native{}
	// If --wait flag is used with no paths, or a directory, then wait until
	// the entire workspace is closed.
	if open_config.wait {
		mut wait_for_window := positions.len == 0 && diff_paths.len == 0
		if user_provided_paths {
			for position in positions {
				directory := call(host, HostRequest{op: .is_directory, text: position.path.clone()}) or { log_error(host, err.msg()); return true }
				if directory.boolean { wait_for_window = true; break }
			}
		}
		if wait_for_window {
			// A failed GPUI update drops the sender: its canceled receiver must
			// still join, so the host returns a canceled receiver and no subscription.
			reply := call(host, HostRequest{op: .subscribe_window_release, handles: [opened.window.clone()]}) or { log_error(host, err.msg()); return true }
			if reply.handles.len == 0 { log_error(host, 'missing window release receiver'); return true }
			release_receivers << reply.handles[0].clone()
			if reply.handles.len > 1 { subscriptions << reply.handles[1].clone() }
		}
	}
	for opened.items.len > 0 {
		item := opened.items.pop_left()
		if !item.present { continue }
		if item.failed {
			log_error(host, item.error_text.clone())
			send_logged(host, responses, CliResponse{kind: .stderr, message: item.error_text.clone()})
			errored = true
		} else if open_config.wait {
			reply := call(host, HostRequest{op: .subscribe_item_release, handles: item.items.clone()}) or { log_error(host, err.msg()); return true }
			if reply.handles.len != 2 { log_error(host, 'item release adapter requires receiver and subscription'); return true }
			release_receivers << reply.handles[0].clone()
			subscriptions << reply.handles[1].clone()
		}
	}
	if open_config.wait {
		for {
			// Repeatedly check if CLI is still open to avoid wasting resources
			// waiting for files or workspaces to close.
			// The host implements biased select: try_join_all (including any
			// canceled receiver) wins over a simultaneously ready one-second timer.
			reply := call(host, HostRequest{op: .wait_release_or_tick, handles: release_receivers.clone(), number: 1000}) or { log_error(host, err.msg()); break }
			if reply.boolean { break }
			send_response(host, responses, CliResponse{kind: .ping}) or { break }
		}
	}
	// Subscriptions remain retained through the complete wait, then are canceled.
	return errored
}
