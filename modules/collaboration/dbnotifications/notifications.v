// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/collab/src/db/queries/notifications.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 984).
module dbnotifications

pub struct Notification implements IClone {
pub:
	kind string
	content string
	entity_id ?u64
}

pub struct ProtoNotification implements IClone {
pub:
	id u64
	kind string
	timestamp u64
	is_read bool
	response ?bool
	content string
	entity_id ?u64
}

pub struct NotificationModel implements IClone {
pub:
	id int
	recipient_id int
	kind int
	created_at i64
	is_read bool
	response ?bool
	content string
	entity_id ?int
}

pub struct KindRow {
pub:
	id int
	name string
}

pub struct Delivery {
pub:
	recipient_id int
	notification ProtoNotification
}

pub struct Transaction {
pub:
	id u64
}

// V represents Result<Option<T>> with a result whose payload owns the option.
pub struct Maybe[T] {
pub:
	value ?T
}

pub struct Query {
pub:
	recipient_id int
	before_id ?int
	unread_only bool
	kind ?int
	// A specified entity comparison can be SQL IS NULL rather than equality.
	filter_entity bool
	entity_id ?u64
	descending bool
	limit ?u64
}

pub struct NewNotification {
pub:
	recipient_id int
	kind int
	entity_id ?int
	content string
}

pub struct NotificationUpdate {
pub:
	id int
	recipient_id int
	is_read bool = true
	// none is ActiveValue::NotSet, not SQL NULL: retain the stored response.
	response ?bool
}

// These are the external SeaORM streaming/transaction operations. Native
// adapters must keep the transaction alive until the stream closes.
pub interface KindRows {
mut:
	next() !Maybe[KindRow]
	close()
}

pub interface NotificationRows {
mut:
	next() !Maybe[NotificationModel]
	close()
}

pub interface Backend {
mut:
	find_kinds() ![]KindRow
	insert_kinds(names []string) !
	stream_kinds() !KindRows
	begin() !Transaction
	commit(tx Transaction) !
	rollback(tx Transaction)
	query_notifications(query Query, tx Transaction) !NotificationRows
	find_notification(query Query, tx Transaction) !Maybe[int]
	insert_notification(value NewNotification, tx Transaction) !NotificationModel
	delete_notification(id int, tx Transaction) !
	update_notification(value NotificationUpdate, tx Transaction) !NotificationModel
	log_conversion_error(message &string)
}

pub struct Database {
pub:
	// Notification::all_variant_names() is supplied by the external RPC module.
	all_variant_names []string
pub mut:
	notification_kinds_by_name map[string]int
	notification_kinds_by_id map[int]string
}

// Initializes the different kinds of notifications by upserting records for them.
pub fn (mut db Database) initialize_notification_kinds(mut backend Backend) ! {
	existing := backend.find_kinds()!
	mut to_create := []string{}
	for kind in db.all_variant_names {
		mut found := false
		for row in existing { if row.name == kind { found = true; break } }
		if !found { to_create << kind.clone() }
	}
	if to_create.len > 0 { backend.insert_kinds(to_create)! }
	mut rows := backend.stream_kinds()!
	defer { rows.close() }
	for {
		next := rows.next()!
		row := next.value or { break }
		db.notification_kinds_by_name[row.name.clone()] = row.id
	}
	for name in db.all_variant_names {
		if id := db.notification_kinds_by_name[name] { db.notification_kinds_by_id[id] = name.clone() }
	}
}

// Returns the notifications for the given recipient.
pub fn (db &Database) get_notifications(mut backend Backend, recipient_id int, limit u64, before_id ?int) ![]ProtoNotification {
	tx := backend.begin()!
	mut committed := false
	defer { if !committed { backend.rollback(tx) } }
	mut result := []ProtoNotification{}
	mut rows := backend.query_notifications(Query{recipient_id: recipient_id, before_id: before_id,
		descending: true, limit: limit}, tx)!
	mut rows_open := true
	defer { if rows_open { rows.close() } }
	for {
		next := rows.next()!
		row := next.value or { break }
		proto := model_to_proto(db, row) or {
			message := err.msg()
			backend.log_conversion_error(&message)
			continue
		}
		result << proto
	}
	rows.close()
	rows_open = false
	result.reverse_in_place()
	backend.commit(tx)!
	committed = true
	return result
}

// Creates a notification. If `avoid_duplicates` is set to true, then avoid
// creating a new notification if the given recipient already has an
// unread notification with the given kind and entity id.
pub fn (db &Database) create_notification(mut backend Backend, recipient_id int, notification Notification, avoid_duplicates bool, tx Transaction) !Maybe[Delivery] {
	if avoid_duplicates {
		found := db.find_notification(mut backend, recipient_id, &notification, tx)!
		if found.value != none { return Maybe[Delivery]{} }
	}
	kind := notification_kind_from_proto(db, &notification.kind)!
	entity_id := if id := notification.entity_id { ?int(int(id)) } else { ?int(none) }
	model := backend.insert_notification(NewNotification{recipient_id: recipient_id, kind: kind,
		entity_id: entity_id, content: notification.content.clone()}, tx)!
	return Maybe[Delivery]{value: Delivery{recipient_id: recipient_id, notification: ProtoNotification{
		id: u64(model.id), kind: notification.kind.clone(), timestamp: u64(model.created_at),
		is_read: false, response: none, content: notification.content.clone(), entity_id: notification.entity_id,
	}}}
}

// Remove an unread notification with the given recipient, kind and
// entity id.
pub fn (db &Database) remove_notification(mut backend Backend, recipient_id int, notification Notification, tx Transaction) !Maybe[int] {
	id := db.find_notification(mut backend, recipient_id, &notification, tx)!
	if present := id.value { backend.delete_notification(present, tx)! }
	return id
}

// Populate the response for the notification with the given kind and
// entity id.
pub fn (db &Database) mark_notification_as_read_with_response(mut backend Backend, recipient_id int, notification &Notification, response bool, tx Transaction) !Maybe[Delivery] {
	return db.mark_notification_as_read_internal(mut backend, recipient_id, notification, response, tx)!
}

// Marks the given notification as read.
pub fn (db &Database) mark_notification_as_read(mut backend Backend, recipient_id int, notification &Notification, tx Transaction) !Maybe[Delivery] {
	return db.mark_notification_as_read_internal(mut backend, recipient_id, notification, none, tx)!
}

// Marks the notification with the given ID as read.
pub fn (db &Database) mark_notification_as_read_by_id(mut backend Backend, recipient_id int, notification_id int) ![]Delivery {
	tx := backend.begin()!
	mut committed := false
	defer { if !committed { backend.rollback(tx) } }
	row := backend.update_notification(NotificationUpdate{id: notification_id, recipient_id: recipient_id}, tx)!
	mut batch := []Delivery{}
	if proto := model_to_proto(db, row) { batch << Delivery{recipient_id, proto} }
	backend.commit(tx)!
	committed = true
	return batch
}

fn (db &Database) mark_notification_as_read_internal(mut backend Backend, recipient_id int, notification &Notification, response ?bool, tx Transaction) !Maybe[Delivery] {
	found := db.find_notification(mut backend, recipient_id, notification, tx)!
	id := found.value or { return Maybe[Delivery]{} }
	row := backend.update_notification(NotificationUpdate{id: id, recipient_id: recipient_id,
		response: response}, tx)!
	proto := model_to_proto(db, row) or { return Maybe[Delivery]{} }
	return Maybe[Delivery]{value: Delivery{recipient_id, proto}}
}

// Find an unread notification by its recipient, kind and entity id.
fn (db &Database) find_notification(mut backend Backend, recipient_id int, notification &Notification, tx Transaction) !Maybe[int] {
	kind := notification_kind_from_proto(db, &notification.kind)!
	return backend.find_notification(Query{recipient_id: recipient_id, unread_only: true,
		kind: kind, filter_entity: true, entity_id: notification.entity_id}, tx)!
}

pub fn model_to_proto(db &Database, row NotificationModel) !ProtoNotification {
	kind := db.notification_kinds_by_id[row.kind] or { return error('Unknown notification kind') }
	entity_id := if id := row.entity_id { ?u64(u64(id)) } else { ?u64(none) }
	return ProtoNotification{id: u64(row.id), kind: kind.clone(), timestamp: u64(row.created_at),
		is_read: row.is_read, response: row.response, content: row.content.clone(), entity_id: entity_id}
}

fn notification_kind_from_proto(db &Database, kind &string) !int {
	return db.notification_kinds_by_name[*kind] or { return error('invalid notification kind "${*kind}"') }
}

pub struct MissingBackend {}

pub fn (mut b MissingBackend) find_kinds() ![]KindRow { return error('missing SeaORM notification-kind query adapter') }
pub fn (mut b MissingBackend) insert_kinds(names []string) ! { return error('missing SeaORM notification-kind insert adapter') }
pub fn (mut b MissingBackend) stream_kinds() !KindRows { return error('missing SeaORM notification-kind stream adapter') }
pub fn (mut b MissingBackend) begin() !Transaction { return error('missing database transaction adapter') }
pub fn (mut b MissingBackend) commit(tx Transaction) ! { return error('missing database commit adapter') }
pub fn (mut b MissingBackend) rollback(tx Transaction) {}
pub fn (mut b MissingBackend) query_notifications(query Query, tx Transaction) !NotificationRows { return error('missing notification stream adapter') }
pub fn (mut b MissingBackend) find_notification(query Query, tx Transaction) !Maybe[int] { return error('missing notification lookup adapter') }
pub fn (mut b MissingBackend) insert_notification(value NewNotification, tx Transaction) !NotificationModel { return error('missing notification insert adapter') }
pub fn (mut b MissingBackend) delete_notification(id int, tx Transaction) ! { return error('missing notification delete adapter') }
pub fn (mut b MissingBackend) update_notification(value NotificationUpdate, tx Transaction) !NotificationModel { return error('missing notification update adapter') }
pub fn (mut b MissingBackend) log_conversion_error(message &string) { eprintln(*message) }
