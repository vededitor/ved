// SPDX-License-Identifier: GPL-3.0-or-later
module pullexamples

import modules.llm.chatcompletion

fn row_value(row &[]chatcompletion.JsonValue, indices &map[string]int, name string) ?chatcompletion.JsonValue {
	index := indices[name] or { return none }
	if index < 0 || index >= row.len { return none }
	value := (*row)[index].clone()
	if value.is_null() { return none }
	return value.clone()
}

fn row_string(row &[]chatcompletion.JsonValue, indices &map[string]int, name string) ?string {
	value := row_value(row, indices, name) or { return none }
	return value.as_string() or { value.text.clone() }
}

fn row_json(row &[]chatcompletion.JsonValue, indices &map[string]int, name string) ?chatcompletion.JsonValue {
	value := row_value(row, indices, name) or { return none }
	if text := value.as_string() { return chatcompletion.parse_json(&text) or { return none } }
	return value
}

fn row_bool(row &[]chatcompletion.JsonValue, indices &map[string]int, name string) ?bool {
	value := row_value(row, indices, name) or { return none }
	if text := value.as_string() {
		if text == 'true' { return true }
		if text == 'false' { return false }
		return none
	}
	if value.text == 'true' { return true }
	if value.text == 'false' { return false }
	return none
}

fn response_success(response &SnowflakeStatementResponse) ! {
	if code := response.code {
		if code != snowflake_success_code {
			message := response.message or { '<no message>' }
			return error('snowflake sql api returned error code=${code} message=${message}')
		}
	}
}

pub fn requested_examples_from_response(runtime &Runtime, response &SnowflakeStatementResponse, indices &map[string]int) ![]Example {
	return parse_rows(runtime, response, indices, .requested)
}

pub fn settled_examples_from_response(runtime &Runtime, response &SnowflakeStatementResponse, indices &map[string]int) ![]Example {
	return parse_rows(runtime, response, indices, .settled)
}

pub fn captured_examples_from_response(runtime &Runtime, response &SnowflakeStatementResponse, indices &map[string]int) ![]Example {
	return parse_rows(runtime, response, indices, .captured)
}

pub fn rejected_examples_from_response(runtime &Runtime, response &SnowflakeStatementResponse, indices &map[string]int) ![]Example {
	return parse_rows(runtime, response, indices, .rejected)
}

pub fn accepted_examples_from_response(runtime &Runtime, response &SnowflakeStatementResponse, indices &map[string]int) ![]Example {
	return parse_rows(runtime, response, indices, .accepted)
}

pub fn rated_examples_from_response(runtime &Runtime, response &SnowflakeStatementResponse, indices &map[string]int) ![]Example {
	return parse_rows(runtime, response, indices, .rated)
}

// Each result owns every retained cell. Borrowing the response/column map
// lasts only for parsing; no returned example refers to a response partition.
fn parse_rows(runtime &Runtime, response &SnowflakeStatementResponse, indices &map[string]int, kind QueryKind) ![]Example {
	response_success(response)!
	mut result := []Example{}
	for row_index, row in response.data {
		if kind == .rated {
			if example := parse_rated_row(runtime, &row, indices, row_index) { result << example }
		} else {
			if example := parse_ordinary_row(runtime, &row, indices, row_index, kind) {
				result << example
			}
		}
	}
	return result
}

fn parse_rated_row(runtime &Runtime, row &[]chatcompletion.JsonValue, indices &map[string]int, row_index int) ?Example {
	r := runtime.resource.get()
	request_id := row_string(row, indices, 'request_id')
	inputs_json := row_json(row, indices, 'inputs')
	has_inputs_json := inputs_json != none
	mut input := ?PromptInput(none)
	if value := inputs_json {
		parsed := (r.api.decode_prompt_input)(r.id, &value) or {
			runtime.warn('skipping row ${row_index}: failed to parse inputs - ${err.msg()}')
			return none
		}
		input = parsed
	}
	output := row_string(row, indices, 'output')
	settled := row_string(row, indices, 'settled_editable_region')
	rating := row_string(row, indices, 'rating')
	feedback := row_string(row, indices, 'feedback') or { '' }
	device_id := row_string(row, indices, 'device_id') or { '' }
	time := row_string(row, indices, 'time')
	experiment := row_string(row, indices, 'experiment_name')
	environment := row_string(row, indices, 'environment')
	version := row_string(row, indices, 'zed_version')
	if input == none || output == none || rating == none || time == none {
		runtime.warn('skipping row ${row_index}: missing fields - inputs=${has_inputs_json} output=${output != none} rating=${rating != none} time=${time != none}')
		return none
	}
	return build_rated_example(runtime, request_id, device_id, time or { panic('checked time') }, input or { panic('checked input') }, output or { panic('checked output') }, settled, rating or { panic('checked rating') }, feedback, experiment, environment, version)
}

fn parse_ordinary_row(runtime &Runtime, row &[]chatcompletion.JsonValue, indices &map[string]int, row_index int, kind QueryKind) ?Example {
	r := runtime.resource.get()
	request_id := row_string(row, indices, 'request_id')
	device_id := row_string(row, indices, 'device_id')
	time := row_string(row, indices, 'time')
	input_json := row_json(row, indices, 'input')
	has_input_json := input_json != none
	mut input := ?PromptInput(none)
	if value := input_json {
		if decoded := (r.api.decode_prompt_input)(r.id, &value) { input = decoded }
	}
	version := row_string(row, indices, 'zed_version')
	mut missing := []string{}
	if request_id == none { missing << 'request_id' }
	if device_id == none { missing << 'device_id' }
	if time == none { missing << 'time' }
	if input == none { missing << 'input' }
	prompt := row_string(row, indices, 'prompt')
	output := row_string(row, indices, if kind == .settled { 'requested_output' } else { 'output' })
	settled := row_string(row, indices, 'settled_editable_region')
	shown := row_bool(row, indices, 'was_shown')
	reason := row_string(row, indices, 'reason')
	mut format := ?RequestedFormat(none)
	if kind == .settled {
		if name := row_string(row, indices, 'requested_format') {
			if parsed := (r.api.parse_format)(r.id, &name) { format = parsed }
		}
	}
	mut example_spec := ?ExampleSpec(none)
	if kind == .captured {
		if value := row_json(row, indices, 'example') {
			if parsed := (r.api.decode_example_spec)(r.id, &value) {
				example_spec = parsed
			} else if markdown := value.as_string() {
				if parsed := (r.api.example_from_markdown)(r.id, &markdown) {
					example_spec = parsed
				}
			}
		}
		if example_spec == none { missing << 'example' }
	}
	if kind in [.accepted, .rejected, .settled] && output == none {
		missing << if kind == .settled { 'requested_output' } else { 'output' }
	}
	if kind in [.settled, .captured] && settled == none { missing << 'settled_editable_region' }
	if kind == .settled && format == none { missing << 'requested_format' }
	if kind == .rejected {
		if shown == none { missing << 'was_shown' }
		if reason == none { missing << 'reason' }
	}
	if missing.len > 0 {
		if kind in [.captured, .settled] {
			runtime.warn('skipping ${kind} row ${row_index}: [${missing.join(', ')}]')
		} else {
			mut detail := 'request_id=${request_id != none} device_id=${device_id != none} time=${time != none} input=${has_input_json}'
			if kind in [.accepted, .rejected] { detail += ' output=${output != none}' }
			if kind == .rejected {
				detail += ' was_shown=${shown != none} reason=${reason != none}'
			}
			runtime.warn('skipping row ${row_index}: missing fields - ${detail}')
		}
		return none
	}
	id := request_id or { panic('checked request_id') }
	device := device_id or { panic('checked device_id') }
	stamp := time or { panic('checked time') }
	parsed_input := input or { panic('checked input') }
	return match kind {
		.requested {
			build_example_from_snowflake(runtime, id, device, stamp, parsed_input, ['requested'], none, version)
		}
		.accepted {
			build_accepted_example(runtime, id, device, stamp, parsed_input, prompt, output or { panic('checked output') }, settled, version)
		}
		.rejected {
			build_rejected_example(runtime, id, device, stamp, parsed_input, prompt, output or { panic('checked output') }, settled, shown or { panic('checked shown') }, reason or { panic('checked reason') }, version)
		}
		.settled {
			build_settled_example(runtime, id, device, stamp, parsed_input, output or { panic('checked output') }, settled or { panic('checked settled') }, format or { panic('checked format') }, version)
		}
		.captured {
			build_captured_example(runtime, id, device, stamp, parsed_input, example_spec or { panic('checked example') }, settled or { panic('checked settled') }, version)
		}
		.rated { panic('rated rows use parse_rated_row') }
	}
}
