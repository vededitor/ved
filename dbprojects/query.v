// SPDX-License-Identifier: GPL-3.0-or-later
module dbprojects

fn number(value i64) SqlValue { return SqlValue(value) }
fn text_value(value &string) SqlValue { return SqlValue(value.clone()) }
fn optional_text(value ?string) SqlValue {
 if text := value { return SqlValue(text.clone()) }
 return SqlValue(SqlNull{})
}
fn optional_number(value ?i64) SqlValue {
 if item := value { return SqlValue(item) }
 return SqlValue(SqlNull{})
}
fn insert_query(table string, columns []string, rows [][]SqlValue, conflicts []string, updates []string, returning bool) Query {
 mut parameters := []SqlValue{}
 mut groups := []string{}
 for row in rows {
  mut marks := []string{}
  for value in row {
   parameters << value
   marks << '$' + parameters.len.str()
  }
  groups << '(' + marks.join(', ') + ')'
 }
 mut sql := 'INSERT INTO ' + table + ' (' + columns.join(', ') + ') VALUES ' + groups.join(', ')
 if conflicts.len > 0 {
  mut assignments := []string{}
  for column in updates { assignments << column + ' = EXCLUDED.' + column }
  sql += ' ON CONFLICT (' + conflicts.join(', ') + ') DO UPDATE SET ' + assignments.join(', ')
 }
 if returning { sql += ' RETURNING *' }
 return Query{sql: sql, parameters: parameters}
}
fn in_clause(start int, count int) string {
 if count == 0 { return 'NULL' }
 mut values := []string{}
 for index in 0 .. count { values << '$' + (start + index).str() }
 return values.join(', ')
}
fn get_project_row(project_id i64, tx &Transaction, mut host Host) !ProjectRow {
 rows := host.query(tx, Query{sql:'SELECT * FROM projects WHERE id = $1 LIMIT 1', parameters:[number(project_id)]})!
 if rows.projects.len == 0 { return error('no such project') }
 return rows.projects[0].clone()
}
fn select_host_project(project_id i64, connection ConnectionId, missing string, tx &Transaction, mut host Host) !ProjectRow {
 rows := host.query(tx, Query{sql:'SELECT * FROM projects WHERE id = $1 AND host_connection_id = $2 AND host_connection_server_id = $3 LIMIT 1', parameters:[number(project_id), number(i64(i32(connection.id))), number(i64(i32(connection.owner_id)))]})!
 if rows.projects.len == 0 { return error(missing) }
 return rows.projects[0].clone()
}
fn require_host(project_id i64, connection ConnectionId, tx &Transaction, mut host Host) !ProjectRow {
 project := get_project_row(project_id, tx, mut host)!
 if project.host_connection()! != connection { return error("can't update a project hosted by someone else") }
 return project
}
fn optional_room(project &ProjectRow, tx &Transaction, mut host Host) ![]Room {
 if id := project.room_id { return [host.get_room(id, tx)!] }
 return []Room{}
}
fn metadata_values(project_id i64, worktree &WorktreeMetadata) []SqlValue {
 return [number(i64(worktree.id)),number(project_id),text_value(&worktree.abs_path),text_value(&worktree.root_name),SqlValue(worktree.visible),number(0),number(0),SqlValue(SqlNull{})]
}
fn insert_worktrees(project_id i64, worktrees &[]WorktreeMetadata, conflict bool, tx &Transaction, mut host Host) ! {
 if worktrees.len == 0 { return }
 mut rows := [][]SqlValue{}
 for index in 0 .. worktrees.len { rows << metadata_values(project_id, &(*worktrees)[index]) }
 host.query(tx, insert_query('worktrees',['id','project_id','abs_path','root_name','visible','scan_id','completed_scan_id','root_repo_common_dir'], rows, if conflict {['project_id','id']} else {[]string{}}, if conflict {['root_name']} else {[]string{}}, false))!
}

pub fn update_project_worktrees(project_id i64, worktrees &[]WorktreeMetadata, tx &Transaction, mut host Host) ! {
 insert_worktrees(project_id, worktrees, true, tx, mut host)!
 mut params := [number(project_id)]
 for item in worktrees { params << number(i64(item.id)) }
 // SeaORM's empty NOT IN predicate is true, removing every old worktree.
 predicate := if worktrees.len == 0 { 'TRUE' } else {'id NOT IN (' + in_clause(2,worktrees.len) + ')'}
 host.query(tx,Query{sql:'DELETE FROM worktrees WHERE project_id = $1 AND ' + predicate,parameters:params})!
}

pub fn access_project(project_id i64, connection ConnectionId, capability Capability, tx &Transaction, mut host Host) !AccessResult {
 project := get_project_row(project_id,tx,mut host)!
 mut role := Role.banned
 if room_id := project.room_id {
  rows := host.query(tx,Query{sql:'SELECT * FROM room_participants WHERE room_id = $1 AND answering_connection_id = $2 LIMIT 1',parameters:[number(room_id),number(i64(connection.id))]})!
  if rows.participants.len > 0 { role = rows.participants[0].role or { Role.banned } }
 }
 match capability {
  .read_write { if !host.can_edit_projects(role) {return error('not authorized to edit projects')} }
  .read_only { if !host.can_read_projects(role) {return error('not authorized to read projects')} }
 }
 return AccessResult{project,role}
}

pub fn project_guest_connection_ids(project_id i64, tx &Transaction, mut host Host) ![]ConnectionId {
 rows := host.query(tx,Query{sql:'SELECT * FROM project_collaborators WHERE project_id = $1 AND is_host = FALSE',parameters:[number(project_id)],stream:true})!
 mut result := []ConnectionId{}
 for index in 0 .. rows.collaborators.len { result << rows.collaborators[index].connection() }
 return result
}

pub fn internal_project_connection_ids(project_id i64, connection ConnectionId, exclude_dev_server bool, tx &Transaction, mut host Host) !ConnectionSet {
 project := get_project_row(project_id,tx,mut host)!
 rows := host.query(tx,Query{sql:'SELECT * FROM project_collaborators WHERE project_id = $1',parameters:[number(project_id)],stream:true})!
 mut result := []ConnectionId{}
 if owner := project.host_connection() {
  if !exclude_dev_server { result << owner }
 } else { host.log_error(err.msg()) }
 for index in 0 .. rows.collaborators.len {
  value := rows.collaborators[index].connection()
  if value !in result { result << value }
 }
 if connection in result { return ConnectionSet{result} }
 if owner := project.host_connection() { if owner == connection { return ConnectionSet{result} } }
 return error("can only send project updates to a project you're in")
}
