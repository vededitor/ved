// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

pub fn enqueue_settled_prediction(mut store EditPredictionStore, request_id string, project &NativeHandle, buffer &Buffer, editable_range text.ByteRange, prediction &EditPrediction, context_tasks []SharedTask, boundaries []PromptHistoryBoundary, model_version OptionalString, latency Duration, mut host Host) ! {
	assert context_tasks.len <= 1 && boundaries.len <= 1
	open_source := is_file_open_source(store, project.id, &buffer.file, &host.api)
	can_collect := !host.test_build && open_source && is_data_collection_enabled(store, &host) && store.model.kind == .zeta
	i := get_or_init_project(mut store, project, mut host)!
	state := store.projects[i].clone()
	if registered_index(&state, buffer.entity_id) == none { return }
	before := text.text_slice(&buffer.text, editable_range)
	anchors := anchor_range_inside(&buffer.text, editable_range)
	predicted := host.api.preview_region(prediction, anchors)
	errors_before := host.api.tree_sitter_errors(&buffer.text, anchors)
	errors_after := host.api.tree_sitter_errors(&prediction.preview_text, anchors)
	mut samples := []CaptureSample{}
	if can_collect && context_tasks.len > 0 && buffer.file.len > 0 {
		samples << CaptureSample{ context: clone_task(&context_tasks[0]), editable_path: buffer.file[0].relative_path.clone(), editable_offset_range: editable_range, prompt_history_boundary: boundaries.clone() }
	}
	store.projects[i].pending_captures << PendingPredictionCapture{ request_id: request_id.clone(), buffer_id: buffer.entity_id, editable_range: anchors, before_text: before, predicted_text: predicted, ts_error_count_before: errors_before, ts_error_count_after: errors_after, organization_id: host.user.organization_id.clone(), can_collect_data: can_collect, is_in_open_source_repo: open_source, sample: samples, model_version: model_version.clone(), enqueued_at: host.now_ns, last_edit_at: host.now_ns, e2e_latency: latency }
	if !store.settlement_worker.closed { store.settlement_worker.incoming << host.now_ns }
}

pub fn run_settled_predictions_worker(mut store EditPredictionStore, mut host Host) {
	if store.settlement_worker.finished { return }
	if store.settlement_worker.next_wake == none {
		if store.settlement_worker.incoming.len == 0 {
			if store.settlement_worker.closed { store.settlement_worker.finished = true }
			return
		}
		store.settlement_worker.next_wake = store.settlement_worker.incoming[0] + settled_quiescence_ns
		store.settlement_worker.incoming.clear()
		return
	}
	wake := store.settlement_worker.next_wake or { return }
	if host.now_ns < wake { return }
	store.settlement_worker.next_wake = none
	if !settlement_store_alive(&store.settlement_worker) {
		store.settlement_worker.finished = true
		return
	}

	mut oldest := ?u64(none)
	mut ready := []ReadyCapture{}
	for mut project in store.projects {
		last := project.last_event.clone()
		watchers := project.license_watchers.clone()
		mut finalized := StoredEvents{}
		if last.len > 0 { finalized = finalize_last(&last[0], &watchers, &host.api) }
		mut i := 0
		for i < project.pending_captures.len {
			mut capture := project.pending_captures[i].clone()
			if duration_since(host.now_ns, capture.enqueued_at) >= settled_ttl_ns {
				project.pending_captures.delete(i)
				continue
			}
			if duration_since(host.now_ns, capture.last_edit_at) >= settled_quiescence_ns {
				append_prepared_capture(mut ready, prepare_settled_capture(project, capture.clone(), &last, &finalized, &watchers, &host.api))
				project.pending_captures.delete(i)
				continue
			}
			if old := oldest {
				if capture.last_edit_at < old { oldest = capture.last_edit_at }
			} else {
				oldest = capture.last_edit_at
			}
			i++
		}
	}
	mut groups := []SettlementGroup{}
	for item in ready {
		mut index := -1
		for i, group in groups {
			if optional_string_equal(&group.organization_id, &item.capture.organization_id) {
				index = i
				break
			}
		}
		if index < 0 {
			groups << SettlementGroup{ organization_id: item.capture.organization_id.clone(), captures: [item.clone()] }
		} else {
			groups[index].captures << item.clone()
		}
	}
	batch := send_settled_batches(groups, &store.settlement_worker.client, &store.settlement_worker.token, store.settlement_worker.app_version.clone(), &host.api) or {
		log_error(mut host, err.msg())
		if time := oldest { store.settlement_worker.next_wake = time + settled_quiescence_ns }
		return
	}
	store.settlement_worker.batches << batch
	if time := oldest { store.settlement_worker.next_wake = time + settled_quiescence_ns }
}

pub fn send_settled_batches(groups []SettlementGroup, client &NativeOwners, token &NativeOwners, app_version string, api &NativeApi) !SettlementBatchTask {
	url := api.build_url('/predict_edits/settled') or { return error('failed to build edit predictions settled url: ${err.msg()}') }
	return SettlementBatchTask{ groups: groups.clone(), url: url, client: client.clone(), token: token.clone(), app_version: app_version.clone() }
}

pub fn poll_settled_batches(mut worker SettlementWorker, mut host Host) {
	mut tasks := worker.batches.clone()
	worker.batches.clear()
	for mut task in tasks {
		if !poll_settled_batch(mut task, mut host) { worker.batches << task.clone() }
	}
}

pub fn poll_settled_batch(mut batch SettlementBatchTask, mut host Host) bool {
	if batch.finished { return true }
	if batch.http.len > 0 {
		if !poll_http_task(mut batch.http[0], &host.api) { return false }
		response := batch.http.pop()
		if response.status == .failed {
			log_error(mut host, 'failed to submit edit predictions settled: ${response.error_message}')
		}
		batch.chunk_index += batch.item_index
		batch.item_index = 0
		batch.records.clear()
	}
	for batch.group_index < batch.groups.len {
		group := batch.groups[batch.group_index].clone()
		if batch.chunk_index >= group.captures.len {
			batch.group_index++
			batch.chunk_index = 0
			batch.item_index = 0
			continue
		}
		end := if batch.chunk_index + 32 < group.captures.len {
			batch.chunk_index + 32
		} else {
			group.captures.len
		}
		for batch.chunk_index + batch.item_index < end {
			item := group.captures[batch.chunk_index + batch.item_index].clone()
			if batch.current_metric.len == 0 {
				batch.current_metric = [host.api.kept_rate(item.capture.before_text, item.capture.predicted_text, item.settled_text)]
			}
			mut samples := []SettlementSample{}
			if item.capture.can_collect_data && item.capture.sample.len > 0 {
				sample := item.capture.sample[0].clone()
				context := task_snapshot(&sample.context, &host.api)
				if context.status == .pending { return false }
				if context.status == .ready && context.captured_context.len > 0 {
					samples << SettlementSample{ context: context.captured_context[0].clone(), editable_path: sample.editable_path.clone(), editable_offset_range: sample.editable_offset_range, next_edit_cursor_offset: sample.next_edit_cursor_offset, future_edit_history_events: sample.future_edit_history_events.clone(), navigation_history: sample.navigation_history.clone(), edit_events_before_quiescence: sample.edit_events_before_quiescence }
				}
			}
			batch.records << SettledPrediction{
				request_id:              item.capture.request_id.clone()
				settled_editable_region: if item.capture.can_collect_data {
					some_string(item.settled_text.clone())
				} else {
					OptionalString{}
				}
				ts_error_count_before:   item.capture.ts_error_count_before
				ts_error_count_after:    item.capture.ts_error_count_after
				can_collect_data:        item.capture.can_collect_data
				is_in_open_source_repo:  item.capture.is_in_open_source_repo
				sample:                  samples
				kept:                    batch.current_metric[0]
				model_version:           item.capture.model_version.clone()
				e2e_latency_ms:          duration_millis_u64(item.capture.e2e_latency)
			}
			batch.current_metric.clear()
			batch.item_index++
		}
		if batch.records.len == 0 {
			batch.group_index++
			batch.chunk_index = 0
			continue
		}
		records := batch.records.clone()
		compressed := host.api.compress(settled_batch_json(&records).bytes(), 3) or {
			log_error(mut host, 'failed to submit edit predictions settled: ${err.msg()}')
			advance_settled_chunk(mut batch)
			continue
		}
		request := HttpRequest{ url: batch.url.clone(), headers: [Header{ name: 'Content-Encoding', value: 'zstd' }], body: compressed.values.clone() }
		task := send_api_request(request, &batch.client, &batch.token, &group.organization_id, batch.app_version.clone(), .settled, &host.api) or {
			log_error(mut host, 'failed to submit edit predictions settled: ${err.msg()}')
			advance_settled_chunk(mut batch)
			continue
		}
		batch.http = [task]
		return false
	}
	batch.finished = true
	return true
}

fn advance_settled_chunk(mut batch SettlementBatchTask) {
	batch.chunk_index += batch.item_index
	batch.item_index = 0
	batch.records.clear()
}

fn optional_string_equal(a &OptionalString, b &OptionalString) bool {
	return a.present == b.present && (!a.present || a.value == b.value)
}

struct ReadyCaptures implements Owned {
	values []ReadyCapture
}

fn settlement_store_alive(worker &SettlementWorker) bool {
	if worker.store.len == 0 { return true }
	return native_alive(&worker.store[0])
}

fn prepare_settled_capture(project &ProjectState, incoming PendingPredictionCapture, last &[]LastEvent, finalized &StoredEvents, watchers &[]LicenseWatcher, api &NativeApi) ReadyCaptures {
	j := registered_index(project, incoming.buffer_id) or { return ReadyCaptures{} }
	snapshot := project.registered_buffers[j].snapshot.clone()
	range := text.anchor_range_offsets(&snapshot, incoming.editable_range)
	if range.end - range.start > settled_max_editable_region_bytes { return ReadyCaptures{} }
	settled := text.text_slice(&snapshot, range)
	mut capture := incoming.clone()
	if last.len > 0 {
		try_record_future_event(mut capture, last[0], finalized, watchers, api)
	} else if capture.sample.len > 0 && capture.sample[0].prompt_history_boundary.len > 0 && capture.sample[0].prompt_history_boundary[0].first_event_sequence != project.next_event_sequence {
		capture.sample.clear()
	}
	return ReadyCaptures{ values: [ReadyCapture{ capture: capture.clone(), settled_text: settled }] }
}

fn append_prepared_capture(mut ready []ReadyCapture, prepared ReadyCaptures) {
	ready << prepared.values.clone()
}
