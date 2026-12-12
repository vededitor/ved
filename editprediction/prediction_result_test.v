// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import bufferdiff as text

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
	assert empty.reject_reason == RejectReason.empty
	assert empty.prediction.preview_text.text == 'old'
	failed := new_prediction_result(PredictionBuildInput{ id: 'failed', edits: [Edit{ text: 'x' }] }, &buffer, &snapshot, &api)!
	assert failed.reject_reason == RejectReason.interpolate_failed
	assert failed.prediction.edits.len == 0
	interpolated_empty := new_prediction_result(PredictionBuildInput{ id: 'empty', edits: [Edit{ text: 'x' }] }, &buffer, &snapshot, &api)!
	assert interpolated_empty.reject_reason == RejectReason.interpolated_empty
	assert interpolated_empty.prediction.snapshot.id == 1
	valid := new_prediction_result(PredictionBuildInput{ id: 'valid', edits: [Edit{ text: 'x' }] }, &buffer, &snapshot, &api)!
	assert valid.reject_reason == none
	assert valid.prediction.snapshot.id == 2
	assert valid.prediction.preview_text.text == 'preview'
	assert prediction_targets_buffer(&valid.prediction, &buffer)
	assert snapshot.text == 'old'
	rejected := new_rejected_prediction(PredictionBuildInput{ id: 'rejected', edits: [Edit{ text: 'x' }] }, &buffer, &snapshot, .canceled)
	assert rejected.reject_reason == RejectReason.canceled
	assert rejected.prediction.edits.len == 0
	assert rejected.prediction.cursor_position == none
}
