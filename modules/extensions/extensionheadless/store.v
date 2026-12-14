// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/extension_host/src/headless_host.rs.
module extensionheadless

import sync.arc
import os
import time

pub struct ExtensionVersion implements IClone {
pub:
	id string
	version string
	dev bool
	content_fingerprint ?u64
}
pub struct LoadedExtension implements IClone {
pub:
	version string
	languages []LanguageConfig
	language_servers []ServerRegistration
	debug_adapters []DebugAdapter
	debug_locators []string
	wasm_extension ?ExtensionHandle
	content_fingerprint ?u64
}
pub struct HeadlessExtensionStore {
	fs arc.Arc[FsState]
	services arc.Arc[Services]
pub:
	extension_dir string
	uploads_dir string
	stale_upload_ttl_ms u64
mut:
	loaded_extensions map[string]LoadedExtension
	failed_removals map[string]bool
	sweep []SweepTask
}
pub fn new_store(fs arc.Arc[FsState], services arc.Arc[Services], extension_dir string, uploads_dir string, remote_sync_timeout_ms u64) HeadlessExtensionStore {
	ttl := remote_sync_timeout_ms * 3
	sweep := services.get().runtime.start_sweep(SweepJob{ fs: fs.clone(), services: services.clone(), directory: uploads_dir.clone(), ttl_ms: ttl })
	return HeadlessExtensionStore{ fs: fs, services: services, extension_dir: extension_dir, uploads_dir: uploads_dir, stale_upload_ttl_ms: ttl, sweep: [sweep] }
}
pub fn (store &HeadlessExtensionStore) loaded(id &string) ?LoadedExtension {
	if value := store.loaded_extensions[*id] { return value.clone() }
	return none
}
pub fn (store &HeadlessExtensionStore) failed_removal_ids() []string { mut ids := store.failed_removals.keys(); ids.sort(); return ids }
fn (store &HeadlessExtensionStore) log(message &string) { store.services.get().runtime.log_error(message) }
fn (store &HeadlessExtensionStore) await_removals(tasks []RemovalTask) {
	mut pending := take_tasks(tasks)
	for mut task in pending { task.wait() or { message := err.msg(); store.log(&message) } }
}
pub fn (mut store HeadlessExtensionStore) sync_extensions(extensions []ExtensionVersion) ![]ExtensionVersion {
	mut guard := store.services.get().runtime.lock_operation()
	defer { drop_owned(guard) }
	mut on_client := map[string]bool{}
	for extension in extensions { on_client[extension.id.clone()] = true }
	mut to_remove := []string{}
	for id in store.sorted_ids() { if id !in on_client { to_remove << id.clone() } }
	for id in store.failed_removals.keys() {
		if id !in on_client { to_remove << id.clone() }
	}
	store.failed_removals.clear()
	mut to_load := []ExtensionVersion{}
	for extension in extensions {
		is_new := if loaded := store.loaded_extensions[extension.id] { loaded.version != extension.version } else { true }
		if extension.dev || is_new { to_load << extension.clone() }
	}
	mut changed := false
	mut missing := []ExtensionVersion{}
	for id in to_remove {
		if id in store.loaded_extensions { changed = true }
		store.uninstall_extension(&id) or { message := 'failed to remove extension: ${id}, ${err.msg()}'; store.log(&message); store.failed_removals[id.clone()] = true }
	}
	for extension in to_load {
		if loaded_changed := store.load_extension(&extension) {
			if loaded_changed { changed = true }
			if extension.dev && !store.is_loaded_content_up_to_date(&extension) { missing << extension.clone() }
		} else { message := 'failed to load extension: ${extension.id}, ${err.msg()}'; store.log(&message); missing << extension.clone() }
	}
	if changed { notify_extensions_changed(&store.services.get().proxy) }
	return missing
}
pub fn (store &HeadlessExtensionStore) is_loaded_content_up_to_date(extension &ExtensionVersion) bool {
	if extension.content_fingerprint == none { return false }
	if loaded := store.loaded_extensions[extension.id] { return loaded.content_fingerprint == extension.content_fingerprint }
	return false
}
pub fn (mut store HeadlessExtensionStore) load_extension(extension &ExtensionVersion) !bool {
	directory := os.join_path(store.extension_dir, extension.id)
	loaded_fingerprint := if loaded := store.loaded_extensions[extension.id] { if loaded.version == extension.version { loaded.content_fingerprint } else { ?u64(none) } } else { ?u64(none) }
	fingerprint := if extension.dev { fingerprint_directory(&store.fs.get().fs, &directory, &store.services.get().runtime) } else { ?u64(none) }
	if fingerprint != none && fingerprint == loaded_fingerprint { return false }
	loaded := store.prepare_extension(&directory, &directory, extension, fingerprint)!
	tasks := store.commit_extension(extension.id.clone(), loaded)
	store.await_removals(tasks)
	return true
}
pub fn (store &HeadlessExtensionStore) prepare_extension(load_dir &string, installed_dir &string, extension &ExtensionVersion, content_fingerprint ?u64) !LoadedExtension {
	manifest := store.services.get().runtime.load_manifest(&store.fs.get().fs, load_dir)!
	if manifest.version != extension.version { return error('mismatched versions: (${manifest.version}) != (${extension.version})') }
	if manifest.languages.len == 0 && !manifest.allow_remote_load { return error('extension has neither languages nor remote-load support') }
	mut languages := []LanguageConfig{}
	for language_path in manifest.languages {
		config_path := os.join_path(*load_dir, language_path, 'config.toml')
		raw := store.fs.get().fs.load(&config_path)!
		mut config := store.services.get().runtime.parse_language_config(&raw)!
		config.grammar = none
		languages << config
	}
	mut servers := []ServerRegistration{}
	mut adapters := []DebugAdapter{}
	mut locators := []string{}
	mut wasm := ?ExtensionHandle(none)
	if manifest.allow_remote_load {
		work_dir := os.join_path(store.extension_dir, 'work')
		wasm = store.services.get().runtime.load_wasm(load_dir, &manifest, &work_dir)!
		servers = manifest.language_servers.clone()
		for adapter in manifest.debug_adapters {
			path := store.services.get().runtime.debug_schema_path(&adapter)!
			adapters << DebugAdapter{ name: adapter.name.clone(), schema_path: os.join_path(*installed_dir, path) }
		}
		locators = manifest.debug_locators.clone()
	}
	return LoadedExtension{ version: extension.version.clone(), languages: languages, language_servers: servers, debug_adapters: adapters, debug_locators: locators, wasm_extension: wasm, content_fingerprint: content_fingerprint }
}
fn has_language(current &LoadedExtension, name &string) bool { for config in current.languages { if config.name == *name { return true } }; return false }
fn has_server(current &LoadedExtension, name &string, language &string) bool { for server in current.language_servers { if server.name == *name && server.language == *language { return true } }; return false }
fn has_adapter(current &LoadedExtension, name &string) bool { for adapter in current.debug_adapters { if adapter.name == *name { return true } }; return false }
fn has_locator(current &LoadedExtension, name &string) bool { return *name in current.debug_locators }
pub fn (mut store HeadlessExtensionStore) commit_extension(extension_id string, loaded ?LoadedExtension) []RemovalTask {
	previous := store.loaded(&extension_id)
	if value := loaded { store.loaded_extensions[extension_id.clone()] = value.clone() } else { store.loaded_extensions.delete(extension_id) }
	has_current := extension_id in store.loaded_extensions
	current := store.loaded(&extension_id)
	current_snapshot := if value := current { value.clone() } else { LoadedExtension{} }
	mut removals := []RemovalTask{}
	mut languages_to_remove := []string{}
	mut registrations := []LanguageRegistration{}
	if old := previous {
		for language in old.languages {
			if has_language(&current_snapshot, &language.name) { continue }
			if config := store.surviving_language_config(&language.name) { registrations << language_registration_from_config(config) } else { languages_to_remove << language.name.clone() }
		}
		for server in old.language_servers {
			removals << store.services.get().proxy.remove_language_server(&server.language, &server.name)
			if has_server(&current_snapshot, &server.name, &server.language) { continue }
			if extension := store.surviving_language_server(&server.name, &server.language) { store.services.get().proxy.register_language_server(extension, server.name.clone(), server.language.clone()) }
		}
		for adapter in old.debug_adapters {
			if has_adapter(&current_snapshot, &adapter.name) { continue }
			if survivor := store.surviving_debug_adapter(&adapter.name) { store.services.get().proxy.register_debug_adapter(survivor.extension.clone(), adapter.name.clone(), &survivor.path) } else { store.services.get().proxy.unregister_debug_adapter(adapter.name.clone()) }
		}
		for name in old.debug_locators {
			if has_locator(&current_snapshot, &name) { continue }
			if extension := store.surviving_debug_locator(&name) { store.services.get().proxy.register_debug_locator(extension, name.clone()) } else { store.services.get().proxy.unregister_debug_locator(name.clone()) }
		}
	}
	if has_current {
		value := current_snapshot
		for config in value.languages { registrations << language_registration_from_config(config.clone()) }
		if extension := value.wasm_extension {
			for server in value.language_servers { store.services.get().proxy.register_language_server(extension.clone(), server.name.clone(), server.language.clone()) }
			for adapter in value.debug_adapters { store.services.get().proxy.register_debug_adapter(extension.clone(), adapter.name.clone(), &adapter.schema_path) }
			for name in value.debug_locators { store.services.get().proxy.register_debug_locator(extension.clone(), name.clone()) }
		}
	}
	store.services.get().proxy.update_languages(&languages_to_remove, registrations)
	return removals
}
fn (store &HeadlessExtensionStore) sorted_ids() []string { mut ids := store.loaded_extensions.keys(); ids.sort(); return ids }
pub fn (store &HeadlessExtensionStore) surviving_language_config(language &string) ?LanguageConfig {
	for id in store.sorted_ids() { if extension := store.loaded_extensions[id] { for config in extension.languages { if config.name == *language { return config.clone() } } } }
	return none
}
pub fn (store &HeadlessExtensionStore) surviving_language_server(server_name &string, language &string) ?ExtensionHandle {
	for id in store.sorted_ids() { if extension := store.loaded_extensions[id] { if wasm := extension.wasm_extension { for server in extension.language_servers { if server.name == *server_name && server.language == *language { return wasm.clone() } } } } }
	return none
}
pub struct SurvivingAdapter { pub: path string extension ExtensionHandle }
pub fn (store &HeadlessExtensionStore) surviving_debug_adapter(name &string) ?SurvivingAdapter {
	for id in store.sorted_ids() { if extension := store.loaded_extensions[id] { if wasm := extension.wasm_extension { for adapter in extension.debug_adapters { if adapter.name == *name { return SurvivingAdapter{ path: adapter.schema_path.clone(), extension: wasm.clone() } } } } } }
	return none
}
pub fn (store &HeadlessExtensionStore) surviving_debug_locator(name &string) ?ExtensionHandle {
	for id in store.sorted_ids() { if extension := store.loaded_extensions[id] { if wasm := extension.wasm_extension { if *name in extension.debug_locators { return wasm.clone() } } } }
	return none
}
pub fn (mut store HeadlessExtensionStore) uninstall_extension(id &string) ! {
	tasks := store.commit_extension(id.clone(), none)
	store.await_removals(tasks)
	path := os.join_path(store.extension_dir, *id)
	store.fs.get().fs.remove_dir(&path, true, true) or { return error('Removing directory ${path}: ${err.msg()}') }
}
pub fn (mut store HeadlessExtensionStore) install_extension(extension ExtensionVersion, tmp_path string) ! {
	mut guard := store.services.get().runtime.lock_operation()
	defer { drop_owned(guard) }
	path := os.join_path(store.extension_dir, extension.id)
	loaded_fingerprint := if loaded := store.loaded_extensions[extension.id] { if loaded.version == extension.version { loaded.content_fingerprint } else { ?u64(none) } } else { ?u64(none) }
	fingerprint := if extension.dev { fingerprint_directory(&store.fs.get().fs, &tmp_path, &store.services.get().runtime) } else { ?u64(none) }
	if fingerprint != none && fingerprint == loaded_fingerprint {
		store.fs.get().fs.remove_dir(&tmp_path, true, true) or { message := err.msg(); store.log(&message) }
		return
	}
	loaded := store.prepare_extension(&tmp_path, &path, &extension, fingerprint) or {
		store.fs.get().fs.remove_dir(&tmp_path, true, true) or { message := err.msg(); store.log(&message) }
		return err
	}
	store.fs.get().fs.remove_dir(&path, true, true) or {
		message := 'Removing existing directory ${path}: ${err.msg()}'
		store.failed_install_cleanup(&extension.id, &tmp_path)
		return error(message)
	}
	store.fs.get().fs.rename(&tmp_path, &path) or {
		message := 'Failed to rename ${tmp_path} to ${path}: ${err.msg()}'
		store.failed_install_cleanup(&extension.id, &tmp_path)
		return error(message)
	}
	tasks := store.commit_extension(extension.id.clone(), loaded)
	store.await_removals(tasks)
	notify_extensions_changed(&store.services.get().proxy)
}
fn (mut store HeadlessExtensionStore) failed_install_cleanup(id &string, tmp &string) {
	store.fs.get().fs.remove_dir(tmp, true, true) or { message := err.msg(); store.log(&message) }
	store.failed_removals[id.clone()] = true
	tasks := store.commit_extension(id.clone(), none)
	store.await_removals(tasks)
	notify_extensions_changed(&store.services.get().proxy)
}
pub struct SyncResponse { pub: missing_extensions []ExtensionVersion tmp_dir string }
pub fn (mut store HeadlessExtensionStore) handle_sync_extensions(extensions []ExtensionVersion) !SyncResponse {
	missing := store.sync_extensions(extensions)!
	remove_stale_uploads(&store.fs.get().fs, &store.uploads_dir, store.stale_upload_ttl_ms, time.now().unix_milli(), &store.services.get().runtime)
	return SyncResponse{ missing_extensions: missing, tmp_dir: store.uploads_dir.clone() }
}
pub fn (mut store HeadlessExtensionStore) handle_install_extension(extension ?ExtensionVersion, tmp_dir string) ! {
	if value := extension { store.install_extension(value.clone(), tmp_dir)! } else { return error('Invalid InstallExtension request') }
}
pub fn notify_extensions_changed(proxy &RegistryProxy) { if proxy.extension_events_available() { proxy.emit_extensions_installed_changed() } }
pub fn language_registration_from_config(config LanguageConfig) LanguageRegistration {
	return LanguageRegistration{ name: config.name.clone(), matcher: config.matcher.clone(), hidden: config.hidden, config: config }
}

fn take_tasks(tasks []RemovalTask) []RemovalTask { return tasks }
