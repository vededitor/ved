// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import json2
import encoding.utf8

pub fn send_api_request(request HttpRequest, client &NativeOwners, token &NativeOwners, organization &OptionalString, app_version string, kind ResponseKind, api &NativeApi) !HttpTask {
	if !organization.present { return error('No organization selected.') }
	auth := api.authenticate(client, token, organization.value)!
	mut headers := [Header{ name: 'Content-Type', value: 'application/json' },
		Header{ name: 'x-zed-version', value: app_version.clone() },
		Header{ name: 'Authorization', value: 'Bearer ${auth.value}' }]
	headers << request.headers.clone()
	actual := HttpRequest{ method: request.method.clone(), url: request.url.clone(), headers: headers, body: request.body.clone(), organization_id: organization.value.clone(), client: client.clone(), token: token.clone() }
	ticket := api.start_http(actual.clone())!
	return HttpTask{ request: actual.clone(), ticket: [ticket], kind: kind, app_version: app_version.clone() }
}

pub fn poll_http_task(mut task HttpTask, api &NativeApi) bool {
	if task.status != .pending { return true }
	if task.ticket.len == 0 {
		task.status = .failed
		task.error_message = 'HTTP task has no transport ticket'
		return true
	}
	ticket := task.ticket[0].clone()
	return handle_http_reply(api.poll_http(&ticket), mut task, api)
}

fn handle_http_reply(reply HttpReply, mut task HttpTask, api &NativeApi) bool {
	defer { drop_owned(reply) }
	if reply.status == .pending { return false }
	task.ticket.clear()
	if reply.status == .failed {
		task.status = .failed
		task.error_message = reply.error_message.clone()
		return true
	}
	if reply.retry_token.present {
		return retry_http_task(mut task, reply.retry_token.value.clone(), api)
	}
	if reply.response.len != 1 {
		task.status = .failed
		task.error_message = 'HTTP adapter returned no response'
		return true
	}
	result := process_api_response(&reply.response[0], task.app_version.clone(), task.kind, api) or {
		task.status = .failed
		task.error_message = err.msg()
		if err is ApiError { task.error_kind = err.kind }
		return true
	}
	task.result = [result]
	task.status = .ready
	return true
}

fn retry_http_task(mut task HttpTask, token string, api &NativeApi) bool {
	mut headers := []Header{}
	for header in task.request.headers {
		if header.name.to_lower() != 'authorization' { headers << header.clone() }
	}
	headers << Header{ name: 'Authorization', value: 'Bearer ${token}' }
	retired := task.request.clone()
	task.request = HttpRequest{ method: retired.method.clone(), url: retired.url.clone(), headers: headers, body: retired.body.clone(), organization_id: retired.organization_id.clone(), client: retired.client.clone(), token: retired.token.clone() }
	request := task.request.clone()
	next := api.start_http(request) or {
		task.status = .failed
		task.error_message = err.msg()
		return true
	}
	task.ticket = [next]
	return false
}

pub fn process_api_response(response &HttpResponse, app_version string, kind ResponseKind, api &NativeApi) !ApiResult {
	if kind == .experiments { return process_experiments_response(response) }
	for header in response.headers {
		if header.name.to_lower() != 'x-zed-minimum-required-version' { continue }
		if minimum := parse_semantic_version(header.value) {
			app := parse_semantic_version(app_version)!
			if semantic_version_less(&app, &minimum) {
				return ApiError{ kind: .update_required, detail: 'You must update to Zed version ${minimum.raw} or higher to continue using edit predictions.' }
			}
		}
		break
	}
	if response.status_code >= 200 && response.status_code < 300 {
		mut usage_values := []Usage{}
		if usage_value := api.parse_usage(&response.headers) { usage_values << usage_value }
		if response.body_error.present { return error(response.body_error.value) }
		decoded := api.decode_response(kind, response.body.clone())!
		return ApiResult{ response: decoded.clone(), usage: usage_values }
	}
	if response.body_error.present { return error(response.body_error.value) }
	body := response.body.bytestr()
	if !utf8.validate_str(body) { return error('stream did not contain valid UTF-8') }
	if response.status_code == 408 {
		return ApiError{ kind: .request_timeout, detail: 'Cloud request timed out' }
	}
	status := if response.status_debug.len > 0 {
		response.status_debug.clone()
	} else {
		response.status_code.str()
	}
	return error('Request failed with status: ${status}\nBody: ${body}')
}

pub fn send_raw_llm_request(request &RawCompletionRequest, client &NativeOwners, custom_url &OptionalString, token &NativeOwners, organization &OptionalString, app_version string, api &NativeApi) !HttpTask {
	url := if custom_url.present {
		custom_url.value.clone()
	} else {
		api.build_url('/predict_edits/raw')!
	}
	return send_api_request(HttpRequest{ url: url, body: raw_request_json(request).bytes() }, client, token, organization, app_version, .raw, api)
}

pub fn send_v3_request(input_json string, experiment &OptionalString, client &NativeOwners, token &NativeOwners, organization &OptionalString, app_version string, trigger Trigger, mode PredictionMode, api &NativeApi) !HttpTask {
	return send_predict_edits_request('/predict_edits/v3', input_json, experiment, client, token, organization, app_version, trigger, mode, .v3, api)
}

pub fn send_v4_request(input_json string, experiment &OptionalString, client &NativeOwners, token &NativeOwners, organization &OptionalString, app_version string, trigger Trigger, mode PredictionMode, api &NativeApi) !HttpTask {
	return send_predict_edits_request('/predict_edits/v4', input_json, experiment, client, token, organization, app_version, trigger, mode, .v4, api)
}

pub fn send_predict_edits_request(path string, input_json string, experiment &OptionalString, client &NativeOwners, token &NativeOwners, organization &OptionalString, app_version string, trigger Trigger, mode PredictionMode, kind ResponseKind, api &NativeApi) !HttpTask {
	url := api.build_url(path)!
	request_id := api.uuid()
	compressed := api.compress(input_json.bytes(), 3)!
	mut headers := [Header{ name: 'Content-Encoding', value: 'zstd' },
		Header{ name: 'X-Zed-Predict-Edits-Mode', value: mode.str() },
		Header{ name: 'X-Zed-Predict-Edits-Request-Id', value: request_id },
		Header{ name: 'X-Zed-Predict-Edits-Trigger', value: trigger.str() }]
	if experiment.present {
		headers << Header{ name: 'x-zed-preferred-experiment', value: experiment.value.clone() }
	}
	return send_api_request(HttpRequest{ url: url, headers: headers, body: compressed.values.clone() }, client, token, organization, app_version, kind, api)
}

pub fn refresh_available_experiments(mut store EditPredictionStore, mut host Host) {
	if !host.user.organization_id.present {
		log_error(mut host, 'No organization selected.')
		return
	}
	url := host.api.build_url('/edit_prediction_experiments?is_jumps_api=${host.feature_jumps}') or {
		log_error(mut host, err.msg())
		return
	}
	auth := host.api.authenticate(&store.client, &store.llm_token, host.user.organization_id.value) or {
		log_error(mut host, err.msg())
		return
	}
	request := HttpRequest{
		method:          'GET'
		url:             url.clone()
		headers:         [
			Header{ name: 'Authorization', value: 'Bearer ${auth.value}' },
			Header{ name: 'x-zed-version', value: host.app_version.clone() },
		]
		organization_id: host.user.organization_id.value.clone()
		client:          store.client.clone()
		token:           store.llm_token.clone()
	}
	ticket := host.api.start_http(request.clone()) or {
		log_error(mut host, err.msg())
		return
	}
	task := HttpTask{ request: request.clone(), ticket: [ticket], kind: .experiments, app_version: host.app_version.clone() }
	store.fetch_experiments_task = [task]
}

pub fn poll_available_experiments(mut store EditPredictionStore, mut host Host) {
	if store.user_observer_pending && host.user.present {
		store.user_observer_pending = false
		if host.user.staff { refresh_available_experiments(mut store, mut host) }
	}
	if store.fetch_experiments_task.len == 0 { return }
	if !poll_http_task(mut store.fetch_experiments_task[0], &host.api) { return }
	task := store.fetch_experiments_task.pop()
	if task.status == .failed {
		log_error(mut host, task.error_message.clone())
		return
	}
	if task.result.len == 0 { return }
	parsed := json2.decode[[]string](task.result[0].response.json) or {
		log_error(mut host, err.msg())
		return
	}
	store.available_experiments = parsed.clone()
	notify(mut host, store)
}

fn process_experiments_response(response &HttpResponse) !ApiResult {
	if response.body_error.present { return error(response.body_error.value) }
	body := response.body.bytestr()
	if response.status_code >= 200 && response.status_code < 300 {
		experiments := json2.decode[[]string](body)!
		return ApiResult{ response: DecodedResponse{ kind: .experiments, json: body.clone(), strings: experiments.clone() } }
	}
	if !utf8.validate_str(body) { return error('stream did not contain valid UTF-8') }
	status := if response.status_debug.len > 0 {
		response.status_debug.clone()
	} else {
		response.status_code.str()
	}
	return error('Failed to fetch experiments: ${status}\nBody: ${body}')
}
