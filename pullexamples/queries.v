// SPDX-License-Identifier: GPL-3.0-or-later
module pullexamples

import json2

pub fn parse_captured_after_input(input &string) ?string {
	if input.starts_with('captured-after:') { return input['captured-after:'.len..] }
	return none
}

pub fn parse_accepted_after_input(input &string) ?string {
	if input.starts_with('accepted-after:') { return input['accepted-after:'.len..] }
	return none
}

pub fn parse_rejected_after_input(input &string) ?RejectedInput {
	if input.starts_with('rejected-after:') {
		return RejectedInput{ timestamp: input['rejected-after:'.len..] }
	}
	if input.starts_with('explicitly-rejected-after:') {
		return RejectedInput{ explicit: true, timestamp: input['explicitly-rejected-after:'.len..] }
	}
	return none
}

pub fn parse_requested_after_input(input &string) ?string {
	if input.starts_with('requested-after:') { return input['requested-after:'.len..] }
	return none
}

pub fn parse_settled_after_input(input &string) ?string {
	if input.starts_with('settled-after:') { return input['settled-after:'.len..] }
	return none
}

pub fn parse_rated_after_input(input &string) ?RatedInput {
	if input.starts_with('rated-positive-after:') {
		return RatedInput{ timestamp: input['rated-positive-after:'.len..], rating: .positive }
	}
	if input.starts_with('rated-negative-after:') {
		return RatedInput{ timestamp: input['rated-negative-after:'.len..], rating: .negative }
	}
	if input.starts_with('rated-after:') {
		return RatedInput{ timestamp: input['rated-after:'.len..] }
	}
	return none
}

pub fn format_limit(limit ?u64) string {
	if value := limit { return value.str() }
	return 'NULL'
}

pub fn query_statement(kind QueryKind) string {
	return match kind {
		.rejected { $embed_file('sql/rejected.sql').to_string() }
		.accepted { $embed_file('sql/accepted.sql').to_string() }
		.requested { $embed_file('sql/requested.sql').to_string() }
		.captured { $embed_file('sql/captured.sql').to_string() }
		.settled { $embed_file('sql/settled.sql').to_string() }
		.rated { $embed_file('sql/rated.sql').to_string() }
	}
}

fn query_columns(kind QueryKind) []string {
	return match kind {
		.rejected {
			['request_id', 'device_id', 'time', 'input', 'prompt', 'output', 'settled_editable_region',
				'was_shown', 'reason', 'zed_version']
		}
		.accepted {
			['request_id', 'device_id', 'time', 'input', 'prompt', 'output', 'settled_editable_region',
				'zed_version']
		}
		.requested { ['request_id', 'device_id', 'time', 'input', 'zed_version'] }
		.captured {
			['request_id', 'device_id', 'time', 'input', 'settled_editable_region', 'example',
				'zed_version']
		}
		.settled {
			['request_id', 'device_id', 'time', 'input', 'requested_output', 'settled_editable_region',
				'requested_format', 'zed_version']
		}
		.rated {
			['request_id', 'inputs', 'output', 'settled_editable_region', 'rating', 'feedback',
				'device_id', 'time', 'experiment_name', 'environment', 'zed_version']
		}
	}
}

fn binding(kind string, value ?string) string {
	encoded := if text := value { json2.encode(text) } else { 'null' }
	return '{"type":${json2.encode(kind)},"value":${encoded}}'
}

pub fn query_bindings(kind QueryKind, state &QueryRetryState, explicit bool, rating ?Rating, min_version ?MinCaptureVersion) string {
	mut values := []string{}
	if kind == .rated {
		mut rating_text := ?string(none)
		if filter := rating {
			rating_text = if filter == .positive { 'Positive' } else { 'Negative' }
		}
		values << binding('TEXT', rating_text)
		values << binding('TEXT', rating_text)
		values << binding('TEXT', state.resume_after)
	} else {
		if kind == .rejected {
			values << binding('TEXT', if explicit { 'Rejected (Explicit)' } else { 'Rejected%' })
		}
		values << binding('TEXT', state.resume_after)
		if kind != .settled {
			mut version := ?string(none)
			if minimum := min_version {
				version = (u64(minimum.major) * 1_000_000 + u64(minimum.minor) * 1_000 + u64(minimum.patch)).str()
			}
			values << binding('FIXED', version)
			values << binding('FIXED', version)
		}
	}
	values << binding('FIXED', format_limit(state.remaining_limit))
	values << binding('FIXED', state.offset.str())
	mut members := []string{}
	for index, value in values { members << '"${index + 1}":${value}' }
	return '{${members.join(',')}}'
}

fn load_config(runtime &Runtime) !SnowflakeConfig {
	r := runtime.resource.get()
	token_key := 'EP_SNOWFLAKE_API_KEY'
	base_key := 'EP_SNOWFLAKE_BASE_URL'
	role_key := 'EP_SNOWFLAKE_ROLE'
	token := (r.api.environment)(r.id, &token_key) or { return error('missing required environment variable EP_SNOWFLAKE_API_KEY: ${err.msg()}') }
	base_url := (r.api.environment)(r.id, &base_key) or { return error('missing required environment variable EP_SNOWFLAKE_BASE_URL (e.g. https://<account>.snowflakecomputing.com): ${err.msg()}') }
	mut role := ?string(none)
	if value := (r.api.environment)(r.id, &role_key) { role = value }
	return SnowflakeConfig{ token: token, base_url: base_url, role: role }
}

pub fn fetch_examples_with_query(runtime &Runtime, step u64, statement &string, initial QueryRetryState, make_bindings fn (&QueryRetryState) string, required_columns &[]string, parse_response fn (&Runtime, &SnowflakeStatementResponse, &map[string]int) ![]Example) ![]Example {
	config := load_config(runtime)!
	mut requested := required_columns.clone()
	if 'continuation_time' !in requested { requested << 'continuation_time' }
	mut parsed_examples := []Example{}
	mut retry := initial
	mut retry_count := 0
	for {
		bindings := make_bindings(&retry)
		role := if text := config.role { json2.encode(text) } else { 'null' }
		request := '{"statement":${json2.encode(*statement)},"database":"EVENTS","schema":"PUBLIC","warehouse":"DBT","role":${role},"bindings":${bindings}}'
		response := run_sql_with_polling(runtime, &config.base_url, &config.token, &request, step) or {
			if is_snowflake_timeout_error(err.msg()) && parsed_examples.len > 0 {
				retry_count++
				runtime.set_substatus(step, 'retrying from ${retry.resume_after} (${retry_count})')
				continue
			}
			return err
		}
		mut total_rows := i64(response.data.len)
		mut partition_count := 1
		mut indices := map[string]int{}
		if meta := response.result_set_meta_data {
			total_rows = meta.num_rows or { i64(response.data.len) }
			partition_count = if meta.partition_info.len > 1 { meta.partition_info.len } else { 1 }
			indices = get_column_indices(meta.clone(), &requested)
		}
		runtime.set_info(step, '${total_rows} rows')
		runtime.set_substatus(step, 'parsing')
		mut rows_fetched := response.data.len
		mut timed_out := false
		first := parse_response(runtime, &response, &indices)!
		for index := 0; index < first.len; index++ { parsed_examples << first[index].clone() }
		drop_owned(first)
		mut continuation := last_continuation_timestamp_from_response(&response, &indices)
		if partition_count > 1 {
			handle := response.statement_handle or { return error('response has multiple partitions but no statementHandle') }
			for partition in 1 .. partition_count {
				runtime.set_substatus(step, 'fetching partition ${partition + 1}/${partition_count}')
				part := fetch_partition_with_retries(runtime, &config.base_url, &config.token, &handle, partition) or {
					if is_snowflake_timeout_error(err.msg()) && rows_fetched > 0 {
						timed_out = true
						break
					}
					return err
				}
				examples := parse_response(runtime, &part, &indices)!
				for index := 0; index < examples.len; index++ {
					parsed_examples << examples[index].clone()
				}
				drop_owned(examples)
				rows_fetched += part.data.len
				if stamp := last_continuation_timestamp_from_response(&part, &indices) {
					continuation = stamp
				}
			}
		}
		if rows_fetched == 0 {
			runtime.set_substatus(step, 'done')
			return parsed_examples
		}
		if limit := retry.remaining_limit {
			remaining := if limit > u64(rows_fetched) { limit - u64(rows_fetched) } else { u64(0) }
			retry.remaining_limit = remaining
			if remaining == 0 {
				runtime.set_substatus(step, 'done')
				return parsed_examples
			}
		}
		if !timed_out {
			runtime.set_substatus(step, 'done')
			return parsed_examples
		}
		stamp := continuation or {
			runtime.set_substatus(step, 'done')
			return parsed_examples
		}
		retry.resume_after = stamp
		retry.offset = 0
		retry_count++
		runtime.set_substatus(step, 'retrying from ${retry.resume_after} (${retry_count})')
	}
	return parsed_examples
}

fn parser_for(kind QueryKind) fn (&Runtime, &SnowflakeStatementResponse, &map[string]int) ![]Example {
	return match kind {
		.rejected { rejected_examples_from_response }
		.accepted { accepted_examples_from_response }
		.requested { requested_examples_from_response }
		.captured { captured_examples_from_response }
		.settled { settled_examples_from_response }
		.rated { rated_examples_from_response }
	}
}

fn fetch_one(runtime &Runtime, kind QueryKind, stamp &string, explicit bool, rating ?Rating, limit ?u64, offset u64, minimum ?MinCaptureVersion) ![]Example {
	r := runtime.resource.get()
	label := if kind == .rated {
		filter := if value := rating {
			if value == .positive { ':positive' } else { ':negative' }
		} else {
			''
		}
		'rated${filter}>${*stamp}'
	} else {
		'${kind}>${*stamp}'
	}
	step := (r.api.start_progress)(r.id, &label)
	runtime.set_substatus(step, 'querying')
	statement := query_statement(kind)
	columns := query_columns(kind)
	return fetch_examples_with_query(runtime, step, &statement, QueryRetryState{ resume_after: stamp.clone(), remaining_limit: limit, offset: offset }, fn [kind, explicit, rating, minimum] (state &QueryRetryState) string {
		return query_bindings(kind, state, explicit, rating, minimum)
	}, &columns, parser_for(kind))
}

fn fetch_simple(runtime &Runtime, kind QueryKind, timestamps &[]string, limit ?u64, offset u64, minimum ?MinCaptureVersion) ![]Example {
	mut all_examples := []Example{}
	for stamp in timestamps {
		examples := fetch_one(runtime, kind, stamp, false, none, limit, offset, minimum)!
		for index := 0; index < examples.len; index++ { all_examples << examples[index].clone() }
		drop_owned(examples)
	}
	return all_examples
}

pub fn fetch_rejected_examples_after(runtime &Runtime, inputs &[]RejectedInput, limit ?u64, offset u64, minimum ?MinCaptureVersion) ![]Example {
	mut all_examples := []Example{}
	for input in inputs {
		examples := fetch_one(runtime, .rejected, &input.timestamp, input.explicit, none, limit, offset, minimum)!
		for index := 0; index < examples.len; index++ { all_examples << examples[index].clone() }
		drop_owned(examples)
	}
	return all_examples
}

pub fn fetch_accepted_examples_after(runtime &Runtime, timestamps &[]string, limit ?u64, offset u64, minimum ?MinCaptureVersion) ![]Example {
	return fetch_simple(runtime, .accepted, timestamps, limit, offset, minimum)
}

pub fn fetch_requested_examples_after(runtime &Runtime, timestamps &[]string, limit ?u64, offset u64, minimum ?MinCaptureVersion) ![]Example {
	return fetch_simple(runtime, .requested, timestamps, limit, offset, minimum)
}

pub fn fetch_captured_examples_after(runtime &Runtime, timestamps &[]string, limit ?u64, offset u64, minimum ?MinCaptureVersion) ![]Example {
	return fetch_simple(runtime, .captured, timestamps, limit, offset, minimum)
}

pub fn fetch_settled_examples_after(runtime &Runtime, timestamps &[]string, limit ?u64, offset u64, _ ?MinCaptureVersion) ![]Example {
	return fetch_simple(runtime, .settled, timestamps, limit, offset, none)
}

pub fn fetch_rated_examples_after(runtime &Runtime, inputs &[]RatedInput, limit ?u64, offset u64, _ ?MinCaptureVersion) ![]Example {
	mut all_examples := []Example{}
	for input in inputs {
		examples := fetch_one(runtime, .rated, &input.timestamp, false, input.rating, limit, offset, none)!
		for index := 0; index < examples.len; index++ { all_examples << examples[index].clone() }
		drop_owned(examples)
	}
	return all_examples
}
