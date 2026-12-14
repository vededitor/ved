// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import modules.remote.remoteclient

pub fn (value &Client) cached_llm_token(token remoteclient.NativeHandle, organization_id string) Task {
	return task(value.clone(), .cached_token, NativeRequest{ resources: [token], organization_id: organization_id })
}

pub fn (value &Client) refresh_llm_token(token remoteclient.NativeHandle, organization_id string) Task {
	return task(value.clone(), .refresh_token, NativeRequest{ resources: [token], organization_id: organization_id })
}

pub fn (value &Client) clear_and_refresh_llm_token(token remoteclient.NativeHandle, organization_id string) Task {
	return task(value.clone(), .clear_refresh_token, NativeRequest{ resources: [token], organization_id: organization_id })
}

pub fn (value &Client) authenticated_llm_request(token remoteclient.NativeHandle, organization_id string, builder Backend) Task {
	return task(value.clone(), .llm_request, NativeRequest{ resources: [token], organization_id: organization_id, backends: [builder] })
}

fn (mut run Runner) token(client &Client, input &NativeRequest, kind NativeKind) !Reply {
	data := client.owner.get()
	mut system := run.immediate(&data.host, NativeRequest{ kind: .telemetry_system_id, resources: [data.telemetry.clone()] })!
	defer { system.drop() }
	mut result := run.raw(&data.host, NativeRequest{ kind: kind, resources: [
		data.cloud.clone(),
		input.resources[0].clone(),
	], organization_id: input.organization_id.clone(), text: if system.texts.len > 0 {
		system.texts[0].clone()
	} else {
		''
	}, flag: system.texts.len > 0 })!
	defer { result.drop() }
	if result.error_kind == .unauthorized && run.once() { client.request_sign_out() }
	return result.clone()
}

fn (mut run Runner) authenticated_llm_request(client &Client, input &NativeRequest) !Reply {
	data := client.owner.get()
	mut token := run.token(client, input, .llm_cached)!
	defer { token.drop() }
	if token.failure.len > 0 { return token.clone() }
	if token.texts.len != 1 { return error('LLM token adapter returned no token') }
	mut builder := Host{ backend: input.backends[0].clone() }
	defer { builder.drop() }
	mut request := run.immediate(&builder, NativeRequest{ kind: .build_llm_request, text: token.texts[0].clone() })!
	defer { request.drop() }
	if request.failure.len > 0 { return request.clone() }
	mut response := run.raw(&data.host, NativeRequest{ kind: .http_send, resources: [data.http.clone()] }.with_resources(request.resources.clone()))!
	defer { response.drop() }
	if response.failure.len > 0 || (!response.needs_token_refresh && response.status_code != 401) {
		return response.clone()
	}
	if run.once() { data.host.log('LLM token rejected; refreshing and retrying request') }
	mut fresh := run.token(client, input, .llm_refresh)!
	defer { fresh.drop() }
	if fresh.failure.len > 0 { return fresh.clone() }
	if fresh.texts.len != 1 { return error('LLM token adapter returned no token') }
	mut retry := run.immediate(&builder, NativeRequest{ kind: .build_llm_request, text: fresh.texts[0].clone() })!
	defer { retry.drop() }
	if retry.failure.len > 0 { return retry.clone() }
	return run.raw(&data.host, NativeRequest{ kind: .http_send, resources: [data.http.clone()] }.with_resources(retry.resources.clone()))
}
