// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/agent/src/tools/tool_permissions.rs.
module agenttoolpermissions

import sync.arc

fn is_within_any_worktree(path &Path, roots &[]Path, mut host Host) bool {
	for index in 0 .. roots.len {
		if host.path_starts_with(path.id(), (*roots)[index].id()) { return true }
	}
	return false
}

// The remote machine may resolve a global skill path that local sensitivity
// checks cannot recognize. Presence alone selects the agent-skills protection.
pub fn global_skill_settings_kind(global_skill_path ?&Path) ?SensitiveSettingsKind {
	return if global_skill_path != none { SensitiveSettingsKind.agent_skills } else { none }
}

fn is_local_settings(path &Path, folder &string, mut host Host) bool {
	for component in host.path_components(path.id()) {
		if host.component_matches_ignore_ascii_case(component, folder) { return true }
	}
	return false
}

// Resolve from project/worktree snapshot metadata only. Canonical roots must
// already be awaited; this synchronous helper performs no filesystem I/O and
// therefore works for remote worktrees and in-memory filesystem backends.
pub fn resolve_project_path(project &arc.Arc[NativeHandle], path &Path, roots &[]Path, mut host Host) !ResolvedProjectPath {
	mut project_path := host.find_project_path(project.get().id, path.id()) or { return error('Path ${host.path_display(path.id())} is not in the project') }
	mut snapshot := host.worktree_snapshot(project.get().id, project_path.worktree_id) or {
		project_path.drop()
		return error('Could not resolve path ${host.path_display(path.id())}')
	}
	defer { snapshot.drop() }
	// Fast path: if the entry exists in the snapshot and is not marked
	// external, we know it's safe (the background scanner already verified).
	if mut entry := host.snapshot_entry(snapshot.get().id, project_path.path.id()) {
		defer { entry.drop() }
		if !entry.is_external {
			return ResolvedProjectPath{ kind: .safe, project_path: project_path }
		}
		// External entries carry scanner metadata. A target in any canonical
		// worktree is safe, even when it lies outside this entry's own root.
		if entry.canonical_paths.len > 0 {
			if is_within_any_worktree(&entry.canonical_paths[0], roots, mut host) {
				return ResolvedProjectPath{ kind: .safe, project_path: project_path }
			}
			return ResolvedProjectPath{ kind: .symlink_escape, project_path: project_path, canonical_targets: [entry.canonical_paths[0].clone()] }
		}
	}
	// For missing/create-mode paths (or external descendants without their own
	// canonical_path), resolve symlink safety through snapshot metadata rather
	// than std::fs canonicalization. This keeps behavior correct for non-local
	// worktrees and in-memory fs backends.
	mut ancestors := host.path_ancestors(project_path.path.id())
	defer { release_paths(mut ancestors) }
	for ancestor in ancestors {
		mut entry := host.snapshot_entry(snapshot.get().id, ancestor.id()) or { continue }
		defer { entry.drop() }
		if !entry.is_external {
			return ResolvedProjectPath{ kind: .safe, project_path: project_path }
		}
		if entry.canonical_paths.len == 0 { continue }
		mut suffix := host.path_strip_prefix(project_path.path.id(), ancestor.id()) or {
			project_path.drop()
			return error('Path ${host.path_display(path.id())} could not be resolved in the project')
		}
		defer { suffix.drop() }
		target := if host.path_is_empty(suffix.id()) {
			entry.canonical_paths[0].clone()
		} else {
			host.path_join(entry.canonical_paths[0].id(), suffix.id())
		}
		if is_within_any_worktree(&target, roots, mut host) {
			return ResolvedProjectPath{ kind: .safe, project_path: project_path }
		}
		return ResolvedProjectPath{ kind: .symlink_escape, project_path: project_path, canonical_targets: [target] }
	}
	return ResolvedProjectPath{ kind: .safe, project_path: project_path }
}

// Collect escape information without creating an authorization task. Errors
// resolving the project path become None, matching Result.ok()? in the source.
// The display string remains a borrow of its existing allocation. The result
// owns the canonical target and retains a guard for that same display storage.
pub fn detect_symlink_escape['a](project &arc.Arc[NativeHandle], display_path &'a DisplayPath, roots &[]Path, mut host Host) ?SymlinkEscape['a] {
	mut path := host.path_from_display(display_path.text())
	defer { path.drop() }
	mut resolved := resolve_project_path(project, &path, roots, mut host) or { return none }
	defer { resolved.drop() }
	if resolved.kind == .safe { return none }
	return symlink_escape(display_path, resolved.canonical_targets[0].clone())
}

// Both input display strings are borrowed. The helper removes duplicate call
// site logic for copy/move; it deliberately does not deduplicate equal paths.
pub fn collect_symlink_escapes['a](project &arc.Arc[NativeHandle], source_path &'a DisplayPath, destination_path &'a DisplayPath, roots &[]Path, mut host Host) SymlinkEscapes['a] {
	mut escapes := []SymlinkEscape['a]{}
	if escape := detect_symlink_escape(project, source_path, roots, mut host) { escapes << escape }
	if escape := detect_symlink_escape(project, destination_path, roots, mut host) {
		escapes << escape
	}
	return symlink_escapes(source_path, destination_path, escapes)
}
