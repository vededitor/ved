// SPDX-License-Identifier: Apache-2.0
// crates/cloud_llm_client/src/cloud_llm_client.rs (rank 818).
module cloudllmclient

import json2
import sync.arc
import uuid

pub struct UsageLimit implements Copy {
pub:
	unlimited bool
	limit i32
}
pub fn usage_limit_from_str(value &string) !UsageLimit {
	if *value == 'unlimited' { return UsageLimit{unlimited: true} }
	if value.len == 0 { return error('failed to parse limit') }
	mut begin := 0
	if (*value)[0] == `+` || (*value)[0] == `-` { begin = 1 }
	if begin == value.len { return error('failed to parse limit') }
	for i in begin .. value.len {
		if (*value)[i] < `0` || (*value)[i] > `9` { return error('failed to parse limit') }
	}
	negative := (*value)[0] == `-`
	maximum := u64(if negative { 2147483648 } else { 2147483647 })
	mut parsed := u64(0)
	for i in begin .. value.len {
		digit := u64((*value)[i] - `0`)
		if parsed > (maximum - digit) / 10 { return error('failed to parse limit: number too large') }
		parsed = parsed * 10 + digit
	}
	return UsageLimit{limit: if negative { i32(-i64(parsed)) } else { i32(parsed) }}
}
pub fn (limit UsageLimit) to_json() string {
	if limit.unlimited { return '"unlimited"' }
	return '{"limited":${limit.limit}}'
}

// Preserve the entire Rust u128 latency range, independently of JSON's f64
// dynamic representation. This scalar codec receives the original number text.
pub struct Latency implements Copy {
pub mut:
	value u128
}
pub fn (latency Latency) to_json() string { return latency.value.str() }
pub fn (mut latency Latency) from_json_number(number string) ! {
	if number.len == 0 { return error('empty u128 latency') }
	mut value := u128(0)
	maximum := ~u128(0)
	for byte in number.bytes() {
		if byte < `0` || byte > `9` { return error('latency must be an unsigned integer') }
		digit := u128(byte - `0`)
		if value > (maximum - digit) / 10 { return error('latency exceeds u128') }
		value = value * 10 + digit
	}
	latency.value = value
}

// Rust Arc<str> clones share allocation instead of duplicating the bytes.
pub struct LanguageModelId implements Owned, Drop {
pub mut:
	text arc.Arc[string] = arc.new(''.to_owned())
}
pub fn new_model_id(text string) LanguageModelId { return LanguageModelId{text: arc.new(text)} }
pub fn (id &LanguageModelId) clone() LanguageModelId { return LanguageModelId{text: id.text.clone()} }
pub fn (id &LanguageModelId) str() string { return id.text.get().clone() }
pub fn (id &LanguageModelId) == (other &LanguageModelId) bool { return *id.text.get() == *other.text.get() }
pub fn (id &LanguageModelId) to_json() string { return json2.encode(*id.text.get()) }
pub fn (mut id LanguageModelId) from_json_string(escaped string) ! {
	decoded := json2.decode_standard[string]('"' + escaped + '"', strict: true)!
	id.text.drop()
	id.text = arc.new(decoded)
}

pub struct PredictEditsGitInfo implements IClone {
pub:
	head_sha ?string
	remote_origin_url ?string
	remote_upstream_url ?string
}

pub struct DiagnosticGroup implements IClone {
pub:
	name string
	value json2.Any
}
pub fn (group &DiagnosticGroup) to_json() string { return '[' + json2.encode(group.name) + ',' + json2.encode(group.value) + ']' }

pub struct PredictEditsBody implements IClone {
pub:
	outline ?string
	input_events string @[required]
	input_excerpt string @[required]
	speculated_output ?string
	can_collect_data bool
	diagnostic_groups ?[]DiagnosticGroup
	git_info ?PredictEditsGitInfo
	trigger PredictEditsRequestTrigger = .other
}

pub struct PredictEditsResponse implements IClone {
pub:
	request_id string @[required]
	output_excerpt string @[required]
}
pub struct AcceptEditPredictionBody implements IClone {
pub:
	request_id string @[required]
	model_version ?string
	e2e_latency_ms ?Latency
}
pub struct EditPredictionRejection implements IClone {
pub:
	request_id string @[required]
	reason EditPredictionRejectReason = .discarded
	was_shown bool @[required]
	model_version ?string
	e2e_latency_ms ?Latency
}
pub struct RejectEditPredictionsBody implements IClone {
pub:
	rejections []EditPredictionRejection @[required]
}
// The serialized view retains the rejection vector through Arc. This avoids a
// dangling aggregate borrow accepted by the current compiler; get() still
// provides a checked borrow while the retained owner is alive.
pub struct RejectEditPredictionsBodyRef implements Owned, Drop {
pub mut:
	rejections arc.Arc[[]EditPredictionRejection]
}
pub fn new_rejections_ref(rejections []EditPredictionRejection) RejectEditPredictionsBodyRef {
	return RejectEditPredictionsBodyRef{rejections: arc.new(rejections)}
}
pub fn (body &RejectEditPredictionsBodyRef) clone() RejectEditPredictionsBodyRef {
	return RejectEditPredictionsBodyRef{rejections: body.rejections.clone()}
}
pub fn (body &RejectEditPredictionsBodyRef) to_json() string {
	return '{"rejections":' + json2.encode(*body.rejections.get()) + '}'
}
pub fn (mut body RejectEditPredictionsBodyRef) drop() { body.rejections.drop() }

pub struct CompletionBody {
pub:
	thread_id ?string
	prompt_id ?string
	provider LanguageModelProvider @[required]
	model string @[required]
	provider_request json2.Any @[required]
}
pub enum StatusKind { queued started keep_alive failed stream_ended unknown }
pub struct CompletionRequestStatus implements IClone {
pub:
	kind StatusKind
	position uint
	code string
	message string
	request_id uuid.UUID
	retry_after ?f64
}
pub fn (status &CompletionRequestStatus) to_json() string {
	return match status.kind {
		.queued { '{"queued":{"position":${status.position}}}' }
		.failed { '{"failed":{"code":' + json2.encode(status.code) + ',"message":' + json2.encode(status.message) + ',"request_id":' + json2.encode(status.request_id.str()) + ',"retry_after":' + if seconds := status.retry_after { seconds.str() + '}}' } else { 'null}}' } }
		.started { '"started"' }
		.keep_alive { '"keep_alive"' }
		.stream_ended { '"stream_ended"' }
		.unknown { '"unknown"' }
	}
}

// Variant payloads are owned. Consuming an extractor moves the selected
// payload; the other branch is explicitly consumed and destroyed.
pub struct CompletionStatusVariant { pub: status CompletionRequestStatus }
pub struct CompletionPayload[T] { pub: value T }
pub type CompletionEvent[T] = CompletionStatusVariant | CompletionPayload[T]
pub fn status_event[T](status CompletionRequestStatus) CompletionEvent[T] { return CompletionStatusVariant{status: status} }
pub fn model_event[T](event T) CompletionEvent[T] { return CompletionPayload[T]{value: event} }
fn discard_payload[T](value T) { drop_owned(value) }
pub fn (event CompletionEvent[T]) into_status[T]() ?CompletionRequestStatus {
	return match event {
		CompletionStatusVariant { event.status }
		CompletionPayload[T] { discard_payload[T](event.value); none }
	}
}
pub fn (event CompletionEvent[T]) into_event[T]() ?T {
	return match event {
		CompletionStatusVariant { discard_payload(event.status); none }
		CompletionPayload[T] { event.value }
	}
}
pub fn (event &CompletionEvent[T]) to_json[T]() string {
	return match event {
		CompletionStatusVariant { '{"status":' + event.status.to_json() + '}' }
		CompletionPayload[T] { '{"event":' + json2.encode(event.value) + '}' }
	}
}

pub struct WebSearchBody { pub: query string @[required] }
pub struct WebSearchResult implements IClone { pub: title string @[required]
 url string @[required]
 text string @[required] }
pub struct WebSearchResponse implements IClone { pub: results []WebSearchResult @[required] }

pub struct SupportedEffortLevel implements Owned, Drop {
pub mut:
	name LanguageModelId @[required]
	value LanguageModelId @[required]
	is_default ?bool
	supports_disabling_thinking ?bool
}
pub fn (level &SupportedEffortLevel) clone() SupportedEffortLevel {
	return SupportedEffortLevel{name: level.name.clone(), value: level.value.clone(), is_default: level.is_default, supports_disabling_thinking: level.supports_disabling_thinking}
}
pub struct LanguageModel implements Owned, Drop {
pub mut:
	provider LanguageModelProvider @[required]
	id LanguageModelId @[required]
	display_name string @[required]
	is_latest bool
	max_token_count uint @[required]
	max_token_count_in_max_mode ?uint
	max_output_tokens uint @[required]
	supports_tools bool @[required]
	supports_images bool @[required]
	supports_thinking bool @[required]
	supports_disabling_thinking bool
	supports_fast_mode bool
	supports_server_side_compaction bool
	supported_effort_levels []SupportedEffortLevel @[required]
	supports_streaming_tools bool
	supports_parallel_tool_calls bool
	is_disabled bool
	disabled_reason ?string
}
// This optional field is emitted as null in Rust (it has no skip attribute).
pub fn (model &LanguageModel) to_json() string {
	mut fields := []string{}
	fields << '"provider":' + json2.encode(model.provider)
	fields << '"id":' + model.id.to_json()
	fields << '"display_name":' + json2.encode(model.display_name)
	fields << '"is_latest":${model.is_latest}'
	fields << '"max_token_count":${model.max_token_count}'
	fields << '"max_token_count_in_max_mode":' + if count := model.max_token_count_in_max_mode { count.str() } else { 'null' }
	fields << '"max_output_tokens":${model.max_output_tokens}'
	fields << '"supports_tools":${model.supports_tools}'
	fields << '"supports_images":${model.supports_images}'
	fields << '"supports_thinking":${model.supports_thinking}'
	fields << '"supports_disabling_thinking":${model.supports_disabling_thinking}'
	fields << '"supports_fast_mode":${model.supports_fast_mode}'
	fields << '"supports_server_side_compaction":${model.supports_server_side_compaction}'
	fields << '"supported_effort_levels":' + json2.encode(model.supported_effort_levels)
	fields << '"supports_streaming_tools":${model.supports_streaming_tools}'
	fields << '"supports_parallel_tool_calls":${model.supports_parallel_tool_calls}'
	fields << '"is_disabled":${model.is_disabled}'
	if reason := model.disabled_reason { fields << '"disabled_reason":' + json2.encode(reason) }
	return '{' + fields.join(',') + '}'
}
pub struct ListModelsResponse {
pub:
	models []LanguageModel @[required]
	default_model ?LanguageModelId
	default_fast_model ?LanguageModelId
	recommended_models []LanguageModelId @[required]
}
pub fn (list &ListModelsResponse) to_json() string {
	return '{"models":' + json2.encode(list.models) + ',"default_model":' + if model := list.default_model { model.to_json() } else { 'null' } + ',"default_fast_model":' + if model := list.default_fast_model { model.to_json() } else { 'null' } + ',"recommended_models":' + json2.encode(list.recommended_models) + '}'
}
pub struct UsageData implements Copy { pub: used u32 limit UsageLimit }
pub struct CurrentUsage implements Copy { pub: edit_predictions UsageData }

// Dynamic JSON-only siblings remain json2.Any; this file contains no network
// client methods. Predict-edits v3/v4 implementations are separate modules.

fn decode_usage_limit_value(value json2.Any) !UsageLimit {
	if value is string {
		if value == 'unlimited' { return UsageLimit{unlimited: true} }
		return error('unknown usage limit variant')
	}
	if value is map[string]json2.Any {
		if value.len != 1 || 'limited' !in value { return error('invalid usage limit variant') }
		number := value['limited'] or { return error('missing limited value') }
		encoded := json2.encode(number)
		parsed := json2.decode_standard[i32](encoded, strict: true)!
		return UsageLimit{limit: parsed}
	}
	return error('usage limit must be a variant')
}

// Native serde_json's alias is handled explicitly instead of letting two
// differently named fields silently disagree. Defaults remain Rust's defaults.
pub fn decode_predict_edits_body(text &string) !PredictEditsBody {
	object := json2.decode_standard[map[string]json2.Any](*text, strict: true)!
	if 'data_collection_permission' in object && 'can_collect_data' in object { return error('duplicate field can_collect_data') }
	mut fields := []string{}
	for key, value in object {
		if key == 'data_collection_permission' {
			if value !is bool { return error('data collection permission must be boolean') }
			fields << '"can_collect_data":' + json2.encode(value)
		} else if key == 'diagnostic_groups' && value is []json2.Any {
			mut groups := []string{}
			for group in value {
				if group !is []json2.Any { return error('diagnostic group must be a tuple') }
				if group.len != 2 { return error('diagnostic group tuple must have two items') }
				if group[0] !is string { return error('diagnostic group name must be a string') }
				groups << '{"name":' + json2.encode(group[0]) + ',"value":' + json2.encode(group[1]) + '}'
			}
			fields << '"diagnostic_groups":[' + groups.join(',') + ']'
		} else { fields << json2.encode(key) + ':' + json2.encode(value) }
	}
	return json2.decode_standard[PredictEditsBody]('{' + fields.join(',') + '}', strict: true)
}

struct QueuedWire { position uint @[required] }
struct FailedWire { code string @[required]
 message string @[required]
 request_id string @[required]
 retry_after ?f64 }
pub fn decode_completion_status(text &string) !CompletionRequestStatus {
	value := json2.parse(*text)!
	if value is string {
		return CompletionRequestStatus{kind: match value {
			'started' { StatusKind.started }
			'keep_alive' { StatusKind.keep_alive }
			'stream_ended' { StatusKind.stream_ended }
			else { StatusKind.unknown }
		}}
	}
	if value is map[string]json2.Any {
		if value.len != 1 { return error('expected one completion status variant') }
		if data := value['queued'] {
			queued := json2.decode_standard[QueuedWire](json2.encode(data), strict: true)!
			return CompletionRequestStatus{kind: .queued, position: queued.position}
		}
		if data := value['failed'] {
			failed := json2.decode_standard[FailedWire](json2.encode(data), strict: true)!
			return CompletionRequestStatus{kind: .failed, code: failed.code, message: failed.message, request_id: uuid.parse(failed.request_id)!, retry_after: failed.retry_after}
		}
		return CompletionRequestStatus{kind: .unknown}
	}
	return error('invalid completion status')
}

pub fn decode_completion_event[T](text &string) !CompletionEvent[T] {
	object := json2.decode_standard[map[string]json2.Any](*text, strict: true)!
	if object.len != 1 { return error('expected one completion event variant') }
	if status := object['status'] {
		encoded := json2.encode(status)
		return status_event[T](decode_completion_status(&encoded)!)
	}
	if event := object['event'] {
		return model_event[T](json2.decode_standard[T](json2.encode(event), strict: true)!)
	}
	return error('unknown completion event variant')
}

pub fn (mut id LanguageModelId) drop() { id.text.drop() }

pub fn decode_usage_limit(text &string) !UsageLimit {
 return decode_usage_limit_value(json2.parse(*text)!)
}

pub fn decode_current_usage(text &string) !CurrentUsage {
	root := json2.decode_standard[map[string]json2.Any](*text, strict: true)!
	predictions := root['edit_predictions'] or { return error('missing edit_predictions') }
	if predictions !is map[string]json2.Any { return error('edit_predictions must be an object') }
	used := predictions['used'] or { return error('missing used') }
	limit := predictions['limit'] or { return error('missing limit') }
	return CurrentUsage{edit_predictions: UsageData{used: json2.decode_standard[u32](json2.encode(used), strict: true)!, limit: decode_usage_limit_value(limit)!}}
}
pub fn (mut level SupportedEffortLevel) drop() { level.name.drop(); level.value.drop() }
pub fn (model &LanguageModel) clone() LanguageModel {
	mut levels := []SupportedEffortLevel{}
	for i in 0 .. model.supported_effort_levels.len { levels << model.supported_effort_levels[i].clone() }
	return LanguageModel{
		provider: model.provider, id: model.id.clone(), display_name: model.display_name.clone(),
		is_latest: model.is_latest, max_token_count: model.max_token_count, max_token_count_in_max_mode: model.max_token_count_in_max_mode,
		max_output_tokens: model.max_output_tokens, supports_tools: model.supports_tools, supports_images: model.supports_images, supports_thinking: model.supports_thinking,
		supports_disabling_thinking: model.supports_disabling_thinking, supports_fast_mode: model.supports_fast_mode, supports_server_side_compaction: model.supports_server_side_compaction,
		supported_effort_levels: levels, supports_streaming_tools: model.supports_streaming_tools, supports_parallel_tool_calls: model.supports_parallel_tool_calls,
		is_disabled: model.is_disabled, disabled_reason: if reason := model.disabled_reason { ?string(reason.clone()) } else { none }
	}
}
pub fn (mut model LanguageModel) drop() { model.id.drop(); model.supported_effort_levels.clear() }
