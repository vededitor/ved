// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

pub fn accept_current_prediction(mut store EditPredictionStore, project &NativeHandle, mut host Host) ! {
	i := project_index(store, project.id) or { return }
	if store.projects[i].current_prediction.len == 0 { return }
	current := store.projects[i].current_prediction.pop()
	buffer := host.api.read_buffer(current.prediction.buffer.entity_id)!
	report_changes_for_buffer(mut store, &buffer, project, true, true, mut host)!
	j := project_index(store, project.id) or { return }
	pending := store.projects[j].pending_predictions.clone()
	store.projects[j].pending_predictions.clear()
	for item in pending { cancel_pending_prediction(mut store, project.id, item.clone()) }
	match store.model.kind {
		.mercury {
			host.api.effect(Effect{ kind: .mercury_accept, request_id: current.prediction.id.clone(), owners: store.client.clone() })!
		}
		.zeta {
			if host.settings.provider !in [.ollama, .open_ai] {
				host.api.effect(Effect{ kind: .zeta_accept, prediction: [current.clone()], owners: store.client.clone() })!
			}
		}
		.fim, .sweep_prompt {}
	}
}

pub fn reject_current_prediction(mut store EditPredictionStore, reason RejectReason, project_id u64, mut host Host) {
	i := project_index(store, project_id) or { return }
	store.projects[i].pending_predictions.clear()
	if store.projects[i].current_prediction.len == 0 { return }
	current := store.projects[i].current_prediction.pop()
	reject_prediction(mut store, current.prediction.id.clone(), reason, current.was_shown, current.prediction.model_version.clone(), current.e2e_latency, mut host)
}

pub fn did_show_current_prediction(mut store EditPredictionStore, project_id u64, shown ShownWith) {
	i := project_index(store, project_id) or { return }
	if store.projects[i].current_prediction.len == 0 { return }
	is_jump := shown == .jump
	if store.projects[i].current_prediction[0].shown_with == none || !is_jump {
		store.projects[i].current_prediction[0].shown_with = shown
	}
	if store.projects[i].current_prediction[0].was_shown || is_jump { return }
	store.projects[i].current_prediction[0].was_shown = true
	prediction := store.projects[i].current_prediction[0].prediction.clone()
	push_rateable(mut store, prediction)
}

fn push_rateable(mut store EditPredictionStore, prediction EditPrediction) {
	store.rateable_predictions.insert(0, prediction)
	if store.rateable_predictions.len <= 50 { return }
	old := store.rateable_predictions.pop()
	remove_string(mut store.rated_predictions, old.id)
}

pub fn reject_prediction(mut store EditPredictionStore, request_id string, reason RejectReason, was_shown bool, model_version OptionalString, latency ?Duration, mut host Host) {
	match store.model.kind {
		.zeta {
			if host.settings.provider !in [.ollama, .open_ai] {
				if store.rejection_worker.closed {
					log_error(mut host, 'rejection receiver is closed')
					return
				}
				store.rejection_worker.incoming << RejectionPayload{ organization_id: host.user.organization_id.clone(), rejection: Rejection{ request_id: request_id.clone(), reason: reason, was_shown: was_shown, model_version: model_version.clone(), e2e_latency: latency } }
			}
		}
		.mercury {
			emit(mut host, Effect{ kind: .mercury_reject, request_id: request_id.clone(), reason: reason, was_shown: was_shown, owners: store.client.clone() })
		}
		.fim, .sweep_prompt {}
	}
}

pub fn is_refreshing(store &EditPredictionStore, project_id u64) bool {
	i := project_index(store, project_id) or { return false }
	return store.projects[i].pending_predictions.len > 0
}

pub fn refresh_prediction_from_buffer(mut store EditPredictionStore, project &NativeHandle, buffer &Buffer, position text.Anchor, debounce_ns u64, trigger EditorTrigger, mut host Host) ! {
	if currently_following(project.id, &host) { return }
	queue_prediction_refresh(mut store, project, buffer, buffer.entity_id, position, debounce_ns, predict_edits_request_trigger_from_editor_trigger(trigger), mut host)!
}

pub fn queue_prediction_refresh(mut store EditPredictionStore, project &NativeHandle, buffer &Buffer, throttle_entity u64, position text.Anchor, debounce_ns u64, trigger Trigger, mut host Host) ! {
	if !is_ep_store_provider(host.settings.provider) {
		log_error(mut host, 'queue_prediction_refresh called with non-store provider')
		return
	}
	track := host.settings.provider in [.zed, .mercury]
	max_pending := if host.settings.provider == .ollama { 1 } else { 2 }
	i := get_or_init_project(mut store, project, mut host)!
	id := store.projects[i].next_pending_id
	store.projects[i].next_pending_id++
	pending := PendingPrediction{ id: id, buffer: buffer.clone(), project: retained(project), throttle_entity: throttle_entity, position: position, trigger: trigger, drop_on_cancel: !track, wake_at: host.now_ns + debounce_ns, last_refresh_at_enqueue: store.projects[i].last_refresh }
	if store.projects[i].pending_predictions.len < max_pending {
		store.projects[i].pending_predictions << pending
		return
	}
	replaced := store.projects[i].pending_predictions.pop()
	store.projects[i].pending_predictions << pending
	cancel_pending_prediction(mut store, project.id, replaced)
}

pub fn cancel_pending_prediction(mut store EditPredictionStore, project_id u64, pending PendingPrediction) {
	i := project_index(store, project_id) or { return }
	if pending.id !in store.projects[i].cancelled_ids {
		store.projects[i].cancelled_ids << pending.id
	}
	if !pending.drop_on_cancel {
		store.detached_predictions << DetachedPrediction{ project_id: project_id, pending: pending.clone() }
	}
}

pub fn poll_prediction_refreshes(mut store EditPredictionStore, mut host Host) ! {
	mut project_ids := []u64{}
	for project in store.projects { project_ids << project.id }
	for project_id in project_ids {
		i := project_index(store, project_id) or { continue }
		mut pending_ids := []u64{}
		for pending in store.projects[i].pending_predictions { pending_ids << pending.id }
		for id in pending_ids {
			j := project_index(store, project_id) or { break }
			state := store.projects[j].clone()
			k := pending_index(&state, id) or { continue }
			mut pending := state.pending_predictions[k].clone()
			done := poll_pending_prediction(mut store, project_id, mut pending, mut host)!
			_ = done
			current := project_index(store, project_id) or { continue }
			current_state := store.projects[current].clone()
			if target := pending_index(&current_state, id) {
				store.projects[current].pending_predictions[target] = pending.clone()
			}
		}
	}
	mut detached := store.detached_predictions.clone()
	store.detached_predictions.clear()
	for mut item in detached {
		done := poll_pending_prediction(mut store, item.project_id, mut item.pending, mut host)!
		if !done {
			store.detached_predictions << DetachedPrediction{ project_id: item.project_id, pending: item.pending.clone() }
			continue
		}
		if item.pending.completed.len > 0 {
			metadata := item.pending.completed[0].clone()
			reject_prediction(mut store, metadata.request_id.clone(), .canceled, false, metadata.model_version.clone(), none, mut host)
		}
	}
}

fn pending_index(project &ProjectState, id u64) ?int {
	for i, pending in project.pending_predictions { if pending.id == id { return i } }
	return none
}

fn poll_pending_prediction(mut store EditPredictionStore, project_id u64, mut pending PendingPrediction, mut host Host) !bool {
	if pending.phase == .finished { return true }
	if pending.project.values.len == 0 {
		pending.phase = .finished
		return true
	}
	project := pending.project.values[0].clone()
	i := get_or_init_project(mut store, &project, mut host)!
	if pending.phase == .debounce {
		if host.now_ns < pending.wake_at { return false }
		pending.phase = .throttle
		pending.wake_at = host.now_ns
		if stamp := store.projects[i].last_refresh {
			if stamp.buffer_id == pending.throttle_entity && stamp.at + throttle_timeout_ns >= host.now_ns {
				pending.wake_at = stamp.at + throttle_timeout_ns
			}
		}
	}
	if pending.phase == .throttle {
		if host.now_ns < pending.wake_at { return false }
		cancelled := remove_u64(mut store.projects[i].cancelled_ids, pending.id)
		if cancelled || store.projects[i].last_refresh != pending.last_refresh_at_enqueue {
			pending.phase = .finished
			return true
		}
		store.projects[i].last_refresh = RefreshStamp{ buffer_id: pending.throttle_entity, at: host.now_ns }
		pending.phase = .requesting
		buffer := host.api.read_buffer(pending.buffer.entity_id) or {
			log_error(mut host, err.msg())
			pending.request = [RequestContinuation{ completed: true }]
			return complete_pending_request(mut store, project_id, mut pending, mut host)
		}
		request := request_prediction_internal(mut store, &project, &buffer, pending.position, pending.trigger, mut host) or {
			log_error(mut host, err.msg())
			pending.request = [RequestContinuation{ completed: true }]
			return complete_pending_request(mut store, project_id, mut pending, mut host)
		}
		pending.request = [request]
	}
	if pending.request.len == 0 { return false }
	if !poll_request_prediction(mut pending.request[0], &host.api) { return false }
	return complete_pending_request(mut store, project_id, mut pending, mut host)
}

fn complete_pending_request(mut store EditPredictionStore, project_id u64, mut pending PendingPrediction, mut host Host) !bool {
	if pending.request.len == 0 {
		pending.phase = .finished
		return true
	}
	request := pending.request.pop()
	if request.error_message.len > 0 { log_error(mut host, request.error_message.clone()) }
	if request.result.len > 0 {
		pending.completed = [RequestMetadata{ request_id: request.result[0].prediction.id.clone(), model_version: request.result[0].prediction.model_version.clone() }]
	}
	i := project_index(store, project_id) or {
		pending.phase = .finished
		return true
	}
	cancelled := remove_u64(mut store.projects[i].cancelled_ids, pending.id)
	if !cancelled && request.result.len > 0 {
		apply_prediction_result(mut store, project_id, pending.buffer.entity_id, &request.result[0], mut host)!
	}
	j := project_index(store, project_id) or {
		pending.phase = .finished
		return true
	}
	state := store.projects[j].clone()
	if k := pending_index(&state, pending.id) {
		mut remaining := state.pending_predictions.clone()
		remaining.delete(k)
		mut previous := []PendingPrediction{}
		for n in 0 .. k { previous << remaining[n].clone() }
		remaining.delete_many(0, k)
		store.projects[j].pending_predictions = remaining.clone()
		for earlier in previous {
			cancel_pending_prediction(mut store, project_id, earlier.clone())
		}
	}
	pending.phase = .finished
	notify(mut host, store)
	return true
}

fn apply_prediction_result(mut store EditPredictionStore, project_id u64, requested_by u64, result &PredictionResult, mut host Host) ! {
	if reason := result.reject_reason {
		reject_prediction(mut store, result.prediction.id.clone(), reason, false, result.prediction.model_version.clone(), result.e2e_latency, mut host)
		if reason in [.empty, .interpolated_empty] {
			push_rateable(mut store, result.prediction.clone())
		}
		return
	}
	next := CurrentPrediction{ requested_by: requested_by, prediction: result.prediction.clone(), e2e_latency: result.e2e_latency }
	i := project_index(store, project_id) or { return }
	if store.projects[i].current_prediction.len > 0 {
		current := store.projects[i].current_prediction[0].clone()
		buffer := host.api.read_buffer(next.prediction.buffer.entity_id)!
		if should_replace_prediction(&current, &next, &buffer.text, &host.api) {
			reject_current_prediction(mut store, .replaced, project_id, mut host)
		} else {
			reject_prediction(mut store, next.prediction.id.clone(), .current_preferred, false, next.prediction.model_version.clone(), next.e2e_latency, mut host)
			return
		}
	}
	j := project_index(store, project_id) or { return }
	store.projects[j].current_prediction = [next]
}

fn remove_u64(mut values []u64, value u64) bool {
	for i, item in values {
		if item == value {
			values.delete(i)
			return true
		}
	}
	return false
}

fn remove_string(mut values []string, value string) bool {
	for i, item in values {
		if item == value {
			values.delete(i)
			return true
		}
	}
	return false
}
