// vtest vflags: -ownership
module collabcontacts

struct MemoryBackend {
mut:
	rows []ContactRow
	saved []ContactRow
	busy []int
	commits int
	rollbacks int
	fail_notifications bool
	last_recipient int
	last_actor int
	last_response ?bool
}
fn (mut backend MemoryBackend) begin() !Transaction { backend.saved = backend.rows.clone(); return Transaction{id: 1} }
fn (mut backend MemoryBackend) commit(_ Transaction) ! { backend.commits++ }
fn (mut backend MemoryBackend) rollback(_ Transaction) { backend.rows = backend.saved.clone(); backend.rollbacks++ }
fn (mut backend MemoryBackend) contacts(filter ContactFilter, _ bool, _ Transaction) ![]ContactRow { mut result := []ContactRow{}; for row in backend.rows { if filter.matches(&row) { result << row } }; return result }
fn (mut backend MemoryBackend) participant_exists(id int, _ Transaction) !bool { return id in backend.busy }
fn (mut backend MemoryBackend) insert_contact_accepting_conflict(row ContactRow, _ Transaction) !int {
	for index, existing in backend.rows {
		if existing.user_id_a == row.user_id_a && existing.user_id_b == row.user_id_b {
			if !conflict_update_allowed(&existing, &row) { return 0 }
			backend.rows[index] = ContactRow{...existing, accepted: true, should_notify: false}
			return 1
		}
	}
	backend.rows << ContactRow{...row, id: backend.rows.len + 1}; return 1
}
fn (mut backend MemoryBackend) delete_contact(id int, _ Transaction) ! { for index, row in backend.rows { if row.id == id { backend.rows.delete(index); return } } }
fn (mut backend MemoryBackend) delete_contacts(filter ContactFilter, _ Transaction) !int { mut count := 0; for index := backend.rows.len - 1; index >= 0; index-- { row := backend.rows[index]; if filter.matches(&row) { backend.rows.delete(index); count++ } }; return count }
fn (mut backend MemoryBackend) update_contacts(filter ContactFilter, update ContactUpdate, _ Transaction) !int {
	mut count := 0
	for index, row in backend.rows { if filter.matches(&row) { backend.rows[index] = ContactRow{...row, accepted: update.accepted or { row.accepted }, should_notify: update.should_notify or { row.should_notify }}; count++ } }
	return count
}
fn (mut backend MemoryBackend) create_notification(recipient int, kind NotificationKind, actor int, duplicates bool, _ Transaction) ![]Notification {
	assert duplicates
	if backend.fail_notifications { return error('notification failed') }
	backend.last_recipient = recipient; backend.last_actor = actor
	return [Notification{id: 7, recipient_id: recipient, kind: kind, sender_or_responder_id: actor}]
}
fn (mut backend MemoryBackend) remove_notification(recipient int, _ NotificationKind, actor int, _ Transaction) ![]int { backend.last_recipient = recipient; backend.last_actor = actor; return [7] }
fn (mut backend MemoryBackend) mark_notification_as_read_with_response(recipient int, kind NotificationKind, actor int, response bool, _ Transaction) ![]Notification { backend.last_response = response; return [Notification{id: 7, recipient_id: recipient, kind: kind, sender_or_responder_id: actor, response: response}] }

fn test_contacts_sorted_and_oriented_with_busy_status() {
	db := Database{}
	mut backend := MemoryBackend{rows: [ContactRow{user_id_a: 5, user_id_b: 9, a_to_b: true}, ContactRow{user_id_a: 2, user_id_b: 5, a_to_b: true}, ContactRow{user_id_a: 1, user_id_b: 5, accepted: true, user_a_busy: true}], busy: [1]}
	contacts := db.get_contacts(5, mut backend) or { panic(err) }
	assert contacts == [Contact{kind: .accepted, user_id: 1, busy: true}, Contact{kind: .incoming, user_id: 2}, Contact{kind: .outgoing, user_id: 9}]
	assert db.is_user_busy(1, mut backend) or { panic(err) }
	assert db.has_contact(5, 1, mut backend) or { panic(err) }
	assert !(db.has_contact(5, 9, mut backend) or { panic(err) })
}
fn test_crossed_request_acceptance_duplicate_and_transaction_rollback() {
	db := Database{}
	mut backend := MemoryBackend{}
	assert (db.send_contact_request(2, 5, mut backend) or { panic(err) }).len == 1
	db.send_contact_request(2, 5, mut backend) or { assert err.msg() == 'contact already requested' }
	assert backend.rollbacks == 1 && !backend.rows[0].accepted
	assert (db.send_contact_request(5, 2, mut backend) or { panic(err) }).len == 1
	assert backend.rows[0].accepted && !backend.rows[0].should_notify
	backend.fail_notifications = true
	db.send_contact_request(7, 8, mut backend) or { assert err.msg() == 'notification failed' }
	assert backend.rows.len == 1 && backend.rollbacks == 2
}
fn test_response_and_dismissal_direction_and_removal_notification() {
	db := Database{}
	mut backend := MemoryBackend{}
	db.send_contact_request(8, 3, mut backend) or { panic(err) }
	db.dismiss_contact_notification(8, 3, mut backend) or { assert err.msg() == 'no such contact request' }
	db.dismiss_contact_notification(3, 8, mut backend) or { panic(err) }
	assert !backend.rows[0].should_notify
	batch := db.respond_to_contact_request(3, 8, true, mut backend) or { panic(err) }
	assert batch.len == 2 && batch[1].kind == .contact_request_accepted
	assert backend.last_recipient == 8 && backend.last_actor == 3
	removed := db.remove_contact(3, 8, mut backend) or { panic(err) }
	assert removed.accepted && removed.deleted_notification_id == none
	db.send_contact_request(3, 8, mut backend) or { panic(err) }
	pending := db.remove_contact(3, 8, mut backend) or { panic(err) }
	assert !pending.accepted && (pending.deleted_notification_id or { 0 }) == 7
	assert backend.last_recipient == 8 && backend.last_actor == 3
}
