module pullexamples

import modules.llm.chatcompletion
import sync.arc
import json2

struct ResponseFixture implements IClone {
	response HttpResponse
	failure  string
}

struct RequestRecord implements IClone {
	method  string
	url     string
	headers map[string]string
	body    string
}

__global queued_responses = []ResponseFixture{}
__global response_index = 0
__global sent_requests = []RequestRecord{}
__global timer_delays = []u64{}
__global substatuses = []string{}
__global infos = []string{}
__global warnings = []string{}
__global progress_names = []string{}
__global released_runtimes = 0
__global gzip_calls = 0
__global env_missing = false
__global track_prompt_owners = false
__global prompt_owners = []arc.Weak[string]{}

fn fixture_release(_ u64) { released_runtimes++ }

fn fixture_send(_ u64, request &HttpRequest) !HttpResponse {
	sent_requests << RequestRecord{ method: request.method.clone(), url: request.url.clone(), headers: request.headers.clone(), body: request.body.clone() }
	if response_index >= queued_responses.len { return error('fixture response queue exhausted') }
	entry := queued_responses[response_index].clone()
	response_index++
	if entry.failure.len > 0 { return error(entry.failure) }
	return entry.response.clone()
}

fn fixture_wait(_ u64, ms u64) { timer_delays << ms }

fn fixture_env(_ u64, key &string) !string {
	if env_missing { return error('missing environment') }
	return match *key {
		'EP_SNOWFLAKE_API_KEY' { 'secret-test-token' }
		'EP_SNOWFLAKE_BASE_URL' { 'https://snowflake.invalid///' }
		else { return error('no optional role') }
	}
}

fn fixture_gunzip(_ u64, body &string) !string {
	gzip_calls++
	if *body == 'bad-gzip' { return error('unexpected EOF') }
	return body.clone()
}

fn fixture_progress(_ u64, name &string) u64 {
	progress_names << name.clone()
	return u64(progress_names.len)
}

fn fixture_substatus(_ u64, _ u64, message &string) { substatuses << message.clone() }

fn fixture_info(_ u64, _ u64, message &string) { infos << message.clone() }

fn fixture_warn(_ u64, message &string) { warnings << message.clone() }

fn fixture_input(_ u64, value &chatcompletion.JsonValue) !PromptInput {
	fields := value.object()!
	if 'bad' in fields { return error('invalid prompt input') }
	path := if v := fields['path'] { v.as_string() or { 'a.v' } } else { 'a.v' }
	text := if v := fields['text'] { v.as_string() or { 'old\n' } } else { 'old\n' }
	result := PromptInput{ cursor_path: arc.new(path), cursor_excerpt: arc.new(text.clone()), cursor_offset_in_excerpt: 1, excerpt_ranges: ExcerptRanges{ editable_350: ByteRange{0, text.len} }, events: [chatcompletion.JsonValue{ text: '"edit"' }], serialized: value.clone() }
	if track_prompt_owners { prompt_owners << result.cursor_excerpt.downgrade() }
	return result
}

fn fixture_spec(_ u64, value &chatcompletion.JsonValue) !ExampleSpec {
	_ = value.object()!
	return ExampleSpec{ name: 'captured-name', tags: ['existing'], repository_url: 'repo', serialized: value.clone() }
}

fn fixture_markdown(_ u64, markdown &string) !ExampleSpec {
	return ExampleSpec{ name: markdown.clone(), tags: ['markdown'] }
}

fn fixture_format(_ u64, format &string) !RequestedFormat {
	if *format == 'good' || *format == 'invalid-range' {
		return RequestedFormat{ name: format.clone() }
	}
	return error('unknown format')
}

fn fixture_range(_ u64, format &RequestedFormat, ranges &ExcerptRanges) ByteRange {
	if format.name == 'invalid-range' { return ByteRange{0, 999} }
	return ranges.editable_350
}

fn fixture_event(_ u64, event &chatcompletion.JsonValue) string { return event.text.clone() }

fn fixture_diff(_ u64, old &string, new &string, start u32, new_start u32) string {
	return '@@ ${start} ${new_start} @@\n-${*old}+${*new}'
}

fn fixture_provider(_ u64) PredictionProvider {
	return PredictionProvider{ serialized: chatcompletion.JsonValue{ text: '"default"' } }
}

fn fixture_runtime() Runtime {
	queued_responses = []ResponseFixture{}
	response_index = 0
	sent_requests = []RequestRecord{}
	timer_delays = []u64{}
	substatuses = []string{}
	infos = []string{}
	warnings = []string{}
	progress_names = []string{}
	released_runtimes = 0
	gzip_calls = 0
	env_missing = false
	track_prompt_owners = false
	for prompt_owners.len > 0 {
		weak := prompt_owners.pop()
		drop_owned(weak)
	}
	return new_runtime(1, RuntimeApi{ unicode_lowercase: fixture_lowercase, release: fixture_release, send: fixture_send, wait: fixture_wait, environment: fixture_env, gunzip: fixture_gunzip, start_progress: fixture_progress, substatus: fixture_substatus, info: fixture_info, warn: fixture_warn, decode_prompt_input: fixture_input, decode_example_spec: fixture_spec, example_from_markdown: fixture_markdown, parse_format: fixture_format, excerpt_range_for_format: fixture_range, write_event: fixture_event, unified_diff_with_offsets: fixture_diff, default_provider: fixture_provider })
}

fn fixture_json(text string) chatcompletion.JsonValue {
	return chatcompletion.parse_json(&text) or { panic(err) }
}

fn response_json(body string) SnowflakeStatementResponse {
	return decode_statement_response(&body) or { panic(err) }
}

fn queue(body string, status int) {
	queued_responses << ResponseFixture{ response: HttpResponse{ status: status, body: body } }
}

fn string_cell(text string) chatcompletion.JsonValue { return fixture_json(json2.encode(text)) }

fn one_row(columns []string, cells []chatcompletion.JsonValue) SnowflakeStatementResponse {
	mut metadata := []SnowflakeColumnMeta{}
	for name in columns { metadata << SnowflakeColumnMeta{ name: name } }
	return SnowflakeStatementResponse{ code: snowflake_success_code, data: [cells], result_set_meta_data: SnowflakeResultSetMetaData{ row_type: metadata } }
}

fn column_map(response &SnowflakeStatementResponse) map[string]int {
	mut all := []string{}
	if meta := response.result_set_meta_data {
		for column in meta.row_type { all << column.name.to_lower_ascii() }
		return get_column_indices(meta.clone(), &all)
	}
	return map[string]int{}
}

fn test_prefix_parsers_preserve_exact_suffixes() {
	a := 'captured-after:2026-01-01:12:13'
	assert parse_captured_after_input(&a) or { panic('captured') } == '2026-01-01:12:13'
	b := 'accepted-after:'
	assert parse_accepted_after_input(&b) or { panic('empty accepted') } == ''
	c := 'explicitly-rejected-after:x'
	rejected := parse_rejected_after_input(&c) or { panic('rejected') }
	assert rejected.explicit && rejected.timestamp == 'x'
	d := 'rejected-after:y'
	assert !(parse_rejected_after_input(&d) or { panic('rejected') }).explicit
	e := 'rated-negative-after:t'
	rated := parse_rated_after_input(&e) or { panic('rated') }
	assert (rated.rating or { panic('rating') }) == .negative && rated.timestamp == 't'
	f := 'rated-positive-after:p'
	assert (parse_rated_after_input(&f) or { panic('rated') }).rating or { panic('positive') } == .positive
	g := 'rated-after:g'
	assert (parse_rated_after_input(&g) or { panic('rated') }).rating == none
	h := 'requested-after:h'
	i := 'settled-after:i'
	assert parse_requested_after_input(&h) or { panic('requested') } == 'h'
	assert parse_settled_after_input(&i) or { panic('settled') } == 'i'
	assert parse_captured_after_input(&h) == none
}

fn test_snowflake_wire_defaults_strict_types_and_large_numbers() {
	response := response_json('{"data":[[18446744073709551615,null,true,"x"]],"resultSetMetaData":{"rowType":[{"name":"TIME"},{}],"numRows":9223372036854775807,"partitionInfo":[{},{}]}}')
	assert response.data[0][0].text == '18446744073709551615'
	meta := response.result_set_meta_data or { panic('meta') }
	assert meta.num_rows or { panic('rows') } == i64(9223372036854775807)
	assert meta.row_type[1].name == '' && meta.partition_info.len == 2
	assert response_json('{}').data.len == 0
	for invalid in ['{"data":null}', '{"code":5}', '{"resultSetMetaData":{"rowType":[{"name":null}]}}',
		'{"resultSetMetaData":{"numRows":9223372036854775808}}', '{"resultSetMetaData":{"numRows":1.0}}'] {
		if _ := decode_statement_response(&invalid) {
			assert false, invalid
		}
	}
}

fn test_case_insensitive_columns_and_last_nonnull_continuation() {
	response := response_json('{"data":[["first"],[],[null],[9007199254740993],[null]],"resultSetMetaData":{"rowType":[{"name":"CONTINUATION_TIME"}]}}')
	indices := column_map(&response)
	assert indices['continuation_time'] == 0
	assert last_continuation_timestamp_from_response(&response, &indices) or { panic('stamp') } == '9007199254740993'
}

fn test_six_queries_and_version_binding_order() {
	state := QueryRetryState{ resume_after: 'date', remaining_limit: 8, offset: 3 }
	bindings := fixture_json(query_bindings(.rejected, &state, true, none, MinCaptureVersion{ major: 1, minor: 2, patch: 3 })).object() or { panic(err) }
	assert bindings['1'].text.contains('Rejected (Explicit)')
	assert bindings['3'].text.contains('1002003') && bindings['4'].text.contains('1002003')
	assert bindings['5'].text.contains('8') && bindings['6'].text.contains('3')
	rated := fixture_json(query_bindings(.rated, &state, false, .negative, none)).object() or { panic(err) }
	assert rated['1'].text.contains('Negative') && rated['2'].text.contains('Negative')
	settled := fixture_json(query_bindings(.settled, &state, false, none, MinCaptureVersion{ major: 9 })).object() or { panic(err) }
	assert settled.len == 3
	assert format_limit(none) == 'NULL'
	assert format_limit(u64(0)) == '0'
	for kind in [QueryKind.rejected, .accepted, .requested, .captured, .settled, .rated] {
		sql := query_statement(kind)
		assert sql.contains('ORDER BY requested_at ASC') && sql.contains('LIMIT ?') && sql.contains('OFFSET ?')
	}
	assert !query_statement(.settled).contains('SPLIT_PART')
	assert query_statement(.rated).contains('rated_inputs:cursor_excerpt IS NOT NULL')
}

fn test_post_polling_and_gzip_partition_headers() {
	runtime := fixture_runtime()
	queue('{"code":"333334","statementHandle":"handle"}', 202)
	queued_responses << ResponseFixture{ response: HttpResponse{ status: 200, content_encoding: 'GZIP', body: '{"code":"090001","data":[]}' } }
	base := 'https://snowflake.invalid///'
	token := 'token'
	request := '{}'
	response := run_sql_with_polling(&runtime, &base, &token, &request, 7) or { panic(err) }
	assert response.code or { panic('code') } == snowflake_success_code
	assert timer_delays == [u64(2000)] && gzip_calls == 1
	assert sent_requests[0].url == 'https://snowflake.invalid/api/v2/statements'
	assert sent_requests[1].url.ends_with('/handle?partition=0')
	assert sent_requests[0].headers['Authorization'] == 'Bearer token'
	assert sent_requests[1].headers['Accept-Encoding'] == 'gzip'
	assert substatuses == ['polling (0)']
}

fn test_partition_transient_retries_and_permanent_error() {
	runtime := fixture_runtime()
	queued_responses << ResponseFixture{ failure: 'unexpected EOF' }
	queued_responses << ResponseFixture{ response: HttpResponse{ status: 200, read_error: 'body closed' } }
	queued_responses << ResponseFixture{ failure: 'peer closed connection without sending TLS close_notify' }
	queue('{"code":"090001"}', 200)
	base := 'https://example.invalid'
	token := 't'
	handle := 'h'
	_ := fetch_partition_with_retries(&runtime, &base, &token, &handle, 1) or { panic(err) }
	assert response_index == 4 && timer_delays == [u64(500), 1000, 2000]
	queue('bad', 403)
	if _ := fetch_partition_with_retries(&runtime, &base, &token, &handle, 1) {
		assert false
	} else {
		assert err.msg().contains('http 403')
	}
	assert response_index == 5 && timer_delays.len == 3
}

fn test_empty_malformed_and_timeout_http_responses() {
	runtime := fixture_runtime()
	base := 'https://example.invalid'
	token := 't'
	handle := 'h'
	request := '{}'
	queue('', 200)
	if _ := fetch_partition(&runtime, &base, &token, &handle, 2) {
		assert false
	} else {
		assert err.msg().contains('partition 2 returned empty')
	}
	queue('not json', 200)
	if _ := fetch_partition(&runtime, &base, &token, &handle, 3) {
		assert false
	} else {
		assert err.msg().contains('partition 3 response JSON')
	}
	queue('{"code":"000630","message":"Query TIMEOUT"}', 500)
	if _ := run_sql(&runtime, &base, &token, &request) {
		assert false
	} else {
		assert is_snowflake_timeout_error(err.msg())
	}
	queue('{"code":"000630","message":"other"}', 500)
	if _ := run_sql(&runtime, &base, &token, &request) {
		assert false
	} else {
		assert err.msg().contains('http 500')
	}
	queue('{"code":"333334"}', 202)
	if _ := run_sql_with_polling(&runtime, &base, &token, &request, 0) {
		assert false
	} else {
		assert err.msg().contains('missing statementHandle')
	}
}

fn fixture_identity_parser(_ &Runtime, response &SnowflakeStatementResponse, _ &map[string]int) ![]Example {
	response_success(response)!
	mut result := []Example{}
	for row in response.data {
		if row.len > 0 {
			result << Example{ spec: ExampleSpec{ name: row[0].as_string() or { '' } } }
		}
	}
	return result
}

fn fixture_bindings(state &QueryRetryState) string {
	return query_bindings(.requested, state, false, none, none)
}

fn test_partition_timeout_continues_with_remaining_limit_and_reset_offset() {
	runtime := fixture_runtime()
	queue('{"code":"090001","statementHandle":"h","data":[["a","t1"]],"resultSetMetaData":{"numRows":5,"rowType":[{"name":"request_id"},{"name":"continuation_time"}],"partitionInfo":[{},{}]}}', 200)
	queue('{"code":"000630","message":"timeout"}', 500)
	queue('{"code":"000630","message":"timeout"}', 500)
	queue('{"code":"090001","data":[["b","t2"]],"resultSetMetaData":{"rowType":[{"name":"request_id"},{"name":"continuation_time"}]}}', 200)
	statement := 'SELECT ?'
	examples := fetch_examples_with_query(&runtime, 1, &statement, QueryRetryState{ resume_after: 'start', remaining_limit: 2, offset: 99 }, fixture_bindings, &['request_id'], fixture_identity_parser) or { panic(err) }
	assert examples.len == 2 && examples[0].spec.name == 'a' && examples[1].spec.name == 'b'
	assert sent_requests.len == 4
	request := fixture_json(sent_requests[2].body.clone()).object() or { panic(err) }
	bindings := request['bindings'].object() or { panic(err) }
	assert bindings['1'].text.contains('t1')
	assert bindings['4'].text.contains('1') && bindings['5'].text.contains('0')
	assert substatuses.contains('retrying from t1 (1)') && substatuses.contains('retrying from t1 (2)')
}

fn test_empty_fetch_avoids_environment_and_timeout_without_rows_fails() {
	runtime := fixture_runtime()
	env_missing = true
	assert (fetch_requested_examples_after(&runtime, &[]string{}, none, 0, none) or { panic(err) }).len == 0
	assert sent_requests.len == 0 && progress_names.len == 0
	env_missing = false
	queue('{"code":"000630","message":"timeout"}', 500)
	if _ := fetch_requested_examples_after(&runtime, &['date'], none, 0, none) {
		assert false
	} else {
		assert is_snowflake_timeout_error(err.msg())
	}
	assert sent_requests.len == 1
}

fn test_requested_and_rated_rows_skip_invalid_inputs_and_build_feedback() {
	runtime := fixture_runtime()
	requested := one_row(['request_id', 'device_id', 'time', 'input', 'zed_version'], [
		string_cell('r'),
		string_cell('d'),
		string_cell('t'),
		fixture_json('{}'),
		string_cell('1.0.0'),
	])
	indices := column_map(&requested)
	examples := requested_examples_from_response(&runtime, &requested, &indices) or { panic(err) }
	assert examples.len == 1 && examples[0].spec.tags == ['requested']
	assert examples[0].spec.cursor_position == 'o[CURSOR_POSITION]ld\n'
	assert examples[0].spec.edit_history == '"edit"\n'
	rated := one_row(['inputs', 'output', 'rating', 'time', 'feedback', 'experiment_name', 'environment'], [
		fixture_json('{}'),
		string_cell('patch'),
		string_cell('Negative'),
		string_cell('stamp'),
		string_cell('help'),
		string_cell('exp'),
		string_cell('env'),
	])
	rated_indices := column_map(&rated)
	negative := rated_examples_from_response(&runtime, &rated, &rated_indices) or { panic(err) }
	assert negative[0].spec.name == 'rated--stamp'
	assert negative[0].spec.tags == ['rated:negative', 'experiment:exp', 'environment:env']
	assert negative[0].spec.rejected_patch or { panic('patch') } == 'patch'
	assert negative[0].spec.human_feedback[0].message == 'help'
	invalid := one_row(['inputs', 'output', 'rating', 'time'], [
		fixture_json('{"bad":true}'),
		string_cell('p'),
		string_cell('Positive'),
		string_cell('t'),
	])
	invalid_indices := column_map(&invalid)
	assert (rated_examples_from_response(&runtime, &invalid, &invalid_indices) or { panic(err) }).len == 0
	assert warnings.last().contains('failed to parse inputs')
}

fn test_accepted_and_rejected_builders_keep_prompt_and_prediction_semantics() {
	runtime := fixture_runtime()
	input := fixture_input(0, &chatcompletion.JsonValue{ text: '{}' }) or { panic(err) }
	accepted := build_accepted_example(&runtime, 'a', 'd', 't', input.clone(), 'prompt', 'new\n', none, none)
	assert accepted.spec.expected_patches.len == 0 && accepted.spec.rejected_patch == none
	assert accepted.predictions[0].actual_patch or { panic('patch') } == '--- a/a.v\n+++ b/a.v\n@@ 0 0 @@\n-old\n+new\n'
	assert (accepted.prompt or { panic('prompt') }).expected_output or { panic('output') } == 'new\n'
	rejected := build_rejected_example(&runtime, 'r', 'd', 't', input.clone(), 'prompt', 'bad', 'settled', true, 'Explicit', none)
	assert rejected.spec.tags == ['rejection:explicit']
	assert rejected.spec.expected_patches.len == 1
	assert (rejected.spec.telemetry or { panic('telemetry') }).was_shown
	assert (rejected.prompt or { panic('prompt') }).rejected_output or { panic('output') } == 'bad'
	assert input.cursor_excerpt.strong_count() == 3
}

fn test_captured_and_settled_rows_preserve_spec_and_format_validation() {
	runtime := fixture_runtime()
	captured := one_row(['request_id', 'device_id', 'time', 'input', 'example',
		'settled_editable_region'], [string_cell('r'), string_cell('d'), string_cell('t'),
		fixture_json('{}'), fixture_json('{}'), string_cell('fixed')])
	indices := column_map(&captured)
	examples := captured_examples_from_response(&runtime, &captured, &indices) or { panic(err) }
	assert examples[0].spec.name == 'captured-name' && examples[0].spec.tags == ['existing']
	assert examples[0].spec.expected_patches.len == 1
	assert (examples[0].spec.telemetry or { panic('telemetry') }).request_id == 'r'
	settled := one_row(['request_id', 'device_id', 'time', 'input', 'requested_output',
		'settled_editable_region', 'requested_format'], [string_cell('r'), string_cell('d'),
		string_cell('t'), fixture_json('{}'), string_cell('bad'), string_cell('good'),
		string_cell('invalid-range')])
	settled_indices := column_map(&settled)
	invalid_range := settled_examples_from_response(&runtime, &settled, &settled_indices) or { panic(err) }
	assert invalid_range.len == 1 && invalid_range[0].spec.expected_patches.len == 0
	assert warnings.last().contains('malformed requested range')
}

fn test_rated_positive_fallback_and_multiline_patch_offsets() {
	runtime := fixture_runtime()
	input := fixture_input(0, &chatcompletion.JsonValue{ text: '{}' }) or { panic(err) }
	positive := build_rated_example(&runtime, 'id', 'd', 't', input, 'raw-patch', none, 'Positive', '', none, none, none)
	assert positive.spec.expected_patches == ['raw-patch'] && positive.spec.rejected_patch == none
	path := 'src/file.v'
	excerpt := 'line\nold\ntail'
	output := 'new\n'
	patch := build_output_patch(&runtime, &path, &excerpt, ByteRange{5, 9}, &output)
	assert patch.contains('@@ 1 1 @@\n-old\n+new\n')
	assert build_cursor_position(&excerpt, 999).ends_with('[CURSOR_POSITION]')
}

fn test_runtime_arc_retention_and_final_drop() {
	first := fixture_runtime()
	second := first.clone()
	assert first.resource.strong_count() == 2
	drop_owned(first)
	assert released_runtimes == 0 && second.resource.strong_count() == 1
	drop_owned(second)
	assert released_runtimes == 1
}

fn test_lossy_error_previews_and_invalid_utf8_json() {
	runtime := fixture_runtime()
	truncated := [u8(0xe2), 0x82]
	assert utf8_lossy(&truncated) == '�'
	overlong := [u8(0xf0), 0x80, 0x80, 0x80]
	assert utf8_lossy(&overlong) == '����'
	raw := truncated.bytestr()
	queue(raw, 403)
	base := 'https://example.invalid'
	token := 't'
	handle := 'h'
	if _ := fetch_partition(&runtime, &base, &token, &handle, 0) {
		assert false
	} else {
		assert err.msg().ends_with(': �')
	}
	invalid_json := [u8(123), 34, 120, 34, 58, 34, 0xff, 34, 125].bytestr()
	if _ := decode_statement_response(&invalid_json) {
		assert false
	} else {
		assert err.msg().contains('UTF-8')
	}
}

fn fixture_lowercase(_ u64, text &string) string { return text.replace('İ', 'i\u0307').to_lower() }

fn test_nested_prompt_arc_clone_and_drop() {
	runtime := fixture_runtime()
	input := fixture_input(0, &chatcompletion.JsonValue{ text: '{}' }) or { panic(err) }
	keeper := input.cursor_excerpt.clone()
	accepted := build_accepted_example(&runtime, 'a', 'd', 't', input.clone(), none, 'new', none, none)
	rejected := build_rejected_example(&runtime, 'r', 'd', 't', input.clone(), none, 'bad', none, false, 'İ', none)
	copied := accepted.clone()
	assert rejected.spec.tags == ['rejection:i\u0307']
	assert keeper.strong_count() == 5
	drop_owned(accepted)
	drop_owned(rejected)
	drop_owned(copied)
	assert keeper.strong_count() == 2
	drop_owned(input)
	assert keeper.strong_count() == 1
	weak := keeper.downgrade()
	drop_owned(keeper)
	assert weak.upgrade() == none
}

fn test_query_aggregation_releases_each_prompt_owner() {
	runtime := fixture_runtime()
	track_prompt_owners = true
	first := '{"code":"090001","statementHandle":"h","data":[["a","d","t",{}]],"resultSetMetaData":{"rowType":[{"name":"request_id"},{"name":"device_id"},{"name":"time"},{"name":"input"}],"partitionInfo":[{},{}]}}'
	second := '{"code":"090001","data":[["b","d","t",{}]]}'
	queue(first, 200)
	queue(second, 200)
	queue(first, 200)
	queue(second, 200)
	dates := ['first', 'second']
	examples := fetch_requested_examples_after(&runtime, &dates, none, 0, none) or { panic(err) }
	assert examples.len == 4 && prompt_owners.len == 4
	for index := 0; index < prompt_owners.len; index++ {
		owner := prompt_owners[index].upgrade() or { panic('live prompt') }
		assert owner.strong_count() == 2
		drop_owned(owner)
	}
	drop_owned(examples)
	for index := 0; index < prompt_owners.len; index++ {
		assert prompt_owners[index].upgrade() == none
	}
}
