// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.project.projectcore as pc
import sync
import sync.stdatomic

__global (
	fixture_mutex sync.Mutex
	leases        = u64(100)
	scheduled     = 0
	next_match    = 0
	calls         = []string{}
	sent_ids      = []u64{}
	updated       = map[u64][]string{}
	reopened      = []u64{}
	batches       chan u64
	queued        chan pc.CandidateSearchTask
	released      = stdatomic.atomic_value(0)
	closed        = stdatomic.atomic_value(0)
)

fn release_native(_ u64, _ u64) { released.add(1) }

fn close_host(_ u64) { closed.add(1) }

fn schedule_search(_ u64, task pc.CandidateSearchTask) !u64 {
	queued <- task
	fixture_mutex.lock()
	defer { fixture_mutex.unlock() }
	scheduled++
	leases++
	return leases
}

fn call_native(_ u64, request pc.NativeRequest) !pc.NativeReply {
	// Waiting for a batch is deliberately outside the bookkeeping mutex, so the
	// producer can push and close concurrently with this native leaf await.
	if request.op == .batcher_next {
		id := <-batches or { return pc.NativeReply{} }
		return pc.NativeReply{ present: true, ids: [id] }
	}
	fixture_mutex.lock()
	defer { fixture_mutex.unlock() }
	calls << request.op.str()
	match request.op {
		.new_project_entity, .construct_local, .construct_remote, .construct_collab,
		.construct_noop, .into_search_handle {
			if request.op == .into_search_handle {
				assert request.number == 5
			}
			leases++
			return pc.NativeReply{ id: leases }
		}
		.new_adaptive_batcher {
			leases += 2
			return pc.NativeReply{ id: leases - 1, id2: leases }
		}
		.query_from_proto { return pc.NativeReply{ payload: request.payload.clone() } }
		.max_search_result_files { return pc.NativeReply{ number: 4 } }
		.matching_buffers_next {
			next_match++
			if next_match == 1 {
				return pc.NativeReply{
					present: true
					buffers: [
						pc.Buffer{ id: 8, file: [pc.File{ private: true }] },
						pc.Buffer{ id: 9 },
						pc.Buffer{ id: 10 },
					]
				}
			}
		}
		.batcher_push { batches <- request.id2 }
		.batcher_close { batches.close() }
		.find_search_candidates_chunk { sent_ids << request.ids }
		.find_search_candidates_done {
			assert sent_ids == [u64(9), 10]
		}
		.get {
			if request.id == 9 || request.id == 10 {
				return pc.NativeReply{ buffer: [pc.Buffer{ id: request.id }] }
			}
		}
		.buffer_version_info {
			return pc.NativeReply{ ids: [u64(88)], versions: [pc.BufferVersion{ id: 9, version: 'local' }] }
		}
		.synchronize_buffers {
			return pc.NativeReply{
				versions: [
					pc.BufferVersion{ id: 0, version: 'invalid' },
					pc.BufferVersion{ id: 9, version: 'remote' },
					pc.BufferVersion{ id: 10, version: 'remote' },
				]
			}
		}
		.deserialize_version { return pc.NativeReply{ payload: request.text.clone() } }
		.serialize_ops {
			return pc.NativeReply{
				operations: [
					pc.Operation{ payload: '${request.buffer.id}-first' },
					pc.Operation{ payload: '${request.buffer.id}-second' },
				]
			}
		}
		.split_operations {
			return pc.NativeReply{
				operation_chunks: [
					pc.OperationChunk{ operations: [request.operations[0].clone()] },
					pc.OperationChunk{ operations: [request.operations[1].clone()] },
				]
			}
		}
		.update_buffer {
			mut sequence := updated[request.id2].clone()
			expected := if sequence.len == 0 {
				'${request.id2}-first'
			} else {
				'${request.id2}-second'
			}
			assert request.operations.len == 1 && request.operations[0].payload == expected
			sequence << request.operations[0].payload.clone()
			updated[request.id2] = sequence
		}
		.detach_open_buffer_by_id { reopened << request.id2 }
		.anchor_after { return pc.NativeReply{ id: u64(1000 + request.number) } }
		.anchor_before { return pc.NativeReply{ id: u64(2000 + request.number) } }
		.completions {
			assert request.id == 1012
		}
		.code_actions {
			assert request.id == 2003 && request.id2 == 2007
			assert request.flag && request.texts.len == 0
			return pc.NativeReply{ present: true }
		}
		else {}
	}
	return pc.NativeReply{}
}

fn run_checks() ! {
	host := pc.new_host(1, pc.NativeApi{ call: call_native, release: release_native, close: close_host, schedule_candidate_search: schedule_search })
	batches = chan u64{cap: 8}
	queued = chan pc.CandidateSearchTask{cap: 1}
	mut project := pc.Project.local(host.clone(), pc.ProjectOptions{})!
	project.completions(&pc.Buffer{ id: 9 }, 12, '{}')!
	response := project.code_actions(&pc.Buffer{ id: 9 }, pc.Span{ start: 3, end: 7 }, pc.OptionalStrings{ present: true })!
	assert response.present && response.values.len == 0
	project.handle_search_candidate_buffers(pc.RpcEnvelope{ sender_id: 2, original_sender_id: pc.some_number(3), payload: pc.NativeRequest{ id: 11, id2: 22, flag: true, payload: 'query' } })!
	assert scheduled == 1
	assert next_match == 0 && sent_ids.len == 0
	assert 'register_ongoing_project_search' in calls
	task := <-queued
	task.run()!
	queued.close()
	assert sent_ids == [u64(9), 10]
	assert 'find_search_candidates_done' in calls
	mut remote := pc.Project.from_join_project_response(host.clone(), &pc.JoinResponse{ project_id: 77 }, []pc.Native{}, false, pc.ProjectOptions{})!
	mut failed := false
	remote.synchronize_remote_buffers() or {
		assert err.msg() == 'invalid buffer id'
		failed = true
	}
	assert failed
	assert updated[9] == ['9-first', '9-second']
	assert updated[10] == ['10-first', '10-second']
	assert reopened == [u64(88)]
}

fn main() {
	run_checks() or { panic(err) }
	assert closed.load() == 1, 'closed=${closed.load()}, released=${released.load()}, issued=${leases - 100}'
	assert released.load() == int(leases - 100)
	println('projectcore: owned search scheduling, private filtering, sender completion, anchors, optional code actions, ordered synchronization and continuation lease cleanup passed')
}
