module lspstore

import json2
import crypto.sha256
import net.urllib

pub fn (mut store LspStore) definitions(buffer_id u64, position PointUtf16, mut cx LspContext) !u64 {
	return store.start_request_operation(buffer_id, position, 'textDocument/definition', position_request_payload(buffer_id, position, cx), none, 'locations', mut cx)
}

pub fn (mut store LspStore) declarations(buffer_id u64, position PointUtf16, mut cx LspContext) !u64 {
	return store.start_request_operation(buffer_id, position, 'textDocument/declaration', position_request_payload(buffer_id, position, cx), none, 'locations', mut cx)
}

pub fn (mut store LspStore) type_definitions(buffer_id u64, position PointUtf16, mut cx LspContext) !u64 {
	return store.start_request_operation(buffer_id, position, 'textDocument/typeDefinition', position_request_payload(buffer_id, position, cx), none, 'locations', mut cx)
}

pub fn (mut store LspStore) implementations(buffer_id u64, position PointUtf16, mut cx LspContext) !u64 {
	return store.start_request_operation(buffer_id, position, 'textDocument/implementation', position_request_payload(buffer_id, position, cx), none, 'locations', mut cx)
}

pub fn (mut store LspStore) references(buffer_id u64, position PointUtf16, mut cx LspContext) !u64 {
	return store.start_request_operation(buffer_id, position, 'textDocument/references', position_request_payload(buffer_id, position, cx), none, 'locations', mut cx)
}

pub fn (mut store LspStore) edit_prediction_definitions_for_command(buffer_id u64, position PointUtf16, method string, mut cx LspContext) !u64 {
	return store.start_request_operation(buffer_id, position, method, position_request_payload(buffer_id, position, cx), none, 'edit_prediction', mut cx)
}

pub fn (mut store LspStore) edit_prediction_definitions(buffer_id u64, position PointUtf16, include_type_definitions bool, mut cx LspContext) !u64 {
	definitions := store.edit_prediction_definitions_for_command(buffer_id, position, 'textDocument/definition', mut cx)!
	mut dependencies := [definitions]
	if include_type_definitions {
		dependencies << store.edit_prediction_definitions_for_command(buffer_id, position, 'textDocument/typeDefinition', mut cx)!
	}
	id := cx.allocate_id()
	store.pending_requests[id] = RequestOperation{ id: id, kind: 'edit_prediction_merge', buffer_id: buffer_id, dependencies: dependencies }
	return id
}

pub fn (mut store LspStore) finish_locations(id u64, mut cx LspContext) !Pending[[]LocationLink] {
	mut op := store.poll_request_operation(id, mut cx)!.value or { return Pending[[]LocationLink]{} }
	if op.absent { return Pending[[]LocationLink]{ value: []LocationLink{} } }
	mut locations := []LocationLink{}
	if op.kind == 'edit_prediction_merge' {
		mut seen := map[string]bool{}
		for dependency in op.dependencies {
			values := store.finish_locations(dependency, mut cx)!.value or { return Pending[[]LocationLink]{} }
			for value in values {
				key := json2.encode(value.clone())
				if seen[key] { continue }
				seen[key] = true
				locations << value.clone()
			}
		}
	} else {
		// itertools::dedup removes adjacent duplicates, preserving server/result order.
		mut previous := ''
		for child in op.children {
			values := json2.decode[[]LocationLink](child.result) or {
				if op.remote { return error('converting locations: ${err}') }
				continue
			}
			for value in values {
				key := json2.encode(value.clone())
				if op.kind != 'edit_prediction' && key == previous { continue }
				previous = key
				locations << value.clone()
			}
		}
	}
	op.locations = locations.clone()
	store.pending_requests[id] = op
	return Pending[[]LocationLink]{ value: locations }
}

pub fn (mut store LspStore) prepare_call_hierarchy(buffer_id u64, position PointUtf16, mut cx LspContext) !u64 {
	return store.start_request_operation(buffer_id, position, 'textDocument/prepareCallHierarchy', position_request_payload(buffer_id, position, cx), none, 'call_hierarchy', mut cx)
}

pub fn (mut store LspStore) incoming_calls(item CallHierarchyItem, mut cx LspContext) !u64 {
	return store.start_request_operation(item.buffer_id, none, 'callHierarchy/incomingCalls', json2.encode(item.clone()), [item.server_id], 'incoming_calls', mut cx)
}

pub fn (mut store LspStore) outgoing_calls(item CallHierarchyItem, mut cx LspContext) !u64 {
	return store.start_request_operation(item.buffer_id, none, 'callHierarchy/outgoingCalls', json2.encode(item.clone()), [item.server_id], 'outgoing_calls', mut cx)
}

pub fn (mut store LspStore) finish_call_hierarchy(id u64, mut cx LspContext) !Pending[[]CallHierarchyItem] {
	mut op := store.poll_request_operation(id, mut cx)!.value or { return Pending[[]CallHierarchyItem]{} }
	mut all := []CallHierarchyItem{}
	for child in op.children {
		values := json2.decode[[]CallHierarchyItem](child.result)!
		all << values
	}
	op.call_items = dedup_call_hierarchy_items(all)
	result := op.call_items.clone()
	store.pending_requests[id] = op
	return Pending[[]CallHierarchyItem]{ value: result }
}

pub fn (mut store LspStore) finish_incoming_calls(id u64, mut cx LspContext) !Pending[[]IncomingCall] {
	mut op := store.poll_request_operation(id, mut cx)!.value or { return Pending[[]IncomingCall]{} }
	mut all := []IncomingCall{}
	for child in op.children { all << json2.decode[[]IncomingCall](child.result)! }
	op.incoming = all.clone()
	store.pending_requests[id] = op
	return Pending[[]IncomingCall]{ value: all }
}

pub fn (mut store LspStore) finish_outgoing_calls(id u64, mut cx LspContext) !Pending[[]OutgoingCall] {
	mut op := store.poll_request_operation(id, mut cx)!.value or { return Pending[[]OutgoingCall]{} }
	mut all := []OutgoingCall{}
	for child in op.children { all << json2.decode[[]OutgoingCall](child.result)! }
	op.outgoing = all.clone()
	store.pending_requests[id] = op
	return Pending[[]OutgoingCall]{ value: all }
}

pub fn (mut store LspStore) code_actions(buffer_id u64, range LspRange, kinds ?[]string, mut cx LspContext) !u64 {
	mut payload := map[string]json2.Any{}
	payload['textDocument'] = json2.Any({
		'uri': json2.Any(request_buffer_uri(buffer_id, cx))
	})
	payload['range'] = protocol_range_value(range)
	mut context := map[string]json2.Any{}
	if filters := kinds { context['only'] = json2.Any(filters.map(json2.Any(it.clone()))) }
	payload['context'] = context
	id := store.start_request_operation(buffer_id, range.start, 'textDocument/codeAction', json2.encode(payload.clone()), none, 'code_actions', mut cx)!
	mut op := store.pending_requests[id].clone()
	op.range = range
	store.pending_requests[id] = op
	return id
}

pub fn (mut store LspStore) finish_code_actions(id u64, mut cx LspContext) !Pending[[]CodeAction] {
	mut op := store.poll_request_operation(id, mut cx)!.value or { return Pending[[]CodeAction]{} }
	mut all := []CodeAction{}
	for child in op.children { all << json2.decode[[]CodeAction](child.result)! }
	op.actions = all.clone()
	store.pending_requests[id] = op
	return Pending[[]CodeAction]{ value: all }
}

pub fn (mut store LspStore) signature_help(buffer_id u64, position PointUtf16, mut cx LspContext) !u64 {
	id := store.start_request_operation(buffer_id, position, 'textDocument/signatureHelp', position_request_payload(buffer_id, position, cx), none, 'signature_help', mut cx)!
	mut op := store.pending_requests[id].clone()
	op.ignore_errors = true
	store.pending_requests[id] = op
	return id
}

pub fn (mut store LspStore) finish_signature_help(id u64, mut cx LspContext) !Pending[[]SignatureHelp] {
	mut op := store.poll_request_operation(id, mut cx)!.value or { return Pending[[]SignatureHelp]{} }
	mut all := []SignatureHelp{}
	for child in op.children {
		if child.result == 'null' { continue }
		if value := json2.decode[SignatureHelp](child.result) { all << value }
	}
	op.signatures = all.clone()
	store.pending_requests[id] = op
	return Pending[[]SignatureHelp]{ value: all }
}

pub fn (mut store LspStore) hover(buffer_id u64, position PointUtf16, mut cx LspContext) !u64 {
	id := store.start_request_operation(buffer_id, position, 'textDocument/hover', position_request_payload(buffer_id, position, cx), none, 'hover', mut cx)!
	mut op := store.pending_requests[id].clone()
	op.ignore_errors = true
	store.pending_requests[id] = op
	return id
}

pub fn (mut store LspStore) finish_hover(id u64, mut cx LspContext) !Pending[[]Hover] {
	mut op := store.poll_request_operation(id, mut cx)!.value or { return Pending[[]Hover]{} }
	mut all := []Hover{}
	for child in op.children {
		if value := json2.decode[Hover](child.result) {
			if cleaned := remove_empty_hover_blocks(value) { all << cleaned }
		}
	}
	op.hovers = deduplicate_hovers(all)
	result := op.hovers.clone()
	store.pending_requests[id] = op
	return Pending[[]Hover]{ value: result }
}

pub fn (store &LspStore) symbol_signature(abs_path string) []u8 {
	mut bytes := abs_path.bytes()
	bytes << store.nonce
	digest := sha256.sum(bytes)
	return digest[..].clone()
}

pub fn (mut store LspStore) symbols(query string, mut cx LspContext) !u64 {
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'symbols', query: query.clone(), ignore_errors: true }
	if store.mode == .remote {
		if !store.remote.upstream_client {
			return error('No upstream client or local language server')
		}
		op.remote = true
		id := cx.begin_request(0, 'proto.GetProjectSymbols', json2.encode({
			'project_id': store.remote.upstream_project_id.str()
			'query':      query.clone()
		}))
		op.children << RequestChild{ request_id: id }
	} else {
		mut requested := map[u64]bool{}
		for key, state in store.local.language_server_ids {
			seed := store.local.language_server_seeds[key] or { continue }
			worktree := cx.worktrees[seed.worktree_id] or { continue }
			if !worktree.visible || requested[state.id] { continue }
			requested[state.id] = true
			server := cx.servers[state.id] or { continue }
			if !server.capabilities.workspace_symbol_provider { continue }
			id := cx.begin_request(server.id, 'workspace/symbol', json2.encode({
				'query': query.clone()
			}))
			op.children << RequestChild{ server_id: server.id, request_id: id }
		}
	}
	op.done = op.children.len == 0
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub fn (mut store LspStore) finish_symbols(id u64, mut cx LspContext) !Pending[[]Symbol] {
	saved := store.pending_requests[id] or { return error('unknown symbol operation') }
	if saved.stage == 'labels_ready' { return Pending[[]Symbol]{ value: saved.symbols.clone() } }
	if saved.stage == 'symbol_labels' {
		mut symbols := []Symbol{}
		for dependency in saved.dependencies {
			ready := resume_populate_labels_for_symbols(dependency, mut cx)!
			values := ready.value or { return Pending[[]Symbol]{} }
			symbols << values
		}
		mut completed := saved.clone()
		completed.symbols = symbols.clone()
		completed.stage = 'labels_ready'
		completed.done = true
		store.pending_requests[id] = completed
		return Pending[[]Symbol]{ value: symbols }
	}
	mut op := store.poll_request_operation(id, mut cx)!.value or { return Pending[[]Symbol]{} }
	mut result := []Symbol{}
	for child in op.children {
		if op.remote {
			values := json2.decode[[]SerializedSymbol](child.result) or { continue }
			for value in values {
				core := deserialize_symbol(value) or {
					cx.emit('lsp.symbol_error', 0, {
						'error': err.msg()
					})
					continue
				}
				result << symbol_from_core(core)
			}
		} else {
			values := json2.decode[[]WorkspaceSymbolResult](child.result) or { continue }
			for value in values {
				if !value.has_range {
					cx.emit('lsp.symbol_error', child.server_id, {
						'error': 'Unexpected: client capabilities forbid symbol resolutions in workspace.symbol.resolveSupport'
					})
					continue
				}
				path := request_uri_path(value.uri) or { continue }
				server := cx.servers[child.server_id] or { continue }
				mut location := SymbolLocation{ kind: .outside_project, path: path.clone(), signature: store.symbol_signature(path.clone()) }
				for worktree_id, worktree in cx.worktrees {
					if path == worktree.abs_path || path.starts_with(worktree.abs_path.trim_right('/') + '/') {
						location = SymbolLocation{ kind: .in_project, worktree_id: worktree_id, path: path[worktree.abs_path.len..].trim_left('/') }
						break
					}
				}
				result << Symbol{
					language_server_name:      server.name.clone()
					source_language_server_id: child.server_id
					source_worktree_id:        server.worktree_id
					path:                      location
					name:                      value.name.replace('\r\n', '\n').replace('\n', '↵ ')
					kind:                      value.kind
					range:                     value.range
					container_name:            if container := value.container_name {
						?string(container.replace('\r\n', '\n').replace('\n', '↵ '))
					} else {
						none
					}
					label:                     CodeLabel{ text: value.name.clone() }
				}
			}
		}
	}
	mut groups := map[u64][]CoreSymbol{}
	for symbol in result {
		key := if op.remote { u64(0) } else { symbol.source_language_server_id }
		mut cores := groups[key].clone()
		cores << CoreSymbol{ language_server_name: symbol.language_server_name.clone(), source_worktree_id: symbol.source_worktree_id, source_language_server_id: symbol.source_language_server_id, path: symbol.path.clone(), name: symbol.name.clone(), kind: symbol.kind, range: symbol.range, container_name: symbol.container_name }
		groups[key] = cores
	}
	for server_id, cores in groups {
		adapter := if server_id == 0 {
			?string(none)
		} else {
			?string(cx.servers[server_id].name.clone())
		}
		op.dependencies << populate_labels_for_symbols(cores.clone(), adapter, mut cx)
	}
	op.stage = 'symbol_labels'
	op.done = false
	store.pending_requests[id] = op
	return Pending[[]Symbol]{}
}

pub struct WorkspaceSymbolResult implements IClone {
pub mut:
	name           string
	kind           int
	uri            string
	range          LspRange
	has_range      bool = true
	container_name ?string
}

fn symbol_from_core(core CoreSymbol) Symbol {
	return Symbol{ language_server_name: core.language_server_name.clone(), source_worktree_id: core.source_worktree_id, source_language_server_id: core.source_language_server_id, path: core.path.clone(), name: core.name.clone(), kind: core.kind, range: core.range, container_name: core.container_name, label: CodeLabel{ text: core.name.clone() } }
}

fn request_uri_path(uri string) !string {
	parsed := urllib.parse(uri)!
	if parsed.scheme !in ['file', 'zip', 'zipfile', ''] {
		return error("can't convert URI to path")
	}
	return urllib.path_unescape(parsed.path)
}

pub fn (store &LspStore) diagnostic_summary(include_ignored bool, cx &LspContext) DiagnosticSummary {
	mut summary := DiagnosticSummary{}
	for path_summary in store.diagnostic_summaries(include_ignored, cx) {
		summary.error_count += path_summary.summary.error_count
		summary.warning_count += path_summary.summary.warning_count
	}
	return summary
}
