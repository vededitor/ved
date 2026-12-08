module contexttoolregistry

import sync.arc
import json2

struct MockRegistryHost {
	cancellations  arc.Atomic[int]
	initial_server bool
mut:
	next_id u64
}

fn (mut h MockRegistryHost) running_servers(_ u64) []ServerInfo {
	if h.initial_server {
		return [ServerInfo{ id: 'server', running: true, initialized: true, tools: true, prompts: true }]
	}
	return []ServerInfo{}
}

fn (mut h MockRegistryHost) server(_ u64, server_id &string) ?ServerInfo {
	return ServerInfo{ id: server_id.clone(), running: true, initialized: true, tools: true, prompts: true }
}

fn (mut h MockRegistryHost) subscribe_store(_ u64) Subscription { return Subscription{ id: 1 } }

fn (mut h MockRegistryHost) subscribe_tools_changed(_ &string, _ arc.Weak[RegistryLife]) ?Subscription {
	return Subscription{ id: 2 }
}

fn (mut h MockRegistryHost) start_load(_ &string, _ LoadKind) !LoadLease {
	h.next_id++
	counter := h.cancellations.clone()
	return new_load_lease(h.next_id, fn [counter] (_ u64) { counter.add(1) })
}

fn test_registry_reloads_sort_tools_and_preserve_shared_store_owners() {
	counter := arc.new_atomic(0)
	mut host := MockRegistryHost{ cancellations: counter.clone() }
	store := arc.new(StoreHandle{ id: 1 })
	mut registry := new_registry(store.clone(), mut host)
	task := registry.reload_tools_for_server('server', mut host) or { panic('task') }
	registry.complete_tools(task.get(), [ToolDefinition{ name: 'z' }, ToolDefinition{ name: 'a' }])
	servers := registry.servers()
	assert servers.entries.len == 1 && servers.entries[0].tools.len == 2
	assert servers.entries[0].tools[0].get().name() == 'a'
	assert servers.entries[0].tools[1].get().name() == 'z'
	assert registry.events == [RegistryEvent.tools_changed]
	assert registry.notifications == 1
	assert store.strong_count() >= 4
}

fn test_stale_replies_and_failure_clear_without_emitting_success() {
	counter := arc.new_atomic(0)
	mut host := MockRegistryHost{ cancellations: counter.clone() }
	mut registry := new_registry(arc.new(StoreHandle{ id: 1 }), mut host)
	old := registry.reload_tools_for_server('server', mut host) or { panic('old') }
	new := registry.reload_tools_for_server('server', mut host) or { panic('new') }
	registry.complete_tools(old.get(), [ToolDefinition{ name: 'stale' }])
	stale_snapshot := registry.servers()
	assert stale_snapshot.entries[0].tools.len == 0
	registry.complete_tools(new.get(), [ToolDefinition{ name: 'fresh' }])
	failed := registry.reload_tools_for_server('server', mut host) or { panic('failed') }
	registry.complete_tools(failed.get(), none)
	failed_snapshot := registry.servers()
	assert failed_snapshot.entries[0].tools.len == 0
	assert registry.events.len == 1
}

fn test_prompt_lookup_status_changes_and_late_reply_after_removal() {
	counter := arc.new_atomic(0)
	mut host := MockRegistryHost{ cancellations: counter.clone() }
	mut registry := new_registry(arc.new(StoreHandle{ id: 1 }), mut host)
	task := registry.reload_prompts_for_server('server', mut host) or { panic('task') }
	registry.complete_prompts(task.get(), [PromptDefinition{ name: 'help', raw_json: '{"name":"help"}' }])
	name := 'help'
	found := registry.find_prompt('server', &name) or { panic('prompt') }
	assert found.server_id == 'server'
	assert registry.find_prompt('another', &name) == none
	id := 'server'
	registry.handle_context_server_store_event(&id, .stopped, mut host)
	stopped_snapshot := registry.servers()
	assert registry.prompts().len == 0 && stopped_snapshot.entries.len == 0
	registry.complete_prompts(task.get(), [PromptDefinition{ name: 'late' }])
	assert registry.prompts().len == 0
	assert registry.events == [RegistryEvent.prompts_changed, .prompts_changed]
}

fn test_title_uses_unicode_character_limit_and_single_string_only() {
	name := 'fetch'
	input := json2.decode_standard[json2.Any]('{"url":"https://example.com/a_b"}') or { panic(err) }
	title := format_mcp_initial_title(&name, &input)
	assert title == 'Run MCP tool `fetch` https://example.com/a\\_b'
	text := 'é'.repeat(121)
	truncated := truncate_chars(&text, 120)
	assert truncated.runes().len == 121 && truncated.ends_with('…')
	empty := json2.decode_standard[json2.Any]('{}') or { panic(err) }
	assert format_mcp_initial_title(&name, &empty) == 'Run MCP tool `fetch`'
	multi := json2.decode_standard[json2.Any]('{"one":"a","two":"b"}') or { panic(err) }
	assert single_string_arg(&multi) == none
}

struct MockToolHost {
	cancelled      bool
	error_response bool
mut:
	phase   int
	updated int
}

fn (mut h MockToolHost) running_server(_ u64, _ &string) bool { return true }

fn (mut h MockToolHost) client_initialized(_ &string) bool { return true }

fn (mut h MockToolHost) begin_authorization(title &string, id &string, _ &string) !Permit {
	assert title.contains('Run MCP tool') && id.starts_with('mcp:')
	h.phase = 1
	return Permit{ id: 1 }
}

fn (mut h MockToolHost) receive_input(_ ToolInput) !json2.Any {
	assert h.phase == 1
	h.phase = 2
	return json2.decode_standard[json2.Any]('{"query":"hello"}')!
}

fn (mut h MockToolHost) await_authorization(_ Permit) ! {
	assert h.phase == 2
	h.phase = 3
}

fn (mut h MockToolHost) request_or_cancel(_ &string, request &CallRequest) !CallEvent {
	assert h.phase == 3 && request.arguments != none
	return CallEvent{
		cancelled: h.cancelled
		response:  ToolResponse{
			is_error: h.error_response
			content:  [
				Content{ kind: .text, text: 'one' },
				Content{ kind: .image, data: 'image', mime_type: 'image/png' },
				Content{ kind: .audio },
				Content{ kind: .text, text: 'two' },
			]
		}
	}
}

fn (mut h MockToolHost) decode_image(data &string, mime &string) !Maybe[ModelImage] {
	return Maybe[ModelImage]{ value: ModelImage{ bytes: data.bytes(), mime_type: mime.clone() } }
}

fn (mut h MockToolHost) trace(message &string) {
	assert h.phase == 3 && message.contains('Running tool:')
}

fn (mut h MockToolHost) update_content(content &[]Content) { h.updated = content.len }

fn (mut h MockToolHost) get_prompt(_ &string, _ &string, arguments ?map[string]string) !string {
	return if arguments == none { 'no arguments' } else { 'arguments' }
}

fn test_authorization_precedes_call_and_response_content_is_filtered() {
	mut host := MockToolHost{}
	tool := arc.new(new_tool(arc.new(StoreHandle{ id: 1 }), 'server', ToolDefinition{ name: 'tool' }))
	output := run(tool.clone(), ToolInput{ id: 1 }, mut host) or { panic(err) }
	assert output.raw_output == '"onetwo"'
	assert output.llm_output.len == 3 && output.tool_call_content.len == 3 && host.updated == 3
	assert tool.get().name() == 'tool'
	store := tool.get().store.clone()
	server := 'server'
	name := 'help'
	assert get_prompt(&store, &server, &name, map[string]string{}, mut host) or { panic(err) } == 'no arguments'
}

fn test_cancellation_and_error_response_do_not_publish_content() {
	mut cancelled := MockToolHost{ cancelled: true }
	tool := arc.new(new_tool(arc.new(StoreHandle{ id: 1 }), 'server', ToolDefinition{ name: 'tool' }))
	run(tool.clone(), ToolInput{ id: 1 }, mut cancelled) or { assert err.msg() == 'MCP tool cancelled by user' }
	assert cancelled.updated == 0
	mut failed := MockToolHost{ error_response: true }
	run(tool.clone(), ToolInput{ id: 2 }, mut failed) or {
		assert err.msg() == 'onetwo'
		return
	}
	assert false
}

fn unchanged_schema(schema &string) !string { return schema.clone() }

fn test_null_and_empty_schema_have_object_defaults() {
	tool := new_tool(arc.new(StoreHandle{ id: 1 }), 'server', ToolDefinition{ name: 'tool' })
	assert tool.input_schema(unchanged_schema) or { panic(err) } == '{"type":"object","properties":{}}'
	assert tool.description() == '' && tool.kind() == 'other'
}

fn test_duplicate_definitions_keep_last_value_and_replacement_cancels_once() {
	counter := arc.new_atomic(0)
	mut host := MockRegistryHost{ cancellations: counter.clone() }
	mut registry := new_registry(arc.new(StoreHandle{ id: 1 }), mut host)
	old := registry.reload_tools_for_server('server', mut host) or { panic('old') }
	new := registry.reload_tools_for_server('server', mut host) or { panic('new') }
	assert counter.load() == 1
	assert old.get().lease.completed.load()
	registry.complete_tools(new.get(), [
		ToolDefinition{ name: 'z', description: 'old' },
		ToolDefinition{ name: 'a' },
		ToolDefinition{ name: 'z', description: 'last' },
	])
	servers := registry.servers()
	assert servers.entries[0].tools[0].get().name() == 'a'
	assert servers.entries[0].tools[1].get().description() == 'last'
	assert counter.load() == 1
	task := registry.reload_prompts_for_server('server', mut host) or { panic('prompt') }
	registry.complete_prompts(task.get(), [
		PromptDefinition{ name: 'z', raw_json: 'old' },
		PromptDefinition{ name: 'a' },
		PromptDefinition{ name: 'z', raw_json: 'last' },
	])
	prompts := registry.prompts()
	assert prompts[0].prompt.name == 'a' && prompts[1].prompt.raw_json == 'last'
}

fn scoped_registry_owners(releases &arc.Atomic[int]) arc.Weak[RegistryLife] {
	captured := releases.clone()
	store := arc.new(StoreHandle{ id: 5, release: fn [captured] (_ u64) { captured.add(1) } })
	mut host := MockRegistryHost{ cancellations: arc.new_atomic(0), initial_server: true }
	mut registry := new_registry(store.clone(), mut host)
	server := 'server'
	registry.handle_context_server_store_event(&server, .running, mut host)
	registry.handle_tools_changed_notification(&server, mut host)
	ticket := registry.reload_tools_for_server('server', mut host) or { panic('ticket') }
	registry.complete_tools(ticket.get(), [ToolDefinition{ name: 'tool' }])
	assert registry.life.strong_count() == 1
	snapshot := registry.servers()
	assert snapshot.entries[0].tools[0].strong_count() == 2
	return registry.life.downgrade()
}

fn test_registry_scope_releases_shared_store_and_expires_weak_liveness() {
	releases := arc.new_atomic(0)
	weak := scoped_registry_owners(&releases)
	assert releases.load() == 1
	assert weak.upgrade() == none
}
