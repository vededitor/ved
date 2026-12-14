// vtest vflags: -ownership
module notificationstore

import sync.arc

struct TestHost {
mut:
	active []arc.Atomic[bool]
	targets []arc.Weak[StoreCore]
	kinds []SubscriptionKind
	pages []NotificationPage
	requests []?u64
	user_ids [][]u64
	fail_users bool
}
fn (mut host TestHost) watch_connection(client_id u64, store arc.Weak[StoreCore]) !Registration {
	assert client_id == 1
	host.targets << store
	token := registration()
	host.active << token.active.clone()
	return token
}
fn (mut host TestHost) subscribe(client_id u64, store arc.Weak[StoreCore], kind SubscriptionKind) !Registration {
	assert client_id == 1
	host.targets << store
	host.kinds << kind
	token := registration()
	host.active << token.active.clone()
	return token
}
fn (mut host TestHost) get_notifications(client_id u64, before ?u64) !NotificationPage {
	assert client_id == 1
	host.requests << before
	if host.pages.len == 0 { return error('missing transport response') }
	return host.pages.pop_left()
}
fn (mut host TestHost) get_users(user_store_id u64, ids []u64) ! {
	assert user_store_id == 2
	host.user_ids << ids
	if host.fail_users { return error('user fetch failed') }
}
fn make_store(mut host TestHost) StoreHandle {
	return new(arc.new(Client{id: 1}), arc.new(UserStore{id: 2}), 3, mut host) or { panic(err) }
}
fn message(id u64, user_id u64, read bool) WireNotification {
	return WireNotification{id: id, notification: ContactRequest{sender_id: user_id}, timestamp: 100, is_read: read}
}
fn entry(id u64, read bool) NotificationEntry {
	return NotificationEntry{id: id, notification: ChannelInvitation{inviter_id: 7, channel_name: 'owned'.to_owned()}, timestamp: 100, is_read: read}
}
fn test_sorted_splice_event_order_and_newest_index() {
	mut host := TestHost{}
	store := make_store(mut host)
	mut context := Context{}
	store.add_notifications([message(10, 1, false), message(20, 2, false), message(30, 3, false)], AddNotificationsOptions{}, mut host, mut context) or { panic(err) }
	assert store.notification_count() == 3
	assert context.events.len == 1
	context.events.clear()
	store.splice_notifications([Change{id: 10}, Change{id: 15, entry: entry(15, false)}, Change{id: 20, entry: entry(20, true)}, Change{id: 40, entry: entry(40, false)}], true, mut context)
	assert context.events.len == 4
	assert context.events[0] is NotificationRemoved
	assert context.events[1] is NotificationRead
	assert context.events[2] is NewNotification
	last := context.events[3]
	if last is NotificationsUpdated {
		assert last.old_range.start == 0 && last.old_range.end == 3 && last.new_count == 4
	} else { assert false }
	assert (store.notification_at(0) or { panic('newest') }).id == 40
	assert (store.notification_at(3) or { panic('oldest') }).id == 15
	assert store.notification_at(4) == none
	store.handle_delete_notification(999, mut context)
	assert store.notification_count() == 4
	store.splice_notifications([]Change{}, false, mut context)
	assert store.notification_count() == 4
}
fn test_pagination_connection_and_loaded_all_empty_page() {
	mut host := TestHost{pages: [NotificationPage{notifications: [message(20, 1, false), message(30, 2, false)]}, NotificationPage{notifications: [message(10, 3, false)], done: true}, NotificationPage{done: true}]}
	store := make_store(mut host)
	mut context := Context{}
	first := store.load_more_notifications(true) or { panic('first load') }
	assert first.before_id == none
	first.run(mut host, mut context) or { panic(err) }
	assert !store.loaded_all() && store.notification_count() == 2
	second := store.load_more_notifications(false) or { panic('second load') }
	assert second.before_id == ?u64(20)
	second.run(mut host, mut context) or { panic(err) }
	assert store.loaded_all() && store.notification_count() == 3
	assert store.load_more_notifications(false) == none
	reconnect := store.handle_connect(mut context) or { panic('reconnect') }
	assert store.notification_count() == 0 && context.notify_count == 1
	reconnect.run(mut host, mut context) or { panic(err) }
	assert store.loaded_all() && store.notification_count() == 0
	store.handle_disconnect(mut context)
	assert context.notify_count == 2
	assert host.requests.len == 3 && host.requests[2] == none
}
fn test_filtering_hydration_and_error_atomicity() {
	mut host := TestHost{}
	store := make_store(mut host)
	mut context := Context{}
	messages := [
		WireNotification{id: 1, notification: ChannelInvitation{inviter_id: 7, channel_name: 'channel'}, timestamp: 0},
		message(2, 8, false),
		WireNotification{id: 3, notification: ContactRequestAccepted{responder_id: 9}, timestamp: 0},
		WireNotification{id: 4, timestamp: 0},
		WireNotification{id: 5, notification: ContactRequest{sender_id: 99}, timestamp: u64(253402300800)},
	]
	store.add_notifications(messages, AddNotificationsOptions{}, mut host, mut context) or { panic(err) }
	assert store.notification_count() == 3 && host.user_ids[0] == [u64(7), 8, 9]
	before := context.events.len
	store.add_notifications([WireNotification{id: 7}], AddNotificationsOptions{clear_old: true, includes_first: true}, mut host, mut context) or { panic(err) }
	assert store.notification_count() == 3 && !store.loaded_all() && context.events.len == before
	host.fail_users = true
	store.add_notifications([message(50, 50, false)], AddNotificationsOptions{clear_old: true}, mut host, mut context) or { assert err.msg() == 'user fetch failed' }
	assert store.notification_count() == 3 && context.events.len == before
	assert timestamp_from_wire(u64(i64(-377705116800))) == ?i64(-377705116800)
	assert timestamp_from_wire(u64(253402300799)) == ?i64(253402300799)
	assert timestamp_from_wire(u64(253402300800)) == none
}
fn replace_global(mut app App, mut host TestHost) {
	old := global(&app) or { panic(err) }
	init(mut app, arc.new(Client{id: 1}), arc.new(UserStore{id: 2}), mut host) or { panic(err) }
	assert old.notification_count() == 0
	assert host.active[0].load() && host.active[1].load() && host.active[2].load()
}
fn short_lived_store(mut host TestHost) arc.Weak[StoreCore] {
	mut app := App{}
	init(mut app, arc.new(Client{id: 1}), arc.new(UserStore{id: 2}), mut host) or { panic(err) }
	store := global(&app) or { panic(err) }
	return store.downgrade()
}
fn test_global_clone_retains_real_store_and_cancels_at_last_drop() {
	mut host := TestHost{}
	mut app := App{}
	init(mut app, arc.new(Client{id: 1}), arc.new(UserStore{id: 2}), mut host) or { panic(err) }
	replace_global(mut app, mut host)
	assert !host.active[0].load() && !host.active[1].load() && !host.active[2].load()
	assert host.targets[0].upgrade() == none
	assert host.active[3].load() && host.active[4].load() && host.active[5].load()
	weak := short_lived_store(mut host)
	assert weak.upgrade() == none
	assert !host.active[6].load() && !host.active[7].load() && !host.active[8].load()
}
fn expired_task(mut host TestHost) LoadTask {
	store := make_store(mut host)
	return store.load_more_notifications(true) or { panic('task') }
}
fn test_dropped_store_and_summary_dimensions() {
	mut host := TestHost{}
	task := expired_task(mut host)
	mut context := Context{}
	task.run(mut host, mut context) or { assert err.msg() == 'Notification store was dropped while loading notifications' }
	assert host.requests.len == 0
	value := entry(7, false)
	summary := value.summary()
	mut aggregate := zero_summary()
	aggregate.add_summary(&summary)
	assert aggregate.max_id == 7 && aggregate.count == 1
	mut id := zero_notification_id()
	id.add_summary(&summary)
	mut count := zero_count()
	count.add_summary(&summary)
	assert id.value == 7 && count.value == 1
}
