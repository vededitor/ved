// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/project/src/prettier_store.rs.
module prettierstore

import sync.arc

pub struct NativeLease implements Drop {
pub:
	id       u64
	release  fn (u64)        @[required]
	releases arc.Atomic[int] @[required]
}

fn (mut lease NativeLease) drop() {
	lease.release(lease.id)
	lease.releases.add(1)
	lease.releases.drop()
}

pub struct Entity implements IClone {
	owner arc.Arc[NativeLease] @[required]
}

pub fn new_entity(id u64, release fn (u64), releases arc.Atomic[int]) Entity {
	return Entity{ owner: arc.new(NativeLease{ id: id, release: release, releases: releases }) }
}

pub fn (entity &Entity) clone() Entity { return Entity{ owner: entity.owner.clone() } }

pub fn (entity &Entity) id() u64 { return entity.owner.get().id }

pub fn (entity &'a Entity) lease['a]() &'a NativeLease { return entity.owner.get() }

pub fn (mut entity Entity) release() { entity.owner.drop() }

pub struct WeakEntity {
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (entity &Entity) downgrade() WeakEntity {
	return WeakEntity{ owner: entity.owner.downgrade() }
}

pub fn (weak &WeakEntity) clone() WeakEntity { return WeakEntity{ owner: weak.owner.clone() } }

pub fn (weak &WeakEntity) upgrade() ?Entity {
	owner := weak.owner.upgrade() or { return none }
	return Entity{ owner: owner }
}

pub struct Configuration implements IClone {
pub:
	default_dir       string
	server_file       string
	server_js         string
	config_file_names []string
	fail_threshold    uint
}

pub fn (config &Configuration) clone() Configuration {
	return Configuration{ default_dir: config.default_dir.clone(), server_file: config.server_file.clone(), server_js: config.server_js.clone(), config_file_names: config.config_file_names.clone(), fail_threshold: config.fail_threshold }
}

pub enum LocateKind {
	disabled
	not_found
	found
}

pub struct Location {
pub:
	kind LocateKind
	path string
}

pub struct FileInfo {
pub:
	worktree_id   u64
	absolute_path string
}

pub struct BufferInfo {
pub:
	language ?string
	file     ?FileInfo
}

pub struct MetadataResult {
pub:
	value ?Metadata
}

pub struct Metadata {
pub:
	is_dir bool
}

pub struct Utf16Range {
pub:
	start u64
	end   u64
}

pub struct TextEdit {
pub:
	start int
	end   int
	text  string
}

pub struct Diff {
pub:
	edits []TextEdit
}

pub struct FormatResult {
pub:
	failure ?string
	diff    ?Diff
}

pub enum Formatter {
	prettier
	auto
	language_server
	external
}

@[heap]
pub struct LanguageSettings {
pub:
	formatters       []Formatter
	prettier_plugins []string
}

pub enum PathChange {
	loaded
	added
	removed
	updated
}

pub struct ChangedPath {
pub:
	path     string
	change   PathChange
	entry_id u64
}

pub struct Prettier {
pub:
	native     Entity @[required]
	server     ?LanguageServer
	directory  string
	is_default bool
}

pub struct LanguageServer {
pub mut:
	native    Entity @[required]
	server_id u64
}

pub fn (server &LanguageServer) clone() LanguageServer {
	return LanguageServer{ native: server.native.clone(), server_id: server.server_id }
}

// Native scheduler request and captured NodeRuntime are actual shared owners.
// Host.poll_start returns another owner of the cached Arc<Prettier> result.
pub struct PrettierTask implements IClone {
mut:
	request     Entity           @[required]
	node        Entity           @[required]
	store       WeakEntity       @[required]
	registered  arc.Atomic[bool] @[required]
	directory   string
	worktree_id ?u64
	server_id   u64
}

pub fn (task &PrettierTask) clone() PrettierTask {
	return PrettierTask{
		request:     task.request.clone()
		node:        task.node.clone()
		store:       task.store.clone()
		registered:  task.registered.clone()
		directory:   task.directory.clone()
		worktree_id: task.worktree_id
		server_id:   task.server_id
	}
}

pub fn (task &PrettierTask) request_id() u64 { return task.request.id() }

pub struct StartObserver {
mut:
	request     WeakEntity       @[required]
	store       WeakEntity       @[required]
	registered  arc.Atomic[bool] @[required]
	worktree_id ?u64
	server_id   u64
}

pub struct InstallationTicket implements IClone {
mut:
	request Entity @[required]
}

pub fn (ticket &InstallationTicket) clone() InstallationTicket {
	return InstallationTicket{ request: ticket.request.clone() }
}

pub fn (ticket &InstallationTicket) id() u64 { return ticket.request.id() }

pub struct PrettierInstance implements IClone {
pub mut:
	attempt uint
	task    ?PrettierTask
}

pub fn (instance &PrettierInstance) clone() PrettierInstance {
	mut task := ?PrettierTask(none)
	if pending := instance.task { task = pending.clone() }
	return PrettierInstance{ attempt: instance.attempt, task: task }
}

@[heap]
pub struct DefaultPrettier {
pub mut:
	installed             bool
	installation_attempts uint
	installation          ?InstallationTicket
	not_installed_plugins []string
	installed_plugins     []string
	instance_value        PrettierInstance
}

pub struct Selection {
pub mut:
	path ?string
	task PrettierTask @[required]
}

pub enum StoreEventKind {
	added
	removed
}

pub struct StoreEvent {
pub:
	kind      StoreEventKind
	server_id u64
	name      string
	server    ?LanguageServer
}

pub struct StartContext['a] {
	node      &'a Entity
	languages &'a Entity
	identity  &'a Entity
	config    &'a Configuration
}

pub enum TaskState {
	pending
	ready
	failed
}

pub struct VoidPoll {
pub:
	state   TaskState
	failure string
}

pub struct LocationPoll {
pub:
	state   TaskState
	value   Location
	failure string
}

pub struct StartPoll {
pub mut:
	state   TaskState
	value   ?arc.Arc[Prettier]
	failure string
}

pub fn (result &StartPoll) prettier() ?arc.Arc[Prettier] {
	if value := result.value { return value.clone() }
	return none
}

pub struct MetadataPoll {
pub:
	state   TaskState
	value   ?Metadata
	failure string
}

pub struct BoolPoll {
pub:
	state   TaskState
	value   bool
	failure string
}

pub struct TextPoll {
pub:
	state   TaskState
	value   string
	failure string
}

pub struct DiffPoll {
pub:
	state   TaskState
	value   ?Diff
	failure string
}

// Each begin method creates an owned native future. Its Entity Drop cancels
// unfinished work. Poll never blocks; completed shared requests cache results.
// Native services implement only their imported operation, never a local
// PrettierStore continuation. Schedulers retain and poll the V jobs below.
pub interface Host {
mut:
	resource(kind string) Entity
	buffer_info(buffer &Entity) BufferInfo
	begin_locate_installation(fs &Entity, installed &[]string, path &string) Entity
	begin_locate_ignore(fs &Entity, cached &[]string, path &string) Entity
	poll_location(request &Entity) LocationPoll
	next_server_id(languages &Entity) u64
	request_timeout_ms() i64
	start_prettier(server_id u64, directory &string, node &Entity, timeout_ms i64) Entity
	attach_start_observer(request &Entity, observer StartObserver)
	poll_start(request &Entity) StartPoll
	worktree_path(store &Entity, worktree_id u64) ?string
	emit(target &Entity, event StoreEvent)
	log(level string, message string)
	begin_clear_cache(prettier &Prettier, timeout_ms i64) Entity
	begin_format(prettier &Prettier, buffer &Entity, path ?string, ignore_dir ?string, range ?Utf16Range, timeout_ms i64) Entity
	poll_diff(request &Entity) DiffPoll
	queue_removal(job RemovalJob)
	queue_cache_clear(job CacheClearJob)
	queue_installation(job InstallationJob)
	begin_delay_ms(delay_ms i64) Entity
	poll_void(request &Entity) VoidPoll
	poll_installation(ticket &InstallationTicket) VoidPoll
	finish_installation(ticket &InstallationTicket, failure ?string)
	begin_metadata(fs &Entity, path &string) Entity
	poll_metadata(request &Entity) MetadataPoll
	begin_create_dir(fs &Entity, path &string) Entity
	begin_npm_install_latest(node &Entity, directory &string, packages &[]string) Entity
	begin_is_file(fs &Entity, path &string) Entity
	poll_bool(request &Entity) BoolPoll
	begin_load(fs &Entity, path &string) Entity
	poll_text(request &Entity) TextPoll
	begin_save(fs &Entity, path &string, contents &string, unix_line_endings bool) Entity
}

fn (instance &PrettierInstance) task_owner() ?PrettierTask {
	if task := instance.task { return task.clone() }
	return none
}

fn (default &DefaultPrettier) installation_owner() ?InstallationTicket {
	if installation := default.installation { return installation.clone() }
	return none
}

fn add_unique(mut values []string, value &string) {
	if *value !in values { values << value.clone() }
}

fn extend_unique(mut values []string, extra &[]string) {
	for value in *extra { add_unique(mut values, &value) }
}

fn without_installed(values &[]string, installed &[]string) []string {
	mut result := []string{}
	for value in *values { if value !in *installed { add_unique(mut result, &value) } }
	return result
}

fn join_path(base &string, child &string) string {
	if base.ends_with('/') || base.ends_with('\\') { return '${*base}${*child}' }
	return '${*base}/${*child}'
}

fn debug_path(path &string) string {
	return '"' + path.replace('\\', '\\\\').replace('"', '\\"') + '"'
}

pub fn (observer &StartObserver) clone() StartObserver {
	return StartObserver{ request: observer.request.clone(), store: observer.store.clone(), registered: observer.registered.clone(), worktree_id: observer.worktree_id, server_id: observer.server_id }
}

pub fn (mut task PrettierTask) release() {
	task.request.release()
	task.node.release()
	task.store.release()
	task.registered.drop()
	task.directory = ''
}

pub fn (mut weak WeakEntity) release() { weak.owner.drop() }

pub fn (mut instance PrettierInstance) release() { instance.task = none }

pub fn (mut result StartPoll) release() {
	result.value = none
	result.failure = ''
}

pub fn (mut server LanguageServer) release() { server.native.release() }

pub fn (mut selected Selection) release() {
	selected.task.release()
	selected.path = none
}

pub fn (mut ticket InstallationTicket) release() { ticket.request.release() }

pub fn (mut observer StartObserver) release() {
	observer.request.release()
	observer.store.release()
	observer.registered.drop()
}

// A directly borrowed source plus an owned reference slot keeps the lifetime
// visible to the current checker through both optional getters and projections.
pub struct PluginsView['a] implements Owned, Drop {
	settings &'a LanguageSettings
mut:
	selected []&'a []string
}

pub fn (view &PluginsView['a]) values['a]() &'a []string { return view.selected[0] }

pub fn (mut view PluginsView['a]) drop['a]() { view.selected = []&'a []string{} }

pub struct InstanceView['a] implements Owned, Drop {
	source &'a DefaultPrettier
mut:
	selected []&'a PrettierInstance
}

pub fn (view &InstanceView['a]) value['a]() &'a PrettierInstance { return view.selected[0] }

pub fn (mut view InstanceView['a]) drop['a]() { view.selected = []&'a PrettierInstance{} }

pub fn (prettier &Prettier) server_owner() ?LanguageServer {
	if server := prettier.server { return server.clone() }
	return none
}
