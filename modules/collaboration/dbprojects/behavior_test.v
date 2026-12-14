// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module dbprojects

import sync.arc
import json2

__global (
 database_releases int
 lock_releases int
 commits_finished int
 rollbacks_finished int
)
fn release_database(_ u64) {database_releases++}
fn release_lock(_ u64) {lock_releases++}
fn finish_transaction(_ u64, committed bool) {
 if committed {commits_finished++} else {rollbacks_finished++}
}
struct Step implements IClone {
 needle string
 rows Rows
 fail string
}
struct Trace implements IClone {
 sql string
 parameters []SqlValue
 stream bool
}
struct TestHost {
mut:
 steps []Step
 traces []Trace
 scopes []Scope
 commit_calls int
 fail_commit bool
 rooms []i64
 errors []string
}
fn (_ &TestHost) max_worktree_update_chunk_size() int {return 2}
fn (_ &TestHost) replica_ids() ReplicaIds {return ReplicaIds{0,1,2}}
fn (_ &TestHost) can_edit_projects(role Role) bool {return role in [.admin,.member,.talker]}
fn (_ &TestHost) can_read_projects(role Role) bool {return role != .banned}
fn (_ &TestHost) settings_kind(kind int) !int {if kind !in [0,1,2] {return error('unknown')} return kind}
fn (_ &TestHost) default_settings_kind() int {return 0}
fn (_ &TestHost) encode_payload(value &ProtoPayload) string {return value.encoded.clone()}
fn (_ &TestHost) encode_payloads(values &[]ProtoPayload) string {
 mut result := []string{}
 for index in 0 .. values.len {result << values[index].encoded.clone()}
 return '[' + result.join(',') + ']'
}
fn (_ &TestHost) decode_payload(kind PayloadKind, value &string) !ProtoPayload {
 json2.decode_standard[json2.Any](*value)!
 return ProtoPayload{kind,value.clone()}
}
fn (_ &TestHost) decode_payloads(kind PayloadKind, value &string) ![]ProtoPayload {
 decoded := json2.decode_standard[[]string](*value,strict:true)!
 mut result := []ProtoPayload{}
 for item in decoded {result << ProtoPayload{kind,json2.encode(item)}}
 return result
}
fn (_ &TestHost) proto_status_to_db(status &StatusEntry) StatusRow {
 return StatusRow{repo_path:status.repo_path.clone(),status_kind:status.status_kind,first_status:status.first_status,second_status:status.second_status}
}
fn (_ &TestHost) db_status_to_proto(row &StatusRow) !StatusEntry {
 if row.status_kind < 0 {return error('invalid repository status')}
 added := if n := row.lines_added {?u32(u32(n))} else {none}
 deleted := if n := row.lines_deleted {?u32(u32(n))} else {none}
 return StatusEntry{row.repo_path.clone(),row.status_kind,row.first_status,row.second_status,added,deleted}
}
fn (mut host TestHost) begin(_ &Database, scope Scope) !Transaction {
 host.scopes << scope
 mut locks := []LockHandle{}
 if scope.kind != .database {locks << new_lock(7,release_lock)}
 return Transaction{id:u64(host.scopes.len),finish:finish_transaction,locks:locks}
}
fn (mut host TestHost) commit(_ &Transaction) ! {
 host.commit_calls++
 if host.fail_commit {return error('commit failed')}
}
fn (mut host TestHost) query(_ &Transaction, query Query) !Rows {
 host.traces << Trace{query.sql.clone(),query.parameters.clone(),query.stream}
 assert host.steps.len > 0, query.sql
 step := host.steps.pop_left()
 assert query.sql.contains(step.needle), '${query.sql} must contain ${step.needle}'
 if step.fail.len > 0 {return error(step.fail)}
 return step.rows
}
fn (mut host TestHost) get_room(id i64, _ &Transaction) !Room {host.rooms << id return Room{id,'room'}}
fn (mut host TestHost) log_error(message string) {host.errors << message}
fn db() Database {return new_database(1,release_database)}
fn host_connection() ConnectionId {return ConnectionId{10,20}}
fn project_row() ProjectRow {return ProjectRow{id:5,room_id:8,host_connection_id:10,host_connection_server_id:20,features:'[]'}}
fn host_step() Step {return Step{needle:'SELECT * FROM projects',rows:Rows{projects:[project_row()]}}}
fn guest_step() Step {return Step{needle:'is_host = FALSE',rows:Rows{collaborators:[Collaborator{connection_id:11,connection_server_id:21}]}}}
fn empty_step(needle string) Step {return Step{needle:needle}}
fn guarded_share() {
 database := db()
 mut host := TestHost{steps:[Step{needle:'room_participants',rows:Rows{participants:[Participant{room_id:8,user_id:9}]}},Step{needle:'INSERT INTO projects',rows:Rows{projects:[project_row()]}},empty_step('INSERT INTO worktrees'),empty_step('INSERT INTO project_collaborators')]}
 trees := [WorktreeMetadata{1,'/a','a',true}]
 features := ['test']
 result := database.share_project(8,host_connection(),&trees,true,true,&features).run(mut host) or {panic(err)}
 assert result.value is SharedProject
 assert result.value.id == 5 && result.value.room.id == 8
 assert host.scopes == [Scope{.room,8}]
 assert host.traces[1].parameters[5] == SqlValue('["test"]')
 assert host.traces[3].parameters[4] == number(1)
 assert host.traces[2].parameters[5] == number(0)
 assert lock_releases == 0
 assert commits_finished == 1
}
fn abandoned_work() arc.Weak[NativeDatabase] {
 database := db()
 weak := database.owner.downgrade()
 work := database.get_project(5)
 assert work.database.id() == 1
 return weak
}
fn test_future_and_guard_ownership_release() {
 database_releases=0
 lock_releases=0
 commits_finished=0
 weak := abandoned_work()
 assert weak.upgrade() == none
 assert database_releases == 1
 guarded_share()
 assert lock_releases == 1 && database_releases == 2
}
fn test_count_projects_and_missing_rows() {
 database := db()
 mut host := TestHost{steps:[Step{needle:'COUNT(projects.id)',rows:Rows{count:7}},empty_step('COUNT(projects.id)'),host_step(),empty_step('SELECT * FROM projects')]}
 first := database.project_count_excluding_admins().run(mut host) or {panic(err)}
 assert first.value is u64 && first.value == 7
 assert host.traces[0].sql.contains('INNER JOIN users') && host.traces[0].sql.contains('users.admin = FALSE')
 second := database.project_count_excluding_admins().run(mut host) or {panic(err)}
 assert second.value is u64 && second.value == 0
 fetched := database.get_project(5).run(mut host) or {panic(err)}
 assert fetched.value is ProjectRow && fetched.value.id == 5
 missing := database.room_id_for_project(99).run(mut host) or {panic(err)}
 assert missing.value is OptionalRoomId && missing.value.value == none
}
fn test_share_authorization_precedes_inserts() {
 database := db()
 trees := []WorktreeMetadata{}
 features := []string{}
 for participant in [Participant{room_id:9},Participant{room_id:8,role:.guest}] {
  mut host := TestHost{steps:[Step{needle:'room_participants',rows:Rows{participants:[participant]}}]}
  database.share_project(8,host_connection(),&trees,false,false,&features).run(mut host) or {
   assert err.msg() in ['shared project on unexpected room','guests cannot share projects']
   assert host.traces.len == 1 && host.commit_calls == 0
   continue
  }
  assert false
 }
}
fn test_worktree_metadata_conflict_and_empty_removal() {
 database := db()
 trees := [WorktreeMetadata{3,'new-path','new-root',false}]
 mut host := TestHost{steps:[host_step(),empty_step('INSERT INTO worktrees'),empty_step('DELETE FROM worktrees'),guest_step(),host_step(),empty_step('DELETE FROM worktrees'),guest_step()]}
 first := database.update_project(5,host_connection(),&trees).run(mut host) or {panic(err)}
 assert first.value is UpdatedProject && first.value.guests == [ConnectionId{11,21}]
 assert host.traces[1].sql.ends_with('DO UPDATE SET root_name = EXCLUDED.root_name')
 assert host.traces[2].sql.contains('id NOT IN ($2)')
 empty := []WorktreeMetadata{}
 database.update_project(5,host_connection(),&empty).run(mut host) or {panic(err)}
 assert host.traces[5].sql.ends_with('AND TRUE')
}
fn test_worktree_chunk_limits_and_exact_conflict_updates() {
 database := db()
 mut empty_host := TestHost{}
 oversized := UpdateWorktree{project_id:5,removed_entries:[u64(1),2,3]}
 database.update_worktree(&oversized,host_connection()).run(mut empty_host) or {assert err.msg().contains('removed entries: 3')}
 assert empty_host.scopes.len == 0
 update := UpdateWorktree{project_id:5,worktree_id:3,root_name:'root',abs_path:'/r',scan_id:9,is_last_update:true,updated_entries:[Entry{id:4,path:'a',is_fifo:true,is_external:true}],removed_entries:[u64(8)]}
 mut host := TestHost{steps:[host_step(),empty_step('UPDATE worktrees'),empty_step('INSERT INTO worktree_entries'),empty_step('UPDATE worktree_entries'),guest_step()]}
 database.update_worktree(&update,host_connection()).run(mut host) or {panic(err)}
 assert host.traces[1].sql.contains('completed_scan_id = $2')
 conflict := host.traces[2].sql.all_after('DO UPDATE SET ')
 assert conflict.contains('is_unloaded = EXCLUDED.is_unloaded')
 assert !conflict.contains('is_deleted') && !conflict.contains('is_external') && !conflict.contains('is_fifo')
 assert host.traces[2].parameters[6] == number(0) && host.traces[2].parameters[7] == number(0)
 assert host.traces[3].parameters == [number(9),number(5),number(3),number(8)]
}
fn test_repository_updates_retain_exact_conflict_columns() {
 database := db()
 update := UpdateRepository{project_id:5,id:2,entry_ids:[u64(3)],scan_id:4,updated_statuses:[StatusEntry{repo_path:'a',status_kind:2,first_status:1,diff_stat_added:7}],removed_statuses:['b'],remote_origin_url:'remote'}
 mut host := TestHost{steps:[empty_step('INSERT INTO project_repositories'),empty_step('INSERT INTO project_repository_statuses'),empty_step('UPDATE project_repository_statuses'),guest_step(),empty_step('UPDATE project_repositories'),guest_step()]}
 database.update_repository(&update,ConnectionId{}).run(mut host) or {panic(err)}
 assert host.traces[0].parameters[4] == SqlValue('[3]')
 conflicts := host.traces[0].sql.all_after('DO UPDATE SET ')
 assert !conflicts.contains('is_deleted') && !conflicts.contains('remote_origin_url') && !conflicts.contains('remote_upstream_url')
 assert host.traces[1].parameters[9] == number(7)
 assert !host.traces[1].sql.all_after('DO UPDATE SET ').contains('is_deleted')
 remove := RemoveRepository{5,2}
 database.remove_repository(&remove,ConnectionId{}).run(mut host) or {panic(err)}
 assert !host.traces[4].sql.contains('scan_id')
}
fn test_diagnostic_language_server_and_settings_upserts() {
 database := db()
 mut host := TestHost{steps:[host_step(),empty_step('INSERT INTO worktree_diagnostic_summaries'),guest_step(),host_step(),empty_step('INSERT INTO language_servers'),guest_step(),host_step(),empty_step('INSERT INTO worktree_settings_files'),guest_step(),host_step(),empty_step('DELETE FROM worktree_settings_files'),guest_step()]}
 diagnostic := UpdateDiagnosticSummary{project_id:5,worktree_id:3,summary:[DiagnosticSummary{'file',8,2,1}]}
 database.update_diagnostic_summary(&diagnostic,host_connection()).run(mut host) or {panic(err)}
 server := StartLanguageServer{project_id:5,server:[LanguageServer{8,'server','V',u64(3)}],capabilities:'{}'}
 database.start_language_server(&server,host_connection()).run(mut host) or {panic(err)}
 assert host.traces[4].sql.all_after('DO UPDATE SET ').contains('worktree_id = EXCLUDED.worktree_id')
 settings := UpdateWorktreeSettings{project_id:5,worktree_id:3,path:'settings.json',content:'{}',kind:1,outside_worktree:true}
 database.update_worktree_settings(&settings,host_connection()).run(mut host) or {panic(err)}
 assert !host.traces[7].sql.all_after('DO UPDATE SET ').contains('kind')
 assert host.traces[7].parameters[5] == SqlValue(true)
 removed := UpdateWorktreeSettings{project_id:5,worktree_id:3,path:'settings.json'}
 database.update_worktree_settings(&removed,host_connection()).run(mut host) or {panic(err)}
 bad := UpdateWorktreeSettings{kind:90}
 database.update_worktree_settings(&bad,host_connection()).run(mut host) or {assert err.msg() == 'unknown worktree settings kind: 90'}
 assert host.scopes.len == 4
}

fn test_access_roles_host_requests_and_buffer_recipients() {
 database := db()
 mut host := TestHost{steps:[host_step(),Step{needle:'room_id = $1 AND answering_connection_id = $2',rows:Rows{participants:[Participant{role:.guest}]}},host_step(),Step{needle:'room_participants',rows:Rows{participants:[Participant{role:.member}]}},host_step(),Step{needle:'room_participants',rows:Rows{participants:[Participant{role:.member}]}},Step{needle:'project_collaborators',rows:Rows{collaborators:[Collaborator{is_host:true,connection_id:10,connection_server_id:20},Collaborator{connection_id:12,connection_server_id:21}]}}]}
 read := database.host_for_read_only_project_request(5,ConnectionId{40,99}).run(mut host) or {panic(err)}
 assert read.value is ConnectionId && read.value == host_connection()
 assert host.traces[1].parameters == [number(8),number(40)]
 assert !host.traces[1].sql.contains('answering_connection_server_id')
 write := database.host_for_mutating_project_request(5,host_connection()).run(mut host) or {panic(err)}
 assert write.value is ConnectionId
 recipients := database.connections_for_buffer_update(5,host_connection(),.read_write).run(mut host) or {panic(err)}
 assert recipients.value is BufferConnections && recipients.value.guests == [ConnectionId{12,21}]
 mut forbidden := TestHost{steps:[host_step(),empty_step('room_participants')]}
 database.host_for_read_only_project_request(5,host_connection()).run(mut forbidden) or {assert err.msg() == 'not authorized to read projects'}
 assert forbidden.commit_calls == 0
}

fn join_steps(entry_ids string) []Step {
 return [
  host_step(),Step{needle:'room_participants',rows:Rows{participants:[Participant{role:.member}]}},
  Step{needle:'project_collaborators',rows:Rows{collaborators:[Collaborator{replica_id:2,connection_id:10,connection_server_id:20,is_host:true},Collaborator{replica_id:4}]}},
  Step{needle:'INSERT INTO project_collaborators',rows:Rows{collaborators:[Collaborator{replica_id:3,connection_id:12,connection_server_id:20,committer_name:'n'}]}},
  Step{needle:'FROM worktrees',rows:Rows{worktrees:[WorktreeRow{id:7,abs_path:'/seven',root_name:'seven'},WorktreeRow{id:3,abs_path:'/three',root_name:'three',scan_id:9,completed_scan_id:8}]}},
  Step{needle:'FROM worktree_entries',rows:Rows{entries:[EntryRow{worktree_id:3,id:8,path:'x',mtime_seconds:2,mtime_nanos:3,is_fifo:true},EntryRow{worktree_id:99,id:1,path:'orphan'}]}},
  Step{needle:'FROM project_repositories',rows:Rows{repositories:[RepositoryRow{project_id:5,id:4,legacy_worktree_id:3,entry_ids:entry_ids,branch_summary:'{}',current_merge_conflicts:'["conflict"]'},RepositoryRow{project_id:5,id:5,entry_ids:'[7]',head_commit_details:'{}',linked_worktrees:'invalid',scan_id:6,remote_origin_url:'url'}]}},
  Step{needle:'FROM project_repository_statuses',rows:Rows{statuses:[StatusRow{repo_path:'path',status_kind:2,lines_added:4}]}},
  empty_step('FROM project_repository_statuses'),
  Step{needle:'FROM worktree_diagnostic_summaries',rows:Rows{diagnostics:[DiagnosticRow{worktree_id:3,path:'x',language_server_id:5,error_count:1}]}},
  Step{needle:'FROM worktree_settings_files',rows:Rows{settings:[SettingsFile{worktree_id:3,path:'.zed/settings.json',content:'{}',kind:1,outside_worktree:true}]}},
  Step{needle:'FROM language_servers',rows:Rows{language_servers:[LanguageServerRow{id:5,name:'vls',language_name:'V',worktree_id:3,capabilities:'caps'}]}},
 ]
}
fn test_join_reconstructs_sorted_worktrees_legacy_and_modern_repositories() {
 database := db()
 mut host := TestHost{steps:join_steps('[8]')}
 result := database.join_project(5,ConnectionId{12,20},40,'n','email').run(mut host) or {panic(err)}
 assert result.value is JoinedProject
 assert result.value.replica_id == 3
 joined := &result.value.project
 assert joined.worktrees.map(it.id) == [u64(3),7]
 assert joined.worktrees[0].entries.len == 1 && joined.worktrees[0].entries[0].size == none
 assert joined.worktrees[0].entries[0].mtime == ?Timestamp(Timestamp{2,3})
 assert joined.worktrees[0].entries[0].is_fifo
 legacy := joined.worktrees[0].legacy_repository_entries[u64(4)] or {panic('missing legacy')}
 assert legacy.current_merge_conflicts == ['conflict']
 assert legacy.updated_statuses[0].diff_stat_added == ?u32(4)
 assert joined.repositories.len == 1 && joined.repositories[0].entry_ids == [u64(7)]
 assert joined.repositories[0].linked_worktrees.len == 0 && joined.repositories[0].is_last_update
 assert joined.repositories[0].remote_origin_url == ?string('url')
 assert joined.worktrees[0].diagnostic_summaries[0].error_count == 1
 assert joined.worktrees[0].settings_files[0].outside_worktree
 assert joined.language_servers[0].server.worktree_id == ?u64(3)
 assert joined.collaborators.len == 3 && joined.collaborators[2].committer_name == ?string('n')
 assert host.traces[3].parameters[4] == number(3)
 assert host.traces[5].stream && host.traces[7].stream
}
fn test_join_strict_repository_json_errors_rollback() {
 database := db()
 for encoded in ['invalid','["7"]','[1.5]','[-1]','[null]','{}'] {
  before := rollbacks_finished
  mut host := TestHost{steps:join_steps(encoded.clone())}
  database.join_project(5,ConnectionId{12,20},40,none,none).run(mut host) or {
   assert err.msg().contains("failed to deserialize repository's entry ids")
   assert host.commit_calls == 0
   assert rollbacks_finished == before + 1
   continue
  }
  assert false, 'accepted invalid repository entry IDs: ' + encoded
 }
}

fn test_unshare_leave_and_host_checks() {
 database := db()
 mut host := TestHost{steps:[guest_step(),host_step(),Step{needle:'DELETE FROM project_collaborators',rows:Rows{affected:1}},host_step(),Step{needle:'FROM project_collaborators',rows:Rows{collaborators:[Collaborator{connection_id:11,connection_server_id:21}]}},empty_step('DELETE FROM followers'),host_step()]}
 unshared := database.unshare_project(5,host_connection()).run(mut host) or {panic(err)}
 assert unshared.value is UnsharedProject && unshared.value.unshared
 assert unshared.value.guests == [ConnectionId{11,21}]
 left := database.leave_project(5,host_connection()).run(mut host) or {panic(err)}
 assert left.value is LeftProjectResult && left.value.project.should_unshare
 assert host.traces[5].sql.contains(' OR (project_id = $1 AND follower_connection_server_id = $2')
 assert left.value.project.connection_ids == [ConnectionId{11,21}]
 database.check_user_is_project_host(5,host_connection()).run(mut host) or {panic(err)}
 assert host.traces[6].sql.contains('host_connection_server_id = $3')
}
fn test_connection_set_dedup_exclusion_and_authorization() {
 database := db()
 collaborators := Rows{collaborators:[Collaborator{connection_id:11,connection_server_id:21},Collaborator{connection_id:11,connection_server_id:21}]}
 mut host := TestHost{steps:[host_step(),Step{needle:'project_collaborators',rows:collaborators.clone()},host_step(),Step{needle:'project_collaborators',rows:collaborators.clone()},host_step(),Step{needle:'project_collaborators',rows:collaborators.clone()}]}
 included := database.project_connection_ids(5,host_connection(),false).run(mut host) or {panic(err)}
 assert included.value is ConnectionSet && included.value.values == [host_connection(),ConnectionId{11,21}]
 excluded := database.project_connection_ids(5,host_connection(),true).run(mut host) or {panic(err)}
 assert excluded.value is ConnectionSet && excluded.value.values == [ConnectionId{11,21}]
 database.project_connection_ids(5,ConnectionId{99,99},false).run(mut host) or {assert err.msg().contains("project you're in")}
 assert host.commit_calls == 2
}
fn test_follow_unfollow_participant_count_and_delete() {
 database := db()
 mut host := TestHost{steps:[Step{needle:'COUNT(*)',rows:Rows{count:2}},empty_step('INSERT INTO followers'),empty_step('DELETE FROM followers'),empty_step('DELETE FROM projects')]}
 database.check_room_participants(8,host_connection(),ConnectionId{11,21}).run(mut host) or {panic(err)}
 followed := database.follow(8,5,host_connection(),ConnectionId{11,21}).run(mut host) or {panic(err)}
 assert followed.value is Room && followed.value.id == 8
 database.unfollow(8,5,host_connection(),ConnectionId{11,21}).run(mut host) or {panic(err)}
 assert host.traces[2].parameters == [number(8),number(5),number(20),number(10),number(21),number(11)]
 database.delete_project(5).run(mut host) or {panic(err)}
 assert host.scopes.map(it.kind) == [ScopeKind.database,.room,.room,.database]
}
fn test_query_failure_and_commit_failure_roll_back_native_transaction() {
 database := db()
 before := rollbacks_finished
 mut host := TestHost{steps:[Step{needle:'DELETE FROM projects',fail:'query failed'}]}
 database.delete_project(5).run(mut host) or {assert err.msg() == 'query failed'}
 assert host.commit_calls == 0
  assert rollbacks_finished == before + 1
 mut failing := TestHost{steps:[empty_step('DELETE FROM projects')],fail_commit:true}
 database.delete_project(5).run(mut failing) or {assert err.msg() == 'commit failed'}
 assert rollbacks_finished == before + 2
}
