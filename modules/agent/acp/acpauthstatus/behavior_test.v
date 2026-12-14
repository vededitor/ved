// SPDX-License-Identifier: GPL-3.0-or-later
module acpauthstatus

import modules.runtime.watchchannel as watch

fn observed(mut reports watch.Receiver[Snapshot]) ?AuthState {
	guard := reports.borrow()
	response := guard.get().response or { return none }
	return response.state
}

fn test_notification_supersedes_pending_auth_status_query() {
	status := new()
	context := status.context()
	mut reports := status.receiver()
	assert observed(mut reports) == none
	first := status.query()
	update_v2(&context, Response{state: .unauthenticated})
	assert !first.complete(Response{state: .authenticated})
	assert observed(mut reports)? == .unauthenticated
	second := status.query()
	update_v1(&context, .unauthenticated, [])
	assert !second.complete(none)
	assert observed(mut reports)? == .unauthenticated
}

fn test_replacement_failure_and_disconnect() {
	status := new()
	old := status.query()
	current := status.query()
	assert !old.complete(Response{state: .authenticated})
	assert current.complete(none)
	mut reports := status.receiver()
	assert observed(mut reports)? == .unknown
	next := status.query()
	assert next.complete(Response{state: .authenticated})
	assert !next.complete(none)
	assert observed(mut reports)? == .authenticated
	pending := status.query()
	status.disconnect()
	assert !pending.complete(Response{state: .authenticated})
	assert observed(mut reports)? == .unknown
}

fn test_accounts_and_late_receivers() {
	status := new()
	context := status.context()
	update_v1(&context, .authenticated, [Account{label: 'One', active: true, description: 'work',
		name: 'Alex', email: 'a@example.org', organization: 'Example'}, Account{label: 'Two'}])
	mut reports := status.receiver()
	guard := reports.borrow()
	value := guard.get().response or { panic('missing status') }
	assert value.state == .authenticated
	assert value.accounts.len == 2
	assert value.accounts[0].label == 'One' && value.accounts[0].active
	assert value.accounts[0].description? == 'work'
	assert value.accounts[0].name? == 'Alex'
	assert value.accounts[0].email? == 'a@example.org'
	assert value.accounts[0].organization? == 'Example'
	assert value.accounts[1].label == 'Two' && value.accounts[1].email == none
	assert from_v1(.not_required, []).state == .not_required
	assert from_v1(.unknown, []).state == .unknown
}

fn test_connection_scope_and_weak_callbacks() {
	status := new()
	other := new()
	context := status.context()
	pending := status.query()
	mut reports := status.receiver()
	mut unrelated := other.receiver()
	update_v2(&context, Response{state: .not_required})
	assert observed(mut unrelated) == none
	drop_owned(status)
	update_v1(&context, .authenticated, [])
	update_v2(&context, Response{state: .unauthenticated})
	assert !pending.complete(none)
	assert observed(mut reports)? == .not_required
}

fn test_equal_updates_wake_and_sender_closes_with_connection() {
	status := new()
	context := status.context()
	update_v2(&context, Response{state: .authenticated})
	mut reports := status.receiver()
	mut waker := watch.new_waker(0, fn (_ &int) {})
	{
		mut changed := reports.changed()
		assert changed.poll(&waker) == .pending
		update_v2(&context, Response{state: .authenticated})
		assert changed.poll(&waker) == .ready
	}
	pending := status.query()
	drop_owned(status)
	assert !pending.complete(none)
	mut closed := reports.changed()
	assert closed.poll(&waker) == .closed
}
