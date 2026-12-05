// SPDX-License-Identifier: GPL-3.0-or-later
module dbprojects

import json2

fn (work &Work) execute(tx &Transaction, settings_kind int, mut host Host) !Outcome {
 match work.kind {
  .count {
   rows := host.query(tx,Query{sql:'SELECT COUNT(projects.id) AS count FROM projects INNER JOIN users ON users.id = projects.host_user_id WHERE users.admin = FALSE'})!
   return Outcome(u64(rows.count or {0}))
  }
  .share { return Outcome(work.share_in_transaction(tx,mut host)!) }
  .delete {
   host.query(tx,Query{sql:'DELETE FROM projects WHERE id = $1',parameters:[number(work.project_id)]})!
   return Outcome(Empty{})
  }
  .unshare {
   guests := project_guest_connection_ids(work.project_id,tx,mut host)!
   rows := host.query(tx,Query{sql:'SELECT * FROM projects WHERE id = $1 LIMIT 1',parameters:[number(work.project_id)]})!
   if rows.projects.len == 0 {return error('project not found')}
   project := &rows.projects[0]
   rooms := optional_room(project,tx,mut host)!
   if project.host_connection()! != work.connection {return error('cannot unshare a project hosted by another user')}
   return Outcome(UnsharedProject{true,rooms,guests})
  }
  .update {
   project := select_host_project(work.project_id,work.connection,'no such project',tx,mut host)!
   update_project_worktrees(project.id,&work.worktrees,tx,mut host)!
   guests := project_guest_connection_ids(project.id,tx,mut host)!
   rooms := optional_room(&project,tx,mut host)!
   return Outcome(UpdatedProject{rooms,guests})
  }
  .worktree {
   update_worktree_in_transaction(&work.worktree_updates[0],work.connection,tx,mut host)!
   return Outcome(project_guest_connection_ids(work.project_id,tx,mut host)!)
  }
  .repository {
   update_repository_in_transaction(&work.repository_updates[0],tx,mut host)!
   return Outcome(project_guest_connection_ids(work.project_id,tx,mut host)!)
  }
  .remove_repository {
   remove := &work.repository_removals[0]
   // scan_id: ActiveValue::Set(update.scan_id as i64),
   host.query(tx,Query{sql:'UPDATE project_repositories SET is_deleted = TRUE WHERE project_id = $1 AND id = $2',parameters:[number(work.project_id),number(i64(remove.id))]})!
   return Outcome(project_guest_connection_ids(work.project_id,tx,mut host)!)
  }
  .diagnostic {
   update_diagnostic_in_transaction(&work.diagnostic_updates[0],work.connection,tx,mut host)!
   return Outcome(project_guest_connection_ids(work.project_id,tx,mut host)!)
  }
  .language_server {
   start_server_in_transaction(&work.server_updates[0],work.connection,tx,mut host)!
   return Outcome(project_guest_connection_ids(work.project_id,tx,mut host)!)
  }
  .settings {
   update_settings_in_transaction(&work.settings_updates[0],work.connection,settings_kind,tx,mut host)!
   return Outcome(project_guest_connection_ids(work.project_id,tx,mut host)!)
  }
  .get { return Outcome(get_project_row(work.project_id,tx,mut host)!) }
  .join {
   access := access_project(work.project_id,work.connection,.read_only,tx,mut host)!
   return Outcome(join_project_internal(access.project,work.user_id,work.committer_name,work.committer_email,work.connection,access.role,tx,mut host)!)
  }
  .leave {return Outcome(work.leave_in_transaction(tx,mut host)!)}
  .check_host {
   select_host_project(work.project_id,work.connection,'failed to read project host',tx,mut host)!
   return Outcome(Empty{})
  }
  .host_read,.host_write {
   capability := if work.kind == .host_read {Capability.read_only} else {Capability.read_write}
   access := access_project(work.project_id,work.connection,capability,tx,mut host)!
   return Outcome(access.project.host_connection()!)
  }
  .buffer_connections {
   // Authorize
   access := access_project(work.project_id,work.connection,work.capability,tx,mut host)!
   owner := access.project.host_connection()!
   rows := host.query(tx,Query{sql:'SELECT * FROM project_collaborators WHERE project_id = $1',parameters:[number(work.project_id)]})!
   mut guests := []ConnectionId{}
   for index in 0 .. rows.collaborators.len {
    if !rows.collaborators[index].is_host {guests << rows.collaborators[index].connection()}
   }
   return Outcome(BufferConnections{owner,guests})
  }
  .connections {return Outcome(internal_project_connection_ids(work.project_id,work.connection,work.exclude_dev_server,tx,mut host)!)}
  .room_id {
   rows := host.query(tx,Query{sql:'SELECT * FROM projects WHERE id = $1 LIMIT 1',parameters:[number(work.project_id)]})!
   return Outcome(OptionalRoomId{if rows.projects.len > 0 {rows.projects[0].room_id} else {none}})
  }
  .participants {
   rows := host.query(tx,Query{sql:'SELECT COUNT(*) AS count FROM room_participants WHERE room_id = $1 AND ((answering_connection_id = $2 AND answering_connection_server_id = $3) OR (answering_connection_id = $4 AND answering_connection_server_id = $5))',parameters:[number(work.room_id),number(i64(i32(work.connection.id))),number(i64(i32(work.connection.owner_id))),number(i64(i32(work.other_connection.id))),number(i64(i32(work.other_connection.owner_id)))]})!
   if (rows.count or {0}) < 2 {return error('not room participants')}
   return Outcome(Empty{})
  }
  .follow,.unfollow {
   values := [number(work.room_id),number(work.project_id),number(i64(i32(work.connection.owner_id))),number(i64(i32(work.connection.id))),number(i64(i32(work.other_connection.owner_id))),number(i64(i32(work.other_connection.id)))]
   if work.kind == .follow {
    host.query(tx,insert_query('followers',['room_id','project_id','leader_connection_server_id','leader_connection_id','follower_connection_server_id','follower_connection_id'],[values],[]string{},[]string{},false))!
   } else {
    host.query(tx,Query{sql:'DELETE FROM followers WHERE room_id = $1 AND project_id = $2 AND leader_connection_server_id = $3 AND leader_connection_id = $4 AND follower_connection_server_id = $5 AND follower_connection_id = $6',parameters:values})!
   }
   return Outcome(host.get_room(work.room_id,tx)!)
  }
 }
}

fn (work &Work) share_in_transaction(tx &Transaction, mut host Host) !SharedProject {
 participants := host.query(tx,Query{sql:'SELECT * FROM room_participants WHERE answering_connection_id = $1 AND answering_connection_server_id = $2 LIMIT 1',parameters:[number(i64(i32(work.connection.id))),number(i64(i32(work.connection.owner_id)))]})!
 if participants.participants.len == 0 {return error('could not find participant')}
 participant := participants.participants[0]
 if participant.room_id != work.room_id {return error('shared project on unexpected room')}
 if !host.can_edit_projects(participant.role or {Role.member}) {return error('guests cannot share projects')}
 inserted := host.query(tx,insert_query('projects',['room_id','host_user_id','host_connection_id','host_connection_server_id','windows_paths','features'],[[number(participant.room_id),number(participant.user_id),number(i64(i32(work.connection.id))),number(i64(i32(work.connection.owner_id))),SqlValue(work.windows_paths),SqlValue(json2.encode(work.features))]],[]string{},[]string{},true))!
 if inserted.projects.len == 0 {return error('project insert returned no row')}
 project_id := inserted.projects[0].id
 insert_worktrees(project_id,&work.worktrees,false,tx,mut host)!
 ids := host.replica_ids()
 replica := if work.is_ssh_project {ids.remote_server} else {ids.local}
 host.query(tx,insert_query('project_collaborators',['project_id','connection_id','connection_server_id','user_id','replica_id','is_host','committer_name','committer_email'],[[number(project_id),number(i64(i32(work.connection.id))),number(i64(i32(work.connection.owner_id))),number(participant.user_id),number(i64(replica)),SqlValue(true),SqlValue(SqlNull{}),SqlValue(SqlNull{})]],[]string{},[]string{},false))!
 room := host.get_room(work.room_id,tx)!
 return SharedProject{project_id,room}
}

fn (work &Work) leave_in_transaction(tx &Transaction, mut host Host) !LeftProjectResult {
 deleted := host.query(tx,Query{sql:'DELETE FROM project_collaborators WHERE project_id = $1 AND connection_id = $2 AND connection_server_id = $3',parameters:[number(work.project_id),number(i64(i32(work.connection.id))),number(i64(i32(work.connection.owner_id)))]})!
 if deleted.affected == 0 {return error('not a collaborator on this project')}
 project := get_project_row(work.project_id,tx,mut host)!
 rows := host.query(tx,Query{sql:'SELECT * FROM project_collaborators WHERE project_id = $1',parameters:[number(work.project_id)]})!
 mut ids := []ConnectionId{}
 for index in 0 .. rows.collaborators.len {ids << rows.collaborators[index].connection()}
 host.query(tx,Query{sql:'DELETE FROM followers WHERE (project_id = $1 AND leader_connection_server_id = $2 AND leader_connection_id = $3) OR (project_id = $1 AND follower_connection_server_id = $2 AND follower_connection_id = $3)',parameters:[number(work.project_id),number(i64(work.connection.owner_id)),number(i64(work.connection.id))]})!
 rooms := optional_room(&project,tx,mut host)!
 return LeftProjectResult{rooms,LeftProject{work.project_id,work.connection == project.host_connection()!,ids}}
}
