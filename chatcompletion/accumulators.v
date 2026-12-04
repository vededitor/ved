// SPDX-License-Identifier: GPL-3.0-or-later
module chatcompletion

// Split cache reads and writes from prompt tokens with saturating subtraction.
// Partial usage objects carry no usable totals.
pub fn (usage &Usage) token_usage() ?TokenUsage {
	prompt := usage.prompt_tokens or { return none }
	completion := usage.completion_tokens or { return none }
	mut written := u64(0)
	mut cached := u64(0)
	if details := usage.prompt_tokens_details {
		written = details.cache_write_tokens or { u64(0) }
		cached = details.cached_tokens or { u64(0) }
	}
	uncached := if prompt > written { prompt - written } else { u64(0) }
	return TokenUsage{
		input_tokens:                if uncached > cached { uncached - cached } else { u64(0) }
		output_tokens:               completion
		cache_creation_input_tokens: written
		cache_read_input_tokens:     cached
	}
}

// Consumes each incoming JSON owner and returns an independent updated snapshot.
// Null and empty arrays do not replace accumulated metadata and return none.
pub fn (mut accumulator ReasoningDetailsAccumulator) push(chunk JsonValue) ?JsonValue {
	if chunk.is_null() { return none }
	if chunk.text.starts_with('[') {
		chunks := chunk.array() or { return none }
		if chunks.len == 0 { return none }
		mut details := []JsonValue{}
		if previous := owned_option(accumulator.accumulated) {
			details = previous.array() or { []JsonValue{} }
		}
		for item in chunks { merge_reasoning_detail(mut details, item.clone()) }
		result := json_array(&details)
		accumulator.accumulated = result.clone()
		return result
	}
	accumulator.accumulated = chunk.clone()
	return chunk
}

fn merge_reasoning_detail(mut details []JsonValue, chunk JsonValue) {
	fields := chunk.object() or {
		details << chunk
		return
	}
	mut target_index := -1
	if index_value := field(&fields, 'index') {
		if index := index_value.as_u64() {
			for i, detail in details {
				f := detail.object() or { continue }
				v := field(&f, 'index') or { continue }
				if other := v.as_u64() {
					if other == index {
						target_index = i
						break
					}
				}
			}
		}
	}
	if target_index == -1 {
		if id_value := field(&fields, 'id') {
			if id := id_value.as_string() {
				for i, detail in details {
					f := detail.object() or { continue }
					v := field(&f, 'id') or { continue }
					if other := v.as_string() {
						if other == id {
							target_index = i
							break
						}
					}
				}
			}
		}
	}
	if target_index == -1 {
		details << chunk
		return
	}
	mut target := details[target_index].object() or { return }
	for key, value in fields {
		if key in ['text', 'summary', 'data'] {
			if fragment := value.as_string() {
				if old := field(&target, key.clone()) {
					if existing := old.as_string() {
						joined := existing + fragment
						target[key.clone()] = JsonValue{ text: quoted(&joined) }
						continue
					}
				}
			}
		}
		if !value.is_null() { target[key.clone()] = value.clone() }
	}
	details[target_index] = json_fields(&target)
}

fn ambiguous_tool_call(count int) IError {
	return error('cannot unambiguously attribute a tool call chunk to one of the ${count} tool calls in progress')
}

// Returns a stable call index rather than a pointer across Vec growth. The caller
// takes its exclusive borrow only after all insertions, preserving Rust &mut.
fn (mut accumulator ToolCallAccumulator) entry(chunk &ToolCallChunk) !int {
	if id := owned_option(chunk.id) {
		if id.len > 0 { return accumulator.call_for_id(&id, chunk.index) }
	}
	if index := chunk.index { return accumulator.call_for_index(index) }
	match accumulator.calls.len {
		0 { return accumulator.new_call() }
		1 { return 0 }
		else { return ambiguous_tool_call(accumulator.calls.len) }
	}
}

fn (mut accumulator ToolCallAccumulator) call_for_id(id &string, index ?u64) !int {
	mut known := -1
	if idx := index {
		for i := accumulator.calls.len - 1; i >= 0; i-- {
			call := &accumulator.calls[i]
			if call.id == *id && call.index == index {
				known = i
				break
			}
		}
		if known < 0 {
			// A new ID continues its indexed call only while that call is anonymous.
			// A different existing ID means the index was reused in parallel.
			if i := accumulator.calls_by_index[idx] {
				if accumulator.calls[i].id.len == 0 { known = i }
			}
		}
		if known < 0 {
			for i := accumulator.calls.len - 1; i >= 0; i-- {
				call := &accumulator.calls[i]
				if call.id == *id && call.index == none {
					known = i
					break
				}
			}
		}
	} else {
		mut count := 0
		for i, call in accumulator.calls {
			if call.id == *id {
				count++
				known = i
			}
		}
		if count > 1 { return ambiguous_tool_call(count) }
		// Some providers send the ID only partway through a call.
		if known < 0 && accumulator.calls.len == 1 && accumulator.calls[0].id.len == 0 { known = 0 }
	}
	if known < 0 { known = accumulator.new_call() }
	if accumulator.calls[known].id.len == 0 { accumulator.calls[known].id = id.clone() }
	if idx := index {
		accumulator.calls[known].index = idx
		accumulator.calls_by_index[idx] = known
	}
	return known
}

fn (mut accumulator ToolCallAccumulator) call_for_index(index u64) int {
	if call := accumulator.calls_by_index[index] { return call }
	call := accumulator.new_call()
	accumulator.calls[call].index = index
	accumulator.calls_by_index[index] = call
	return call
}

fn (mut accumulator ToolCallAccumulator) new_call() int {
	accumulator.calls << RawToolCall{}
	return accumulator.calls.len - 1
}

// Remove and transfer every call in stream appearance order.
fn (mut accumulator ToolCallAccumulator) drain() []RawToolCall {
	accumulator.calls_by_index.clear()
	mut result := []RawToolCall{cap: accumulator.calls.len}
	for accumulator.calls.len > 0 { result << accumulator.calls.pop_left() }
	return result
}
