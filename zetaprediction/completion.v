// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprediction

import sync.arc

pub fn handle_api_response[T](this &arc.Weak[NativeHandle], response ApiResponse[T], mut host AppHost) !T {
	if failure := response.failure {
		if failure.kind == .cloud_timeout {
			if owner := this.upgrade() {
				host.back_off_requests_after_timeout(owner.get())
				drop_owned(owner)
			}
		}
		if failure.kind == .update_required {
			if owner := this.upgrade() {
				host.set_update_required(owner.get())
				drop_owned(owner)
			}
			host.show_update_required_notification(UpdateRequiredError{ message: failure.message.clone() })
		}
		return ApiFailure{ kind: failure.kind, message: failure.message.clone(), error_code: failure.error_code }
	}
	if usage := response.usage {
		if owner := this.upgrade() {
			host.update_edit_prediction_usage(owner.get(), Usage{ encoded: usage.encoded.clone() })
			drop_owned(owner)
		}
	}
	return response.data
}

fn copy_cursor(value ?PredictedCursorPosition) ?PredictedCursorPosition {
	if cursor := value {
		return PredictedCursorPosition{ anchor: cursor.anchor.copy(), offset_within_insertion: cursor.offset_within_insertion }
	}
	return none
}

fn copy_range(value ?ByteRange) ?ByteRange {
	if range := value { return range.copy() }
	return none
}

fn clone_edits(edits &[]Edit) []Edit {
	mut result := []Edit{cap: edits.len}
	for edit in edits {
		result << Edit{ range: AnchorRange{ start: edit.range.start.copy(), end: edit.range.end.copy() }, text: edit.text.clone() }
	}
	return result
}

fn clone_resolved(value &ResolvedPrediction) ResolvedPrediction {
	return ResolvedPrediction{ inputs: value.inputs.clone(), buffer: value.buffer.clone(), snapshot: value.snapshot.clone(), edits: clone_edits(&value.edits), cursor_position: copy_cursor(value.cursor_position), editable_range_in_buffer: copy_range(value.editable_range_in_buffer) }
}

fn build_for_resolved(value &ResolvedPrediction, response &PendingResponse, context &FinishContext, duration u64) ResultBuild {
	editable_range := if range := value.editable_range_in_buffer {
		?AnchorRange(value.snapshot.get().anchor_range_inside(range))
	} else {
		?AnchorRange(none)
	}
	return ResultBuild{
		id:                     response.request_id.clone()
		buffer:                 value.buffer.clone()
		snapshot:               value.snapshot.clone()
		edits:                  arc.new(clone_edits(&value.edits))
		cursor_position:        copy_cursor(value.cursor_position)
		editable_range:         editable_range
		inputs:                 value.inputs.clone()
		model_version:          clone_optional(response.model_version)
		trigger:                context.trigger.clone()
		request_duration_nanos: duration
	}
}

fn fallback_build(value &PatchPrediction, response &PendingResponse, context &FinishContext, duration u64) ResultBuild {
	return ResultBuild{ id: response.request_id.clone(), buffer: value.buffer.clone(), snapshot: value.snapshot.clone(), edits: arc.new([]Edit{}), inputs: value.inputs.clone(), model_version: clone_optional(response.model_version), trigger: context.trigger.clone(), request_duration_nanos: duration }
}

pub fn (completion RequestCompletion) finish(mut host AppHost) !PredictionOutcome {
	response := handle_api_response(&completion.context.store, completion.response, mut host) or {
		drop_owned(completion.context)
		return err
	}
	result := finish_pending_response(&response, &completion.context, mut host)
	drop_owned(response)
	drop_owned(completion.context)
	return result
}

fn finish_pending_response(response &PendingResponse, context &FinishContext, mut host AppHost) PredictionOutcome {
	if !response.present { return PredictionOutcome{} }
	now := host.now_nanos()
	assert now >= context.request_start_nanos
	duration := now - context.request_start_nanos
	if response.predictions.len == 0 { return PredictionOutcome{} }
	pending := &response.predictions[0]
	resolved := match pending {
		ResolvedPrediction { clone_resolved(&pending) }
		PatchPrediction {
			applied := host.prediction_edits_for_single_file_diff(&pending.patch, &pending.project) or {
				message := 'failed to apply edit prediction patch: ${err.msg()}'
				host.log_patch_error(&message)
				return PredictionOutcome{ values: [host.new_rejected_prediction_result(fallback_build(&pending, response, context, duration), .patch_apply_failed)] }
			}
			if applied.values.len > 0 {
				patch := &applied.values[0]
				mut range := ?ByteRange(none)
				for edit in patch.edits {
					start := edit.range.start.offset
					end := edit.range.end.offset
					range = if old := range {
						ByteRange{ start: min(old.start, start), end: max(old.end, end) }
					} else {
						ByteRange{ start: start, end: end }
					}
				}
				ResolvedPrediction{ inputs: pending.inputs.clone(), buffer: patch.buffer.clone(), snapshot: patch.snapshot.clone(), edits: clone_edits(&patch.edits), cursor_position: copy_cursor(patch.cursor_position), editable_range_in_buffer: range }
			} else {
				return PredictionOutcome{ values: [host.new_prediction_result(fallback_build(&pending, response, context, duration))] }
			}
		}
	}
	result := host.new_prediction_result(build_for_resolved(&resolved, response, context, duration))
	if range := resolved.editable_range_in_buffer {
		host.spawn_settled(SettledJob{
			store: context.store.clone()
			data:  SettledData{
				request_id:              result.prediction.id.clone()
				project:                 context.project.clone()
				buffer:                  resolved.buffer.clone()
				snapshot:                resolved.snapshot.clone()
				editable_range:          range
				edit_preview:            clone_optional(result.edit_preview)
				context_task:            clone_optional(context.context_task)
				prompt_history_boundary: clone_optional(context.prompt_history_boundary)
				model_version:           clone_optional(result.prediction.model_version)
				request_duration_nanos:  duration
			}
		})
	}
	drop_owned(resolved)
	return PredictionOutcome{ values: [result] }
}

pub fn (job SettledJob) run(mut host AppHost) {
	if owner := job.store.upgrade() {
		host.enqueue_settled_prediction(owner.get(), job.data)
		drop_owned(owner)
	} else {
		drop_owned(job.data)
	}
	drop_owned(job.store)
}
