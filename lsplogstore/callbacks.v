// SPDX-License-Identifier: GPL-3.0-or-later
module lsplogstore

pub fn (handler &ProjectReleaseHandler) handle(mut store LogStore) {
	if handler.store.id != store.identity.id { return }
	for i in 0 .. store.projects.len {
		if store.projects[i].project.id == handler.project.id {
			store.projects.delete(i)
			break
		}
	}
	mut i := 0
	for i < store.language_servers.len {
		if store.language_servers[i].key.kind.tag != .local_ssh && store.language_servers[i].key.kind.owner.id == handler.project.id {
			store.language_servers.delete(i)
		} else {
			i++
		}
	}
}

fn (store &LogStore) event_kind_for_id(project &WeakEntity, server_id u64, local bool) LanguageServerKind {
	// Remote project events carry host-side server IDs, which may
	// collide numerically with locally allocated supplementary
	// server IDs, so only local projects may resolve an ID to a
	// supplementary server.
	if local {
		key := new_key(LanguageServerKind{ tag: .supplementary, owner: project.clone() }, server_id)
		if store.state_index(&key) != none { return key.kind }
	}
	return LanguageServerKind{ tag: if local { .local } else { .remote }, owner: project.clone() }
}

pub fn (handler &ProjectEventHandler) handle(mut store LogStore, event &ProjectEvent, mut host Host) {
	store_owner := handler.store.upgrade() or { return }
	project_owner := handler.project.upgrade() or { return }
	assert store_owner.id() == store.identity.id
	_ = project_owner.id()
	local := host.is_local(&handler.project)
	match event.kind {
		.server_added, .supplementary_added {
			tag := if event.kind == .supplementary_added {
				ServerKindTag.supplementary
			} else if local {
				ServerKindTag.local
			} else {
				ServerKindTag.remote
			}
			name := if value := event.name { ?string(value.clone()) } else { none }
			worktree := if event.kind == .supplementary_added {
				?u64(none)
			} else {
				event.worktree_id
			}
			store.add_language_server(LanguageServerKind{ tag: tag, owner: handler.project.clone() }, event.server_id, name, worktree, host.language_server(&handler.project, event.server_id), mut host) or {}
		}
		.buffer_registered {
			worktree := host.buffer_worktree(&handler.project, event.buffer_id)
			name := if value := event.name {
				?string(value.clone())
			} else {
				host.server_name(&handler.project, event.server_id)
			}
			kind := store.event_kind_for_id(&handler.project, event.server_id, local)
			store.add_language_server(kind, event.server_id, name, worktree, none, mut host) or {}
		}
		.server_removed, .supplementary_removed {
			tag := if event.kind == .supplementary_removed {
				ServerKindTag.supplementary
			} else if local {
				ServerKindTag.local
			} else {
				ServerKindTag.remote
			}
			key := new_key(LanguageServerKind{ tag: tag, owner: handler.project.clone() }, event.server_id)
			store.remove_language_server(&key, mut host)
		}
		.server_log {
			kind := store.event_kind_for_id(&handler.project, event.server_id, local)
			key := new_key(kind.clone(), event.server_id)
			store.add_language_server(kind, event.server_id, none, none, none, mut host) or {}
			match event.log_type.kind {
				.logs {
					store.add_language_server_log(&key, event.log_type.message_type, &event.message, mut host) or {}
				}
				.trace {
					verbose := if value := event.log_type.verbose_info {
						?string(value.clone())
					} else {
						none
					}
					store.add_language_server_trace(&key, &event.message, verbose, mut host) or {}
				}
				.rpc {
					store.add_language_server_rpc(&key, if event.log_type.received {
						.receive
					} else {
						.send
					}, &event.message, RpcTiming{ forwarded: event.log_type.elapsed_ns }, mut host)
				}
				.server_info {}
			}
		}
		.toggle {
			key := new_key(store.event_kind_for_id(&handler.project, event.server_id, local), event.server_id)
			store.set_downstream_log_stream(&key, event.peer_id, event.log_kind, event.enabled, mut host) or {}
		}
		.collaborator_left {
			store.release_downstream_log_streams(&handler.project, event.peer_id, mut host)
		}
		.remote_id_changed {
			if event.remote_id == none {
				store.release_downstream_log_streams(&handler.project, none, mut host)
			}
		}
		.collaborator_updated {
			store.update_downstream_peer_id(&handler.project, event.peer_id, event.new_peer_id)
		}
		.rejoined, .host_reshared {
			// The host can miss a peer-ID update while offline. Synchronize on
			// either side's return, since the guest can rejoin first.
			store.synchronize_log_streams(&handler.project, mut host)
		}
		.other {}
	}
}

pub fn (handler &IoHandler) handle(kind IoKind, message &string, mut host Host) {
	host.send_io(&handler.sender, IoMessage{ key: handler.key.clone(), kind: kind, message: message.clone(), observed_at: host.now_ns() })
}

pub fn (handler &CopilotHandler) handle(mut store LogStore, message &string, mut host Host) {
	owner := handler.store.upgrade() or { return }
	assert owner.id() == store.identity.id
	store.add_language_server_log(&handler.key, .log, message, mut host) or {}
}

pub fn (mut delivery IoDelivery) apply(mut store LogStore, mut host Host) {
	owner := delivery.store.upgrade() or { return }
	assert owner.id() == store.identity.id
	assert delivery.messages.len == 1, 'I/O delivery must run once'
	message := delivery.messages.pop()
	store.on_io(&message.key, message.kind, &message.message, message.observed_at, mut host) or {}
}

pub fn (mut worker IoWorker) poll(mut host Host) PollState {
	if worker.done { return .closed }
	mut next := host.poll_io(&worker.receiver)
	if next.state == .pending { return .pending }
	if next.state == .closed {
		worker.done = true
		return .closed
	}
	assert next.messages.len == 1, 'channel poll must yield exactly one message'
	message := next.messages.pop()
	if owner := worker.store.upgrade() {
		_ = owner.id()
		host.deliver(IoDelivery{ store: worker.store.clone(), messages: [message] })
	}
	return .ready
}
