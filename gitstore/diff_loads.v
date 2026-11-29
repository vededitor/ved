// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub fn pending_hunks(hunks []DiffHunk, version map[u64]u64, sense PendingSense, stage bool) []PendingHunk {
	return hunks.map(PendingHunk{ buffer_range: it.buffer_range, diff_base_byte_range: it.diff_base_byte_range, version: version.clone(), sense: sense, stage: stage })
}

pub fn (load &DiffBaseLoad) revisions() []string {
	return if load.kind == .committed {
		['HEAD:${load.repo_path}', ':${load.repo_path}']
	} else {
		[':${load.repo_path}']
	}
}

fn revision_request(repository_id u64, backend_id u64, revisions []string, mut cx GitContext) u64 {
	return cx.request(HostRequest{
		kind:          'git.load_revisions'
		backend_id:    backend_id
		repository_id: repository_id
		payload:       json2.encode(revisions,
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

// A newline in a path cannot be sent through cat-file's line protocol. Keep
// those groups out of the combined batch, then load them individually.
pub fn load_revision_groups(repository_id u64, input [][]string, mut cx GitContext) u64 {
	return load_revision_groups_with_backend(repository_id, 0, input, mut cx)
}

pub fn load_revision_groups_for_state(repository_id u64, state &RepositoryState, input [][]string, mut cx GitContext) u64 {
	return load_revision_groups_with_backend(repository_id, state.local.backend_id, input, mut cx)
}

fn load_revision_groups_with_backend(repository_id u64, backend_id u64, input [][]string, mut cx GitContext) u64 {
	id := cx.allocate_id()
	mut groups := input.clone()
	mut separated := [][]string{}
	mut positions := []int{}
	mut combined := []string{}
	for i, group in groups {
		if group.any(it.contains('\n')) {
			positions << i
			separated << group.clone()
			groups[i] = []string{}
		} else {
			combined << group.clone()
		}
	}
	request_id := revision_request(repository_id, backend_id, combined, mut cx)
	cx.diff.revision_jobs[id] = RevisionGroupJob{ id: id, repository_id: repository_id, backend_id: backend_id, groups: groups, separate_indices: positions, separate_groups: separated, phase: 'combined', native_request: request_id }
	return id
}

fn revision_reply(reply &HostReply) RevisionGroupResult {
	if failure := reply.failure { return RevisionGroupResult{ failure: failure.clone() } }
	if reply.cancelled { return RevisionGroupResult{ failure: 'revision request canceled' } }
	result := json2.decode[RevisionTexts](reply.payload) or { return RevisionGroupResult{ failure: err.msg() } }
	return RevisionGroupResult{ values: result.values.clone() }
}

pub fn finish_revision_groups(id u64, mut cx GitContext) !Pending[RevisionGroupsResult] {
	mut job := (cx.diff.revision_jobs[id] or { return error('unknown revision group job') }).clone()
	for !job.finished {
		if job.phase == 'combined' {
			reply := cx.take_reply(job.native_request) or {
				cx.diff.revision_jobs[id] = job.clone()
				return Pending[RevisionGroupsResult]{ request_id: id }
			}
			result := revision_reply(&reply)
			if failure := (&result).failure {
				if job.groups.len == 1 {
					job.results = [result.clone()]
					job.phase = 'separate'
					job.position = 0
				} else {
					cx.emit(HostEffect{ kind: 'log.warn', message: 'retrying ${job.groups.len} revision groups separately: ${failure}' })
					job.results = []RevisionGroupResult{}
					job.phase = 'retry'
					job.position = 0
				}
			} else {
				mut cursor := 0
				for group in job.groups {
					end := if cursor + group.len < result.values.len {
						cursor + group.len
					} else {
						result.values.len
					}
					job.results << RevisionGroupResult{ values: result.values[cursor..end].clone() }
					cursor = end
				}
				job.phase = 'separate'
				job.position = 0
			}
			job.native_request = 0
		} else if job.phase == 'retry' {
			if job.position >= job.groups.len {
				job.phase = 'separate'
				job.position = 0
				continue
			}
			if job.native_request == 0 {
				job.native_request = revision_request(job.repository_id, job.backend_id, job.groups[job.position].clone(), mut cx)
			}
			reply := cx.take_reply(job.native_request) or {
				cx.diff.revision_jobs[id] = job.clone()
				return Pending[RevisionGroupsResult]{ request_id: id }
			}
			job.results << revision_reply(&reply)
			job.position++
			job.native_request = 0
		} else {
			if job.position >= job.separate_groups.len {
				job.finished = true
				break
			}
			if job.native_request == 0 {
				job.native_request = revision_request(job.repository_id, job.backend_id, job.separate_groups[job.position].clone(), mut cx)
			}
			reply := cx.take_reply(job.native_request) or {
				cx.diff.revision_jobs[id] = job.clone()
				return Pending[RevisionGroupsResult]{ request_id: id }
			}
			position := job.separate_indices[job.position]
			if position < job.results.len { job.results[position] = revision_reply(&reply) }
			job.position++
			job.native_request = 0
		}
	}
	result := RevisionGroupsResult{ groups: job.results.clone() }
	cx.diff.revision_jobs[id] = job.clone()
	return Pending[RevisionGroupsResult]{ request_id: id, value: result }
}

// file_content::decode_text performs encoding detection and BOM handling in an
// external module. The supplied result is exact; this function performs the
// git_store.rs-specific binary check and propagates the decoder's error.
pub fn decode_git_text(bytes []u8, decoded NativeDecodedGitText) !string {
	if bytes != decoded.bytes { return error('native decoder result does not match its input') }
	if failure := decoded.failure { return error(failure) }
	if decoded.is_binary { return error('Binary files are not supported') }
	return decoded.text.clone()
}

pub fn request_git_text(bytes []u8, mut cx GitContext) !Pending[string] {
	key := json2.encode(bytes, escape_unicode: true, time_as_unix: true)
	if id := cx.diff.decode_keys[key] { return finish_decode_git_text(id, mut cx) }
	id := cx.request(HostRequest{ kind: 'file_content.decode_git_text', payload: key.clone() })
	cx.diff.decode_jobs[id] = DecodeGitTextJob{ bytes: bytes.clone() }
	cx.diff.decode_keys[key] = id
	return Pending[string]{ request_id: id }
}

pub fn finish_decode_git_text(id u64, mut cx GitContext) !Pending[string] {
	mut job := (cx.diff.decode_jobs[id] or { return error('unknown Git text decoding request') }).clone()
	if decoded := (&job).result {
		return Pending[string]{ request_id: id, value: decode_git_text(job.bytes.clone(), decoded)! }
	}
	reply := cx.take_reply(id) or { return Pending[string]{ request_id: id } }
	mut decoded := NativeDecodedGitText{ bytes: job.bytes.clone() }
	if failure := (&reply).failure {
		decoded.failure = failure.clone()
	} else if reply.cancelled {
		decoded.failure = 'native text decoding canceled'
	} else {
		decoded = json2.decode[NativeDecodedGitText](reply.payload) or { NativeDecodedGitText{ bytes: job.bytes.clone(), failure: err.msg() } }
	}
	job.result = decoded.clone()
	cx.diff.decode_jobs[id] = job.clone()
	return Pending[string]{ request_id: id, value: decode_git_text(job.bytes.clone(), decoded)! }
}

// The load consumes exactly one result. A staged index read failure is logged
// and treated as missing, while committed load or actual decode errors fail.
pub fn (load &DiffBaseLoad) finish(result RevisionGroupResult, mut cx GitContext) !Pending[DiffBaseLoadResult] {
	id := load.completion_id
	if done := (&cx.diff).finished_loads[id] {
		return Pending[DiffBaseLoadResult]{ request_id: id, value: done.clone() }
	}
	mut state := ((&cx.diff).load_finishes[id] or { DiffLoadFinish{ load: load.clone(), result: result.clone() } }).clone()
	if state.position == 0 && state.texts.len == 0 {
		if failure := (&state.result).failure {
			if load.kind == .committed {
				return complete_diff_load(load, DiffBaseLoadResult{ failure: failure.clone() }, mut cx)
			}
			cx.emit(HostEffect{ kind: 'log.warn', buffer_id: load.buffer_id, message: 'failed to load index text: ${failure}' })
			return complete_diff_load(load, DiffBaseLoadResult{}, mut cx)
		}
	}
	count := if load.kind == .committed { 2 } else { 1 }
	for state.position < count {
		if state.position >= state.result.values.len || !state.result.values[state.position].present {
			state.texts << OptionalText{}
			state.position++
			continue
		}
		bytes := state.result.values[state.position].value.clone()
		decoded := request_git_text(bytes, mut cx) or { return complete_diff_load(load, DiffBaseLoadResult{ failure: err.msg() }, mut cx) }
		if text := decoded.value {
			state.texts << OptionalText{ present: true, value: text }
			state.position++
		} else {
			state.decode_request = decoded.request_id
			cx.diff.load_finishes[id] = state.clone()
			return Pending[DiffBaseLoadResult]{ request_id: id }
		}
	}
	if load.kind == .staged {
		return complete_diff_load(load, DiffBaseLoadResult{ index_text: optional_text(state.texts[0]) }, mut cx)
	}
	head := optional_text(state.texts[0])
	index := optional_text(state.texts[1])
	change := if head == index {
		DiffBasesChange{ kind: .set_both, head: head }
	} else {
		DiffBasesChange{ kind: .set_each, head: head, index: index }
	}
	return complete_diff_load(load, DiffBaseLoadResult{ change: change }, mut cx)
}

fn optional_text(value &OptionalText) ?string {
	if value.present { return value.value.clone() }
	return none
}

fn complete_diff_load(load &DiffBaseLoad, result DiffBaseLoadResult, mut cx GitContext) Pending[DiffBaseLoadResult] {
	cx.diff.finished_loads[load.completion_id] = result.clone()
	cx.diff.load_finishes.delete(load.completion_id)
	cx.complete(load.completion_id, HostReply{
		payload: json2.encode(result.clone(),
			escape_unicode: true
			time_as_unix:   true
		)
		failure: (&result).failure
	})
	return Pending[DiffBaseLoadResult]{ request_id: load.completion_id, value: result }
}

pub fn load_diff_bases(repository_id u64, remote bool, project_id u64, loads []DiffBaseLoad, mut cx GitContext) u64 {
	return load_diff_bases_with_backend(repository_id, remote, project_id, 0, 0, loads, mut cx)
}

pub fn load_diff_bases_for_state(repository_id u64, state &RepositoryState, loads []DiffBaseLoad, mut cx GitContext) u64 {
	return load_diff_bases_with_backend(repository_id, state.kind == .remote, state.remote.project_id, state.local.backend_id, state.remote.client_id, loads, mut cx)
}

fn load_diff_bases_with_backend(repository_id u64, remote bool, project_id u64, backend_id u64, client_id u64, loads []DiffBaseLoad, mut cx GitContext) u64 {
	id := cx.allocate_id()
	mut job := DiffBaseLoadJob{ id: id, repository_id: repository_id, backend_id: backend_id, client_id: client_id, remote: remote, project_id: project_id, loads: loads.clone() }
	if !remote {
		job.groups_id = load_revision_groups_with_backend(repository_id, backend_id, loads.map(it.revisions()), mut cx)
	}
	cx.diff.base_load_jobs[id] = job.clone()
	return id
}

pub fn finish_diff_base_loads(id u64, mut cx GitContext) !Pending[bool] {
	mut job := (cx.diff.base_load_jobs[id] or { return error('unknown diff-base load batch') }).clone()
	if job.finished { return Pending[bool]{ request_id: id, value: true } }
	if !job.remote && job.groups_result == none {
		pending := finish_revision_groups(job.groups_id, mut cx)!
		if results := pending.value {
			job.groups_result = results.clone()
		} else {
			return Pending[bool]{ request_id: id }
		}
	}
	for job.position < job.loads.len {
		load := job.loads[job.position].clone()
		if job.remote {
			if job.native_request == 0 {
				job.native_request = cx.request(HostRequest{
					kind:          if load.kind == .committed {
						'rpc.open_uncommitted_diff'
					} else {
						'rpc.open_unstaged_diff'
					}
					repository_id: job.repository_id
					buffer_id:     load.buffer_id
					project_id:    job.project_id
					client_id:     job.client_id
				})
			}
			reply := cx.take_reply(job.native_request) or {
				cx.diff.base_load_jobs[id] = job.clone()
				return Pending[bool]{ request_id: id }
			}
			mut result := DiffBaseLoadResult{}
			if failure := (&reply).failure {
				result.failure = failure.clone()
			} else if reply.cancelled {
				result.failure = 'remote diff-base request canceled'
			} else {
				if load.kind == .staged {
					response := json2.decode[RpcUnstagedResponse](reply.payload) or {
						result.failure = err.msg()
						RpcUnstagedResponse{}
					}
					result.index_text = response.staged_text
				} else {
					response := json2.decode[RpcUncommittedResponse](reply.payload) or {
						result.failure = err.msg()
						RpcUncommittedResponse{ mode: -1 }
					}
					if response.mode == 0 {
						result.change = DiffBasesChange{ kind: .set_both, head: response.committed_text }
					} else if response.mode == 1 {
						result.change = DiffBasesChange{ kind: .set_each, head: response.committed_text, index: response.staged_text }
					} else if result.failure == none {
						result.failure = 'Invalid mode'
					}
				}
			}
			complete_diff_load(&load, result, mut cx)
			job.native_request = 0
		} else {
			groups := (&job).groups_result or { return error('missing revision group results') }
			if job.position >= groups.groups.len { break }
			pending := load.finish(groups.groups[job.position].clone(), mut cx)!
			if pending.value == none {
				cx.diff.base_load_jobs[id] = job.clone()
				return Pending[bool]{ request_id: id }
			}
		}
		job.position++
	}
	job.finished = true
	cx.diff.base_load_jobs[id] = job.clone()
	return Pending[bool]{ request_id: id, value: true }
}

pub fn (file &CommitFile) status() CommitFileStatus {
	return if file.old_text == none && file.new_text != none {
		.added
	} else if file.old_text != none && file.new_text == none {
		.deleted
	} else {
		.modified
	}
}

pub fn decode_commit_diff(input NativeCommitDiff, mut cx GitContext) !Pending[CommitDiff] {
	id := cx.allocate_id()
	cx.diff.commit_decodes[id] = CommitDecodeJob{ id: id, native: input.clone(), result: CommitDiff{ is_shallow_boundary: input.is_shallow_boundary } }
	return finish_decode_commit_diff(id, mut cx)
}

pub fn finish_decode_commit_diff(id u64, mut cx GitContext) !Pending[CommitDiff] {
	mut job := (cx.diff.commit_decodes[id] or { return error('unknown commit diff decoding job') }).clone()
	for job.position < job.native.files.len {
		file := job.native.files[job.position].clone()
		if job.side == 0 {
			job.current = CommitFile{ path: file.path.clone(), is_binary: file.is_binary }
		}
		for job.side < 2 {
			content := if job.side == 0 { (&file).old_content } else { (&file).new_content }
			if bytes := content {
				mut text := ''
				if !file.is_binary {
					decoded := request_git_text(bytes.clone(), mut cx) or {
						cx.emit(HostEffect{ kind: 'log.debug', message: 'treating commit content for ${file.path} as binary after decoding failed: ${err.msg()}' })
						job.current.is_binary = true
						Pending[string]{ value: '' }
					}
					if value := decoded.value {
						text = value
					} else {
						job.native_request = decoded.request_id
						cx.diff.commit_decodes[id] = job.clone()
						return Pending[CommitDiff]{ request_id: id }
					}
				}
				if job.side == 0 {
					job.current.old_text = text
				} else {
					job.current.new_text = text
				}
			}
			job.side++
		}
		if job.current.is_binary {
			if job.current.old_text != none { job.current.old_text = '' }
			if job.current.new_text != none { job.current.new_text = '' }
		}
		job.result.files << job.current.clone()
		job.position++
		job.side = 0
	}
	job.finished = true
	result := job.result.clone()
	cx.diff.commit_decodes[id] = job.clone()
	return Pending[CommitDiff]{ request_id: id, value: result }
}
