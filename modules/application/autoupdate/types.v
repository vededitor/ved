// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdate

import sync.arc

pub const should_show_update_notification_key = 'auto-updater-should-show-updated-notification'
pub const poll_interval_seconds = i64(3600)
pub const nightly_poll_interval_seconds = i64(900)
pub const remote_server_cache_limit = 5
pub const installer_dir_prefix = 'zed-auto-update'

pub enum ReleaseChannel {
	unset
	stable
	preview
	nightly
	dev
}

pub fn (channel ReleaseChannel) dev_name() string {
	return match channel {
		.stable { 'stable' }
		.preview { 'preview' }
		.nightly { 'nightly' }
		.dev { 'dev' }
		.unset { '' }
	}
}

pub enum UpdateCheckType {
	automatic
	manual
}

pub fn (kind UpdateCheckType) is_manual() bool { return kind == .manual }

pub enum AutoUpdateEvent {
	up_to_date
}

pub enum Action {
	check
	dismiss_message
	view_release_notes
}

pub enum StatusKind {
	idle
	checking
	downloading
	installing
	updated
	errored
}

pub enum HandleKind {
	client
	entity
	executor
	key_value_store
}

pub enum Registration {
	workspace_created
	settings_changed
	app_restart
	system_wake
	app_quit
	poll_loop
	update_task
}

pub enum RemoveKind {
	file
	directory
	directory_tree
}

pub enum LogLevel {
	info
	warning
	error
}

// Missing dependency adapters are required native capabilities. A handle owns
// its native allocation; explicit clones share it and Weak never keeps it alive.
pub struct NativeHandle implements Drop {
pub:
	id      u64
	kind    HandleKind
	release fn (u64) @[required]
}

fn (mut native NativeHandle) drop() { native.release(native.id) }

pub struct Handle implements Drop {
	owner arc.Arc[NativeHandle] @[required]
}

pub fn new_handle(id u64, kind HandleKind, release fn (u64)) Handle {
	return Handle{arc.new(NativeHandle{id, kind, release})}
}

pub fn (handle &Handle) clone() Handle { return Handle{handle.owner.clone()} }

pub fn (handle &Handle) id() u64 { return handle.owner.get().id }

pub fn (handle &'a Handle) native['a]() &'a NativeHandle { return handle.owner.get() }

pub fn (handle &Handle) downgrade() WeakHandle { return WeakHandle{handle.owner.downgrade()} }

pub fn (handle &Handle) strong_count() u64 { return handle.owner.strong_count() }

@[markused]
pub fn (mut handle Handle) drop() { handle.owner.drop() }

pub struct WeakHandle implements Drop {
	owner arc.Weak[NativeHandle] @[required]
}

pub fn (weak &WeakHandle) upgrade() ?Handle { return Handle{weak.owner.upgrade()?} }

pub fn (weak &WeakHandle) clone() WeakHandle { return WeakHandle{weak.owner.clone()} }

@[markused]
pub fn (mut weak WeakHandle) drop() { weak.owner.drop() }

// Task, subscription, file and temporary-path leases are unique, unlike Arc.
pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct NativeFile implements Drop {
pub:
	lease NativeLease @[required]
mut:
	path_value string
}

pub fn new_file(path string, lease NativeLease) NativeFile { return NativeFile{lease, path} }

pub fn (file &'a NativeFile) path['a]() &'a string { return &file.path_value }

@[markused]
pub fn (mut file NativeFile) drop() {
	file.lease.drop()
	file.path_value = ''
}

pub struct TempDirectory implements Drop {
pub:
	lease NativeLease @[required]
mut:
	path_value string
}

pub fn new_temp_directory(path string, lease NativeLease) TempDirectory {
	return TempDirectory{lease, path}
}

@[markused]
pub fn (mut directory TempDirectory) drop() {
	directory.lease.drop()
	directory.path_value = ''
}

pub struct TemporaryFile implements Drop {
pub:
	lease NativeLease @[required]
mut:
	path_value string
}

pub fn new_temporary_file(path string, lease NativeLease) TemporaryFile {
	return TemporaryFile{lease, path}
}

@[markused]
pub fn (mut file TemporaryFile) drop() {
	file.lease.drop()
	file.path_value = ''
}

pub struct HttpResponse implements Drop {
pub:
	lease  NativeLease @[required]
	status int
mut:
	content_length string
}

pub fn new_response(status int, content_length string, lease NativeLease) HttpResponse {
	return HttpResponse{lease, status, content_length}
}

pub fn (response &HttpResponse) is_success() bool {
	return response.status >= 200 && response.status < 300
}

@[markused]
pub fn (mut response HttpResponse) drop() {
	response.lease.drop()
	response.content_length = ''
}

@[heap]
pub struct Executor implements Drop {
	owner   Handle                @[required]
	enqueue fn (u64, UnmountTask) @[required]
}

pub fn new_executor(owner Handle, enqueue fn (u64, UnmountTask)) Executor {
	return Executor{owner, enqueue}
}

pub fn (executor &Executor) clone() Executor {
	return Executor{executor.owner.clone(), executor.enqueue}
}

pub fn (executor &Executor) detach(task UnmountTask) { executor.enqueue(executor.owner.id(), task) }

@[markused]
pub fn (mut executor Executor) drop() { executor.owner.drop() }

pub struct ProgressCallback implements Drop {
	lease  NativeLease    @[required]
	invoke fn (u64, ?f32) @[required]
}

pub fn progress_callback(lease NativeLease, invoke fn (u64, ?f32)) ProgressCallback {
	return ProgressCallback{lease, invoke}
}

fn (callback &ProgressCallback) report(progress ?f32) {
	callback.invoke(callback.lease.id, progress)
}

@[markused]
pub fn (mut callback ProgressCallback) drop() { callback.lease.drop() }

pub struct StatusCallback implements Drop {
	lease  NativeLease      @[required]
	invoke fn (u64, string) @[required]
}

pub fn status_callback(lease NativeLease, invoke fn (u64, string)) StatusCallback {
	return StatusCallback{lease, invoke}
}

fn (callback &StatusCallback) report(message string) { callback.invoke(callback.lease.id, message) }

@[markused]
pub fn (mut callback StatusCallback) drop() { callback.lease.drop() }

pub struct SharedError implements IError, Owned, IClone, Drop {
	owner arc.Arc[ErrorPayload] @[required]
}

// Arc<anyhow::Error> owns the original failure, including its native captures
// and any preceding context. A textual snapshot would release them too early.
struct ErrorPayload implements Drop {
mut:
	causes []IError
}

@[markused]
fn (mut value ErrorPayload) drop() {
	if value.causes.len > 0 {
		failure := value.causes.pop()
		drop_owned(failure)
	}
	value.causes = []IError{}
}

// Host adapters can return this clonable envelope from Result APIs. Result
// error borrows may retain another Arc without cloning the original payload.
pub fn shared_error(failure IError) SharedError {
	return SharedError{arc.new(ErrorPayload{ causes: [failure] })}
}

pub fn (value &SharedError) clone() SharedError { return SharedError{value.owner.clone()} }

pub fn (value &SharedError) msg() string { return value.owner.get().causes[0].msg() }

fn (value &SharedError) message() string { return value.msg() }

pub fn (value &SharedError) code() int { return value.owner.get().causes[0].code() }

@[markused]
pub fn (mut value SharedError) drop() { value.owner.drop() }

struct ContextError implements IError, Owned, Drop {
mut:
	prefix string
	source SharedError
}

fn (value &ContextError) msg() string { return '${value.prefix}: ${value.source.message()}' }

fn (value &ContextError) code() int { return value.source.code() }

fn (value &ContextError) clone() ContextError {
	return ContextError{ prefix: value.prefix.clone(), source: value.source.clone() }
}

@[markused]
fn (mut value ContextError) drop() {
	value.source.drop()
	value.prefix = ''
}

fn contextual(failure IError, prefix string) IError {
	return context_from_shared(shared_error(failure), prefix)
}

fn context_from_shared(failure SharedError, prefix string) IError {
	return ContextError{ prefix: prefix, source: failure }
}

pub struct AutoUpdateStatus implements Drop {
pub:
	kind StatusKind
pub mut:
	version  Version
	progress ?f32
mut:
	errors []SharedError
}

pub fn status(kind StatusKind, version Version, progress ?f32) AutoUpdateStatus {
	return AutoUpdateStatus{ kind: kind, version: version, progress: progress }
}

pub fn error_status(message string) AutoUpdateStatus {
	return error_status_from_error(error(message))
}

pub fn error_status_from_error(failure IError) AutoUpdateStatus {
	return AutoUpdateStatus{ kind: .errored, errors: [shared_error(failure)] }
}

pub fn (value &AutoUpdateStatus) clone() AutoUpdateStatus {
	mut errors := []SharedError{}
	for i in 0 .. value.errors.len { errors << value.errors[i].clone() }
	return AutoUpdateStatus{ kind: value.kind, version: value.version.clone(), progress: value.progress, errors: errors }
}

pub fn (value &AutoUpdateStatus) error_message() string {
	if value.errors.len == 0 { return '' }
	return value.errors[0].message()
}

// `progress` is deliberately not compared: two `Downloading` statuses for
// the same version are equal regardless of how far the download is.
pub fn (value &AutoUpdateStatus) eq(other &AutoUpdateStatus) bool {
	if value.kind != other.kind { return false }
	return match value.kind {
		.idle, .checking { true }
		.downloading, .installing, .updated { value.version.equal(&other.version) }
		.errored { value.error_message() == other.error_message() }
	}
}

pub fn (value &AutoUpdateStatus) is_updated() bool { return value.kind == .updated }

@[markused]
pub fn (mut value AutoUpdateStatus) drop() {
	value.errors = []SharedError{}
	value.version.pre = ''
	value.version.build = ''
}

pub struct MissingDependencyError {
	Error 
pub:
	details string
}

pub fn (missing MissingDependencyError) msg() string { return missing.details.clone() }

pub fn (missing &MissingDependencyError) fmt() string { return missing.details.clone() }

pub fn (missing &MissingDependencyError) clone() MissingDependencyError {
	return MissingDependencyError{ details: missing.details.clone() }
}

pub struct AssetQuery['a] {
pub:
	asset      &'a string @[required]
	os         &'a string @[required]
	arch       &'a string @[required]
	metrics_id ?string
	system_id  ?string
	is_staff   ?bool
}

pub struct ReleaseAsset implements IClone {
pub:
	version string @[required]
	url     string @[required]
}

pub struct OptionalString implements IClone {
pub:
	value ?string
}

pub struct OptionalVersion implements IClone {
pub:
	value ?Version
}

fn clone_string_option(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn clone_version_option(value ?Version) ?Version {
	if version := value { return version.clone() }
	return none
}

pub struct Telemetry implements IClone {
pub:
	enabled    bool
	metrics_id ?string
	system_id  ?string
	is_staff   ?bool
}

pub struct Config implements IClone {
pub:
	os                      string
	arch                    string
	channel                 ReleaseChannel
	poll_for_updates        bool
	auto_update             bool
	version                 Version
	compile_explanation     ?string
	environment_explanation ?string
	commit_sha              ?string
	commit_lookup_failed    bool
	current_exe             string
	current_exe_error       string
	running_app_path        string
	app_path_error          string
	home                    ?string
	temp_dir                string
	remote_servers_dir      string
}

pub struct Timestamp implements IClone {
pub:
	seconds i64
	nanos   u32
}

pub fn (a Timestamp) compare(b Timestamp) int {
	if a.seconds != b.seconds { return if a.seconds < b.seconds { -1 } else { 1 } }
	return if a.nanos < b.nanos {
		-1
	} else if a.nanos > b.nanos {
		1
	} else {
		0
	}
}

pub struct Metadata implements IClone {
pub:
	is_dir   bool
	modified ?Timestamp
}

pub struct DirEntry implements IClone {
pub:
	path  string
	error string
}

pub struct Command implements IClone {
pub:
	program   string
	arguments []string
}

pub struct CommandOutput implements IClone {
pub:
	success bool
	stderr  string
}

// Required host adapters cover native I/O and GPUI dispatch, never source
// decisions. Futures below own their captures and expose local step/run bodies.
// Calls finish one native I/O await point; an executor may drive step() between
// completed awaits. Registration must dispatch the corresponding local method.
// Native Result errors that own resources should be returned through
// shared_error(), allowing a catch borrow to retain the original payload.
pub interface Host {
	config() Config
	telemetry(client &Handle) Telemetry
	build_url(client &Handle, path string) string
	build_cloud_url(client &Handle, path string, query &AssetQuery) !string
	now_seconds() i64
	now() Timestamp
	which(program string) bool
	background_executor() Executor
mut:
	new_entity() Handle
	register(kind Registration, entity_id u64, interval_seconds i64) NativeLease
	register_workspace_actions(workspace_id u64, actions []Action)
	get(client &Handle, url string) !HttpResponse
	read(response &HttpResponse, max_bytes int) ![]u8
	create_file(path string) !NativeFile
	write(file &NativeFile, data &[]u8) !
	flush(file &NativeFile) !
	temporary_dir(prefix string) !TempDirectory
	temporary_file(directory string) !TemporaryFile
	metadata(path string) !Metadata
	read_dir(path string) ![]DirEntry
	read_text(path string) !string
	create_dir(path string, recursive bool) !
	remove(path string, kind RemoveKind) !
	rename(from string, to string) !
	command(command &Command) !CommandOutput
	notify(entity_id u64)
	emit_up_to_date(entity_id u64)
	prompt(title string, detail string)
	open_url(url string)
	log(level LogLevel, message string)
	set_restart_path(path string)
	kvp_store() Handle
	kvp_get(store &Handle, key string) !OptionalString
	kvp_write(store &Handle, key string, value string) !
	kvp_delete(store &Handle, key string) !
	spawn_notification(task NotificationTask)
	spawn_cleanup(task CleanupTask)
	task_completed(task_id u64)
}
