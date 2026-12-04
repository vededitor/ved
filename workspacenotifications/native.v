// SPDX-License-Identifier: GPL-3.0-or-later
// Real shared native owners and typed external services for notifications.rs.
module workspacenotifications

import sync.arc

pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	kind    string
	release fn (&NativeResource) = empty_release
}

fn empty_release(_ &NativeResource) {}

pub fn (mut value NativeResource) drop() {
	value.release(&value)
	unsafe { value.kind.free() }
}

pub struct Native implements Owned, IClone, Drop {
	owner arc.Arc[NativeResource]
}

pub fn native(resource NativeResource) Native { return Native{ owner: arc.new(resource) } }

pub fn (value &Native) clone() Native { return Native{ owner: value.owner.clone() } }

pub fn (value &'a Native) resource['a]() &'a NativeResource { return value.owner.get() }

pub fn (value &Native) strong_count() u64 { return value.owner.strong_count() }

pub fn (mut value Native) drop() { value.owner.drop() }

pub struct WeakNative implements Owned, IClone, Drop {
	owner arc.Weak[NativeResource]
}

pub fn (value &Native) downgrade() WeakNative {
	return WeakNative{ owner: value.owner.downgrade() }
}

pub fn (value &WeakNative) clone() WeakNative { return WeakNative{ owner: value.owner.clone() } }

pub fn (value &WeakNative) upgrade() ?Native {
	if owner := value.owner.upgrade() { return Native{ owner: owner } }
	return none
}

pub fn (mut value WeakNative) drop() { value.owner.drop() }

pub enum EffectKind {
	notify
	emit_dismiss
	emit_suppress
	request_animation_frame
	open_url
	open_url_or_file
	dispatch_action
	log_error
	copy_text
}

pub struct Effect implements Owned, Drop {
pub mut:
	kind      EffectKind
	target    u64
	window_id u64
	text      string
	actions   []Action
}

pub enum CreateKind {
	focus
	scroll
	markdown
	message_entity
	prompt_entity
}

pub struct CreateRequest implements Owned, Drop {
pub mut:
	kind      CreateKind
	text      string
	window_id u64
}

pub enum TaskStatus {
	pending
	ready
	failed
}

pub struct TaskReply implements Owned, Drop {
pub mut:
	status     TaskStatus
	values     []Native
	error_info ErrorInfo
}

pub enum ObservationKind {
	dismiss
	suppress
}

pub enum NotificationScope {
	workspace
	application
}

pub struct Observation implements Owned, Drop {
pub mut:
	kind         ObservationKind
	scope        NotificationScope
	id           NotificationId
	notification []arc.Weak[NotificationEntity]
	workspace    []arc.Weak[Workspace]
}

pub struct Backend implements Owned, IClone, Drop {
pub mut:
	window_available     fn (&NativeResource, u64) !bool            = missing_window_available
	settings             fn (&NativeResource) !NotificationSettings = missing_settings
	resource             Native = native(NativeResource{ kind: 'unavailable' })
	effect               fn (&NativeResource, &Effect) !                   = missing_effect
	create               fn (&NativeResource, &CreateRequest) !Native      = missing_create
	observe              fn (&NativeResource, &Observation) !Native        = missing_observe
	now                  fn (&NativeResource) !u64                         = missing_now
	timer                fn (&NativeResource, u64) !Native                 = missing_timer
	poll                 fn (&NativeResource, &Native) !TaskReply          = missing_poll
	respond              fn (&NativeResource, &PromptRequest, int) !Native = missing_respond
	prompt               fn (&NativeResource, &ErrorPrompt) !Native        = missing_prompt
	workspace_for_window fn (&NativeResource, u64) ![]arc.Weak[Workspace]  = missing_workspace
	schedule_response    fn (&NativeResource, &PromptResponse) !           = missing_schedule_response
	schedule_task        fn (&NativeResource, &NotifyTask) !               = missing_schedule_task
	schedule_deferred    fn (&NativeResource, &DeferredAppOperation) !     = missing_deferred
}

fn missing_effect(_ &NativeResource, _ &Effect) ! {
	return error('GPUI notification effect adapter unavailable')
}

fn missing_create(_ &NativeResource, _ &CreateRequest) !Native {
	return error('GPUI notification resource construction adapter unavailable')
}

fn missing_observe(_ &NativeResource, _ &Observation) !Native {
	return error('GPUI notification subscription adapter unavailable')
}

fn missing_now(_ &NativeResource) !u64 { return error('monotonic Instant adapter unavailable') }

fn missing_timer(_ &NativeResource, _ u64) !Native {
	return error('GPUI timer task adapter unavailable')
}

fn missing_poll(_ &NativeResource, _ &Native) !TaskReply {
	return error('native task polling adapter unavailable')
}

fn missing_respond(_ &NativeResource, _ &PromptRequest, _ int) !Native {
	return error('LanguageServerPromptRequest.respond adapter unavailable')
}

fn missing_prompt(_ &NativeResource, _ &ErrorPrompt) !Native {
	return error('native window error prompt adapter unavailable')
}

fn missing_workspace(_ &NativeResource, _ u64) ![]arc.Weak[Workspace] {
	return error('Workspace.for_window adapter unavailable')
}

fn missing_schedule_response(_ &NativeResource, _ &PromptResponse) ! {
	return error('GPUI response continuation scheduler unavailable')
}

fn missing_schedule_task(_ &NativeResource, _ &NotifyTask) ! {
	return error('GPUI notification continuation scheduler unavailable')
}

fn missing_deferred(_ &NativeResource, _ &DeferredAppOperation) ! {
	return error('GPUI deferred app callback scheduler unavailable')
}

pub fn backend(value Backend) arc.Arc[Backend] { return arc.new(value) }

pub fn (host &Backend) perform(effect Effect) ! {
	mut owned := effect
	defer { owned.drop() }
	host.effect(host.resource.resource(), &owned)!
}

pub fn (host &Backend) construct(request CreateRequest) !Native {
	mut owned := request
	defer { owned.drop() }
	return host.create(host.resource.resource(), &owned)!
}

pub fn (host &Backend) subscribe(request Observation) !Native {
	mut owned := request
	defer { owned.drop() }
	return host.observe(host.resource.resource(), &owned)!
}

pub fn (host &Backend) clock() !u64 { return host.now(host.resource.resource())! }

pub fn (host &Backend) start_timer(duration_ns u64) !Native {
	return host.timer(host.resource.resource(), duration_ns)!
}

fn missing_settings(_ &NativeResource) !NotificationSettings {
	return error('ProjectSettings notification adapter unavailable')
}

fn missing_window_available(_ &NativeResource, _ u64) !bool {
	return error('native window update adapter unavailable')
}
