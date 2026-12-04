// SPDX-License-Identifier: GPL-3.0-or-later
// Typed native boundaries for crates/agent/src/tools/tool_permissions.rs.
module agenttoolpermissions

import sync.arc

pub interface NativeRelease {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	contexts []NativeRelease
	dropped  bool
}

pub fn native_handle(id u64, context NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, contexts: [context] })
}

@[markused]
fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.contexts.len > 0 {
		mut context := handle.contexts.pop()
		context.release(handle.id)
		drop_owned(context)
	}
	unsafe { handle.contexts.free() }
}

// Paths retain native Path/PathBuf data, including non-UTF-8 OS paths. Display
// strings are requested separately and never substituted for filesystem paths.
pub struct Path implements IClone, Drop {
pub mut:
	lease arc.Arc[NativeHandle]
}

pub fn (path &Path) clone() Path { return Path{ lease: path.lease.clone() } }

pub fn (path &Path) id() u64 { return path.lease.get().id }

@[markused]
fn (mut path Path) drop() { path.lease.drop() }

pub struct ProjectPath implements IClone, Drop {
pub:
	worktree_id u64
pub mut:
	path Path
}

pub fn (path &ProjectPath) clone() ProjectPath {
	return ProjectPath{ worktree_id: path.worktree_id, path: path.path.clone() }
}

@[markused]
fn (mut path ProjectPath) drop() { path.path.drop() }

pub struct WorktreeEntry implements Drop {
pub:
	is_external bool
pub mut:
	canonical_paths []Path
	dropped         bool
}

@[markused]
fn (mut entry WorktreeEntry) drop() {
	if entry.dropped { return }
	entry.dropped = true
	release_paths(mut entry.canonical_paths)
	unsafe { entry.canonical_paths.free() }
}

pub enum SensitiveSettingsKind {
	local
	global
	agent_skills
}

pub enum ResolvedKind {
	safe
	symlink_escape
}

// Result of resolving a path within the project with symlink safety checks.
// See resolve_project_path. Escape results own exactly one canonical target.
pub struct ResolvedProjectPath implements IClone, Drop {
pub:
	kind ResolvedKind
pub mut:
	project_path      ProjectPath
	canonical_targets []Path
	dropped           bool
}

pub fn (path &ResolvedProjectPath) clone() ResolvedProjectPath {
	return ResolvedProjectPath{ kind: path.kind, project_path: path.project_path.clone(), canonical_targets: clone_paths(&path.canonical_targets) }
}

@[markused]
fn (mut path ResolvedProjectPath) drop() {
	if path.dropped { return }
	path.dropped = true
	path.project_path.drop()
	release_paths(mut path.canonical_targets)
	unsafe { path.canonical_targets.free() }
}

// A display owner transfers the original string into stable shared storage;
// it never clones the bytes. This retains the Rust display-string identity
// while guarding aggregate loans that the current V checker does not track.
@[noinit]
pub struct DisplayStorage implements Drop {
mut:
	text    string
	dropped bool
}

@[markused]
fn (mut storage DisplayStorage) drop() {
	if storage.dropped { return }
	storage.dropped = true
	unsafe { storage.text.free() }
}

@[noinit]
pub struct DisplayPath implements Drop {
mut:
	storage arc.Arc[DisplayStorage]
}

pub fn display_path(text string) DisplayPath {
	return DisplayPath{ storage: arc.new(DisplayStorage{ text: text }) }
}

pub fn (display &DisplayPath) text() &string { return &display.storage.get().text }

pub fn (display &DisplayPath) strong_count() int { return display.storage.strong_count() }

pub fn (display &DisplayPath) downgrade() arc.Weak[DisplayStorage] {
	return display.storage.downgrade()
}

@[markused]
fn (mut display DisplayPath) drop() { display.storage.drop() }

// External construction goes through the explicit lifetime-bearing function.
// Its retained guard keeps the exact same string alive if an aggregate move
// is missed by V; the display reference still borrows the original bytes.
@[noinit]
pub struct SymlinkEscape['a] implements Drop {
	display_path &'a string
	origin       &'a DisplayPath
pub mut:
	canonical_target Path
mut:
	display_owner arc.Arc[DisplayStorage]
}

fn display_reference['a](display_path &'a DisplayPath) &'a string { return display_path.text() }

// This lifetime witness is never dereferenced: data access uses the retained
// stable storage. The explicit reference-returning call records caller origin
// for the current ownership checker's returned-record analysis.
fn display_origin['a](display_path &'a DisplayPath) &'a DisplayPath { return display_path }

pub fn symlink_escape['a](display_path &'a DisplayPath, canonical_target Path) SymlinkEscape['a] {
	return SymlinkEscape['a]{ display_path: display_reference(display_path), origin: display_origin(display_path), canonical_target: canonical_target, display_owner: display_path.storage.clone() }
}

pub fn (escape &SymlinkEscape['a]) display['a]() &string { return escape.display_path }

@[markused]
fn (mut escape SymlinkEscape['a]) drop['a]() {
	escape.canonical_target.drop()
	escape.display_owner.drop()
}

// An owning collection preserves both input lifetimes explicitly instead of
// losing them in a raw array of generic records. Empty collections also retain
// their views safely. Elements and guards share storage without copying bytes.
@[noinit]
pub struct SymlinkEscapes['a] implements Drop {
	source_path        &'a string
	destination_path   &'a string
	source_origin      &'a DisplayPath
	destination_origin &'a DisplayPath
mut:
	values            []SymlinkEscape['a]
	source_owner      arc.Arc[DisplayStorage]
	destination_owner arc.Arc[DisplayStorage]
	dropped           bool
}

pub fn symlink_escapes['a](source &'a DisplayPath, destination &'a DisplayPath, values []SymlinkEscape['a]) SymlinkEscapes['a] {
	return SymlinkEscapes['a]{ source_path: display_reference(source), destination_path: display_reference(destination), source_origin: display_origin(source), destination_origin: display_origin(destination), values: values, source_owner: source.storage.clone(), destination_owner: destination.storage.clone() }
}

pub fn (escapes &SymlinkEscapes['a]) len['a]() int { return escapes.values.len }

pub fn (escapes &SymlinkEscapes['a]) get['a](index int) &SymlinkEscape['a] {
	return &escapes.values[index]
}

@[markused]
fn (mut escapes SymlinkEscapes['a]) drop['a]() {
	if escapes.dropped { return }
	escapes.dropped = true
	for escapes.values.len > 0 {
		value := escapes.values.pop()
		drop_owned(value)
	}
	escapes.source_owner.drop()
	escapes.destination_owner.drop()
	unsafe { escapes.values.free() }
}

pub struct PermissionContext implements Drop {
pub mut:
	lease arc.Arc[NativeHandle]
}

@[markused]
fn (mut context PermissionContext) drop() { context.lease.drop() }

pub enum DecisionKind {
	allow
	deny
	confirm
}

pub struct PermissionDecision {
pub:
	kind   DecisionKind
	reason string
}

pub struct ProjectFs implements Drop {
pub mut:
	project arc.Arc[NativeHandle]
	fs      arc.Arc[NativeHandle]
}

@[markused]
fn (mut context ProjectFs) drop() {
	context.project.drop()
	context.fs.drop()
}

// A ready path poll owns zero or one Path. Zero means Err for canonicalize,
// and None for the canonicalize-with-ancestors/global-skill helper futures.
pub struct PathPoll implements Drop {
pub:
	ready bool
pub mut:
	paths   []Path
	dropped bool
}

@[markused]
fn (mut result PathPoll) drop() {
	if result.dropped { return }
	result.dropped = true
	release_paths(mut result.paths)
	unsafe { result.paths.free() }
}

pub enum PermissionOptionKind {
	allow_once
	reject_once
}

pub struct PermissionOption {
pub:
	id    string
	label string
	kind  PermissionOptionKind
}

pub struct DecisionPoll {
pub:
	ready     bool
	option_id string
}

pub interface AuthorizationWork {
mut:
	poll(mut host Host) !bool
	drop()
}

// Every async boundary consumes shared owner clones. Native waits must retain
// these owners and cancel/drop them when their returned lease is released.
pub interface Host {
mut:
	path_from_display(display &string) Path
	path_display(path_id u64) string
	path_components(path_id u64) []u64
	component_matches_ignore_ascii_case(component_id u64, name &string) bool
	path_starts_with(path_id u64, root_id u64) bool
	path_strip_prefix(path_id u64, root_id u64) ?Path
	path_join(path_id u64, suffix_id u64) Path
	path_is_empty(path_id u64) bool
	path_parent(path_id u64) ?Path
	path_ancestors(path_id u64) []Path
	local_settings_folder_name() string
	is_agents_skills_path(path_id u64) bool
	config_dir() Path
	worktree_abs_paths(project_id u64) []Path
	find_project_path(project_id u64, path_id u64) ?ProjectPath
	worktree_snapshot(project_id u64, worktree_id u64) ?arc.Arc[NativeHandle]
	snapshot_entry(snapshot_id u64, relative_path_id u64) ?WorktreeEntry
	start_canonicalize(fs arc.Arc[NativeHandle], path Path, with_ancestors bool) arc.Arc[NativeHandle]
	start_canonical_global_skills_dir(fs arc.Arc[NativeHandle]) arc.Arc[NativeHandle]
	poll_path(ticket_id u64) PathPoll
	agent_settings() arc.Arc[NativeHandle]
	decide_permission_for_path(tool_name &string, path &string, settings_id u64) PermissionDecision
	path_matches_always_confirm(tool_name &string, path &string, settings_id u64) bool
	markdown_inline_code(text &string) string
	thread_project_fs(thread_id u64) !ProjectFs
	global_skill_files(project arc.Arc[NativeHandle]) arc.Arc[NativeHandle]
	start_resolve_global_skill(files arc.Arc[NativeHandle], path Path) arc.Arc[NativeHandle]
	permission_context(tool_name string, paths []string, symlink_target bool) PermissionContext
	context_for_agent_skills(context PermissionContext) PermissionContext
	start_authorize(event_stream arc.Arc[NativeHandle], title string, context PermissionContext, always_prompt bool) arc.Arc[NativeHandle]
	poll_authorization(ticket_id u64) !bool
	spawn_authorization(work AuthorizationWork) arc.Arc[NativeHandle]
	start_decision(event_stream arc.Arc[NativeHandle], title ?string, message ?string, options []PermissionOption) arc.Arc[NativeHandle]
	poll_decision(ticket_id u64) !DecisionPoll
}

fn release_handles(mut handles []arc.Arc[NativeHandle]) {
	for handles.len > 0 {
		handle := handles.pop()
		drop_owned(handle)
	}
}

fn release_paths(mut paths []Path) {
	for paths.len > 0 {
		path := paths.pop()
		drop_owned(path)
	}
}

fn clone_paths(paths &[]Path) []Path {
	mut result := []Path{cap: paths.len}
	for index in 0 .. paths.len { result << (*paths)[index].clone() }
	return result
}
