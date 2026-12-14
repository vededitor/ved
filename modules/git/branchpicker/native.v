// SPDX-License-Identifier: GPL-3.0-or-later
module branchpicker

import sync.arc

pub enum EntityKind {
	workspace
	repository
	picker
	focus
	callback
}

pub struct EntityIdentity implements Copy {
pub:
	id   u64
	kind EntityKind
}

pub struct PickerIdentity implements Copy {
pub:
	picker u64
	focus  u64
}

pub enum SubscriptionKind {
	repository_changes
	picker_dismissal
	picker_observation
}

pub enum OperationKind {
	default_branch
	remote_urls
	create_branch
	create_remote
	delete_branch
	change_branch
}

pub enum NoticeKind {
	focus
	toggle_modal
	notify
	dismiss
	refresh
	refresh_placeholder
	clear_query
	cancel_picker
	toggle_filter_menu
	focus_and_dispatch
	prompt_error
	error_toast
	log_error
}

pub struct Notice implements IClone {
pub:
	kind    NoticeKind
	target  u64
	action  Action
	title   string
	message string
}

pub struct RepositorySnapshot implements IClone {
pub:
	branches   []Branch
	active     []Branch
	error_text Text
}

pub struct Operation implements IClone {
pub:
	kind       OperationKind
	repository u64
	branch     string
	base       Text
	url        string
	force      bool
	is_remote  bool
}

pub struct OperationReply implements IClone {
pub:
	// An outer ! means a dropped receiver/failed entity update. Inner Git errors
	// stay distinct because only those can offer the force-delete retry.
	error_text     Text
	default_branch Text
	remote_urls    map[string]string
}

pub struct Candidate implements IClone {
pub:
	id   int
	text string
}

pub struct FuzzyMatch implements IClone {
pub:
	candidate_id int
	positions    []int
}

pub struct DateStrings implements IClone {
pub:
	relative string
	absolute string
}

// Every callback is a capture-free function for a dependency outside branch_picker.rs.
// Callback state belongs to the native host ID and is destroyed by release_host;
// V FnType fields do not provide ownership destruction for closure captures.
// Returning callbacks resolve the corresponding native await before returning.
pub struct NativeApi {
pub:
	retain_entity               fn (u64, EntityKind, u64) !               = missing_entity
	release_entity              fn (u64, EntityKind, u64)                 = missing_release_entity
	downgrade_entity            fn (u64, EntityKind, u64) !u64            = missing_downgrade
	upgrade_entity              fn (u64, EntityKind, u64) ?u64            = missing_upgrade
	release_weak                fn (u64, u64)                             = missing_release
	release_host                fn (u64)                                  = missing_release_host
	active_repository           fn (u64, u64) ![]EntityIdentity           = missing_active_repo
	repository_snapshot         fn (u64, u64) !RepositorySnapshot         = missing_snapshot
	create_picker               fn (u64, u64, f32, bool) !PickerIdentity  = missing_picker
	subscribe                   fn (u64, u64, u64, SubscriptionKind) !u64 = missing_subscribe
	release_subscription        fn (u64, u64)                                        = missing_release
	notify                      fn (u64, u64, &Notice) !                             = missing_notice
	global_filter               fn (u64) !BranchFilter                               = missing_global_filter
	set_global_filter           fn (u64, BranchFilter) !                             = missing_set_filter
	start_operation             fn (u64, &Operation) !u64                            = missing_start
	await_operation             fn (u64, u64) !OperationReply                        = missing_await
	cancel_task                 fn (u64, u64)                                        = missing_release
	release_task                fn (u64, u64)                                        = missing_release
	detach_task                 fn (u64, u64, DetachedTaskCaptures, &string, bool) ! = missing_detach
	prompt                      fn (u64, &string, &[]string) !int                    = missing_prompt
	select_branch               fn (u64, u64, Branch) ! = missing_select
	fuzzy_match                 fn (u64, &[]Candidate, &string, int) ![]FuzzyMatch = missing_fuzzy
	normalize_branch_name       fn (u64, &string) !string           = missing_normalize
	valid_url                   fn (u64, &string) !bool             = missing_url
	provider_registry_available fn (u64) !bool                      = missing_registry
	provider_icon               fn (u64, &string) !Text             = missing_provider
	timestamp_from_unix         fn (u64, i64) !i64                  = missing_timestamp
	now_utc                     fn (u64) i64                        = missing_now
	format_date                 fn (u64, i64, &string) !DateStrings = missing_date
	picker_hover                fn (u64, u64) !HoverState           = missing_hover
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
		$compile_error('branchpicker requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() {
	core.api.release_host(core.id)
	core.api = NativeApi{}
}

struct EntityCore implements Drop {
	host Host
	kind EntityKind
	id   u64
}

pub struct Entity implements Owned, IClone, Drop {
	core arc.Arc[EntityCore]
}

struct WeakCore implements Drop {
	host  Host
	kind  EntityKind
	token u64
}

pub struct WeakEntity implements Owned, IClone, Drop {
	core arc.Arc[WeakCore]
}

pub fn retain_entity(host &Host, kind EntityKind, id u64) !Entity {
	core := host.core.get()
	core.api.retain_entity(core.id, kind, id)!
	return adopt_entity(host, kind, id)
}

fn adopt_entity(host &Host, kind EntityKind, id u64) Entity {
	return Entity{ core: arc.new(EntityCore{ host: host.clone(), kind: kind, id: id }) }
}

pub fn (entity &Entity) id() u64 { return entity.core.get().id }

pub fn (entity &Entity) kind() EntityKind { return entity.core.get().kind }

pub fn (entity &Entity) clone() Entity { return Entity{ core: entity.core.clone() } }

pub fn (entity &Entity) strong_count() u64 { return entity.core.strong_count() }

pub fn (entity &Entity) downgrade() !WeakEntity {
	lease := entity.core.get()
	core := lease.host.core.get()
	token := core.api.downgrade_entity(core.id, lease.kind, lease.id)!
	return WeakEntity{ core: arc.new(WeakCore{ host: lease.host.clone(), kind: lease.kind, token: token }) }
}

pub fn (weak &WeakEntity) clone() WeakEntity { return WeakEntity{ core: weak.core.clone() } }

pub fn (weak &WeakEntity) upgrade() ?Entity {
	lease := weak.core.get()
	core := lease.host.core.get()
	id := core.api.upgrade_entity(core.id, lease.kind, lease.token) or { return none }
	return adopt_entity(&lease.host, lease.kind, id)
}

@[markused]
pub fn (mut entity Entity) drop() { entity.core.drop() }

@[markused]
fn (mut core EntityCore) drop() {
	host := core.host.core.get()
	host.api.release_entity(host.id, core.kind, core.id)
	core.host.drop()
}

@[markused]
pub fn (mut weak WeakEntity) drop() { weak.core.drop() }

@[markused]
fn (mut core WeakCore) drop() {
	host := core.host.core.get()
	host.api.release_weak(host.id, core.token)
	core.host.drop()
}

pub struct Subscription implements Owned, Drop {
	host Host
	id   u64
mut:
	released bool
}

fn subscribe(host &Host, list_id u64, subject u64, kind SubscriptionKind) !Subscription {
	core := host.core.get()
	id := core.api.subscribe(core.id, list_id, subject, kind)!
	return Subscription{ host: host.clone(), id: id }
}

@[markused]
pub fn (mut subscription Subscription) drop() {
	if subscription.released { return }
	core := subscription.host.core.get()
	core.api.release_subscription(core.id, subscription.id)
	subscription.released = true
	subscription.host.drop()
}

// The detached executor owns its host and exactly the entity captures retained
// by the Rust future. Receiver-only requests do not retain the initiating entity.
pub struct DetachedTaskCaptures implements Owned, Drop {
	host Host
pub mut:
	repositories []Entity
}

@[markused]
pub fn (mut captures DetachedTaskCaptures) drop() {
	captures.repositories = []Entity{}
	captures.host.drop()
}

// Rust create/change/delete futures own a repository capture. Remote creation
// and initial loaders instead own only the receiver returned by Entity.update.
pub struct Task implements Owned, Drop {
	host Host
pub:
	kind   OperationKind
	ticket u64
mut:
	repository_captures []Entity
	complete            bool
	detached            bool
	released            bool
}

fn start_task(host &Host, repository &Entity, operation Operation) !Task {
	core := host.core.get()
	ticket := core.api.start_operation(core.id, &operation)!
	mut captures := []Entity{}
	if operation.kind in [.create_branch, .change_branch, .delete_branch] {
		captures << repository.clone()
	}
	return Task{ host: host.clone(), repository_captures: captures, kind: operation.kind, ticket: ticket }
}

pub fn (mut task Task) wait() !OperationReply {
	if task.released || task.detached || task.complete {
		return error('branch-picker task has already been consumed')
	}
	core := task.host.core.get()
	reply := core.api.await_operation(core.id, task.ticket) or {
		task.complete = true
		task.repository_captures = []Entity{}
		return err
	}
	task.complete = true
	task.repository_captures = []Entity{}
	return reply
}

pub fn (mut task Task) detach(error_title &string, show_details bool) ! {
	if task.released || task.detached || task.complete {
		return error('branch-picker task has already been consumed')
	}
	core := task.host.core.get()
	// The attempted transfer owns cloned captures and the host. Until success,
	// the original task keeps its captures and remains cancellable on failure.
	captures := DetachedTaskCaptures{ host: task.host.clone(), repositories: task.repository_captures.clone() }
	core.api.detach_task(core.id, task.ticket, captures, error_title, show_details)!
	task.detached = true
	task.repository_captures = []Entity{}
}

@[markused]
pub fn (mut task Task) drop() {
	if task.released { return }
	core := task.host.core.get()
	if !task.detached {
		if !task.complete { core.api.cancel_task(core.id, task.ticket) }
		core.api.release_task(core.id, task.ticket)
	}
	task.released = true
	task.repository_captures = []Entity{}
	task.host.drop()
}

fn notice(host &Host, list_id u64, value Notice) ! {
	core := host.core.get()
	core.api.notify(core.id, list_id, &value)!
}

pub fn remote_provider_icons(host &Host, remote_urls &map[string]string) !map[string]string {
	core := host.core.get()
	if !core.api.provider_registry_available(core.id)! { return map[string]string{} }
	mut result := map[string]string{}
	for name, url in remote_urls {
		icon := core.api.provider_icon(core.id, url)!
		if icon.present { result[name] = icon.value.clone() }
	}
	return result
}

fn missing_entity(_ u64, _ EntityKind, _ u64) ! {
	return error('missing GPUI strong-entity retain adapter')
}

fn missing_release_entity(_ u64, _ EntityKind, _ u64) {
	panic('missing GPUI strong-entity release adapter')
}

fn missing_downgrade(_ u64, _ EntityKind, _ u64) !u64 {
	return error('missing GPUI weak-entity adapter')
}

fn missing_upgrade(_ u64, _ EntityKind, _ u64) ?u64 { panic('missing GPUI weak-upgrade adapter') }

fn missing_release(_ u64, _ u64) { panic('missing native resource release adapter') }

fn missing_release_host(id u64) {
	if id != 0 { panic('missing branch-picker host release adapter') }
}

fn missing_active_repo(_ u64, _ u64) ![]EntityIdentity {
	return error('missing Workspace active_repository adapter')
}

fn missing_snapshot(_ u64, _ u64) !RepositorySnapshot {
	return error('missing Repository snapshot adapter')
}

fn missing_picker(_ u64, _ u64, _ f32, _ bool) !PickerIdentity {
	return error('missing Picker constructor adapter')
}

fn missing_subscribe(_ u64, _ u64, _ u64, _ SubscriptionKind) !u64 {
	return error('missing GPUI subscription adapter')
}

fn missing_notice(_ u64, _ u64, _ &Notice) ! { return error('missing GPUI event adapter') }

fn missing_global_filter(_ u64) !BranchFilter {
	return error('missing GPUI GlobalBranchFilter adapter')
}

fn missing_set_filter(_ u64, _ BranchFilter) ! { return error('missing GPUI set_global adapter') }

fn missing_start(_ u64, _ &Operation) !u64 {
	return error('missing Repository asynchronous operation adapter')
}

fn missing_await(_ u64, _ u64) !OperationReply {
	return error('missing asynchronous receiver adapter')
}

fn missing_detach(_ u64, _ u64, captures DetachedTaskCaptures, _ &string, _ bool) ! {
	mut owned := captures
	defer { owned.drop() }
	return error('missing GPUI detached-task adapter')
}

fn missing_prompt(_ u64, _ &string, _ &[]string) !int {
	return error('missing Window prompt adapter')
}

fn missing_select(_ u64, _ u64, _ Branch) ! {
	return error('missing branch selection callback adapter')
}

fn missing_fuzzy(_ u64, _ &[]Candidate, _ &string, _ int) ![]FuzzyMatch {
	return error('missing fuzzy_nucleo::match_strings_async adapter')
}

fn missing_normalize(_ u64, _ &string) !string {
	return error('missing git::normalize_branch_name adapter')
}

fn missing_url(_ u64, _ &string) !bool { return error('missing url::Url parser adapter') }

fn missing_registry(_ u64) !bool { return error('missing GitHostingProviderRegistry adapter') }

fn missing_provider(_ u64, _ &string) !Text {
	return error('missing git provider parser/icon adapter')
}

fn missing_date(_ u64, _ i64, _ &string) !DateStrings {
	return error('missing git_timestamp formatting adapter')
}

fn missing_hover(_ u64, _ u64) !HoverState { return error('missing Picker hover snapshot adapter') }

fn missing_timestamp(_ u64, _ i64) !i64 {
	return error('missing OffsetDateTime Unix conversion adapter')
}

fn missing_now(_ u64) i64 { panic('missing UTC clock adapter') }
