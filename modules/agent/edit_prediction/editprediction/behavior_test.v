// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

struct FixtureData {
mut:
	text          string
	prediction_id string
	provider_weak []WeakHandle
}

__global (
	fixture_data              FixtureData
	fixture_next_id           u64
	fixture_created           int
	fixture_released          int
	fixture_project_released  int
	fixture_task_pending      bool
	fixture_task_failed       bool
	fixture_provider_calls    int
	fixture_capture_calls     int
	fixture_context_calls     int
	fixture_collect           bool
	fixture_jump              bool
	fixture_open_source       bool
	fixture_live_license      bool
	fixture_version           u32
	fixture_patches           []text.PointEdit
	fixture_anchors           []text.AnchorRange
	fixture_requests          []HttpRequest
	fixture_http_status       int
	fixture_http_pending      bool
	fixture_http_retry        bool
	fixture_effects           []string
	fixture_prediction_reject ?RejectReason
	fixture_kvp               OptionalString
)

fn fixture_reset() {
	fixture_data.provider_weak.clear()
	fixture_requests.clear()
	fixture_effects.clear()
	fixture_patches.clear()
	fixture_anchors.clear()
	fixture_next_id = 100
	fixture_created = 0
	fixture_released = 0
	fixture_project_released = 0
	fixture_task_pending = false
	fixture_task_failed = false
	fixture_provider_calls = 0
	fixture_capture_calls = 0
	fixture_context_calls = 0
	fixture_collect = false
	fixture_jump = false
	fixture_open_source = false
	fixture_live_license = true
	fixture_data.text = 'abc\ndef\n'.clone()
	fixture_version = 1
	fixture_http_status = 200
	fixture_http_pending = false
	fixture_http_retry = false
	fixture_data.prediction_id = 'request'.clone()
	fixture_prediction_reject = none
	fixture_kvp = OptionalString{}
}

fn fixture_release(kind NativeKind, _ u64) {
	fixture_released++
	if kind == .project { fixture_project_released++ }
}

fn fixture_create(kind NativeKind, _ u64) !NativeHandle {
	fixture_next_id++
	fixture_created++
	return native_handle(fixture_next_id, kind, fixture_release)
}

fn fixture_subscribe(request SubscriptionRequest) !NativeHandle {
	defer { drop_owned(request) }
	return fixture_create(.subscription, 0)
}

fn fixture_effect(effect Effect) ! { fixture_effects << '${effect.kind}:${effect.text}' }

fn fixture_license(_ u64) !bool { return fixture_live_license }

fn fixture_kvp_read(_ string) !OptionalString { return fixture_kvp.clone() }

fn fixture_url(path string) !string { return 'https://fixture.invalid${path}' }

fn fixture_uuid() string { return '00000000-0000-4000-8000-000000000001' }

fn fixture_compress(bytes []u8, level int) !Bytes {
	assert level == 3
	return Bytes{ values: bytes.clone() }
}

fn fixture_auth(_ &NativeOwners, _ &NativeOwners, _ string) !AuthToken {
	return AuthToken{ value: 'token' }
}

fn fixture_http(request HttpRequest) !HttpTicket {
	fixture_requests << request.clone()
	return HttpTicket{ id: u64(fixture_requests.len), owners: NativeOwners{ values: [fixture_create(.task, 0)!] } }
}

fn fixture_poll_http(_ &HttpTicket) HttpReply {
	if fixture_http_pending { return HttpReply{} }
	if fixture_http_retry {
		fixture_http_retry = false
		return HttpReply{ status: .ready, retry_token: some_string('new-token') }
	}
	return HttpReply{ status: .ready, response: [HttpResponse{ status_code: fixture_http_status, body: '{}'.bytes() }] }
}

fn fixture_decode(kind ResponseKind, bytes []u8) !DecodedResponse {
	return DecodedResponse{ kind: kind, json: bytes.bytestr() }
}

fn fixture_usage(_ &[]Header) !Usage { return Usage{ amount: 12, limit: u64(50) } }

fn fixture_diff(old string, current string, old_row u32, new_row u32) string {
	if old == current { return '' }
	return '${old_row}:${new_row}:${old}>${current}'
}

fn fixture_interpolate(prediction &EditPrediction, _ &text.TextSnapshot) EditList {
	return EditList{ present: prediction.id != 'invalid', values: prediction.edits.clone() }
}

fn fixture_preview(prediction &EditPrediction, range text.AnchorRange) string {
	return text.text_slice(&prediction.preview_text, text.anchor_range_offsets(&prediction.preview_text, range))
}

fn fixture_errors(_ &text.TextSnapshot, _ text.AnchorRange) u64 { return 2 }

fn fixture_kept(_ string, _ string, _ string) KeptRate {
	return KeptRate{ kept: 3, kept_rate: 0.75, recall_rate: 0.5 }
}

fn fixture_prediction_diff(_ &EditPrediction) OptionalString { return some_string('diff') }

fn fixture_locality(_ &text.TextSnapshot, _ text.Anchor, _ u64) text.ByteRange {
	return text.ByteRange{ start: 0, end: 2 }
}

fn fixture_anchor_at(snapshot &text.TextSnapshot, offset u64, bias text.Bias) text.Anchor {
	return text.Anchor{ buffer_id: snapshot.buffer_id, offset: u32(offset), bias: bias, timestamp_value: 1 }
}

fn fixture_resolve(snapshot &text.TextSnapshot, anchor text.Anchor) u64 {
	if text.anchor_is_max(anchor) { return u64(snapshot.text.len) }
	return u64(anchor.offset)
}

fn fixture_compare(snapshot &text.TextSnapshot, a text.Anchor, b text.Anchor) int {
	av := fixture_resolve(snapshot, a)
	bv := fixture_resolve(snapshot, b)
	if av < bv { return -1 }
	if av > bv { return 1 }
	if a.bias == b.bias { return 0 }
	return if a.bias == .left { -1 } else { 1 }
}

fn fixture_valid(_ &text.TextSnapshot, _ text.Anchor) bool { return true }

fn fixture_edits(_ &text.TextSnapshot, _ &text.Version) text.PointPatch {
	return text.PointPatch{ edits: fixture_patches.clone() }
}

fn fixture_anchored(_ &text.TextSnapshot, _ &text.Version, _ text.AnchorRange) text.AnchorEdits {
	return text.AnchorEdits{ ranges: fixture_anchors.clone() }
}

fn fixture_snapshot(value string, version u32) text.TextSnapshot {
	return text.TextSnapshot{ id: u64(version), buffer_id: 7, text: value.clone(), native: true, version: text.Version{ values: [version] }, api: text.TextApi{ anchor_at: fixture_anchor_at, resolve: fixture_resolve, compare: fixture_compare, valid: fixture_valid, edits_since: fixture_edits, anchored_edits: fixture_anchored } }
}

fn fixture_buffer(id u64) !Buffer {
	return Buffer{ entity_id: id, text: fixture_snapshot(fixture_data.text.clone(), fixture_version), file: [File{ worktree_id: 1, relative_path: 'main.v', full_path: 'repo/main.v' }] }
}

fn fixture_project(id u64) !ProjectSnapshot {
	buffer := fixture_buffer(7)!
	return ProjectSnapshot{ entity_id: id, active_entry: u64(1), entries: [ProjectEntry{ id: 1, path: ProjectPath{ worktree_id: 1, path: 'main.v' } }], opened_buffers: [buffer], worktree_ids: [u64(1)] }
}

fn fixture_related(_ u64) !RelatedFiles { return RelatedFiles{} }

fn fixture_start_task(request TaskRequest) !TaskTicket {
	match request.kind {
		.prediction {
			fixture_provider_calls++
			fixture_collect = request.model_input[0].can_collect_data
			fixture_jump = request.model_input[0].allow_jump
			fixture_open_source = request.model_input[0].is_open_source
		}
		.editable_context { fixture_context_calls++ }
		.captured_context { fixture_capture_calls++ }
		else {}
	}
	handle := fixture_create(.task, 0)!
	if request.kind == .prediction { fixture_data.provider_weak = [downgrade_native(&handle)] }
	return TaskTicket{ id: handle.id, kind: request.kind, owners: retained(&handle) }
}

fn fixture_capture(request TaskRequest) !TaskTickets {
	return TaskTickets{ values: [fixture_start_task(request)!] }
}

fn fixture_prediction() EditPrediction {
	buffer := fixture_buffer(7) or { panic(err.msg()) }
	return EditPrediction{ id: fixture_data.prediction_id.clone(), buffer: buffer.clone(), snapshot: buffer.text.clone(), preview_text: buffer.text.clone(), edits: [Edit{ range: anchor_range_inside(&buffer.text, text.ByteRange{ start: 0, end: 1 }), text: 'a' }], model_version: some_string('zeta2:test'), inputs_json: '{}' }
}

fn fixture_poll_task(ticket &TaskTicket) TaskReply {
	if fixture_task_pending { return TaskReply{} }
	if fixture_task_failed { return TaskReply{ status: .failed, error_message: 'fixture failure' } }
	return match ticket.kind {
		.prediction {
			TaskReply{ status: .ready, prediction: [PredictionResult{ prediction: fixture_prediction(), reject_reason: fixture_prediction_reject, e2e_latency: Duration{ nanoseconds: 500_000_000 } }] }
		}
		.captured_context {
			TaskReply{ status: .ready, captured_context: [CapturedContext{ repository_url: some_string('repo') }] }
		}
		.git_history {
			TaskReply{
				status:        .ready
				git_file_sets: [
					GitChangedFileSets{ sets: [['first']] },
					GitChangedFileSets{ sets: [['last']] },
				]
			}
		}
		else { TaskReply{ status: .ready } }
	}
}

fn fixture_host() Host {
	return Host{ app_version: '1.0.0', user: UserState{ present: true, organization_id: some_string('org'), has_credentials: true }, settings: Settings{ data_collection: .enabled }, api: NativeApi{ create: fixture_create, subscribe: fixture_subscribe, read_buffer: fixture_buffer, read_project: fixture_project, related_files: fixture_related, license_open_source: fixture_license, start_task: fixture_start_task, capture_context: fixture_capture, poll_task: fixture_poll_task, interpolate: fixture_interpolate, unified_diff: fixture_diff, expand_locality: fixture_locality, preview_region: fixture_preview, tree_sitter_errors: fixture_errors, kept_rate: fixture_kept, effect: fixture_effect, kvp_read: fixture_kvp_read, build_url: fixture_url, uuid: fixture_uuid, compress: fixture_compress, authenticate: fixture_auth, start_http: fixture_http, poll_http: fixture_poll_http, decode_response: fixture_decode, parse_usage: fixture_usage, prediction_diff: fixture_prediction_diff } }
}

fn fixture_state(project_id u64) ProjectState {
	buffer := fixture_buffer(7) or { panic(err.msg()) }
	return ProjectState{ id: project_id, registered_buffers: [RegisteredBuffer{ entity_id: 7, snapshot: buffer.text.clone(), file: buffer.file.clone(), last_position: text.anchor_before(&buffer.text, 0) }], license_watchers: [LicenseWatcher{ worktree_id: 1 }], recently_opened_files: [RecentFile{ path: 'main.v' }], recently_viewed_files: [RecentFile{ path: 'main.v' }] }
}

fn test_recent_files_byte_offsets_and_duplicate_removal() {
	fixture_reset()
	mut files := []RecentFile{}
	push_recent_file(mut files, RecentFile{ path: 'a', cursor_position: u64(12) })
	push_recent_file(mut files, RecentFile{ path: 'b' })
	push_recent_file(mut files, RecentFile{ path: 'a' })
	assert files.len == 2 && (files[0].cursor_position or { 0 }) == u64(12)
	push_recent_file(mut files, RecentFile{ path: 'a', cursor_position: u64(17) })
	assert files.len == 2 && (files[0].cursor_position or { 0 }) == u64(17)
	for i in 0 .. 30 { push_recent_file(mut files, RecentFile{ path: i.str() }) }
	assert files.len == 20 && files[0].path == '29'
	fixture_data.text = 'é\nabc'.clone()
	buffer := fixture_buffer(7)!
	mut store := EditPredictionStore{ projects: [fixture_state(1)] }
	lookup := prediction_at(mut store, 1, &buffer, text.anchor_before(&buffer.text, 5))
	assert lookup.values.len == 0
	assert (store.projects[0].recently_opened_files[0].cursor_position or { 0 }) == u64(5)
	assert recent_file_json(&store.projects[0].recently_viewed_files[0]).contains('"cursor_position":5')
}

fn test_range_mapping_diff_limit_and_strict_overlap() {
	fixture_reset()
	old := fixture_snapshot('abcd', 1)
	current := fixture_snapshot('aXYZd', 2)
	fixture_patches = [text.PointEdit{ old: text.PointRange{ start: text.Point{ column: 1 }, end: text.Point{ column: 3 } }, new: text.PointRange{ start: text.Point{ column: 1 }, end: text.Point{ column: 4 } } }]
	range := text.AnchorRange{ start: text.anchor_before(&current, 2), end: text.anchor_before(&current, 3) }
	mapped := compute_old_range_for_new_range(&old, &current, range) or { panic('missing mapping') }
	assert mapped.start.column == 1 && mapped.end.column == 3
	api := fixture_host().api
	diff := compute_diff_between_snapshots_in_range(&old, &current, range, &api)
	assert diff.values[0].old_range == text.ByteRange{ start: 1, end: 3 }
	assert diff.values[0].new_range == text.ByteRange{ start: 2, end: 3 }
	touch := text.AnchorRange{ start: range.end, end: text.anchor_before(&current, 4) }
	assert !anchor_ranges_overlap(range, touch, &current)
	large := fixture_snapshot('x'.repeat(6145), 2)
	fixture_patches.clear()
	assert compute_diff_between_snapshots_in_range(&large, &large, text.AnchorRange{ start: text.anchor_before(&large, 0), end: text.anchor_before(&large, 6145) }, &api).values.len == 0
}

fn test_live_license_and_clear_history_preserves_metric_captures() {
	fixture_reset()
	mut host := fixture_host()
	buffer := fixture_buffer(7)!
	mut state := fixture_state(1)
	last := LastEvent{ sequence: 0, old_snapshot: buffer.text.clone(), new_snapshot: buffer.text.clone(), old_file: buffer.file.clone(), new_file: [File{ worktree_id: 1, relative_path: 'renamed.v', full_path: 'repo/renamed.v' }], total_edit_range: text.AnchorRange{ start: text.anchor_before(&buffer.text, 0), end: text.anchor_before(&buffer.text, 0) } }
	fixture_live_license = false
	first := finalize_last(&last, &state.license_watchers, &host.api)
	assert first.values.len == 1 && !event_snapshot(&first.values[0].event).in_open_source_repo
	fixture_live_license = true
	second := finalize_last(&last, &state.license_watchers, &host.api)
	assert event_snapshot(&second.values[0].event).in_open_source_repo
	context := share_task(fixture_start_task(TaskRequest{ kind: .captured_context })!)
	state.pending_captures << PendingPredictionCapture{ request_id: 'capture', sample: [CaptureSample{ context: clone_task(&context) }] }
	state.last_event = [last.clone()]
	project_clear_history(mut state)
	assert state.last_event.len == 0 && state.pending_captures.len == 1 && state.pending_captures[0].sample.len == 0
	_ = host
}

fn test_future_history_boundary_and_four_event_cap() {
	fixture_reset()
	host := fixture_host()
	context := share_task(fixture_start_task(TaskRequest{ kind: .captured_context })!)
	mut capture := PendingPredictionCapture{ sample: [CaptureSample{ context: clone_task(&context), prompt_history_boundary: [PromptHistoryBoundary{ first_event_sequence: 9 }] }] }
	last := LastEvent{ sequence: 9 }
	stored := StoredEvents{ values: [StoredEvent{ event: share_event(Event{ in_open_source_repo: true }) }] }
	for _ in 0 .. 6 {
		try_record_future_event(mut capture, &last, &stored, &[]LicenseWatcher{}, &host.api)
	}
	assert capture.sample[0].edit_events_before_quiescence == 6
	assert capture.sample[0].future_edit_history_events.len == 4
	capture.sample[0].prompt_history_boundary = [PromptHistoryBoundary{ first_event_sequence: 10 }]
	try_record_future_event(mut capture, &last, &stored, &[]LicenseWatcher{}, &host.api)
	assert capture.sample.len == 0
}

fn test_collection_policy_and_backoff() {
	fixture_reset()
	mut host := fixture_host()
	mut store := EditPredictionStore{ legacy_data_collection_enabled: true }
	host.user.staff = true
	host.user.organization_configuration_present = true
	host.user.feedback_enabled = false
	assert !is_data_collection_enabled(&store, &host)
	host.user.feedback_enabled = true
	host.settings.data_collection = .disabled
	assert is_data_collection_enabled(&store, &host)
	host.user.staff = false
	assert !is_data_collection_enabled(&store, &host)
	host.settings.data_collection = .default_choice
	assert is_data_collection_enabled(&store, &host)
	back_off_requests_after_timeout(mut store, mut host)
	assert request_backoff_active(mut store, request_timeout_backoff_ns - 1)
	assert !request_backoff_active(mut store, request_timeout_backoff_ns)
	assert store.request_backoff_until == none
	assert is_zed_industries_repo('git@github.com:zed-industries/zed')
	assert !is_zed_industries_repo('https://github.com/zed-industries/')
}

fn test_http_retry_identity_version_ordering_and_timeout() {
	fixture_reset()
	host := fixture_host()
	experiment := some_string('experiment')
	organization := some_string('org')
	mut task := send_v4_request('{"x":1}', &experiment, &NativeOwners{}, &NativeOwners{}, &organization, '1.0.0', .buffer_edit, .subtle, &host.api)!
	fixture_http_retry = true
	assert !poll_http_task(mut task, &host.api)
	assert fixture_requests.len == 2 && fixture_requests[0].body == fixture_requests[1].body
	assert fixture_requests[1].headers.last().value == 'Bearer new-token'
	assert poll_http_task(mut task, &host.api) && task.status == .ready
	for minimum in ['1.0.0+build', '1.0.1'] {
		response := HttpResponse{ status_code: 408, headers: [Header{ name: 'x-zed-minimum-required-version', value: minimum.clone() }], body_error: some_string('read failure') }
		process_api_response(&response, '1.0.0', .v3, &host.api) or {
			assert err is ApiError
			assert err.msg().contains('must update')
			continue
		}
		assert false
	}
	a := parse_semantic_version('1.0.0+build.90')!
	b := parse_semantic_version('1.0.0+build.090')!
	assert semantic_version_less(&a, &b)
	process_api_response(&HttpResponse{ status_code: 408, body: 'timeout'.bytes() }, '1.0.0', .v3, &host.api) or {
		assert err.msg() == 'Cloud request timed out'
		return
	}
	assert false
}

fn test_rejection_failed_suffix_organization_and_no_automatic_retry() {
	fixture_reset()
	mut host := fixture_host()
	mut worker := RejectionWorker{ app_version: '1.0.0' }
	for i in 0 .. 130 { worker.batch << Rejection{ request_id: i.str() } }
	worker.incoming << RejectionPayload{ organization_id: some_string('last-org'), rejection: Rejection{ request_id: 'trigger' } }
	fixture_http_status = 500
	handle_rejected_predictions(mut worker, mut host)
	assert fixture_requests.len == 1
	assert fixture_requests[0].organization_id == 'last-org'
	assert !fixture_requests[0].body.bytestr().contains('"request_id":"30"')
	assert fixture_requests[0].body.bytestr().contains('"request_id":"31"')
	handle_rejected_predictions(mut worker, mut host)
	assert worker.batch.len == 131 && fixture_requests.len == 1
	host.now_ns = 30_000_000_000
	handle_rejected_predictions(mut worker, mut host)
	assert fixture_requests.len == 1
	fixture_http_status = 200
	worker.incoming << RejectionPayload{ organization_id: some_string('new-org'), rejection: Rejection{ request_id: 'next' } }
	handle_rejected_predictions(mut worker, mut host)
	handle_rejected_predictions(mut worker, mut host)
	assert worker.batch.len == 32
}

fn test_settlement_ttl_precedes_quietness_and_privacy_wire() {
	fixture_reset()
	mut host := fixture_host()
	host.now_ns = settled_ttl_ns
	buffer := fixture_buffer(7)!
	anchors := anchor_range_inside(&buffer.text, text.ByteRange{ start: 0, end: 3 })
	mut state := fixture_state(1)
	state.pending_captures = [
		PendingPredictionCapture{ request_id: 'expired', buffer_id: 7, editable_range: anchors, enqueued_at: 0, last_edit_at: 0 },
		PendingPredictionCapture{ request_id: 'quiet', buffer_id: 7, editable_range: anchors, enqueued_at: 1, last_edit_at: 1, organization_id: some_string('org') },
	]
	mut store := EditPredictionStore{ projects: [state], settlement_worker: SettlementWorker{ next_wake: host.now_ns, app_version: '1.0.0' } }
	run_settled_predictions_worker(mut store, mut host)
	assert store.projects[0].pending_captures.len == 0
	assert store.settlement_worker.batches[0].groups[0].captures.len == 1
	poll_settled_batches(mut store.settlement_worker, mut host)
	assert fixture_requests.len == 1
	body := fixture_requests[0].body.bytestr()
	assert body.contains('"request_id":"quiet"') && !body.contains('settled_editable_region')
	assert body.contains('"example":null') && body.contains('"model_version":null') && body.contains('"edit_bytes_kept_rate":0.75')
	assert duration_millis_u64(Duration{ seconds: ~u64(0) }) == ~u64(0)
	assert duration_millis_decimal(Duration{ seconds: ~u64(0), nanoseconds: 999_000_000 }) == '18446744073709551615999'
}

fn test_request_policy_pending_capture_and_native_project_weakness() {
	fixture_reset()
	mut host := fixture_host()
	project := fixture_create(.project, 0)!
	buffer := fixture_buffer(7)!
	mut store := EditPredictionStore{}
	_ = get_or_init_project(mut store, &project, mut host)!
	assert native_owner_count(&project) == 1
	register_buffer(mut store, &buffer, &project, mut host)!
	host.user.has_credentials = false
	blocked := request_prediction(mut store, &project, &buffer, text.anchor_before(&buffer.text, 0), .explicit, mut host)!
	assert blocked.completed && fixture_provider_calls == 0
	host.user.has_credentials = true
	host.feature_jumps = true
	fixture_task_pending = true
	mut request := request_prediction(mut store, &project, &buffer, text.anchor_before(&buffer.text, 0), .explicit, mut host)!
	assert fixture_provider_calls == 1 && fixture_collect && fixture_jump && fixture_open_source
	assert fixture_context_calls == 2 && fixture_capture_calls == 1
	assert !poll_request_prediction(mut request, &host.api)
	fixture_task_pending = false
	assert poll_request_prediction(mut request, &host.api) && request.result.len == 1
	fixture_live_license = false
	mut unlicensed := request_prediction(mut store, &project, &buffer, text.anchor_before(&buffer.text, 0), .explicit, mut host)!
	assert !fixture_collect && !fixture_open_source
	_ = poll_request_prediction(mut unlicensed, &host.api)
}

fn test_queue_overflow_replaces_newest_and_duplicate_throttle() {
	fixture_reset()
	mut host := fixture_host()
	project := fixture_create(.project, 0)!
	buffer := fixture_buffer(7)!
	mut store := EditPredictionStore{ projects: [fixture_state(project.id)] }
	for _ in 0 .. 3 {
		queue_prediction_refresh(mut store, &project, &buffer, 7, text.anchor_before(&buffer.text, 0), 0, .explicit, mut host)!
	}
	assert store.projects[0].pending_predictions[0].id == 0 && store.projects[0].pending_predictions[1].id == 2
	assert store.detached_predictions.len == 1 && store.projects[0].cancelled_ids == [u64(1)]
	fixture_task_pending = true
	poll_prediction_refreshes(mut store, mut host)!
	assert fixture_provider_calls == 1
	host.now_ns = throttle_timeout_ns
	poll_prediction_refreshes(mut store, mut host)!
	assert fixture_provider_calls == 1
	fixture_task_pending = false
	poll_prediction_refreshes(mut store, mut host)!
	assert store.projects[0].current_prediction.len == 1
	assert store.projects[0].current_prediction[0].prediction.id == 'request'
}

fn test_rating_display_and_empty_prediction_rules() {
	fixture_reset()
	mut host := fixture_host()
	prediction := fixture_prediction()
	mut store := EditPredictionStore{ projects: [ProjectState{ id: 1, current_prediction: [CurrentPrediction{ prediction: prediction.clone() }] }] }
	did_show_current_prediction(mut store, 1, .jump)
	assert store.rateable_predictions.len == 0
	did_show_current_prediction(mut store, 1, .inline_completion)
	did_show_current_prediction(mut store, 1, .jump)
	assert store.rateable_predictions.len == 1 && (store.projects[0].current_prediction[0].shown_with or { ShownWith.other }) == ShownWith.inline_completion
	host.user.organization_id = OptionalString{}
	rate_prediction(mut store, &prediction, .negative, OptionalString{}, 'feedback', mut host)
	assert is_prediction_rated(&store, 'request')
	poll_feedback_tasks(mut store, mut host)
	assert store.feedback_tasks.len == 0 && fixture_effects.last().contains('no organization selected')
}

fn test_report_changes_capture_precedes_locality_and_touch_does_not_reset_quietness() {
	fixture_reset()
	mut host := fixture_host()
	host.now_ns = 100
	project := fixture_create(.project, 0)!
	old := fixture_buffer(7)!
	mut state := fixture_state(project.id)
	state.registered_buffers[0].last_position = none
	state.pending_captures = [PendingPredictionCapture{ buffer_id: 7, editable_range: text.AnchorRange{ start: text.anchor_before(&old.text, 0), end: text.anchor_before(&old.text, 2) }, last_edit_at: 5 }]
	mut store := EditPredictionStore{ projects: [state] }
	fixture_version = 2
	current := fixture_buffer(7)!
	fixture_anchors = [text.AnchorRange{ start: text.anchor_before(&current.text, 2), end: text.anchor_before(&current.text, 3) }]
	report_changes_for_buffer(mut store, &current, &project, false, false, mut host)!
	assert store.projects[0].pending_captures[0].last_edit_at == 5
	fixture_version = 3
	latest := fixture_buffer(7)!
	fixture_anchors = [text.AnchorRange{ start: text.anchor_before(&latest.text, 0), end: text.anchor_before(&latest.text, 1) }]
	report_changes_for_buffer(mut store, &latest, &project, false, false, mut host)!
	assert store.projects[0].pending_captures[0].last_edit_at == 100
	assert store.projects[0].last_event.len == 0
	assert store.projects[0].registered_buffers[0].snapshot.version.values == [u32(3)]
}

fn test_single_edit_replacement_and_jump_priority() {
	fixture_reset()
	buffer := fixture_buffer(7)!
	api := fixture_host().api
	range := anchor_range_inside(&buffer.text, text.ByteRange{ start: 0, end: 1 })
	old := CurrentPrediction{ requested_by: 7, prediction: EditPrediction{ id: 'old', buffer: buffer.clone(), snapshot: buffer.text.clone(), edits: [Edit{ range: range, text: 'foo' }] } }
	longer := CurrentPrediction{ requested_by: 7, prediction: EditPrediction{ id: 'new', buffer: buffer.clone(), snapshot: buffer.text.clone(), edits: [Edit{ range: range, text: 'foobar' }] } }
	shorter := CurrentPrediction{ requested_by: 7, prediction: EditPrediction{ id: 'short', buffer: buffer.clone(), snapshot: buffer.text.clone(), edits: [Edit{ range: range, text: 'fo' }] } }
	assert should_replace_prediction(&old, &longer, &buffer.text, &api)
	assert !should_replace_prediction(&old, &shorter, &buffer.text, &api)
	mut store := EditPredictionStore{ projects: [ProjectState{ id: 1, current_prediction: [longer.clone()] }] }
	result := prediction_at(mut store, 1, &buffer, none)
	assert result.values[0].kind == .local
}

fn test_settled_context_pending_failure_omits_sample_and_32_item_chunks() {
	fixture_reset()
	mut host := fixture_host()
	context := share_task(fixture_start_task(TaskRequest{ kind: .captured_context })!)
	mut captures := []ReadyCapture{}
	for i in 0 .. 33 {
		captures << ReadyCapture{ capture: PendingPredictionCapture{ request_id: i.str(), can_collect_data: true, sample: [CaptureSample{ context: clone_task(&context), editable_path: 'main.v' }] }, settled_text: 'abc' }
	}
	mut batch := send_settled_batches([SettlementGroup{ organization_id: some_string('org'), captures: captures.clone() }], &NativeOwners{}, &NativeOwners{}, '1.0.0', &host.api)!
	fixture_task_pending = true
	assert !poll_settled_batch(mut batch, mut host) && fixture_requests.len == 0
	fixture_task_pending = false
	fixture_task_failed = true
	assert !poll_settled_batch(mut batch, mut host) && fixture_requests.len == 1
	assert fixture_requests[0].body.bytestr().count('"request_id"') == 32
	assert !fixture_requests[0].body.bytestr().contains('sample_data')
	assert !poll_settled_batch(mut batch, mut host) && fixture_requests.len == 2
	assert fixture_requests[1].body.bytestr().count('"request_id"') == 1
	assert poll_settled_batch(mut batch, mut host)
}

fn fixture_weak_project_scope(mut host Host) !WeakHandle {
	project := fixture_create(.project, 0)!
	weak := downgrade_native(&project)
	mut store := EditPredictionStore{}
	_ = get_or_init_project(mut store, &project, mut host)!
	assert native_owner_count(&project) == 1
	return weak
}

fn fixture_native_lifecycle_scope(mut host Host) ! {
	owner := fixture_create(.buffer_diff, 0)!
	context := new_file_context(1)
	set_file_context(&context, StoredFileContext{ uncommitted_diff: retained(&owner) })
	weak_context := downgrade_file_context(&context)
	retained_context := upgrade_file_context(&weak_context, 1)
	assert retained_context.values.len == 1
	snapshot := file_context_snapshot(&context)
	assert native_owner_count(&owner) == 3
	assert snapshot.uncommitted_diff.values[0].id == owner.id
	ticket := fixture_start_task(TaskRequest{ kind: .captured_context })!
	task := share_task(ticket)
	copy := clone_task(&task)
	fixture_task_pending = true
	pending := task_snapshot(&copy, &host.api)
	assert pending.status == .pending
	fixture_task_pending = false
	completed := task_snapshot(&task, &host.api)
	assert completed.status == .ready
}

fn test_native_arc_weak_shared_state_and_task_release_exactly_once() {
	fixture_reset()
	mut host := fixture_host()
	weak := fixture_weak_project_scope(mut host)!
	assert !native_alive(&weak) && fixture_project_released == 1
	host.detached_subscriptions.values.clear()
	assert fixture_created == fixture_released
	fixture_native_lifecycle_scope(mut host)!
	assert fixture_created == fixture_released
}

fn test_experiment_legacy_upsell_and_notice_decisions() {
	fixture_reset()
	mut host := fixture_host()
	fixture_kvp = some_string('false')
	assert !load_legacy_data_collection_enabled(mut host)
	assert is_upsell_dismissed(mut host)
	mut store := EditPredictionStore{
		rateable_predictions: [
			EditPrediction{ model_version: some_string('other') },
			EditPrediction{ model_version: some_string('zeta2:later') },
		]
	}
	assert !active_experiment(&store).present
	set_preferred_experiment(mut store, some_string('preferred'))
	assert active_experiment(&store).value == 'preferred'
	host.user.excluded_from_plan = true
	host.user.usage = [Usage{ amount: 1 }]
	show_free_plan_edit_predictions_ended_notice_once(mut host)
	show_free_plan_edit_predictions_ended_notice_once(mut host)
	mut notices := 0
	for effect in fixture_effects { if effect.starts_with('show_notice:') { notices++ } }
	assert notices == 1 && host.free_notice_dismissed
	assert zed_edit_predictions_off_for_plan(&host.user, &host.settings)
	host.settings.provider_explicit = true
	assert !zed_edit_predictions_off_for_plan(&host.user, &host.settings)
}

fn test_cancelled_in_flight_request_survives_store_release_until_completion() {
	fixture_reset()
	mut host := fixture_host()
	project := fixture_create(.project, 0)!
	buffer := fixture_buffer(7)!
	mut store := EditPredictionStore{ projects: [fixture_state(project.id)] }
	fixture_task_pending = true
	queue_prediction_refresh(mut store, &project, &buffer, 7, text.anchor_before(&buffer.text, 0), 0, .explicit, mut host)!
	poll_prediction_refreshes(mut store, mut host)!
	assert fixture_provider_calls == 1
	provider := fixture_data.provider_weak[0].clone()
	pending := store.projects[0].pending_predictions.pop()
	cancel_pending_prediction(mut store, project.id, pending)
	mut work := detach_store_background(mut store)
	drop_owned(store)
	assert native_alive(&provider)
	assert !poll_detached_work(mut work, mut host)
	assert native_alive(&provider)
	fixture_task_pending = false
	assert poll_detached_work(mut work, mut host)
	assert !native_alive(&provider)
	assert work.rejections.batch.len == 0 && work.rejections.incoming.len == 0
}

fn test_history_merge_and_pause_split_preserve_versions_sources_and_paths() {
	fixture_reset()
	host := fixture_host()
	base := fixture_snapshot('a\n'.repeat(20), 1)
	middle := fixture_snapshot('b\n'.repeat(20), 2)
	end := fixture_snapshot('c\n'.repeat(20), 3)
	latest := fixture_snapshot('d\n'.repeat(20), 4)
	first_range := text.AnchorRange{ start: text.anchor_before(&latest, 0), end: text.anchor_before(&latest, 1) }
	second_range := text.AnchorRange{ start: text.anchor_before(&latest, 4), end: text.anchor_before(&latest, 5) }
	last_range := text.AnchorRange{ start: text.anchor_before(&latest, 28), end: text.anchor_before(&latest, 29) }
	first := StoredEvent{ old_snapshot: base.clone(), new_snapshot_version: middle.version.clone(), total_edit_range: first_range, event: share_event(Event{ path: 'first', old_path: 'old', predicted: true, in_open_source_repo: true }) }
	second := StoredEvent{ old_snapshot: middle.clone(), new_snapshot_version: end.version.clone(), total_edit_range: second_range, event: share_event(Event{ path: 'later', predicted: false }) }
	assert stored_event_can_merge(&first, &second, &latest, last_range)
	assert !stored_event_can_merge(&first, &second, &latest, second_range)
	fixture_patches = [text.PointEdit{ old: text.PointRange{ end: text.Point{ column: 1 } }, new: text.PointRange{ end: text.Point{ column: 1 } } }]
	mut events := [first.clone(), second.clone()]
	merge_trailing_events_if_needed(mut events, &end, &latest, last_range, &host.api)
	assert events.len == 1 && events[0].old_snapshot.version.values == [u32(1)] && events[0].new_snapshot_version.values == [u32(3)]
	payload := event_snapshot(&events[0].event)
	assert payload.path == 'first' && payload.old_path == 'old' && !payload.predicted && payload.in_open_source_repo
	last := LastEvent{ sequence: 7, old_snapshot: base.clone(), new_snapshot: end.clone(), total_edit_range: first_range, latest_edit_range: first_range, after_pause_snapshot: [middle.clone()], total_edit_range_at_last_pause: first_range }
	parts := split_by_pause(&last)
	assert parts.values.len == 2 && parts.values[0].new_snapshot.version.values == [u32(2)] && parts.values[1].old_snapshot.version.values == [u32(2)]
	assert parts.values[0].after_pause_snapshot.len == 0 && parts.values[1].after_pause_snapshot.len == 0
}

fn fixture_global_store_scope(mut host Host) ! {
	client := fixture_create(.client, 0)!
	user := fixture_create(.user_store, 0)!
	mut globals := Globals{}
	first := global(mut globals, &client, &user, mut host)!
	second := global(mut globals, &client, &user, mut host)!
	assert first.owner.strong_count() == 3 && second.owner.strong_count() == 3
	assert native_owner_count(&client) == 4
}

fn test_lazy_global_store_constructor_and_final_native_release() {
	fixture_reset()
	mut host := fixture_host()
	fixture_global_store_scope(mut host)!
	assert fixture_created == fixture_released
}
