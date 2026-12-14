// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text
import json2

pub enum PredictionInputVersion {
	v2
	v3
}

// The prompt adapter supplies the fields of the Zeta input. Keep the
// version tag outside the payload, as in serde's adjacently tagged enum.
pub fn prediction_inputs_json(version PredictionInputVersion, input map[string]json2.Any) string {
	tag := match version {
		.v2 { 'V2' }
		.v3 { 'V3' }
	}
	return object([field('version', quote(tag)), field('input', json2.encode(input))])
}

// The existing prediction store uses an owned edit slice and serialized prompt
// inputs. The prompt encoder supplies the Rust version/input tagged JSON.
pub struct PredictionBuildInput implements Owned {
pub:
	id              string
	edits           []Edit
	cursor_position ?text.Anchor
	cursor_offset   u64
	editable_range  ?text.AnchorRange
	inputs_json     string
	inputs_error    OptionalString
	model_version   OptionalString
	trigger         Trigger
	e2e_latency     Duration
}

// UI2's name-based element identity takes the owned prediction ID. The native
// element handle is supplied by the UI2 host, rather than importing GPUI.
pub struct PredictionElementName {
pub:
	name string
}

pub fn prediction_element_name(id string) PredictionElementName {
	return PredictionElementName{ name: id }
}

pub fn prediction_id_display(id &string) string {
	return id.clone()
}

// The native buffer adapter must produce the preview of the interpolated
// anchored edits. Never manufacture a preview for a native CRDT buffer.
pub struct PredictionConstructionApi {
pub:
	native        NativeApi
	preview_edits fn (&Buffer, &[]Edit) !text.TextSnapshot = missing_prediction_edit_preview
}

fn missing_prediction_edit_preview(_ &Buffer, _ &[]Edit) !text.TextSnapshot {
	return error('missing language::Buffer::preview_edits adapter')
}

fn prediction_draft(input PredictionBuildInput, buffer &Buffer, snapshot &text.TextSnapshot) EditPrediction {
	return EditPrediction{
		id: input.id
		buffer: buffer.clone()
		snapshot: snapshot.clone()
		edits: input.edits
		cursor_position: input.cursor_position
		cursor_offset: input.cursor_offset
		editable_range: input.editable_range
		preview_text: snapshot.clone()
		inputs_json: input.inputs_json
		inputs_error: input.inputs_error
		model_version: input.model_version
		trigger: input.trigger
	}
}

fn prediction_with_edits(draft &EditPrediction, edits []Edit, snapshot &text.TextSnapshot, preview text.TextSnapshot) EditPrediction {
	return EditPrediction{
		id: draft.id.clone()
		buffer: draft.buffer.clone()
		snapshot: snapshot.clone()
		edits: edits
		cursor_position: draft.cursor_position
		cursor_offset: draft.cursor_offset
		editable_range: draft.editable_range
		preview_text: preview
		inputs_json: draft.inputs_json.clone()
		inputs_error: draft.inputs_error.clone()
		model_version: draft.model_version.clone()
		trigger: draft.trigger
	}
}

fn prediction_without_edits(draft &EditPrediction, reason RejectReason, latency Duration) PredictionResult {
	return PredictionResult{
		prediction: prediction_with_edits(draft, []Edit{}, &draft.snapshot, draft.snapshot.clone())
		reject_reason: reason
		e2e_latency: latency
	}
}

// The callback is the synchronous boundary of the source's awaited buffer
// preview. Buffer and snapshot parameters remain borrowed, and the resulting
// prediction retains the existing strong owners through explicit clones.
pub fn new_prediction_result(input PredictionBuildInput, edited_buffer &Buffer, edited_buffer_snapshot &text.TextSnapshot, api &PredictionConstructionApi) !PredictionResult {
	latency := input.e2e_latency
	draft := prediction_draft(input, edited_buffer, edited_buffer_snapshot)
	if draft.edits.len == 0 {
		return prediction_without_edits(&draft, .empty, latency)
	}

	current := api.native.read_buffer(edited_buffer.entity_id)!
	interpolated := interpolate_prediction(&draft, &current.text, &api.native)
	if !interpolated.present {
		return prediction_without_edits(&draft, .interpolate_failed, latency)
	}
	if interpolated.values.len == 0 {
		return prediction_without_edits(&draft, .interpolated_empty, latency)
	}

	// Match the second read_with in the source: generate the preview against
	// the current entity, while retaining the snapshot used for interpolation.
	preview_buffer := api.native.read_buffer(edited_buffer.entity_id)!
	preview := api.preview_edits(&preview_buffer, &interpolated.values)!
	return PredictionResult{
		prediction: prediction_with_edits(&draft, interpolated.values, &current.text, preview)
		e2e_latency: latency
	}
}

pub fn new_rejected_prediction(input PredictionBuildInput, edited_buffer &Buffer, edited_buffer_snapshot &text.TextSnapshot, reason RejectReason) PredictionResult {
	latency := input.e2e_latency
	return PredictionResult{
		prediction: EditPrediction{
			id: input.id
			buffer: edited_buffer.clone()
			snapshot: edited_buffer_snapshot.clone()
			preview_text: edited_buffer_snapshot.clone()
			inputs_json: input.inputs_json
			inputs_error: input.inputs_error
			model_version: input.model_version
			trigger: input.trigger
		}
		reject_reason: reason
		e2e_latency: latency
	}
}

pub fn interpolate_prediction(prediction &EditPrediction, new_snapshot &text.TextSnapshot, api &NativeApi) EditList {
	return api.interpolate(prediction, new_snapshot)
}

pub fn prediction_targets_buffer(prediction &EditPrediction, buffer &Buffer) bool {
	return prediction.snapshot.buffer_id == buffer.text.buffer_id
}

pub fn prediction_debug(prediction &EditPrediction) string {
	return 'EditPrediction { id: ${prediction.id}, edits: ${prediction.edits} }'
}
