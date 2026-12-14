// SPDX-License-Identifier: GPL-3.0-or-later
module pullexamples

import modules.llm.chatcompletion
import strconv
import encoding.utf8

struct OptionalText {
	value ?string
}

fn optional_string(fields &map[string]chatcompletion.JsonValue, name string) !OptionalText {
	if value := fields[name] {
		if value.is_null() { return OptionalText{} }
		text := value.as_string() or { return error('expected string for ${name}') }
		return OptionalText{ value: text }
	}
	return OptionalText{}
}

pub fn decode_statement_response(text &string) !SnowflakeStatementResponse {
	if !utf8.validate_str(*text) { return error('invalid UTF-8 in JSON') }
	value := chatcompletion.parse_json(text)!
	fields := value.object()!
	mut rows := [][]chatcompletion.JsonValue{}
	if data := fields['data'] {
		entries := data.array()!
		for row in entries { rows << row.array()! }
	}
	mut meta := ?SnowflakeResultSetMetaData(none)
	if raw := fields['resultSetMetaData'] {
		if !raw.is_null() { meta = decode_metadata(&raw)! }
	}
	return SnowflakeStatementResponse{
		data:                 rows
		result_set_meta_data: meta
		code:                 (optional_string(&fields, 'code')!).value
		message:              (optional_string(&fields, 'message')!).value
		statement_handle:     (optional_string(&fields, 'statementHandle')!).value
	}
}

fn decode_metadata(value &chatcompletion.JsonValue) !SnowflakeResultSetMetaData {
	fields := value.object()!
	mut columns := []SnowflakeColumnMeta{}
	if rows := fields['rowType'] {
		entries := rows.array()!
		for entry in entries {
			object := entry.object()!
			mut name := ''
			if raw_name := object['name'] {
				name = raw_name.as_string() or { return error('column name must be a string') }
			}
			columns << SnowflakeColumnMeta{ name: name }
		}
	}
	mut num_rows := ?i64(none)
	if raw := fields['numRows'] {
		if !raw.is_null() {
			if raw.text.contains('.') || raw.text.contains('e') || raw.text.contains('E') {
				return error('numRows must be a signed integer')
			}
			digits := if raw.text.starts_with('-') { raw.text[1..] } else { raw.text.clone() }
			bound := if raw.text.starts_with('-') {
				'9223372036854775808'
			} else {
				'9223372036854775807'
			}
			if digits.len > 19 || (digits.len == 19 && digits > bound) {
				return error('numRows out of range')
			}
			num_rows = strconv.parse_int(raw.text, 10, 64)!
		}
	}
	mut partitions := []SnowflakePartitionInfo{}
	if raw := fields['partitionInfo'] {
		entries := raw.array()!
		for entry in entries {
			_ = entry.object()!
			partitions << SnowflakePartitionInfo{}
		}
	}
	return SnowflakeResultSetMetaData{ row_type: columns, num_rows: num_rows, partition_info: partitions }
}

fn auth_headers(token &string, partition bool) map[string]string {
	mut headers := {
		'Authorization':                        'Bearer ${*token}'
		'X-Snowflake-Authorization-Token-Type': 'PROGRAMMATIC_ACCESS_TOKEN'
		'Accept':                               'application/json'
		'User-Agent':                           'edit_prediction_cli'
	}
	if partition {
		headers['Accept-Encoding'] = 'gzip'
	} else {
		headers['Content-Type'] = 'application/json'
	}
	return headers
}

pub fn fetch_partition(runtime &Runtime, base_url &string, token &string, statement_handle &string, partition int) !SnowflakeStatementResponse {
	r := runtime.resource.get()
	request := HttpRequest{ method: 'GET', url: '${base_url.trim_right('/')}/api/v2/statements/${*statement_handle}?partition=${partition}', headers: auth_headers(token, true) }
	response := (r.api.send)(r.id, &request) or { return error('failed to send partition request to Snowflake SQL API: ${err.msg()}') }
	return finish_partition_response(runtime, &response, partition)
}

// Borrow the complete response while decoding. Extracting an owning optional
// error directly in fetch_partition caused duplicate generated string cleanup.
fn finish_partition_response(runtime &Runtime, response &HttpResponse, partition int) !SnowflakeStatementResponse {
	r := runtime.resource.get()
	if failure := response.read_error {
		return error('failed to read Snowflake SQL API partition response body: ${failure}')
	}
	mut body := response.body.clone()
	if encoding := response.content_encoding {
		if encoding.to_lower() == 'gzip' {
			body = (r.api.gunzip)(r.id, &body) or { return error('failed to decompress gzip response: ${err.msg()}') }
		}
	}
	if (response.status < 200 || response.status >= 300) && response.status != 202 {
		return error('snowflake sql api partition request http ${response.status}: ${lossy_text(&body)}')
	}
	if body.len == 0 {
		return error('snowflake sql api partition ${partition} returned empty response body (http ${response.status})')
	}
	return decode_statement_response(&body) or {
		return error(partition_parse_error_message(&body, partition, response.status, err.msg()))
	}
}

pub fn fetch_partition_with_retries(runtime &Runtime, base_url &string, token &string, statement_handle &string, partition int) !SnowflakeStatementResponse {
	r := runtime.resource.get()
	for attempt in 0 .. partition_fetch_max_retries + 1 {
		response := fetch_partition(runtime, base_url, token, statement_handle, partition) or {
			if attempt == partition_fetch_max_retries || !is_transient_partition_fetch_error(err.msg()) {
				return err
			}
			(r.api.wait)(r.id, partition_fetch_retry_delays_ms[attempt])
			continue
		}
		return response
	}
	return error('partition fetch retry loop exited without a result')
}

pub fn is_transient_partition_fetch_error(message &string) bool {
	return message.contains('failed to read Snowflake SQL API partition response body') || message.contains('unexpected EOF') || message.contains('peer closed connection without sending TLS close_notify')
}

pub fn run_sql(runtime &Runtime, base_url &string, token &string, body &string) !SnowflakeStatementResponse {
	r := runtime.resource.get()
	request := HttpRequest{ method: 'POST', url: '${base_url.trim_right('/')}/api/v2/statements', headers: auth_headers(token, false), body: body.clone() }
	response := (r.api.send)(r.id, &request) or { return error('failed to send request to Snowflake SQL API: ${err.msg()}') }
	return finish_sql_response(&response)
}

fn finish_sql_response(response &HttpResponse) !SnowflakeStatementResponse {
	if failure := response.read_error {
		return error('failed to read Snowflake SQL API response body: ${failure}')
	}
	parsed := decode_statement_response(&response.body) or { return error('failed to parse Snowflake SQL API response JSON: ${err.msg()}') }
	if (response.status < 200 || response.status >= 300) && response.status != 202 && !is_timeout_response(&parsed) {
		return error('snowflake sql api http ${response.status}: ${lossy_text(&response.body)}')
	}
	if is_timeout_response(&parsed) {
		code := parsed.code or { '<no code>' }
		message := parsed.message or { '<no message>' }
		return error('snowflake sql api timed out code=${code} message=${message}')
	}
	return parsed
}

pub fn run_sql_with_polling(runtime &Runtime, base_url &string, token &string, request &string, step u64) !SnowflakeStatementResponse {
	mut response := run_sql(runtime, base_url, token, request)!
	if (response.code or { '' }) == snowflake_async_in_progress_code {
		handle := response.statement_handle or { return error('async query response missing statementHandle') }
		r := runtime.resource.get()
		mut attempt := 0
		for {
			runtime.set_substatus(step, 'polling (${attempt})')
			(r.api.wait)(r.id, poll_interval_ms)
			response = fetch_partition_with_retries(runtime, base_url, token, &handle, 0)!
			if (response.code or { '' }) != snowflake_async_in_progress_code { break }
			attempt++
		}
	}
	return response
}

pub fn is_timeout_response(response &SnowflakeStatementResponse) bool {
	if (response.code or { '' }) != snowflake_timeout_code { return false }
	if message := response.message { return message.to_lower_ascii().contains('timeout') }
	return false
}

pub fn is_snowflake_timeout_error(message &string) bool {
	return message.contains(snowflake_timeout_code)
}

pub fn last_continuation_timestamp_from_response(response &SnowflakeStatementResponse, indices &map[string]int) ?string {
	index := indices['continuation_time'] or { return none }
	mut row := response.data.len
	for row > 0 {
		row--
		if index < 0 || index >= response.data[row].len { continue }
		value := &response.data[row][index]
		if value.is_null() { continue }
		return value.as_string() or { value.text.clone() }
	}
	return none
}

pub fn get_column_indices(meta ?SnowflakeResultSetMetaData, names &[]string) map[string]int {
	mut indices := map[string]int{}
	if value := meta {
		for index, column in value.row_type {
			for name in names {
				if column.name.to_lower_ascii() == name.to_lower_ascii() {
					indices[name.clone()] = index
				}
			}
		}
	}
	return indices
}

// Keep preview ownership in a straight-line helper; this avoids duplicate
// cleanup of an owned string declared inside a result-propagation branch.
fn partition_parse_error_message(body &string, partition int, status int, cause &string) string {
	end := if body.len < 500 { body.len } else { 500 }
	preview := body[..end]
	return 'failed to parse Snowflake SQL API partition ${partition} response JSON (http ${status}): ${lossy_text(&preview)}: ${*cause}'
}
