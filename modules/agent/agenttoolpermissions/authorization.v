// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/agent/src/tools/tool_permissions.rs.
module agenttoolpermissions

import sync.arc

enum AuthorizationState {
	pending
	succeeded
	failed
}

pub struct AuthorizationTask implements Drop {
mut:
	waits         []arc.Arc[NativeHandle]
	state         AuthorizationState
	error_message string
	error_code    int
	dropped       bool
}

fn authorization_wait(wait arc.Arc[NativeHandle]) AuthorizationTask {
	return AuthorizationTask{ waits: [wait] }
}

pub fn (mut task AuthorizationTask) poll(mut host Host) !bool {
	if task.state == .succeeded { return true }
	if task.state == .failed { return error_with_code(task.error_message, task.error_code) }
	ready := host.poll_authorization(task.waits[0].get().id) or {
		task.state = .failed
		task.error_message = err.msg()
		task.error_code = err.code()
		release_handles(mut task.waits)
		return err
	}
	if ready {
		task.state = .succeeded
		release_handles(mut task.waits)
	}
	return ready
}

@[markused]
fn (mut task AuthorizationTask) drop() {
	if task.dropped { return }
	task.dropped = true
	release_handles(mut task.waits)
	unsafe {
		task.waits.free()
		task.error_message.free()
	}
}

// Symlink approval is always explicit, even for an always-allow tool. It is
// called only after settings-based denial has already been applied.
pub fn authorize_symlink_access(tool_name &string, display_path &string, canonical_target &Path, event_stream &arc.Arc[NativeHandle], mut host Host) AuthorizationTask {
	target := host.path_display(canonical_target.id())
	title := '`${*display_path}` points outside the project (symlink to `${target}`)'
	context := host.permission_context(tool_name.clone(), [target], true)
	return authorization_wait(host.start_authorize(event_stream.clone(), title, context, true))
}

pub fn authorize_with_sensitive_settings(kind ?SensitiveSettingsKind, context PermissionContext, title &string, event_stream &arc.Arc[NativeHandle], mut host Host) AuthorizationTask {
	if kind != none {
		match kind {
			.local {
				return authorization_wait(host.start_authorize(event_stream.clone(), '${*title} (local settings)', context, true))
			}
			.global {
				return authorization_wait(host.start_authorize(event_stream.clone(), '${*title} (settings)', context, true))
			}
			.agent_skills {
				return authorization_wait(host.start_authorize(event_stream.clone(), '${*title} (agent skills)', host.context_for_agent_skills(context), true))
			}
		}
	}
	return authorization_wait(host.start_authorize(event_stream.clone(), title.clone(), context, false))
}

// Build one prompt for borrowed display-path/owned canonical-target pairs.
// One escape uses the single-target wording; multiple targets preserve order.
pub fn authorize_symlink_escapes['a](tool_name &string, escapes &SymlinkEscapes['a], event_stream &arc.Arc[NativeHandle], mut host Host) AuthorizationTask {
	assert escapes.values.len > 0
	if escapes.values.len == 1 {
		return authorize_symlink_access(tool_name, escapes.values[0].display_path, &escapes.values[0].canonical_target, event_stream, mut host)
	}
	mut descriptions := []string{cap: escapes.values.len}
	mut targets := []string{cap: escapes.values.len}
	for index in 0 .. escapes.values.len {
		escape := &escapes.values[index]
		target := host.path_display(escape.canonical_target.id())
		descriptions << '`${*escape.display_path}` → `${target}`'
		targets << target
	}
	title := '${descriptions.join(' and ')} (symlinks outside project)'
	context := host.permission_context(tool_name.clone(), targets, true)
	return authorization_wait(host.start_authorize(event_stream.clone(), title, context, true))
}

// Deny is evaluated synchronously before any path resolution or task capture.
// A symlink prompt replaces the normal prompt, rather than adding a second
// approval. Confirm defaults allow ordinary in-project edits; an explicit
// always_confirm match still prompts for those edits.
pub fn authorize_file_edit(tool_name &string, path &Path, thread_ref &arc.Weak[NativeHandle], event_stream &arc.Arc[NativeHandle], mut host Host) AuthorizationTask {
	display := host.path_display(path.id())
	mut settings := host.agent_settings()
	defer { settings.drop() }
	decision := host.decide_permission_for_path(tool_name, &display, settings.get().id)
	if decision.kind == .deny {
		return AuthorizationTask{ state: .failed, error_message: decision.reason }
	}
	matches_always_confirm := host.path_matches_always_confirm(tool_name, &display, settings.get().id)
	title := 'Edit ${host.markdown_inline_code(&display)}'
	// Raw sensitivity checks are pure and synchronous. The task is still
	// spawned to check symlinks; these flags skip later sensitivity I/O.
	folder := host.local_settings_folder_name()
	is_local := is_local_settings(path, &folder, mut host)
	is_skills := host.is_agents_skills_path(path.id())
	work := FileEditWork{ tool_name: tool_name.clone(), path: path.clone(), title: title, thread_ref: thread_ref.clone(), event_stream: event_stream.clone(), explicitly_allowed: decision.kind == .allow, matches_always_confirm: matches_always_confirm, raw_local: is_local, raw_skills: is_skills }
	return authorization_wait(host.spawn_authorization(work))
}

struct ResolutionAttempt implements Drop {
mut:
	values  []ResolvedProjectPath
	dropped bool
}

fn try_resolve(project &arc.Arc[NativeHandle], path &Path, roots &[]Path, mut host Host) ResolutionAttempt {
	value := resolve_project_path(project, path, roots, mut host) or { return ResolutionAttempt{} }
	return ResolutionAttempt{ values: [value] }
}

@[markused]
fn (mut attempt ResolutionAttempt) drop() {
	if attempt.dropped { return }
	attempt.dropped = true
	for attempt.values.len > 0 {
		value := attempt.values.pop()
		drop_owned(value)
	}
	unsafe { attempt.values.free() }
}

struct FileEditWork implements Drop, AuthorizationWork {
mut:
	tool_name              string
	path                   Path
	title                  string
	thread_ref             arc.Weak[NativeHandle]
	event_stream           arc.Arc[NativeHandle]
	explicitly_allowed     bool
	matches_always_confirm bool
	raw_local              bool
	raw_skills             bool
	contexts               []ProjectFs
	root_tasks             []CanonicalRootsTask
	roots                  []Path
	sensitivity_tasks      []SensitiveSettingsTask
	authorizations         []AuthorizationTask
	waits                  []arc.Arc[NativeHandle]
	kind                   ?SensitiveSettingsKind
	resolved_ok            bool
	phase                  int
	dropped                bool
}

fn (mut work FileEditWork) start_symlink(target &Path, mut host Host) {
	display := host.path_display(work.path.id())
	work.authorizations << authorize_symlink_access(&work.tool_name, &display, target, &work.event_stream, mut host)
	work.phase = 5
}

fn (mut work FileEditWork) resolve_symlinks(mut host Host) bool {
	mut resolved := try_resolve(&work.contexts[0].project, &work.path, &work.roots, mut host)
	work.resolved_ok = resolved.values.len > 0
	if work.resolved_ok && resolved.values[0].kind == .symlink_escape {
		work.start_symlink(&resolved.values[0].canonical_targets[0], mut host)
		resolved.drop()
		return true
	}
	resolved.drop()
	// Create-mode paths may not resolve yet. Check the parent before any
	// settings-based allow decision. The prompt retains the original display
	// path and uses the parent's canonical target, exactly as the source does.
	if !work.resolved_ok {
		if mut parent := host.path_parent(work.path.id()) {
			mut parent_result := try_resolve(&work.contexts[0].project, &parent, &work.roots, mut host)
			parent.drop()
			if parent_result.values.len > 0 && parent_result.values[0].kind == .symlink_escape {
				work.start_symlink(&parent_result.values[0].canonical_targets[0], mut host)
				parent_result.drop()
				return true
			}
			parent_result.drop()
		}
	}
	return false
}

fn (mut work FileEditWork) new_context(mut host Host) PermissionContext {
	return host.permission_context(work.tool_name.clone(), [host.path_display(work.path.id())], false)
}

fn (mut work FileEditWork) poll(mut host Host) !bool {
	for {
		match work.phase {
			0 {
				// Upgrade/read only for this synchronous context capture. Project
				// and Fs owners survive awaits; no mutable UI borrow does.
				mut captured_thread := work.thread_ref.upgrade() or { return error('thread was released') }
				context := host.thread_project_fs(captured_thread.get().id) or {
					captured_thread.drop()
					return err
				}
				captured_thread.drop()
				work.contexts << context
				work.root_tasks << canonicalize_worktree_roots(&work.contexts[0].project, &work.contexts[0].fs)
				work.phase = 1
			}
			1 {
				if !work.root_tasks[0].poll(mut host) { return false }
				work.roots = work.root_tasks[0].take_roots()
				root_task := work.root_tasks.pop()
				drop_owned(root_task)
				if work.resolve_symlinks(mut host) { continue }
				// Raw fast paths avoid canonicalization, but never avoid the
				// preceding symlink checks.
				if work.raw_local {
					work.kind = .local
					work.phase = 4
				} else if work.raw_skills {
					work.kind = .agent_skills
					work.phase = 4
				} else {
					work.sensitivity_tasks << sensitive_settings_kind(&work.path, &work.roots, &work.contexts[0].fs)
					work.phase = 2
				}
			}
			2 {
				result := work.sensitivity_tasks[0].poll(mut host)
				if !result.ready { return false }
				work.kind = result.kind
				sensitive := work.sensitivity_tasks.pop()
				drop_owned(sensitive)
				if work.kind == none {
					files := host.global_skill_files(work.contexts[0].project.clone())
					work.waits << host.start_resolve_global_skill(files, work.path.clone())
					work.phase = 3
				} else {
					work.phase = 4
				}
			}
			3 {
				mut result := host.poll_path(work.waits[0].get().id)
				if !result.ready {
					result.drop()
					return false
				}
				release_handles(mut work.waits)
				work.kind = if result.paths.len > 0 {
					global_skill_settings_kind(&result.paths[0])
				} else {
					global_skill_settings_kind(none)
				}
				result.drop()
				work.phase = 4
			}
			4 {
				if work.explicitly_allowed && work.kind == none { return true }
				if work.kind != none {
					context := work.new_context(mut host)
					work.authorizations << authorize_with_sensitive_settings(work.kind, context, &work.title, &work.event_stream, mut host)
				} else if work.matches_always_confirm {
					// Settings are not re-evaluated: a pattern may have matched
					// the normalized path while missing the raw path.
					context := work.new_context(mut host)
					work.authorizations << authorization_wait(host.start_authorize(work.event_stream.clone(), work.title.clone(), context, true))
				} else if work.resolved_ok {
					return true
				} else {
					context := work.new_context(mut host)
					work.authorizations << authorization_wait(host.start_authorize(work.event_stream.clone(), work.title.clone(), context, false))
				}
				work.phase = 5
			}
			5 { return work.authorizations[0].poll(mut host) }
			else { return true }
		}
	}
	return true
}

@[markused]
fn (mut work FileEditWork) drop() {
	if work.dropped { return }
	work.dropped = true
	release_handles(mut work.waits)
	for work.authorizations.len > 0 {
		value := work.authorizations.pop()
		drop_owned(value)
	}
	for work.sensitivity_tasks.len > 0 {
		value := work.sensitivity_tasks.pop()
		drop_owned(value)
	}
	for work.root_tasks.len > 0 {
		value := work.root_tasks.pop()
		drop_owned(value)
	}
	release_paths(mut work.roots)
	for work.contexts.len > 0 {
		value := work.contexts.pop()
		drop_owned(value)
	}
	work.path.drop()
	work.event_stream.drop()
	work.thread_ref.drop()
	unsafe {
		work.waits.free()
		work.authorizations.free()
		work.sensitivity_tasks.free()
		work.root_tasks.free()
		work.roots.free()
		work.contexts.free()
		work.tool_name.free()
		work.title.free()
	}
}
