// SPDX-License-Identifier: GPL-3.0-or-later
module dynamicregistration

//! Handling of `client/registerCapability` and `client/unregisterCapability` requests,
//! which let language servers toggle their capabilities at runtime.
//!
//! Multiple registrations of the same capability may coexist: the most recent one is
//! "active" and mirrored into the server's [`lsp::ServerCapabilities`], while the rest
//! (including the statically declared capability, if any) are kept to be restored when
//! the active registration is unregistered.

pub fn (mut store LspStore) register_dynamic_text_document_capability(server_id int, method &string,
	registration_id string, options Capability, document_selector ?DocumentSelector, host &Host) !CapabilityRegistrationChange {
	mut selector := ?CompiledDocumentSelector(none)
	if value := document_selector { selector = host.compile_document_selector(value)! }
	store.require_local()!
	index := store.server_index(server_id)!
	mut state := &store.servers[index]
	mut envelope := ServerCapabilities{}
	envelope.values[method.clone()] = options
	new_registration := DynamicTextDocumentRegistration{ document_selector: selector, server_capabilities: envelope }
	group := state.dynamic.text_index(method, true) or { panic('created text registration group missing') }
	mut entries := &state.dynamic.text_documents[group].entries
	mut previous := -1
	for i, entry in *entries {
		if entry.id == registration_id {
			previous = i
			break
		}
	}
	// Guests track registrations by id, so notify on any id-visible change; caches only
	// consume the (selector, options) value set, so refresh flags compare sets.
	registration_changed := previous < 0 || (*entries)[previous].registration != new_registration
	mut applicable_set_changed := false
	if previous >= 0 {
		if registration_changed {
			mut previous_value_remains := false
			mut new_value_exists := false
			for i, entry in *entries {
				if i == previous { continue }
				if entry.registration == (*entries)[previous].registration {
					previous_value_remains = true
				}
				if entry.registration == new_registration { new_value_exists = true }
			}
			applicable_set_changed = !previous_value_remains || !new_value_exists
		}
		warn_duplicate(host, method, &registration_id)
		(*entries)[previous].registration = new_registration
	} else {
		mut new_value_exists := false
		for entry in *entries {
			if entry.registration == new_registration {
				new_value_exists = true
				break
			}
		}
		applicable_set_changed = !new_value_exists
		entries << TextDocumentEntry{ id: registration_id, registration: new_registration }
	}
	new_active := (*entries)[entries.len - 1].registration.server_capabilities.capability(method)
	previous_active := state.capabilities.capability(method)
	active_changed := new_active != previous_active
	if active_changed { state.capabilities.set_capability(method, new_active) }
	if active_changed || registration_changed {
		host.notify_server_capabilities_updated(server_id, &state.capabilities)
	}
	return CapabilityRegistrationChange{
		active_capability_changed:          active_changed
		text_document_registration_changed: applicable_set_changed
		registration_changed:               registration_changed
	}
}

pub fn (mut store LspStore) unregister_dynamic_text_document_capability(server_id int,
	unregistration &Unregistration, host &Host) !RegistrationChangeResult {
	store.require_local()!
	index := store.server_index(server_id)!
	mut state := &store.servers[index]
	group := state.dynamic.text_index(&unregistration.method, false) or {
		warn_missing(host, &unregistration.method, &unregistration.id)
		return RegistrationChangeResult{}
	}
	mut entries := &state.dynamic.text_documents[group].entries
	mut removed := -1
	for i, entry in *entries {
		if entry.id == unregistration.id {
			removed = i
			break
		}
	}
	if removed < 0 {
		warn_missing(host, &unregistration.method, &unregistration.id)
		return RegistrationChangeResult{}
	}
	mut applicable_set_changed := true
	for i, entry in *entries {
		if i != removed && entry.registration == (*entries)[removed].registration {
			applicable_set_changed = false
			break
		}
	}
	entries.delete(removed)
	new_active := if entries.len > 0 {
		(*entries)[entries.len - 1].registration.server_capabilities.capability(&unregistration.method)
	} else {
		state.initial_capabilities.capability(&unregistration.method)
	}
	previous_active := state.capabilities.capability(&unregistration.method)
	active_changed := new_active != previous_active
	if active_changed { state.capabilities.set_capability(&unregistration.method, new_active) }
	host.notify_server_capabilities_updated(server_id, &state.capabilities)
	return RegistrationChangeResult{
		change: CapabilityRegistrationChange{
			active_capability_changed:          active_changed
			text_document_registration_changed: applicable_set_changed
			registration_changed:               true
		}
	}
}

/// `didChange` and `didSave` registrations both carry their options in
/// `textDocumentSync`, so they cannot share the per-field bookkeeping of
/// [`Self::register_dynamic_text_document_capability`].
pub fn (mut store LspStore) register_dynamic_text_document_sync(server_id int, method &string,
	registration_id string, document_selector ?DocumentSelector, sync_options TextDocumentSyncOptions, host &Host) ! {
	mut selector := ?CompiledDocumentSelector(none)
	if value := document_selector { selector = host.compile_document_selector(value)! }
	store.require_local()!
	index := store.server_index(server_id)!
	mut state := &store.servers[index]
	group := state.dynamic.text_index(method, true) or { panic('created text registration group missing') }
	new_registration := DynamicTextDocumentRegistration{
		document_selector:   selector
		server_capabilities: ServerCapabilities{ text_document_sync: TextDocumentSyncCapability(sync_options) }
	}
	mut entries := &state.dynamic.text_documents[group].entries
	mut previous := -1
	for i, entry in *entries {
		if entry.id == registration_id {
			previous = i
			break
		}
	}
	if previous >= 0 {
		(*entries)[previous].registration = new_registration
	} else {
		entries << TextDocumentEntry{ id: registration_id, registration: new_registration }
	}
	store.mirror_dynamic_text_document_sync(server_id, host)!
}

pub fn (mut store LspStore) unregister_dynamic_text_document_sync(server_id int,
	unregistration &Unregistration, host &Host) ! {
	store.require_local()!
	index := store.server_index(server_id)!
	mut state := &store.servers[index]
	group := state.dynamic.text_index(&unregistration.method, false) or {
		warn_missing(host, &unregistration.method, &unregistration.id)
		return
	}
	mut entries := &state.dynamic.text_documents[group].entries
	mut removed := -1
	for i, entry in *entries {
		if entry.id == unregistration.id {
			removed = i
			break
		}
	}
	if removed < 0 {
		warn_missing(host, &unregistration.method, &unregistration.id)
		return
	}
	entries.delete(removed)
	store.mirror_dynamic_text_document_sync(server_id, host)!
}

/// Mirrors the most recent `didChange` and `didSave` registrations (or the static
/// options, without any) into the server's merged capabilities, for consumers that
/// cannot evaluate document selectors.
pub fn (mut store LspStore) mirror_dynamic_text_document_sync(server_id int, host &Host) ! {
	store.require_local()!
	index := store.server_index(server_id)!
	mut state := &store.servers[index]
	mut initial := state.initial_capabilities.clone()
	mut sync_options := take_text_document_sync_options(mut initial)
	for group in state.dynamic.text_documents {
		if group.entries.len == 0 { continue }
		if group.method !in ['textDocument/didChange', 'textDocument/didSave'] { continue }
		if sync_capability := group.entries[group.entries.len - 1].registration.server_capabilities.text_document_sync {
			if sync_capability is TextDocumentSyncOptions {
				if group.method == 'textDocument/didChange' {
					sync_options.change = sync_capability.change
				} else {
					sync_options.save = sync_capability.save
				}
			}
		}
	}
	state.capabilities.text_document_sync = TextDocumentSyncCapability(sync_options)
	host.notify_server_capabilities_updated(server_id, &state.capabilities)
}

/// Returns `true` when the registration changed the server's active capability value:
/// duplicate-ID replacements of non-active registrations and (re-)registrations with
/// options identical to the active ones do not.
pub fn (mut store LspStore) register_dynamic_capability(server_id int, method &string,
	registration_id string, options Capability, host &Host) !bool {
	store.require_local()!
	index := store.server_index(server_id)!
	mut state := &store.servers[index]
	group := state.dynamic.workspace_index(method, true) or { panic('created capability group missing') }
	mut entries := &state.dynamic.workspace[group].entries
	if entries.len == 0 {
		if initial := state.capabilities.capability(method) {
			entries << CapabilityRegistration{ source: RegistrationSource{ is_static: true }, options: initial }
		}
	}
	mut previously_active := ?Capability(none)
	if entries.len > 0 { previously_active = (*entries)[entries.len - 1].options.clone() }
	mut previous := -1
	for i, entry in *entries {
		if id := entry.source.registration_id() {
			if *id == registration_id {
				previous = i
				break
			}
		}
	}
	if previous >= 0 {
		warn_duplicate(host, method, &registration_id)
		(*entries)[previous].options = options
	} else {
		entries << CapabilityRegistration{ source: RegistrationSource{ id: registration_id }, options: options }
	}
	active := ?Capability((*entries)[entries.len - 1].options.clone())
	active_changed := active != previously_active
	if active_changed {
		state.capabilities.set_capability(method, active)
		host.notify_server_capabilities_updated(server_id, &state.capabilities)
	}
	return active_changed
}

pub fn (mut store LspStore) unregister_dynamic_capability(server_id int,
	unregistration &Unregistration, host &Host) !ActiveChangeResult {
	store.require_local()!
	index := store.server_index(server_id)!
	mut state := &store.servers[index]
	group := state.dynamic.workspace_index(&unregistration.method, false) or {
		warn_missing(host, &unregistration.method, &unregistration.id)
		return ActiveChangeResult{}
	}
	mut entries := &state.dynamic.workspace[group].entries
	mut removed := -1
	for i, entry in *entries {
		if id := entry.source.registration_id() {
			if *id == unregistration.id {
				removed = i
				break
			}
		}
	}
	if removed < 0 {
		warn_missing(host, &unregistration.method, &unregistration.id)
		return ActiveChangeResult{}
	}
	removed_active := removed + 1 == entries.len
	// Compare before erasure so the removed owning value needs no extra clone.
	same_restored := removed_active && removed > 0 && (*entries)[removed - 1].options == (*entries)[removed].options
	entries.delete(removed)
	if !removed_active || same_restored { return ActiveChangeResult{ change: false } }
	mut restored := ?Capability(none)
	if entries.len > 0 { restored = (*entries)[entries.len - 1].options.clone() }
	state.capabilities.set_capability(&unregistration.method, restored)
	host.notify_server_capabilities_updated(server_id, &state.capabilities)
	return ActiveChangeResult{ change: true }
}

pub fn (mut store LspStore) update_paths_watched_for_rename(server_id int, host &Host) {
	if !store.local { return }
	index := store.server_index(server_id) or { return }
	mut state := &store.servers[index]
	method := 'workspace/fileOperations'
	if operations := state.capabilities.capability(&method) {
		if operations.did_rename != none || operations.will_rename != none {
			state.rename_watcher = host.with_rename_patterns(&operations)
			return
		}
	}
	state.rename_watcher = none
}

pub fn (store &LspStore) apply_completion_triggers(server_id int, host &Host) {
	if !store.local { return }
	index := store.server_index(server_id) or { return }
	if store.servers[index].state != .running { return }
	// The host returns owning entity handles, like cloning the Rust Entity from
	// BufferStore. They retain the buffers while the second pass updates them.
	buffers := host.buffers()
	for buffer in buffers {
		if server_id !in buffer.opened_in_servers { continue }
		triggers := host.completion_trigger_characters_for_buffer(server_id, &buffer)
		host.set_completion_triggers(server_id, &buffer, triggers)
	}
}

pub fn parse_text_document_registration(registration &Registration, host &Host) !SelectorResult {
	if value := registration.register_options { return host.decode_document_selector(&value)! }
	return SelectorResult{}
}

// Registration with registerOptions as null, should fallback to true.
// https://github.com/microsoft/vscode-languageserver-node/blob/d90a87f9557a0df9142cfb33e251cfa6fe27d970/client/src/common/client.ts#L2133
pub fn parse_register_capabilities(method &string, register_options ?RawOptions, host &Host) !Capability {
	if value := register_options { return host.decode_capability(method, &value)! }
	return Capability{ value: 'true' }
}

pub fn take_text_document_sync_options(mut capabilities ServerCapabilities) TextDocumentSyncOptions {
	mut result := TextDocumentSyncOptions{}
	if value := capabilities.text_document_sync {
		match value {
			TextDocumentSyncOptions {
				result = TextDocumentSyncOptions{ open_close: value.open_close, change: value.change, will_save: value.will_save, will_save_wait_until: value.will_save_wait_until, save: value.save }
			}
			int { result.change = value }
		}
	}
	capabilities.text_document_sync = none
	return result
}
