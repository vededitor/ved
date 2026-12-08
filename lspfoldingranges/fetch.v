// SPDX-License-Identifier: GPL-3.0-or-later
module lspfoldingranges

import sync.arc

fn server_filter(servers &[]map[u64]bool) ?u64 {
	if servers.len == 0 || servers[0].len != 1 { return none }
	return servers[0].keys()[0]
}

pub fn (mut store LspStore) fetch_folding_ranges_for_buffer[H](buffer &arc.Arc[NativeLease], for_servers &[]map[u64]bool, mut host H) !Fetched {
	if project_id := host.upstream_project() {
		if !host.capable_for_proto(buffer.get().id) { return Fetched{} }
		timeout := host.request_timeout()
		request := host.start_remote_request(project_id, buffer.get().id, server_filter(for_servers), timeout)
		return fetch_remote(request, buffer, mut host)
	}
	request := host.start_local_request(buffer.get().id, for_servers)
	return fetch_local(request, mut host)
}

fn fetch_remote[H](request NativeLease, buffer &arc.Arc[NativeLease], mut host H) !Fetched {
	defer { drop_owned(request) }
	store_owner := host.upgrade_store() or { return Fetched{} }
	defer { drop_owned(store_owner) }
	mut responses := host.await_remote_response(request.id)!
	if !responses.available { return Fetched{} }
	mut pending := []DecodeRequest{}
	for responses.responses.len > 0 {
		response := responses.responses.pop_left()
		server_id := response.server_id
		decode := host.start_decode_response(response, buffer)
		pending << DecodeRequest{server_id, decode}
	}
	mut has_errors := false
	mut result := map[u64][]LspFoldingRange{}
	for pending.len > 0 {
		decode := pending.pop_left()
		ranges := await_decoded(decode, mut host) or {
			has_errors = true
			host.log_error('Failed to fetch folding ranges: ${err.msg()}')
			continue
		}
		result[ranges.server_id] = ranges.ranges.clone()
	}
	if has_errors && result.len == 0 { return error('Failed to fetch folding ranges') }
	return Fetched{true, result}
}

fn await_decoded[H](decode DecodeRequest, mut host H) !ServerRanges {
	defer { drop_owned(decode) }
	ranges := host.await_decoded_response(decode.request.id)!
	return ServerRanges{decode.server_id, ranges}
}

fn fetch_local[H](request NativeLease, mut host H) Fetched {
	defer { drop_owned(request) }
	mut responses := host.await_local_response(request.id)
	mut result := map[u64][]LspFoldingRange{}
	for responses.len > 0 {
		response := responses.pop_left()
		result[response.server_id] = response.ranges.clone()
	}
	return Fetched{true, result}
}
