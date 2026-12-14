// SPDX-License-Identifier: GPL-3.0-or-later
module agenttoolpermissions

import sync.arc

// Canonicalize each worktree sequentially with Fs. On failure retain that
// worktree's absolute path, so synchronous resolution never performs I/O.
pub struct CanonicalRootsTask implements Drop {
mut:
	project   arc.Arc[NativeHandle]
	fs        arc.Arc[NativeHandle]
	abs_paths []Path
	root_sets [][]Path
	waits     []arc.Arc[NativeHandle]
	index     int
	started   bool
	finished  bool
	dropped   bool
}

pub fn canonicalize_worktree_roots(project &arc.Arc[NativeHandle], fs &arc.Arc[NativeHandle]) CanonicalRootsTask {
	return CanonicalRootsTask{ project: project.clone(), fs: fs.clone(), root_sets: [[]Path{}] }
}

pub fn (mut task CanonicalRootsTask) poll(mut host Host) bool {
	if task.finished { return true }
	if !task.started {
		task.abs_paths = host.worktree_abs_paths(task.project.get().id)
		task.started = true
	}
	for task.index < task.abs_paths.len {
		if task.waits.len == 0 {
			task.waits << host.start_canonicalize(task.fs.clone(), task.abs_paths[task.index].clone(), false)
		}
		mut result := host.poll_path(task.waits[0].get().id)
		if !result.ready {
			result.drop()
			return false
		}
		root := if result.paths.len > 0 {
			result.paths.pop()
		} else {
			task.abs_paths[task.index].clone()
		}
		result.drop()
		release_handles(mut task.waits)
		task.root_sets[0] << root
		task.index++
	}
	task.finished = true
	return true
}

pub fn (mut task CanonicalRootsTask) take_roots() []Path {
	assert task.finished && task.root_sets.len == 1
	return task.root_sets.pop()
}

@[markused]
fn (mut task CanonicalRootsTask) drop() {
	if task.dropped { return }
	task.dropped = true
	release_handles(mut task.waits)
	for task.root_sets.len > 0 {
		mut roots := task.root_sets.pop()
		release_paths(mut roots)
	}
	release_paths(mut task.abs_paths)
	task.project.drop()
	task.fs.drop()
	unsafe {
		task.waits.free()
		task.root_sets.free()
		task.abs_paths.free()
	}
}

pub struct SensitivityPoll implements Copy {
pub:
	ready bool
	kind  ?SensitiveSettingsKind
}

// Check raw components first. The canonical pass strips the first matching
// worktree root before rescanning, so a sensitive-looking directory outside
// that root does not classify every project file as local settings.
// Canonical checks also cover parent traversal and intra-project symlinks.
pub struct SensitiveSettingsTask implements Drop {
mut:
	path      Path
	roots     []Path
	fs        arc.Arc[NativeHandle]
	folder    string
	canonical []Path
	waits     []arc.Arc[NativeHandle]
	phase     int
	finished  bool
	result    ?SensitiveSettingsKind
	dropped   bool
}

pub fn sensitive_settings_kind(path &Path, roots &[]Path, fs &arc.Arc[NativeHandle]) SensitiveSettingsTask {
	return SensitiveSettingsTask{ path: path.clone(), roots: clone_paths(roots), fs: fs.clone() }
}

fn (mut task SensitiveSettingsTask) finish(kind ?SensitiveSettingsKind) SensitivityPoll {
	task.finished = true
	task.result = kind
	return SensitivityPoll{ ready: true, kind: kind }
}

pub fn (mut task SensitiveSettingsTask) poll(mut host Host) SensitivityPoll {
	if task.finished { return SensitivityPoll{ ready: true, kind: task.result } }
	for {
		match task.phase {
			0 {
				task.folder = host.local_settings_folder_name()
				// Fast path: scan raw components before any I/O.
				if is_local_settings(&task.path, &task.folder, mut host) {
					return task.finish(.local)
				}
				if host.is_agents_skills_path(task.path.id()) { return task.finish(.agent_skills) }
				task.waits << host.start_canonicalize(task.fs.clone(), task.path.clone(), true)
				task.phase = 1
			}
			1 {
				mut result := host.poll_path(task.waits[0].get().id)
				if !result.ready {
					result.drop()
					return SensitivityPoll{}
				}
				release_handles(mut task.waits)
				if result.paths.len == 0 {
					result.drop()
					return task.finish(none)
				}
				task.canonical << result.paths.pop()
				result.drop()
				// Re-check canonical components within the project to catch
				// traversal and symlink aliases missed by raw components.
				for root in task.roots {
					mut relative := host.path_strip_prefix(task.canonical[0].id(), root.id()) or { continue }
					if is_local_settings(&relative, &task.folder, mut host) {
						relative.drop()
						return task.finish(.local)
					}
					if host.is_agents_skills_path(relative.id()) {
						relative.drop()
						return task.finish(.agent_skills)
					}
					relative.drop()
					// The source stops after the first matching worktree.
					break
				}
				task.waits << host.start_canonical_global_skills_dir(task.fs.clone())
				task.phase = 2
			}
			2 {
				mut result := host.poll_path(task.waits[0].get().id)
				if !result.ready {
					result.drop()
					return SensitivityPoll{}
				}
				release_handles(mut task.waits)
				if result.paths.len > 0 && host.path_starts_with(task.canonical[0].id(), result.paths[0].id()) {
					result.drop()
					return task.finish(.agent_skills)
				}
				result.drop()
				task.waits << host.start_canonicalize(task.fs.clone(), host.config_dir(), true)
				task.phase = 3
			}
			3 {
				mut result := host.poll_path(task.waits[0].get().id)
				if !result.ready {
					result.drop()
					return SensitivityPoll{}
				}
				release_handles(mut task.waits)
				kind := if result.paths.len > 0 && host.path_starts_with(task.canonical[0].id(), result.paths[0].id()) {
					?SensitiveSettingsKind(.global)
				} else {
					?SensitiveSettingsKind(none)
				}
				result.drop()
				return task.finish(kind)
			}
			else { return task.finish(none) }
		}
	}
	return task.finish(none)
}

@[markused]
fn (mut task SensitiveSettingsTask) drop() {
	if task.dropped { return }
	task.dropped = true
	release_handles(mut task.waits)
	release_paths(mut task.canonical)
	release_paths(mut task.roots)
	task.path.drop()
	task.fs.drop()
	unsafe {
		task.waits.free()
		task.canonical.free()
		task.roots.free()
		task.folder.free()
	}
}
