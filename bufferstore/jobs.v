// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync.arc

pub enum JobKind {
	wait_remote
	save_remote
	deserialize_transaction
	open_remote
	create_remote
	reload_remote
	save_local
	refresh_entry
	open_local
	create_local
	reload_local
	open_load
	shared_result
	save_remote_as
	save_request
	reload_request
	share_buffer
	synchronize_ops
	await_signal
	search_chunk
}

struct JobData implements Owned {
	kind              JobKind
	retained_stores   []arc.Arc[bufferstore.StoreCell]
	id                u64
	peer_id           u64
	project_id        u64
	worktree_id       u64
	entry_id          u64
	paths             []ProjectPath
	buffers           []arc.Arc[bufferstore.Resource]
	clients           []arc.Arc[bufferstore.Resource]
	languages         []arc.Arc[bufferstore.Resource]
	old_files         []arc.Arc[bufferstore.File]
	native            []Resource
	requests          []RpcRequest
	versions          []Version
	wire_transactions []WireProjectTransaction
	children          []Task
	shared_tasks      []SharedTask
	receivers         []Receiver
	senders           []Sender
	search_senders    []SearchSender
	ids               []u64
	searchable        bool
	push_history      bool
	changed_file      bool
	old_file_given    bool
}

pub struct Job implements Owned, Drop {
	target  arc.Weak[bufferstore.StoreCell]
	control arc.Arc[bufferstore.Control]
	data    arc.Arc[bufferstore.JobData]
	host    Host
mut:
	released bool
}

@[markused]
fn (mut job Job) drop() {
	if job.released { return }
	job.released = true
	job.target.drop()
	job.control.drop()
	job.data.drop()
}

fn schedule(owner &arc.Arc[bufferstore.StoreCell], data JobData) Task {
	control := new_control()
	job := Job{ target: owner.downgrade(), control: control.clone(), data: arc.new(data), host: owner.get().host }
	native := owner.get().host.enqueue(job) or { return ready_task(failed_result(err)) }
	return Task{ lease: arc.new(TaskLease{ control: control, native: native }) }
}

pub fn run_job(job Job) {
	defer { drop_owned(job) }
	result := job.execute() or {
		job.control.get().finish(failed_result(err))
		return
	}
	job.control.get().finish(result)
}

fn (job &Job) checkpoint() ! { job.control.get().checkpoint()! }

fn (job &Job) target_owner() !arc.Arc[bufferstore.StoreCell] {
	job.checkpoint()!
	return job.target.upgrade() or { return error('Buffer store dropped') }
}

fn (job &Job) native(future &Resource) !NativePoll {
	for {
		job.checkpoint()!
		poll := job.host.poll(future)!
		job.checkpoint()!
		if poll.ready { return poll }
		drop_owned(poll)
		job.host.wait_io()!
	}
	return error('unreachable native wait')
}

fn (job &Job) begin(request NativeRequest) !NativePoll {
	future := job.host.begin(request)!
	defer { drop_owned(future) }
	return job.native(&future)!
}

fn (job &Job) child(task &Task) !TaskResult {
	for {
		job.checkpoint()!
		result := task.poll()
		if result.done {
			result.ensure()!
			return result
		}
		if result.cancelled { return error('buffer task cancelled') }
		drop_owned(result)
		job.host.wait_io()!
	}
	return error('unreachable child wait')
}

fn (job &Job) signal(receiver &Receiver) !TaskResult {
	for {
		job.checkpoint()!
		result := receiver.poll()!
		if result.done {
			result.ensure()!
			return result
		}
		drop_owned(result)
		job.host.wait_io()!
	}
	return error('unreachable signal wait')
}

fn (job &Job) execute() !TaskResult {
	job.checkpoint()!
	match job.data.get().kind {
		.wait_remote {
			if owner := job.target.upgrade() {
				if buffer := get(&owner, job.data.get().id) {
					drop_owned(owner)
					return TaskResult{ done: true, buffers: [buffer] }
				}
				drop_owned(owner)
			}
			return job.signal(&job.data.get().receivers[0])!
		}
		.await_signal { return job.signal(&job.data.get().receivers[0])! }
		.save_remote {
			poll := job.begin(NativeRequest{ kind: .rpc, owners: [job.data.get().clients[0].clone()], rpc: job.data.get().requests[0].clone() })!
			job.host.did_save(&job.data.get().buffers[0], &poll.response.version, poll.response.mtime)
			return TaskResult{ done: true }
		}
		.open_remote {
			poll := job.begin(NativeRequest{ kind: .rpc, owners: [job.data.get().clients[0].clone()], rpc: job.data.get().requests[0].clone() })!
			id := checked_buffer_id(poll.response.buffer_id)!
			return job.wait_buffer(id)!
		}
		.create_remote {
			poll := job.native(&job.data.get().native[0])!
			id := checked_buffer_id(poll.response.buffer_id)!
			owner := job.target_owner()!
			if !job.data.get().searchable { mark_nonsearchable(&owner, id) }
			wait := wait_for_remote_buffer(&owner, id)
			drop_owned(owner)
			defer { drop_owned(wait) }
			result := job.child(&wait)!
			if job.data.get().languages.len > 0 {
				job.host.set_language(&result.buffers[0], &job.data.get().languages[0])
			}
			return result
		}
		.reload_remote {
			poll := job.native(&job.data.get().native[0])!
			if poll.response.transactions.len == 0 { return error('missing transaction') }
			return job.deserialize_transaction(&poll.response.transactions[0], job.data.get().push_history)!
		}
		.deserialize_transaction {
			return job.deserialize_transaction(&job.data.get().wire_transactions[0], job.data.get().push_history)!
		}
		.save_local {
			job.finish_local_save()!
			return TaskResult{ done: true }
		}
		.refresh_entry {
			job.finish_refresh_entry()!
			return TaskResult{ done: true }
		}
		.open_local { return job.finish_local_open()! }
		.create_local {
			empty := ''
			buffer := job.host.local_buffer(&empty)
			defer { drop_owned(buffer) }
			set_buffer_language(&buffer, &job.data.get().languages, &job.host)
			apply_initial_line_ending(&buffer, &job.host)
			owner := job.target_owner()!
			defer { drop_owned(owner) }
			add_buffer(&owner, buffer.clone()) or { job.host.log_message(err.msg()) }
			if !job.data.get().searchable {
				info_owner := arc.new(job.host.buffer_info(&buffer))
				defer { drop_owned(info_owner) }
				info := info_owner.get()
				mark_nonsearchable(&owner, info.buffer_id)
			}
			return TaskResult{ done: true, buffers: [buffer.clone()] }
		}
		.reload_local { return job.finish_local_reload()! }
		.open_load {
			result := job.child(&job.data.get().children[0]) or { return job.finish_open_load(failed_result(err))! }
			return job.finish_open_load(result)!
		}
		.shared_result { return job.shared_result(&job.data.get().shared_tasks[0])! }
		.save_remote_as {
			result := job.child(&job.data.get().children[0])!
			drop_owned(result)
			owner := job.target_owner()!
			defer { drop_owned(owner) }
			did_change_buffer_file_path(&owner, &job.data.get().buffers[0], clone_files(&job.data.get().old_files))
			return TaskResult{ done: true }
		}
		.save_request { return job.finish_save_request()! }
		.reload_request {
			result := job.child(&job.data.get().children[0])!
			owner := job.target_owner()!
			defer { drop_owned(owner) }
			wire := serialize_project_transaction_for_peer(&owner, result.transaction.clone(), job.data.get().peer_id)
			return TaskResult{ done: true, response: RpcResponse{ transactions: [wire] } }
		}
		.share_buffer {
			job.finish_share()!
			return TaskResult{ done: true }
		}
		.synchronize_ops {
			job.finish_synchronize_ops()!
			return TaskResult{ done: true }
		}
		.search_chunk {
			job.finish_search_chunk()!
			return TaskResult{ done: true }
		}
	}
}

fn clone_files(files &[]arc.Arc[bufferstore.File]) []arc.Arc[bufferstore.File] {
	mut result := []arc.Arc[bufferstore.File]{}
	for i := 0; i < files.len; i++ { result << files[i].clone() }
	return result
}

fn (job &Job) wait_buffer(id u64) !TaskResult {
	owner := job.target_owner()!
	task := wait_for_remote_buffer(&owner, id)
	drop_owned(owner)
	defer { drop_owned(task) }
	return job.child(&task)!
}

fn (job &Job) shared_result(task &SharedTask) !TaskResult {
	for {
		job.checkpoint()!
		result := task.lease.get().control.get().poll()
		if result.done {
			if result.errors.len > 0 {
				failure := result.errors[0].get()
				if !failure.rpc_internal { return error(failure.rpc_name.clone()) }
				return error(failure.message.clone())
			}
			result.ensure()!
			return result
		}
		if result.cancelled { return error('buffer task cancelled') }
		drop_owned(result)
		job.host.wait_io()!
	}
	return error('unreachable shared wait')
}

fn (job &Job) finish_open_load(result TaskResult) !TaskResult {
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	// Record the fact that the buffer is no longer loading.
	job.control.get().finishing()
	mut guard := owner.get().borrow_mut()
	previous := take_loading(mut guard.data, loading_index(guard.data, &job.data.get().paths[0]))
	drop_owned(guard)
	drop_owned(previous)
	return result
}

fn (job &Job) deserialize_transaction(wire &WireProjectTransaction, push_history bool) !TaskResult {
	mut transaction := ProjectTransaction{}
	job.fill_transaction(wire, push_history, mut transaction) or {
		drop_owned(transaction)
		return err
	}
	return TaskResult{ done: true, transaction: transaction }
}

fn (job &Job) fill_transaction(wire &WireProjectTransaction, push_history bool, mut transaction ProjectTransaction) ! {
	for i := 0; i < wire.buffer_ids.len && i < wire.transactions.len; i++ {
		id := checked_buffer_id(wire.buffer_ids[i])!
		result := job.wait_buffer(id)!
		part := job.host.transaction_from_proto(&wire.transactions[i]) or {
			drop_owned(result)
			return err
		}
		put_transaction(mut transaction, result.buffers[0].clone(), part)
		drop_owned(result)
	}
	for i := 0; i < transaction.entries.len; i++ {
		entry := &transaction.entries[i]
		poll := job.begin(NativeRequest{ kind: .wait_edits, owners: [entry.buffer.clone()], edit_ids: entry.transaction.edit_ids.clone() })!
		drop_owned(poll)
		if push_history {
			job.host.push_transaction(&entry.buffer, entry.transaction.clone())
			job.host.finalize_transaction(&entry.buffer)
		}
	}
}

fn put_transaction(mut transaction ProjectTransaction, buffer arc.Arc[bufferstore.Resource], part Transaction) {
	mut entries := []TransactionEntry{}
	for transaction.entries.len > 0 {
		old := transaction.entries.pop()
		if old.buffer.get().id != buffer.get().id { entries << old } else { drop_owned(old) }
	}
	entries.reverse_in_place()
	entries << TransactionEntry{ buffer: buffer, transaction: part }
	transaction.entries = entries
}

fn set_buffer_language(buffer &arc.Arc[bufferstore.Resource], languages &[]arc.Arc[bufferstore.Resource], host &Host) {
	if languages.len > 0 {
		language := languages[0].clone()
		host.set_language(buffer, &language)
		drop_owned(language)
	} else {
		language := host.plain_text()
		host.set_language(buffer, &language)
		drop_owned(language)
	}
}
