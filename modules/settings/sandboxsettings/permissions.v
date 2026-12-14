// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxsettings

import modules.foundation.utilpaths

/// The literal host and write-path lists as stored in user settings.json. These
/// are the exact strings/paths that edits and removals must match against.
pub fn raw_sandbox_lists(cx &Context) ([]string, []utilpaths.Path) {
	if !cx.user.has_user_content || !cx.user.has_agent || !cx.user.has_sandbox_permissions {
		return []string{}, []utilpaths.Path{}
	}
	permissions := &cx.user.sandbox
	hosts := if permissions.has_network_hosts { permissions.network_hosts.clone() } else { []string{} }
	// Display and match on the requested path of each entry (the literal a
	// hand-edit types); Zed-written "allow always" grants also carry a resolved
	// canonical, but the settings row still keys off the requested path.
	mut paths := []utilpaths.Path{}
	if permissions.has_write_paths {
		for i in 0 .. permissions.write_paths.len {
			paths << utilpaths.clone_path(&permissions.write_paths[i].requested)
		}
	}
	return hosts, paths
}

/// Validate and canonicalize a user-provided domain, returning either the
/// canonical form to persist or a domain-friendly error to surface.
pub fn canonicalize_host(host &string, adapters &Adapters) !string {
	result := adapters.parse_host(host)!
	match result.problem {
		.none { return result.canonical }
		.empty { return error('Domain cannot be empty.') }
		.ip_literal {
			return error("IP addresses and local domains aren't allowed; enter a domain like github.com.")
		}
		.invalid_wildcard {
			return error('Wildcards are only allowed as a leading label, e.g. *.github.com.')
		}
		.invalid {
			return error('Not a valid domain. Use a domain like github.com or *.npmjs.org.')
		}
	}
}

pub fn update_sandbox_permissions(mut cx Context, update PermissionsUpdate) {
	cx.pending << update
}

pub fn set_sandbox_enabled(value bool, mut cx Context) {
	// The UI presents an "enabled" switch, but the stored setting is the
	// inverse (`allow_unsandboxed`).
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .sandbox_enabled, value: value})
}

pub fn set_allow_all_hosts(value bool, mut cx Context) {
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .allow_all_hosts, value: value})
}

pub fn set_allow_fs_write_all(value bool, mut cx Context) {
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .allow_fs_write_all, value: value})
}

pub fn set_warn_confusable_unicode(value bool, mut cx Context) {
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .warn_confusable_unicode, value: value})
}

pub fn add_network_host(host string, mut cx Context) {
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .add_host, new_host: host})
}

pub fn update_network_host(old_host string, new_host string, mut cx Context) {
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .update_host, old_host: old_host, new_host: new_host})
}

pub fn remove_network_host(host string, mut cx Context) {
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .remove_host, old_host: host})
}

/// Insert a hand-authored write-path entry (no resolved canonical) into the
/// settings list as a minimal subtree, mirroring `util::paths::insert_subtree`
/// but over [`settings::GrantedWritePathContent`] keyed on the requested path.
pub fn insert_write_path_subtree(mut paths []GrantedWritePathContent, path utilpaths.Path) {
	for i in 0 .. paths.len {
		if utilpaths.path_starts_with(&path, &paths[i].requested) { return }
	}
	mut i := 0
	for i < paths.len {
		if utilpaths.path_starts_with(&paths[i].requested, &path) {
			paths.delete(i)
		} else {
			i++
		}
	}
	paths << GrantedWritePathContent{requested: path}
}

pub fn add_write_path(path utilpaths.Path, mut cx Context) {
	// Normalize away `.`/`..` so the stored entry matches the form the runtime
	// uses for coverage checks (see `compile_sandbox_permissions`) and the form
	// persisted by the in-thread "Allow always" grant. A hand-authored entry
	// records no resolved canonical, so enforcement resolves it fresh (see
	// `granted_write_path_to_location`).
	normalized := utilpaths.normalize_lexically(&path) or { return }
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .add_path, new_path: normalized})
}

pub fn update_write_path(old_path utilpaths.Path, new_path utilpaths.Path, mut cx Context) {
	normalized := utilpaths.normalize_lexically(&new_path) or { return }
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .update_path, old_path: old_path, new_path: normalized})
}

pub fn remove_write_path(path utilpaths.Path, mut cx Context) {
	update_sandbox_permissions(mut cx, PermissionsUpdate{kind: .remove_path, old_path: path})
}

pub fn (update PermissionsUpdate) apply(mut user UserSettings) {
	if !user.has_user_content || !user.has_agent || !user.has_sandbox_permissions {
		user.sandbox = PermissionsContent{}
	}
	user.has_user_content = true
	user.has_agent = true
	user.has_sandbox_permissions = true
	match update.kind {
		.sandbox_enabled { user.sandbox.allow_unsandboxed = !update.value }
		.allow_all_hosts { user.sandbox.allow_all_hosts = update.value }
		.allow_fs_write_all { user.sandbox.allow_fs_write_all = update.value }
		.warn_confusable_unicode { user.sandbox.warn_confusable_unicode = update.value }
		.add_host {
			user.sandbox.has_network_hosts = true
			if update.new_host !in user.sandbox.network_hosts { user.sandbox.network_hosts << update.new_host }
		}
		.update_host {
			user.sandbox.has_network_hosts = true
			if update.new_host in user.sandbox.network_hosts { return }
			for i in 0 .. user.sandbox.network_hosts.len {
				if user.sandbox.network_hosts[i] == update.old_host {
					user.sandbox.network_hosts[i] = update.new_host
					break
				}
			}
		}
		.remove_host {
			if user.sandbox.has_network_hosts {
				mut i := 0
				for i < user.sandbox.network_hosts.len {
					if user.sandbox.network_hosts[i] == update.old_host { user.sandbox.network_hosts.delete(i) } else { i++ }
				}
			}
		}
		.add_path {
			user.sandbox.has_write_paths = true
			insert_write_path_subtree(mut user.sandbox.write_paths, update.new_path)
		}
		.update_path {
			if user.sandbox.has_write_paths {
				remove_requested_path(mut user.sandbox.write_paths, &update.old_path)
				insert_write_path_subtree(mut user.sandbox.write_paths, update.new_path)
			}
		}
		.remove_path {
			if user.sandbox.has_write_paths { remove_requested_path(mut user.sandbox.write_paths, &update.old_path) }
		}
	}
}

fn remove_requested_path(mut paths []GrantedWritePathContent, path &utilpaths.Path) {
	mut i := 0
	for i < paths.len {
		if path_equal(&paths[i].requested, path) { paths.delete(i) } else { i++ }
	}
}

// Integration executor for SettingsStore's queued FnOnce operations. The source
// enqueues them; tests and native hosts can also pop an operation and apply it to
// their current projection. A failed write leaves the public raw snapshot intact.
pub fn flush_one(mut cx Context) !bool {
	if cx.pending.len == 0 { return false }
	update := cx.pending.pop_left()
	mut next := cx.user.clone()
	update.apply(mut next)
	cx.adapters.persist_user_settings(&next)!
	cx.user = next
	return true
}

pub fn flush_updates(mut cx Context) ! {
	for flush_one(mut cx)! {}
}
