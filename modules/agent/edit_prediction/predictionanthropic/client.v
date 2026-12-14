// SPDX-License-Identifier: GPL-3.0-or-later
module predictionanthropic

import modules.llm.providers.anthropicclient as wire
import json2

pub fn new_plain(mut host Host) !PlainLlmClient {
	http := host.new_http_client()!
	name := 'ANTHROPIC_API_KEY'
	key := host.environment(&name) or { return error('ANTHROPIC_API_KEY environment variable not set') }
	return PlainLlmClient{ http_client: http, api_key: key }
}

pub fn completion_request(model &string, max_tokens u64, messages []wire.Message) wire.Request {
	return wire.Request{ model: model.clone(), max_tokens: max_tokens, messages: messages }
}

pub fn (client &PlainLlmClient) generate(model &string, max_tokens u64, messages []wire.Message, mut host Host) !wire.Response {
	return plain_generate(client, model, max_tokens, messages, mut host)!
}

fn plain_generate(client &PlainLlmClient, model &string, max_tokens u64, messages []wire.Message, mut host Host) !wire.Response {
	request := completion_request(model, max_tokens, messages)
	return host.non_streaming(client.http_client.get(), &api_url, &client.api_key, &request)!
}

pub fn (client &PlainLlmClient) generate_streaming(model &string, max_tokens u64, messages []wire.Message, mut progress Progress, mut host Host) !wire.Response {
	return plain_generate_streaming(client, model, max_tokens, messages, mut progress, mut host)!
}

fn plain_generate_streaming(client &PlainLlmClient, model &string, max_tokens u64, messages []wire.Message, mut progress Progress, mut host Host) !wire.Response {
	request := completion_request(model, max_tokens, messages)
	stream := host.stream_open(client.http_client.get(), &api_url, &client.api_key, &request)!
	mut response := []wire.Response{}
	mut text_content := ''
	for {
		item := host.stream_next(stream.get())!
		if item.done { break }
		if item.event.kind == .message_start {
			response = [item.event.message.clone()]
		} else if item.event.kind == .content_block_delta && item.event.delta.kind == .text_delta {
			text_content += item.event.delta.text
			progress.on_progress(u64(text_content.len), &text_content)
		}
	}
	if response.len == 0 { return error('No response received') }
	result := response.pop()
	if result.content.len == 0 && text_content.len > 0 {
		return wire.Response{
			id:                    result.id.clone()
			response_type:         result.response_type.clone()
			role:                  result.role
			content:               [wire.ResponseContent{ kind: .text, text: text_content }]
			model:                 result.model.clone()
			stop_reason:           clone_optional(result.stop_reason)
			stop_sequence:         clone_optional(result.stop_sequence)
			usage:                 result.usage.clone()
			input_transformations: result.input_transformations.clone()
		}
	}
	return result
}

pub fn column_count() int { return 4 }

pub fn (row &CacheRow) bind(statement &ClientResource, start_index int, mut host Host) !int {
	mut next := host.bind_text(statement, start_index, row.request_hash.clone())!
	next = host.bind_text(statement, next, clone_optional(row.request))!
	next = host.bind_text(statement, next, clone_optional(row.response))!
	return host.bind_text(statement, next, clone_optional(row.batch_id))!
}

fn clone_optional(value ?string) ?string {
	if item := value { return item.clone() }
	return none
}

pub fn new_batch(cache_path &string, mut host Host) !BatchingLlmClient {
	http := host.new_http_client()!
	name := 'ANTHROPIC_API_KEY'
	key := host.environment(&name) or { return error('ANTHROPIC_API_KEY environment variable not set') }
	connection := host.open_database(cache_path)!
	parameters := []?string{}
	host.execute(connection.get(), &create_cache_sql, &parameters)!
	return BatchingLlmClient{ connection: connection, http_client: http, api_key: key }
}

pub fn (client &BatchingLlmClient) lookup(model &string, max_tokens u64, messages &[]wire.Message, seed ?u64, mut host Host) !OptionalResponse {
	hash := request_hash(model, max_tokens, messages, seed)
	mut mutex := unsafe { client.mutex.value }
	mutex.lock()
	defer { mutex.unlock() }
	parameters := [?string(hash)]
	rows := host.select(client.connection.get(), &lookup_sql, &parameters)!
	if rows.len == 0 || rows[0].values.len == 0 { return OptionalResponse{} }
	text := rows[0].values[0] or { return OptionalResponse{} }
	response := host.parse_response(&text) or { return OptionalResponse{} }
	return OptionalResponse{ values: [response] }
}

pub fn (client &BatchingLlmClient) mark_for_batch(model &string, max_tokens u64, messages &[]wire.Message, seed ?u64, mut host Host) ! {
	hash := request_hash(model, max_tokens, messages, seed)
	mut serializable := []SerializableMessage{}
	for message in *messages {
		serializable << SerializableMessage{ role: message.role.str(), content: message_content_to_string(&message.content) }
	}
	serialized := json2.encode(SerializableRequest{ model: model.clone(), max_tokens: max_tokens, messages: serializable })
	row := CacheRow{ request_hash: hash, request: serialized }
	parameters := [?string(row.request_hash.clone()), clone_optional(row.request),
		clone_optional(row.response), clone_optional(row.batch_id)]
	mut mutex := unsafe { client.mutex.value }
	mutex.lock()
	defer { mutex.unlock() }
	host.execute(client.connection.get(), &insert_sql, &parameters)!
}

pub fn (client &BatchingLlmClient) generate(model &string, max_tokens u64, messages []wire.Message, seed ?u64, cache_only bool, mut host Host) !OptionalResponse {
	return batch_generate(client, model, max_tokens, messages, seed, cache_only, mut host)!
}

fn batch_generate(client &BatchingLlmClient, model &string, max_tokens u64, messages []wire.Message, seed ?u64, cache_only bool, mut host Host) !OptionalResponse {
	response := client.lookup(model, max_tokens, &messages, seed, mut host)!
	if response.values.len > 0 { return response }
	if !cache_only { client.mark_for_batch(model, max_tokens, &messages, seed, mut host)! }
	return OptionalResponse{}
}

/// Uploads pending requests as batches (chunked to 16k each); downloads finished batches if any.
pub fn (client &BatchingLlmClient) sync_batches(mut host Host) ! {
	ids := client.upload_pending_requests(mut host)!
	_ = ids.len
	client.download_finished_batches(mut host)!
}

pub fn (client &BatchingLlmClient) pending_batch_count(mut host Host) !u64 {
	mut mutex := unsafe { client.mutex.value }
	mutex.lock()
	defer { mutex.unlock() }
	parameters := []?string{}
	rows := host.select(client.connection.get(), &pending_count_sql, &parameters)!
	if rows.len == 0 || rows[0].values.len == 0 { return 0 }
	value := rows[0].values[0] or { return 0 }
	return u64(value.int())
}

pub fn message_content_to_string(content &[]wire.RequestContent) string {
	mut parts := []string{}
	for block in *content { if block.kind == .text { parts << block.text.clone() } }
	return parts.join('\n')
}

pub fn plain(mut host Host) !AnthropicClient { return new_plain(mut host)! }

pub fn batch(path &string, mut host Host) !AnthropicClient { return new_batch(path, mut host)! }

pub fn dummy() AnthropicClient { return Dummy{} }

pub fn (client &AnthropicClient) generate(model &string, max_tokens u64, messages []wire.Message, seed ?u64, cache_only bool, mut host Host) !OptionalResponse {
	match client {
		PlainLlmClient {
			return OptionalResponse{ values: [client.generate(model, max_tokens, messages, mut host)!] }
		}
		BatchingLlmClient {
			return client.generate(model, max_tokens, messages, seed, cache_only, mut host)!
		}
		Dummy { panic('Dummy LLM client is not expected to be used') }
	}
}

pub fn (client &AnthropicClient) generate_streaming(model &string, max_tokens u64, messages []wire.Message, mut progress Progress, mut host Host) !OptionalResponse {
	match client {
		PlainLlmClient {
			return OptionalResponse{ values: [client.generate_streaming(model, max_tokens, messages, mut progress, mut host)!] }
		}
		BatchingLlmClient { return error('Streaming not supported with batching client') }
		Dummy { panic('Dummy LLM client is not expected to be used') }
	}
}

pub fn (client &AnthropicClient) sync_batches(mut host Host) ! {
	match client {
		PlainLlmClient {}
		BatchingLlmClient { client.sync_batches(mut host)! }
		Dummy { panic('Dummy LLM client is not expected to be used') }
	}
}

pub fn (client &AnthropicClient) pending_batch_count(mut host Host) !u64 {
	return match client {
		PlainLlmClient { u64(0) }
		BatchingLlmClient { client.pending_batch_count(mut host)! }
		Dummy { panic('Dummy LLM client is not expected to be used') }
	}
}

pub fn (client &AnthropicClient) import_batches(ids &[]string, mut host Host) ! {
	match client {
		PlainLlmClient { return error('Import batches is only supported with batching client') }
		BatchingLlmClient { client.import_batches(ids, mut host)! }
		Dummy { panic('Dummy LLM client is not expected to be used') }
	}
}
