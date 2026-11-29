module lspstore

import sync.stdatomic
import json2

__global lsp_fetch_sequence = u64(1)

pub fn missing_servers_to_query[T](mut cached map[u64]T, mut fetched_servers map[u64]bool, current_servers map[u64]bool) ?map[u64]bool {
	// Empty status sets may only mean a remote peer has not synchronized yet.
	if current_servers.len == 0 { return none }
	for id in cached.keys() { if id !in current_servers { cached.delete(id) } }
	for id in fetched_servers.keys() { if id !in current_servers { fetched_servers.delete(id) } }
	mut missing := map[u64]bool{}
	for id, _ in current_servers { if id !in fetched_servers { missing[id] = true } }
	if missing.len == 0 { return none }
	return missing
}

pub fn upstream_lsp_query_server_filter(for_servers ?map[u64]bool) ?u64 {
	servers := (for_servers or { return none }).clone()
	if servers.len != 1 { return none }
	return servers.keys()[0]
}

pub fn next_lsp_fetch_id() u64 { return stdatomic.add_u64(&lsp_fetch_sequence, 1) - 1 }

pub struct RunningFetch implements IClone {
pub mut:
	id             u64
	version        u64
	version_vector map[u64]u64
	servers        map[u64]bool
	task           u64
}

pub struct RunningFetchSlot implements IClone {
pub mut:
	update ?RunningFetch
}

pub fn (mut slot RunningFetchSlot) take_finished(fetch_id u64) bool {
	if running := slot.update {
		if running.id == fetch_id {
			slot.update = none
			return true
		}
	}
	return false
}

pub fn (mut slot RunningFetchSlot) discard_if_queried(server_id u64) {
	if running := slot.update {
		if server_id in running.servers { slot.update = none }
	}
}

// Cache payloads belong to the external feature-specific cache modules. Their
// wire data stays lossless while this file owns version and server invalidation.
pub struct ServerDataCache implements IClone {
pub mut:
	values          map[u64][]string
	fetched_servers map[u64]bool
	update          ?RunningFetch
}

pub fn (mut cache ServerDataCache) remove_server_data(server_id u64) {
	cache.values.delete(server_id)
	cache.fetched_servers.delete(server_id)
	mut slot := RunningFetchSlot{ update: cache.update }
	slot.discard_if_queried(server_id)
	cache.update = slot.update
}

pub struct BufferLspData implements IClone {
pub mut:
	buffer_version     u64
	version_vector     map[u64]u64
	document_colors    ?ServerDataCache
	code_lens          ?ServerDataCache
	inlay_hints        InlayHintCache
	semantic_tokens    ?ServerDataCache
	folding_ranges     ?ServerDataCache
	document_links     ?ServerDataCache
	document_symbols   ?ServerDataCache
	lsp_requests       map[string]map[u64]u64
	chunk_lsp_requests map[string]map[string]map[u64]u64
}

pub fn BufferLspData.new(buffer_id u64, cx &LspContext) BufferLspData {
	buffer := cx.buffers[buffer_id] or { return BufferLspData{} }
	return BufferLspData{ buffer_version: buffer.version, version_vector: buffer.version_vector.clone() }
}

pub fn (mut data BufferLspData) remove_server_data(server_id u64) {
	if mut cache := data.document_colors {
		cache.remove_server_data(server_id)
		data.document_colors = cache
	}
	if mut cache := data.code_lens {
		cache.remove_server_data(server_id)
		data.code_lens = cache
	}
	data.inlay_hints.remove_server_data(server_id)
	if mut cache := data.semantic_tokens {
		cache.remove_server_data(server_id)
		data.semantic_tokens = cache
	}
	if mut cache := data.folding_ranges {
		cache.remove_server_data(server_id)
		data.folding_ranges = cache
	}
	if mut cache := data.document_links {
		cache.remove_server_data(server_id)
		data.document_links = cache
	}
	if mut cache := data.document_symbols {
		cache.remove_server_data(server_id)
		data.document_symbols = cache
	}
}

pub fn (mut data BufferLspData) reset_for_newer_buffer_version(buffer_id u64, cx &LspContext) {
	// Semantic token deltas require the preceding version's token cache.
	semantic_tokens := data.semantic_tokens
	data = BufferLspData.new(buffer_id, cx)
	data.semantic_tokens = semantic_tokens
}

pub struct LspKey implements IClone {
pub mut:
	request_type   string
	server_queried ?u64
	sender_id      u64
}

pub fn (location &SymbolLocation) file_name() ?string {
	// Project paths are already normalized RelPaths. Outside paths follow the
	// native Path component rules: trailing separators and `.` are ignored,
	// while a terminal parent component has no file name.
	mut path := location.path.clone()
	$if windows {
		if location.kind == .outside_project { path = path.replace('\\', '/') }
	}
	mut components := path.split('/').filter(it != '' && it != '.')
	if components.len == 0 { return none }
	name := components.pop()
	if name == '..' { return none }
	return name
}

pub fn should_log_lsp_request_failure(message string) bool {
	return !(message.ends_with('content modified') || message.ends_with('server cancelled the request'))
}

pub fn should_log_lsp_response_error(response_error &HostRequest) bool {
	// LSP ContentModified and ServerCancelled denote denied requests.
	return response_error.error_code !in [-32801, -32802]
}

pub fn lsp_pull_cancelled_with_retrigger(response_error &HostRequest) bool {
	if response_error.error_code != -32802 { return false }
	if data := response_error.error_data {
		decoded := json2.decode[json2.Any](data) or { return true }
		if retrigger := decoded.as_map()['retriggerRequest'] {
			if retrigger is bool { return retrigger }
		}
	}
	// Missing or malformed cancellation data defaults to retrying, as in LSP.
	return true
}
