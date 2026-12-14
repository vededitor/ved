// SPDX-License-Identifier: GPL-3.0-or-later
module anthropiccompletion

// A native stream host may block until the next external async event. Keeping
// the poll boundary explicit preserves lazy ordering and ownership of streams.
fn (mut stream EventStream) next() ?WireEvent {
	if native := owned_option(stream.native) {
		owner := native.get()
		poll := owner.poll(&owner.state, stream.index) or {
			stream.index++
			return WireEvent{ kind: .transport_error, error: ProviderError{ message: err.msg() } }
		}
		if poll.done { return none }
		stream.index++
		return poll.event.clone()
	}
	if stream.index >= stream.events.len { return none }
	event := stream.events[stream.index].clone()
	stream.index++
	return event
}

pub fn (mapper AnthropicEventMapper) map_stream(events EventStream) MappedStream {
	return MappedStream{ mapper: mapper, source: events }
}

pub fn (mut stream MappedStream) next() ?CompletionEvent {
	for {
		if stream.index < stream.pending.len {
			event := stream.pending[stream.index].clone()
			stream.index++
			return event
		}
		stream.pending.clear()
		stream.index = 0
		event := stream.source.next() or { return none }
		stream.pending = stream.mapper.map_event(event)
	}
}

pub struct CompletionFailure {
pub:
	detail CompletionError
}

pub fn (failure &CompletionFailure) msg() string { return failure.detail.message.clone() }

pub fn (failure &CompletionFailure) code() int { return int(failure.detail.kind) }

pub fn collect_compaction_result(stream MappedStream, provider_name string) !CompactionResult {
	mut input := stream
	mut context := CompactedContext{}
	mut has_context := false
	mut usage := TokenUsage{}
	for {
		event := input.next() or { break }
		match event.kind {
			.compaction_finished {
				context = event.context.clone()
				has_context = true
			}
			.compaction_failed {
				return CompletionFailure{ detail: CompletionError{ kind: .other, message: '${provider_name} abandoned compaction without producing replacement context' } }
			}
			.usage_update { usage = event.usage }
			.stop {
				if has_context { return CompactionResult{ context: context, usage: usage } }
				return CompletionFailure{ detail: CompletionError{ kind: .stream_ended_unexpectedly, provider: provider_name.clone(), message: '${provider_name} stream ended unexpectedly' } }
			}
			.failure { return CompletionFailure{ detail: event.error.clone() } }
			else {}
		}
	}
	return CompletionFailure{ detail: CompletionError{ kind: .stream_ended_unexpectedly, provider: provider_name.clone(), message: '${provider_name} stream ended unexpectedly' } }
}
