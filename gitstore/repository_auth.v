// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub struct RemoteAskPassRouting {
pub mut:
	project_id    u64
	repository_id u64
	askpass_id    u64
	store_id      u64
}

pub fn RemoteAskPassOperation.new(askpass_id u64, delegate_id u64, mut repo Repository) RemoteAskPassOperation {
	assert askpass_id !in repo.askpass_delegates
	repo.askpass_delegates[askpass_id] = RemoteAskPassDelegate{ delegate_id: delegate_id }
	return RemoteAskPassOperation{ askpass_id: askpass_id }
}

pub fn (mut operation RemoteAskPassOperation) drop(mut repo Repository, mut cx GitContext) {
	if operation.released { return }
	operation.released = true
	if delegate := repo.askpass_delegate_snapshot(operation.askpass_id) {
		if cancellation := delegate.active_request_cancellation {
			cx.emit(HostEffect{ kind: 'askpass.cancel', id: cancellation, repository_id: repo.snapshot_data.id })
		}
		repo.askpass_delegates.delete(operation.askpass_id)
	}
}

// Capture the source store and request identities. The downstream client is
// resolved when the callback runs; sharing can change after delegate creation.
pub fn make_remote_delegate(project_id u64, repository_id u64, askpass_id u64, store_id u64, mut cx GitContext) u64 {
	id := cx.allocate_id()
	route := RemoteAskPassRouting{ project_id: project_id, repository_id: repository_id, askpass_id: askpass_id, store_id: store_id }
	cx.remote_askpass_routes[id] = route
	cx.emit(HostEffect{
		kind:          'askpass.new_remote_delegate'
		id:            id
		repository_id: repository_id
		project_id:    project_id
		payload:       json2.encode(route,
			escape_unicode: true
			time_as_unix:   true
		)
	})
	return id
}

pub struct NativePasswordResponse {
pub mut:
	response_id u64
}

pub struct RemoteDelegatePrompt implements IClone {
pub mut:
	delegate_id  u64
	response_id  u64
	request_id   u64
	phase        string
	encrypted_id u64
	complete     bool
	failure      ?string
}

pub fn begin_remote_delegate_prompt(delegate_id u64, prompt string, downstream_client ?u64, mut cx GitContext) ?u64 {
	client := downstream_client or { return none }
	route := cx.remote_askpass_routes[delegate_id] or { return none }
	id := cx.request(HostRequest{
		kind:          'rpc.AskPassRequest'
		repository_id: route.repository_id
		project_id:    route.project_id
		client_id:     client
		payload:       json2.encode(RpcPayload{ project_id: route.project_id, repository_id: route.repository_id, askpass_id: route.askpass_id, prompt: prompt },
			escape_unicode: true
			time_as_unix:   true
		)
	})
	cx.remote_askpass_prompts[id] = RemoteDelegatePrompt{ delegate_id: delegate_id, request_id: id, phase: 'rpc' }
	return id
}

pub fn request_remote_password(mut repo Repository, askpass_id u64, prompt string, mut cx GitContext) !Pending[RepositoryResult] {
	mut delegate := repo.askpass_delegate_snapshot(askpass_id) or { return error('remote Git operation no longer exists') }
	if delegate.active_request_cancellation != none {
		return error('another askpass request is already active')
	}
	id := cx.request(HostRequest{
		kind:          'askpass.ask_password'
		repository_id: repo.snapshot_data.id
		payload:       json2.encode(RepositoryRequest{ name: delegate.delegate_id.str(), message: prompt, index: askpass_id },
			escape_unicode: true
			time_as_unix:   true
		)
	})
	delegate.active_request_cancellation = id
	repo.askpass_delegates[askpass_id] = delegate.clone()
	return Pending[RepositoryResult]{ request_id: id }
}

pub fn finish_remote_password(request_id u64, askpass_id u64, mut repo Repository, mut cx GitContext) !Pending[RepositoryResult] {
	// The biased select prefers an already-ready password over cancellation;
	// the delegate map is then locked again to check the operation still exists.
	reply := cx.reply(request_id)
	mut delegate := repo.askpass_delegate_snapshot(askpass_id) or { return error('remote Git operation ended while awaiting askpass') }
	if reply == none { return Pending[RepositoryResult]{ request_id: request_id } }
	response := cx.take_reply(request_id) or { return Pending[RepositoryResult]{ request_id: request_id } }
	delegate.active_request_cancellation = none
	repo.askpass_delegates[askpass_id] = delegate.clone()
	if response.cancelled { return error('askpass cancelled') }
	value := repo_reply_result(response)!
	if value.id == 0 { return error('askpass cancelled') }
	return Pending[RepositoryResult]{ request_id: request_id, value: value }
}

// The protobuf adapter keeps AskPassResponse.response in mutable secure native
// storage and returns its response_id, not a plaintext copy in the request log.
// EncryptedPassword::try_from is then awaited explicitly. Only after successful
// construction and attempted delivery does the source zeroize that response.
pub fn finish_remote_delegate_password(request_id u64, mut cx GitContext) !Pending[RepositoryResult] {
	mut operation := remote_delegate_prompt_snapshot(&cx, request_id) or { return error('remote askpass prompt no longer exists') }
	if failure := (&operation).failure { return error(failure) }
	if operation.complete {
		return Pending[RepositoryResult]{ request_id: request_id, value: RepositoryResult{ id: operation.encrypted_id } }
	}
	reply := cx.take_reply(operation.request_id) or { return Pending[RepositoryResult]{ request_id: request_id } }
	if reply.failure != none || reply.cancelled {
		failure := reply.failure or { 'askpass cancelled' }
		operation.failure = failure.clone()
		operation.complete = true
		cx.remote_askpass_prompts[request_id] = operation.clone()
		cx.emit(HostEffect{ kind: 'log.error', message: failure.clone() })
		return error(failure)
	}
	if operation.phase == 'rpc' {
		native := json2.decode[NativePasswordResponse](reply.payload) or {
			operation.failure = err.msg()
			operation.complete = true
			cx.remote_askpass_prompts[request_id] = operation.clone()
			cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
			return err
		}
		operation.response_id = native.response_id
		operation.request_id = cx.request(HostRequest{ kind: 'askpass.encrypt_response', payload: native.response_id.str() })
		operation.phase = 'encrypt'
		cx.remote_askpass_prompts[request_id] = operation.clone()
		return Pending[RepositoryResult]{ request_id: request_id }
	}
	result := repo_reply_result(reply) or {
		operation.failure = err.msg()
		operation.complete = true
		cx.remote_askpass_prompts[request_id] = operation.clone()
		cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
		return err
	}
	if result.id == 0 {
		operation.failure = 'invalid encrypted password'
		operation.complete = true
		cx.remote_askpass_prompts[request_id] = operation.clone()
		cx.emit(HostEffect{ kind: 'log.error', message: 'invalid encrypted password' })
		return error('invalid encrypted password')
	}
	operation.encrypted_id = result.id
	operation.complete = true
	cx.remote_askpass_prompts[request_id] = operation.clone()
	cx.emit(HostEffect{ kind: 'askpass.deliver_encrypted_password', id: request_id, payload: result.id.str() })
	cx.emit(HostEffect{ kind: 'askpass.zeroize_response', id: operation.response_id })
	return Pending[RepositoryResult]{ request_id: request_id, value: result }
}

fn (repo &Repository) askpass_delegate_snapshot(id u64) ?RemoteAskPassDelegate {
	if value := repo.askpass_delegates[id] { return value.clone() }
	return none
}

fn remote_delegate_prompt_snapshot(cx &GitContext, id u64) ?RemoteDelegatePrompt {
	if value := cx.remote_askpass_prompts[id] { return value.clone() }
	return none
}
