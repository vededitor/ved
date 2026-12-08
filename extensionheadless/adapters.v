// SPDX-License-Identifier: GPL-3.0-or-later
// Imported filesystem, Wasm, registry and executor contracts. No successful
// external operation is synthesized by these required adapters.
module extensionheadless

import sync.arc

pub struct DirectoryEntry { pub: path string failure ?string }
pub struct Metadata implements Copy {
pub:
	is_dir bool
	is_symlink bool
	mtime_ms i64
}
pub struct OptionalMetadata { pub: value ?Metadata }
pub interface FileSystem {
	read_dir(path &string) ![]DirectoryEntry
	metadata(path &string) !OptionalMetadata
	load(path &string) !string
	load_bytes(path &string) ![]u8
	read_link(path &string) !string
	remove_dir(path &string, recursive bool, ignore_missing bool) !
	remove_file(path &string, recursive bool, ignore_missing bool) !
	rename(from &string, to &string) !
}
pub struct FsState { pub: fs FileSystem }
pub interface NativeExtension { identity() string }
pub struct ExtensionResource { pub: native NativeExtension }
pub struct ExtensionHandle { owner arc.Arc[ExtensionResource] }
pub fn extension_handle(native NativeExtension) ExtensionHandle { return ExtensionHandle{ owner: arc.new(ExtensionResource{ native: native }) } }
pub fn (handle &ExtensionHandle) clone() ExtensionHandle { return ExtensionHandle{ owner: handle.owner.clone() } }
pub fn (handle &ExtensionHandle) identity() string { return handle.owner.get().native.identity() }
pub fn (handle &ExtensionHandle) strong_count() u64 { return handle.owner.strong_count() }
pub struct LanguageConfig implements IClone {
pub:
	name string
	matcher string
	hidden bool
	settings string
pub mut:
	grammar ?string
}
pub struct ServerRegistration implements IClone { pub: name string language string }
pub struct DebugAdapter implements IClone { pub: name string schema_path string }
pub struct Manifest implements IClone {
pub:
	version string
	languages []string
	allow_remote_load bool
	language_servers []ServerRegistration
	debug_adapters []DebugAdapter
	debug_locators []string
}
pub interface OperationGuard { mut: drop() }
pub interface RemovalTask { mut: wait() ! }
pub interface SweepTask { mut: drop() }
pub interface Runtime {
	lock_operation() OperationGuard
	load_manifest(fs &FileSystem, directory &string) !Manifest
	parse_language_config(raw &string) !LanguageConfig
	load_wasm(load_dir &string, manifest &Manifest, work_dir &string) !ExtensionHandle
	debug_schema_path(adapter &DebugAdapter) !string
	new_hasher() DirectoryHasher
	start_sweep(job SweepJob) SweepTask
	log_error(message &string)
}
pub interface RegistryProxy {
	remove_language_server(language &string, server &string) RemovalTask
	register_language_server(extension ExtensionHandle, server string, language string)
	register_debug_adapter(extension ExtensionHandle, name string, schema_path &string)
	unregister_debug_adapter(name string)
	register_debug_locator(extension ExtensionHandle, name string)
	unregister_debug_locator(name string)
	update_languages(remove &[]string, registrations []LanguageRegistration)
	extension_events_available() bool
	emit_extensions_installed_changed()
}
// FxHasher and Rust's Hash encodings come from the imported collections
// library. The token API preserves distinctions between strings, u8 tags and
// byte vectors (including their length prefix); callers install that hasher.
pub interface DirectoryHasher {
mut:
	hash_string(value &string)
	hash_u8(value u8)
	hash_bytes(value &[]u8)
	finish() u64
}
pub struct Services {
pub:
	runtime Runtime
	proxy RegistryProxy
}
pub struct LanguageRegistration {
pub:
	name string
	grammar_name ?string
	matcher string
	hidden bool
	config LanguageConfig
}
pub struct LoadedLanguage {
pub:
	config LanguageConfig
	queries map[string]string
	context_provider ?string
	toolchain_provider ?string
	manifest_name ?string
}
pub fn (registration &LanguageRegistration) load() LoadedLanguage { return LoadedLanguage{ config: registration.config.clone() } }
