// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/agent/src/sandboxing.rs, rank 271.
module agentsandbox

// Centralize the feature, project and platform decision for prompts, terminal
// tools and status UI. Persistent unsandboxed permission changes that surface;
// per-command and per-thread approvals do not.
pub fn sandbox_worktree_writable_paths(project &Project, _app &App) []string {
	mut paths := []string{cap: project.worktrees.len}
	for index in 0 .. project.worktrees.len { paths << project.worktrees[index].abs_path.clone() }
	return paths
}

pub fn sandbox_git_dirs(project &Project, _app &App, mut host Services) []string {
	mut paths := []string{}
	git_name := '.git'
	for index in 0 .. project.worktrees.len {
		worktree := &project.worktrees[index]
		// Protect .git before it exists. Impossible children of single-file
		// worktrees are authoritatively rejected by native capture later.
		paths << host.join_path(&worktree.abs_path, &git_name)
		if common := worktree.root_repo_common_dir { paths << common.clone() }
	}
	for index in 0 .. project.repositories.len {
		repository := &project.repositories[index]
		paths << repository.dot_git_abs_path.clone()
		paths << repository.repository_dir_abs_path.clone()
		paths << repository.common_dir_abs_path.clone()
	}
	paths.sort()
	mut unique := []string{}
	for paths.len > 0 {
		path := paths.pop_left()
		if unique.len == 0 || unique[unique.len - 1] != path { unique << path }
	}
	return unique
}

// Absence of a sandbox differs from a sandbox with unrestricted grants: the
// latter still enforces protected metadata and other sandbox invariants.
pub struct ThreadSandbox {
pub:
	sandboxed bool
	policy    SandboxPolicy
}

pub fn unsandboxed_layer() ThreadSandbox { return ThreadSandbox{} }

pub fn sandboxed_layer(policy SandboxPolicy) ThreadSandbox {
	return ThreadSandbox{ sandboxed: true, policy: policy }
}

pub fn (layer ThreadSandbox) merge(other ThreadSandbox, mut host Services) ThreadSandbox {
	if !layer.sandboxed || !other.sandboxed { return unsandboxed_layer() }
	return sandboxed_layer(host.merge_policies(layer.policy, other.policy))
}

pub fn (layer &ThreadSandbox) is_unsandboxed() bool { return !layer.sandboxed }

pub fn (layer ThreadSandbox) with_protected_paths(protected_paths []string, mut host Services) ThreadSandbox {
	if !layer.sandboxed { return unsandboxed_layer() }
	mut pending := protected_paths
	mut captured := []HostFilesystemLocation{}
	for pending.len > 0 {
		path := pending.pop_left()
		location := host.capture(path) or { continue }
		captured << location
	}
	return sandboxed_layer(host.attach_protected(layer.policy, captured))
}

pub fn settings_thread_sandbox(persistent &SandboxPermissions, mut host Services) ThreadSandbox {
	if persistent.allow_unsandboxed { return unsandboxed_layer() }
	return sandboxed_layer(settings_sandbox_policy(persistent, mut host))
}

fn reopen_grants(paths &[]GrantedWritePath, mut host Services) []HostFilesystemLocation {
	mut locations := []HostFilesystemLocation{}
	for index in 0 .. paths.len {
		location := host.reopen(&(*paths)[index]) or {
			host.warn('ignoring sandbox write grant: ${err}')
			continue
		}
		locations << location
	}
	return host.normalize_locations(locations)
}

pub fn settings_sandbox_policy(persistent &SandboxPermissions, mut host Services) SandboxPolicy {
	fs := if persistent.allow_fs_write_all {
		SandboxFsPolicy{ unrestricted: true }
	} else {
		SandboxFsPolicy{ writable_paths: reopen_grants(&persistent.write_paths, mut host) }
	}
	network := if persistent.allow_all_hosts {
		SandboxNetPolicy{ kind: .unrestricted }
	} else if persistent.network_hosts.len == 0 {
		SandboxNetPolicy{ kind: .blocked }
	} else {
		SandboxNetPolicy{ kind: .restricted, allowed_domains: persistent.network_hosts.clone(), allow_system_network_services: true }
	}
	return SandboxPolicy{ fs: fs, network: network }
}

pub fn sandboxing_enabled_for_project(project &Project, app &App) bool {
	return sandboxing_available_for_project(project, app) && !app.permissions.allow_unsandboxed
}

pub fn terminal_shell(project &Project, app &App, mut host Services) string {
	if app.platform == .windows && sandboxing_enabled_for_project(project, app) {
		return windows_sandbox_shell(mut host)
	}
	if remote_shell := project.remote_default_shell { return remote_shell.clone() }
	return host.default_system_shell_preferring_bash()
}

// Isolate the owned shell's cleanup scope from the outer platform branch.
fn windows_sandbox_shell(mut host Services) string {
	// Git Bash and MSIX shells are not yet supported by the Windows sandbox.
	shell := host.windows_system_shell()
	if !shell.to_lower().contains(r'\windowsapps\') { return shell }
	root := host.system_root() or { r'C:\Windows'.to_owned() }
	return '${root}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe'
}

pub fn terminal_shell_name(project &Project, app &App, mut host Services) string {
	shell := terminal_shell(project, app, mut host)
	return host.shell_kind(&shell, project.windows_paths)
}

pub fn sandboxing_enabled(app &App) bool { return app.sandboxing_flag }

pub fn sandboxing_available_for_project(project &Project, app &App) bool {
	return sandboxing_enabled(app) && project.is_local && app.platform in [.macos, .linux, .windows]
}

pub enum NetworkRequestKind {
	none
	hosts
	any_host
}

pub struct NetworkRequest implements IClone {
pub:
	kind  NetworkRequestKind
	hosts []HostPattern
}

pub fn (request &NetworkRequest) is_requested() bool { return request.kind != .none }

// Explicit lifetime preserves the source's &[HostPattern] borrowing contract.
pub fn (request &'a NetworkRequest) host_patterns['a]() &'a []HostPattern {
	if request.kind == .hosts { return &request.hosts }
	return &request.hosts[..0]
}

pub struct SandboxRequest implements IClone {
pub:
	network            NetworkRequest
	allow_fs_write_all bool
	unsandboxed        bool
	write_paths        []GrantedWritePath
}

pub fn (request &SandboxRequest) needs_escalation() bool {
	return request.network.is_requested() || request.allow_fs_write_all || request.unsandboxed || request.write_paths.len > 0
}

// The owning record mutates through exclusive borrows. Sharing it between the
// Thread and tool event streams is the enclosing entity/Rc adapter's job.
pub struct ThreadSandboxGrants {
mut:
	network_any_host   bool
	network_hosts      []HostPattern
	allow_fs_write_all bool
	unsandboxed        bool
	sandbox_fallback   bool
	write_paths        []GrantedWritePath
}

pub fn (grants &ThreadSandboxGrants) covers_with_persistent(request &SandboxRequest, persistent &SandboxPermissions, mut host Services) bool {
	// Persistent allow_unsandboxed hides the sandboxed tool; only this thread's
	// explicit escape approval suppresses the corresponding prompt here.
	if request.unsandboxed { return grants.unsandboxed }
	if !grants.network_covered(&request.network, persistent, mut host) { return false }
	if request.allow_fs_write_all && !(grants.allow_fs_write_all || persistent.allow_fs_write_all) {
		return false
	}
	if grants.allow_fs_write_all || persistent.allow_fs_write_all { return true }
	for index in 0 .. request.write_paths.len {
		requested := request.write_paths[index].canonical_or_requested()
		mut covered := false
		for grant_index in 0 .. grants.write_paths.len {
			if host.path_is_within(requested, grants.write_paths[grant_index].canonical_or_requested()) {
				covered = true
				break
			}
		}
		if !covered {
			for grant_index in 0 .. persistent.write_paths.len {
				if host.path_is_within(requested, persistent.write_paths[grant_index].canonical_or_requested()) {
					covered = true
					break
				}
			}
		}
		if !covered { return false }
	}
	return true
}

fn (grants &ThreadSandboxGrants) network_covered(request &NetworkRequest, persistent &SandboxPermissions, mut host Services) bool {
	any_host := grants.network_any_host || persistent.allow_all_hosts
	match request.kind {
		.none { return true }
		.any_host { return any_host }
		.hosts {
			if any_host { return true }
			persistent_hosts := parse_persistent_hosts(&persistent.network_hosts, mut host)
			for index in 0 .. request.hosts.len {
				requested := &request.hosts[index]
				mut covered := false
				for grant_index in 0 .. grants.network_hosts.len {
					if host.host_covers(&grants.network_hosts[grant_index], requested) {
						covered = true
						break
					}
				}
				if !covered {
					for grant_index in 0 .. persistent_hosts.len {
						if host.host_covers(&persistent_hosts[grant_index], requested) {
							covered = true
							break
						}
					}
				}
				if !covered { return false }
			}
			return true
		}
	}
}

pub fn (grants &ThreadSandboxGrants) fallback_granted_for_thread() bool {
	return grants.sandbox_fallback
}

pub fn (grants &ThreadSandboxGrants) unsandboxed_granted() bool { return grants.unsandboxed }

pub fn (mut grants ThreadSandboxGrants) record_fallback() {
	$if linux || windows {
		grants.sandbox_fallback = true
	} $else {
		panic('sandbox creation fallback is only supported on Linux and Windows')
	}
}

pub fn (grants &ThreadSandboxGrants) thread_sandbox(mut host Services) ThreadSandbox {
	if grants.unsandboxed || grants.sandbox_fallback { return unsandboxed_layer() }
	return sandboxed_layer(grants.to_policy(mut host))
}

pub fn (grants &ThreadSandboxGrants) to_policy(mut host Services) SandboxPolicy {
	fs := if grants.allow_fs_write_all {
		SandboxFsPolicy{ unrestricted: true }
	} else {
		SandboxFsPolicy{ writable_paths: reopen_grants(&grants.write_paths, mut host) }
	}
	mut domains := []string{}
	if !grants.network_any_host {
		for index in 0 .. grants.network_hosts.len {
			domains << grants.network_hosts[index].canonical.clone()
		}
	}
	network := if grants.network_any_host {
		SandboxNetPolicy{ kind: .unrestricted }
	} else if grants.network_hosts.len == 0 {
		SandboxNetPolicy{ kind: .blocked }
	} else {
		SandboxNetPolicy{ kind: .restricted, allowed_domains: domains, allow_system_network_services: true }
	}
	return SandboxPolicy{ fs: fs, network: network }
}

pub fn (grants &ThreadSandboxGrants) to_db() DbSandboxGrants {
	mut hosts := []string{cap: grants.network_hosts.len}
	for index in 0 .. grants.network_hosts.len {
		hosts << grants.network_hosts[index].canonical.clone()
	}
	return DbSandboxGrants{ write_paths: grants.write_paths.clone(), network_hosts: hosts, network_any_host: grants.network_any_host, allow_fs_write_all: grants.allow_fs_write_all, unsandboxed: grants.unsandboxed, sandbox_fallback: grants.sandbox_fallback }
}

pub fn grants_from_db(db &DbSandboxGrants, mut host Services) ThreadSandboxGrants {
	mut hosts := []HostPattern{}
	for index in 0 .. db.network_hosts.len {
		raw := &db.network_hosts[index]
		pattern := host.parse_host(raw) or {
			host.warn("ignoring invalid persisted sandbox network host '${*raw}': ${err}")
			continue
		}
		insert_host_pattern(mut hosts, pattern, mut host)
	}
	return ThreadSandboxGrants{ network_any_host: db.network_any_host, network_hosts: hosts, allow_fs_write_all: db.allow_fs_write_all, unsandboxed: db.unsandboxed, sandbox_fallback: db.sandbox_fallback, write_paths: db.write_paths.clone() }
}

pub fn (mut grants ThreadSandboxGrants) record(request &SandboxRequest, mut host Services) {
	match request.network.kind {
		.none {}
		.any_host { grants.network_any_host = true }
		.hosts {
			for index in 0 .. request.network.hosts.len {
				insert_host_pattern(mut grants.network_hosts, request.network.hosts[index].clone(), mut host)
			}
		}
	}
	grants.allow_fs_write_all = grants.allow_fs_write_all || request.allow_fs_write_all
	grants.unsandboxed = grants.unsandboxed || request.unsandboxed
	for index in 0 .. request.write_paths.len {
		insert_granted_subtree(mut grants.write_paths, request.write_paths[index].clone(), mut host)
	}
}

pub fn (grants &ThreadSandboxGrants) effective_with_persistent(request &SandboxRequest, persistent &SandboxPermissions, mut host Services) SandboxRequest {
	mut network := NetworkRequest{}
	if grants.network_any_host || persistent.allow_all_hosts || request.network.kind == .any_host {
		network = NetworkRequest{ kind: .any_host }
	} else {
		mut hosts := []HostPattern{}
		for index in 0 .. grants.network_hosts.len {
			insert_host_pattern(mut hosts, grants.network_hosts[index].clone(), mut host)
		}
		mut persistent_hosts := parse_persistent_hosts(&persistent.network_hosts, mut host)
		for persistent_hosts.len > 0 {
			pattern := persistent_hosts.pop_left()
			insert_host_pattern(mut hosts, pattern, mut host)
		}
		requested_hosts := request.network.host_patterns()
		for index in 0 .. requested_hosts.len {
			insert_host_pattern(mut hosts, (*requested_hosts)[index].clone(), mut host)
		}
		if hosts.len > 0 { network = NetworkRequest{ kind: .hosts, hosts: hosts } }
	}
	mut paths := persistent.write_paths.clone()
	for index in 0 .. grants.write_paths.len {
		insert_granted_subtree(mut paths, grants.write_paths[index].clone(), mut host)
	}
	for index in 0 .. request.write_paths.len {
		insert_granted_subtree(mut paths, request.write_paths[index].clone(), mut host)
	}
	return SandboxRequest{ network: network, allow_fs_write_all: persistent.allow_fs_write_all || grants.allow_fs_write_all || request.allow_fs_write_all, unsandboxed: request.unsandboxed, write_paths: paths }
}

fn parse_persistent_hosts(raw &[]string, mut host Services) []HostPattern {
	mut patterns := []HostPattern{}
	for index in 0 .. raw.len {
		value := &(*raw)[index]
		pattern := host.parse_host(value) or {
			host.warn("ignoring invalid network host pattern '${*value}' in sandbox settings: ${err}")
			continue
		}
		patterns << pattern
	}
	return patterns
}

fn insert_granted_subtree(mut subtrees []GrantedWritePath, granted GrantedWritePath, mut host Services) {
	for index in 0 .. subtrees.len {
		if host.path_is_within(granted.canonical_or_requested(), subtrees[index].canonical_or_requested()) {
			return
		}
	}
	mut index := 0
	for index < subtrees.len {
		if host.path_is_within(subtrees[index].canonical_or_requested(), granted.canonical_or_requested()) {
			subtrees.delete(index)
		} else {
			index++
		}
	}
	subtrees << granted
}

fn host_covers_at(set &[]HostPattern, index int, pattern &HostPattern, reverse bool, mut host Services) bool {
	if reverse { return host.host_covers(pattern, &(*set)[index]) }
	return host.host_covers(&(*set)[index], pattern)
}

pub fn insert_host_pattern(mut set []HostPattern, pattern HostPattern, mut host Services) {
	for index in 0 .. set.len {
		if host_covers_at(&set, index, &pattern, false, mut host) { return }
	}
	mut index := 0
	for index < set.len {
		if host_covers_at(&set, index, &pattern, true, mut host) {
			set.delete(index)
		} else {
			index++
		}
	}
	set << pattern
}
