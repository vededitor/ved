// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import json2
import math

fn quote(value string) string {
	return json2.encode(value, escape_unicode: true, time_as_unix: true)
}

fn optional_json(value &OptionalString) string {
	return if value.present { quote(value.value) } else { 'null' }
}

fn object(fields []string) string { return '{' + fields.join(',') + '}' }

fn field(name string, value string) string { return quote(name) + ':' + value }

fn json_array(items []string) string { return '[' + items.join(',') + ']' }

fn finite_json(value f64) string {
	return if math.is_nan(value) || math.is_inf(value, 0) { 'null' } else { value.str() }
}

pub fn duration_millis_decimal(duration Duration) string {
	assert duration.nanoseconds < 1_000_000_000
	millis := duration.nanoseconds / 1_000_000
	if duration.seconds == 0 { return millis.str() }
	return duration.seconds.str() + '${millis:03}'
}

pub fn duration_millis_u64(duration Duration) u64 {
	millis := u64(duration.nanoseconds / 1_000_000)
	if duration.seconds > (~u64(0) - millis) / 1000 { return ~u64(0) }
	return duration.seconds * 1000 + millis
}

pub fn raw_request_json(request &RawCompletionRequest) string {
	mut fields := [field('model', quote(request.model)), field('prompt', quote(request.prompt))]
	if tokens := request.max_tokens { fields << field('max_tokens', tokens.str()) }
	if temperature := request.temperature {
		fields << field('temperature', finite_json(f64(temperature)))
	}
	mut stops := []string{}
	for stop in request.stop { stops << quote(stop) }
	fields << field('stop', json_array(stops))
	if request.environment.present {
		fields << field('environment', quote(request.environment.value))
	}
	return object(fields)
}

pub fn rejection_json(rejection &Rejection) string {
	mut fields := [field('request_id', quote(rejection.request_id)),
		field('reason', quote(rejection_reason_wire(rejection.reason))),
		field('was_shown', rejection.was_shown.str())]
	if rejection.model_version.present {
		fields << field('model_version', quote(rejection.model_version.value))
	}
	if latency := rejection.e2e_latency {
		fields << field('e2e_latency_ms', duration_millis_decimal(latency))
	}
	return object(fields)
}

pub fn rejection_reason_wire(reason RejectReason) string {
	return match reason {
		.canceled { 'Canceled' }
		.empty { 'Empty' }
		.interpolated_empty { 'InterpolatedEmpty' }
		.interpolate_failed { 'InterpolateFailed' }
		.patch_apply_failed { 'PatchApplyFailed' }
		.replaced { 'Replaced' }
		.current_preferred { 'CurrentPreferred' }
		.discarded { 'Discarded' }
		.rejected { 'Rejected' }
	}
}

pub fn rejections_json(rejections &[]Rejection) string {
	mut items := []string{}
	for item in rejections { items << rejection_json(item) }
	return object([field('rejections', json_array(items))])
}

pub fn event_json(event &Event) string {
	return object([field('event', quote('BufferChange')), field('path', quote(event.path)),
		field('old_path', quote(event.old_path)), field('diff', quote(event.diff)), field('old_range', object([
			field('start', event.old_range.start.str()),
			field('end', event.old_range.end.str()),
		])), field('new_range', object([
			field('start', event.new_range.start.str()),
			field('end', event.new_range.end.str()),
		])), field('predicted', event.predicted.str()),
		field('in_open_source_repo', event.in_open_source_repo.str())])
}

pub fn recent_file_json(file &RecentFile) string {
	mut fields := [field('path', quote(file.path))]
	if cursor := file.cursor_position { fields << field('cursor_position', cursor.str()) }
	return object(fields)
}

pub fn related_file_json(file &RelatedFile) string {
	mut excerpts := []string{}
	for excerpt in file.excerpts {
		excerpts << object([
			field('row_range', object([field('start', excerpt.rows.start.str()),
				field('end', excerpt.rows.end.str())])),
			field('text', quote(excerpt.text)),
			field('order', excerpt.order.str()),
			field('context_source', quote(excerpt.context_source)),
		])
	}
	return object([field('path', quote(file.path)), field('max_row', file.max_row.str()),
		field('excerpts', json_array(excerpts)),
		field('in_open_source_repo', file.in_open_source_repo.str())])
}

pub fn settlement_sample_json(sample &SettlementSample) string {
	mut fields := [
		field('repository_url', optional_json(&sample.context.repository_url)),
		field('revision', optional_json(&sample.context.revision)),
		field('editable_path', quote(sample.editable_path)),
		field('editable_offset_range', object([
			field('start', sample.editable_offset_range.start.str()),
			field('end', sample.editable_offset_range.end.str()),
		])),
		field('edit_events_before_quiescence', sample.edit_events_before_quiescence.str()),
	]
	if sample.context.uncommitted_diff.present {
		fields << field('uncommitted_diff', quote(sample.context.uncommitted_diff.value))
	}
	if sample.context.buffer_diagnostics_json.len > 0 {
		fields << field('buffer_diagnostics', json_array(sample.context.buffer_diagnostics_json.clone()))
	}
	if sample.context.editable_context.len > 0 {
		mut related := []string{}
		for file in sample.context.editable_context { related << related_file_json(&file) }
		fields << field('editable_context', json_array(related))
	}
	if sample.future_edit_history_events.len > 0 {
		mut future := []string{}
		for shared_event in sample.future_edit_history_events {
			event := event_snapshot(&shared_event)
			future << event_json(&event)
		}
		fields << field('future_edit_history_events', json_array(future))
	}
	if sample.navigation_history.len > 0 {
		mut recent := []string{}
		for file in sample.navigation_history { recent << recent_file_json(&file) }
		fields << field('navigation_history', json_array(recent))
	}
	if cursor := sample.next_edit_cursor_offset {
		fields << field('next_edit_cursor_offset', cursor.str())
	}
	return object(fields)
}

pub fn settled_prediction_json(prediction &SettledPrediction) string {
	mut fields := [field('request_id', quote(prediction.request_id)),
		field('ts_error_count_before_prediction', prediction.ts_error_count_before.str()),
		field('ts_error_count_after_prediction', prediction.ts_error_count_after.str()),
		field('can_collect_data', prediction.can_collect_data.str()),
		field('is_in_open_source_repo', prediction.is_in_open_source_repo.str()),
		field('example', 'null'), field('model_version', optional_json(&prediction.model_version)),
		field('e2e_latency', prediction.e2e_latency_ms.str()),
		field('edit_bytes_candidate_new', prediction.kept.candidate_new.str()),
		field('edit_bytes_reference_new', prediction.kept.reference_new.str()),
		field('edit_bytes_candidate_deleted', prediction.kept.candidate_deleted.str()),
		field('edit_bytes_reference_deleted', prediction.kept.reference_deleted.str()),
		field('edit_bytes_kept', prediction.kept.kept.str()),
		field('edit_bytes_correctly_deleted', prediction.kept.correctly_deleted.str()),
		field('edit_bytes_discarded', prediction.kept.discarded.str()),
		field('edit_bytes_context', prediction.kept.context.str()),
		field('edit_bytes_kept_rate', finite_json(prediction.kept.kept_rate)),
		field('edit_bytes_recall_rate', finite_json(prediction.kept.recall_rate))]
	if prediction.settled_editable_region.present {
		fields << field('settled_editable_region', quote(prediction.settled_editable_region.value))
	}
	if prediction.sample.len > 0 {
		fields << field('sample_data', settlement_sample_json(&prediction.sample[0]))
	}
	return object(fields)
}

pub fn settled_batch_json(predictions &[]SettledPrediction) string {
	mut items := []string{}
	for prediction in predictions { items << settled_prediction_json(prediction) }
	return object([field('predictions', json_array(items))])
}

pub fn feedback_json(body &FeedbackBody) string {
	mut fields := [field('organization_id', quote(body.organization_id)),
		field('request_id', quote(body.request_id)), field('rating', quote(body.rating.str())),
		field('inputs', body.inputs_json.clone()), field('output', optional_json(&body.output)),
		field('feedback', quote(body.feedback))]
	if body.expected_output.present {
		fields << field('expected_output', quote(body.expected_output.value))
	}
	return object(fields)
}
