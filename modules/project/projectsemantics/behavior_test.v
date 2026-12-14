// SPDX-License-Identifier: GPL-3.0-or-later
module projectsemantics

import encoding.utf8
import modules.editor.semantictokens as styling

struct RequestRecord implements Owned, IClone {
	server  u64
	request Request
}

struct SemanticScenario {
mut:
	text               string = 'abcdefghijklmnopqrstuvwxyz'
	version            Global = Global{ values: [u32(1)] }
	local              bool   = true
	servers            []u64
	delta_servers      []u64
	responses          map[u64]SemanticTokensResponse
	failed_servers     []u64
	pending_polls      int
	remote             bool
	capable            bool = true
	wire_servers       []u64
	remote_failure     bool
	remote_absent      bool
	context_error      bool
	downstream         bool
	send_error         bool
	empty_full_call    int
	global_rules       SemanticTokenRules
	default_rules      SemanticTokenRules
	language_rules     []SemanticTokenRules
	legend_sources     LegendSources
	remote_context     bool = true
	matching_selectors []u64
}

struct SemanticCounters {
mut:
	natives        int
	services       int
	snapshots      int
	futures        int
	remote_futures int
	yields         int
	scheduled      int
	full_calls     int
	requests       []RequestRecord
	remote_filters []u64
	logs           []string
	refreshes      []u64
	wire_ids       []u64
}

__global (
	semantic_scenario SemanticScenario
	semantic_counts   SemanticCounters
)

fn reset_scenario() {
	semantic_scenario.reset_value()
	semantic_counts.reset_value()
}

struct SemanticNative implements Owned, Drop {
	id u64
}

fn (value &SemanticNative) identity() u64 { return value.id }

fn (mut _ SemanticNative) drop() { semantic_counts.natives++ }

fn native(id u64) NativeOwner { return native_owner(SemanticNative{ id: id }) }

struct MockServices implements Owned, Drop {}

fn (_ &MockServices) global_rules() SemanticTokenRules {
	return semantic_scenario.global_rules.clone()
}

fn (_ &MockServices) default_rules() SemanticTokenRules {
	return semantic_scenario.default_rules.clone()
}

fn (_ &MockServices) language_rules(_ &string) []SemanticTokenRules {
	return semantic_scenario.language_rules.clone()
}

fn (_ &MockServices) global_mode() SemanticTokensMode { return .combined }

fn (_ &MockServices) is_local() bool { return semantic_scenario.local }

fn (_ &MockServices) buffer_version(_ &NativeOwner) Global {
	return semantic_scenario.version.clone()
}

fn (_ &MockServices) buffer_id(buffer &NativeOwner) u64 { return buffer.identity() }

fn (_ &MockServices) buffer_snapshot(buffer &NativeOwner) TextSnapshot {
	return text_snapshot(MockText{ id: buffer.identity(), text: semantic_scenario.text.clone() })
}

fn (_ &MockServices) full_server_ids(_ &NativeOwner) []u64 {
	semantic_counts.full_calls++
	if semantic_counts.full_calls == semantic_scenario.empty_full_call { return []u64{} }
	return semantic_scenario.servers.clone()
}

fn (_ &MockServices) delta_server_ids(_ &NativeOwner, _ &string) []u64 {
	return semantic_scenario.delta_servers.clone()
}

fn (_ &MockServices) upstream_client() []Client {
	if semantic_scenario.remote { return [Client{ owner: native(100), project_id: 42 }] }
	return []Client{}
}

fn (_ &MockServices) is_capable_for_proto_request(_ &NativeOwner, _ ?u64) bool {
	return semantic_scenario.capable
}

fn (_ &MockServices) request_timeout() u64 { return 123 }

fn (_ &MockServices) request_upstream(client &NativeOwner, project u64, timeout u64, _ &NativeOwner, filter ?u64) RemoteFuture {
	assert client.identity() == 100 && project == 42 && timeout == 123
	semantic_counts.remote_filters << filter or { 0 }
	return MockRemote{ remaining: semantic_scenario.pending_polls }
}

fn (_ &MockServices) response_from_proto(server u64, payload NativeOwner, store SharedCell[LspStore], buffer NativeOwner) ResponseFuture {
	assert payload.identity() == 1000 + server
	drop_owned(payload)
	drop_owned(store)
	drop_owned(buffer)
	return MockResponse{ server: server, remaining: semantic_scenario.pending_polls }
}

fn (_ &MockServices) request_lsp(buffer NativeOwner, server u64, request Request) ResponseFuture {
	assert buffer.identity() > 0
	drop_owned(buffer)
	semantic_counts.requests << RequestRecord{ server: server, request: request }
	return MockResponse{ server: server, remaining: semantic_scenario.pending_polls }
}

fn (_ &MockServices) context_update() ! {
	if semantic_scenario.context_error { return error('native context closed') }
}

fn (_ &MockServices) schedule(task SemanticTokensTask) {
	semantic_counts.scheduled++
	drop_owned(task)
}

fn (_ &MockServices) background_spawn(job ConversionJob) ConversionFuture {
	return MockConversion{ jobs: [job] }
}

fn (_ &MockServices) log_error(message &string) { semantic_counts.logs << message.clone() }

fn (_ &MockServices) emit_refresh(server u64) { semantic_counts.refreshes << server }

fn (_ &MockServices) downstream_client() []Client {
	if semantic_scenario.downstream { return [Client{ owner: native(200), project_id: 88 }] }
	return []Client{}
}

fn (_ &MockServices) next_wire_refresh_request_id() u64 {
	return u64(semantic_counts.wire_ids.len + 900)
}

fn (_ &MockServices) send_refresh(client &NativeOwner, project u64, _ u64, request_id u64) ! {
	assert client.identity() == 200 && project == 88
	semantic_counts.wire_ids << request_id
	if semantic_scenario.send_error { return error('wire closed') }
}

fn (_ &MockServices) legend_sources(_ u64) LegendSources {
	return semantic_scenario.legend_sources.clone()
}

fn (_ &MockServices) local_selector_context(_ u64, language &string) NativeOwner {
	assert language.len > 0
	return native(201)
}

fn (_ &MockServices) remote_selector_context(_ u64, _ &[]string) []NativeOwner {
	if semantic_scenario.remote_context { return [native(202)] }
	return []NativeOwner{}
}

fn (_ &MockServices) selector_matches(selector &[]NativeOwner, context &NativeOwner) bool {
	assert context.identity() in [u64(201), 202]
	return selector.len == 0 || selector[0].identity() in semantic_scenario.matching_selectors
}

fn (mut _ MockServices) drop() { semantic_counts.services++ }

struct MockResponse implements Owned, Drop {
	server u64
mut:
	remaining int
}

fn (mut future MockResponse) poll() ResponsePoll {
	if future.remaining > 0 {
		future.remaining--
		return ResponsePoll{}
	}
	if future.server in semantic_scenario.failed_servers {
		return ResponsePoll{ status: .failure, problem: 'unavailable' }
	}
	return ResponsePoll{ status: .success, response: semantic_scenario.responses[future.server].clone() }
}

fn (mut _ MockResponse) drop() { semantic_counts.futures++ }

struct MockRemote implements Owned, Drop {
mut:
	remaining int
}

fn (mut future MockRemote) poll() RemotePoll {
	if future.remaining > 0 {
		future.remaining--
		return RemotePoll{}
	}
	if semantic_scenario.remote_failure {
		return RemotePoll{ status: .failure, problem: 'remote unavailable' }
	}
	mut responses := []WireResponse{}
	for server in semantic_scenario.wire_servers {
		responses << WireResponse{ server_id: server, payload: native(1000 + server) }
	}
	return RemotePoll{ status: .success, present: !semantic_scenario.remote_absent, responses: responses }
}

fn (mut _ MockRemote) drop() { semantic_counts.remote_futures++ }

struct MockText implements Owned, Drop {
	id u64
mut:
	text     string
	released bool
}

fn utf16_width(ch rune) u64 { return if ch > 0xffff { u64(2) } else { u64(1) } }

fn (value &MockText) clip_point_utf16(point PointUtf16, _ Bias) PointUtf16 {
	lines := value.text.split('\n')
	row := int(u64_min(u64(point.row), u64(lines.len - 1)))
	mut units := u64(0)
	for ch in lines[row].runes() {
		width := utf16_width(ch)
		if units + width > u64(point.column) { break }
		units += width
	}
	return PointUtf16{u32(row), u32(units)}
}

fn (value &MockText) point_utf16_to_offset_utf16(point PointUtf16) u64 {
	lines := value.text.split('\n')
	mut offset := u64(0)
	for i in 0 .. int(point.row) {
		for ch in lines[i].runes() { offset += utf16_width(ch) }
		offset++
	}
	return offset + u64(point.column)
}

fn (value &MockText) offset_utf16_to_offset(offset u64) u64 {
	if value.text.is_ascii() { return u64_min(offset, u64(value.text.len)) }
	mut bytes := 0
	mut units := u64(0)
	for bytes < value.text.len {
		ch, size := utf8.decode_rune_at(value.text, bytes)
		if units + utf16_width(ch) > offset { break }
		units += utf16_width(ch)
		bytes += size
	}
	return u64(bytes)
}

fn (value &MockText) anchor_range_inside(start u64, end u64) AnchorRange {
	return AnchorRange{Anchor{value.id, start, .right}, Anchor{value.id, end, .left}}
}

fn (mut value MockText) drop() {
	if value.released { return }
	value.released = true
	unsafe { value.text.free() }
	semantic_counts.snapshots++
}

fn full(data []u32, id string) SemanticTokensResponse {
	return SemanticTokensResponse{ data: data, result_id: id }
}

fn drive(task &SemanticTokensTask) TaskPoll {
	for _ in 0 .. 30 {
		result := task.poll()
		if result.status != .pending { return result }
	}
	panic('task did not finish')
}

fn cache_ids(store &SharedCell[LspStore]) []u64 {
	mut guard := read_recover(store)
	state := guard.get()
	mut ids := []u64{}
	if state.buffers.len > 0 && state.buffers[0].semantic.len > 0 {
		for server in &state.buffers[0].semantic[0].raw_tokens.servers { ids << server.id }
	}
	guard.drop()
	ids.sort()
	return ids
}

fn test_full_delta_chunks_and_copy_on_write() {
	mut value := from_full([u32(2), 5, 3, 9, 3, 0, 5, 4, 6, 0, 3, 2, 7, 1, 0, 99], 'r1')
	mut iter := value.tokens()
	assert iter.next() or { panic('first') } == SemanticToken{ line: 2, start: 5, length: 3, token_type: TokenType{9}, token_modifiers: 3 }
	assert (iter.next() or { panic('second') }).start == 10
	third := iter.next() or { panic('third') }
	assert third.line == 5 && third.start == 2
	assert iter.next() == none
	edits := [SemanticTokensEdit{ start: 0, delete_count: 1, data: [u32(3)] },
		SemanticTokensEdit{ start: 999, delete_count: 99, data: [u32(8), 9] }]
	value.apply(&edits)
	assert value.data[0] == 3 && value.data[value.data.len - 2..] == [u32(8), 9]
	mut owner := server_tokens(value)
	mut previous := owner.clone()
	assert owner.strong_count() == 2
	delta := [SemanticTokensEdit{ start: 1, delete_count: 1000, data: [u32(7)] }]
	owner.apply_delta(&delta, 'r2')
	assert owner.strong_count() == 1 && previous.strong_count() == 1
	assert owner.get().data == [u32(3), 7]
	assert previous.get().data.len == 18
	assert previous.get().result_id or { panic('old id') } == 'r1'
	assert owner.get().result_id or { panic('new id') } == 'r2'
	owner.drop()
	previous.drop()
}

fn test_utf16_conversion_overlap_empty_tokens_and_anchor_bias() {
	reset_scenario()
	text := text_snapshot(MockText{ id: 5, text: 'a😀b\nxy'.to_owned() })
	raw := RawSemanticTokens{
		servers: [RawServer{
			id:     1
			tokens: server_tokens(from_full([
				u32(0),
				1,
				2,
				0,
				3,
				0,
				1,
				1,
				1,
				4,
				1,
				0,
				1,
				2,
				0,
				0,
				1,
				0,
				0,
				0,
			], none))
		}]
	}
	mut job := raw_to_buffer_semantic_tokens(raw, text.clone())
	assert !job.poll()
	assert job.poll()
	result := job.result()
	tokens := result.servers[0].tokens.get()
	assert tokens.len == 2
	assert (*tokens)[0].range == AnchorRange{Anchor{5, 1, .right}, Anchor{5, 5, .left}}
	assert (*tokens)[1].range == AnchorRange{Anchor{5, 7, .right}, Anchor{5, 8, .left}}
	assert (*tokens)[0].token_modifiers == 3
	drop_owned(job)
	assert text.strong_count() == 1
	drop_owned(text)
	assert semantic_counts.snapshots == 1
}

fn test_conversion_yields_each_nonempty_5000_token_chunk() {
	reset_scenario()
	mut data := []u32{cap: 5001 * 5}
	for i in 0 .. 5001 { data << [u32(0), u32(if i == 0 { 0 } else { 1 }), 1, 0, 0] }
	text := text_snapshot(MockText{ id: 9, text: 'a'.repeat(5001) })
	raw := RawSemanticTokens{ servers: [RawServer{ id: 1, tokens: server_tokens(from_full(data, none)) }] }
	mut job := raw_to_buffer_semantic_tokens(raw, text)
	assert !job.poll()
	assert !job.poll()
	assert job.poll()
	result := job.result()
	assert result.servers[0].tokens.get().len == 5001
	assert (*result.servers[0].tokens.get())[5000].range.end.offset == 5001
	drop_owned(job)
	assert semantic_counts.snapshots == 1
}

fn rule(token string, label string) styling.Rule {
	return styling.Rule{ token_type: styling.Text{ present: token.len > 0, value: token }, style: [label] }
}

fn provider(name string) Provider { return Provider{ legend: Legend{ token_types: [name] } } }

fn test_stylizer_reversed_precedence_filters_and_modifier_views() {
	legend := Legend{ token_types: ['type', 'function'], token_modifiers: ['static', 'readonly'] }
	global := SemanticTokenRules{ rules: [rule('', 'g-any'), rule('type', 'g-type')] }
	language := [SemanticTokenRules{ rules: [rule('type', 'l-type')] }]
	defaults := SemanticTokenRules{ rules: [rule('function', 'd-function'), rule('', 'd-any')] }
	stylizer := new_stylizer(7, &legend, &language, &global, &defaults)
	assert stylizer.server_id() == 7
	assert *(stylizer.token_type_name(TokenType{1}) or { panic('name') }) == 'function'
	assert stylizer.token_type_name(TokenType{2}) == none
	type_rules := stylizer.rules_for_token(TokenType{0}) or { panic('rules') }
	mut names := []string{}
	for item in type_rules { names << item.style[0].clone() }
	assert names == ['d-any', 'l-type', 'g-type', 'g-any']
	assert stylizer.rules_for_token(TokenType{100}) == none
	readonly := 'readonly'
	unknown := 'unknown'
	assert stylizer.has_modifier(2, &readonly)
	assert !stylizer.has_modifier(1, &readonly)
	assert !stylizer.has_modifier(7, &unknown)
	assert stylizer.token_modifiers(3) or { panic('modifiers') } == 'static, readonly'
	assert stylizer.token_modifiers(8) == none
	assert semantic_tokens_provider_legend(&Provider{ kind: .registration_options, legend: legend.clone() }).token_types == legend.token_types
}

fn test_duplicate_modifier_names_keep_last_hashmap_value() {
	legend := Legend{token_types: ['variable'], token_modifiers: ['readonly', 'static', 'readonly']}
	language := []SemanticTokenRules{}
	rules := SemanticTokenRules{}
	stylizer := new_stylizer(1, &legend, &language, &rules, &rules)
	readonly := 'readonly'
	static_name := 'static'
	assert !stylizer.has_modifier(1, &readonly)
	assert stylizer.has_modifier(4, &readonly)
	assert stylizer.has_modifier(2, &static_name)
	assert stylizer.token_modifiers(1) == none
	assert stylizer.token_modifiers(5) or { panic('expected modifier') } == 'readonly'
	assert stylizer.token_modifiers(7) or { panic('expected modifiers') } == 'readonly, static'
}

fn test_config_changes_and_lazy_stylizer_legend_invalidation() {
	reset_scenario()
	semantic_scenario.legend_sources = LegendSources{ current: [Capabilities{ provider: [provider('one')] }] }
	mut store := new_store(MockServices{})
	mut guard := write_recover(&store)
	mut state := unsafe { guard.get() }
	languages := ['Rust']
	assert state.get_or_create_token_stylizer(1, &languages) != none
	assert state.config.cached_stylizers() == 1
	assert state.get_or_create_token_stylizer(1, &languages) != none
	assert state.config.cached_stylizers() == 1
	semantic_scenario.legend_sources = LegendSources{ current: [Capabilities{ provider: [provider('two')] }] }
	updated := state.get_or_create_token_stylizer(1, &languages) or { panic('updated') }
	assert *(updated.token_type_name(TokenType{0}) or { panic('name') }) == 'two'
	assert !state.config.update_rules(SemanticTokenRules{})
	assert state.config.update_rules(SemanticTokenRules{ rules: [rule('', 'new')] })
	assert state.config.cached_stylizers() == 0
	assert !state.config.update_global_mode(.combined)
	assert state.config.update_global_mode(.full)
	assert state.get_or_create_token_stylizer(1, &languages) != none
	state.config.remove_server_data(99)
	assert state.config.cached_stylizers() == 1
	state.config.remove_server_data(1)
	assert state.config.cached_stylizers() == 0
	assert state.get_or_create_token_stylizer(1, &languages) != none
	state.config.clear_stylizers()
	assert state.config.cached_stylizers() == 0
	guard.drop()
	store.drop()
	assert semantic_counts.services == 1
}

fn test_dynamic_legend_selection_and_unknown_remote_selector_context() {
	reset_scenario()
	semantic_scenario.matching_selectors = [u64(1)]
	semantic_scenario.legend_sources = LegendSources{
		local:               true
		local_running:       true
		local_registrations: [
			Registration{ selector: [native(1)], provider: [provider('older')] },
			Registration{ selector: [native(2)], provider: [provider('newer-mismatch')] },
		]
		local_initial:       [Capabilities{ provider: [provider('initial')] }]
	}
	mut store := new_store(MockServices{})
	mut guard := read_recover(&store)
	state := guard.get()
	language := ['Rust']
	assert (state.semantic_tokens_legend(1, &language) or { panic('legend') }).token_types == ['older']
	assert semantic_scenario.legend_sources.local_registrations[0].selector[0].strong_count() == 1
	assert semantic_scenario.legend_sources.local_registrations[1].selector[0].strong_count() == 1
	semantic_scenario.matching_selectors = [u64(2)]
	assert (state.semantic_tokens_legend(1, &language) or { panic('legend') }).token_types == ['newer-mismatch']
	semantic_scenario.matching_selectors = []u64{}
	assert (state.semantic_tokens_legend(1, &language) or { panic('legend') }).token_types == ['initial']
	semantic_scenario.remote_context = false
	semantic_scenario.legend_sources = LegendSources{ remote_initial: [Capabilities{ provider: [provider('remote-initial')] }], remote_registrations: [Registration{ selector: [native(1)], provider: [provider('unsafe-to-guess')] }], current: [Capabilities{ provider: [provider('current')] }] }
	assert state.semantic_tokens_legend(1, &language) == none
	semantic_scenario.legend_sources = LegendSources{ remote_initial: [Capabilities{}], remote_registrations: [Registration{ provider: [provider('unfiltered')] }] }
	assert (state.semantic_tokens_legend(1, &language) or { panic('unfiltered') }).token_types == ['unfiltered']
	semantic_scenario.legend_sources = LegendSources{ remote_initial: [Capabilities{}], current: [Capabilities{ provider: [provider('must-not-use')] }] }
	assert state.semantic_tokens_legend(1, &language) == none
	semantic_scenario.legend_sources = LegendSources{ current: [Capabilities{ provider: [provider('fallback')] }] }
	assert (state.semantic_tokens_legend(1, &language) or { panic('fallback') }).token_types == ['fallback']
	guard.drop()
	store.drop()
	assert semantic_counts.services == 1
}

fn test_query_cache_reuse_delta_selection_and_native_destruction() {
	reset_scenario()
	semantic_scenario.servers = [u64(1)]
	semantic_scenario.responses[1] = full([u32(0), 0, 2, 0, 0], 'r1')
	semantic_scenario.pending_polls = 1
	mut store := new_store(MockServices{})
	mut buffer := native(5)
	mut first := semantic_tokens(&store, buffer.clone())
	assert first.poll().status == .pending
	result := drive(&first)
	assert result.status == .success && result.value.present && result.value.servers.len == 1
	assert semantic_counts.requests.len == 1 && semantic_counts.requests[0].request.kind == .full
	assert semantic_counts.scheduled == 1
	assert buffer.strong_count() == 1
	mut cached := semantic_tokens(&store, buffer.clone())
	assert cached.state.core.get() == first.state.core.get()
	assert semantic_counts.requests.len == 1 && semantic_counts.scheduled == 1
	semantic_scenario.version = Global{ values: [u32(2)] }
	semantic_scenario.delta_servers = [u64(1)]
	semantic_scenario.responses[1] = SemanticTokensResponse{ kind: .delta, edits: [SemanticTokensEdit{ start: 2, delete_count: 1, data: [u32(3)] }], result_id: 'r2' }
	mut second := semantic_tokens(&store, buffer.clone())
	assert semantic_counts.requests.len == 2
	assert semantic_counts.requests[1].request.kind == .delta
	assert semantic_counts.requests[1].request.previous_result_id or { panic('id') } == 'r1'
	updated := drive(&second)
	assert (*updated.value.servers[0].tokens.get())[0].range.end.offset == 3
	assert (*result.value.servers[0].tokens.get())[0].range.end.offset == 2
	assert semantic_counts.futures == 2 && semantic_counts.snapshots == 2
	first.drop()
	cached.drop()
	second.drop()
	store.drop()
	assert buffer.strong_count() == 1
	buffer.drop()
	assert semantic_counts.natives == 1 && semantic_counts.services == 1
}

fn test_refresh_targeted_missing_requests_server_shrink_and_growth() {
	reset_scenario()
	semantic_scenario.servers = [u64(1), 2]
	semantic_scenario.responses[1] = full([u32(0), 0, 1, 0, 0], 'one')
	semantic_scenario.responses[2] = full([u32(0), 1, 1, 0, 0], 'two')
	mut store := new_store(MockServices{})
	mut buffer := native(5)
	mut initial := semantic_tokens(&store, buffer.clone())
	assert drive(&initial).value.servers.len == 2
	refresh_semantic_tokens(&store, 1)
	semantic_scenario.empty_full_call = semantic_counts.full_calls + 2
	mut targeted := semantic_tokens(&store, buffer.clone())
	remaining := drive(&targeted)
	assert remaining.value.present && remaining.value.servers.len == 1
	assert cache_ids(&store) == [u64(2)]
	assert semantic_counts.requests.len == 2
	semantic_scenario.servers = []u64{}
	mut empty := semantic_tokens(&store, buffer.clone())
	empty_result := drive(&empty)
	assert empty_result.value.present && empty_result.value.servers.len == 0
	assert cache_ids(&store).len == 0
	assert semantic_counts.requests.len == 2
	semantic_scenario.servers = [u64(2)]
	mut grown := semantic_tokens(&store, buffer.clone())
	assert drive(&grown).value.servers.len == 1
	assert semantic_counts.requests.len == 3 && semantic_counts.requests[2].server == 2
	initial.drop()
	targeted.drop()
	empty.drop()
	grown.drop()
	store.drop()
	buffer.drop()
	assert semantic_counts.services == 1 && semantic_counts.natives == 1
}

fn test_absent_authoritative_servers_and_unknown_guest_server_set() {
	reset_scenario()
	mut store := new_store(MockServices{})
	mut buffer := native(5)
	mut absent := semantic_tokens(&store, buffer.clone())
	assert !drive(&absent).value.present
	assert semantic_counts.requests.len == 0
	semantic_scenario.servers = [u64(1)]
	semantic_scenario.responses[1] = full([u32(0), 0, 1, 0, 0], 'one')
	mut initial := semantic_tokens(&store, buffer.clone())
	assert drive(&initial).value.present
	semantic_scenario.local = false
	semantic_scenario.servers = []u64{}
	mut guest := semantic_tokens(&store, buffer.clone())
	assert drive(&guest).value.servers.len == 1
	assert cache_ids(&store) == [u64(1)]
	assert semantic_counts.requests.len == 1
	absent.drop()
	initial.drop()
	guest.drop()
	store.drop()
	buffer.drop()
	assert semantic_counts.services == 1
}

fn test_stale_generation_and_version_results_do_not_repopulate_cache() {
	reset_scenario()
	semantic_scenario.servers = [u64(1)]
	semantic_scenario.responses[1] = full([u32(0), 0, 1, 0, 0], 'new')
	semantic_scenario.pending_polls = 1
	mut store := new_store(MockServices{})
	mut buffer := native(5)
	mut stale := semantic_tokens(&store, buffer.clone())
	refresh_semantic_tokens(&store, 1)
	mut current := semantic_tokens(&store, buffer.clone())
	stale_result := drive(&stale)
	assert stale_result.value.present && stale_result.value.servers.len == 0
	assert cache_ids(&store).len == 0
	assert drive(&current).value.servers.len == 1
	semantic_scenario.version = Global{ values: [u32(2)] }
	mut old_version := semantic_tokens(&store, buffer.clone())
	semantic_scenario.version = Global{ values: [u32(3)] }
	semantic_scenario.responses[1] = full([u32(0), 0, 10, 0, 0], 'must-ignore')
	old := drive(&old_version)
	assert (*old.value.servers[0].tokens.get())[0].range.end.offset == 1
	mut guard := write_recover(&store)
	mut state := unsafe { guard.get() }
	assert state.semantic_tokens_result_id(1, &buffer) or { panic('id') } == 'new'
	guard.drop()
	stale.drop()
	current.drop()
	old_version.drop()
	store.drop()
	buffer.drop()
	assert semantic_counts.futures == 3 && semantic_counts.services == 1
}

fn test_remote_join_partial_errors_empty_transport_and_capability_loss() {
	reset_scenario()
	semantic_scenario.remote = true
	semantic_scenario.local = false
	semantic_scenario.servers = [u64(1), 2]
	semantic_scenario.wire_servers = [u64(1), 2]
	semantic_scenario.responses[1] = full([u32(0), 0, 1, 0, 0], 'one')
	semantic_scenario.failed_servers = [u64(2)]
	semantic_scenario.pending_polls = 1
	mut store := new_store(MockServices{})
	mut buffer := native(5)
	mut task := semantic_tokens(&store, buffer.clone())
	assert task.poll().status == .pending
	assert store.strong_count() == 2
	result := drive(&task)
	assert result.value.present && result.value.servers.len == 1
	assert store.strong_count() == 1
	assert semantic_counts.logs.len == 1 && semantic_counts.logs[0].contains('server 2')
	assert semantic_counts.remote_filters == [u64(0)]
	assert semantic_counts.remote_futures == 1 && semantic_counts.futures == 2
	semantic_scenario.version = Global{ values: [u32(2)] }
	semantic_scenario.remote_failure = true
	mut transport := semantic_tokens(&store, buffer.clone())
	assert drive(&transport).value.present
	assert cache_ids(&store) == [u64(1)]
	assert semantic_counts.logs[semantic_counts.logs.len - 1] == 'remote unavailable'
	semantic_scenario.version = Global{ values: [u32(3)] }
	semantic_scenario.capable = false
	mut incapable := semantic_tokens(&store, buffer.clone())
	assert !drive(&incapable).value.present
	assert cache_ids(&store).len == 0
	task.drop()
	transport.drop()
	incapable.drop()
	store.drop()
	buffer.drop()
	assert semantic_counts.services == 1
	assert semantic_counts.natives == 6
}

fn test_weak_store_context_failure_and_shared_error_ownership() {
	reset_scenario()
	semantic_scenario.servers = [u64(1)]
	semantic_scenario.responses[1] = full([u32(0), 0, 1, 0, 0], 'one')
	mut store := new_store(MockServices{})
	mut buffer := native(5)
	mut task := semantic_tokens(&store, buffer.clone())
	store.drop()
	result := drive(&task)
	assert result.status == .failure && result.failure[0].msg() == 'LSP store has been released'
	assert buffer.strong_count() == 1
	assert semantic_counts.services == 1
	task.drop()
	buffer.drop()
	reset_scenario()
	semantic_scenario.context_error = true
	mut contextual := new_store(MockServices{})
	mut context_buffer := native(6)
	mut failed := semantic_tokens(&contextual, context_buffer.clone())
	failure := drive(&failed)
	assert failure.status == .failure && failure.failure[0].msg() == 'native context closed'
	assert failure.failure[0].owner.strong_count() == 2
	second := failed.poll()
	assert second.failure[0].owner.strong_count() == 3
	failed.drop()
	contextual.drop()
	context_buffer.drop()
	assert semantic_counts.services == 1
}

fn test_refresh_wire_notification_dedup_and_data_eviction() {
	reset_scenario()
	semantic_scenario.downstream = true
	semantic_scenario.send_error = true
	mut store := new_store(MockServices{})
	mut buffer := native(5)
	mut task := semantic_tokens(&store, buffer.clone())
	_ = drive(&task)
	_ = handle_refresh_semantic_tokens(&store, 7)
	refresh_semantic_tokens(&store, 7)
	assert semantic_counts.refreshes == [u64(7), 7]
	assert semantic_counts.wire_ids == [u64(900), 901]
	assert semantic_counts.logs == ['wire closed', 'wire closed']
	mut guard := write_recover(&store)
	mut state := unsafe { guard.get() }
	mut data := &state.buffers[0].semantic[0]
	assert data.pending_refreshes == [u64(7)]
	before := data.generation
	data.raw_tokens.insert(7, server_tokens(from_full([u32(0), 0, 1, 0, 0], 'seven')))
	data.fetched_servers = [u64(7)]
	data.remove_server_data(7)
	assert data.pending_refreshes.len == 0 && data.raw_tokens.servers.len == 0 && data.fetched_servers.len == 0
	assert data.generation == before + 1
	data.pending_refreshes = [u64(8)]
	data.evict_all()
	assert data.pending_refreshes == [u64(8)] && data.generation == before + 2
	guard.drop()
	task.drop()
	store.drop()
	buffer.drop()
	assert semantic_counts.services == 1
	assert semantic_counts.natives == 3
}

fn (mut value SemanticScenario) reset_value() { value = SemanticScenario{} }

fn (mut value SemanticCounters) reset_value() { value = SemanticCounters{} }

struct MockConversion implements Owned, Drop {
mut:
	jobs     []ConversionJob
	released bool
}

fn (mut future MockConversion) poll() ConversionPoll {
	if future.jobs[0].poll() {
		return ConversionPoll{ ready: true, value: future.jobs[0].result() }
	}
	semantic_counts.yields++
	return ConversionPoll{}
}

fn (mut future MockConversion) drop() {
	if future.released { return }
	future.released = true
	unsafe { future.jobs.free() }
}
