// SPDX-License-Identifier: GPL-3.0-or-later
module projectsemantics

import sync.arc

pub interface NativeResource {
	identity() u64
mut:
	drop()
}

struct NativeBox {
	value NativeResource
}

pub struct NativeOwner implements Owned, IClone, Drop {
	owner arc.Arc[NativeBox] @[required]
}

pub fn native_owner(value NativeResource) NativeOwner {
	return NativeOwner{ owner: arc.new(NativeBox{ value: value }) }
}

pub fn (value &NativeOwner) clone() NativeOwner { return NativeOwner{ owner: value.owner.clone() } }

pub fn (mut value NativeOwner) drop() { value.owner.drop() }

pub fn (value &NativeOwner) identity() u64 { return value.owner.get().value.identity() }

pub fn (value &NativeOwner) strong_count() u64 { return value.owner.strong_count() }

pub struct Global implements Owned, IClone {
pub:
	values []u32
}

pub fn (value &Global) changed_since(other &Global) bool {
	if value.values.len > other.values.len { return true }
	for i in 0 .. value.values.len { if value.values[i] > other.values[i] { return true } }
	return false
}

pub enum ResponseKind {
	full
	delta
}

pub struct SemanticTokensResponse implements Owned, IClone {
pub:
	kind      ResponseKind
	data      []u32
	edits     []SemanticTokensEdit
	result_id ?string
}

pub struct ServerResponse implements Owned, IClone {
pub:
	server_id u64
	response  SemanticTokensResponse
}

pub enum PollStatus {
	pending
	success
	failure
}

pub struct ResponsePoll implements Owned {
pub:
	status   PollStatus
	response SemanticTokensResponse
	problem  string
}

pub interface ResponseFuture {
mut:
	poll() ResponsePoll
	drop()
}

pub struct WireResponse implements Owned, IClone {
pub:
	server_id u64
	payload   NativeOwner @[required]
}

pub struct RemotePoll implements Owned {
pub:
	status    PollStatus
	present   bool
	responses []WireResponse
	problem   string
}

pub interface RemoteFuture {
mut:
	poll() RemotePoll
	drop()
}

pub struct Client implements Owned, IClone {
pub:
	owner      NativeOwner @[required]
	project_id u64
}

pub struct Request implements Owned, IClone {
pub:
	kind               ResponseKind
	for_server         ?u64
	previous_result_id ?string
}

pub interface Services {
	global_rules() SemanticTokenRules
	default_rules() SemanticTokenRules
	language_rules(language &string) []SemanticTokenRules
	global_mode() SemanticTokensMode
	is_local() bool
	buffer_version(buffer &NativeOwner) Global
	buffer_id(buffer &NativeOwner) u64
	buffer_snapshot(buffer &NativeOwner) TextSnapshot
	full_server_ids(buffer &NativeOwner) []u64
	delta_server_ids(buffer &NativeOwner, previous_result_id &string) []u64
	upstream_client() []Client
	is_capable_for_proto_request(buffer &NativeOwner, for_server ?u64) bool
	request_timeout() u64
	request_upstream(client &NativeOwner, project_id u64, timeout u64, buffer &NativeOwner, for_server ?u64) RemoteFuture
	response_from_proto(server_id u64, payload NativeOwner, store SharedCell[LspStore], buffer NativeOwner) ResponseFuture
	request_lsp(buffer NativeOwner, server_id u64, request Request) ResponseFuture
	context_update() !
	schedule(task SemanticTokensTask)
	background_spawn(job ConversionJob) ConversionFuture
	log_error(message &string)
	emit_refresh(server_id u64)
	downstream_client() []Client
	next_wire_refresh_request_id() u64
	send_refresh(client &NativeOwner, project_id u64, server_id u64, request_id u64) !
	legend_sources(server_id u64) LegendSources
	local_selector_context(server_id u64, language &string) NativeOwner
	remote_selector_context(server_id u64, language &[]string) []NativeOwner
	selector_matches(selector &[]NativeOwner, context &NativeOwner) bool
mut:
	drop()
}

struct ServiceBox {
	api Services
}

pub struct SemanticTokensData implements Owned {
pub mut:
	raw_tokens        RawSemanticTokens
	pending_refreshes []u64
	fetched_servers   []u64
	generation        u64
mut:
	update []CachedUpdate
}

struct CachedUpdate implements Owned {
	version Global
	task    SemanticTokensTask @[required]
}

pub fn (mut data SemanticTokensData) remove_server_data(server_id u64) {
	data.raw_tokens.remove(server_id)
	remove_id(mut data.pending_refreshes, server_id)
	data.remove_fetched(server_id)
	data.update.clear()
	data.generation++
}

pub fn (mut data SemanticTokensData) evict_all() {
	data.raw_tokens.servers.clear()
	data.fetched_servers.clear()
	data.update.clear()
	data.generation++
}

struct BufferLspData implements Owned {
	id u64
mut:
	version  Global
	semantic []SemanticTokensData
}

pub struct LspStore implements Owned {
	services arc.Arc[ServiceBox] @[required]
pub mut:
	config SemanticTokenConfig
mut:
	buffers []BufferLspData
}

pub fn new_store(api Services) SharedCell[LspStore] {
	services := arc.new(ServiceBox{ api: api })
	config := new_config(services.get().api.global_rules(), services.get().api.global_mode())
	return shared_cell(LspStore{ services: services, config: config })
}

fn (store &LspStore) current_index(buffer_id u64) ?int {
	for i in 0 .. store.buffers.len { if store.buffers[i].id == buffer_id { return i } }
	return none
}

fn (mut store LspStore) latest_index(buffer &NativeOwner) int {
	id := store.services.get().api.buffer_id(buffer)
	version := store.services.get().api.buffer_version(buffer)
	if i := store.current_index(id) {
		// BufferLspData::reset_for_newer_buffer_version deliberately preserves
		// semantic tokens so a later fetch can send the previous result id.
		if version.changed_since(&store.buffers[i].version) { store.buffers[i].version = version }
		return i
	}
	store.buffers << BufferLspData{ id: id, version: version }
	return store.buffers.len - 1
}

fn (mut store LspStore) semantic_tokens_result_id(server_id u64, buffer &NativeOwner) ?string {
	index := store.latest_index(buffer)
	if store.buffers[index].semantic.len == 0 { return none }
	data := &store.buffers[index].semantic[0]
	if i := data.raw_tokens.find(server_id) {
		if result := data.raw_tokens.servers[i].tokens.get().result_id { return result.clone() }
	}
	return none
}

fn insert_id(mut ids []u64, id u64) { if id !in ids { ids << id } }

fn remove_id(mut ids []u64, id u64) {
	i := ids.index(id)
	if i >= 0 { ids.delete(i) }
}

fn (mut data SemanticTokensData) remove_fetched(id u64) {
	i := data.fetched_servers.index(id)
	if i >= 0 { data.fetched_servers.delete(i) }
}

fn (mut data SemanticTokensData) add_fetched(id u64) {
	if id !in data.fetched_servers { data.fetched_servers << id }
}
