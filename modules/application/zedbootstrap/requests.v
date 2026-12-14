// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

pub struct RequestedSelection implements Owned {
pub:
	present bool
	value   RequestedPaths
}

pub struct StartupSelection implements Owned {
pub:
	present bool
	value   StartupRequest
}

pub struct SavedSelection implements Owned {
pub:
	present bool
	value   SavedWorkspace
}

pub fn requested_paths_of_request(request &OpenRequest) RequestedSelection {
	local := request.kind == .paths && request.remote.kind == .local && request.channel_notes.len == 0 && !request.join_channel.present && (request.open_paths.len > 0 || request.diff_paths.len > 0)
	if !local { return RequestedSelection{} }
	return RequestedSelection{
		present: true
		value:   RequestedPaths{
			paths:          request.open_paths.clone()
			reuses_windows: request.open_paths.len > 0 && request.diff_paths.len == 0 && !request.dev_container && (!request.behavior.present || request.behavior.value in [
				.default_behavior,
				.existing_window,
			])
		}
	}
}

pub fn requested_paths_of_cli_request(mut r Runner, request &CliRequest) !RequestedSelection {
	if request.kind != .open || request.wait { return RequestedSelection{} }
	if request.urls.len > 0 {
		parsed := r.effect(Call{ op: .parse_open_request, raw: RawOpenRequest{ urls: request.urls.clone(), diff_paths: request.diff_paths.clone(), diff_all: request.diff_all, dev_container: request.dev_container, wsl: request.wsl.clone(), behavior: Behavior{ present: true, value: request.behavior } } })!
		if parsed.failure.len > 0 { return RequestedSelection{} }
		return requested_paths_of_request(&parsed.request)
	}
	if request.paths.len == 0 && request.diff_paths.len == 0 && request.behavior != .always_new {
		return RequestedSelection{}
	}
	mut paths := request.paths.clone()
	if request.paths.len == 0 && request.diff_paths.len > 0 && request.cwd.present {
		paths << request.cwd.value.clone()
	}
	return RequestedSelection{
		present: true
		value:   RequestedPaths{
			paths:          paths
			reuses_windows: request.paths.len > 0 && request.diff_paths.len == 0 && !request.dev_container && !request.env_present && request.behavior in [
				.default_behavior,
				.existing_window,
			]
		}
	}
}

pub fn startup_request_read(mut r Runner, request &OpenRequest) !StartupSelection {
	if request.kind != .cli_connection {
		return StartupSelection{ present: true, value: StartupRequest{ request: request.clone() } }
	}
	next := r.race(Call{ op: .cli_next, resources: request.connection.clone() }, r.deadline)!
	if next.timed_out {
		// The unconsumed receiver and response sink remain owned by the detached CLI handler.
		r.cancel_pending(next.pending_index)
		r.perform(Call{ op: .schedule_native, target: .handle_cli_connection, resources: request.connection.clone() })!
		return StartupSelection{}
	}
	if next.failure.len > 0 || !next.present { return StartupSelection{} }
	return StartupSelection{ present: true, value: StartupRequest{ cli: true, request: request.clone(), cli_request: next.cli.clone() } }
}

pub fn (s &StartupRequest) requested_paths(mut r Runner) !RequestedSelection {
	return if s.cli {
		requested_paths_of_cli_request(mut r, &s.cli_request)!
	} else {
		requested_paths_of_request(&s.request)
	}
}

pub fn (mut s StartupRequest) open_in_new_window() {
	if s.cli {
		if s.cli_request.kind == .open { s.cli_request.behavior = .always_new }
	} else {
		s.request.behavior = Behavior{ present: true, value: .always_new }
	}
}

pub fn (s &StartupRequest) open(mut r Runner, env &Environment, settings &Settings) ! {
	if s.cli {
		r.perform(Call{ op: .schedule_native, target: .handle_cli_request, cli: s.cli_request.clone(), resources: s.request.connection.clone() })!
	} else {
		schedule(mut r, .open_request, env, settings, s.request.clone())!
	}
}

pub fn new_requested_project(mut r Runner, requested &RequestedPaths) !RequestedProject {
	derived := r.checked(Call{ op: .derive_paths, strings: requested.paths.clone() })!
	mut joins := requested.reuses_windows
	if joins {
		joins = !r.flag(Call{ op: .has_workspace_for_roots, strings: derived.strings.clone() })!
	}
	for path in derived.strings {
		if r.flag(Call{ op: .is_directory, text: path.clone() })! { joins = false }
	}
	paths := resolved_paths(mut r, &derived.strings)!
	roots := outermost_paths(mut r, &paths)!
	repositories := repository_paths(mut r, &roots)!
	normalized := r.checked(Call{ op: .normalize_path_list, strings: repositories })!
	return RequestedProject{ paths: paths, roots: roots, repositories: normalized.strings.clone(), joins_restored_windows: joins }
}

pub fn (p &RequestedProject) opens(mut r Runner, roots &[]string) !bool {
	if roots.len == 0 { return false }
	resolved := resolved_paths(mut r, roots)!
	outermost := outermost_paths(mut r, &resolved)!
	mut all_roots := true
	for root in outermost { if root !in p.paths { all_roots = false } }
	mut all_paths := true
	for path in p.roots { if path !in outermost { all_paths = false } }
	if all_roots && all_paths { return true }
	repositories := repository_paths(mut r, &resolved)!
	normalized := r.checked(Call{ op: .normalize_path_list, strings: repositories })!
	return normalized.strings == p.repositories
}

pub fn (p &RequestedProject) window_to_restore(mut r Runner, saved &SavedWorkspace) !SavedSelection {
	if saved.location.kind != .local { return SavedSelection{} }
	if p.opens(mut r, &saved.paths)! { return SavedSelection{} }
	mut groups := []ProjectGroup{}
	for group in saved.groups {
		if group.remote.kind != .local || !p.opens(mut r, &group.roots)! { groups << group.clone() }
	}
	mut result := saved.clone()
	result.groups = groups
	return SavedSelection{ present: true, value: result }
}

pub fn resolved_paths(mut r Runner, paths &[]string) ![]string {
	mut resolved := []string{}
	for path in *paths {
		canonical := r.effect(Call{ op: .canonicalize, text: path.clone() })!
		raw := if canonical.failure.len == 0 { canonical.text.clone() } else { path.clone() }
		sanitized := r.checked(Call{ op: .sanitize_path, text: raw })!
		resolved << sanitized.text.clone()
	}
	return resolved
}

pub fn outermost_paths(mut r Runner, paths &[]string) ![]string {
	mut roots := []string{}
	for path in *paths {
		mut nested := false
		for other in *paths {
			if other != path && r.flag(Call{ op: .path_contains, text: path.clone(), other: other.clone() })! {
				nested = true
				break
			}
		}
		if !nested { roots << path.clone() }
	}
	return roots
}

pub fn repository_paths(mut r Runner, paths &[]string) ![]string {
	mut repositories := []string{}
	for path in *paths {
		common := r.checked(Call{ op: .discover_repository, text: path.clone() })!
		if common.present && !r.flag(Call{ op: .is_submodule_repository, text: common.text.clone() })! {
			identity := r.checked(Call{ op: .repository_identity, text: common.text.clone() })!
			repositories << identity.text.clone()
		} else {
			repositories << path.clone()
		}
	}
	return repositories
}

pub fn open_startup_request(mut r Runner, request &OpenRequest, env &Environment, settings &Settings) ! {
	if request.kind != .cli_connection && !requested_paths_of_request(request).present {
		schedule(mut r, .open_request, env, settings, request.clone())!
		return
	}
	selection := startup_request_read(mut r, request)!
	if !selection.present { return }
	mut startup := selection.value.clone()
	paths := startup.requested_paths(mut r)!
	if !paths.present {
		startup.open(mut r, env, settings)!
		return
	}
	result := r.race(Call{ op: .local_task, job: JobSpec{ kind: .requested_project, requested: paths.value.clone() } }, r.deadline)!
	if result.timed_out {
		r.cancel_pending(result.pending_index)
		startup.open(mut r, env, settings)!
		return
	}
	if result.failure.len > 0 { return error(result.failure.clone()) }
	project := result.project.clone()
	restored := restore_local_windows(mut r, &project, env, settings)!
	if !project.joins_restored_windows || !restored { startup.open_in_new_window() }
	startup.open(mut r, env, settings)!
}
