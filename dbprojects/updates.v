// SPDX-License-Identifier: GPL-3.0-or-later
module dbprojects

import json2

fn update_worktree_in_transaction(update &UpdateWorktree, connection ConnectionId, tx &Transaction, mut host Host) ! {
 project_id := i64(update.project_id)
 worktree_id := i64(update.worktree_id)
 // Ensure the update comes from the host.
 select_host_project(project_id,connection,'no such project: ${project_id}',tx,mut host)!
 // Update metadata.
 mut params := [text_value(&update.root_name),number(i64(update.scan_id)),text_value(&update.abs_path),optional_text(update.root_repo_common_dir),number(project_id),number(worktree_id)]
 mut sql := 'UPDATE worktrees SET root_name = $1, scan_id = $2, abs_path = $3, root_repo_common_dir = $4'
 if update.is_last_update {sql += ', completed_scan_id = $2'}
 sql += ' WHERE project_id = $5 AND id = $6'
 host.query(tx,Query{sql:sql,parameters:params})!
 if update.updated_entries.len > 0 {
  mut values := [][]SqlValue{}
  for index in 0 .. update.updated_entries.len {
   entry := &update.updated_entries[index]
   mtime := entry.mtime or {Timestamp{}}
   values << [number(project_id),number(worktree_id),number(i64(entry.id)),SqlValue(entry.is_dir),text_value(&entry.path),number(i64(entry.inode)),number(i64(mtime.seconds)),number(i64(i32(mtime.nanos))),optional_text(entry.canonical_path),SqlValue(entry.is_ignored),SqlValue(SqlNull{}),SqlValue(entry.is_external),SqlValue(false),SqlValue(entry.is_hidden),number(i64(update.scan_id)),SqlValue(entry.is_fifo),SqlValue(entry.is_unloaded)]
  }
  host.query(tx,insert_query('worktree_entries',['project_id','worktree_id','id','is_dir','path','inode','mtime_seconds','mtime_nanos','canonical_path','is_ignored','git_status','is_external','is_deleted','is_hidden','scan_id','is_fifo','is_unloaded'],values,['project_id','worktree_id','id'],['is_dir','path','inode','mtime_seconds','mtime_nanos','canonical_path','is_ignored','is_hidden','scan_id','is_unloaded'],false))!
 }
 if update.removed_entries.len > 0 {
  mut removed := [number(i64(update.scan_id)),number(project_id),number(worktree_id)]
  for id in update.removed_entries {removed << number(i64(id))}
  host.query(tx,Query{sql:'UPDATE worktree_entries SET is_deleted = TRUE, scan_id = $1 WHERE project_id = $2 AND worktree_id = $3 AND id IN (' + in_clause(4,update.removed_entries.len) + ')',parameters:removed})!
 }
}

fn optional_payload(values &[]ProtoPayload, host &Host) SqlValue {
 if values.len == 0 {return SqlValue(SqlNull{})}
 return SqlValue(host.encode_payload(&(*values)[0]))
}

fn update_repository_in_transaction(update &UpdateRepository, tx &Transaction, mut host Host) ! {
 project_id := i64(update.project_id)
 repository_id := i64(update.id)
 values := [number(project_id),number(repository_id),SqlValue(SqlNull{}),text_value(&update.abs_path),SqlValue(json2.encode(update.entry_ids)),number(i64(update.scan_id)),SqlValue(false),optional_payload(&update.branch_summary,&host),optional_payload(&update.head_commit_details,&host),SqlValue(json2.encode(update.current_merge_conflicts)),optional_text(update.merge_message),optional_text(update.remote_upstream_url),optional_text(update.remote_origin_url),optional_text(update.repository_dir_abs_path),optional_text(update.common_dir_abs_path),SqlValue(host.encode_payloads(&update.linked_worktrees))]
 host.query(tx,insert_query('project_repositories',['project_id','id','legacy_worktree_id','abs_path','entry_ids','scan_id','is_deleted','branch_summary','head_commit_details','current_merge_conflicts','merge_message','remote_upstream_url','remote_origin_url','repository_dir_abs_path','common_dir_abs_path','linked_worktrees'],[values],['project_id','id'],['scan_id','branch_summary','entry_ids','abs_path','current_merge_conflicts','head_commit_details','merge_message','repository_dir_abs_path','common_dir_abs_path','linked_worktrees'],false))!
 if update.updated_statuses.len > 0 {
  mut rows := [][]SqlValue{}
  for index in 0 .. update.updated_statuses.len {
   entry := &update.updated_statuses[index]
   converted := host.proto_status_to_db(entry)
   added := if value := entry.diff_stat_added {?i64(i64(i32(value)))} else {none}
   deleted := if value := entry.diff_stat_deleted {?i64(i64(i32(value)))} else {none}
   rows << [number(project_id),number(repository_id),number(i64(update.scan_id)),SqlValue(false),text_value(&converted.repo_path),number(0),number(i64(converted.status_kind)),number(i64(converted.first_status)),number(i64(converted.second_status)),optional_number(added),optional_number(deleted)]
  }
  host.query(tx,insert_query('project_repository_statuses',['project_id','repository_id','scan_id','is_deleted','repo_path','status','status_kind','first_status','second_status','lines_added','lines_deleted'],rows,['project_id','repository_id','repo_path'],['scan_id','status_kind','first_status','second_status','lines_added','lines_deleted'],false))!
 }
 if update.removed_statuses.len > 0 {
  mut params := [number(i64(update.scan_id)),number(project_id),number(repository_id)]
  for index in 0 .. update.removed_statuses.len {params << text_value(&update.removed_statuses[index])}
  host.query(tx,Query{sql:'UPDATE project_repository_statuses SET is_deleted = TRUE, scan_id = $1 WHERE project_id = $2 AND repository_id = $3 AND repo_path IN (' + in_clause(4,update.removed_statuses.len) + ')',parameters:params})!
 }
}

fn update_diagnostic_in_transaction(update &UpdateDiagnosticSummary, connection ConnectionId, tx &Transaction, mut host Host) ! {
 if update.summary.len == 0 {return error('invalid summary')}
 summary := &update.summary[0]
 // Ensure the update comes from the host.
 require_host(i64(update.project_id),connection,tx,mut host)!
 // Update summary.
 host.query(tx,insert_query('worktree_diagnostic_summaries',['project_id','worktree_id','path','language_server_id','error_count','warning_count'],[[number(i64(update.project_id)),number(i64(update.worktree_id)),text_value(&summary.path),number(i64(summary.language_server_id)),number(i64(i32(summary.error_count))),number(i64(i32(summary.warning_count)))]],['project_id','worktree_id','path'],['language_server_id','error_count','warning_count'],false))!
}

fn start_server_in_transaction(update &StartLanguageServer, connection ConnectionId, tx &Transaction, mut host Host) ! {
 if update.server.len == 0 {return error('invalid language server')}
 server := &update.server[0]
 // Ensure the update comes from the host.
 require_host(i64(update.project_id),connection,tx,mut host)!
 // Add the newly-started language server.
 worktree := if id := server.worktree_id {?i64(i64(id))} else {none}
 host.query(tx,insert_query('language_servers',['project_id','id','name','language_name','worktree_id','capabilities'],[[number(i64(update.project_id)),number(i64(server.id)),text_value(&server.name),text_value(&server.language_name),optional_number(worktree),text_value(&update.capabilities)]],['project_id','id'],['name','language_name','capabilities','worktree_id'],false))!
}

fn update_settings_in_transaction(update &UpdateWorktreeSettings, connection ConnectionId, kind int, tx &Transaction, mut host Host) ! {
 // Ensure the update comes from the host.
 require_host(i64(update.project_id),connection,tx,mut host)!
 if content := update.content {
  host.query(tx,insert_query('worktree_settings_files',['project_id','worktree_id','path','content','kind','outside_worktree'],[[number(i64(update.project_id)),number(i64(update.worktree_id)),text_value(&update.path),SqlValue(content.clone()),number(i64(kind)),SqlValue(update.outside_worktree or {false})]],['project_id','worktree_id','path'],['content','outside_worktree'],false))!
 } else {
  host.query(tx,Query{sql:'DELETE FROM worktree_settings_files WHERE project_id = $1 AND worktree_id = $2 AND path = $3',parameters:[number(i64(update.project_id)),number(i64(update.worktree_id)),text_value(&update.path)]})!
 }
}
