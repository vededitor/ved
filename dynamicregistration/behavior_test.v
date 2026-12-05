// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module dynamicregistration

__global (
	dynamic_events   []string
	dynamic_releases int
	dynamic_cancels  int
)

fn record(value string) { dynamic_events << value }

fn release_test_native(id u64) {
	dynamic_releases++
	record('release:${id}')
}

fn cancel_test_task(id u64) {
	dynamic_cancels++
	record('cancel:${id}')
}

// Deterministic external-service mock. Protocol decoding, native entities and
// UI refresh operations are outside this source file's integration boundary.
struct TestHost {
	no_task    bool
	fail_clear bool
}

fn (host &TestHost) decode_capability(method &string, options &RawOptions) !Capability {
	if options.json == 'bad' { return error('invalid capability') }
	mut did := ?RawOptions(none)
	mut will := ?RawOptions(none)
	if options.json == 'did' { did = RawOptions{ json: '**/*.v' } }
	if options.json == 'will' { will = RawOptions{ json: '**/*.rs' } }
	return Capability{ value: options.json.clone(), workspace_diagnostics: options.json == 'workspace', did_rename: did, will_rename: will }
}

fn (host &TestHost) decode_document_selector(options &RawOptions) !SelectorResult {
	if options.json == 'bad-selector' { return error('invalid selector') }
	return SelectorResult{}
}

fn (host &TestHost) compile_document_selector(selector DocumentSelector) !CompiledDocumentSelector {
	for filter in selector.filters {
		if pattern := filter.pattern {
			if pattern == '[' { return error('invalid glob') }
		}
	}
	return CompiledDocumentSelector{ selector: selector }
}

fn (host &TestHost) decode_sync_kind(options &RawOptions) !SyncKindResult {
	if options.json == 'bad-kind' { return error('invalid syncKind') }
	return if options.json == 'change2' { SyncKindResult{ value: 2 } } else { SyncKindResult{} }
}

fn (host &TestHost) decode_include_text(options &RawOptions) !IncludeTextResult {
	if options.json == 'bad-bool' { return error('invalid includeText') }
	return if options.json == 'include' {
		IncludeTextResult{ value: true }
	} else {
		IncludeTextResult{}
	}
}

fn (host &TestHost) notify_server_capabilities_updated(server_id int, capabilities &ServerCapabilities) {
	record('notify:${server_id}')
}

fn (host &TestHost) warn(message &string) { record('warning:${message}') }

fn (host &TestHost) on_lsp_did_change_watched_files(server_id int, registration_id &string, capabilities Capability) {
	record('watch:${registration_id}:${capabilities.value}')
}

fn (host &TestHost) on_lsp_unregister_did_change_watched_files(server_id int, registration_id &string) {
	record('unwatch:${registration_id}')
}

fn (host &TestHost) with_rename_patterns(options &Capability) RenamePathsWatchedForServer {
	mut did := []string{}
	mut will := []string{}
	if raw := options.did_rename { did << raw.json.clone() }
	if raw := options.will_rename { will << raw.json.clone() }
	return RenamePathsWatchedForServer{ did_rename_patterns: did, will_rename_patterns: will }
}

fn (host &TestHost) buffers() []BufferHandle {
	return [
		BufferHandle{ id: 10, opened_in_servers: [1], owner: server_handle(10, release_test_native) },
		BufferHandle{ id: 20, opened_in_servers: [2], owner: server_handle(20, release_test_native) },
	]
}

fn (host &TestHost) completion_trigger_characters_for_buffer(server_id int, buffer &BufferHandle) []string {
	return ['.', ':']
}

fn (host &TestHost) set_completion_triggers(server_id int, buffer &BufferHandle, triggers []string) {
	record('completion:${buffer.id}:${triggers.join('')}')
}

fn (host &TestHost) refresh(kind RefreshKind, server_id int) {
	record('refresh:${kind}:${server_id}')
}

fn (host &TestHost) lsp_workspace_diagnostics_refresh(registration_id string, capabilities Capability, server ServerHandle) ?DiagnosticTask {
	if host.no_task { return none }
	return DiagnosticTask{ id: 99, registration_id: registration_id, capability: capabilities, server: server, cancel: cancel_test_task }
}

fn (host &TestHost) pull_document_diagnostics_for_server(server_id int) ! {
	record('pull:${server_id}')
	return error('ignored pull failure')
}

fn (host &TestHost) clear_unregistered_diagnostics(server_id int, registration_id string) ! {
	record('clear:${registration_id}')
	if host.fail_clear { return error('clear failed') }
}

fn new_store() LspStore {
	return LspStore{ servers: [language_server(1, server_handle(1, release_test_native), ServerCapabilities{})] }
}

fn options(value string) RawOptions { return RawOptions{ json: value } }

fn request(id string, method string, value ?string) Registration {
	mut raw := ?RawOptions(none)
	if text := value { raw = options(text) }
	return Registration{ id: id, method: method, register_options: raw }
}

fn active(store &LspStore, method string) string {
	value := store.servers[0].capabilities.capability(&method) or { return 'absent' }
	return value.value
}

fn send(mut store LspStore, host &Host, id string, method string, value ?string) ! {
	store.register_server_capabilities(1, RegistrationParams{ registrations: [request(id, method, value)] }, host)!
}

fn remove(mut store LspStore, host &Host, id string, method string) ! {
	params := UnregistrationParams{ unregisterations: [Unregistration{ id: id, method: method }] }
	store.unregister_server_capabilities(1, &params, host)!
}

fn events(prefix string) int {
	mut count := 0
	for event in dynamic_events { if event.starts_with(prefix) { count++ } }
	return count
}

fn test_workspace_stack_and_duplicate_order() {
	dynamic_events = []string{}
	host := Host(TestHost{})
	method := 'workspace/symbol'
	mut store := new_store()
	store.servers[0].capabilities.values[method.clone()] = Capability{ value: 'static' }
	assert store.register_dynamic_capability(1, &method, 'a', Capability{ value: 'A' }, &host)!
	assert store.register_dynamic_capability(1, &method, 'b', Capability{ value: 'B' }, &host)!
	assert !store.register_dynamic_capability(1, &method, 'a', Capability{ value: 'A2' }, &host)!
	assert active(&store, method.clone()) == 'B'
	store.unregister_dynamic_capability(1, &Unregistration{ id: 'b', method: method.clone() }, &host)!
	assert active(&store, method.clone()) == 'A2'
	change := store.unregister_dynamic_capability(1, &Unregistration{ id: 'a', method: method.clone() }, &host)!
	assert change.change == ?bool(true)
	assert active(&store, method.clone()) == 'static'
	assert events('notify:') == 4
}

fn test_equal_values_and_missing_unregistrations() {
	dynamic_events = []string{}
	host := Host(TestHost{})
	mut store := new_store()
	method := 'workspace/symbol'
	store.register_dynamic_capability(1, &method, 'a', Capability{ value: 'same' }, &host)!
	assert !store.register_dynamic_capability(1, &method, 'b', Capability{ value: 'same' }, &host)!
	change := store.unregister_dynamic_capability(1, &Unregistration{ id: 'b', method: method.clone() }, &host)!
	assert change.change == ?bool(false)
	assert events('notify:') == 1
	missing := store.unregister_dynamic_capability(1, &Unregistration{ id: 'none', method: method.clone() }, &host)!
	assert missing.change == none
	missing_text := store.unregister_dynamic_text_document_capability(1, &Unregistration{ id: 'none', method: 'textDocument/hover' }, &host)!
	assert missing_text.change == none
	assert events('warning:') == 2
}

fn test_document_dedup_notifies_guests_without_refreshing_value_caches() {
	dynamic_events = []string{}
	host := Host(TestHost{})
	mut store := new_store()
	method := 'textDocument/hover'
	first := store.register_dynamic_text_document_capability(1, &method, 'a', Capability{ value: 'same' }, none, &host)!
	assert first.applicability_may_have_changed()
	second := store.register_dynamic_text_document_capability(1, &method, 'b', Capability{ value: 'same' }, none, &host)!
	assert !second.applicability_may_have_changed() && second.registration_changed
	assert events('notify:') == 2
	third := store.register_dynamic_text_document_capability(1, &method, 'b', Capability{ value: 'same' }, none, &host)!
	assert !third.registration_changed
	assert events('notify:') == 2
}

fn test_document_replacements_compare_sets_and_restore_initial_options() {
	host := Host(TestHost{})
	mut store := new_store()
	method := 'textDocument/inlayHint'
	store.servers[0].initial_capabilities.values[method.clone()] = Capability{ value: 'static' }
	store.register_dynamic_text_document_capability(1, &method, 'a', Capability{ value: 'x' }, none, &host)!
	store.register_dynamic_text_document_capability(1, &method, 'b', Capability{ value: 'x' }, none, &host)!
	store.register_dynamic_text_document_capability(1, &method, 'c', Capability{ value: 'y' }, none, &host)!
	change := store.register_dynamic_text_document_capability(1, &method, 'a', Capability{ value: 'y' }, none, &host)!
	assert change.registration_changed && !change.applicability_may_have_changed()
	assert active(&store, method.clone()) == 'y'
	assert store.servers[0].dynamic.text_documents[0].entries[0].id == 'a'
	removed := store.unregister_dynamic_text_document_capability(1, &Unregistration{ id: 'a', method: method.clone() }, &host)!
	assert !(removed.change or { panic('missing') }).applicability_may_have_changed()
	remove(mut store, &host, 'b', method.clone())!
	remove(mut store, &host, 'c', method.clone())!
	assert active(&store, method.clone()) == 'static'
}

fn test_selectors_affect_applicability_and_invalid_globs_are_atomic() {
	host := Host(TestHost{})
	mut store := new_store()
	method := 'textDocument/hover'
	store.register_dynamic_text_document_capability(1, &method, 'a', Capability{ value: 'x' }, none, &host)!
	selector := DocumentSelector{ filters: [DocumentFilter{ language: 'v' }] }
	change := store.register_dynamic_text_document_capability(1, &method, 'b', Capability{ value: 'x' }, selector, &host)!
	assert change.text_document_registration_changed && !change.active_capability_changed
	bad := DocumentSelector{ filters: [DocumentFilter{ pattern: '[' }] }
	store.register_dynamic_text_document_capability(1, &method, 'bad', Capability{ value: 'x' }, bad, &host) or {
		assert err.msg() == 'invalid glob'
		assert store.servers[0].dynamic.text_documents[0].entries.len == 2
		return
	}
	assert false
}

fn test_sync_merges_registrations_and_restores_independent_static_fields() {
	host := Host(TestHost{})
	mut store := new_store()
	store.servers[0].initial_capabilities.text_document_sync = TextDocumentSyncCapability(TextDocumentSyncOptions{ open_close: true, change: 1, will_save: true, save: TextDocumentSyncSaveOptions(true) })
	change := 'textDocument/didChange'
	save := 'textDocument/didSave'
	store.register_dynamic_text_document_sync(1, &change, 'change', none, TextDocumentSyncOptions{ change: 2 }, &host)!
	store.register_dynamic_text_document_sync(1, &save, 'save', none, TextDocumentSyncOptions{ save: TextDocumentSyncSaveOptions(SaveOptions{ include_text: false }) }, &host)!
	mut snapshot := store.servers[0].capabilities.clone()
	merged := take_text_document_sync_options(mut snapshot)
	assert merged.change == ?int(2) && merged.open_close == ?bool(true) && merged.will_save == ?bool(true)
	remove(mut store, &host, 'change', change.clone())!
	mut after := store.servers[0].capabilities.clone()
	restored := take_text_document_sync_options(mut after)
	assert restored.change == ?int(1) && restored.save == merged.save
	mut kind := ServerCapabilities{ text_document_sync: TextDocumentSyncCapability(2) }
	assert take_text_document_sync_options(mut kind).change == ?int(2)
	assert kind.text_document_sync == none
}

fn test_partial_invalid_batch_retains_valid_siblings_and_reports_each_error() {
	host := Host(TestHost{})
	mut store := new_store()
	params := RegistrationParams{
		registrations: [
			request('good', 'textDocument/hover', none),
			request('bad1', 'textDocument/rename', 'bad'),
			request('bad2', 'textDocument/didSave', 'bad-bool'),
			request('last', 'workspace/symbol', 'ok'),
		]
	}
	store.register_server_capabilities(1, params, &host) or {
		assert err.msg().contains('bad1') && err.msg().contains('bad2')
		assert err.msg().contains('Failed to register server capabilities:')
		assert active(&store, 'textDocument/hover') == 'true'
		assert active(&store, 'workspace/symbol') == 'ok'
		return
	}
	assert false
}

fn test_semantic_tokens_refresh_on_id_change_but_value_cache_does_not() {
	dynamic_events = []string{}
	host := Host(TestHost{})
	mut store := new_store()
	send(mut store, &host, 'a', 'textDocument/semanticTokens', 'same')!
	send(mut store, &host, 'b', 'textDocument/semanticTokens', 'same')!
	send(mut store, &host, 'b', 'textDocument/semanticTokens', 'same')!
	assert events('refresh:semantic_tokens:') == 2
	send(mut store, &host, 'a', 'textDocument/inlayHint', 'same')!
	send(mut store, &host, 'b', 'textDocument/inlayHint', 'same')!
	assert events('refresh:inlay_hints:') == 1
	remove(mut store, &host, 'a', 'textDocument/semanticTokens')!
	assert events('refresh:semantic_tokens:') == 3
}

fn test_completion_updates_only_running_server_open_buffers() {
	dynamic_events = []string{}
	host := Host(TestHost{})
	mut store := new_store()
	send(mut store, &host, 'a', 'textDocument/completion', 'completions')!
	assert events('completion:10:') == 1 && events('completion:20:') == 0
	remove(mut store, &host, 'absent', 'textDocument/completion')!
	assert events('completion:10:') == 1
	store.servers[0].state = .starting
	remove(mut store, &host, 'a', 'textDocument/completion')!
	assert events('completion:10:') == 1
}

fn test_diagnostic_task_retains_server_and_cancels_on_replace_remove() {
	dynamic_events = []string{}
	dynamic_cancels = 0
	host := Host(TestHost{})
	mut store := new_store()
	send(mut store, &host, 'a', 'textDocument/diagnostic', 'workspace')!
	assert store.servers[0].handle.owner.strong_count() == 2
	send(mut store, &host, 'a', 'textDocument/diagnostic', 'workspace')!
	assert dynamic_cancels == 1
	assert store.servers[0].handle.owner.strong_count() == 2
	remove(mut store, &host, 'a', 'textDocument/diagnostic')!
	assert dynamic_cancels == 2
	assert store.servers[0].handle.owner.strong_count() == 1
	assert events('pull:') == 2 && events('clear:a') == 1
}

fn test_clear_diagnostics_error_follows_task_cancellation() {
	host := Host(TestHost{ fail_clear: true })
	mut store := new_store()
	send(mut store, &host, 'a', 'textDocument/diagnostic', 'workspace')!
	remove(mut store, &host, 'a', 'textDocument/diagnostic') or {
		assert err.msg() == 'clear failed'
		assert store.servers[0].workspace_diagnostics_refresh_tasks.len == 0
		assert active(&store, 'textDocument/diagnostic') == 'absent'
		return
	}
	assert false
}

fn test_watched_files_and_remote_registration_rules() {
	dynamic_events = []string{}
	host := Host(TestHost{})
	mut store := new_store()
	send(mut store, &host, 'watch', 'workspace/didChangeWatchedFiles', 'files')!
	assert store.servers[0].dynamic.did_change_watched_files == ['watch']
	remove(mut store, &host, 'watch', 'workspace/didChangeWatchedFiles')!
	assert store.servers[0].dynamic.did_change_watched_files.len == 0
	mut remote := LspStore{ local: false, servers: [language_server(1, server_handle(2, release_test_native), ServerCapabilities{})] }
	send(mut remote, &host, 'ignored', 'workspace/didChangeWatchedFiles', 'bad')!
	send(mut remote, &host, 'ignored', 'workspace/didChangeConfiguration', 'bad')!
	send(mut remote, &host, 'error', 'workspace/symbol', none) or {
		assert err.msg().contains('Expected LSP Store to be local')
		return
	}
	assert false
}

fn test_rename_patterns_track_active_capability_and_clear() {
	host := Host(TestHost{})
	mut store := new_store()
	send(mut store, &host, 'a', 'workspace/fileOperations', 'did')!
	assert (store.servers[0].rename_watcher or { panic('missing') }).did_rename_patterns == ['**/*.v']
	send(mut store, &host, 'b', 'workspace/fileOperations', 'will')!
	assert (store.servers[0].rename_watcher or { panic('missing') }).will_rename_patterns == ['**/*.rs']
	remove(mut store, &host, 'b', 'workspace/fileOperations')!
	assert (store.servers[0].rename_watcher or { panic('missing') }).did_rename_patterns == ['**/*.v']
	remove(mut store, &host, 'a', 'workspace/fileOperations')!
	assert store.servers[0].rename_watcher == none
}

fn test_dispatch_all_text_capability_methods() {
	host := Host(TestHost{})
	mut store := new_store()
	for method in ['rangeFormatting', 'formatting', 'rename', 'inlayHint', 'documentSymbol',
		'codeAction', 'prepareCallHierarchy', 'definition', 'documentHighlight', 'hover',
		'documentColor', 'foldingRange', 'onTypeFormatting', 'completion', 'signatureHelp', 'codeLens',
		'documentLink', 'semanticTokens'] {
		name := 'textDocument/${method}'
		send(mut store, &host, 'a', name.clone(), 'options')!
		assert active(&store, name.clone()) == 'options'
		remove(mut store, &host, 'a', name.clone())!
		assert active(&store, name.clone()) == 'absent'
	}
	send(mut store, &host, 'ignored', 'textDocument/codeLens', none)!
	assert active(&store, 'textDocument/codeLens') == 'absent'
	send(mut store, &host, 'folder', 'workspace/didChangeWorkspaceFolders', 'bad')!
	assert active(&store, 'workspace/didChangeWorkspaceFolders').contains('"supported":true')
}

fn test_unknown_server_prevents_batch_mutation() {
	host := Host(TestHost{})
	mut store := LspStore{}
	store.register_server_capabilities(5, RegistrationParams{ registrations: [request('a', 'workspace/symbol', none)] }, &host) or {
		assert err.msg() == 'no server 5 found'
		assert store.servers.len == 0
		return
	}
	assert false
}
