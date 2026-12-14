// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

pub fn decode_stream_event(line &string) !StreamEvent {
	value := parse_json(line)!
	fields := value.object()!
	kind := required_string(&fields, 'type')!
	match kind {
		'response.created', 'response.in_progress', 'response.completed', 'response.incomplete',
		'response.failed' {
			raw := required(&fields, 'response')!
			tag := match kind {
				'response.created' { StreamEventKind.created }
				'response.in_progress' { StreamEventKind.in_progress }
				'response.completed' { StreamEventKind.completed }
				'response.incomplete' { StreamEventKind.incomplete }
				else { StreamEventKind.failed }
			}
			return StreamEvent{ kind: tag, response: decode_response_summary(&raw)! }
		}
		'response.output_item.added', 'response.output_item.done' {
			raw := required(&fields, 'item')!
			sequence := optional_number(&fields, 'sequence_number')!
			return StreamEvent{
				kind:            if kind.ends_with('.added') {
					.output_item_added
				} else {
					.output_item_done
				}
				output_index:    required_number(&fields, 'output_index')!
				sequence_number: sequence.value
				item:            decode_output_item(&raw)!
			}
		}
		'response.content_part.added', 'response.content_part.done' {
			return StreamEvent{
				kind:          if kind.ends_with('.added') {
					.content_part_added
				} else {
					.content_part_done
				}
				item_id:       required_string(&fields, 'item_id')!
				output_index:  required_number(&fields, 'output_index')!
				content_index: required_number(&fields, 'content_index')!
				part:          required(&fields, 'part')!
			}
		}
		'response.output_text.delta', 'response.output_text.done' {
			index := optional_number(&fields, 'content_index')!
			if kind.ends_with('.delta') {
				return StreamEvent{ kind: .output_text_delta, item_id: required_string(&fields, 'item_id')!, output_index: required_number(&fields, 'output_index')!, content_index: index.value, delta: required_string(&fields, 'delta')! }
			}
			return StreamEvent{ kind: .output_text_done, item_id: required_string(&fields, 'item_id')!, output_index: required_number(&fields, 'output_index')!, content_index: index.value, text: required_string(&fields, 'text')! }
		}
		'response.refusal.delta', 'response.refusal.done' {
			sequence := optional_number(&fields, 'sequence_number')!
			if kind.ends_with('.delta') {
				return StreamEvent{ kind: .refusal_delta, item_id: required_string(&fields, 'item_id')!, output_index: required_number(&fields, 'output_index')!, content_index: required_number(&fields, 'content_index')!, delta: required_string(&fields, 'delta')!, sequence_number: sequence.value }
			}
			return StreamEvent{ kind: .refusal_done, item_id: required_string(&fields, 'item_id')!, output_index: required_number(&fields, 'output_index')!, content_index: required_number(&fields, 'content_index')!, refusal: required_string(&fields, 'refusal')!, sequence_number: sequence.value }
		}
		'response.reasoning_summary_part.added', 'response.reasoning_summary_part.done' {
			return StreamEvent{
				kind:          if kind.ends_with('.added') {
					.reasoning_summary_part_added
				} else {
					.reasoning_summary_part_done
				}
				item_id:       required_string(&fields, 'item_id')!
				output_index:  required_number(&fields, 'output_index')!
				summary_index: required_number(&fields, 'summary_index')!
			}
		}
		'response.reasoning_summary_text.delta' {
			return StreamEvent{ kind: .reasoning_summary_text_delta, item_id: required_string(&fields, 'item_id')!, output_index: required_number(&fields, 'output_index')!, summary_index: required_number(&fields, 'summary_index')!, delta: required_string(&fields, 'delta')! }
		}
		'response.reasoning_summary_text.done' {
			return StreamEvent{ kind: .reasoning_summary_text_done, item_id: required_string(&fields, 'item_id')!, output_index: required_number(&fields, 'output_index')!, text: required_string(&fields, 'text')! }
		}
		'response.reasoning_text.delta', 'response.reasoning_text.done' {
			if kind.ends_with('.delta') {
				return StreamEvent{ kind: .reasoning_text_delta, item_id: required_string(&fields, 'item_id')!, output_index: required_number(&fields, 'output_index')!, content_index: required_number(&fields, 'content_index')!, delta: required_string(&fields, 'delta')! }
			}
			return StreamEvent{ kind: .reasoning_text_done, item_id: required_string(&fields, 'item_id')!, output_index: required_number(&fields, 'output_index')!, content_index: required_number(&fields, 'content_index')!, text: required_string(&fields, 'text')! }
		}
		'response.reasoning.delta', 'response.reasoning.done' {
			mut id := optional_string(&fields, 'item_id')!
			index := optional_number(&fields, 'output_index')!
			if kind.ends_with('.delta') {
				return StreamEvent{ kind: .reasoning_delta, item_id: id.take(), output_index: index.value, delta: required_string(&fields, 'delta')! }
			}
			mut text := optional_string(&fields, 'text')!
			return StreamEvent{ kind: .reasoning_done, item_id: id.take(), output_index: index.value, text: text.take() }
		}
		'response.function_call_arguments.delta', 'response.function_call_arguments.done',
		'response.custom_tool_call_input.delta', 'response.custom_tool_call_input.done' {
			sequence := optional_number(&fields, 'sequence_number')!
			id := required_string(&fields, 'item_id')!
			index := required_number(&fields, 'output_index')!
			if kind == 'response.function_call_arguments.delta' {
				return StreamEvent{ kind: .function_call_arguments_delta, item_id: id, output_index: index, delta: required_string(&fields, 'delta')!, sequence_number: sequence.value }
			}
			if kind == 'response.function_call_arguments.done' {
				return StreamEvent{ kind: .function_call_arguments_done, item_id: id, output_index: index, arguments: required_string(&fields, 'arguments')!, sequence_number: sequence.value }
			}
			if kind == 'response.custom_tool_call_input.delta' {
				return StreamEvent{ kind: .custom_tool_call_input_delta, item_id: id, output_index: index, delta: required_string(&fields, 'delta')!, sequence_number: sequence.value }
			}
			return StreamEvent{ kind: .custom_tool_call_input_done, item_id: id, output_index: index, input: required_string(&fields, 'input')!, sequence_number: sequence.value }
		}
		'response.error' {
			raw := required(&fields, 'error')!
			return StreamEvent{ kind: .error, error_value: decode_response_error(&raw)! }
		}
		'error' {
			// Internally tagged serde consumes its discriminator before flattening.
			mut remaining := fields.clone()
			remaining.delete('type')
			mut raw_fields := map[string]string{}
			for name, raw in remaining { raw_fields[name.clone()] = raw.text.clone() }
			raw := JsonValue{ text: json_object(&raw_fields) }
			return StreamEvent{ kind: .generic_error, generic_error: decode_generic_error_payload(&raw)! }
		}
		else { return StreamEvent{ kind: .unknown } }
	}
}

// The borrowed builder keeps the event vector in one owner through all branches.
fn append_synthetic_item(item &ResponseOutputItem, output_index u64, mut events []StreamEvent) {
	events << StreamEvent{ kind: .output_item_added, output_index: output_index, item: item.clone() }
	match item.kind {
		.message {
			for i in 0 .. item.message.content.len {
				fields := item.message.content[i].object() or { continue }
				text := field(&fields, 'text') or { continue }
				value := text.as_string() or { continue }
				if id := item.message.id {
					events << StreamEvent{ kind: .output_text_delta, item_id: id.clone(), output_index: output_index, delta: value }
				}
			}
		}
		.function_call {
			if id := item.function_call.id {
				events << StreamEvent{ kind: .function_call_arguments_done, item_id: id.clone(), output_index: output_index, arguments: item.function_call.arguments.clone() }
			}
		}
		.custom_tool_call {
			if id := item.custom_tool_call.id {
				events << StreamEvent{ kind: .custom_tool_call_input_done, item_id: id.clone(), output_index: output_index, input: item.custom_tool_call.input.clone() }
			}
		}
		.reasoning {
			if id := item.reasoning.id {
				for i in 0 .. item.reasoning.summary.len {
					if item.reasoning.summary[i].kind == .summary_text {
						events << StreamEvent{ kind: .reasoning_summary_text_delta, item_id: id.clone(), output_index: output_index, summary_index: u64(i), delta: item.reasoning.summary[i].text.clone() }
					}
				}
				for i in 0 .. item.reasoning.content.len {
					if item.reasoning.content[i].kind == .reasoning_text {
						events << StreamEvent{ kind: .reasoning_text_delta, item_id: id.clone(), output_index: output_index, content_index: u64(i), delta: item.reasoning.content[i].text.clone() }
					}
				}
			}
		}
		// No synthesized deltas; OutputItemDone below carries the full item.
		.compaction, .unknown {}
	}
	events << StreamEvent{ kind: .output_item_done, output_index: output_index, item: item.clone() }
}

pub fn synthesize_events(summary ResponseSummary) []StreamEvent {
	mut events := []StreamEvent{}
	events << StreamEvent{ kind: .created, response: summary.clone() }
	events << StreamEvent{ kind: .in_progress, response: summary.clone() }
	for i in 0 .. summary.output.len {
		append_synthetic_item(&summary.output[i], u64(i), mut events)
	}
	status := summary.status or { '' }
	kind := if status == 'incomplete' {
		StreamEventKind.incomplete
	} else if status == 'failed' {
		StreamEventKind.failed
	} else {
		StreamEventKind.completed
	}
	events << StreamEvent{ kind: kind, response: summary }
	return events
}
