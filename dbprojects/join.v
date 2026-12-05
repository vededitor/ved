// SPDX-License-Identifier: GPL-3.0-or-later
module dbprojects

import json2

fn worktree_index(worktrees &[]Worktree, id u64) ?int {
 for index in 0 .. worktrees.len {if worktrees[index].id == id {return index}}
 return none
}
fn decode_optional_payload(encoded ?string, kind PayloadKind, host &Host) ![]ProtoPayload {
 if value := encoded {
  if value.trim_space() == 'null' {return []ProtoPayload{}}
  return [host.decode_payload(kind,&value)!]
 }
 return []ProtoPayload{}
}

pub fn join_project_internal(project ProjectRow, user_id i64, committer_name ?string, committer_email ?string, connection ConnectionId, role Role, tx &Transaction, mut host Host) !JoinedProject {
 existing := host.query(tx,Query{sql:'SELECT * FROM project_collaborators WHERE project_id = $1',parameters:[number(project.id)]})!
 mut collaborators := existing.collaborators.clone()
 mut replica_ids := []int{}
 for index in 0 .. collaborators.len {replica_ids << collaborators[index].replica_id}
 mut replica_id := host.replica_ids().first_collab
 for (replica_id in replica_ids) {replica_id++}
 inserted := host.query(tx,insert_query('project_collaborators',['project_id','connection_id','connection_server_id','user_id','replica_id','is_host','committer_name','committer_email'],[[number(project.id),number(i64(i32(connection.id))),number(i64(i32(connection.owner_id))),number(user_id),number(i64(replica_id)),SqlValue(false),optional_text(committer_name),optional_text(committer_email)]],[]string{},[]string{},true))!
 if inserted.collaborators.len == 0 {return error('collaborator insert returned no row')}
 collaborators << inserted.collaborators[0].clone()
 db_worktrees := host.query(tx,Query{sql:'SELECT * FROM worktrees WHERE project_id = $1',parameters:[number(project.id)]})!
 mut worktrees := []Worktree{}
 for index in 0 .. db_worktrees.worktrees.len {
  row := &db_worktrees.worktrees[index]
  worktrees << Worktree{id:u64(row.id),abs_path:row.abs_path.clone(),root_name:row.root_name.clone(),visible:row.visible,scan_id:u64(row.scan_id),completed_scan_id:u64(row.completed_scan_id),root_repo_common_dir:row.root_repo_common_dir}
 }
 worktrees.sort(a.id < b.id)
 // Populate worktree entries.
 db_entries := host.query(tx,Query{sql:'SELECT * FROM worktree_entries WHERE project_id = $1 AND is_deleted = FALSE',parameters:[number(project.id)],stream:true})!
 for index in 0 .. db_entries.entries.len {
  entry := &db_entries.entries[index]
  if target := worktree_index(&worktrees,u64(entry.worktree_id)) {
   // This is only used in the summarization backlog, so if it's None,
   // that just means we won't be able to detect when to resummarize
   // based on total number of backlogged bytes - instead, we'd go
   // on number of files only. That shouldn't be a huge deal in practice.
   worktrees[target].entries << Entry{id:u64(entry.id),is_dir:entry.is_dir,path:entry.path.clone(),inode:u64(entry.inode),mtime:Timestamp{u64(entry.mtime_seconds),u32(entry.mtime_nanos)},canonical_path:entry.canonical_path,is_ignored:entry.is_ignored,is_external:entry.is_external,is_hidden:entry.is_hidden,size:none,is_fifo:entry.is_fifo,is_unloaded:entry.is_unloaded}
  }
 }
 // Populate repository entries.
 mut repositories := []UpdateRepository{}
 db_repositories := host.query(tx,Query{sql:'SELECT * FROM project_repositories WHERE project_id = $1 AND is_deleted = FALSE',parameters:[number(project.id)]})!
 for repository_index in 0 .. db_repositories.repositories.len {
  row := &db_repositories.repositories[repository_index]
  statuses := host.query(tx,Query{sql:'SELECT * FROM project_repository_statuses WHERE project_id = $1 AND repository_id = $2 AND is_deleted = FALSE',parameters:[number(project.id),number(row.id)],stream:true})!
  mut updated_statuses := []StatusEntry{}
  for status_index in 0 .. statuses.statuses.len {updated_statuses << host.db_status_to_proto(&statuses.statuses[status_index])!}
  conflicts := if encoded := row.current_merge_conflicts {json2.decode_standard[[]string](encoded,strict:true)!} else {[]string{}}
  branch := decode_optional_payload(row.branch_summary,.branch_summary,&host)!
  head := decode_optional_payload(row.head_commit_details,.head_commit_details,&host)!
  entry_ids := json2.decode_standard[[]u64](row.entry_ids,strict:true) or {return error("failed to deserialize repository's entry ids: ${err}")}
  if legacy_id := row.legacy_worktree_id {
   if target := worktree_index(&worktrees,u64(legacy_id)) {
    worktrees[target].legacy_repository_entries[u64(row.id)] = LegacyRepositoryEntry{repository_id:u64(row.id),updated_statuses:updated_statuses,current_merge_conflicts:conflicts,branch_summary:branch}
   }
  } else {
   linked := if encoded := row.linked_worktrees {host.decode_payloads(.linked_worktree,&encoded) or {[]ProtoPayload{}}} else {[]ProtoPayload{}}
   repositories << UpdateRepository{project_id:u64(row.project_id),id:u64(row.id),abs_path:row.abs_path.clone(),entry_ids:entry_ids,updated_statuses:updated_statuses,current_merge_conflicts:conflicts,branch_summary:branch,head_commit_details:head,scan_id:u64(row.scan_id),is_last_update:true,merge_message:row.merge_message,remote_upstream_url:row.remote_upstream_url,remote_origin_url:row.remote_origin_url,repository_dir_abs_path:row.repository_dir_abs_path,common_dir_abs_path:row.common_dir_abs_path,linked_worktrees:linked}
  }
 }
 // Populate worktree diagnostic summaries.
 diagnostics := host.query(tx,Query{sql:'SELECT * FROM worktree_diagnostic_summaries WHERE project_id = $1',parameters:[number(project.id)],stream:true})!
 for index in 0 .. diagnostics.diagnostics.len {
  row := &diagnostics.diagnostics[index]
  if target := worktree_index(&worktrees,u64(row.worktree_id)) {
   worktrees[target].diagnostic_summaries << DiagnosticSummary{row.path.clone(),u64(row.language_server_id),u32(row.error_count),u32(row.warning_count)}
  }
 }
 // Populate worktree settings files
 settings := host.query(tx,Query{sql:'SELECT * FROM worktree_settings_files WHERE project_id = $1',parameters:[number(project.id)],stream:true})!
 for index in 0 .. settings.settings.len {
  row := &settings.settings[index]
  if target := worktree_index(&worktrees,u64(row.worktree_id)) {worktrees[target].settings_files << row.clone()}
 }
 // Populate language servers.
 servers := host.query(tx,Query{sql:'SELECT * FROM language_servers WHERE project_id = $1',parameters:[number(project.id)]})!
 mut language_servers := []ProjectLanguageServer{}
 for index in 0 .. servers.language_servers.len {
  row := &servers.language_servers[index]
  worktree_id := if id := row.worktree_id {?u64(u64(id))} else {none}
  language_servers << ProjectLanguageServer{LanguageServer{u64(row.id),row.name.clone(),row.language_name.clone(),worktree_id},row.capabilities.clone()}
 }
 mut projected := []ProjectCollaborator{}
 final_collaborators := collaborators
 for index in 0 .. final_collaborators.len {
  row := &final_collaborators[index]
  projected << ProjectCollaborator{row.connection(),row.user_id,row.replica_id,row.is_host,row.committer_name,row.committer_email}
 }
 features := json2.decode_standard[[]string](project.features,strict:true) or {[]string{}}
 return JoinedProject{Project{id:project.id,role:role,collaborators:projected,worktrees:worktrees,repositories:repositories,language_servers:language_servers,path_style:if project.windows_paths {.windows} else {.unix},features:features},replica_id}
}
