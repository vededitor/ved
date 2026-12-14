// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdateui

import sync.arc

// Typed GPUI/native capability adapters. Handles retain native entities exactly
// while owned; weak callbacks never keep a workspace alive. The host supplies
// the actual release callback rather than an artificial reference counter.
pub enum HandleKind { workspace updater client language_request language project language_registry buffer_request buffer multibuffer editor preview focus flag_read }
pub struct NativeHandle implements Drop {
pub:
	id u64
	kind HandleKind
	release fn (u64) @[required]
}
pub fn (mut native NativeHandle) drop() { native.release(native.id) }

pub struct Handle implements Drop { owner arc.Arc[NativeHandle] @[required] }
pub fn new_handle(id u64, kind HandleKind, release fn (u64)) Handle { return Handle{arc.new(NativeHandle{id, kind, release})} }
pub fn (handle &Handle) clone() Handle { return Handle{handle.owner.clone()} }
pub fn (handle &Handle) id() u64 { return handle.owner.get().id }
pub fn (handle &'a Handle) native['a]() &'a NativeHandle { return handle.owner.get() }
pub fn (handle &Handle) downgrade() WeakHandle { return WeakHandle{handle.owner.downgrade()} }
@[markused]
pub fn (mut handle Handle) drop() { handle.owner.drop() }

pub struct WeakHandle implements Drop { owner arc.Weak[NativeHandle] @[required] }
pub fn (weak &WeakHandle) clone() WeakHandle { return WeakHandle{weak.owner.clone()} }
pub fn (weak &WeakHandle) upgrade() ?Handle { return Handle{weak.owner.upgrade()?} }
@[markused]
pub fn (mut weak WeakHandle) drop() { weak.owner.drop() }

// Detached Rust tasks/subscriptions are retained by Application until the
// operation completes or the application cancels them during destruction.
pub struct NativeLease implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub enum ReleaseChannel { stable preview nightly dev }
pub fn (channel ReleaseChannel) dev_name() string { return match channel { .stable { 'stable' } .preview { 'preview' } .nightly { 'nightly' } .dev { 'dev' } } }
pub fn (channel ReleaseChannel) display_name() string { return match channel { .stable { 'Zed' } .preview { 'Zed Preview' } .nightly { 'Zed Nightly' } .dev { 'Zed Dev' } } }

pub struct Version implements IClone {
pub:
	major u64
	minor u64
	patch u64
	pre string
	build string
}
pub fn (version &Version) str() string {
	pre := if version.pre.len > 0 { '-' + version.pre } else { '' }
	build := if version.build.len > 0 { '+' + version.build } else { '' }
	return '${version.major}.${version.minor}.${version.patch}${pre}${build}'
}
pub fn (version &Version) release() Version { return Version{major: version.major, minor: version.minor, patch: version.patch} }

pub enum WorkspaceAction { view_release_notes_locally show_update_notification }
pub enum TaskKind { release_notes update_notification clear_notification_flag }
pub enum NotificationKind { announcement message }
pub enum MarkdownPreviewMode { default_mode }
pub enum Click { primary secondary dismiss }
pub enum ErrorSeverity { error }
pub enum ErrorActionKind { link dismiss }
pub struct ErrorAction implements IClone { pub: kind ErrorActionKind label string url string }

pub struct HttpResponse implements IClone { pub: body []u8 read_error ?string }
pub struct BodyRead implements IClone { pub: bytes []u8 error_message ?string }

// Asynchronous native calls are split into request handles and completion
// operations. run_pending is the host event-loop entry point after scheduling;
// request contexts and callback captures stay owned by Application meanwhile.
pub interface Host {
mut:
	channel() ReleaseChannel
	app_version() Version
	release_notes_url() ?string
	updater() ?Handle
	current_version(updater &Handle) Version
	disable_ai() bool
	announcement_dismissed(key &string) bool
	set_announcement_dismissed(key &string, dismissed bool)
	observe_workspaces() NativeLease
	register_action(workspace &Handle, action WorkspaceAction)
	spawn_task(kind TaskKind) NativeLease
	client() Handle
	build_url(client &Handle, path &string) string
	request_markdown_language(workspace &Handle) Handle
	await_markdown_language(request &Handle) !Handle
	get_release_notes(client &Handle, url &string, follow_redirects bool) !HttpResponse
	read_response_body(response HttpResponse) BodyRead
	project_for_workspace(workspace &Handle) !Handle
	project_languages(project &Handle) Handle
	request_buffer(project &Handle, language ?Handle, project_searchable bool) Handle
	await_buffer(request &Handle) !Handle
	edit_buffer(buffer &Handle, text string)
	singleton_buffer(buffer Handle, title string) Handle
	begin_workspace_update(workspace &Handle) !
	create_editor(buffer Handle, project Handle) Handle
	create_preview(mode MarkdownPreviewMode, editor Handle, workspace WeakHandle, language_registry Handle) Handle
	add_item_to_active_pane(workspace &Handle, preview Handle, position ?int, activate bool)
	notify(workspace &Handle)
	show_error(workspace &Handle, error ReleaseNotesError)
	open_url(url &string)
	log_error(message &string)
	telemetry(event &string)
	focus_handle() Handle
	workspaces() []Handle
	show_notification(workspace &Handle, id u64, kind NotificationKind) NativeLease
	emit_dismiss(id u64)
	request_notification_flag(updater &Handle) Handle
	await_notification_flag(request &Handle) !bool
	begin_app_update() bool
	clear_notification_flag(updater &Handle) !
}
