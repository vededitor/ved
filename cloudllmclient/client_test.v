// SPDX-License-Identifier: Apache-2.0
module cloudllmclient

import json2

__global payload_drops int
struct Payload implements Drop { id int }
fn (mut _ Payload) drop() { payload_drops++ }

fn test_signed_usage_limit_parser_and_wire_variants() {
	for text in ['0', '+12', '-5', '2147483647', '-2147483648'] {
		limit := usage_limit_from_str(&text) or { panic(err) }
		assert !limit.unlimited
		encoded := limit.to_json()
		roundtrip := decode_usage_limit(&encoded) or { panic(err) }
		assert limit == roundtrip
	}
	unlimited := 'unlimited'
	assert (usage_limit_from_str(&unlimited) or { panic(err) }).unlimited
	for invalid in ['', ' ', '2x', '1.0', '2147483648', '-2147483649', 'Unlimited'] {
		mut failed := false
		usage_limit_from_str(&invalid) or { failed = true }
		assert failed, invalid
	}
}
fn test_consuming_event_extractors_drop_unselected_payload_once() {
	payload_drops = 0
	if true {
		event := model_event(Payload{id: 1})
		assert event.into_status() == none
	}
	assert payload_drops == 1
	if true {
		event := model_event(Payload{id: 2})
		payload := event.into_event() or { panic('missing payload') }
		assert payload.id == 2
		assert payload_drops == 1
	}
	assert payload_drops == 2
	status := status_event[string](CompletionRequestStatus{kind: .started})
	assert status.into_event() == none
}
fn test_arc_model_identifier_clones_and_escaped_json() {
	id := new_model_id('a"b'.to_owned())
	if true {
		other := id.clone()
		assert other.str() == 'a"b'
		assert id.text.strong_count() == 2
	}
	assert id.text.strong_count() == 1
	encoded := id.to_json()
	decoded := json2.decode_standard[LanguageModelId](encoded, strict: true) or { panic(err) }
	assert decoded.str() == 'a"b'
	assert id.str() == decoded.str()
	assert id == decoded
	assert id.text.strong_count() == 1
}
fn test_request_serde_names_alias_defaults_and_full_latency() {
	body := PredictEditsBody{input_events: 'events', input_excerpt: 'text'}
	encoded := json2.encode(body)
	assert encoded.contains('"trigger":"Other"')
	assert !encoded.contains('"outline"')
	alias := '{"input_events":"events","input_excerpt":"text","data_collection_permission":true}'
	decoded := decode_predict_edits_body(&alias) or { panic(err) }
	assert decoded.can_collect_data && decoded.trigger == .other
	maximum := '340282366920938463463374607431768211455'
	latency := json2.decode_standard[Latency](maximum, strict: true) or { panic(err) }
	assert latency.to_json() == maximum
	accept := AcceptEditPredictionBody{request_id: 'id', e2e_latency_ms: latency}
	assert json2.encode(accept).contains('"e2e_latency_ms":' + maximum)
	rejection := EditPredictionRejection{request_id: 'id', was_shown: true}
	assert json2.encode(rejection).contains('"reason":"Discarded"')
	assert json2.encode(LanguageModelProvider.open_ai) == '"open_ai"'
}
fn test_completion_status_and_event_encoding() {
	for input in ['"started"', '"keep_alive"', '"stream_ended"', '"unknown"', '{"queued":{"position":4}}'] {
		status := decode_completion_status(&input) or { panic(err) }
		assert status.to_json() == input
	}
	unknown := '"a_future_status"'
	assert (decode_completion_status(&unknown) or { panic(err) }).kind == .unknown
	wire := '{"event":"payload"}'
	event := decode_completion_event[string](&wire) or { panic(err) }
	assert event.to_json() == wire
	assert event.into_event() or { panic('missing') } == 'payload'
	failed := CompletionRequestStatus{kind: .failed, code: 'rate', message: 'wait'}
	assert failed.to_json().contains('"retry_after":null')
}

fn test_tuple_diagnostics_required_fields_and_usage_roundtrip() {
	wire := '{"input_events":"events","input_excerpt":"text","diagnostic_groups":[["compiler",{"message":"wrong type"}]],"trigger":"BufferEdit"}'
	body := decode_predict_edits_body(&wire) or { panic(err) }
	assert body.trigger == .buffer_edit
	assert json2.encode(body).contains('"diagnostic_groups":[["compiler",{"message":"wrong type"}]]')
	for invalid in ['{}', '{"input_events":"events"}', '{"input_events":"e","input_excerpt":"t","diagnostic_groups":[["x"]]}', '{"input_events":"e","input_excerpt":"t","can_collect_data":true,"data_collection_permission":true}'] {
		mut rejected := false
		decode_predict_edits_body(&invalid) or { rejected = true }
		assert rejected
	}
	usage_wire := '{"edit_predictions":{"used":12,"limit":{"limited":100}}}'
	usage := decode_current_usage(&usage_wire) or { panic(err) }
	assert usage.edit_predictions.used == 12
	assert usage.edit_predictions.limit.limit == 100
	assert json2.encode(usage) == usage_wire
	bad_uuid := '{"failed":{"code":"bad","message":"bad","request_id":"not-a-uuid","retry_after":null}}'
	mut rejected_uuid := false
	decode_completion_status(&bad_uuid) or { rejected_uuid = true }
	assert rejected_uuid
}

fn test_shared_effort_levels_model_defaults_and_clone_release() {
	level_wire := '{"name":"High","value":"high","is_default":true,"supports_disabling_thinking":true}'
	level := json2.decode_standard[SupportedEffortLevel](level_wire, strict: true) or { panic(err) }
	assert level.name.str() == 'High'
	assert level.supports_disabling_thinking or { false }
	if true {
		clone := level.clone()
		assert clone.value.str() == 'high'
		assert level.value.text.strong_count() == 2
	}
	assert level.value.text.strong_count() == 1
	model_wire := '{"provider":"anthropic","id":"model","display_name":"Model","max_token_count":100,"max_output_tokens":20,"supports_tools":true,"supports_images":false,"supports_thinking":true,"supported_effort_levels":[]}'
	model := json2.decode_standard[LanguageModel](model_wire, strict: true) or { panic(err) }
	assert !model.is_latest && !model.supports_disabling_thinking
	assert model.to_json().contains('"max_token_count_in_max_mode":null')
	if true {
		clone := model.clone()
		assert clone.id.str() == 'model'
		assert model.id.text.strong_count() == 2
	}
	assert model.id.text.strong_count() == 1
}

fn test_rejection_view_retains_shared_vector() {
	view := new_rejections_ref([EditPredictionRejection{request_id: 'id', was_shown: true}])
	if true {
		other := view.clone()
		assert other.to_json().contains('"was_shown":true')
		assert view.rejections.strong_count() == 2
	}
	assert view.rejections.strong_count() == 1
	assert view.to_json().contains('"rejections":[')
}

fn test_list_models_retains_optional_shared_ids_while_encoding() {
	wire := '{"models":[],"default_model":"main","default_fast_model":"fast","recommended_models":["recommended"]}'
	list := json2.decode_standard[ListModelsResponse](wire, strict: true) or { panic(err) }
	assert list.to_json() == wire
	assert list.to_json() == wire
	assert list.recommended_models[0].str() == 'recommended'
}
