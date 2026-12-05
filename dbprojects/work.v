// SPDX-License-Identifier: GPL-3.0-or-later
module dbprojects


enum WorkKind {
	count
	share
	delete
	unshare
	update
	worktree
	repository
	remove_repository
	diagnostic
	language_server
	settings
	get
	join
	leave
	check_host
	host_read
	host_write
	buffer_connections
	connections
	room_id
	participants
	follow
	unfollow
}
// An unpolled future owns its input snapshot and a real database lease.
// An executor may move Work to its queue and later call run exactly once.
pub struct Work implements Drop {
mut:
	database Database
	kind WorkKind
	project_id i64
	room_id i64
	connection ConnectionId
	other_connection ConnectionId
	user_id i64
	is_ssh_project bool
	windows_paths bool
	features []string
	worktrees []WorktreeMetadata
	worktree_updates []UpdateWorktree
	repository_updates []UpdateRepository
	repository_removals []RemoveRepository
	diagnostic_updates []UpdateDiagnosticSummary
	server_updates []StartLanguageServer
	settings_updates []UpdateWorktreeSettings
	committer_name ?string
	committer_email ?string
	capability Capability
	exclude_dev_server bool
}
@[markused]
pub fn (mut work Work) drop() {
 work.database.drop()
 work.features = []string{}
 work.worktrees = []WorktreeMetadata{}
 work.worktree_updates = []UpdateWorktree{}
 work.repository_updates = []UpdateRepository{}
 work.repository_removals = []RemoveRepository{}
 work.diagnostic_updates = []UpdateDiagnosticSummary{}
 work.server_updates = []StartLanguageServer{}
 work.settings_updates = []UpdateWorktreeSettings{}
 work.committer_name = none
 work.committer_email = none
}
pub fn (db &Database) project_count_excluding_admins() Work {
 return Work{database:db.clone(),kind:.count,}
}
pub fn (db &Database) share_project(room_id i64, connection ConnectionId, worktrees &[]WorktreeMetadata, is_ssh_project bool, windows_paths bool, features &[]string) Work {
 return Work{database:db.clone(),kind:.share,room_id:room_id,connection:connection,worktrees:worktrees.clone(),is_ssh_project:is_ssh_project,windows_paths:windows_paths,features:features.clone()}
}
pub fn (db &Database) delete_project(project_id i64) Work {
 return Work{database:db.clone(),kind:.delete,project_id:project_id}
}
pub fn (db &Database) unshare_project(project_id i64, connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.unshare,project_id:project_id,connection:connection}
}
pub fn (db &Database) update_project(project_id i64, connection ConnectionId, worktrees &[]WorktreeMetadata) Work {
 return Work{database:db.clone(),kind:.update,project_id:project_id,connection:connection,worktrees:worktrees.clone()}
}
pub fn (db &Database) update_worktree(update &UpdateWorktree, connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.worktree,project_id:i64(update.project_id),connection:connection,worktree_updates:[update.clone()]}
}
pub fn (db &Database) update_repository(update &UpdateRepository, connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.repository,project_id:i64(update.project_id),connection:connection,repository_updates:[update.clone()]}
}
pub fn (db &Database) remove_repository(remove &RemoveRepository, connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.remove_repository,project_id:i64(remove.project_id),connection:connection,repository_removals:[remove.clone()]}
}
pub fn (db &Database) update_diagnostic_summary(update &UpdateDiagnosticSummary, connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.diagnostic,project_id:i64(update.project_id),connection:connection,diagnostic_updates:[update.clone()]}
}
pub fn (db &Database) start_language_server(update &StartLanguageServer, connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.language_server,project_id:i64(update.project_id),connection:connection,server_updates:[update.clone()]}
}
pub fn (db &Database) update_worktree_settings(update &UpdateWorktreeSettings, connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.settings,project_id:i64(update.project_id),connection:connection,settings_updates:[update.clone()]}
}
pub fn (db &Database) get_project(project_id i64) Work {
 return Work{database:db.clone(),kind:.get,project_id:project_id}
}
pub fn (db &Database) join_project(project_id i64, connection ConnectionId, user_id i64, committer_name ?string, committer_email ?string) Work {
 return Work{database:db.clone(),kind:.join,project_id:project_id,connection:connection,user_id:user_id,committer_name:committer_name,committer_email:committer_email}
}
pub fn (db &Database) leave_project(project_id i64, connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.leave,project_id:project_id,connection:connection}
}
pub fn (db &Database) check_user_is_project_host(project_id i64, connection_id ConnectionId) Work {
 return Work{database:db.clone(),kind:.check_host,project_id:project_id,connection:connection_id}
}
pub fn (db &Database) host_for_read_only_project_request(project_id i64, connection_id ConnectionId) Work {
 return Work{database:db.clone(),kind:.host_read,project_id:project_id,connection:connection_id}
}
pub fn (db &Database) host_for_mutating_project_request(project_id i64, connection_id ConnectionId) Work {
 return Work{database:db.clone(),kind:.host_write,project_id:project_id,connection:connection_id}
}
pub fn (db &Database) connections_for_buffer_update(project_id i64, connection_id ConnectionId, capability Capability) Work {
 return Work{database:db.clone(),kind:.buffer_connections,project_id:project_id,connection:connection_id,capability:capability}
}
pub fn (db &Database) project_connection_ids(project_id i64, connection_id ConnectionId, exclude_dev_server bool) Work {
 return Work{database:db.clone(),kind:.connections,project_id:project_id,connection:connection_id,exclude_dev_server:exclude_dev_server}
}
pub fn (db &Database) room_id_for_project(project_id i64) Work {
 return Work{database:db.clone(),kind:.room_id,project_id:project_id}
}
pub fn (db &Database) check_room_participants(room_id i64, leader_id ConnectionId, follower_id ConnectionId) Work {
 return Work{database:db.clone(),kind:.participants,room_id:room_id,connection:leader_id,other_connection:follower_id}
}
pub fn (db &Database) follow(room_id i64, project_id i64, leader_connection ConnectionId, follower_connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.follow,room_id:room_id,project_id:project_id,connection:leader_connection,other_connection:follower_connection}
}
pub fn (db &Database) unfollow(room_id i64, project_id i64, leader_connection ConnectionId, follower_connection ConnectionId) Work {
 return Work{database:db.clone(),kind:.unfollow,room_id:room_id,project_id:project_id,connection:leader_connection,other_connection:follower_connection}
}

pub fn (work Work) run(mut host Host) !TransactionGuard {
 defer {drop_owned(work)}
 return work.run_borrowed(mut host)
}

fn (work &Work) run_borrowed(mut host Host) !TransactionGuard {
 if work.kind == .worktree {
  update := &work.worktree_updates[0]
  limit := host.max_worktree_update_chunk_size()
  if update.removed_entries.len > limit || update.updated_entries.len > limit {
   return error('invalid worktree update. removed entries: ${update.removed_entries.len}, updated entries: ${update.updated_entries.len}')
  }
 }
 mut settings_kind := 0
 if work.kind == .settings {
  settings_kind = if kind := work.settings_updates[0].kind {
   message := 'unknown worktree settings kind: ${kind}'
   host.settings_kind(kind) or {return error(message)}
  } else {host.default_settings_kind()}
 }
 scope := if work.kind in [.share,.follow,.unfollow] { Scope{.room,work.room_id} } else if work.kind in [.count,.delete,.get,.room_id,.participants] { Scope{.database,0} } else { Scope{.project,work.project_id} }
 mut tx := host.begin(&work.database,scope)!
 defer {drop_owned(tx)}
 result := work.execute(&tx,settings_kind,mut host)!
 host.commit(&tx)!
 tx.committed = true
 mut locks := []LockHandle{}
 if work.kind !in [.count,.delete,.get,.room_id,.participants,.check_host,.host_read,.host_write] {
  for index in 0 .. tx.locks.len { locks << tx.locks[index].clone() }
 }
 return TransactionGuard{value:result,locks:locks}
}
