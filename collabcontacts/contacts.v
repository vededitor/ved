// SPDX-License-Identifier: GPL-3.0-or-later
// crates/collab/src/db/queries/contacts.rs at 1ee5d079e0c70319134f3579db345be210b808bb, rank 836.
module collabcontacts

pub enum ContactKind { accepted outgoing incoming }
pub struct Contact { pub: kind ContactKind user_id int busy bool }
pub struct ContactRow { pub: id int user_id_a int user_id_b int a_to_b bool accepted bool should_notify bool user_a_busy bool user_b_busy bool }
pub struct Transaction { pub: id u64 }
pub enum NotificationKind { contact_request contact_request_accepted }
pub struct Notification { pub: id int recipient_id int kind NotificationKind sender_or_responder_id int response ?bool }
pub struct ContactFilter {
pub:
	user_id ?int
	id_a ?int
	id_b ?int
	a_to_b ?bool
	accepted ?bool
	// Dismissal permits outgoing accepted requests or incoming pending requests.
	for_notification bool
	notification_direction bool
}
pub fn (filter &ContactFilter) matches(row &ContactRow) bool {
	if id := filter.user_id { if row.user_id_a != id && row.user_id_b != id { return false } }
	if id := filter.id_a { if row.user_id_a != id { return false } }
	if id := filter.id_b { if row.user_id_b != id { return false } }
	if direction := filter.a_to_b { if row.a_to_b != direction { return false } }
	if accepted := filter.accepted { if row.accepted != accepted { return false } }
	return !filter.for_notification || (row.a_to_b == filter.notification_direction && row.accepted) || (row.a_to_b != filter.notification_direction && !row.accepted)
}
pub struct ContactUpdate { pub: accepted ?bool should_notify ?bool }
// This predicate is evaluated atomically by INSERT ... ON CONFLICT. Keeping it
// explicit preserves crossed-invitation semantics and rejects same-direction retries.
pub fn conflict_update_allowed(existing &ContactRow, requested &ContactRow) bool {
	return !existing.accepted && ((existing.a_to_b == requested.a_to_b && existing.user_id_a == requested.user_id_b) || (existing.a_to_b != requested.a_to_b && existing.user_id_a == requested.user_id_a))
}
pub interface Backend {
mut:
	begin() !Transaction
	commit(tx Transaction) !
	rollback(tx Transaction)
	contacts(filter ContactFilter, include_busy_statuses bool, tx Transaction) ![]ContactRow
	participant_exists(user_id int, tx Transaction) !bool
	insert_contact_accepting_conflict(row ContactRow, tx Transaction) !int
	delete_contact(id int, tx Transaction) !
	delete_contacts(filter ContactFilter, tx Transaction) !int
	update_contacts(filter ContactFilter, update ContactUpdate, tx Transaction) !int
	create_notification(recipient int, kind NotificationKind, actor int, avoid_duplicates bool, tx Transaction) ![]Notification
	remove_notification(recipient int, kind NotificationKind, actor int, tx Transaction) ![]int
	mark_notification_as_read_with_response(recipient int, kind NotificationKind, actor int, response bool, tx Transaction) ![]Notification
}
pub struct Database {}
fn ordered(first int, second int) (int, int) { return if first < second { first, second } else { second, first } }

/// Retrieves the contacts for the user with the given ID.
pub fn (db &Database) get_contacts(user_id int, mut backend Backend) ![]Contact {
	tx := backend.begin()!
	mut committed := false
	defer { if !committed { backend.rollback(tx) } }
	rows := backend.contacts(ContactFilter{user_id: user_id}, true, tx)!
	mut contacts := []Contact{}
	for row in rows {
		if row.user_id_a == user_id {
			contacts << Contact{user_id: row.user_id_b, kind: if row.accepted { ContactKind.accepted } else if row.a_to_b { ContactKind.outgoing } else { ContactKind.incoming }, busy: row.accepted && row.user_b_busy}
		} else {
			contacts << Contact{user_id: row.user_id_a, kind: if row.accepted { ContactKind.accepted } else if row.a_to_b { ContactKind.incoming } else { ContactKind.outgoing }, busy: row.accepted && row.user_a_busy}
		}
	}
	contacts.sort(a.user_id < b.user_id)
	backend.commit(tx)!; committed = true
	return contacts
}
/// Returns whether the given user is a busy (on a call).
pub fn (db &Database) is_user_busy(user_id int, mut backend Backend) !bool {
	tx := backend.begin()!; mut committed := false
	defer { if !committed { backend.rollback(tx) } }
	busy := backend.participant_exists(user_id, tx)!
	backend.commit(tx)!; committed = true; return busy
}
/// Returns whether the user with `user_id_1` has the user with `user_id_2` as a contact.
///
/// In order for this to return `true`, `user_id_2` must have an accepted invite from `user_id_1`.
pub fn (db &Database) has_contact(user_id_1 int, user_id_2 int, mut backend Backend) !bool {
	tx := backend.begin()!; mut committed := false
	defer { if !committed { backend.rollback(tx) } }
	id_a, id_b := ordered(user_id_1, user_id_2)
	rows := backend.contacts(ContactFilter{id_a: id_a, id_b: id_b, accepted: true}, false, tx)!
	backend.commit(tx)!; committed = true; return rows.len > 0
}
/// Invite the user with `receiver_id` to be a contact of the user with `sender_id`.
pub fn (db &Database) send_contact_request(sender_id int, receiver_id int, mut backend Backend) ![]Notification {
	tx := backend.begin()!; mut committed := false
	defer { if !committed { backend.rollback(tx) } }
	id_a, id_b := ordered(sender_id, receiver_id)
	affected := backend.insert_contact_accepting_conflict(ContactRow{user_id_a: id_a, user_id_b: id_b, a_to_b: sender_id < receiver_id, should_notify: true}, tx)!
	if affected == 0 { return error('contact already requested') }
	notifications := backend.create_notification(receiver_id, .contact_request, sender_id, true, tx)!
	backend.commit(tx)!; committed = true; return notifications
}
pub struct RemovedContact { pub: accepted bool deleted_notification_id ?int }
/// Returns a bool indicating whether the removed contact had originally accepted or not
///
/// Deletes the contact identified by the requester and responder ids, and then returns
/// whether the deleted contact had originally accepted or was a pending contact request.
///
/// # Arguments
///
/// * `requester_id` - The user that initiates this request
/// * `responder_id` - The user that will be removed
pub fn (db &Database) remove_contact(requester_id int, responder_id int, mut backend Backend) !RemovedContact {
	tx := backend.begin()!; mut committed := false
	defer { if !committed { backend.rollback(tx) } }
	id_a, id_b := ordered(requester_id, responder_id)
	rows := backend.contacts(ContactFilter{id_a: id_a, id_b: id_b}, false, tx)!
	if rows.len == 0 { return error('no such contact') }
	contact := rows[0]
	backend.delete_contact(contact.id, tx)!
	mut removed := ?int(none)
	if !contact.accepted {
		ids := backend.remove_notification(responder_id, .contact_request, requester_id, tx)!
		if ids.len > 0 { removed = ids[0] }
	}
	backend.commit(tx)!; committed = true; return RemovedContact{accepted: contact.accepted, deleted_notification_id: removed}
}
/// Dismisses a contact notification for the given user.
pub fn (db &Database) dismiss_contact_notification(user_id int, contact_user_id int, mut backend Backend) ! {
	tx := backend.begin()!; mut committed := false
	defer { if !committed { backend.rollback(tx) } }
	id_a, id_b := ordered(user_id, contact_user_id)
	affected := backend.update_contacts(ContactFilter{id_a: id_a, id_b: id_b, for_notification: true, notification_direction: user_id < contact_user_id}, ContactUpdate{should_notify: false}, tx)!
	if affected == 0 { return error('no such contact request') }
	backend.commit(tx)!; committed = true
}
/// Accept or decline a contact request
pub fn (db &Database) respond_to_contact_request(responder_id int, requester_id int, accept bool, mut backend Backend) ![]Notification {
	tx := backend.begin()!; mut committed := false
	defer { if !committed { backend.rollback(tx) } }
	id_a, id_b := ordered(responder_id, requester_id)
	direction := responder_id >= requester_id
	affected := if accept {
		backend.update_contacts(ContactFilter{id_a: id_a, id_b: id_b, a_to_b: direction}, ContactUpdate{accepted: true, should_notify: true}, tx)!
	} else { backend.delete_contacts(ContactFilter{id_a: id_a, id_b: id_b, a_to_b: direction, accepted: false}, tx)! }
	if affected == 0 { return error('no such contact request') }
	mut notifications := backend.mark_notification_as_read_with_response(responder_id, .contact_request, requester_id, accept, tx)!
	if accept { notifications << backend.create_notification(requester_id, .contact_request_accepted, responder_id, true, tx)! }
	backend.commit(tx)!; committed = true; return notifications
}

pub struct MissingBackend {}
pub fn (mut host MissingBackend) begin() !Transaction { return error('collabcontacts: database backend is not connected') }
pub fn (mut host MissingBackend) commit(_ Transaction) ! { return error('collabcontacts: commit backend is not connected') }
pub fn (mut host MissingBackend) rollback(_ Transaction) { panic('collabcontacts: rollback backend is not connected') }
pub fn (mut host MissingBackend) contacts(_ ContactFilter, _ bool, _ Transaction) ![]ContactRow { return error('collabcontacts: contact query backend is not connected') }
pub fn (mut host MissingBackend) participant_exists(_ int, _ Transaction) !bool { return error('collabcontacts: participant backend is not connected') }
pub fn (mut host MissingBackend) insert_contact_accepting_conflict(_ ContactRow, _ Transaction) !int { return error('collabcontacts: insert backend is not connected') }
pub fn (mut host MissingBackend) delete_contact(_ int, _ Transaction) ! { return error('collabcontacts: delete backend is not connected') }
pub fn (mut host MissingBackend) delete_contacts(_ ContactFilter, _ Transaction) !int { return error('collabcontacts: delete backend is not connected') }
pub fn (mut host MissingBackend) update_contacts(_ ContactFilter, _ ContactUpdate, _ Transaction) !int { return error('collabcontacts: update backend is not connected') }
pub fn (mut host MissingBackend) create_notification(_ int, _ NotificationKind, _ int, _ bool, _ Transaction) ![]Notification { return error('collabcontacts: notification backend is not connected') }
pub fn (mut host MissingBackend) remove_notification(_ int, _ NotificationKind, _ int, _ Transaction) ![]int { return error('collabcontacts: notification backend is not connected') }
pub fn (mut host MissingBackend) mark_notification_as_read_with_response(_ int, _ NotificationKind, _ int, _ bool, _ Transaction) ![]Notification { return error('collabcontacts: notification backend is not connected') }
