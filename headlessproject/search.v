// SPDX-License-Identifier: GPL-3.0-or-later
module headlessproject

pub fn (project &HeadlessProject) handle_find_search_candidates(query_input ?string, limit int, handle u64, project_id u64, sender PeerId, original_sender ?PeerId) ! {
	api := &project.state.get().host.get().api
	encoded := query_input or { return error('missing query field') }
	query := api.parse_search_query(encoded)!
	peer := original_sender or { sender }
	mut store := project.service(.buffer_store)
	defer { store.drop() }
	mut state := unsafe { project.state.get() }
	state.mutex.lock()
	queue := state.search_queue[0].clone()
	state.mutex.unlock()
	task := api.spawn(Job{ kind: .search, hosts: [state.host.clone()], projects: [project.clone()], entities: [project.service(.session)], queues: [queue], query: query, limit: limit, handle: handle, peer_id: peer, project_id: project_id })
	api.register_search(&store, peer, handle, task)
}

fn run_search(job &Job) ! {
	project := &job.projects[0]
	api := &job.hosts[0].get().api
	mut search := api.search(project.service(.filesystem), project.service(.buffer_store), project.service(.worktree_store), job.query.clone(), job.limit)!
	defer { search.drop() }
	for {
		batch := search.next_ready(max_search_candidates_per_batch)!
		if batch.closed {
			drop_owned(batch)
			break
		}
		if batch.buffers.len == 0 {
			drop_owned(batch)
			continue
		}
		// ready_chunks never exceeds 64, even if a native stream has many
		// immediately ready matches. Validate its typed iterator contract.
		if batch.buffers.len > max_search_candidates_per_batch {
			drop_owned(batch)
			return error('search stream exceeded ready_chunks capacity')
		}
		completion, mut completed := completion_pair()
		mut buffers := []Entity{}
		for index in 0 .. batch.buffers.len { buffers << batch.buffers[index].clone() }
		drop_owned(batch)
		job.queues[0].get().send(SearchBufferBatch{ buffers: buffers, handle: job.handle, peer_id: job.peer_id, project_id: job.project_id, completion: completion }) or {
			completed.drop()
			return err
		}
		api.await_completion(&completed) or {
			completed.drop()
			return err
		}
		completed.result() or {
			completed.drop()
			return err
		}
		completed.drop()
	}
	message := Message{ kind: .search_done, handle: job.handle, peer_id: job.peer_id, project_id: job.project_id }
	api.request(&job.entities[0], &message)!
}

pub fn send_search_candidates(host &Host, client &Entity, batch &SearchBufferBatch, buffer_ids []u64) ! {
	message := Message{ kind: .search_matches, handle: batch.handle, peer_id: batch.peer_id, project_id: batch.project_id, ids: buffer_ids }
	host.api.request(client, &message)!
}

fn process_search_batch(job &Job, batch &SearchBufferBatch) ! {
	host := job.hosts[0].get()
	store := &job.entities[0]
	client := &job.entities[1]
	mut ids := []u64{}
	mut unacknowledged := 0
	for index in 0 .. batch.buffers.len {
		if batch.completion.is_canceled() { break }
		buffer := &batch.buffers[index]
		info := host.api.buffer_info(buffer)
		transferred := if host.api.buffer_shared(store, info.id) { 0 } else { info.length }
		mut transfer := host.api.transfer_buffer(store.clone(), buffer.clone(), remote_server_peer_id)
		transfer.wait() or {
			transfer.drop()
			return err
		}
		transfer.drop()
		ids << info.id
		unacknowledged += transferred
		if unacknowledged >= max_unacknowledged_search_bytes {
			send_search_candidates(host, client, batch, ids.clone())!
			ids = []u64{}
			unacknowledged = 0
		}
	}
	if ids.len > 0 { send_search_candidates(host, client, batch, ids)! }
}

fn run_search_sender(job &Job) ! {
	for {
		mut received := job.queues[0].get().receive()!
		if received.batches.len == 0 { return }
		mut batch := received.batches.pop()
		mut failures := []string{}
		process_search_batch(job, &batch) or { failures << err.msg() }
		batch.completion.complete(if failures.len > 0 { ?string(failures[0]) } else { none })
		batch.drop()
	}
}

// Goes from client to host.
pub fn (project &HeadlessProject) handle_find_search_candidates_cancel(handle u64, sender PeerId, original_sender ?PeerId) ! {
	mut store := project.service(.buffer_store)
	defer { store.drop() }
	project.state.get().host.get().api.cancel_search(&store, original_sender or { sender }, handle)!
}
