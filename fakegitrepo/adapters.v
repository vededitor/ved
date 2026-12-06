// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

import sync.arc

const rust_whitespace = ' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

pub struct Metadata implements Copy {
pub:
	present           bool
	is_directory      bool
	mtime_nanoseconds i64
}

pub struct DirectoryEntry implements IClone {
pub:
	path  string
	error Text
}

pub struct RemoveOptions implements Copy {
pub:
	recursive            bool
	ignore_if_not_exists bool
}

pub struct RenameOptions implements Copy {
pub:
	overwrite        bool
	ignore_if_exists bool
	create_parents   bool
}

pub enum IgnoreMatch {
	none
	ignore
	whitelist
}

pub enum NativeKind {
	delay
	snapshot
	ignore_matcher
	graph_sender
	oid_sender
}

pub struct SendPoll implements Copy {
pub:
	pending  bool
	accepted bool
}

// Missing FakeFs/BackgroundExecutor/ignore/channel services are required typed
// contracts. File operations return the completed native await result. The
// fake scheduler and channel sends are explicitly pollable and cancelable.
// Hosts must not reenter a repository while git_state_access is active.
pub interface Host {
	begin_delay() !u64
	poll_delay(id u64) !bool
	release(kind NativeKind, id u64)
	release_host()
	files() []string
	read_file(path &string) ![]u8
	write_file(path &string, bytes &[]u8, append bool) !
	read_dir(path &string) ![]DirectoryEntry
	create_dir(path &string) !
	remove_dir(path &string, options RemoveOptions) !
	rename(old_path &string, new_path &string, options RenameOptions) !
	metadata(path &string) !Metadata
	entry(path &string) !u64
	insert_entry(path &string, snapshot u64) !
	random_oid() Oid
	git_state_access(path &string, write bool) !
	git_state_changed(path &string)
	original_repo_path_from_common_dir(path &string) Text
	build_ignore(root &string, lines &[]string) !u64
	match_ignore(matcher u64, path &string, is_directory bool) IgnoreMatch
	poll_graph_send(sender u64, sequence int, commits &[]arc.Arc[InitialGraphCommitData]) !SendPoll
	poll_oid_send(sender u64, sequence int, oid Oid) !SendPoll
}

pub struct Runtime implements Drop {
mut:
	apis     []Host
	released bool
}

pub fn runtime(host Host) arc.Arc[Runtime] { return arc.new(Runtime{ apis: [host] }) }

pub fn (runtime &'a Runtime) host['a]() &'a Host { return &runtime.apis[0] }

@[markused]
pub fn (mut runtime Runtime) drop() {
	if runtime.released { return }
	runtime.released = true
	for runtime.apis.len > 0 {
		api := runtime.apis.pop()
		api.release_host()
		drop_owned(api)
	}
	runtime.apis = []Host{}
}

pub struct NativeLease implements Drop {
pub:
	id   u64
	kind NativeKind
mut:
	owner    arc.Arc[Runtime] @[required]
	released bool
}

pub fn own_native(owner &arc.Arc[Runtime], kind NativeKind, id u64) arc.Arc[NativeLease] {
	return arc.new(NativeLease{ id: id, kind: kind, owner: owner.clone() })
}

@[markused]
pub fn (mut lease NativeLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.owner.get().host().release(lease.kind, lease.id)
	lease.owner.drop()
}

pub fn (lease &'a NativeLease) host['a]() &'a Host { return lease.owner.get().host() }

pub struct StateRegistry {
pub mut:
	states map[string]FakeGitRepositoryState
}

pub struct CheckpointRegistry {
pub mut:
	entries map[string]arc.Arc[NativeLease]
}

pub struct FakeFs implements IClone, Drop {
pub mut:
	runtime arc.Arc[Runtime] @[required]
	states  SharedCell[StateRegistry]
}

pub fn fake_fs(owner &arc.Arc[Runtime]) FakeFs {
	return FakeFs{ runtime: owner.clone(), states: shared_cell(StateRegistry{}) }
}

pub fn (fs &FakeFs) clone() FakeFs {
	return FakeFs{ runtime: fs.runtime.clone(), states: fs.states.clone() }
}

@[markused]
pub fn (mut fs FakeFs) drop() {
	fs.states.drop()
	fs.runtime.drop()
}

pub fn (fs &FakeFs) set_state(path &string, state FakeGitRepositoryState) {
	mut guard := fs.states.lock()
	defer { guard.drop() }
	mut registry := unsafe { guard.get() }
	registry.states[*path] = state
}

pub fn (fs &FakeFs) state_snapshot(path &string) !FakeGitRepositoryState {
	mut guard := fs.states.lock()
	defer { guard.drop() }
	if *path !in guard.get().states { return error('no git state at ${*path}') }
	return guard.get().states[*path].clone()
}

pub struct RepositoryPaths implements IClone {
pub:
	dot_git_path        string
	repository_dir_path string
	common_dir_path     string
}

pub struct FakeGitRepository implements IClone, Drop {
pub mut:
	fs          FakeFs @[required]
	paths       RepositoryPaths
	checkpoints SharedCell[CheckpointRegistry]
	trusted     arc.Atomic[bool]
}

pub fn new_repository(fs &FakeFs, paths RepositoryPaths) FakeGitRepository {
	return FakeGitRepository{ fs: fs.clone(), paths: paths, checkpoints: shared_cell(CheckpointRegistry{}), trusted: arc.new_atomic(false) }
}

pub fn (repo &FakeGitRepository) clone() FakeGitRepository {
	return FakeGitRepository{ fs: repo.fs.clone(), paths: repo.paths.clone(), checkpoints: repo.checkpoints.clone(), trusted: repo.trusted.clone() }
}

@[markused]
pub fn (mut repo FakeGitRepository) drop() {
	repo.fs.drop()
	repo.checkpoints.drop()
	repo.trusted.drop()
	repo.paths = RepositoryPaths{}
}

pub fn (repo &'a FakeGitRepository) host['a]() &'a Host { return repo.fs.runtime.get().host() }

// Rust Path::join replaces the base for absolute inputs. These string helpers
// preserve that behavior and component boundaries for the local Unix FakeFs.
fn join_path(base &string, child &string) string {
	if child.starts_with('/') { return child.clone() }
	if child.len == 0 { return base.clone() }
	if base.len == 0 { return child.clone() }
	return base.trim_right('/') + '/' + *child
}

fn join_component(base &string, child string) string { return join_path(base, &child) }

fn path_starts_component(path &string, prefix string) bool {
	return path_starts_with(path, &prefix)
}

fn parent_path(path &string) string {
	clean := path.trim_right('/')
	index := clean.last_index('/') or { return '' }
	return if index == 0 { '/'.to_owned() } else { clean[..index] }
}

fn file_name(path &string) string { return path.trim_right('/').all_after_last('/') }

fn path_starts_with(path &string, prefix &string) bool {
	if prefix.len == 0 || *prefix == '.' { return true }
	return *path == *prefix || path.starts_with(prefix.trim_right('/') + '/')
}

fn relative_path(path &string, root &string) ?string {
	if !path_starts_with(path, root) { return none }
	if *path == *root { return ''.to_owned() }
	return (*path)[root.trim_right('/').len + 1..]
}

fn valid_repo_path(path &string) bool {
	if path.starts_with('/') || path.contains('\x00') { return false }
	for component in path.split('/') { if component == '..' { return false } }
	return true
}

fn parse_repo_path(value &string) !string {
	mut path := value.clone()
	for path.starts_with('./') { path = path[2..] }
	for path.len > 1 && path.ends_with('/') { path = path[..path.len - 1] }
	if path.starts_with('/') || path.contains('\x00') { return error('invalid relative path') }
	if path.len > 0 {
		for component in path.split('/') {
			if component == '' || component == '.' || component == '..' {
				return error('invalid relative path')
			}
		}
	}
	return path
}
