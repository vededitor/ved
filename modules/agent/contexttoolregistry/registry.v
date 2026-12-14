module contexttoolregistry

import sync.arc
import json2
import modules.foundation.utilmarkdown
import log

pub struct Maybe[T] {
pub:
	value ?T
}

pub const max_inline_arg_len = 120

pub fn mcp_tool_id(server_id &string, tool_name &string) string {
	return 'mcp:${*server_id}:${*tool_name}'
}

pub struct StoreHandle implements Drop {
pub:
	id      u64
	release fn (u64) = ignore_release
}

pub fn (mut handle StoreHandle) drop() { handle.release(handle.id) }

pub fn ignore_release(_ u64) {}

pub struct RegistryLife {}

pub struct ToolDefinition implements IClone {
pub:
	name         string
	description  ?string
	input_schema string = 'null'
}

pub struct PromptDefinition implements IClone {
pub:
	name     string
	raw_json string
}

pub struct ContextServerPrompt implements IClone {
pub:
	server_id string
	prompt    PromptDefinition
}

pub enum RegistryEvent {
	tools_changed
	prompts_changed
}

pub enum ServerStatus {
	starting
	authenticating
	running
	stopped
	error
	auth_required
	client_secret_required
}

pub enum LoadKind {
	tools
	prompts
}

pub struct ServerInfo implements IClone {
pub:
	id          string
	running     bool
	initialized bool
	tools       bool
	prompts     bool
}

pub struct Subscription implements Drop {
pub:
	id      u64
	release fn (u64) = ignore_release
}

pub fn (mut subscription Subscription) drop() { subscription.release(subscription.id) }

pub struct LoadLease implements Drop {
pub:
	id     u64
	cancel fn (u64) = ignore_release
pub mut:
	completed arc.Atomic[bool]
}

pub fn new_load_lease(id u64, cancel fn (u64)) LoadLease {
	return LoadLease{ id: id, cancel: cancel, completed: arc.new_atomic(false) }
}

pub fn (mut lease LoadLease) drop() {
	if !lease.completed.load() { lease.cancel(lease.id) }
	lease.completed.drop()
}

pub struct LoadTicket {
pub:
	registry   arc.Weak[RegistryLife]
	store      arc.Arc[StoreHandle]
	server_id  string
	kind       LoadKind
	generation u64
	lease      LoadLease
}

struct RegisteredServer implements Drop {
mut:
	id                string
	tools             []arc.Arc[ContextServerTool]
	prompts           []ContextServerPrompt
	tool_generation   u64
	prompt_generation u64
	load_tools        ?arc.Arc[LoadTicket]
	load_prompts      ?arc.Arc[LoadTicket]
	subscription      ?Subscription
}

pub struct Registry {
	store        arc.Arc[StoreHandle]
	life         arc.Arc[RegistryLife]
	subscription Subscription
mut:
	registered []RegisteredServer
pub mut:
	events        []RegistryEvent
	notifications int
}

pub struct ServerTools implements Owned {
pub:
	server_id string
	tools     []arc.Arc[ContextServerTool]
}

pub struct ServerSnapshot implements Drop {
pub mut:
	entries []ServerTools
}

pub fn (mut snapshot ServerSnapshot) drop() {
	snapshot.entries = []ServerTools{}
}

pub interface RegistryHost {
mut:
	running_servers(store_id u64) []ServerInfo
	server(store_id u64, server_id &string) ?ServerInfo
	subscribe_store(store_id u64) Subscription
	subscribe_tools_changed(server_id &string, registry arc.Weak[RegistryLife]) ?Subscription
	start_load(server_id &string, kind LoadKind) !LoadLease
}

pub fn new_registry(store arc.Arc[StoreHandle], mut host RegistryHost) Registry {
	mut registry := Registry{ store: store.clone(), life: arc.new(RegistryLife{}), subscription: host.subscribe_store(store.get().id) }
	servers := host.running_servers(store.get().id)
	for server in servers {
		if ticket := registry.reload_tools_for_server(server.id.clone(), mut host) {
			finish_scheduling(ticket)
		}
		if ticket := registry.reload_prompts_for_server(server.id.clone(), mut host) {
			finish_scheduling(ticket)
		}
	}
	return registry
}

pub fn (registry &Registry) servers() ServerSnapshot {
	mut output := []ServerTools{}
	for registered_index in 0 .. registry.registered.len {
		server := &registry.registered[registered_index]
		mut tools := []arc.Arc[ContextServerTool]{}
		for tool_index in 0 .. server.tools.len { tools << server.tools[tool_index].clone() }
		output << ServerTools{ server_id: server.id.clone(), tools: tools }
	}
	return ServerSnapshot{ entries: output }
}

pub fn (registry &Registry) prompts() []ContextServerPrompt {
	mut output := []ContextServerPrompt{}
	for registered_index in 0 .. registry.registered.len {
		server := &registry.registered[registered_index]
		for prompt in server.prompts { output << prompt.clone() }
	}
	return output
}

pub fn (registry &Registry) find_prompt(server_id ?string, name &string) ?ContextServerPrompt {
	filtered := server_id != none
	requested_server := server_id or { '' }
	for registered_index in 0 .. registry.registered.len {
		server := &registry.registered[registered_index]
		if filtered && server.id != requested_server { continue }
		for prompt in server.prompts { if prompt.prompt.name == *name { return prompt.clone() } }
	}
	return none
}

pub fn (registry &Registry) server_store() arc.Arc[StoreHandle] { return registry.store.clone() }

fn (registry &Registry) server_index(server_id &string) int {
	for i in 0 .. registry.registered.len {
		if registry.registered[i].id == *server_id { return i }
	}
	return -1
}

fn init_registered_server(server_id &string, store &arc.Arc[StoreHandle], life &arc.Arc[RegistryLife], mut host RegistryHost) RegisteredServer {
	mut subscription := ?Subscription(none)
	if server := host.server(store.get().id, server_id) {
		if server.running && server.initialized && server.tools {
			subscription = host.subscribe_tools_changed(server_id, life.downgrade())
		}
	}
	return RegisteredServer{ id: server_id.clone(), subscription: subscription }
}

fn (mut registry Registry) get_or_register_server(server_id &string, mut host RegistryHost) int {
	i := registry.server_index(server_id)
	if i >= 0 { return i }
	registry.registered << init_registered_server(server_id, &registry.store, &registry.life, mut host)
	return registry.registered.len - 1
}

pub fn (mut registry Registry) reload_tools_for_server(server_id string, mut host RegistryHost) ?arc.Arc[LoadTicket] {
	server := host.server(registry.store.get().id, &server_id) or { return none }
	if !server.running || !server.initialized || !server.tools { return none }
	i := registry.get_or_register_server(&server_id, mut host)
	lease := host.start_load(&server_id, .tools) or { return none }
	registry.registered[i].tool_generation++
	ticket := arc.new(LoadTicket{ registry: registry.life.downgrade(), store: registry.store.clone(), server_id: server_id.clone(), kind: .tools, generation: registry.registered[i].tool_generation, lease: lease })
	registry.registered[i].cancel_tools()
	registry.registered[i].load_tools = ticket.clone()
	return ticket
}

pub fn (mut registry Registry) reload_prompts_for_server(server_id string, mut host RegistryHost) ?arc.Arc[LoadTicket] {
	server := host.server(registry.store.get().id, &server_id) or { return none }
	if !server.running || !server.initialized || !server.prompts { return none }
	i := registry.get_or_register_server(&server_id, mut host)
	lease := host.start_load(&server_id, .prompts) or { return none }
	registry.registered[i].prompt_generation++
	ticket := arc.new(LoadTicket{ registry: registry.life.downgrade(), store: registry.store.clone(), server_id: server_id.clone(), kind: .prompts, generation: registry.registered[i].prompt_generation, lease: lease })
	registry.registered[i].cancel_prompts()
	registry.registered[i].load_prompts = ticket.clone()
	return ticket
}

pub fn (mut registry Registry) complete_tools(ticket &LoadTicket, response ?[]ToolDefinition) {
	if !registry.accepts(ticket) { return }
	i := registry.server_index(&ticket.server_id)
	if i < 0 || ticket.generation != registry.registered[i].tool_generation { return }
	ticket.lease.completed.store(true)
	registry.registered[i].tools = []arc.Arc[ContextServerTool]{}
	if tools := response {
		for definition in tools {
			// BTreeMap insertion replaces duplicate names while preserving name ordering.
			registry.registered[i].tools = registry.registered[i].tools.filter(it.get().tool.name != definition.name)
			registry.registered[i].tools << arc.new(new_tool(registry.store.clone(), ticket.server_id.clone(), definition.clone()))
		}
		registry.registered[i].tools.sort_with_compare(fn (a &arc.Arc[ContextServerTool], b &arc.Arc[ContextServerTool]) int {
			return if a.get().tool.name < b.get().tool.name {
				-1
			} else if a.get().tool.name > b.get().tool.name {
				1
			} else {
				0
			}
		})
		registry.events << .tools_changed
		registry.notifications++
	}
}

pub fn (mut registry Registry) complete_prompts(ticket &LoadTicket, response ?[]PromptDefinition) {
	if !registry.accepts(ticket) { return }
	i := registry.server_index(&ticket.server_id)
	if i < 0 || ticket.generation != registry.registered[i].prompt_generation { return }
	ticket.lease.completed.store(true)
	registry.registered[i].prompts = []ContextServerPrompt{}
	if prompts := response {
		for definition in prompts {
			registry.registered[i].prompts = registry.registered[i].prompts.filter(it.prompt.name != definition.name)
			registry.registered[i].prompts << ContextServerPrompt{ server_id: ticket.server_id.clone(), prompt: definition.clone() }
		}
		registry.registered[i].prompts.sort(a.prompt.name < b.prompt.name)
		registry.events << .prompts_changed
		registry.notifications++
	}
}

pub fn (mut registry Registry) handle_context_server_store_event(server_id &string, status ServerStatus, mut host RegistryHost) {
	match status {
		.starting, .authenticating {}
		.running {
			if ticket := registry.reload_tools_for_server(server_id.clone(), mut host) {
				finish_scheduling(ticket)
			}
			if ticket := registry.reload_prompts_for_server(server_id.clone(), mut host) {
				finish_scheduling(ticket)
			}
		}
		.stopped, .error, .auth_required, .client_secret_required {
			i := registry.server_index(server_id)
			if i >= 0 {
				if registry.registered[i].tools.len > 0 { registry.events << .tools_changed }
				if registry.registered[i].prompts.len > 0 { registry.events << .prompts_changed }
				registry.registered.delete(i)
			}
			registry.notifications++
		}
	}
}

pub struct ContextServerTool {
pub:
	store     arc.Arc[StoreHandle]
	server_id string
	tool      ToolDefinition
}

pub fn new_tool(store arc.Arc[StoreHandle], server_id string, tool ToolDefinition) ContextServerTool {
	return ContextServerTool{ store: store, server_id: server_id, tool: tool }
}

pub fn (tool &ContextServerTool) name() string { return tool.tool.name.clone() }

pub fn (tool &ContextServerTool) description() string {
	if value := tool.tool.description { return value.clone() }
	return ''
}

pub fn (tool &ContextServerTool) kind() string { return 'other' }

pub fn (tool &ContextServerTool) initial_title(input json2.Any) string {
	return format_mcp_initial_title(&tool.tool.name, &input)
}

pub type NormalizeSchema = fn (schema &string) !string

pub fn unavailable_schema_normalizer(_ &string) !string {
	return error('language-model tool schema normalizer is not connected')
}

pub fn (tool &ContextServerTool) input_schema(normalize NormalizeSchema) !string {
	value := json2.decode_standard[json2.Any](tool.tool.input_schema)!
	mut schema := tool.tool.input_schema.clone()
	if value is json2.Null { schema = '{"type":"object","properties":{}}' }
	if value is map[string]json2.Any {
		if value.len == 0 { schema = '{"type":"object","properties":{}}' }
	}
	return normalize(&schema)
}

pub struct ToolInput implements Owned {
pub:
	id u64
}

pub struct Permit implements Owned {
pub:
	id u64
}

pub enum ContentKind {
	text
	image
	audio
	resource
	resource_link
}

pub struct Content implements IClone {
pub:
	kind      ContentKind
	text      string
	data      string
	mime_type string
}

pub struct ModelImage {
pub:
	bytes     []u8
	mime_type string
}

pub struct ResultContent {
pub:
	kind  ContentKind
	text  string
	image ?ModelImage
}

pub struct ToolResponse {
pub:
	is_error bool
	content  []Content
}

pub struct CallEvent {
pub:
	cancelled bool
	response  ?ToolResponse
}

pub struct ToolOutput {
pub:
	raw_output        string
	llm_output        []ResultContent
	tool_call_content []Content
}

pub struct CallRequest {
pub:
	name      string
	arguments ?string
}

pub interface ToolHost {
mut:
	running_server(store_id u64, server_id &string) bool
	client_initialized(server_id &string) bool
	begin_authorization(initial_title &string, tool_id &string, display_name &string) !Permit
	receive_input(input ToolInput) !json2.Any
	await_authorization(permit Permit) !
	request_or_cancel(server_id &string, request &CallRequest) !CallEvent
	decode_image(data &string, mime_type &string) !Maybe[ModelImage]
	update_content(content &[]Content)
	get_prompt(server_id &string, name &string, arguments ?map[string]string) !string
	trace(message &string)
}

pub fn run(tool arc.Arc[ContextServerTool], input ToolInput, mut host ToolHost) !ToolOutput {
	value := tool.get()
	if !host.running_server(value.store.get().id, &value.server_id) {
		return error('Context server not found')
	}
	id := mcp_tool_id(&value.server_id, &value.tool.name)
	title := format_mcp_initial_title(&value.tool.name, &json2.Any(json2.null))
	permit := host.begin_authorization(&title, &id, &value.tool.name)!
	arguments_value := host.receive_input(input)!
	host.await_authorization(permit)!
	if !host.client_initialized(&value.server_id) { return error('Context server not initialized') }
	mut request_arguments := ?string(none)
	if arguments_value is map[string]json2.Any { request_arguments = json2.encode(arguments_value) }
	request := CallRequest{ name: value.tool.name.clone(), arguments: request_arguments }
	trace_message := 'Running tool: ${value.tool.name} with arguments: ${request.arguments}'
	host.trace(&trace_message)
	event := host.request_or_cancel(&value.server_id, &request)!
	if event.cancelled { return error('MCP tool cancelled by user') }
	response := event.response or { return error('MCP request completed without a response') }
	if response.is_error {
		mut message := ''.to_owned()
		for content in response.content { if content.kind == .text { message += content.text } }
		return error(message)
	}
	mut llm := []ResultContent{}
	mut contents := []Content{}
	mut text := ''.to_owned()
	for content in response.content {
		match content.kind {
			.text {
				text += content.text
				contents << content.clone()
				llm << ResultContent{ kind: .text, text: content.text.clone() }
			}
			.image {
				contents << content.clone()
				converted := host.decode_image(&content.data, &content.mime_type) or {
					log.warn('Failed to convert MCP tool response image with MIME type `${content.mime_type}` for language model input: ${err.msg()}')
					continue
				}
				if image := converted.value {
					llm << ResultContent{ kind: .image, image: image }
				} else {
					log.warn('Skipping MCP tool response image with MIME type `${content.mime_type}` because it cannot be converted for language model input')
				}
			}
			.audio { log.warn('Ignoring audio content from tool response') }
			.resource { log.warn('Ignoring resource content from tool response') }
			.resource_link { log.warn('Ignoring resource link content from tool response') }
		}
	}
	if contents.len > 0 { host.update_content(&contents) }
	return ToolOutput{ raw_output: json2.encode(text), llm_output: llm, tool_call_content: contents }
}

pub fn (tool &ContextServerTool) replay(_ &string, _ &string) ! {}

pub fn format_mcp_initial_title(tool_name &string, input &json2.Any) string {
	if value := single_string_arg(input) {
		preview := truncate_chars(&value, max_inline_arg_len)
		escaped := utilmarkdown.new_escaped(&preview)
		return 'Run MCP tool `${*tool_name}` ${escaped.str()}'
	}
	return 'Run MCP tool `${*tool_name}`'
}

pub fn single_string_arg(input &json2.Any) ?string {
	if input is map[string]json2.Any {
		if input.len != 1 { return none }
		for _, value in input {
			if value is string { return value.clone() }
			return none
		}
	}
	return none
}

pub fn truncate_chars(text &string, max int) string {
	runes := text.runes()
	if runes.len <= max { return text.clone() }
	return runes[..max].string() + '…'
}

pub fn get_prompt(store &arc.Arc[StoreHandle], server_id &string, prompt_name &string, arguments map[string]string, mut host ToolHost) !string {
	if !host.running_server(store.get().id, server_id) { return error('Context server not found') }
	if !host.client_initialized(server_id) { return error('Context server not initialized') }
	mut optional_arguments := ?map[string]string(none)
	if arguments.len > 0 { optional_arguments = arguments.clone() }
	return host.get_prompt(server_id, prompt_name, optional_arguments)
}

fn cancel_ticket(ticket &LoadTicket) {
	if !ticket.lease.completed.swap(true) { ticket.lease.cancel(ticket.lease.id) }
}

fn (server &RegisteredServer) cancel_tools() {
	if server.load_tools != none { cancel_ticket(server.load_tools.get()) }
}

fn (server &RegisteredServer) cancel_prompts() {
	if server.load_prompts != none { cancel_ticket(server.load_prompts.get()) }
}

fn (mut server RegisteredServer) drop() {
	server.cancel_tools()
	server.cancel_prompts()
	server.tools = []arc.Arc[ContextServerTool]{}
	server.prompts = []ContextServerPrompt{}
	server.load_tools = none
	server.load_prompts = none
	server.subscription = none
	server.id = ''
}

fn (registry &Registry) accepts(ticket &LoadTicket) bool {
	owner := ticket.registry.upgrade() or { return false }
	return matches_registry(owner, &registry.life)
}

fn matches_registry(owner arc.Arc[RegistryLife], expected &arc.Arc[RegistryLife]) bool {
	return arc.ptr_eq(&owner, expected)
}

// Native notification delivery upgrades the registry weak owner before dispatch.
pub fn (mut registry Registry) handle_tools_changed_notification(server_id &string, mut host RegistryHost) {
	log.info('Received tools/list_changed notification for server ${*server_id}')
	if ticket := registry.reload_tools_for_server(server_id.clone(), mut host) {
		finish_scheduling(ticket)
	}
}

// The registry retains its task owner; release the caller's returned owner
// after scheduling a load from an initialization or notification callback.
fn finish_scheduling(_ticket arc.Arc[LoadTicket]) {}

pub fn (mut registry Registry) fail_tools(ticket &LoadTicket, message &string) {
	log.error(message.clone())
	registry.complete_tools(ticket, none)
}

pub fn (mut registry Registry) fail_prompts(ticket &LoadTicket, message &string) {
	log.error(message.clone())
	registry.complete_prompts(ticket, none)
}
