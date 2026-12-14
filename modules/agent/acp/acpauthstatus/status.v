// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent_servers/src/acp/auth_status.rs.
module acpauthstatus

import sync.arc
import modules.runtime.watchchannel as watch

pub enum AuthState {
	unknown
	authenticated
	unauthenticated
	not_required
}

pub enum V1State {
	unknown
	authenticated
	unauthenticated
	not_required
}

// Both protocol versions expose the same account fields.
pub struct Account implements Owned {
pub:
	label string
	active bool
	description ?string
	name ?string
	email ?string
	organization ?string
}

pub struct Response implements Owned {
pub:
	state AuthState
	accounts []Account
}

pub struct Snapshot implements Owned {
pub:
	response ?Response
}

struct Sender implements Owned {
mut:
	snapshots watch.Sender[Snapshot]
	generation u64
}

pub struct ConnectionAuthStatus implements Owned {
	owner arc.Arc[Sender]
}

pub struct ClientContext implements Owned {
	status arc.Weak[Sender]
}

pub struct Query implements Owned {
	status arc.Weak[Sender]
	generation u64
}

pub fn new() ConnectionAuthStatus {
	sender, initial := watch.channel(Snapshot{})
	drop_owned(initial)
	return ConnectionAuthStatus{owner: arc.new(Sender{snapshots: sender})}
}

pub fn (s &ConnectionAuthStatus) context() ClientContext {
	return ClientContext{status: s.owner.downgrade()}
}

pub fn (s &ConnectionAuthStatus) receiver() watch.Receiver[Snapshot] {
	return s.owner.get().snapshots.receiver()
}

// The foreground executor owns the ticket until completion. Starting another
// query invalidates the previous ticket even before either response arrives.
pub fn (s &ConnectionAuthStatus) query() Query {
	// As with Rc<Cell<_>>, all sender operations run on the foreground thread.
	mut sender := unsafe { s.owner.get() }
	sender.generation++
	return Query{status: s.owner.downgrade(), generation: sender.generation}
}

pub fn (q &Query) complete(response ?Response) bool {
	owner := q.status.upgrade() or { return false }
	if owner.get().generation != q.generation { return false }
	// An optional probe failing isn't a failed login or a connection error.
	publish(&owner, response or { Response{state: .unknown} })
	return true
}

fn publish(owner &arc.Arc[Sender], snapshot Response) {
	// Foreground-only mutation, as in query(). No guard spans a wakeup.
	mut sender := unsafe { owner.get() }
	// Even an identical notification is a newer observation than an outstanding query.
	sender.generation++
	// The latest value is retained even when no view is watching.
	sender.snapshots.send(Snapshot{response: snapshot}) or {}
}

pub fn (s &ConnectionAuthStatus) disconnect() {
	publish(&s.owner, Response{state: .unknown})
}

pub fn from_v1(state V1State, accounts []Account) Response {
	mapped := match state {
		.authenticated { AuthState.authenticated }
		.unauthenticated { AuthState.unauthenticated }
		.not_required { AuthState.not_required }
		else { AuthState.unknown }
	}
	return Response{state: mapped, accounts: accounts}
}

pub fn update_v1(context &ClientContext, state V1State, accounts []Account) {
	if owner := context.status.upgrade() {
		publish(&owner, from_v1(state, accounts))
	}
}

pub fn update_v2(context &ClientContext, update Response) {
	if owner := context.status.upgrade() {
		publish(&owner, update)
	}
}
