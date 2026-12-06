// SPDX-License-Identifier: GPL-3.0-or-later
module dbrooms

fn collaborator_proto(row &Collaborator) ProjectCollaborator {
	return ProjectCollaborator{row.connection(), row.user_id, row.replica_id, row.is_host, row.committer_name, row.committer_email}
}

fn rejoin(request &RejoinRoom, user_id i64, connection ConnectionId, tx &Transaction, mut host Host) !RejoinedRoom {
	updated := query(tx, mut host, 'UPDATE room_participants SET answering_connection_id = $1, answering_connection_server_id = $2, answering_connection_lost = FALSE WHERE room_id = $3 AND user_id = $4 AND answering_connection_id IS NOT NULL', [
		number(i32(connection.id)),
		number(i32(connection.owner_id)),
		number(request.id),
		number(user_id),
	])!
	if updated.affected == 0 { return error('room does not exist or was already joined') }
	mut reshared := []ResharedProject{}
	mut ids := []i64{}
	for share in request.reshared_projects {
		project_id := share.project_id
		projects := query(tx, mut host, 'SELECT * FROM projects WHERE id = $1 LIMIT 1', [number(project_id)])!
		if projects.projects.len == 0 { return error('project does not exist') }
		project := projects.projects[0]
		if (project.host_user_id or { i64(-1) }) != user_id { return error('no such project') }
		rows := query(tx, mut host, 'SELECT * FROM project_collaborators WHERE project_id = $1', [number(project_id)])!
		mut host_index := -1
		for i, c in rows.collaborators {
			if c.user_id == user_id && c.is_host {
				host_index = i
				break
			}
		}
		if host_index < 0 { return error('host not found among collaborators') }
		old := rows.collaborators[host_index].connection()
		query(tx, mut host, 'UPDATE projects SET host_connection_id = $1, host_connection_server_id = $2 WHERE id = $3', [
			number(i32(connection.id)),
			number(i32(connection.owner_id)),
			number(project_id),
		])!
		query(tx, mut host, 'UPDATE project_collaborators SET connection_id = $1, connection_server_id = $2 WHERE project_id = $3 AND connection_id = $4 AND connection_server_id = $5', [
			number(i32(connection.id)),
			number(i32(connection.owner_id)),
			number(project_id),
			number(i32(old.id)),
			number(i32(old.owner_id)),
		])!
		host.update_project_worktrees(project_id, &share.worktrees, tx)!
		if request.resends_worktree_settings {
			query(tx, mut host, 'DELETE FROM worktree_settings_files WHERE project_id = $1', [number(project_id)])!
		}
		collaborators := collaborators_without(&rows.collaborators, host_index)
		reshared << ResharedProject{project_id, old, collaborators, share.worktrees.clone()}
		ids << project_id
	}
	mut parameters := [number(request.id), number(user_id)]
	parameters << numbers(&ids)
	not_shared := if ids.len == 0 { 'TRUE' } else { 'id NOT IN (' + predicate_ids(&ids, 3) + ')' }
	query(tx, mut host, 'DELETE FROM projects WHERE room_id = $1 AND host_user_id = $2 AND ' + not_shared, parameters)!
	mut rejoined := []RejoinedProject{}
	for project in request.rejoined_projects {
		optional := rejoin_project_internal(&project, user_id, connection, tx, mut host)!
		if item := optional.value {
			rejoined << item
		}
	}
	joined := get_channel_room(request.id, tx, mut host)!
	return RejoinedRoom{joined.room, joined.channel, rejoined, reshared}
}

fn scan_for(scans &[]Scan, id u64) ?i64 {
	for scan in scans { if scan.id == id { return scan.scan_id } }
	return none
}

fn entry_proto(row &EntryRow) Entry {
	return Entry{ id: u64(row.id), is_dir: row.is_dir, path: row.path.clone(), inode: u64(row.inode), mtime: Timestamp{u64(row.mtime_seconds), u32(row.mtime_nanos)}, canonical_path: row.canonical_path, is_ignored: row.is_ignored, is_external: row.is_external, is_hidden: row.is_hidden, size: none, is_fifo: row.is_fifo, is_unloaded: row.is_unloaded }
}

fn selected_scan(scan ?i64, mut parameters []SqlValue) string {
	if id := scan {
		parameters << number(id)
		return 'scan_id > $${parameters.len}'
	}
	return 'is_deleted = FALSE'
}

pub fn rejoin_project_internal(request &RejoinProject, user_id i64, connection ConnectionId, tx &Transaction, mut host Host) !OptionalRejoinedProject {
	projects := query(tx, mut host, 'SELECT * FROM projects WHERE id = $1 LIMIT 1', [number(request.id)])!
	if projects.projects.len == 0 { return OptionalRejoinedProject{} }
	project := projects.projects[0]
	trees := query(tx, mut host, 'SELECT * FROM worktrees WHERE project_id = $1', [number(project.id)])!
	repos := query(tx, mut host, 'SELECT * FROM project_repositories WHERE project_id = $1', [number(project.id)])!
	mut worktrees := []RejoinedWorktree{}
	for tree in trees.worktrees {
		mut worktree := RejoinedWorktree{ id: u64(tree.id), abs_path: tree.abs_path.clone(), root_name: tree.root_name.clone(), visible: tree.visible, scan_id: u64(tree.scan_id), completed_scan_id: u64(tree.completed_scan_id), root_repo_common_dir: tree.root_repo_common_dir }
		scan := scan_for(&request.worktrees, u64(tree.id))
		mut args := [number(project.id), number(tree.id)]
		condition := selected_scan(scan, mut args)
		entries := query(tx, mut host, 'SELECT * FROM worktree_entries WHERE project_id = $1 AND worktree_id = $2 AND ' + condition, args)!
		for entry in entries.entries {
			if entry.is_deleted {
				worktree.removed_entries << u64(entry.id)
			} else {
				worktree.updated_entries << entry_proto(&entry)
			}
		}
		worktrees << worktree
	}
	mut removed := []u64{}
	mut updates := []UpdateRepository{}
	// The pinned source performs one project-wide scan predicate per prior repo.
	for repo in repos.repositories {
		scan := scan_for(&request.repositories, u64(repo.id))
		mut args := [number(project.id)]
		condition := selected_scan(scan, mut args)
		changed := query(tx, mut host, 'SELECT * FROM project_repositories WHERE project_id = $1 AND ' + condition, args)!
		for db in changed.repositories {
			if db.is_deleted {
				removed << u64(db.id)
				continue
			}
			mut status_args := [number(project.id), number(db.id)]
			status_condition := selected_scan(scan, mut status_args)
			statuses := query(tx, mut host, 'SELECT * FROM project_repository_statuses WHERE project_id = $1 AND repository_id = $2 AND ' + status_condition, status_args)!
			mut removed_statuses := []string{}
			mut updated_statuses := []StatusEntry{}
			for status in statuses.statuses {
				if status.is_deleted {
					removed_statuses << status.repo_path.clone()
				} else {
					updated_statuses << host.db_status_to_proto(&status)!
				}
			}
			conflicts := if encoded := db.current_merge_conflicts {
				host.decode_strings(&encoded)!
			} else {
				[]string{}
			}
			summary := if encoded := db.branch_summary {
				host.decode_payloads(.branch_summary, &encoded)!
			} else {
				[]ProtoPayload{}
			}
			head := if encoded := db.head_commit_details {
				host.decode_payloads(.head_commit_details, &encoded)!
			} else {
				[]ProtoPayload{}
			}
			entry_ids := host.decode_ids(&db.entry_ids) or { return error("failed to deserialize repository's entry ids: ${err}") }
			if legacy := db.legacy_worktree_id {
				for i in 0 .. worktrees.len {
					if i64(worktrees[i].id) == legacy {
						worktrees[i].updated_repositories << LegacyRepositoryEntry{u64(db.id), updated_statuses, removed_statuses, conflicts, summary}
						break
					}
				}
			} else {
				linked := if encoded := db.linked_worktrees {
					host.decode_payloads(.linked_worktree, &encoded) or { []ProtoPayload{} }
				} else {
					[]ProtoPayload{}
				}
				updates << UpdateRepository{ project_id: u64(project.id), id: u64(db.id), abs_path: db.abs_path.clone(), entry_ids: entry_ids, scan_id: u64(db.scan_id), is_last_update: true, branch_summary: summary, head_commit_details: head, current_merge_conflicts: conflicts, merge_message: db.merge_message, remote_upstream_url: db.remote_upstream_url, remote_origin_url: db.remote_origin_url, repository_dir_abs_path: db.repository_dir_abs_path, common_dir_abs_path: db.common_dir_abs_path, linked_worktrees: linked, updated_statuses: updated_statuses, removed_statuses: removed_statuses }
			}
		}
	}
	servers := query(tx, mut host, 'SELECT * FROM language_servers WHERE project_id = $1', [number(project.id)])!
	mut languages := []ProjectLanguageServer{}
	for server in servers.language_servers {
		languages << ProjectLanguageServer{LanguageServer{u64(server.id), server.name.clone(), server.language_name.clone(), if id := server.worktree_id {
			?u64(u64(id))
		} else {
			none
		}}, server.capabilities.clone()}
	}
	settings := query(tx, mut host, 'SELECT * FROM worktree_settings_files WHERE project_id = $1', [number(project.id)])!
	for setting in settings.settings {
		for i in 0 .. worktrees.len {
			if worktrees[i].id == u64(setting.worktree_id) {
				worktrees[i].settings_files << setting.clone()
				break
			}
		}
	}
	peers := query(tx, mut host, 'SELECT * FROM project_collaborators WHERE project_id = $1', [number(project.id)])!
	mut self_index := -1
	for i, c in peers.collaborators {
		if c.user_id == user_id {
			self_index = i
			break
		}
	}
	if self_index < 0 { return OptionalRejoinedProject{} }
	old := peers.collaborators[self_index].connection()
	query(tx, mut host, 'UPDATE project_collaborators SET connection_id = $1, connection_server_id = $2 WHERE project_id = $3 AND connection_id = $4 AND connection_server_id = $5', [
		number(i32(connection.id)),
		number(i32(connection.owner_id)),
		number(project.id),
		number(i32(old.id)),
		number(i32(old.owner_id)),
	])!
	collaborators := collaborators_without(&peers.collaborators, self_index)
	return OptionalRejoinedProject{RejoinedProject{project.id, old, collaborators, updates, removed, worktrees, languages}}
}

fn collaborators_without(rows &[]Collaborator, removed int) []ProjectCollaborator {
	mut result := []ProjectCollaborator{}
	for i in 0 .. rows.len - 1 {
		source := if i == removed { rows.len - 1 } else { i }
		result << collaborator_proto(&(*rows)[source])
	}
	return result
}
