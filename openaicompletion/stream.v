// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

pub enum PollState {
	pending
	ready
	done
}

pub struct SourcePoll implements IClone {
pub:
	state       PollState
	event       ?ResponseStreamEvent
	error_value ?CompletionError
}

// Host equivalent of an owned BoxStream<'static, Result<ResponsesStreamEvent,E>>.
// It must own captured resources and return Pending until a native item arrives.
pub interface ResponseEventSource {
mut:
	poll() SourcePoll
	cancel()
}

pub struct MissingResponseEventSource {
mut:
	ended bool
}

pub fn (mut source MissingResponseEventSource) poll() SourcePoll {
	return missing_response_event_source_poll(mut source)
}

fn missing_response_event_source_poll(mut source MissingResponseEventSource) SourcePoll {
	if source.ended { return SourcePoll{ state: .done } }
	source.ended = true
	return SourcePoll{ state: .ready, error_value: CompletionError{ message: 'Missing native Responses event stream adapter' } }
}

pub fn (mut source MissingResponseEventSource) cancel() {
	missing_response_event_source_cancel(mut source)
}

fn missing_response_event_source_cancel(mut source MissingResponseEventSource) {
	source.ended = true
}

pub struct CompletionPoll implements IClone {
pub:
	state  PollState
	result ?CompletionResult
}

// Source and mapper move into this stream. No borrowed closure escapes and the
// stream cannot be copied. Dropping it cancels its retained source exactly once.
struct MappedResponseState implements Owned {
mut:
	mapper OpenAiResponseEventMapper
	source ResponseEventSource
	queued []CompletionResult
}

pub struct MappedResponseStream implements Owned, Drop {
mut:
	states []MappedResponseState
}

pub fn map_stream(mapper OpenAiResponseEventMapper, source ResponseEventSource) MappedResponseStream {
	return MappedResponseStream{ states: [MappedResponseState{ mapper: mapper, source: source }] }
}

pub fn mapped_response_stream_poll(mut stream MappedResponseStream) CompletionPoll {
	if stream.states.len == 0 { return CompletionPoll{ state: .done } }
	result := mapped_response_state_poll(mut stream.states[0])
	if result.state == .done { mapped_response_stream_close(mut stream) }
	return result
}

fn mapped_response_state_poll(mut state MappedResponseState) CompletionPoll {
	for {
		if state.queued.len > 0 {
			result := state.queued[0].clone()
			state.queued.delete(0)
			return CompletionPoll{ state: .ready, result: result }
		}
		incoming := state.source.poll()
		match incoming.state {
			.pending {
				drop_owned(incoming)
				return CompletionPoll{ state: .pending }
			}
			.done {
				drop_owned(incoming)
				return CompletionPoll{ state: .done }
			}
			.ready {
				state.queued = mapped_response_state_map_source_poll(mut state, &incoming)
				drop_owned(incoming)
			}
		}
	}
	return CompletionPoll{ state: .done }
}

fn mapped_response_state_map_source_poll(mut state MappedResponseState, incoming &SourcePoll) []CompletionResult {
	if problem := owned_optional(incoming.error_value) {
		return [failure(problem.clone())]
	}
	if event := owned_optional(incoming.event) {
		return map_event(mut state.mapper, event.clone())
	}
	return [failure(CompletionError{ message: 'Response event source returned Ready without an event or error' })]
}

pub fn mapped_response_stream_close(mut stream MappedResponseStream) {
	if stream.states.len > 0 {
		mut state := stream.states.pop()
		state.source.cancel()
		drop_owned(state)
	}
	stream.states = []MappedResponseState{}
}

@[markused]
pub fn (mut stream MappedResponseStream) drop() {
	mapped_response_stream_drop(mut stream)
}

fn mapped_response_stream_drop(mut stream MappedResponseStream) {
	mapped_response_stream_close(mut stream)
}
