module predictionanthropic

import modules.llm.providers.anthropicclient as wire
import json2
import sync.arc

#include "@VMODROOT/modules/agent/edit_prediction/predictionanthropic/test_release.h"

fn C.prediction_anthropic_reset()
fn C.prediction_anthropic_release(u64)
fn C.prediction_anthropic_count(u64) u64

fn counted_release(id u64) { C.prediction_anthropic_release(id) }

struct TestHost {
	MissingHost
mut:
	cache           map[string]CacheRow
	backup          map[string]CacheRow
	results         []BatchResult
	status          BatchStatus = BatchStatus{ id: 'batch-1', processing_status: 'ended' }
	created         int
	bound           []?string
	requests        []wire.Request
	batches         [][]BatchRequest
	statements      []string
	logs            []string
	events          []wire.Event
	event_index     int
	stream_failure  int = -1
	serialized_size int = 20
	select_count    int
	fail_update     bool
	fail_create     bool
	fail_retrieve   bool
	missing_key     bool
}

fn (mut host TestHost) new_http_client() !arc.Arc[ClientResource] {
	return resource(1, counted_release)
}

fn (mut host TestHost) environment(name &string) ?string {
	assert *name == 'ANTHROPIC_API_KEY'
	if host.missing_key { return none }
	return 'secret'.to_owned()
}

fn (mut host TestHost) open_database(path &string) !arc.Arc[ClientResource] {
	assert *path == 'cache.db'
	return resource(2, counted_release)
}

fn value_at(values &[]?string, index int) string {
	value := (*values)[index] or { return '' }
	return value.clone()
}

fn (mut host TestHost) execute(connection &ClientResource, query &string, params &[]?string) ! {
	assert connection.id == 2
	host.statements << query.clone()
	if *query == create_cache_sql { return }
	if host.fail_update { return error('write failed') }
	if *query == insert_sql {
		key := value_at(params, 0)
		if key !in host.cache {
			host.cache[key] = CacheRow{ request_hash: key.clone(), request: clone_optional((*params)[1]), response: clone_optional((*params)[2]), batch_id: clone_optional((*params)[3]) }
		}
	} else if *query == upload_sql {
		key := value_at(params, 1)
		previous := host.cache[key].clone()
		host.cache[key] = CacheRow{ request_hash: key.clone(), request: clone_optional(previous.request), response: clone_optional(previous.response), batch_id: clone_optional((*params)[0]) }
	} else if *query == import_sql {
		key := value_at(params, 0)
		previous := host.cache[key].clone()
		host.cache[key] = CacheRow{ request_hash: key.clone(), request: clone_optional(previous.request), response: clone_optional((*params)[2]), batch_id: clone_optional((*params)[3]) }
	} else if *query == download_sql {
		key := value_at(params, 1)
		if key in host.cache {
			previous := host.cache[key].clone()
			host.cache[key] = CacheRow{ request_hash: key.clone(), request: clone_optional(previous.request), response: clone_optional((*params)[0]), batch_id: clone_optional(previous.batch_id) }
		}
	} else {
		return error('unexpected SQL')
	}
}

fn (mut host TestHost) select(connection &ClientResource, query &string, params &[]?string) ![]SqlRow {
	assert connection.id == 2
	mut result := []SqlRow{}
	if *query == lookup_sql {
		key := value_at(params, 0)
		if row := host.cache[key] {
			if response := row.response { result << SqlRow{ values: [?string(response.clone())] } }
		}
	} else if *query == pending_count_sql {
		mut count := 0
		for _, row in host.cache { if row.batch_id != none && row.response == none { count++ } }
		result << SqlRow{ values: [?string(count.str())] }
	} else if *query == pending_ids_sql {
		mut seen := map[string]bool{}
		for _, row in host.cache {
			if row.response == none {
				if id := row.batch_id { seen[id] = true }
			}
		}
		for id, _ in seen { result << SqlRow{ values: [?string(id.clone())] } }
	} else if *query == pending_requests_sql {
		assert value_at(params, 0) == '16000'
		host.select_count++
		mut keys := host.cache.keys()
		keys.sort()
		for key in keys {
			row := host.cache[key].clone()
			if row.batch_id == none && row.response == none {
				result << SqlRow{
					values: [?string(row.request_hash.clone()), clone_optional(row.request)]
				}
			}
			if result.len == 16000 { break }
		}
	} else {
		return error('unexpected select')
	}
	return result
}

fn (mut host TestHost) begin_savepoint(connection &ClientResource, name &string) ! {
	_ = connection.id
	host.backup = host.cache.clone()
	host.statements << 'begin ${*name}'
}

fn (mut host TestHost) release_savepoint(connection &ClientResource, name &string) ! {
	_ = connection.id
	host.statements << 'release ${*name}'
}

fn (mut host TestHost) rollback_savepoint(connection &ClientResource, name &string) ! {
	_ = connection.id
	host.cache = host.backup.clone()
	host.statements << 'rollback ${*name}'
}

fn (mut host TestHost) bind_text(statement &ClientResource, index int, value ?string) !int {
	_ = statement.id
	host.bound << value
	return index + 1
}

fn (mut host TestHost) non_streaming(http &ClientResource, url &string, key &string, request &wire.Request) !wire.Response {
	assert http.id == 1 && *url == api_url && *key == 'secret'
	host.requests << request.clone()
	return fixture_response('completion', []wire.ResponseContent{})
}

fn (mut host TestHost) stream_open(http &ClientResource, url &string, key &string, request &wire.Request) !arc.Arc[ClientResource] {
	assert http.id == 1 && *url == api_url && *key == 'secret'
	host.requests << request.clone()
	host.event_index = 0
	return resource(3, counted_release)
}

fn (mut host TestHost) stream_next(stream &ClientResource) !StreamItem {
	assert stream.id == 3
	if host.stream_failure == host.event_index { return error('stream failed') }
	if host.event_index == host.events.len { return StreamItem{ done: true } }
	item := host.events[host.event_index].clone()
	host.event_index++
	return StreamItem{ event: item }
}

fn (mut host TestHost) parse_response(text &string) !wire.Response {
	return json2.decode[wire.Response](*text)!
}

fn (mut host TestHost) serialize_response(value &wire.Response) !string {
	return json2.encode(*value)
}

fn (mut host TestHost) serialize_batch_request(request &BatchRequest) !string {
	assert request.custom_id.starts_with('req_hash_')
	return 'x'.repeat(host.serialized_size)
}

fn (mut host TestHost) retrieve_batch(http &ClientResource, url &string, key &string, id &string) !BatchStatus {
	_ = http.id
	_ = url.len
	_ = key.len
	_ = id.len
	if host.fail_retrieve { return error('retrieve failed') }
	return host.status.clone()
}

fn (mut host TestHost) retrieve_batch_results(http &ClientResource, url &string, key &string, id &string) ![]BatchResult {
	_ = http.id
	_ = url.len
	_ = key.len
	_ = id.len
	return host.results.clone()
}

fn (mut host TestHost) create_batch(http &ClientResource, url &string, key &string, requests &[]BatchRequest) !BatchStatus {
	assert http.id == 1 && *url == api_url && *key == 'secret'
	if host.fail_create { return error('create failed') }
	host.batches << requests.clone()
	host.created++
	return BatchStatus{ id: 'batch-${host.created}' }
}

fn (mut host TestHost) log(level &string, message &string) { host.logs << '${*level}: ${*message}' }

struct TestProgress {
mut:
	lengths []u64
	texts   []string
}

fn (mut progress TestProgress) on_progress(bytes u64, text &string) {
	progress.lengths << bytes
	progress.texts << text.clone()
}

fn fixture_message(role wire.Role, text string) wire.Message {
	return wire.Message{ role: role, content: [wire.RequestContent{ kind: .text, text: text }] }
}

fn fixture_response(id string, content []wire.ResponseContent) wire.Response {
	return wire.Response{ id: id, response_type: 'message', role: .assistant, model: 'm', content: content, stop_reason: 'end_turn', usage: wire.Usage{ input_tokens: 2, output_tokens: 3 } }
}

fn make_batch(mut host TestHost) BatchingLlmClient {
	path := 'cache.db'
	return new_batch(&path, mut host) or { panic(err) }
}

fn pending_row(hash string, role string) CacheRow {
	text := json2.encode(SerializableRequest{ model: 'm', max_tokens: 123, messages: [SerializableMessage{ role: role, content: 'hello' }] })
	return CacheRow{ request_hash: hash, request: text }
}

fn test_hash_text_extraction_roles_and_seed() {
	blocks := [wire.RequestContent{ kind: .text, text: 'one' },
		wire.RequestContent{ kind: .thinking, thinking: 'hidden' },
		wire.RequestContent{ kind: .text, text: 'two' }]
	assert message_content_to_string(&blocks) == 'one\ntwo'
	empty := []u8{}
	assert siphash13(&empty) == u64(0xd1fba762150c532c)
	model := 'm'
	user := [fixture_message(.user, 'hello')]
	assistant := [fixture_message(.assistant, 'hello')]
	assert request_hash(&model, 12, &user, none) == request_hash(&model, 12, &assistant, none)
	assert request_hash(&model, 12, &user, none) != request_hash(&model, 12, &user, 0)
	assert request_hash(&model, 12, &user, 0) != request_hash(&model, 12, &user, 1)
	assert request_hash(&model, 12, &user, none).len == 16
}

fn test_cache_bind_lookup_miss_insertion_and_invalid_response() {
	mut host := TestHost{}
	client := make_batch(mut host)
	model := 'm'
	messages := [fixture_message(.system, 'hello')]
	miss := client.generate(&model, 12, messages.clone(), none, true, mut host) or { panic(err) }
	assert miss.values.len == 0 && host.cache.len == 0
	client.mark_for_batch(&model, 12, &messages, none, mut host) or { panic(err) }
	client.mark_for_batch(&model, 12, &messages, none, mut host) or { panic(err) }
	assert host.cache.len == 1
	hash := request_hash(&model, 12, &messages, none)
	saved := host.cache[hash].request or { panic('request') }
	decoded := json2.decode[SerializableRequest](saved) or { panic(err) }
	assert decoded.messages[0].role == 'system' && decoded.messages[0].content == 'hello'
	valid := fixture_response('r', []wire.ResponseContent{})
	host.cache[hash] = CacheRow{ request_hash: hash.clone(), response: json2.encode(valid) }
	found := client.lookup(&model, 12, &messages, none, mut host) or { panic(err) }
	assert found.response() or { panic('response') }.id == 'r'
	host.cache[hash] = CacheRow{ request_hash: hash.clone(), response: 'invalid' }
	assert client.lookup(&model, 12, &messages, none, mut host) or { panic(err) }.values.len == 0
	row := CacheRow{ request_hash: 'hash', request: 'request', batch_id: 'batch' }
	statement := resource(4, counted_release)
	assert column_count() == 4
	assert row.bind(statement.get(), 2, mut host) or { panic(err) } == 6
	assert host.bound.len == 4
	assert host.bound[0] == ?string('hash') && host.bound[1] == ?string('request')
	assert host.bound[2] == none && host.bound[3] == ?string('batch')
}

fn test_streaming_byte_progress_message_replacement_and_existing_content() {
	mut host := TestHost{
		events: [
			wire.Event{ kind: .message_start, message: fixture_response('first', []wire.ResponseContent{}) },
			wire.Event{ kind: .content_block_delta, delta: wire.ContentDelta{ kind: .text_delta, text: 'é' } },
			wire.Event{ kind: .ping },
			wire.Event{ kind: .content_block_delta, delta: wire.ContentDelta{ kind: .thinking_delta, thinking: 'ignored' } },
			wire.Event{ kind: .content_block_delta, delta: wire.ContentDelta{ kind: .text_delta, text: '!' } },
			wire.Event{ kind: .message_start, message: fixture_response('last', []wire.ResponseContent{}) },
		]
	}
	client := new_plain(mut host) or { panic(err) }
	model := 'm'
	mut progress := TestProgress{}
	result := client.generate_streaming(&model, 123, [fixture_message(.user, 'prompt')], mut progress, mut host) or { panic(err) }
	assert result.id == 'last' && result.content[0].text == 'é!'
	assert progress.lengths == [u64(2), 3] && progress.texts == ['é', 'é!']
	assert result.usage.input_tokens == ?u64(2) && result.stop_reason == ?string('end_turn')
	assert host.requests[0].max_tokens == 123 && host.requests[0].tools.len == 0 && host.requests[0].system == none
	host.events = [
		wire.Event{ kind: .message_start, message: fixture_response('existing', [wire.ResponseContent{ kind: .text, text: 'keep' }]) },
		wire.Event{ kind: .content_block_delta, delta: wire.ContentDelta{ kind: .text_delta, text: 'discard' } },
	]
	kept := client.generate_streaming(&model, 1, []wire.Message{}, mut progress, mut host) or { panic(err) }
	assert kept.content[0].text == 'keep'
	host.events = []wire.Event{}
	client.generate_streaming(&model, 1, []wire.Message{}, mut progress, mut host) or {
		assert err.msg() == 'No response received'
		return
	}
	assert false
}

fn test_upload_size_boundaries_pending_guard_and_role_fallback() {
	mut host := TestHost{ serialized_size: 20 }
	for hash in ['a', 'b', 'c', 'd', 'e'] {
		host.cache[hash] = pending_row(hash.clone(), if hash == 'a' {
			'unknown'
		} else {
			'assistant'
		})
	}
	client := make_batch(mut host)
	ids := upload_with_size_limit(&client, 40, mut host) or { panic(err) }
	assert ids == ['batch-1', 'batch-2', 'batch-3']
	assert host.batches.len == 3 && host.batches[0].len == 2 && host.batches[1].len == 2 && host.batches[2].len == 1
	assert host.batches[0][0].params.messages[0].role == .user
	assert host.batches[0][0].params.messages[0].content[0].text == 'hello'
	assert host.select_count == 2
	assert client.pending_batch_count(mut host) or { panic(err) } == 5
	assert 'release batch_upload' in host.statements
	mut oversized := TestHost{ serialized_size: 41 }
	oversized.cache['one'] = pending_row('one', 'system')
	other := make_batch(mut oversized)
	assert upload_with_size_limit(&other, 40, mut oversized) or { panic(err) } == ['batch-1']
	assert oversized.batches[0].len == 1 && oversized.select_count == 2
}

fn test_import_status_success_error_and_canceled_omission() {
	mut host := TestHost{
		results: [
			BatchResult{ custom_id: 'req_hash_a', message: fixture_response('r', []wire.ResponseContent{}) },
			BatchResult{ custom_id: 'req_hash_b', kind: .errored, error_type: 'rate_limit', error_message: 'later' },
			BatchResult{ custom_id: 'req_hash_c', kind: .canceled },
			BatchResult{ custom_id: 'req_hash_d', kind: .expired },
		]
	}
	host.cache['a'] = CacheRow{ request_hash: 'a', request: 'preserve' }
	client := make_batch(mut host)
	ids := ['batch-1']
	client.import_batches(&ids, mut host) or { panic(err) }
	assert host.cache.len == 2 && host.cache['a'].request == ?string('preserve')
	assert host.cache['b'].response or { panic('error') }.contains('rate_limit')
	assert host.logs.contains('info: Imported batch batch-1: 1 successful, 3 errors')
	host.status = BatchStatus{ processing_status: 'in_progress' }
	client.import_batches(&ids, mut host) or { panic(err) }
	assert host.cache.len == 2
	host.fail_retrieve = true
	client.import_batches(&ids, mut host) or {
		assert err.msg() == 'Failed to retrieve batch batch-1: retrieve failed'
		return
	}
	assert false
}

fn test_download_canceled_expired_and_transaction_rollback() {
	mut host := TestHost{
		results: [
			BatchResult{ custom_id: 'req_hash_a', kind: .canceled },
			BatchResult{ custom_id: 'req_hash_b', kind: .expired },
			BatchResult{ custom_id: 'req_hash_absent', message: fixture_response('r', []wire.ResponseContent{}) },
		]
	}
	host.cache['a'] = CacheRow{ request_hash: 'a', batch_id: 'batch-1' }
	host.cache['b'] = CacheRow{ request_hash: 'b', batch_id: 'batch-1' }
	client := make_batch(mut host)
	host.fail_update = true
	client.download_finished_batches(mut host) or { assert err.msg() == 'write failed' }
	assert host.cache['a'].response == none && 'rollback batch_download' in host.statements
	host.fail_update = false
	client.download_finished_batches(mut host) or { panic(err) }
	assert host.cache.len == 2
	assert host.cache['a'].response or { panic('canceled') }.contains('Batch request was canceled')
	assert host.cache['b'].response or { panic('expired') }.contains('Batch request expired')
	assert client.pending_batch_count(mut host) or { panic(err) } == 0
}

fn test_sync_upload_failure_and_client_dispatch() {
	mut host := TestHost{}
	client := plain(mut host) or { panic(err) }
	model := 'm'
	assert client.generate(&model, 5, [fixture_message(.user, 'hello')], none, true, mut host) or { panic(err) }.values.len == 1
	assert client.pending_batch_count(mut host) or { panic(err) } == 0
	client.sync_batches(mut host) or { panic(err) }
	ids := ['x']
	client.import_batches(&ids, mut host) or { assert err.msg() == 'Import batches is only supported with batching client' }
	mut batch_host := TestHost{ fail_create: true }
	batch_host.cache['a'] = pending_row('a', 'user')
	batch_client := make_batch(mut batch_host)
	batch_client.sync_batches(mut batch_host) or { assert err.msg() == 'create failed' }
	assert batch_host.cache['a'].batch_id == none
	mut progress := NoProgress{}
	path := 'cache.db'
	batched := batch(&path, mut batch_host) or { panic(err) }
	batched.generate_streaming(&model, 1, []wire.Message{}, mut progress, mut batch_host) or { assert err.msg() == 'Streaming not supported with batching client' }
}

fn drop_http_copy(value arc.Arc[ClientResource]) { _ = value.get().id }

fn retained_http(mut host TestHost) arc.Weak[ClientResource] {
	client := new_plain(mut host) or { panic(err) }
	weak := client.http_client.downgrade()
	copy := client.http_client.clone()
	drop_http_copy(copy)
	assert C.prediction_anthropic_count(1) == 0
	return weak
}

fn stream_failure_scope(mut host TestHost) {
	client := new_plain(mut host) or { panic(err) }
	model := 'm'
	mut progress := NoProgress{}
	client.generate_streaming(&model, 1, []wire.Message{}, mut progress, mut host) or { assert err.msg() == 'stream failed' }
	assert C.prediction_anthropic_count(3) == 1
}

fn test_arc_last_owner_release_and_failed_stream_cleanup() {
	C.prediction_anthropic_reset()
	mut host := TestHost{}
	weak := retained_http(mut host)
	assert weak.upgrade() == none && C.prediction_anthropic_count(1) == 1
	C.prediction_anthropic_reset()
	host.stream_failure = 0
	stream_failure_scope(mut host)
	assert C.prediction_anthropic_count(1) == 1 && C.prediction_anthropic_count(3) == 1
	C.prediction_anthropic_reset()
	host.missing_key = true
	new_plain(mut host) or {
		assert err.msg() == 'ANTHROPIC_API_KEY environment variable not set'
		assert C.prediction_anthropic_count(1) == 1
		return
	}
	assert false
}
