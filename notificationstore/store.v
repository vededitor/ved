// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/notifications/src/notification_store.rs.
module notificationstore

import sync.arc

pub struct Client implements Copy { pub: id u64 }
pub struct UserStore implements Copy { pub: id u64 }
pub struct ChannelInvitation implements IClone {
pub:
	inviter_id u64
	channel_id u64
	channel_name string
}
pub struct ContactRequest implements Copy { pub: sender_id u64 }
pub struct ContactRequestAccepted implements Copy { pub: responder_id u64 }
pub type Notification = ChannelInvitation | ContactRequest | ContactRequestAccepted
pub struct NotificationEntry implements IClone {
pub:
	id u64
	notification Notification
	timestamp i64
	is_read bool
	response ?bool
}
pub struct Range implements Copy { pub: start int end int }
pub struct NotificationsUpdated implements Copy { pub: old_range Range new_count int }
pub struct NewNotification implements Owned { pub: entry NotificationEntry }
pub struct NotificationRemoved implements Owned { pub: entry NotificationEntry }
pub struct NotificationRead implements Owned { pub: entry NotificationEntry }
pub type NotificationEvent = NewNotification | NotificationRead | NotificationRemoved | NotificationsUpdated
pub struct Context {
pub mut:
	events []NotificationEvent
	notify_count int
}
pub fn (mut context Context) emit(event NotificationEvent) { context.events << event }
pub fn (mut context Context) notify() { context.notify_count++ }

// Decoding the protobuf transport is an external rpc adapter. The source's
// filter_map sees a missing payload for an unknown/malformed notification.
pub struct WireNotification implements IClone {
pub:
	id u64
	notification ?Notification
	timestamp u64
	is_read bool
	response ?bool
}
pub struct NotificationPage implements Owned {
pub:
	notifications []WireNotification
	done bool
}
pub enum SubscriptionKind { new_notification delete_notification }
// The host retains a clone of active and unregisters/stops the subscription or
// connection watcher once this RAII owner is dropped. The host's Weak store
// identity never keeps the store alive.
pub struct Registration implements Drop {
pub:
	active arc.Atomic[bool]
}
pub fn registration() Registration { return Registration{active: arc.new_atomic(true)} }
@[markused]
fn (mut token Registration) drop() {
	token.active.store(false)
	token.active.drop()
}
pub interface Host {
mut:
	watch_connection(client_id u64, store arc.Weak[StoreCore]) !Registration
	subscribe(client_id u64, store arc.Weak[StoreCore], kind SubscriptionKind) !Registration
	get_notifications(client_id u64, before_id ?u64) !NotificationPage
	get_users(user_store_id u64, ids []u64) !
}
// Shared entity storage uses the same locked Arc pattern as the existing GPUI
// port. The last strong handle owns destruction of subscriptions and contents.
pub struct StoreCore implements Owned, Drop {
	id u64
	state shared NotificationStore
}
struct NotificationStore implements Owned {
	client arc.Arc[Client]
	user_store arc.Arc[UserStore]
mut:
	watch_connection []Registration
	subscriptions []Registration
	notifications []NotificationEntry
	loaded_all_notifications bool
}
@[markused]
fn (mut core StoreCore) drop() {
	lock core.state {
		core.state.watch_connection.clear()
		core.state.subscriptions.clear()
		core.state.notifications.clear()
		core.state.client.drop()
		core.state.user_store.drop()
	}
}
pub struct StoreHandle implements Owned {
	core arc.Arc[StoreCore]
}
pub fn (handle &StoreHandle) clone() StoreHandle { return StoreHandle{core: handle.core.clone()} }
pub fn (handle &StoreHandle) downgrade() arc.Weak[StoreCore] { return handle.core.downgrade() }
pub fn (handle &StoreHandle) strong_count() u64 { return handle.core.strong_count() }
pub fn upgrade(target &arc.Weak[StoreCore]) ?StoreHandle {
	core := target.upgrade() or { return none }
	return StoreHandle{core: core}
}
pub struct App {
mut:
	stores []StoreHandle
	next_id u64 = 1
}
pub fn init(mut app App, client arc.Arc[Client], user_store arc.Arc[UserStore], mut host Host) ! {
	id := app.next_id
	app.next_id++
	store := new(client, user_store, id, mut host)!
	app.stores = [store]
}
pub fn global(app &App) !StoreHandle {
	if app.stores.len == 0 { return error('notification store is not initialized') }
	return app.stores[0].clone()
}
pub fn new(client arc.Arc[Client], user_store arc.Arc[UserStore], id u64, mut host Host) !StoreHandle {
	client_id := client.get().id
	shared state := NotificationStore{client: client, user_store: user_store}
	handle := StoreHandle{core: arc.new(StoreCore{id: id, state: state})}
	watcher := host.watch_connection(client_id, handle.core.downgrade())!
	first := host.subscribe(client_id, handle.core.downgrade(), .new_notification)!
	second := host.subscribe(client_id, handle.core.downgrade(), .delete_notification)!
	core := handle.core.get()
	lock core.state {
		core.state.watch_connection << watcher
		core.state.subscriptions << first
		core.state.subscriptions << second
	}
	return handle
}
pub fn (store &StoreHandle) notification_count() int {
	core := store.core.get()
	rlock core.state { return core.state.notifications.len }
}
// Get the nth newest notification.
// A detached owned snapshot is returned so no borrow can escape the shared lock.
pub fn (store &StoreHandle) notification_at(index int) ?NotificationEntry {
	core := store.core.get()
	rlock core.state {
		if index < 0 || index >= core.state.notifications.len { return none }
		return core.state.notifications[core.state.notifications.len - 1 - index].clone()
	}
}
pub fn (store &StoreHandle) loaded_all() bool {
	core := store.core.get()
	rlock core.state { return core.state.loaded_all_notifications }
}
pub struct LoadTask implements Owned {
	store arc.Weak[StoreCore]
	client arc.Arc[Client]
pub:
	before_id ?u64
	clear_old bool
}
pub fn (store &StoreHandle) load_more_notifications(clear_old bool) ?LoadTask {
	core := store.core.get()
	rlock core.state {
		if core.state.loaded_all_notifications && !clear_old { return none }
		mut before_id := ?u64(none)
		if !clear_old && core.state.notifications.len > 0 { before_id = core.state.notifications[0].id }
		return LoadTask{store: store.core.downgrade(), client: core.state.client.clone(), before_id: before_id, clear_old: clear_old}
	}
}
pub fn (task LoadTask) run(mut host Host, mut context Context) ! {
	run_load_task(task, mut host, mut context)!
}
fn run_load_task(task LoadTask, mut host Host, mut context Context) ! {
	owner := task.store.upgrade() or { return error('Notification store was dropped while loading notifications') }
	store := StoreHandle{core: owner}
	page := host.get_notifications(task.client.get().id, task.before_id)!
	core := store.core.get()
	lock core.state { core.state.loaded_all_notifications = page.done }
	store.add_notifications(page.notifications, AddNotificationsOptions{clear_old: task.clear_old, includes_first: page.done}, mut host, mut context)!
}
pub fn (store &StoreHandle) handle_connect(mut context Context) ?LoadTask {
	core := store.core.get()
	lock core.state { core.state.notifications.clear() }
	context.notify()
	return store.load_more_notifications(true)
}
pub fn (_ &StoreHandle) handle_disconnect(mut context Context) { context.notify() }
pub fn (app &App) connection_status(connected bool, mut context Context) ?LoadTask {
	if app.stores.len == 0 { return none }
	if connected { return app.stores[0].handle_connect(mut context) }
	app.stores[0].handle_disconnect(mut context)
	return none
}
pub fn (store &StoreHandle) handle_new_notification(message ?WireNotification, mut host Host, mut context Context) ! {
	mut messages := []WireNotification{}
	if entry := message { messages << entry.clone() }
	store.add_notifications(messages, AddNotificationsOptions{is_new: true}, mut host, mut context)!
}
pub fn (store &StoreHandle) handle_delete_notification(id u64, mut context Context) {
	store.splice_notifications([Change{id: id}], false, mut context)
}
pub struct AddNotificationsOptions implements Copy {
pub:
	is_new bool
	clear_old bool
	includes_first bool
}
// time::OffsetDateTime's standard year range is -9999..9999. The u64 -> i64
// cast preserves the wire conversion used by the source before range checking.
pub fn timestamp_from_wire(raw u64) ?i64 {
	value := i64(raw)
	if value < i64(-377705116800) || value > i64(253402300799) { return none }
	return value
}
pub fn (store &StoreHandle) add_notifications(messages []WireNotification, options AddNotificationsOptions, mut host Host, mut context Context) ! {
	mut entries := []NotificationEntry{}
	for message in messages {
		timestamp := timestamp_from_wire(message.timestamp) or { continue }
		notification := message.notification or { continue }
		entries << NotificationEntry{id: message.id, notification: notification, timestamp: timestamp, is_read: message.is_read, response: message.response}
	}
	if entries.len == 0 { return }
	mut user_ids := []u64{cap: entries.len}
	for entry in entries {
		match entry.notification {
			ChannelInvitation { user_ids << entry.notification.inviter_id }
			ContactRequest { user_ids << entry.notification.sender_id }
			ContactRequestAccepted { user_ids << entry.notification.responder_id }
		}
	}
	core := store.core.get()
	mut user_store_id := u64(0)
	rlock core.state { user_store_id = core.state.user_store.get().id }
	host.get_users(user_store_id, user_ids)!
	lock core.state { core.state.commit_notifications(entries, options, mut context) }
}
fn (mut store NotificationStore) commit_notifications(entries []NotificationEntry, options AddNotificationsOptions, mut context Context) {
	if options.clear_old {
		context.emit(NotificationsUpdated{old_range: Range{end: store.notifications.len}})
		store.notifications = []NotificationEntry{}
		store.loaded_all_notifications = false
	}
	if options.includes_first { store.loaded_all_notifications = true }
	mut changes := []Change{cap: entries.len}
	for entry in entries { changes << Change{id: entry.id, entry: entry.clone()} }
	store.splice_notifications(changes, options.is_new, mut context)
}
pub struct Change implements Owned {
pub:
	id u64
	entry ?NotificationEntry
}
// Linear storage adapter for SumTree. The cursor, splice ranges, ordering and
// event rules are identical; tree balancing is a missing sibling concern.
pub fn (store &StoreHandle) splice_notifications(changes []Change, is_new bool, mut context Context) {
	core := store.core.get()
	lock core.state { core.state.splice_notifications(changes, is_new, mut context) }
}
fn (mut store NotificationStore) splice_notifications(changes []Change, is_new bool, mut context Context) {
	mut cursor := 0
	mut result := []NotificationEntry{}
	mut old_start := 0
	for index, change in changes {
		for cursor < store.notifications.len && store.notifications[cursor].id < change.id {
			result << store.notifications[cursor].clone()
			cursor++
		}
		if index == 0 { old_start = cursor }
		if cursor < store.notifications.len {
			if store.notifications[cursor].id == change.id {
				old := &store.notifications[cursor]
				cursor++
				if entry := change.entry {
					if entry.is_read { context.emit(NotificationRead{entry: entry.clone()}) }
				} else { context.emit(NotificationRemoved{entry: old.clone()}) }
			}
		} else if entry := change.entry {
			if is_new { context.emit(NewNotification{entry: entry.clone()}) }
		}
		if entry := change.entry { result << entry.clone() }
	}
	old_end := cursor
	new_count := result.len - old_start
	for cursor < store.notifications.len {
		result << store.notifications[cursor].clone()
		cursor++
	}
	store.notifications = result
	context.emit(NotificationsUpdated{old_range: Range{start: old_start, end: old_end}, new_count: new_count})
}
pub struct NotificationSummary implements Copy {
pub mut:
	max_id u64
	count int
}
pub struct NotificationId implements Copy { pub mut: value u64 }
pub struct Count implements Copy { pub mut: value int }
pub fn (entry &NotificationEntry) summary() NotificationSummary { return NotificationSummary{max_id: entry.id, count: 1} }
pub fn zero_summary() NotificationSummary { return NotificationSummary{} }
pub fn (mut summary NotificationSummary) add_summary(other &NotificationSummary) {
	if other.max_id > summary.max_id { summary.max_id = other.max_id }
	summary.count += other.count
}
pub fn zero_notification_id() NotificationId { return NotificationId{} }
pub fn (mut id NotificationId) add_summary(summary &NotificationSummary) {
	$if debug { assert summary.max_id > id.value }
	id.value = summary.max_id
}
pub fn zero_count() Count { return Count{} }
pub fn (mut count Count) add_summary(summary &NotificationSummary) { count.value += summary.count }
