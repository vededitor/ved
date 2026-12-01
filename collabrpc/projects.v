// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

import json2

pub fn share_project(request Packet, response Response, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .share_project, connection_id: session.connection_id(), payload: request.data.clone() })!
	response_send(response, packet('ShareProjectResponse', Payload{ project_id: result.id }))!
	room_updated(&result.room, &session.state.get().host)
}

pub fn unshare_project(request Packet, session &Session) ! {
	unshare_project_internal(request.data.project_id, session.connection_id(), session)!
}

pub fn unshare_project_internal(project_id u64, connection_id u64, session &Session) ! {
	delete := unshare_project_database(project_id, connection_id, session)!
	if delete {
		db := session_db(session)!
		db_query(&db, DbRequest{ operation: .delete_project, payload: Payload{ project_id: project_id } })!
	}
}

fn unshare_project_database(project_id u64, connection_id u64, session &Session) !bool {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .unshare_project, connection_id: connection_id, payload: Payload{ project_id: project_id } })!
	message := packet('UnshareProject', Payload{ project_id: project_id })
	broadcast(connection_id, &result.connection_ids, &message, &session.state.get().host, false)
	if result.present { room_updated(&result.room, &session.state.get().host) }
	return result.flag
}

pub fn join_project(request Packet, response Response, session &Session) ! {
	joined := join_project_database(&request, session)!
	project := &joined.project
	mut collaborators := []Collaborator{}
	for collaborator in project.collaborators {
		if id := collaborator.peer_id {
			if id != session.connection_id() { collaborators << collaborator.clone() }
		}
	}
	add := packet('AddProjectCollaborator', Payload{ project_id: project.id, collaborator: Collaborator{ peer_id: session.connection_id(), replica_id: project.replica_id, user_id: session.user_id(), is_host: false, committer_name: request.data.committer_name, committer_email: request.data.committer_email } })
	for collaborator in collaborators {
		id := collaborator.peer_id or { return error('invalid collaborator peer id') }
		send(&session.state.get().host, id, add.clone()) or { trace_error(&session.state.get().host, err.msg()) }
	}
	// Send all worktree metadata before streaming any entries.
	mut metadata := []Worktree{}
	for worktree in project.worktrees {
		metadata << Worktree{ id: worktree.id, root_name: worktree.root_name.clone(), visible: worktree.visible, abs_path: worktree.abs_path.clone() }
	}
	response_send(response, packet('JoinProjectResponse', Payload{ project_id: project.id, worktrees: metadata, replica_id: project.replica_id, collaborators: collaborators, language_servers: project.language_servers.clone(), role: project.role, windows_paths: project.windows_paths, features: project.features.clone() }))!
	stream_project_state(project, session, false)!
	for server in project.language_servers {
		send(&session.state.get().host, session.connection_id(), packet('UpdateLanguageServer', Payload{ project_id: project.id, server_name: server.name.clone(), language_server_id: server.id, disk_diagnostics_updated: true }))!
	}
}

fn join_project_database(request &Packet, session &Session) !DbReply {
	db := session_db(session)!
	model := db_query(&db, DbRequest{ operation: .get_project, payload: Payload{ project_id: request.data.project_id } })!
	features := json2.decode[[]string](model.project.host_features_json) or { []string{} }
	if !same_features(&features, &request.data.features) {
		pool := session_connection_pool(session)!
		snapshot := pool_snapshot(&pool)!
		host_version := connection_version(&snapshot, model.project.host_connection_id)
		guest_version := connection_version(&snapshot, session.connection_id())
		return error('The host (v${host_version}) and guest (v${guest_version}) are using incompatible versions of Zed. The peer with the older version must update to collaborate.')
	}
	result := db_query(&db, DbRequest{ operation: .join_project, user_id: session.user_id(), connection_id: session.connection_id(), payload: request.data.clone() })!
	return result
}

pub fn same_features(host &[]string, guest &[]string) bool {
	for value in host { if value !in guest { return false } }
	for value in guest { if value !in host { return false } }
	return true
}

fn connection_version(pool &PoolSnapshot, id u64) string {
	for c in pool.connections { if c.id == id { return c.version.clone() } }
	return 'unknown'
}

pub fn stream_project_state(project &Project, session &Session, rejoining bool) ! {
	service := session.state.get().host.services.get()
	for worktree in project.worktrees {
		// Stream this worktree's entries. Linked-worktree metadata is not in the DB yet.
		message := packet('UpdateWorktree', Payload{
			project_id:                   project.id
			worktree_id:                  worktree.id
			abs_path:                     worktree.abs_path.clone()
			root_name:                    worktree.root_name.clone()
			root_repo_common_dir:         worktree.root_repo_common_dir
			root_repo_is_linked_worktree: false
			updated_entries:              worktree.entries.clone()
			removed_entries:              if rejoining {
				worktree.removed_entries.clone()
			} else {
				[]u64{}
			}
			scan_id:                      worktree.scan_id
			is_last_update:               worktree.completed_scan_id == worktree.scan_id
			updated_repositories:         worktree.updated_repositories.clone()
			removed_repositories:         if rejoining {
				worktree.removed_repositories.clone()
			} else {
				[]u64{}
			}
		})
		updates := service.split_worktree(service.callback_token, &message)!
		for update in updates {
			send(&session.state.get().host, session.connection_id(), update.clone())!
		}
		// Stream this worktree's diagnostics, with the first summary in the legacy field.
		if worktree.diagnostic_summaries.len > 0 {
			send(&session.state.get().host, session.connection_id(), packet('UpdateDiagnosticSummary', Payload{ project_id: project.id, worktree_id: worktree.id, summary: worktree.diagnostic_summaries[0].clone(), more_summaries: worktree.diagnostic_summaries[1..].clone() }))!
		}
		for settings in worktree.settings_files {
			send(&session.state.get().host, session.connection_id(), packet('UpdateWorktreeSettings', Payload{ project_id: project.id, worktree_id: worktree.id, path: settings.path.clone(), content: settings.content.clone(), kind: settings.kind, outside_worktree: settings.outside_worktree }))!
		}
	}
	for repository in project.repositories {
		updates := service.split_repository(service.callback_token, project.id, &repository)!
		for update in updates {
			send(&session.state.get().host, session.connection_id(), update.clone())!
		}
	}
}

pub fn leave_project(request Packet, session &Session) ! {
	db := session_db(session)!
	result := db_query(&db, DbRequest{ operation: .leave_project, connection_id: session.connection_id(), payload: Payload{ project_id: request.data.project_id } })!
	for project in result.left_projects { project_left(&project, session) }
	if result.present { room_updated(&result.room, &session.state.get().host) }
}
