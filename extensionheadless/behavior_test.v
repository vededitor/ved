// vtest vflags: -ownership
module extensionheadless

import sync.arc

struct Probe { mut: operations []string }
struct TestFs {
	probe arc.Arc[Probe]
	files map[string]string
	entries map[string][]string
	meta map[string]Metadata
	fail_remove bool
	fail_rename bool
}
fn (fs &TestFs) read_dir(path &string) ![]DirectoryEntry {
	if *path !in fs.entries { return error('missing directory') }
	mut values := []DirectoryEntry{}
	for name in fs.entries[*path] { values << DirectoryEntry{ path: name.clone() } }
	return values
}
fn (fs &TestFs) metadata(path &string) !OptionalMetadata { return OptionalMetadata{ value: fs.meta[*path] } }
fn (fs &TestFs) load(path &string) !string { return fs.files[*path] or { return error('missing file') } }
fn (fs &TestFs) load_bytes(path &string) ![]u8 { return fs.load(path)!.bytes() }
fn (fs &TestFs) read_link(path &string) !string { return 'target' }
fn (fs &TestFs) remove_dir(path &string, recursive bool, ignore_missing bool) ! {
	mut probe := unsafe { fs.probe.get() }; probe.operations << 'remove_dir:${*path}'
	assert recursive && ignore_missing
	if fs.fail_remove { return error('denied') }
}
fn (fs &TestFs) remove_file(path &string, recursive bool, ignore_missing bool) ! {
	mut probe := unsafe { fs.probe.get() }; probe.operations << 'remove_file:${*path}'
	assert !recursive && ignore_missing
}
fn (fs &TestFs) rename(from &string, to &string) ! {
	mut probe := unsafe { fs.probe.get() }; probe.operations << 'rename:${*from}:${*to}'
	if fs.fail_rename { return error('rename failed') }
}
struct Guard {}
fn (mut guard Guard) drop() {}
struct Sweep {}
fn (mut sweep Sweep) drop() {}
struct TestNative { name string }
fn (native &TestNative) identity() string { return native.name.clone() }
struct TokenHasher { mut: value u64 }
fn (mut hasher TokenHasher) hash_string(value &string) { for byte in value.bytes() { hasher.value = hasher.value * 131 + byte }; hasher.value = hasher.value * 131 + 255 }
fn (mut hasher TokenHasher) hash_u8(value u8) { hasher.value = hasher.value * 131 + value }
fn (mut hasher TokenHasher) hash_bytes(value &[]u8) { hasher.value = hasher.value * 131 + u64(value.len); for byte in *value { hasher.value = hasher.value * 131 + byte } }
fn (mut hasher TokenHasher) finish() u64 { return hasher.value }
struct TestRuntime { probe arc.Arc[Probe] manifest Manifest }
fn (runtime &TestRuntime) lock_operation() OperationGuard { return Guard{} }
fn (runtime &TestRuntime) load_manifest(fs &FileSystem, directory &string) !Manifest { return runtime.manifest.clone() }
fn (runtime &TestRuntime) parse_language_config(raw &string) !LanguageConfig { return LanguageConfig{ name: raw.clone(), grammar: 'native', matcher: '*.v' } }
fn (runtime &TestRuntime) load_wasm(load_dir &string, manifest &Manifest, work_dir &string) !ExtensionHandle { return extension_handle(TestNative{ name: load_dir.clone() }) }
fn (runtime &TestRuntime) debug_schema_path(adapter &DebugAdapter) !string { return adapter.schema_path.clone() }
fn (runtime &TestRuntime) new_hasher() DirectoryHasher { return TokenHasher{} }
fn (runtime &TestRuntime) start_sweep(job SweepJob) SweepTask { return Sweep{} }
fn (runtime &TestRuntime) log_error(message &string) { mut probe := unsafe { runtime.probe.get() }; probe.operations << 'error:${*message}' }
struct TestRemoval { probe arc.Arc[Probe] }
fn (mut task TestRemoval) wait() ! { mut probe := unsafe { task.probe.get() }; probe.operations << 'await_stop' }
struct TestProxy { probe arc.Arc[Probe] }
fn (proxy &TestProxy) remove_language_server(language &string, server &string) RemovalTask { mut probe := unsafe { proxy.probe.get() }; probe.operations << 'stop:${*language}:${*server}'; return TestRemoval{ probe: proxy.probe.clone() } }
fn (proxy &TestProxy) register_language_server(extension ExtensionHandle, server string, language string) { mut probe := unsafe { proxy.probe.get() }; probe.operations << 'server:${language}:${server}:${extension.identity()}' }
fn (proxy &TestProxy) register_debug_adapter(extension ExtensionHandle, name string, schema_path &string) { mut probe := unsafe { proxy.probe.get() }; probe.operations << 'adapter:${name}' }
fn (proxy &TestProxy) unregister_debug_adapter(name string) { mut probe := unsafe { proxy.probe.get() }; probe.operations << 'remove_adapter:${name}' }
fn (proxy &TestProxy) register_debug_locator(extension ExtensionHandle, name string) { mut probe := unsafe { proxy.probe.get() }; probe.operations << 'locator:${name}' }
fn (proxy &TestProxy) unregister_debug_locator(name string) { mut probe := unsafe { proxy.probe.get() }; probe.operations << 'remove_locator:${name}' }
fn (proxy &TestProxy) update_languages(remove &[]string, registrations []LanguageRegistration) { mut probe := unsafe { proxy.probe.get() }; for name in remove { probe.operations << 'remove_language:${name}' }; for registration in registrations { probe.operations << 'language:${registration.name}' } }
fn (proxy &TestProxy) extension_events_available() bool { return true }
fn (proxy &TestProxy) emit_extensions_installed_changed() { mut probe := unsafe { proxy.probe.get() }; probe.operations << 'changed' }
fn sample_store(probe arc.Arc[Probe], fail_remove bool, fail_rename bool) HeadlessExtensionStore {
	fs := arc.new(FsState{ fs: TestFs{ probe: probe.clone(), files: { '/ext/a/lang/config.toml': 'V', '/upload/lang/config.toml': 'V' }, fail_remove: fail_remove, fail_rename: fail_rename } })
	services := arc.new(Services{ runtime: TestRuntime{ probe: probe.clone(), manifest: Manifest{ version: '1', languages: ['lang'], allow_remote_load: true, language_servers: [ServerRegistration{ name: 'vls', language: 'V' }], debug_adapters: [DebugAdapter{ name: 'vdebug', schema_path: 'schema.json' }], debug_locators: ['vloc'] } }, proxy: TestProxy{ probe: probe.clone() } })
	return new_store(fs, services, '/ext', '/uploads', 1000)
}
fn test_load_sync_and_prepare_registration() {
	probe := arc.new(Probe{})
	mut store := sample_store(probe.clone(), false, false)
	assert store.stale_upload_ttl_ms == 3000
	missing := store.sync_extensions([ExtensionVersion{ id: 'a', version: '1' }])!
	assert missing.len == 0
	id := 'a'
	loaded := store.loaded(&id)?
	assert loaded.languages[0].grammar == none && loaded.debug_adapters[0].schema_path == '/ext/a/schema.json'
	assert 'server:V:vls:/ext/a' in probe.get().operations
	before := probe.get().operations.len
	assert store.sync_extensions([ExtensionVersion{ id: 'a', version: '1' }])!.len == 0
	assert probe.get().operations.len == before
	assert !store.is_loaded_content_up_to_date(&ExtensionVersion{ id: 'a', version: '1', dev: true })
}
fn test_removal_and_install_failure_cleanup() {
	probe := arc.new(Probe{})
	mut store := sample_store(probe.clone(), false, true)
	_ = store.sync_extensions([ExtensionVersion{ id: 'a', version: '1' }])!
	if _ := store.install_extension(ExtensionVersion{ id: 'a', version: '1' }, '/upload') { assert false }
	id := 'a'
	assert store.loaded(&id) == none && store.failed_removal_ids() == ['a']
	assert 'remove_dir:/upload' in probe.get().operations && 'remove_language:V' in probe.get().operations
	assert 'await_stop' in probe.get().operations
	if _ := store.handle_install_extension(none, '/upload') { assert false }
}
fn test_surviving_registration_uses_lexical_extension_order() {
	probe := arc.new(Probe{})
	mut store := sample_store(probe.clone(), false, false)
	one := LoadedExtension{ version: '1', languages: [LanguageConfig{ name: 'V', settings: 'from-z' }], language_servers: [ServerRegistration{ name: 'vls', language: 'V' }], wasm_extension: extension_handle(TestNative{ name: 'z' }) }
	store.await_removals(store.commit_extension('z', one))
	two := LoadedExtension{ version: '1', languages: [LanguageConfig{ name: 'V', settings: 'from-a' }], language_servers: [ServerRegistration{ name: 'vls', language: 'V' }], wasm_extension: extension_handle(TestNative{ name: 'a' }) }
	store.await_removals(store.commit_extension('a', two))
	language := 'V'; server := 'vls'
	assert store.surviving_language_config(&language)?.settings == 'from-a'
	assert store.surviving_language_server(&server, &language)?.identity() == 'a'
	store.await_removals(store.commit_extension('a', none))
	assert store.surviving_language_config(&language)?.settings == 'from-z'
}
fn test_stale_sweep_and_sorted_directory_hash_tokens() {
	probe := arc.new(Probe{})
	fs := TestFs{ probe: probe.clone(), files: {'/root/a': 'A', '/root/z': 'Z'}, entries: {'/root': ['/root/z', '/root/a'], '/uploads': ['/uploads/old', '/uploads/new', '/uploads/future']}, meta: {'/root/a': Metadata{}, '/root/z': Metadata{}, '/uploads/old': Metadata{mtime_ms: 1, is_dir: true}, '/uploads/new': Metadata{mtime_ms: 990}, '/uploads/future': Metadata{mtime_ms: 2000}} }
	runtime := TestRuntime{ probe: probe.clone() }
	root := '/root'; uploads := '/uploads'
	actual := hash_directory_contents(&fs, &root, &runtime)!
	mut expected := TokenHasher{}
	a := 'a'; z := 'z'; aa := 'A'.bytes(); zz := 'Z'.bytes()
	expected.hash_string(&a); expected.hash_u8(0); expected.hash_bytes(&aa)
	expected.hash_string(&z); expected.hash_u8(0); expected.hash_bytes(&zz)
	assert actual == expected.finish()
	remove_stale_uploads(&fs, &uploads, 100, 1000, &runtime)
	assert 'remove_dir:/uploads/old' in probe.get().operations && 'remove_file:/uploads/future' in probe.get().operations
	assert 'remove_file:/uploads/new' !in probe.get().operations
}
