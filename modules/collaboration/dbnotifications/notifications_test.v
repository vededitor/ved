// vtest vflags: -ownership
module dbnotifications

struct KindCursor { mut: rows []KindRow index int }
fn (mut c KindCursor) next() !Maybe[KindRow] {
	if c.index >= c.rows.len { return Maybe[KindRow]{} }
	row := KindRow{c.rows[c.index].id, c.rows[c.index].name.clone()}
	c.index++
	return Maybe[KindRow]{value: row}
}
fn (mut c KindCursor) close() {}
struct ModelCursor { mut: rows []NotificationModel index int }
fn (mut c ModelCursor) next() !Maybe[NotificationModel] {
	if c.index >= c.rows.len { return Maybe[NotificationModel]{} }
	row := c.rows[c.index].clone()
	c.index++
	return Maybe[NotificationModel]{value: row}
}
fn (mut c ModelCursor) close() {}

struct FakeBackend {
mut:
	current NotificationModel = NotificationModel{id: 7, recipient_id: 4, kind: 1, created_at: 123, content: 'body', response: false}
	lookup ?int
	query Query
	inserted int
	deleted ?int
	commits int
	rollbacks int
	errors []string
	new_kinds []string
}
fn (mut b FakeBackend) find_kinds() ![]KindRow { return [KindRow{1, 'Mention'}] }
fn (mut b FakeBackend) insert_kinds(names []string) ! { b.new_kinds = names }
fn (mut b FakeBackend) stream_kinds() !KindRows {
	return KindCursor{rows: [KindRow{1, 'Mention'}, KindRow{2, 'Invite'}, KindRow{3, 'OldUnknown'}]}
}
fn (mut b FakeBackend) begin() !Transaction { return Transaction{9} }
fn (mut b FakeBackend) commit(tx Transaction) ! { assert tx.id == 9; b.commits++ }
fn (mut b FakeBackend) rollback(tx Transaction) { b.rollbacks++ }
fn (mut b FakeBackend) query_notifications(query Query, tx Transaction) !NotificationRows {
	b.query = query
	return ModelCursor{rows: [NotificationModel{id: 3, kind: 1, content: 'new'},
		NotificationModel{id: 2, kind: 999}, NotificationModel{id: 1, kind: 1, content: 'old'}]}
}
fn (mut b FakeBackend) find_notification(query Query, tx Transaction) !Maybe[int] { b.query = query; return Maybe[int]{value: b.lookup} }
fn (mut b FakeBackend) insert_notification(value NewNotification, tx Transaction) !NotificationModel {
	b.inserted++
	return NotificationModel{id: 15, recipient_id: value.recipient_id, kind: value.kind,
		entity_id: value.entity_id, content: value.content.clone(), created_at: 999}
}
fn (mut b FakeBackend) delete_notification(id int, tx Transaction) ! { b.deleted = id }
fn (mut b FakeBackend) update_notification(value NotificationUpdate, tx Transaction) !NotificationModel {
	b.current = NotificationModel{id: value.id, recipient_id: value.recipient_id, kind: b.current.kind,
		created_at: b.current.created_at, is_read: value.is_read,
		response: if response := value.response { response } else { b.current.response },
		content: b.current.content.clone(), entity_id: b.current.entity_id}
	return b.current.clone()
}
fn (mut b FakeBackend) log_conversion_error(message &string) { b.errors << message.clone() }

fn database() Database {
	return Database{all_variant_names: ['Mention', 'Invite'], notification_kinds_by_name: {'Mention': 1},
		notification_kinds_by_id: {1: 'Mention'}}
}

fn test_kind_initialization_and_notification_order() {
	mut db := database()
	mut backend := FakeBackend{}
	db.initialize_notification_kinds(mut backend)!
	assert backend.new_kinds == ['Invite']
	assert db.notification_kinds_by_name['OldUnknown'] == 3
	assert 3 !in db.notification_kinds_by_id
	rows := db.get_notifications(mut backend, 4, 10, 20)!
	assert rows.len == 2
	assert rows[0].id == 1 && rows[1].id == 3
	assert backend.query.recipient_id == 4 && (backend.query.before_id or { -1 }) == 20
	assert backend.query.descending && (backend.query.limit or { u64(0) }) == 10
	assert backend.errors == ['Unknown notification kind']
	assert backend.commits == 1 && backend.rollbacks == 0
}

fn test_duplicate_unread_lookup_and_response_preservation() {
	db := database()
	mut backend := FakeBackend{lookup: 7}
	notification := Notification{kind: 'Mention', content: 'body'}
	assert (db.create_notification(mut backend, 4, notification.clone(), true, Transaction{9})!).value == none
	assert backend.inserted == 0
	assert backend.query.unread_only && backend.query.filter_entity
	assert backend.query.entity_id == none
	first := (db.mark_notification_as_read(mut backend, 4, &notification, Transaction{9})!).value or { panic('missing row') }
	assert !(first.notification.response or { true })
	second := (db.mark_notification_as_read_with_response(mut backend, 4, &notification, true, Transaction{9})!).value or { panic('missing row') }
	assert (second.notification.response or { false })
	assert ((db.remove_notification(mut backend, 4, notification.clone(), Transaction{9})!).value or { -1 }) == 7
	assert (backend.deleted or { -1 }) == 7
	created := (db.create_notification(mut backend, 4, notification.clone(), false, Transaction{9})!).value or { panic('missing insertion') }
	assert created.notification.id == 15 && created.notification.timestamp == 999
	assert !created.notification.is_read && created.notification.response == none
}

fn test_unknown_kind_and_invalid_adapter_failures() {
	db := database()
	if _ := model_to_proto(&db, NotificationModel{kind: 999}) { assert false }
	mut missing := MissingBackend{}
	if _ := db.get_notifications(mut missing, 1, 10, none) { assert false }
	mut backend := FakeBackend{current: NotificationModel{kind: 999}}
	assert db.mark_notification_as_read_by_id(mut backend, 4, 7)!.len == 0
	assert backend.commits == 1
}
