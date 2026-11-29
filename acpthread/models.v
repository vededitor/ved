// SPDX-License-Identifier: GPL-3.0-or-later
// Production translation of Zed crates/acp_thread/src/acp_thread.rs:1-1182.
// Original revision: 1ee5d079e0c70319134f3579db345be210b808bb.
// Rust Arc<str>/SharedString become explicitly cloned owning V strings. Entity
// handles remain references; ordinary borrowed inputs use reference receivers.
module acpthread

import json2
import net.urllib

// Rust: MetadataUpdate, lines 62-91.
pub struct MetadataUpdate implements IClone {
pub mut:
	version ProtocolVersion
	patch   Patch[Metadata]
}

pub fn (update &MetadataUpdate) apply(mut stored ?Metadata) bool {
	if update.patch.state == .undefined { return false }
	previous := if old := stored { ?Metadata(old.clone()) } else { ?Metadata(none) }
	if update.version == .v1 {
		stored = if update.patch.state == .null {
			?Metadata(none)
		} else {
			?Metadata(update.patch.value.clone())
		}
	} else {
		acp_apply_meta_update(mut stored, &update.patch)
		// Empty entity metadata and absent metadata have the same meaning in v2.
		current := if value := stored { ?Metadata(value.clone()) } else { ?Metadata(none) }
		return !metadata_equal(current, previous, true)
	}
	current := if value := stored { ?Metadata(value.clone()) } else { ?Metadata(none) }
	return !metadata_equal(current, previous, false)
}

// Returned when the model stops because it exhausted its output token budget.
// Rust: MaxOutputTokensError, lines 93-103.
pub struct MaxOutputTokensError {}

pub fn (_ MaxOutputTokensError) msg() string { return 'output token limit reached' }

pub fn (_ MaxOutputTokensError) code() int { return 0 }

pub fn (_ MaxOutputTokensError) str() string { return 'output token limit reached' }

// Legacy ACP metadata key used before tool calls had a dedicated name field.
pub const tool_name_meta_key = 'tool_name'

// Extracts a tool name from the legacy ACP metadata field.
// Rust: tool_name_from_meta, lines 108-114.
pub fn tool_name_from_meta(meta ?Metadata) ?string { return meta_string(meta, tool_name_meta_key) }

// Creates ACP metadata containing the legacy tool-name field.
// Rust: meta_with_tool_name, lines 116-119.
pub fn meta_with_tool_name(tool_name string) Metadata {
	return singleton_metadata(tool_name_meta_key, JsonValue(tool_name))
}

// Key used in ACP AvailableCommand meta to record which source produced a
// slash command, so the completion popup can group commands by category.
pub const command_category_meta_key = 'command_category'

// The source category of a slash command, used to group commands in the
// completion popup. Only the native Zed agent annotates its commands; commands
// from external ACP agents carry no category and are grouped on their own.
pub enum CommandCategory {
	// Built-in Zed agent commands (e.g. /compact).
	native
	// Commands sourced from MCP server prompts.
	mcp
}

pub fn (category CommandCategory) as_str() string {
	return match category {
		.native { 'native' }
		.mcp { 'mcp' }
	}
}

pub fn command_category_from_str(value string) ?CommandCategory {
	return match value {
		'native' { CommandCategory.native }
		'mcp' { CommandCategory.mcp }
		else { none }
	}
}

pub fn meta_with_command_category(category CommandCategory) Metadata {
	return singleton_metadata(command_category_meta_key, JsonValue(category.as_str()))
}

pub fn command_category_from_meta(meta ?Metadata) ?CommandCategory {
	value := meta_string(meta, command_category_meta_key) or { return none }
	return command_category_from_str(value)
}

// Key used in ACP ToolCall meta to store the session id and message indexes.
pub const subagent_session_info_meta_key = 'subagent_session_info'
pub const sandbox_authorization_meta_key = 'sandbox_authorization'

// Stable PermissionOption ids for the sandbox-escalation approval prompt.
//
// These are shared across the option construction (in the agent), the outcome
// dispatch, and the UI so the distinct grant lifetimes stay in sync. Note
// that allow_thread and allow_always both use PermissionOptionKind.allow_always;
// the id is what distinguishes them.
pub enum SandboxPermission {
	allow_once
	allow_thread
	allow_always
	deny
}

pub fn (permission SandboxPermission) as_id() string {
	return match permission {
		.allow_once { 'allow' }
		.allow_thread { 'allow_thread' }
		.allow_always { 'allow_always' }
		.deny { 'deny' }
	}
}

pub fn sandbox_permission_from_id(id string) ?SandboxPermission {
	return match id {
		'allow' { SandboxPermission.allow_once }
		'allow_thread' { SandboxPermission.allow_thread }
		'allow_always' { SandboxPermission.allow_always }
		'deny' { SandboxPermission.deny }
		else { none }
	}
}

pub struct SandboxAuthorizationDetails implements IClone {
pub mut:
	command ?string
	// Specific hosts the command requested network access to, in canonical
	// form (github.com, *.npmjs.org). Empty when no specific hosts were
	// requested (see network_all_hosts).
	network_hosts []string
	// Whether the command requested access to any host (arbitrary network
	// access). The network alias deserializes the field this replaced —
	// a plain bool meaning network access — so details persisted by older
	// builds still render the network request.
	network_all_hosts  bool
	allow_fs_write_all bool
	unsandboxed        bool
	write_paths        []GrantedWritePath
	// The agent-provided justification for requesting these permissions,
	// shown to the user (attributed to the agent) in the approval prompt.
	reason string
}

pub fn meta_with_sandbox_authorization(details &SandboxAuthorizationDetails) Metadata {
	mut object := map[string]json2.Any{}
	object['command'] = if command := details.command {
		json2.Any(command.clone())
	} else {
		json2.Any(json2.null)
	}
	object['network_hosts'] = json2.Any(details.network_hosts.map(json2.Any(it.clone())))
	object['network_all_hosts'] = json2.Any(details.network_all_hosts)
	object['allow_fs_write_all'] = json2.Any(details.allow_fs_write_all)
	object['unsandboxed'] = json2.Any(details.unsandboxed)
	mut paths := []json2.Any{}
	for path in details.write_paths {
		if resolved := path.resolved {
			paths << json2.Any({
				'requested': json2.Any(path.requested.clone())
				'resolved':  json2.Any(resolved.clone())
			})
		} else {
			paths << json2.Any(path.requested.clone())
		}
	}
	object['write_paths'] = json2.Any(paths)
	object['reason'] = json2.Any(details.reason.clone())
	return singleton_metadata(sandbox_authorization_meta_key, JsonValue(object))
}

pub fn sandbox_authorization_details_from_meta(meta ?Metadata) ?SandboxAuthorizationDetails {
	value := meta_value(meta, sandbox_authorization_meta_key) or { return none }
	if value !is map[string]json2.Any { return none }
	mut object := map[string]json2.Any{}
	for key, item in value {
		object[key.clone()] = json2.decode[json2.Any](item.json_str()) or { json2.Any(json2.null) }
	}
	if 'network_all_hosts' in object && 'network' in object { return none }
	if 'network_all_hosts' !in object {
		if network := copy_json_map_value(&object, 'network') {
			object['network_all_hosts'] = network
		}
	}
	mut paths := []GrantedWritePath{}
	if raw_paths := copy_json_map_value(&object, 'write_paths') {
		if raw_paths !is []json2.Any { return none }
		for path in raw_paths {
			if path is string {
				paths << GrantedWritePath{ requested: path.clone() }
			} else if path is map[string]json2.Any {
				paths << json2.decode[GrantedWritePath](json2.encode(path)) or { return none }
			} else {
				return none
			}
		}
	}
	object.delete('write_paths')
	mut details := json2.decode[SandboxAuthorizationDetails](object.str()) or { return none }
	details.write_paths = paths
	return details
}

pub const sandbox_fallback_authorization_meta_key = 'sandbox_fallback_authorization'

// Stable PermissionOption id for the Retry choice in the sandbox fallback
// prompt (shown when the OS sandbox cannot be created on this system).
// The remaining choices reuse the SandboxPermission ids.
pub const sandbox_fallback_retry_option_id = 'retry'

// Details shown when the OS sandbox could not be created for a command and
// the user is asked whether to run it without a sandbox. Distinct from
// SandboxAuthorizationDetails (a model-requested escalation): here the
// sandbox itself failed, so the prompt explains why and offers a retry.
pub struct SandboxFallbackAuthorizationDetails implements IClone {
pub mut:
	command ?string
	// Human-readable reason the OS sandbox could not be created (for example,
	// bwrap not found on PATH), shown to the user so they can decide
	// whether to run the command without a sandbox.
	reason string
	// Slug of the sandboxing docs section that best explains how to fix this
	// failure (see SandboxCreationError.docs_section), rendered as a
	// Learn more link. none when the cause is unknown.
	docs_section ?string
}

pub fn meta_with_sandbox_fallback_authorization(details &SandboxFallbackAuthorizationDetails) Metadata {
	value := json2.decode[json2.Any](json2.encode(details)) or { json2.Any(json2.null) }
	return singleton_metadata(sandbox_fallback_authorization_meta_key, JsonValue(value))
}

pub fn sandbox_fallback_authorization_details_from_meta(meta ?Metadata) ?SandboxFallbackAuthorizationDetails {
	value := meta_value(meta, sandbox_fallback_authorization_meta_key) or { return none }
	return json2.decode[SandboxFallbackAuthorizationDetails](value.json_str()) or { return none }
}

// Meta key recording why the OS sandbox was not applied to a terminal tool
// call, even though sandboxing was active for the thread. The value is a
// serialized SandboxNotAppliedReason. Surfaced as a warning in the UI and
// used to explain the situation to both the user and the agent.
pub const sandbox_not_applied_meta_key = 'sandbox_not_applied'

pub fn meta_with_sandbox_not_applied(reason &SandboxNotAppliedReason) Metadata {
	return singleton_metadata(sandbox_not_applied_meta_key, json_value_clone(&reason.value))
}

pub fn sandbox_not_applied_from_meta(meta ?Metadata) ?SandboxNotAppliedReason {
	value := meta_value(meta, sandbox_not_applied_meta_key) or { return none }
	return SandboxNotAppliedReason{ value: value }
}

pub struct SubagentSessionInfo implements IClone {
pub mut:
	// The session id of the subagent session that was spawned.
	session_id string @[required]
	// The index of the message of the start of the turn run by this tool call.
	message_start_index int @[required]
	// The index of the output of the message that the subagent has returned.
	message_end_index ?int
}

// Helper to extract subagent session id from ACP meta.
pub fn subagent_session_info_from_meta(meta ?Metadata) ?SubagentSessionInfo {
	value := meta_value(meta, subagent_session_info_meta_key) or { return none }
	result := json2.decode[SubagentSessionInfo](value.json_str()) or { return none }
	if result.message_start_index < 0 { return none }
	if end_index := result.message_end_index {
		if end_index < 0 { return none }
	}
	return result
}

pub struct UserMessage implements IClone {
pub mut:
	identity      MessageIdentity
	meta          ?Metadata
	client_id     ?string
	is_optimistic bool
	content       MessageContent
	indented      bool
}

pub enum MessageIdentityKind {
	// Legacy IDs delimit adjacent chunks; they do not identify a global upsert target.
	legacy
	// Identifies an upsert target within its message kind, retaining its transcript position.
	keyed
}

pub struct MessageIdentity implements IClone {
pub mut:
	kind MessageIdentityKind
	id   ?string
}

pub enum MessageKind {
	user
	assistant
	thought
	session
}

pub fn (message &UserMessage) to_markdown(cx &App) string {
	return '## User\n\n${message.content.to_markdown(cx)}\n\n'
}

// A message between this session and another, such as a parent and its subagent.
// The session that sent it is the outgoing view; the session that received it
// is the incoming view. Either participant may be unknown.
pub struct SessionMessage implements IClone {
pub mut:
	identity             MessageIdentity
	sender_session_id    ?string
	recipient_session_id ?string
	// On an incoming view, the ID of the outgoing view in the sender's transcript.
	sender_message_id ?string
	// On an outgoing view, the ID of the incoming view in the recipient's transcript.
	recipient_message_id ?string
	meta                 ?Metadata
	content              MessageContent
}

// Which side of a session message a transcript shows, and the other participant
// when it is known. The V result owns its copied participant identifier.
pub enum SessionMessageDirection {
	outgoing
	incoming
	unknown
}

pub struct SessionMessageSide implements IClone {
pub mut:
	kind        SessionMessageDirection = .unknown
	participant ?string
}

// The side of this message that the transcript of own_session_id shows. That
// session is always one participant, so a single known participant that is
// another session also tells the direction.
pub fn (message &SessionMessage) side(own_session_id string) SessionMessageSide {
	if sender := message.sender_session_id {
		if sender == own_session_id {
			return SessionMessageSide{ kind: .outgoing, participant: message.recipient_session_id }
		}
	}
	if recipient := message.recipient_session_id {
		if recipient == own_session_id || message.sender_session_id != none {
			return SessionMessageSide{ kind: .incoming, participant: message.sender_session_id }
		}
	}
	if message.sender_session_id != none {
		return SessionMessageSide{ kind: .incoming, participant: message.sender_session_id }
	}
	if message.recipient_session_id != none {
		return SessionMessageSide{ kind: .outgoing, participant: message.recipient_session_id }
	}
	return SessionMessageSide{}
}

pub fn (message &SessionMessage) to_markdown(cx &App) string {
	mut heading := '## Session message'
	if sender := message.sender_session_id {
		if recipient := message.recipient_session_id {
			heading = '## Message from `${sender}` to `${recipient}`'
		} else {
			heading = '## Message from `${sender}`'
		}
	} else if recipient := message.recipient_session_id {
		heading = '## Message to `${recipient}`'
	}
	return '${heading}\n\n${message.content.to_markdown(cx)}\n\n'
}

pub struct AssistantMessage implements IClone {
pub mut:
	chunks             []AssistantMessageChunk
	indented           bool
	is_subagent_output bool
}

pub fn (message &AssistantMessage) to_markdown(cx &App) string {
	mut chunks := []string{}
	for chunk in message.chunks { chunks << chunk.to_markdown(cx) }
	return '## Assistant\n\n${chunks.join('\n\n')}\n\n'
}

pub struct AssistantMessageChunk implements IClone {
pub mut:
	message_kind MessageKind = .assistant
	identity     MessageIdentity
	meta         ?Metadata
	block        MessageContent
}

pub fn assistant_message_chunk_from_str(chunk string, registry &LanguageRegistry, path_style PathStyle, mut cx App) AssistantMessageChunk {
	return AssistantMessageChunk{
		message_kind: .assistant
		identity:     MessageIdentity{ kind: .legacy }
		block:        new_message_content(chunk, registry, path_style, mut cx)
	}
}

pub fn (chunk &AssistantMessageChunk) identity_ref() &MessageIdentity { return &chunk.identity }

pub fn (chunk &AssistantMessageChunk) kind() MessageKind { return chunk.message_kind }

pub fn (chunk &AssistantMessageChunk) to_markdown(cx &App) string {
	if chunk.message_kind == .thought {
		return '<thinking>\n${chunk.block.to_markdown(cx)}\n</thinking>'
	}
	return chunk.block.to_markdown(cx)
}

pub fn can_merge_message_chunks(existing ?string, incoming ?string) bool {
	if old := existing {
		if new := incoming { return old == new }
	}
	return true
}

pub struct MessageLocation {
pub mut:
	kind        MessageKind
	entry_index int
	chunk_index int
}

// Rust fields_mut (lines 529-549) validates the record variant and chunk bounds.
// The V port returns a checked field location; callers mutate its two indexed
// fields directly, keeping their exclusive borrows within the caller's scope.
pub fn (location MessageLocation) fields_mut(mut entries []AgentThreadEntry) ?MessageLocation {
	if location.entry_index < 0 || location.entry_index >= entries.len { return none }
	match location.kind {
		.user {
			if entries[location.entry_index].kind != .user_message { return none }
		}
		.assistant, .thought {
			if entries[location.entry_index].kind != .assistant_message || location.chunk_index < 0 || location.chunk_index >= entries[location.entry_index].assistant.chunks.len {
				return none
			}
		}
		.session {
			if entries[location.entry_index].kind != .session_message { return none }
		}
	}
	return location
}

pub fn (location MessageLocation) is_streaming_target(target &StreamingTextTarget) bool {
	return location.kind in [.assistant, .thought] && location.entry_index == target.entry_index && location.chunk_index == target.chunk_index
}

pub enum AgentThreadEntryKind {
	user_message
	assistant_message
	session_message
	tool_call
	elicitation
	context_compaction
}

pub struct AgentThreadEntry implements IClone {
pub mut:
	kind           AgentThreadEntryKind
	user           UserMessage
	assistant      AssistantMessage
	session        SessionMessage
	tool_call      ToolCall
	elicitation_id string
	compaction     ContextCompaction
}

// Rust: ElicitationEntryId/Elicitation/ElicitationStatus, lines 569-589.
pub type ElicitationEntryId = string

pub enum ElicitationStatus {
	pending
	accepted
	declined
	canceled
	completed
}

pub struct Elicitation {
pub mut:
	id                 string
	request            AcpCreateElicitationRequest
	v1_string_patterns map[string]string
	status             ElicitationStatus        = .pending
	respond_tx         &ElicitationResponseSlot = &ElicitationResponseSlot{}
}

pub enum ElicitationChange {
	responded
	updated
}

pub enum ElicitationStoreEventKind {
	requested
	// The request left pending; this does not imply delivery to its response waiter.
	responded
	updated
}

pub struct ElicitationStoreEvent implements IClone {
pub mut:
	kind ElicitationStoreEventKind
	id   string
}

pub struct ElicitationStore {
pub mut:
	entries []Elicitation
}

pub fn (store &ElicitationStore) elicitations() &[]Elicitation { return &store.entries }

fn validate_elicitation_request(request &AcpCreateElicitationRequest) ! {
	match request.mode {
		.form { validate_form_schema(&request.requested_schema)! }
		.url {
			url := urllib.parse(request.url) or { return error_with_code('invalid elicitation URL', -32602) }
			if url.scheme !in ['http', 'https'] || url.hostname().len == 0 {
				return error_with_code('elicitation URL must use HTTP or HTTPS and include a host', -32602)
			}
		}
		.unknown { return error_with_code('unsupported elicitation mode', -32602) }
	}
}

fn (mut store ElicitationStore) insert_pending_elicitation(request ElicitationRequest) (string, &ElicitationResponseSlot) {
	slot := &ElicitationResponseSlot{}
	id := new_elicitation_entry_id()
	store.entries << Elicitation{
		id:                 id.clone()
		request:            request.request
		v1_string_patterns: request.v1_string_patterns
		status:             .pending
		respond_tx:         slot
	}
	return id, slot
}

fn elicitation_response_task(response_rx &ElicitationResponseSlot, _ &App) ElicitationResponseTask {
	return ElicitationResponseTask{ slot: response_rx }
}

fn emit_elicitation_change(id string, change ElicitationChange, mut cx App) {
	cx.emit_elicitation(ElicitationStoreEvent{ kind: .updated, id: id.clone() })
	if change == .responded {
		cx.emit_elicitation(ElicitationStoreEvent{ kind: .responded, id: id })
	}
}

fn respond_to_elicitation_entry(mut elicitation Elicitation, response AcpCreateElicitationResponse) bool {
	if elicitation.status != .pending { return false }
	elicitation.status = elicitation_status_for_response(&response)
	if elicitation.respond_tx.closed {
		eprintln('Elicitation waiter closed before its response was delivered')
	} else {
		elicitation.respond_tx.response = response
	}
	elicitation.respond_tx.sender_closed = true
	return true
}

fn complete_url_elicitation_entry(mut elicitation Elicitation) bool {
	previous_status := elicitation.status
	elicitation.status = .completed
	if previous_status == .accepted { return true }
	elicitation.status = previous_status
	return false
}

fn cancel_elicitation_entry(mut elicitation Elicitation) ?ElicitationChange {
	previous_status := elicitation.status
	elicitation.status = .canceled
	if previous_status == .pending {
		if elicitation.respond_tx.closed {
			eprintln('Elicitation waiter closed before cancellation was delivered')
		} else {
			elicitation.respond_tx.response = AcpCreateElicitationResponse{ action: .cancel }
		}
		elicitation.respond_tx.sender_closed = true
		return ElicitationChange.responded
	}
	if previous_status == .accepted && elicitation.request.mode == .url {
		return ElicitationChange.updated
	}
	elicitation.status = previous_status
	return none
}

fn (mut store ElicitationStore) respond_to_elicitation_by_id(id string, response AcpCreateElicitationResponse) bool {
	index := store.elicitation_index(id) or { return false }
	return respond_to_elicitation_entry(mut store.entries[index], response)
}

fn (mut store ElicitationStore) complete_url_elicitation_by_id(id string) bool {
	index := store.elicitation_index(id) or { return false }
	return complete_url_elicitation_entry(mut store.entries[index])
}

fn (mut store ElicitationStore) cancel_elicitation_by_id(id string) ?ElicitationChange {
	index := store.elicitation_index(id) or { return none }
	return cancel_elicitation_entry(mut store.entries[index])
}

pub fn (mut store ElicitationStore) request_elicitation(request ElicitationRequest, mut cx App) !ElicitationResponseTask {
	_, task := store.request_elicitation_with_id(request, mut cx)!
	return task
}

pub fn (mut store ElicitationStore) request_elicitation_with_id(request ElicitationRequest, mut cx App) !(string, ElicitationResponseTask) {
	validate_elicitation_request(&request.request)!
	id, response_rx := store.insert_pending_elicitation(request)
	cx.emit_elicitation(ElicitationStoreEvent{ kind: .requested, id: id.clone() })
	cx.notify()
	task := elicitation_response_task(response_rx, cx)
	return id, task
}

pub fn (mut store ElicitationStore) respond_to_elicitation(id string, response AcpCreateElicitationResponse, mut cx App) {
	if !store.respond_to_elicitation_by_id(id.clone(), response) { return }
	emit_elicitation_change(id, .responded, mut cx)
	cx.notify()
}

pub fn (mut store ElicitationStore) complete_url_elicitation(elicitation_id string, mut cx App) {
	entry_id := store.entry_id_for_url_elicitation(elicitation_id) or { return }
	if !store.complete_url_elicitation_by_id(entry_id.clone()) { return }
	cx.emit_elicitation(ElicitationStoreEvent{ kind: .updated, id: entry_id })
	cx.notify()
}

pub fn (mut store ElicitationStore) cancel_elicitation(id string, mut cx App) {
	change := store.cancel_elicitation_by_id(id.clone()) or { return }
	emit_elicitation_change(id, change, mut cx)
	cx.notify()
}

pub fn (mut store ElicitationStore) cancel_all(mut cx App) {
	changes := store.cancel_pending(fn (_ &Elicitation) bool { return true })
	for change in changes { emit_elicitation_change(change.id.clone(), change.change, mut cx) }
	cx.notify()
}

pub fn (mut store ElicitationStore) clear(mut cx App) {
	changes := store.cancel_pending(fn (_ &Elicitation) bool { return true })
	store.entries.clear()
	for change in changes { emit_elicitation_change(change.id.clone(), change.change, mut cx) }
	cx.notify()
}

pub fn (mut store ElicitationStore) clear_resolved(mut cx App) []string {
	mut cleared_ids := []string{}
	for index := store.entries.len - 1; index >= 0; index-- {
		entry := &store.entries[index]
		keep := entry.status == .pending || (entry.status == .accepted && entry.request.mode == .url)
		if !keep {
			cleared_ids.prepend(entry.id.clone())
			store.entries.delete(index)
		}
	}
	if cleared_ids.len != 0 {
		for id in cleared_ids {
			cx.emit_elicitation(ElicitationStoreEvent{ kind: .updated, id: id.clone() })
		}
		cx.notify()
	}
	return cleared_ids
}

pub fn (mut store ElicitationStore) cancel_request(request_id string, mut cx App) {
	store.cancel_request_entries(request_id, true, mut cx)
}

pub fn (mut store ElicitationStore) finish_request(request_id string, mut cx App) {
	store.cancel_request_entries(request_id, false, mut cx)
}

fn (mut store ElicitationStore) cancel_request_entries(request_id string, include_accepted_urls bool, mut cx App) {
	changes := store.cancel_pending(fn [request_id, include_accepted_urls] (entry &Elicitation) bool {
		return entry.request.scope == .request && entry.request.request_id == request_id
			&& (include_accepted_urls || entry.status == .pending)
	})
	for change in changes { emit_elicitation_change(change.id.clone(), change.change, mut cx) }
	cx.notify()
}

pub fn (store &ElicitationStore) elicitation(id string) ?(int, &Elicitation) {
	index := store.elicitation_index(id) or { return none }
	return index, &store.entries[index]
}

fn (store &ElicitationStore) elicitation_index(id string) ?int {
	for index := store.entries.len - 1; index >= 0; index-- {
		if store.entries[index].id == id { return index }
	}
	return none
}

fn (store &ElicitationStore) entry_id_for_url_elicitation(elicitation_id string) ?string {
	for index := store.entries.len - 1; index >= 0; index-- {
		entry := &store.entries[index]
		if entry.request.mode == .url && entry.request.elicitation_id == elicitation_id {
			return entry.id.clone()
		}
	}
	return none
}

fn (mut store ElicitationStore) elicitation_mut(id string) ?(int, &Elicitation) {
	index := store.elicitation_index(id) or { return none }
	return index, &store.entries[index]
}

struct ElicitationChangeRecord implements IClone {
	id     string
	change ElicitationChange
}

fn (mut store ElicitationStore) cancel_pending(should_cancel fn (&Elicitation) bool) []ElicitationChangeRecord {
	mut changes := []ElicitationChangeRecord{}
	for mut entry in store.entries {
		if should_cancel(&entry) {
			if change := cancel_elicitation_entry(mut entry) {
				changes << ElicitationChangeRecord{ id: entry.id.clone(), change: change }
			}
		}
	}
	return changes
}

// Rust: ContextCompactionId/Status, lines 933-957.
pub type ContextCompactionId = string

pub enum ContextCompactionStatusKind {
	in_progress
	completed
	failed
	canceled
	other
}

pub struct ContextCompactionStatus implements IClone {
pub mut:
	kind  ContextCompactionStatusKind
	other string
}

pub fn context_compaction_status_from_acp(status AcpCompactionStatus) ContextCompactionStatus {
	return match status.kind {
		.in_progress { ContextCompactionStatus{ kind: .in_progress } }
		.completed { ContextCompactionStatus{ kind: .completed } }
		.failed { ContextCompactionStatus{ kind: .failed } }
		.cancelled { ContextCompactionStatus{ kind: .canceled } }
		.other { ContextCompactionStatus{ kind: .other, other: status.other } }
		.unknown { ContextCompactionStatus{ kind: .other, other: 'unknown' } }
	}
}

// A point in the thread where the conversation history was compacted to free
// up room in the model's context window. The summary can be expanded to inspect
// what the model retained.
pub struct ContextCompaction implements IClone {
pub mut:
	id      string
	status  ContextCompactionStatus
	error   ?&Markdown
	summary MessageContent
	meta    ?Metadata
}

pub fn (compaction &ContextCompaction) is_in_progress() bool {
	return compaction.status.kind == .in_progress
}

pub fn (mut compaction ContextCompaction) apply_update(update AcpCompactionUpdate, metadata MetadataUpdate, registry &LanguageRegistry, mut cx App) {
	match update.status.state {
		.undefined {}
		.null { compaction.status = ContextCompactionStatus{ kind: .in_progress } }
		.value { compaction.status = context_compaction_status_from_acp(update.status.value) }
	}
	match update.summary.state {
		.undefined {}
		.null { compaction.summary = MessageContent{} }
		.value {
			compaction.summary = MessageContent{}
			for block in update.summary.value { compaction.append_summary(block, registry, mut cx) }
		}
	}
	match update.error.state {
		.undefined {}
		.null { compaction.error = none }
		.value {
			if mut markdown := compaction.error {
				markdown.reset(update.error.value, mut cx)
			} else {
				compaction.error = new_text_markdown(update.error.value, mut cx)
			}
		}
	}
	metadata.apply(mut compaction.meta)
}

pub fn (mut compaction ContextCompaction) append_summary(content AcpContentBlock, registry &LanguageRegistry, mut cx App) {
	compaction.summary.append_compaction_summary(content, registry, mut cx)
}

pub struct ContextCompactionUpdate implements IClone {
pub mut:
	id            string
	summary_delta string
	status        ?ContextCompactionStatus
}

// Rust: AgentThreadEntry methods, lines 1029-1141.
pub fn (entry &AgentThreadEntry) is_indented() bool {
	return match entry.kind {
		.user_message { entry.user.indented }
		.assistant_message { entry.assistant.indented }
		else { false }
	}
}

pub fn (entry &AgentThreadEntry) has_pending_markdown_render(cx &App) bool {
	match entry.kind {
		.user_message {
			for markdown in entry.user.content.markdowns() {
				if markdown.parse_pending_flag { return true }
			}
		}
		.assistant_message {
			for chunk in entry.assistant.chunks {
				for markdown in chunk.block.markdowns() {
					if markdown.parse_pending_flag { return true }
				}
			}
		}
		.session_message {
			for markdown in entry.session.content.markdowns() {
				if markdown.parse_pending_flag { return true }
			}
		}
		.tool_call {
			if entry.tool_call.label.parse_pending_flag { return true }
			if markdown := entry.tool_call.raw_input_markdown {
				if markdown.parse_pending_flag { return true }
			}
			for content in entry.tool_call.content() {
				if markdown := content.markdown() {
					if markdown.parse_pending_flag { return true }
				}
			}
		}
		.context_compaction {
			if markdown := entry.compaction.error {
				if markdown.parse_pending_flag { return true }
			}
			for markdown in entry.compaction.summary.markdowns() {
				if markdown.parse_pending_flag { return true }
			}
		}
		.elicitation {}
	}
	return false
}

pub fn (entry &AgentThreadEntry) to_markdown(cx &App) string {
	match entry.kind {
		.user_message { return entry.user.to_markdown(cx) }
		.assistant_message { return entry.assistant.to_markdown(cx) }
		.session_message { return entry.session.to_markdown(cx) }
		.tool_call { return entry.tool_call.to_markdown(cx) }
		.elicitation { return '## Input Requested\n\n' }
		.context_compaction {
			status := match entry.compaction.status.kind {
				.in_progress { 'In Progress' }
				.completed { 'Completed' }
				.failed { 'Failed' }
				.canceled { 'Canceled' }
				.other { entry.compaction.status.other.clone() }
			}
			mut markdown := '## Context Compaction (${escape_tool_markdown(status)})\n\n'
			for block in entry.compaction.summary.blocks() {
				markdown += block.to_markdown(cx) + '\n\n'
			}
			if error_markdown := entry.compaction.error {
				markdown += '**Error:** ' + escape_tool_markdown(error_markdown.source()) + '\n\n'
			}
			return markdown
		}
	}
}

pub fn (entry &AgentThreadEntry) user_message() ?&UserMessage {
	if entry.kind == .user_message { return &entry.user }
	return none
}

pub fn (entry &AgentThreadEntry) diffs() []&Diff {
	if entry.kind == .tool_call { return entry.tool_call.diffs() }
	return []&Diff{}
}

pub fn (entry &AgentThreadEntry) terminals() []&Terminal {
	if entry.kind == .tool_call { return entry.tool_call.terminals() }
	return []&Terminal{}
}

pub fn (entry &AgentThreadEntry) location(index int) ?(ToolCallLocation, ?AgentLocation) {
	if entry.kind != .tool_call || index < 0 || index >= entry.tool_call.locations.len {
		return none
	}
	mut resolved := ?AgentLocation(none)
	if index < entry.tool_call.resolved_locations.len {
		resolved = entry.tool_call.resolved_locations[index]
	}
	return entry.tool_call.locations[index].clone(), resolved
}

// Native tools can supply relative paths, unlike v2 protocol locations.
// Keep the raw path here; resolved editor locations are a separate projection.
pub struct ToolCallLocation implements IClone {
pub mut:
	path string
	line ?u32
	meta ?Metadata
}

pub fn (location &ToolCallLocation) equals(other &ToolCallLocation) bool {
	// Path equality compares components, hiding changes to the raw spelling.
	left := if value := location.meta { ?Metadata(value.clone()) } else { ?Metadata(none) }
	right := if value := other.meta { ?Metadata(value.clone()) } else { ?Metadata(none) }
	return location.path == other.path && location.line == other.line && metadata_equal(left, right, false)
}

pub fn tool_call_location_from_v1(location AcpV1ToolCallLocation) ToolCallLocation {
	return ToolCallLocation{ path: location.path, line: location.line, meta: location.meta }
}

pub fn tool_call_location_from_v2(location AcpV2ToolCallLocation) ToolCallLocation {
	return ToolCallLocation{ path: location.path, line: location.line, meta: location.meta }
}
