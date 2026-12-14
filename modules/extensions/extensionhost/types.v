// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

import sync
import sync.arc
import os
import time

pub const reload_debounce_duration_ms = u64(200)
pub const fs_watch_latency_ms = u64(100)
pub const remote_sync_retry_delay_ms = u64(1000)
pub const max_remote_sync_retry_delay_ms = u64(60000)
pub const max_remote_sync_attempts = 10
pub const remote_sync_timeout_ms = u64(3600000)
pub const schema_current = 1

pub enum ReleaseChannel {
	stable
	preview
	nightly
	dev
}

pub enum PathStyle {
	unix
	windows
}

pub enum ExtensionOperation {
	install
	upgrade
	remove
}

pub enum StatusKind {
	not_installed
	installing
	upgrading
	installed
	removing
}

pub enum EventKind {
	updated
	started_reloading
	installed
	uninstalled
	failed_to_load
	installed_changed
}

pub enum RemoteSignal {
	index_changed
	reconnected
}

pub enum ConnectionState {
	connected
	disconnected
	reconnecting
}

pub struct ExtensionStatus implements IClone {
pub:
	kind    StatusKind
	version string
}

pub struct Event implements IClone {
pub:
	global_bus bool
	kind       EventKind
	id         string
	manifest   []Manifest
}

// These are typed projections of sibling manifest methods and schema values.
// Opaque sibling fields round-trip unchanged through `extra_json`.
pub struct Manifest implements Owned, IClone, Drop {
pub mut:
	id                    string
	name                  string
	version               string
	schema_version        int
	wasm_api_version      ?string
	description           ?string
	repository            ?string
	authors               []string
	library_kind          ?string
	themes                []string
	icon_themes           []string
	languages             []string
	grammars              map[string]string
	language_servers      map[string][]string
	context_servers       []string
	debug_adapters        map[string]DebugAdapter
	debug_locators        []string
	snippets              []string
	remote_load           bool
	language_dependencies []string
	extra_json            string
}

pub struct DebugAdapter implements IClone {
pub:
	schema_path ?string
}

@[markused]
pub fn (mut manifest Manifest) drop() {
	manifest.id = ''
	manifest.name = ''
	manifest.version = ''
	manifest.wasm_api_version = none
	manifest.description = none
	manifest.repository = none
	manifest.authors = []string{}
	manifest.library_kind = none
	manifest.themes = []string{}
	manifest.icon_themes = []string{}
	manifest.languages = []string{}
	manifest.grammars = map[string]string{}
	manifest.language_servers = map[string][]string{}
	manifest.context_servers = []string{}
	manifest.debug_adapters = map[string]DebugAdapter{}
	manifest.debug_locators = []string{}
	manifest.snippets = []string{}
	manifest.language_dependencies = []string{}
	manifest.extra_json = ''
}

pub fn (manifest &'a Manifest) identifier['a]() &'a string { return &manifest.id }

pub struct ExtensionMetadata implements IClone {
pub:
	id               string
	manifest         Manifest
	schema_version   ?int
	wasm_api_version ?string
}

pub struct ExtensionIndexEntry implements Owned, IClone, Drop {
pub:
	manifest arc.Arc[Manifest]
	dev      bool
}

pub fn entry(manifest Manifest, dev bool) ExtensionIndexEntry {
	return ExtensionIndexEntry{ manifest: arc.new(manifest), dev: dev }
}

pub fn (value &ExtensionIndexEntry) clone() ExtensionIndexEntry {
	return ExtensionIndexEntry{ manifest: value.manifest.clone(), dev: value.dev }
}

@[markused]
pub fn (mut value ExtensionIndexEntry) drop() { value.manifest.drop() }

pub struct ThemeEntry implements IClone {
pub:
	extension string
	path      string
}

pub struct LanguageEntry implements IClone {
pub:
	extension    string
	path         string
	matcher_json string
	hidden       bool
	grammar      ?string
	query_files  ?[]string
}

pub struct ExtensionIndex implements Owned, IClone {
pub mut:
	extensions  map[string]ExtensionIndexEntry
	themes      map[string]ThemeEntry
	icon_themes map[string]ThemeEntry
	languages   map[string]LanguageEntry
}

pub struct LanguageConfig implements IClone {
pub:
	name         string
	matcher_json string
	hidden       bool
	grammar      ?string
	extra_json   string
}

pub struct LoadedLanguage implements IClone {
pub:
	config                LanguageConfig
	queries               map[string]string
	context_provider_json ?string
	toolchain_provider    ?string
	manifest_name         ?string
}

pub struct Settings implements IClone {
pub:
	auto_install_extensions map[string]bool
	auto_update_extensions  map[string]bool
}

pub struct Metadata implements IClone {
pub:
	mtime      i64
	is_dir     bool
	is_symlink bool
}

pub struct DirectoryEntry implements IClone {
pub:
	path    string
	failure string
}

pub struct RemoteExtension implements IClone {
pub:
	id                  string
	version             string
	dev                 bool
	content_fingerprint ?u64
}

pub struct Pair implements IClone {
pub:
	name  string
	value string
}

struct LanguageCandidate implements IClone {
	name  string
	entry LanguageEntry
}

pub struct LanguageRegistration implements IClone {
pub:
	name   string
	entry  LanguageEntry
	path   string
	loader LanguageLoader
}

pub enum NativeKind {
	load_file
	metadata
	read_directory
	create_dir
	remove_dir
	remove_file
	rename
	copy_file
	save_file
	create_symlink
	is_file
	load_manifest
	parse_index
	serialize_index
	parse_language
	parse_tasks
	parse_rules
	parse_extension_list
	list_theme_names
	list_icon_theme_names
	build_api_url
	http_get
	read_http_body
	create_temp_dir
	unpack_gzip_tar
	serialize_manifest
	compile_extension
	wasm_load
	load_theme
	load_icon_theme
	register_snippet
	update_languages
	register_grammars
	remove_language_server
	unregister_context_server
	unregister_debug_adapter
	unregister_debug_locator
	remove_themes
	remove_icon_themes
	remove_rules
	set_rules
	register_language_server
	register_context_server
	register_debug_adapter
	register_debug_locator
	extensions_loaded
	reload_theme
	reload_icon_theme
	watch_directory
	hash_directory
	remote_sync
	remote_upload
	remote_install
	remote_connection_state
	initialize_services
	register_reload_action
	observe_projects
	subscribe_remote
	observe_remote_release
}

pub struct NativeRequest implements Owned, IClone {
pub:
	kind                   NativeKind
	path                   string
	other_path             string
	text                   string
	bytes                  []u8
	id                     string
	name                   string
	query                  []Pair
	manifest               Manifest
	index                  ExtensionIndex
	remote_extensions      []RemoteExtension
	language_registrations []LanguageRegistration
	names                  []string
	grammars               []Pair
	resources              []Service
	recursive              bool
	ignore_missing         bool
	overwrite              bool
	ignore_existing        bool
	create_parents         bool
	unix_line_ending       bool
	follow_redirects       bool
	dev                    bool
	latency_ms             u64
	client_id              u64
	timeout_ms             u64
	timeout_description    string
	path_style             PathStyle
}

pub struct ServiceResource implements Owned, Drop {
pub:
	kind    string
	state   string
	handle  u64
	release fn (&ServiceResource) = no_service_release
}

fn no_service_release(_ &ServiceResource) {}

@[markused]
pub fn (mut resource ServiceResource) drop() {
	resource.release(&resource)
	unsafe {
		resource.kind.free()
		resource.state.free()
	}
}

pub struct Service implements Owned, IClone, Drop {
	owner arc.Arc[ServiceResource]
}

pub fn service(resource ServiceResource) Service { return Service{ owner: arc.new(resource) } }

pub fn (value &Service) clone() Service { return Service{ owner: value.owner.clone() } }

pub fn (value &'a Service) resource['a]() &'a ServiceResource { return value.owner.get() }

@[markused]
pub fn (mut value Service) drop() { value.owner.drop() }

pub struct Dependencies implements Owned, IClone, Drop {
pub:
	fs           Service
	http         Service
	proxy        Service
	builder      Service
	wasm_host    Service
	node_runtime Service
	telemetry    []Service
}

@[markused]
pub fn (mut dependencies Dependencies) drop() {
	dependencies.fs.drop()
	dependencies.http.drop()
	dependencies.proxy.drop()
	dependencies.builder.drop()
	dependencies.wasm_host.drop()
	dependencies.node_runtime.drop()
	for i in 0 .. dependencies.telemetry.len { dependencies.telemetry[i].drop() }
	unsafe { dependencies.telemetry.free() }
}

pub struct Reply implements Owned, IClone, Drop {
pub mut:
	failure           string
	text              string
	bytes             []u8
	flag              bool
	status            int
	headers           []Pair
	metadata          ?Metadata
	paths             []DirectoryEntry
	names             []string
	manifest          Manifest
	index             ExtensionIndex
	extensions        []ExtensionMetadata
	language          LanguageConfig
	registered        []bool
	removed           []string
	resources         []Service
	fingerprint       u64
	remote_extensions []RemoteExtension
	connection_state  ConnectionState
	path_style        PathStyle
}

@[markused]
pub fn (mut reply Reply) drop() {
	reply.failure = ''
	reply.text = ''
	reply.bytes = []u8{}
	reply.headers = []Pair{}
	reply.metadata = none
	reply.paths = []DirectoryEntry{}
	reply.names = []string{}
	reply.manifest.drop()
	reply.index = ExtensionIndex{}
	reply.extensions = []ExtensionMetadata{}
	reply.language = LanguageConfig{}
	reply.registered = []bool{}
	reply.removed = []string{}
	for i in 0 .. reply.resources.len { reply.resources[i].drop() }
	reply.resources = []Service{}
	reply.remote_extensions = []RemoteExtension{}
}

pub enum PollStatus {
	pending
	ready
	done
}

pub struct NativePoll implements Owned, IClone, Drop {
pub mut:
	status PollStatus
	reply  Reply
}

@[markused]
pub fn (mut value NativePoll) drop() { value.reply.drop() }

pub struct NativeResource implements Owned, Drop {
pub:
	// Concrete retained payload and leases let an adapter own a prepared result
	// or keep the service resources used by its pending operation alive.
	state   string
	handle  u64
	poll    fn (&NativeResource, int) NativePoll = missing_poll
	release fn (&NativeResource)                 = no_native_release
pub mut:
	result Reply
	leases []Service
}

fn no_native_release(_ &NativeResource) {}

fn missing_poll(_ &NativeResource, _ int) NativePoll {
	return NativePoll{ status: .ready, reply: Reply{ failure: 'extensionhost: native poll is unavailable' } }
}

@[markused]
pub fn (mut resource NativeResource) drop() {
	resource.release(&resource)
	resource.result = Reply{}
	for i in 0 .. resource.leases.len { resource.leases[i].drop() }
	resource.leases = []Service{}
	unsafe { resource.state.free() }
}

pub struct NativeOperation implements Owned, Drop {
mut:
	owner arc.Arc[NativeResource]
	index int
}

pub fn native_operation(resource NativeResource) NativeOperation {
	return NativeOperation{ owner: arc.new(resource) }
}

pub fn (mut operation NativeOperation) poll() NativePoll {
	result := operation.owner.get().poll(operation.owner.get(), operation.index)
	operation.index++
	return result
}

@[markused]
pub fn (mut operation NativeOperation) drop() { operation.owner.drop() }

pub struct Host {
pub:
	begin                fn (&Dependencies, NativeRequest) !NativeOperation = missing_begin
	block_on             fn (&Dependencies, &[]NativeRequest) ![]Reply      = missing_block_on
	emit                 fn (Event)                            = no_emit
	notify               fn ()                                 = no_notify
	log                  fn (&string)                          = stderr_log
	telemetry_loaded     fn (&[]Pair)                          = no_telemetry
	wasm_supported       fn (ReleaseChannel, &string) !bool    = missing_wasm_supported
	wasm_range           fn (ReleaseChannel) !(string, string) = missing_wasm_range
	monotonic_ms         fn () u64    = zero_clock
	unix_nanos           fn () string = zero_nanos
	process_id           fn () u64    = zero_pid
	query_file_names     []string     = ['highlights.scm', 'brackets.scm', 'outline.scm', 'indents.scm',
		'injections.scm', 'overrides.scm', 'redactions.scm', 'runnables.scm', 'debugger.scm',
		'textobjects.scm']
	language_config_name string = 'config.toml'
	tasks_file_name      string = 'tasks.json'
	rules_file_name      string = 'semantic_token_rules.json'
	test_mode            bool
	extensions_events    bool
}

fn missing_block_on(_ &Dependencies, _ &[]NativeRequest) ![]Reply {
	return error('extensionhost: foreground executor block_on adapter is unavailable')
}

fn missing_begin(_ &Dependencies, _ NativeRequest) !NativeOperation {
	return error('extensionhost: filesystem/HTTP/Wasm/GPUI operation adapter is unavailable')
}

fn missing_wasm_supported(_ ReleaseChannel, _ &string) !bool {
	return error('extensionhost: Wasm API compatibility adapter is unavailable')
}

fn missing_wasm_range(_ ReleaseChannel) !(string, string) {
	return error('extensionhost: Wasm API version range adapter is unavailable')
}

fn no_emit(_ Event) {}

fn no_notify() {}

fn no_telemetry(_ &[]Pair) {}

fn stderr_log(value &string) { eprintln(*value) }

fn zero_clock() u64 { return u64(time.sys_mono_now() / 1000000) }

fn zero_nanos() string {
	now := time.now().unix_nano()
	return if now < 0 { '0' } else { now.str() }
}

fn zero_pid() u64 { return u64(os.getpid()) }

// A concrete native mutex owner is recursively destroyed by the Arc payload.
struct TaskCell implements Owned, Drop {
mut:
	mutex    sync.RwMutex
	complete bool
	outcome  Outcome
}

pub struct Outcome implements Owned, IClone {
pub:
	failure     string
	extensions  []ExtensionMetadata
	index       ExtensionIndex
	language    LoadedLanguage
	text        string
	fingerprint u64
	resources   []Service
}

pub struct Task implements Owned, IClone, Drop {
	owner arc.Arc[TaskCell]
}

fn pending_task() Task {
	value := Task{ owner: arc.new(TaskCell{}) }
	mut cell := unsafe { value.owner.get() }
	cell.mutex.init()
	return value
}

fn ready_task(outcome Outcome) Task {
	task := pending_task()
	task.complete(outcome)
	return task
}

pub fn (task &Task) clone() Task { return Task{ owner: task.owner.clone() } }

pub fn (task &Task) poll() ?Outcome {
	mut cell := unsafe { task.owner.get() }
	cell.mutex.rlock()
	defer { cell.mutex.runlock() }
	if !cell.complete { return none }
	return cell.outcome.clone()
}

fn (task &Task) complete(outcome Outcome) {
	mut cell := unsafe { task.owner.get() }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	if !cell.complete {
		cell.complete = true
		cell.outcome = outcome
	}
}

@[markused]
pub fn (mut task Task) drop() { task.owner.drop() }

@[markused]
fn (mut cell TaskCell) drop() {
	cell.mutex.destroy()
	cell.outcome = Outcome{}
}

fn task_identity(a &Task, b &Task) bool { return arc.ptr_eq(&a.owner, &b.owner) }
