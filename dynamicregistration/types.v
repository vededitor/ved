// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project/src/lsp_store/dynamic_registration.rs.
module dynamicregistration

import sync.arc

// Protocol records stand in for the missing lsp crate. The required Host
// supplies serde-compatible decoding and glob validation. Capability payloads
// must be normalized to the corresponding LSP option type for equality.
pub struct RawOptions implements IClone {
pub:
	json string
}

pub struct DocumentFilter implements IClone {
pub:
	language ?string
	scheme   ?string
	pattern  ?string
}

pub struct DocumentSelector implements IClone {
pub:
	filters []DocumentFilter
}

pub struct CompiledDocumentSelector implements IClone {
pub:
	selector DocumentSelector
}

pub struct SaveOptions {
pub:
	include_text ?bool
}

pub type TextDocumentSyncSaveOptions = SaveOptions | bool

pub struct TextDocumentSyncOptions implements IClone {
pub mut:
	open_close           ?bool
	change               ?int
	will_save            ?bool
	will_save_wait_until ?bool
	save                 ?TextDocumentSyncSaveOptions
}

pub type TextDocumentSyncCapability = TextDocumentSyncOptions | int

pub struct Capability implements IClone {
pub:
	// Canonical, type-normalized JSON retains every LSP option field.
	value                 string
	workspace_diagnostics bool
	did_rename            ?RawOptions
	will_rename           ?RawOptions
}

pub struct ServerCapabilities implements IClone {
pub mut:
	values             map[string]Capability
	text_document_sync ?TextDocumentSyncCapability
}

pub struct RegistrationSource implements IClone, Drop {
pub:
	is_static bool
	id        string
}

@[markused]
pub fn (mut source RegistrationSource) drop() { drop_owned(source.id) }

pub fn (source &'a RegistrationSource) registration_id['a]() ?&'a string {
	if source.is_static { return none }
	return &source.id
}

pub struct CapabilityRegistration implements IClone {
pub:
	source RegistrationSource
pub mut:
	options Capability
}

pub struct CapabilityRegistrationChange {
pub:
	active_capability_changed          bool
	text_document_registration_changed bool
	registration_changed               bool
}

pub fn (change CapabilityRegistrationChange) applicability_may_have_changed() bool {
	return change.active_capability_changed || change.text_document_registration_changed
}

pub fn (change CapabilityRegistrationChange) ordered_capability_may_have_changed() bool {
	return change.active_capability_changed || change.registration_changed
}

pub struct DynamicTextDocumentRegistration implements IClone {
pub:
	document_selector   ?CompiledDocumentSelector
	server_capabilities ServerCapabilities
}

pub struct TextDocumentEntry implements IClone {
pub:
	id string
pub mut:
	registration DynamicTextDocumentRegistration
}

// A vector preserves IndexMap insertion order, including duplicate-ID updates
// in place. Linear method lookup replaces the missing ordered-map crate.
pub struct TextDocumentRegistrations {
pub:
	method string
pub mut:
	entries []TextDocumentEntry
}

pub struct CapabilityRegistrations {
pub:
	method string
pub mut:
	entries []CapabilityRegistration
}

pub struct DynamicRegistrations {
pub mut:
	did_change_watched_files []string
	text_documents           []TextDocumentRegistrations
	workspace                []CapabilityRegistrations
}

pub struct RenamePathsWatchedForServer implements IClone {
pub:
	did_rename_patterns  []string
	will_rename_patterns []string
}

// Arc retains a native language server for pending work. The external
// integration supplies the actual release operation for its native resource.
pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct ServerHandle implements IClone, Drop {
	owner arc.Arc[NativeLease] @[required]
}

pub fn server_handle(id u64, release fn (u64)) ServerHandle {
	return ServerHandle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (handle &ServerHandle) clone() ServerHandle {
	return ServerHandle{ owner: handle.owner.clone() }
}

@[markused]
pub fn (mut handle ServerHandle) drop() { handle.owner.drop() }

pub fn (handle &ServerHandle) id() u64 { return handle.owner.get().id }

pub fn (handle &'a ServerHandle) native['a]() &'a NativeLease { return handle.owner.get() }

pub struct DiagnosticTask implements Drop {
pub:
	id              u64
	server          ServerHandle @[required]
	registration_id string
	capability      Capability
	cancel          fn (u64) @[required]
}

@[markused]
fn (mut task DiagnosticTask) drop() {
	task.cancel(task.id)
	// Rust Drop also releases fields. V's explicit destructor owns this cleanup.
	task.server.drop()
	drop_owned(task.registration_id)
	drop_owned(task.capability)
}

pub struct BufferHandle {
pub:
	id                int
	opened_in_servers []int
	owner             ServerHandle @[required]
}

pub enum ServerState {
	absent
	starting
	running
}

pub struct LanguageServer {
pub:
	id     int
	handle ServerHandle @[required]
pub mut:
	state                               ServerState = .running
	capabilities                        ServerCapabilities
	initial_capabilities                ServerCapabilities
	dynamic                             DynamicRegistrations
	rename_watcher                      ?RenamePathsWatchedForServer
	workspace_diagnostics_refresh_tasks map[string]DiagnosticTask
}

pub struct LspStore {
pub:
	local bool = true
pub mut:
	servers []LanguageServer
}

pub fn language_server(id int, handle ServerHandle, initial ServerCapabilities) LanguageServer {
	return LanguageServer{ id: id, handle: handle, capabilities: initial.clone(), initial_capabilities: initial }
}

pub struct Registration {
pub:
	id               string
	method           string
	register_options ?RawOptions
}

pub struct RegistrationParams {
pub:
	registrations []Registration
}

pub struct Unregistration implements IClone {
pub:
	id     string
	method string
}

pub struct UnregistrationParams {
pub:
	// Keep the protocol's historical misspelling.
	unregisterations []Unregistration
}

pub enum RefreshKind {
	inlay_hints
	document_symbols
	document_highlights
	code_lens
	document_colors
	folding_ranges
	document_links
	semantic_tokens
}

// Required typed placeholders for missing external modules. Implementations
// must propagate decoding errors, retain native handles, and call the named
// service. Registration bookkeeping and every refresh decision stay here.
pub interface Host {
	decode_capability(method &string, options &RawOptions) !Capability
	decode_document_selector(options &RawOptions) !SelectorResult
	compile_document_selector(selector DocumentSelector) !CompiledDocumentSelector
	decode_sync_kind(options &RawOptions) !SyncKindResult
	decode_include_text(options &RawOptions) !IncludeTextResult
	notify_server_capabilities_updated(server_id int, capabilities &ServerCapabilities)
	warn(message &string)
	on_lsp_did_change_watched_files(server_id int, registration_id &string, capabilities Capability)
	on_lsp_unregister_did_change_watched_files(server_id int, registration_id &string)
	with_rename_patterns(options &Capability) RenamePathsWatchedForServer
	buffers() []BufferHandle
	completion_trigger_characters_for_buffer(server_id int, buffer &BufferHandle) []string
	set_completion_triggers(server_id int, buffer &BufferHandle, triggers []string)
	refresh(kind RefreshKind, server_id int)
	lsp_workspace_diagnostics_refresh(registration_id string, capabilities Capability, server ServerHandle) ?DiagnosticTask
	pull_document_diagnostics_for_server(server_id int) !
	clear_unregistered_diagnostics(server_id int, registration_id string) !
}

fn (store &LspStore) server_index(id int) !int {
	for index in 0 .. store.servers.len { if store.servers[index].id == id { return index } }
	return error('no server ${id} found')
}

fn (store &LspStore) require_local() ! {
	if !store.local { return error('Expected LSP Store to be local') }
}

fn (capabilities &ServerCapabilities) capability(method &string) ?Capability {
	if value := capabilities.values[*method] { return value.clone() }
	return none
}

fn (mut capabilities ServerCapabilities) set_capability(method &string, value ?Capability) {
	if option := value {
		capabilities.values[method.clone()] = option
	} else {
		capabilities.values.delete(*method)
	}
}

fn (mut registrations DynamicRegistrations) text_index(method &string, create bool) ?int {
	for index, group in registrations.text_documents { if group.method == *method { return index } }
	if !create { return none }
	registrations.text_documents << TextDocumentRegistrations{ method: method.clone() }
	return registrations.text_documents.len - 1
}

fn (mut registrations DynamicRegistrations) workspace_index(method &string, create bool) ?int {
	for index, group in registrations.workspace { if group.method == *method { return index } }
	if !create { return none }
	registrations.workspace << CapabilityRegistrations{ method: method.clone() }
	return registrations.workspace.len - 1
}

fn warn_missing(host &Host, method &string, id &string) {
	message := 'Attempted to unregister non-existent ${method} registration with ID ${id}'
	host.warn(&message)
}

fn warn_duplicate(host &Host, method &string, id &string) {
	message := 'Received a duplicate ${method} registration with ID ${id}, replacing the previous one'
	host.warn(&message)
}

// V wraps the source Result<Option<T>> without collapsing absent and error.
pub struct RegistrationChangeResult {
pub:
	change ?CapabilityRegistrationChange
}

pub struct ActiveChangeResult {
pub:
	change ?bool
}

pub struct SelectorResult {
pub:
	value ?DocumentSelector
}

pub struct SyncKindResult {
pub:
	value ?int
}

pub struct IncludeTextResult {
pub:
	value ?bool
}
