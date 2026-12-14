// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text
import json2

fn prediction_result_fixture_buffer(_ u64) !Buffer {
	return Buffer{ entity_id: 3, text: text.local_text_snapshot(2, 7, 'new') }
}

fn prediction_result_fixture_interpolate(prediction &EditPrediction, _ &text.TextSnapshot) EditList {
	if prediction.id == 'failed' { return EditList{} }
	if prediction.id == 'empty' { return EditList{ present: true } }
	return EditList{ present: true, values: prediction.edits.clone() }
}

fn prediction_result_fixture_preview(_ &Buffer, _ &[]Edit) !text.TextSnapshot {
	return text.local_text_snapshot(3, 7, 'preview')
}

fn test_prediction_result_rejection_and_preview() {
	snapshot := text.local_text_snapshot(1, 7, 'old')
	buffer := Buffer{ entity_id: 3, text: snapshot.clone() }
	api := PredictionConstructionApi{
		native: NativeApi{
			read_buffer: prediction_result_fixture_buffer
			interpolate: prediction_result_fixture_interpolate
		}
		preview_edits: prediction_result_fixture_preview
	}
	empty := new_prediction_result(PredictionBuildInput{ id: 'empty input' }, &buffer, &snapshot, &api)!
	assert empty.reject_reason? == RejectReason.empty
	assert empty.prediction.preview_text.text == 'old'
	failed := new_prediction_result(PredictionBuildInput{ id: 'failed', edits: [Edit{ text: 'x' }] }, &buffer, &snapshot, &api)!
	assert failed.reject_reason? == RejectReason.interpolate_failed
	assert failed.prediction.edits.len == 0
	interpolated_empty := new_prediction_result(PredictionBuildInput{ id: 'empty', edits: [Edit{ text: 'x' }] }, &buffer, &snapshot, &api)!
	assert interpolated_empty.reject_reason? == RejectReason.interpolated_empty
	assert interpolated_empty.prediction.snapshot.id == 1
	valid := new_prediction_result(PredictionBuildInput{ id: 'valid', edits: [Edit{ text: 'x' }] }, &buffer, &snapshot, &api)!
	assert valid.reject_reason == none
	assert valid.prediction.snapshot.id == 2
	assert valid.prediction.preview_text.text == 'preview'
	assert prediction_targets_buffer(&valid.prediction, &buffer)
	assert snapshot.text == 'old'
	rejected := new_rejected_prediction(PredictionBuildInput{ id: 'rejected', edits: [Edit{ text: 'x' }] }, &buffer, &snapshot, .canceled)
	assert rejected.reject_reason? == RejectReason.canceled
	assert rejected.prediction.edits.len == 0
	assert rejected.prediction.cursor_position == none
}

fn test_prediction_inputs_are_tagged_objects_in_feedback() {
	for version in [PredictionInputVersion.v2, .v3] {
		encoded := prediction_inputs_json(version, {'cursor_path': json2.Any('a"b')})
		expected := if version == .v2 {
			r'{"version":"V2","input":{"cursor_path":"a\"b"}}'
		} else {
			r'{"version":"V3","input":{"cursor_path":"a\"b"}}'
		}
		assert encoded == expected
		body := FeedbackBody{ inputs_json: encoded }
		assert feedback_json(&body).contains('"inputs":' + expected)
	}
}

fn test_prediction_rejection_preserves_metadata_and_distinguishes_explicit_rejection() {
	snapshot := text.local_text_snapshot(1, 7, 'old')
	buffer := Buffer{ entity_id: 3, text: snapshot.clone() }
	cursor := text.min_anchor(7)
	editable := text.AnchorRange{ start: cursor, end: text.max_anchor(7) }
	latency := Duration{ seconds: 1, nanoseconds: 123 }
	api := PredictionConstructionApi{}
	empty := new_prediction_result(PredictionBuildInput{
		id: 'empty'
		cursor_position: cursor
		cursor_offset: 2
		editable_range: editable
		e2e_latency: latency
		model_version: some_string('model')
		trigger: .buffer_edit
	}, &buffer, &snapshot, &api)!
	assert empty.prediction.cursor_position? == cursor
	assert empty.prediction.cursor_offset == 2
	assert empty.prediction.editable_range? == editable
	assert empty.prediction.model_version.value == 'model'
	assert empty.prediction.trigger == .buffer_edit
	assert empty.e2e_latency == latency
	rejected := new_rejected_prediction(PredictionBuildInput{
		id: 'rejected'
		cursor_position: cursor
		cursor_offset: 2
		editable_range: editable
		e2e_latency: latency
	}, &buffer, &snapshot, .canceled)
	assert rejected.prediction.cursor_position == none
	assert rejected.prediction.cursor_offset == 0
	assert rejected.prediction.editable_range == none
	assert rejected.e2e_latency == latency
}

fn prediction_partial_edits(prediction &EditPrediction, snapshot &text.TextSnapshot) EditList {
	assert prediction.snapshot.text == 'old'
	assert snapshot.text == 'new'
	assert prediction.edits[0].text == 'new text'
	return EditList{ present: true, values: [Edit{ text: ' text' }] }
}

fn prediction_partial_preview(buffer &Buffer, edits &[]Edit) !text.TextSnapshot {
	assert buffer.text.text == 'new'
	assert edits.len == 1
	assert (*edits)[0].text == ' text'
	return text.local_text_snapshot(3, 7, buffer.text.text + (*edits)[0].text)
}

fn test_prediction_previews_interpolated_edits_and_targets_remote_buffer_id() {
	snapshot := text.local_text_snapshot(1, 7, 'old')
	buffer := Buffer{ entity_id: 3, text: snapshot.clone() }
	api := PredictionConstructionApi{
		native: NativeApi{
			read_buffer: prediction_result_fixture_buffer
			interpolate: prediction_partial_edits
		}
		preview_edits: prediction_partial_preview
	}
	result := new_prediction_result(PredictionBuildInput{
		id: 'partial'
		edits: [Edit{ text: 'new text' }]
	}, &buffer, &snapshot, &api)!
	assert result.prediction.edits[0].text == ' text'
	assert result.prediction.preview_text.text == 'new text'
	other := Buffer{ entity_id: 3, text: text.local_text_snapshot(2, 8, 'new') }
	assert !prediction_targets_buffer(&result.prediction, &other)
	assert prediction_id_display(&result.prediction.id) == 'partial'
	assert prediction_element_name(result.prediction.id.clone()).name == 'partial'
	assert prediction_debug(&result.prediction).contains('partial')
}
