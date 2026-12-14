// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/activity_indicator/src/activity_indicator.rs.
module activityindicator

import sync.arc

pub const git_operation_delay_ms = i64(0)
pub const deferred_scan_message_timeout_ms = i64(10000)
pub const max_message_len = 50

pub struct NativeLease implements Drop {
pub:
 id u64
 release fn (u64) @[required]
 releases arc.Atomic[int] @[required]
}
fn (mut lease NativeLease) drop() { lease.release(lease.id); lease.releases.add(1); lease.releases.drop() }
pub struct Entity implements IClone {
 owner arc.Arc[NativeLease] @[required]
}
pub fn new_entity(id u64, release fn (u64), counter arc.Atomic[int]) Entity {
 return Entity{owner: arc.new(NativeLease{id: id, release: release, releases: counter})}
}
pub fn (entity &Entity) clone() Entity { return Entity{owner: entity.owner.clone()} }
pub fn (entity &Entity) id() u64 { return entity.owner.get().id }
pub fn (entity &'a Entity) lease['a]() &'a NativeLease { return entity.owner.get() }
pub struct WeakEntity { owner arc.Weak[NativeLease] @[required] }
pub fn (entity &Entity) downgrade() WeakEntity { return WeakEntity{owner: entity.owner.downgrade()} }
pub fn (weak &WeakEntity) clone() WeakEntity { return WeakEntity{owner: weak.owner.clone()} }
pub fn (weak &WeakEntity) upgrade() ?Entity {
 owner := weak.owner.upgrade() or { return none }
 return Entity{owner: owner}
}

pub enum BinaryStatus { none checking_for_update downloading starting stopping stopped failed }
pub enum Health { ok warning error }
pub enum StatusKind { binary health }
pub struct ServerStatus implements IClone {
pub:
 name string
 kind StatusKind
 binary BinaryStatus
 health Health
 message ?string
}
pub fn (status &ServerStatus) clone() ServerStatus {
 mut message := ?string(none)
 if value := status.message { message = value.clone() }
 return ServerStatus{name: status.name.clone(), kind: status.kind, binary: status.binary, health: status.health, message: message}
}
// None binary/health fields represent unknown protobuf enum values. The bridge
// performs protobuf decoding; this module preserves its validation/early exits.
pub struct IncomingStatus {
pub:
 kind ?StatusKind
 binary ?BinaryStatus
 health ?Health
 message ?string
}
pub struct Progress implements IClone {
pub:
 token ProgressToken
 title ?string
 message ?string
 percentage ?u32
 last_update_at i64
 is_cancellable bool
}
pub struct ServerProgress {
pub:
 server_id u64
 pending []Progress
}
pub struct PendingWork['a] {
pub:
 language_server_id u64
 progress_token &'a ProgressToken
 progress &'a Progress
}
pub struct PendingWorkSet['a] {
 snapshot &'a Snapshot
pub:
 items []PendingWork['a]
}

pub struct Job implements IClone {
pub:
 id u64
 start_ms i64
 message string
}
pub fn (job &Job) clone() Job { return Job{id: job.id, start_ms: job.start_ms, message: job.message.clone()} }
pub enum JobEventKind { started updated completed }
pub struct JobEvent {
pub:
 kind JobEventKind
 job Job
}
pub struct DebugSession {
pub:
 started bool
 adapter string
 label ?string
}
pub struct Worktree {
pub:
 deferred_dirs int
 local bool
 file_scan_depth ?int
}
pub enum ExtensionOperation { install upgrade remove }
pub struct ExtensionJob {
pub:
 id string
 operation ExtensionOperation
}
@[heap]
pub struct Snapshot {
pub:
 now_ms i64
 environment_errors []string
 servers []ServerProgress
 debug_sessions []DebugSession
 git_job ?Job
 formatting_failure ?string
 extension_operations []ExtensionJob
 visible_worktrees []Worktree
}

pub enum ProjectEvent { worktree_added worktree_removed worktree_updated_entries other }
pub enum EventKind { show_status }
pub struct Event {
pub:
 kind EventKind
 server_name string
 status string
}

pub type ProgressToken = i32 | string
pub fn (token &ProgressToken) text() string {
 return match token { i32 { token.str() } string { token.clone() } }
}
pub fn (token &ProgressToken) clone() ProgressToken {
 return match token { i32 { token } string { token.clone() } }
}

pub enum TaskState { pending completed failed }
pub struct BufferPoll {
pub:
 state TaskState
 buffer ?Entity
 message string
}

pub interface Host {
mut:
 resource(kind string) Entity
 subscribe(project &Entity, kind string, indicator WeakEntity) Entity
 timer(timeout_ms i64, indicator WeakEntity) Entity
 notify()
 pop_environment_error(project &Entity)
 reset_formatting_failure(project &Entity)
 open_log()
 emit(event Event)
 begin_create_buffer(project &Entity) Entity
 poll_buffer(request &Entity) BufferPoll
 edit_buffer(buffer &Entity, start int, end int, text string)
 set_buffer_read_only(buffer &Entity)
 create_editor(buffer Entity, read_only bool) Entity
 add_to_active_pane(workspace &Entity, editor Entity, focus bool)
 cancel_language_server_work(project &Entity, server_id u64, token ProgressToken)
 hide_context_menu()
}

pub enum DeferredScanState { undetected pending shown dismissed }
pub enum ActivityIcon { loading_spinner warning download info }
pub enum ClickKind { environment clear_statuses show_error formatting clear_health dismiss_formatting dismiss_scan }
pub struct ClickAction {
pub:
 kind ClickKind
 server_names []string
}
pub struct Content {
pub:
 icon ActivityIcon
 message string
 on_click ?arc.Arc[ClickAction]
 tooltip_message ?string
}

pub struct Button {
pub:
 id string = 'activity-indicator-trigger'
 label string
 label_size string = 'small'
 tab_index int
 loading bool
 icon ?ActivityIcon
 icon_size string = 'small'
 icon_color string = 'muted'
 tooltip ?string
 click ?arc.Arc[ClickAction]
 listener ?WeakEntity
}
pub struct MenuFactory { indicator WeakEntity @[required] }
pub struct View {
pub:
 id string = 'activity-indicator'
 layout string = 'h_flex'
 actions []string = ['show_error_message', 'dismiss_message']
 popover_id string = 'activity-indicator-popover'
 anchor string = 'bottom_left'
 trigger ?Button
 menu ?MenuFactory
 listener ?WeakEntity
}
pub struct CancelAction {
 indicator WeakEntity @[required]
 server_id u64
 token ProgressToken
}
pub struct MenuEntry {
pub:
 title string
 icon string
 icon_color string = 'muted'
 icon_size string = 'small'
 layout string = 'h_flex'
 width string = 'full'
 gap int = 1
 cancel ?CancelAction
}
pub struct Menu {
pub:
 entries []MenuEntry
}

pub fn (content &Content) callback() ?arc.Arc[ClickAction] {
 if callback := content.on_click { return callback.clone() }
 return none
}

pub fn (entry &MenuEntry) cancel_action() ?CancelAction {
 if action := entry.cancel {
  return CancelAction{indicator: action.indicator.clone(), server_id: action.server_id, token: action.token.clone()}
 }
 return none
}

pub fn (mut entity Entity) release() { entity.owner.drop() }

pub fn (view &View) button() ?Button {
 if button := view.trigger {
  mut tooltip := ?string(none)
  if text := button.tooltip { tooltip = text.clone() }
  mut callback := ?arc.Arc[ClickAction](none)
  if action := button.click { callback = action.clone() }
  mut listener := ?WeakEntity(none)
  if weak := button.listener { listener = weak.clone() }
  return Button{id: button.id.clone(), label: button.label.clone(), label_size: button.label_size.clone(),
   tab_index: button.tab_index, loading: button.loading, icon: button.icon, icon_size: button.icon_size.clone(),
   icon_color: button.icon_color.clone(), tooltip: tooltip, click: callback, listener: listener}
 }
 return none
}

pub fn (view &View) menu_factory() ?MenuFactory {
 if menu := view.menu { return MenuFactory{indicator: menu.indicator.clone()} }
 return none
}
