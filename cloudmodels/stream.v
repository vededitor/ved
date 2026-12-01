// SPDX-License-Identifier: GPL-3.0-or-later
module cloudmodels

import sync.arc

pub fn response_lines(response HttpResponse, includes_status_messages bool, codec ResponseCodec) ResponseLines {
	return ResponseLines{ response: response, includes_status_messages: includes_status_messages, codec: codec }
}

pub fn (mut lines ResponseLines) poll() RawPoll {
	if lines.done { return RawPoll{ kind: .done } }
	core := lines.response.body.host.core.get()
	line := core.api.poll_line(core.id, lines.response.body.id) or {
		lines.done = true
		return RawPoll{ kind: .item, failed: true, error: ResponseStreamError{ kind: .read, detail: err.msg() } }
	}
	if line.kind == .pending { return RawPoll{ kind: .pending } }
	if line.kind == .done {
		lines.done = true
		return RawPoll{ kind: .done }
	}
	// Native read_line supplies one complete line, including a possible newline.
	// A malformed line terminates try_unfold, just as a read error does.
	event := core.api.decode_event(core.id, &line.line, lines.includes_status_messages, lines.codec) or {
		lines.done = true
		return RawPoll{ kind: .item, failed: true, error: ResponseStreamError{ kind: .deserialize, detail: err.msg() } }
	}
	return RawPoll{ kind: .item, event: event }
}

pub fn map_cloud_completion_events(lines ResponseLines, provider string, host Host, mapper_id u64, permit_id u64, background bool, limiters LimiterSet) CompletionStream {
	shared data := StreamState{ lines: lines }
	return CompletionStream{
		core: arc.new(StreamCore{
			data:       data
			provider:   provider
			host:       host
			mapper_id:  mapper_id
			permit_id:  permit_id
			background: background
			limiters:   limiters
		})
	}
}

pub fn (stream &CompletionStream) runs_in_background() bool { return stream.core.get().background }

pub fn (stream &CompletionStream) poll() CompletionPoll {
	core := stream.core.get()
	lock core.data {
		return poll_state(core, mut core.data)
	}
}

fn poll_state(owner &StreamCore, mut state StreamState) CompletionPoll {
	for {
		// Drain all output from one provider event before polling the next event.
		if state.pending.len > 0 {
			return CompletionPoll{ kind: .item, item: state.pending.pop_left() }
		}
		if state.done { return CompletionPoll{ kind: .done } }
		raw := state.lines.poll()
		if raw.kind == .pending { return CompletionPoll{ kind: .pending } }
		if raw.kind == .done {
			state.done = true
			if !state.saw_stream_ended {
				return CompletionPoll{ kind: .item, item: CompletionItem{ failed: true, error: stream_ended_error(&owner.provider) } }
			}
			continue
		}
		if raw.failed {
			failure := raw.error.clone().into_completion_error(owner.provider.clone())
			state.pending << CompletionItem{ failed: true, error: failure }
			continue
		}
		core := owner.host.core.get()
		if raw.event.kind == .event {
			mut items := core.api.map_event(core.id, owner.mapper_id, &raw.event.payload_json)
			for items.len > 0 { state.pending << items.pop_left() }
			continue
		}
		status := &raw.event.status
		match status.kind {
			.stream_ended { state.saw_stream_ended = true }
			.failed {
				failure := core.api.cloud_failure(core.id, &owner.provider, &status.code, &status.message, status.retry_after)
				state.pending << CompletionItem{ failed: true, error: failure }
			}
			.queued {
				state.pending << CompletionItem{ event: CompletionEvent{ kind: .queued, position: status.position } }
			}
			.started { state.pending << CompletionItem{ event: CompletionEvent{ kind: .started } } }
			.keep_alive, .unknown {}
		}
	}
	return CompletionPoll{ kind: .done }
}

pub fn (stream &CompletionStream) next() CompletionPoll {
	for {
		poll := stream.poll()
		if poll.kind != .pending { return poll.clone() }
		owner := stream.core.get()
		core := owner.host.core.get()
		mut body_id := u64(0)
		rlock owner.data {
			body_id = owner.data.lines.response.body.id
		}
		core.api.wait_ready(core.id, body_id) or {
			lock owner.data {
				owner.data.lines.done = true
			}
			return CompletionPoll{
				kind: .item
				item: CompletionItem{
					failed: true
					error:  CompletionError{ kind: .api_read_response, provider: owner.provider.clone(), detail: err.msg() }
				}
			}
		}
	}
	return CompletionPoll{ kind: .done }
}

@[markused]
pub fn (mut stream CompletionStream) drop() {
	stream.core.drop()
}

@[markused]
fn (mut owner StreamCore) drop() {
	core := owner.host.core.get()
	core.api.close_mapper(core.id, owner.mapper_id)
	core.api.release_limit(core.id, owner.limiters.core.get().id, owner.permit_id)
	lock owner.data {
		owner.data.lines.response.body.drop()
	}
	owner.limiters.drop()
	owner.host.drop()
}

fn wait_raw(mut lines ResponseLines) !RawPoll {
	for {
		poll := lines.poll()
		if poll.kind != .pending { return poll.clone() }
		core := lines.response.body.host.core.get()
		core.api.wait_ready(core.id, lines.response.body.id) or {
			lines.done = true
			return RawPoll{ kind: .item, failed: true, error: ResponseStreamError{ kind: .read, detail: err.msg() } }
		}
	}
	return RawPoll{ kind: .done }
}
