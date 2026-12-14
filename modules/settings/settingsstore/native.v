// SPDX-License-Identifier: GPL-3.0-or-later
module settingsstore

import sync.arc

// These callbacks stand in for sibling crates, not for SettingsStore algorithms.
// Each operation resolves its actual result before returning. A native host must
// drive pending work on its executor without reentering the mutably borrowed store.
pub struct NativeApi {
pub:
	parse                             fn (u64, RootKind, &string) ParsedRoot          = missing_parse
	migrate                           fn (u64, &string) !Migration                    = missing_migrate
	merge                             fn (u64, &Content, &Content) Content            = missing_merge
	serialize_user                    fn (u64, &UserSettings) Json                    = missing_serialize_user
	infer_indent                      fn (u64, &string) int                           = missing_indent
	json_edits                        fn (u64, &string, int, &Json, &Json) []TextEdit = missing_json_edits
	vscode_content                    fn (u64, &Json) Content                         = missing_vscode
	validate_relative_path            fn (u64, &string) !           = missing_validate_path
	initial_user_text                 fn (u64) string               = missing_text
	settings_path                     fn (u64) string               = missing_text
	debug_path                        fn (u64, &string) string      = missing_debug_path
	task_file_name                    fn (u64) string               = missing_text
	local_settings_file_relative_path fn (u64) string               = missing_text
	fs_load                           fn (u64, &string) !string     = missing_fs_load
	fs_is_file                        fn (u64, &string) !bool       = missing_fs_is_file
	fs_canonicalize                   fn (u64, &string) !string     = missing_fs_load
	fs_atomic_write                   fn (u64, &string, &string) !  = missing_fs_write
	create_completion                 fn (u64) u64                  = missing_create
	read_completion                   fn (u64, u64) CompletionState = missing_read_completion
	resolve_completion                fn (u64, u64, &string, bool)  = missing_resolve_completion
	// Settings.from_settings types are explicit registrations, replacing the
	// inventory crate's process-wide registry without hidden mutable globals.
	registrations                 fn (u64) []RegisteredSetting                        = missing_registrations
	ensure_default_semantic_rules fn (u64)                                            = missing_id
	create_editorconfig           fn (u64) u64                                        = missing_create
	editorconfig_set              fn (u64, u64, u64, &LocalSettingsPath, &[]string) ! = missing_editorconfig_set
	editorconfig_clear            fn (u64, u64, u64)      = missing_editorconfig_clear
	editorconfig_has              fn (u64, u64, u64) bool = missing_editorconfig_has
	active_profile_name           fn (u64) string         = missing_text
	observe_profile               fn (u64) u64            = missing_create
	// watch_start starts both streams and owns both native watcher guards.
	watch_start          fn (u64) u64                                  = missing_create
	watch_initial        fn (u64, u64, FileKind) !string               = missing_watch_initial
	watch_next           fn (u64, u64) !WatchEvent                     = missing_watch_next
	settings_changed     fn (u64, &SettingsFile, &SettingsParseResult) = missing_changed
	refresh_windows      fn (u64)                                  = missing_id
	log_error            fn (u64, &string)                         = missing_log
	log_warning          fn (u64, &string)                         = missing_log
	schema_new           fn (u64, SchemaType, SchemaOptions) !u64  = missing_schema_new
	schema_subschema     fn (u64, u64, SchemaType) !Json           = missing_schema_subschema
	schema_definition    fn (u64, u64, &string) !Json              = missing_schema_definition
	schema_replace       fn (u64, u64, SchemaType, &Json) !        = missing_schema_replace
	schema_root          fn (u64, u64, SchemaType) !Json           = missing_schema_subschema
	command_alias_schema fn (u64, &SettingsJsonSchemaParams) !Json = missing_alias_schema
	// Resource release cancels watchers/subscriptions, closes schema generators,
	// or releases editorconfig entities according to the supplied kind.
	release_resource fn (u64, ResourceKind, u64) = missing_resource_release
	release          fn (u64)                    = missing_release
}

struct HostCore implements Drop {
	id u64
mut:
	api NativeApi
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('settingsstore requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

pub fn (host &Host) id() u64 { return host.core.get().id }

fn (host &'a Host) api['a]() &'a NativeApi { return &host.core.get().api }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() {
	core.api.release(core.id)
	core.api = NativeApi{}
}

pub enum ResourceKind {
	completion
	editorconfig
	watcher
	profile_subscription
	schema
}

struct ResourceCore implements Drop {
	host Host
	kind ResourceKind
	id   u64
}

pub struct Resource implements Owned, IClone, Drop {
	core arc.Arc[ResourceCore]
}

fn new_resource(host &Host, kind ResourceKind, id u64) Resource {
	return Resource{ core: arc.new(ResourceCore{ host: host.clone(), kind: kind, id: id }) }
}

pub fn (resource &Resource) clone() Resource { return Resource{ core: resource.core.clone() } }

pub fn (resource &Resource) id() u64 { return resource.core.get().id }

@[markused]
pub fn (mut resource Resource) drop() { resource.core.drop() }

@[markused]
fn (mut core ResourceCore) drop() {
	core.host.api().release_resource(core.host.id(), core.kind, core.id)
	core.host.drop()
}

// Rust's immutable Rc<SettingsContent> uses a real Arc allocation. Updating
// defaults copies their content before replacement, preserving outstanding reads.
pub struct ContentRef implements Owned, IClone, Drop {
	core arc.Arc[Content]
}

pub fn new_content_ref(content Content) ContentRef { return ContentRef{ core: arc.new(content) } }

pub fn (content &ContentRef) clone() ContentRef { return ContentRef{ core: content.core.clone() } }

pub fn (content &'a ContentRef) get['a]() &'a Content { return content.core.get() }

@[markused]
pub fn (mut content ContentRef) drop() { content.core.drop() }

pub struct FsError implements IError, IClone {
pub:
	not_found bool
	message   string
}

pub fn (error &FsError) msg() string { return error.message.clone() }

pub fn (error &FsError) code() int { return if error.not_found { 2 } else { 1 } }

pub struct WatchEvent implements IClone {
pub:
	ended   bool
	file    SettingsFile
	content string
}

// Concrete callback structs own their captured state, just as Rust FnOnce owns
// its captures. An interface box receives normal field destruction in V; an
// implicit closure stored in a function field does not provide that guarantee.
pub interface SettingsUpdate {
mut:
	apply(mut Content)
}

struct StaticUpdate implements SettingsUpdate {
	callback fn (mut Content) = missing_update
}

fn (mut update StaticUpdate) apply(mut content Content) { update.callback(mut content) }

pub struct Update implements Owned, Drop {
mut:
	callbacks []SettingsUpdate
	dropped   bool
}

// new_update is a convenience for capture-free function declarations. Stateful
// updates must use new_owned_update with a struct that owns its captured fields.
pub fn new_update(callback fn (mut Content)) Update {
	return new_owned_update(StaticUpdate{ callback: callback })
}

pub fn new_owned_update(callback SettingsUpdate) Update {
	return Update{ callbacks: [callback] }
}

fn (mut update Update) apply(mut content Content) {
	if update.dropped || update.callbacks.len != 1 {
		panic('settings update callback must be invoked exactly once')
	}
	update.callbacks[0].apply(mut content)
	update.drop()
}

@[markused]
pub fn (mut update Update) drop() {
	if update.dropped { return }
	update.dropped = true
	update.callbacks = []SettingsUpdate{}
}

pub enum UpdateKind {
	edit
	import_vscode
}

// The native futures::oneshot primitive owns its mutable shared state. The V
// Resource retains that native allocation and host until the final owner drops.
pub struct CompletionState implements IClone {
pub:
	done       bool
	cancelled  bool
	error_text string
}

pub struct Completion implements Owned, IClone, Drop {
	resource Resource
}

fn new_completion(host &Host) Completion {
	id := host.api().create_completion(host.id())
	return Completion{ resource: new_resource(host, .completion, id) }
}

pub fn (completion &Completion) clone() Completion {
	return Completion{ resource: completion.resource.clone() }
}

@[markused]
pub fn (mut completion Completion) drop() { completion.resource.drop() }

fn (completion &Completion) snapshot() CompletionState {
	core := completion.resource.core.get()
	return core.host.api().read_completion(core.host.id(), core.id)
}

pub fn (completion &Completion) is_ready() bool {
	return completion.snapshot().done
}

pub fn (completion &Completion) result() ! {
	snapshot := completion.snapshot()
	if !snapshot.done { return error('settings update is still pending') }
	if snapshot.cancelled { return error('settings update queue closed before completion') }
	if snapshot.error_text.len > 0 { return error(snapshot.error_text.clone()) }
}

fn (completion &Completion) finish(error_text string, cancelled bool) {
	if completion.snapshot().done { return }
	core := completion.resource.core.get()
	core.host.api().resolve_completion(core.host.id(), core.id, &error_text, cancelled)
}

struct PendingUpdate implements Owned, Drop {
	// Rust's FnOnce is moved out of the one-entry callback array by the worker.
mut:
	// The queue owns the callback/serialized import and the native filesystem
	// host. Dropping a receiver does not cancel a submitted update.
	kind       UpdateKind
	updates    []Update
	vscode     Json
	host       Host
	completion Completion
	dropped    bool
}

@[markused]
fn (mut update PendingUpdate) drop() {
	if update.dropped { return }
	update.dropped = true
	update.completion.finish('', true)
	update.updates = []Update{}
	update.vscode = Json{}
	update.host.drop()
	update.completion.drop()
}

fn missing_parse(_ u64, _ RootKind, _ &string) ParsedRoot {
	panic('missing settings_content::parse_json adapter')
}

fn missing_migrate(_ u64, _ &string) !Migration {
	return error('missing migrator::migrate_settings adapter')
}

fn missing_merge(_ u64, _ &Content, _ &Content) Content {
	panic('missing SettingsContent.MergeFrom adapter')
}

fn missing_serialize_user(_ u64, _ &UserSettings) Json {
	panic('missing serde_json::to_value adapter')
}

fn missing_indent(_ u64, _ &string) int { panic('missing infer_json_indent_size adapter') }

fn missing_json_edits(_ u64, _ &string, _ int, _ &Json, _ &Json) []TextEdit {
	panic('missing update_value_in_json_text adapter')
}

fn missing_vscode(_ u64, _ &Json) Content {
	panic('missing VsCodeSettings.settings_content adapter')
}

fn missing_validate_path(_ u64, _ &string) ! {
	return error('missing RelPath.from_unix_str adapter')
}

fn missing_text(_ u64) string { panic('missing native settings text/path adapter') }

fn missing_debug_path(_ u64, _ &string) string { panic('missing Path.Debug adapter') }

fn missing_fs_load(_ u64, _ &string) !string {
	return error('missing filesystem text/path adapter')
}

fn missing_fs_is_file(_ u64, _ &string) !bool { return error('missing Fs.is_file adapter') }

fn missing_fs_write(_ u64, _ &string, _ &string) ! {
	return error('missing Fs.atomic_write adapter')
}

fn missing_registrations(_ u64) []RegisteredSetting {
	panic('missing registered-settings inventory adapter')
}

fn missing_id(_ u64) { panic('missing native settings context operation') }

fn missing_create(_ u64) u64 { panic('missing native settings resource creation') }

fn missing_editorconfig_set(_ u64, _ u64, _ u64, _ &LocalSettingsPath, _ &[]string) ! {
	return error('missing EditorconfigStore.set_configs adapter')
}

fn missing_editorconfig_clear(_ u64, _ u64, _ u64) {
	panic('missing EditorconfigStore.remove_for_worktree adapter')
}

fn missing_editorconfig_has(_ u64, _ u64, _ u64) bool {
	panic('missing EditorconfigStore.has_worktree_state adapter')
}

fn missing_watch_initial(_ u64, _ u64, _ FileKind) !string {
	return error('missing watch_config_file initial delivery')
}

fn missing_watch_next(_ u64, _ u64) !WatchEvent {
	return error('missing watch_config_file next delivery')
}

fn missing_changed(_ u64, _ &SettingsFile, _ &SettingsParseResult) {
	panic('missing settings_changed callback')
}

fn missing_log(_ u64, _ &string) { panic('missing native settings logger') }

fn missing_schema_new(_ u64, _ SchemaType, _ SchemaOptions) !u64 {
	return error('missing schemars generator adapter')
}

fn missing_schema_subschema(_ u64, _ u64, _ SchemaType) !Json {
	return error('missing schemars subschema/root adapter')
}

fn missing_schema_definition(_ u64, _ u64, _ &string) !Json {
	return error('missing schemars definitions adapter')
}

fn missing_schema_replace(_ u64, _ u64, _ SchemaType, _ &Json) ! {
	return error('missing replace_subschema adapter')
}

fn missing_alias_schema(_ u64, _ &SettingsJsonSchemaParams) !Json {
	return error('missing CommandAliasTarget.build_schema adapter')
}

fn missing_resource_release(_ u64, _ ResourceKind, _ u64) {
	panic('missing native settings resource release')
}

fn missing_release(_ u64) { panic('missing settings native host release') }

fn missing_update(mut _ Content) { panic('missing settings update callback') }

fn missing_read_completion(_ u64, _ u64) CompletionState {
	panic('missing futures::oneshot result adapter')
}

fn missing_resolve_completion(_ u64, _ u64, _ &string, _ bool) {
	panic('missing futures::oneshot sender adapter')
}
