// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import sync.arc

pub fn completions(owner &arc.Arc[copilotclient.ClientCell], buffer &arc.Arc[copilotclient.Resource], position Anchor) !ClientTask {
	mut output := []ClientTask{}
	completions_to(owner, buffer, position, mut output)!
	return output.pop()
}

fn completions_to(owner &arc.Arc[copilotclient.ClientCell], buffer &arc.Arc[copilotclient.Resource], position Anchor, mut output []ClientTask) ! {
	register_buffer(owner, buffer)!
	server := lsp_owner(owner.get(), true) or {
		output << ClientTask{ shared: ready_task(err.msg()) }
		return
	}
	mut uri := ''
	{
		guard := owner.get().borrow_mut()
		index := registered_index(&guard.data.server[0].running[0].registered, buffer.get().id)
		if index < 0 {
			drop_owned(guard)
			drop_owned(server)
			output << ClientTask{ shared: ready_task('buffer not registered') }
			return
		}
		uri = guard.data.server[0].running[0].registered[index].uri.clone()
		drop_owned(guard)
	}
	pending := report_changes(owner, buffer)!
	snapshot := owner.get().host.snapshot(buffer.get())!
	settings := owner.get().host.settings_at_zero(&snapshot)
	global_settings := owner.get().host.settings()
	task := schedule(owner, JobData{ kind: .completions, resources: [server], buffers: [buffer.clone()], reports: [pending], position: position, uri: uri, tab_size: settings.tab_size, hard_tabs: settings.hard_tabs, timeout_ms: global_settings.request_timeout_ms, nes_enabled: global_settings.copilot.enable_next_edit_suggestions or { true } })!
	output << ClientTask{ shared: task }
}

fn append_predictions(completions &[]NativeCompletion, buffer &arc.Arc[copilotclient.Resource], snapshot &BufferSnapshot, source CompletionSource, host &Host, mut output []EditPrediction) {
	for completion in completions {
		start := host.clip_point_left(snapshot, completion.range.start)
		end := host.clip_point_left(snapshot, completion.range.end)
		output << EditPrediction{ buffer: buffer.clone(), range: AnchorRange{ start: host.anchor_before(snapshot, start), end: host.anchor_after(snapshot, end) }, text: completion.text.clone(), command: completion.command.clone(), snapshot: snapshot.clone(), source: source }
	}
}

fn map_predictions(completions &[]NativeCompletion, buffer &arc.Arc[copilotclient.Resource], snapshot &BufferSnapshot, source CompletionSource, host &Host) []EditPrediction {
	mut output := []EditPrediction{}
	append_predictions(completions, buffer, snapshot, source, host, mut output)
	return output
}

struct NativeRequests implements Owned {
	nes    []Resource
	inline []Resource
}

fn (job &Job) completions() !TaskResult {
	reported := job.data.get().reports[0].await_result(&job.host)!
	defer { drop_owned(reported) }
	return job.completions_from_report(&reported)!
}

fn (job &Job) completions_from_report(reported &TaskResult) !TaskResult {
	job.checkpoint()!
	if reported.snapshots.len == 0 { return error('buffer change report sender was dropped') }
	version := reported.snapshots[0].version
	snapshot := &reported.snapshots[0].snapshot
	position := job.host.point_for_anchor(snapshot, job.data.get().position)
	server := &job.data.get().resources[0]
	mut nes := []Resource{}
	mut inline := []Resource{}
	mut nes_done := !job.data.get().nes_enabled
	mut inline_done := false
	// Both requests are started before either result is polled. The loop always
	// polls NES first, exactly matching select_biased! when both are ready.
	if job.data.get().nes_enabled {
		if future := job.host.begin_request(server.get(), LspRequest{ kind: .next_edit_suggestions, uri: job.data.get().uri.clone(), version: version, position: position }, job.data.get().timeout_ms) {
			nes << future
		} else {
			nes_done = true
		}
	}
	if future := job.host.begin_request(server.get(), LspRequest{ kind: .inline_completions, uri: job.data.get().uri.clone(), version: version, position: position, automatic: true, tab_size: job.data.get().tab_size, insert_spaces: !job.data.get().hard_tabs }, job.data.get().timeout_ms) {
		inline << future
	} else {
		inline_done = true
	}
	requests := NativeRequests{ nes: nes, inline: inline }
	defer { drop_owned(requests) }
	for {
		job.checkpoint()!
		if !nes_done {
			if poll := job.host.poll_response(&requests.nes[0]) {
				job.checkpoint()!
				if poll.ready {
					nes_done = true
					if poll.error_message == '' && poll.response.completions.len > 0 {
						return TaskResult{ done: true, predictions: map_predictions(&poll.response.completions, &job.data.get().buffers[0], snapshot, .next_edit_suggestion, &job.host) }
					}
				}
			} else {
				nes_done = true
			}
		}
		if !inline_done {
			if poll := job.host.poll_response(&requests.inline[0]) {
				job.checkpoint()!
				if poll.ready {
					inline_done = true
					if poll.error_message == '' && poll.response.completions.len > 0 {
						return TaskResult{ done: true, predictions: map_predictions(&poll.response.completions, &job.data.get().buffers[0], snapshot, .inline_completion, &job.host) }
					}
				}
			} else {
				inline_done = true
			}
		}
		if nes_done && inline_done { break }
		job.host.wait_io()!
	}
	return TaskResult{ done: true }
}

pub fn accept_completion(owner &arc.Arc[copilotclient.ClientCell], completion &EditPrediction) !ClientTask {
	server := lsp_owner(owner.get(), true) or { return ClientTask{ shared: ready_task(err.msg()) } }
	if completion.command.len == 0 {
		drop_owned(server)
		return ClientTask{ shared: ready_task('') }
	}
	task := schedule(owner, JobData{ kind: .accept_completion, resources: [server], command: [completion.command[0].clone()], timeout_ms: owner.get().host.settings().request_timeout_ms })!
	return ClientTask{ shared: task }
}
