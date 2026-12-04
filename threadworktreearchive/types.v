// SPDX-License-Identifier: GPL-3.0-or-later
module threadworktreearchive

import sync.arc

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

fn no_release(_ u64) {}

@[markused]
fn (mut value Resource) drop() {
	if !value.released {
		value.released = true
		if value.id != 0 { value.release(value.id) }
	}
}

struct EntityData implements Owned {
	native Resource
}

pub struct Entity implements Owned, IClone, Drop {
mut:
	owner arc.Arc[threadworktreearchive.EntityData]
}

pub fn new_entity(resource Resource) Entity {
	return Entity{ owner: arc.new(EntityData{resource}) }
}

pub fn (entity &Entity) clone() Entity { return Entity{ owner: entity.owner.clone() } }

@[markused]
fn (mut entity Entity) drop() { entity.owner.drop() }

pub fn (entity &Entity) id() u64 { return entity.owner.get().native.id }

pub fn (entity &Entity) strong_count() u64 { return entity.owner.strong_count() }

pub fn (entity &'a Entity) resource['a]() &'a Resource { return &entity.owner.get().native }

pub enum PathStyle {
	posix
	windows
}

pub enum LogLevel {
	debug
	info
	warning
	error
}

pub struct Timestamp {
pub:
	seconds i64
	nanos   u32
}

pub struct OptionalString implements Owned, IClone {
pub:
	present bool
	value   string
}

pub fn some_string(value string) OptionalString { return OptionalString{true, value} }

pub struct RemoteConnection implements Owned, IClone {
pub:
	present  bool
	identity string
	options  []u8
}

pub fn (connection &RemoteConnection) same_identity(other &RemoteConnection) bool {
	return connection.present == other.present && (!connection.present || connection.identity == other.identity)
}

pub struct AffectedProject implements Owned, IClone {
pub:
	project     Entity
	worktree_id u64
}

pub struct RootPlan implements Owned, IClone {
pub:
	root_path           string
	main_repo_path      string
	affected_projects   []AffectedProject
	worktree_repo       Entity
	branch_name         OptionalString
	remote_connection   RemoteConnection
	recorded_created_at Timestamp
}

struct RootOwner implements Owned, Drop {
mut:
	owner arc.Arc[threadworktreearchive.RootPlan]
}

fn new_root_owner(root RootPlan) RootOwner { return RootOwner{ owner: arc.new(root) } }

@[markused]
fn (mut owner RootOwner) drop() { owner.owner.drop() }

fn (owner &'a RootOwner) get['a]() &'a RootPlan { return owner.owner.get() }

pub struct ArchiveRow implements Owned, IClone {
pub:
	id                   i64
	worktree_path        string
	main_repo_path       string
	branch_name          OptionalString
	staged_commit_hash   string
	unstaged_commit_hash string
	original_commit_hash string
}

pub struct WorktreeSnapshot implements Owned, IClone {
pub:
	id   u64
	path string
}

pub struct RepositorySnapshot implements Owned, IClone {
pub:
	linked         bool
	root_path      string
	main_repo_path OptionalString
	branch_name    OptionalString
	path_style     PathStyle
}

pub struct ThreadEntry implements Owned, IClone {
pub:
	id                i64
	folder_paths      []string
	remote_connection RemoteConnection
}

pub struct WindowRef implements Owned {
pub:
	multi_workspace bool
	entity          Entity
}

pub struct GitSettings implements Owned, IClone {
pub:
	worktree_directory OptionalString
}

pub struct Checkpoint implements Owned, IClone {
pub:
	staged   string
	unstaged string
}

pub enum Operation {
	worktree_created_at
	wait_for_release
	remove_worktree
	forget_created
	connect_reusing_pool
	create_worktree
	initial_scan
	barrier
	head_sha
	archive_checkpoint
	create_archive_record
	link_thread
	delete_archive_record
	update_ref
	delete_ref
	metadata
	resolve_worktree
	repair_worktrees
	create_detached
	change_branch
	checkout_in_worktree
	create_branch
	restore_checkpoint
	record_created
	fetch_archives
	unlink_all
	is_referenced
}

pub struct Request implements Owned, IClone {
pub:
	kind        Operation
	path        string
	second_path string
	text        string
	second_text string
	flag        bool
	id          i64
	thread_id   i64
	remote      RemoteConnection
	record      ArchiveRow
}

pub struct Reply implements Owned {
pub:
	canceled      bool
	failed        bool
	error_message string
	text          OptionalString
	checkpoint    Checkpoint
	created_at    ?Timestamp
	flag          bool
	id            i64
pub mut:
	entities []Entity
	rows     []ArchiveRow
}

// A received result has one concrete owner across nested Result/error branches.
// The native adapter still moves its Reply into this allocation exactly once.
pub struct Response implements Owned, Drop {
mut:
	owner arc.Arc[threadworktreearchive.Reply]
}

fn new_response(reply Reply) Response { return Response{ owner: arc.new(reply) } }

@[markused]
fn (mut response Response) drop() { response.owner.drop() }

pub fn (response &'a Response) get['a]() &'a Reply { return response.owner.get() }

pub fn (reply &Reply) checked(cancel_message &string, context &string) ! {
	if reply.canceled { return error(cancel_message.clone()) }
	if reply.failed {
		if context.len == 0 { return error(reply.error_message.clone()) }
		return error('${*context}: ${reply.error_message}')
	}
}

pub struct RepositoryProject implements Owned, Drop {
pub mut:
	repository Entity
	project    Entity
}

@[markused]
fn (mut pair RepositoryProject) drop() {
	pair.repository.drop()
	pair.project.drop()
}

pub fn archived_worktree_ref_name(id i64) string { return 'refs/archived-worktrees/${id}' }
