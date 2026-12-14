// SPDX-License-Identifier: GPL-3.0-or-later
module xaisubscribed

import modules.llm.languagemodelcore as core
import sync.arc

pub struct State implements Drop {
mut:
	credentials          []Credentials
	sign_in_tasks        []arc.Arc[Resource]
	refresh_tasks        []SharedTask
	load_tasks           []SharedTask
	credentials_provider arc.Arc[Resource]
	http                 arc.Arc[Resource]
	auth_generation      u64
	last_errors          []core.SharedString
}

fn clear_credentials(mut values []Credentials) {
	for values.len > 0 { drop_owned(values.pop()) }
}

fn clear_shared_tasks(mut values []SharedTask) {
	for values.len > 0 {
		mut task := values.pop()
		task.drop()
	}
}

fn clear_errors(mut values []core.SharedString) {
	for values.len > 0 { drop_owned(values.pop()) }
}

@[markused]
fn (mut state State) drop() {
	clear_credentials(mut state.credentials)
	release_resources(mut state.sign_in_tasks)
	clear_shared_tasks(mut state.refresh_tasks)
	clear_shared_tasks(mut state.load_tasks)
	clear_errors(mut state.last_errors)
	state.credentials_provider.drop()
	state.http.drop()
	unsafe {
		state.credentials.free()
		state.sign_in_tasks.free()
		state.refresh_tasks.free()
		state.load_tasks.free()
		state.last_errors.free()
	}
}

struct StateCell implements Drop {
	id u64
mut:
	busy  arc.Atomic[bool]
	value State
}

@[markused]
fn (mut cell StateCell) drop() {
	cell.value.drop()
	cell.busy.drop()
}

@[noinit]
pub struct StateHandle implements Drop {
mut:
	owner arc.Arc[StateCell]
}

pub fn (state &StateHandle) clone() StateHandle { return StateHandle{ owner: state.owner.clone() } }

@[markused]
pub fn (mut state StateHandle) drop() { state.owner.drop() }

@[noinit]
pub struct StateWeak implements Drop {
mut:
	owner arc.Weak[StateCell]
}

pub fn (state &StateHandle) downgrade() StateWeak {
	return StateWeak{ owner: state.owner.downgrade() }
}

pub fn (state &StateWeak) clone() StateWeak { return StateWeak{ owner: state.owner.clone() } }

pub fn (weak &StateWeak) upgrade() ?StateHandle {
	owner := weak.owner.upgrade() or { return none }
	return StateHandle{ owner: owner }
}

@[markused]
pub fn (mut weak StateWeak) drop() { weak.owner.drop() }

fn acquire(state &StateHandle) &StateCell {
	mut cell := unsafe { state.owner.get() }
	if !cell.busy.compare_and_swap(false, true) { panic('SuperGrok state is already borrowed') }
	return cell
}

fn (cell &StateCell) release() { cell.busy.store(false) }

@[noinit]
pub struct StateReadGuard implements Drop {
mut:
	owner arc.Arc[StateCell]
	held  bool = true
}

pub fn (state &StateHandle) read() StateReadGuard {
	_ = acquire(state)
	return StateReadGuard{ owner: state.owner.clone() }
}

pub fn (guard &'a StateReadGuard) get['a]() &'a State { return &guard.owner.get().value }

@[markused]
pub fn (mut guard StateReadGuard) drop() {
	if !guard.held { return }
	guard.held = false
	guard.owner.get().busy.store(false)
	guard.owner.drop()
}

pub fn (state &State) is_authenticated() bool { return state.credentials.len > 0 }

pub fn (state &'a State) email['a]() ?&'a string {
	if state.credentials.len == 0 || !state.credentials[0].email.present { return none }
	return &state.credentials[0].email.value
}

pub fn (state &State) is_signing_in() bool { return state.sign_in_tasks.len > 0 }

pub fn (state &State) last_auth_error() []core.SharedString {
	mut result := []core.SharedString{}
	for index in 0 .. state.last_errors.len { result << state.last_errors[index].clone() }
	return result
}

pub fn (state &State) load_task() []SharedTask {
	mut result := []SharedTask{}
	for index in 0 .. state.load_tasks.len { result << state.load_tasks[index].clone() }
	return result
}

pub fn (state &State) http_client() arc.Arc[Resource] { return state.http.clone() }

pub fn (state &State) generation() u64 { return state.auth_generation }

struct SharedResult implements Drop {
mut:
	busy        arc.Atomic[bool]
	status      PollState
	credentials []Credentials
	errors      []arc.Arc[Failure]
}

@[markused]
fn (mut result SharedResult) drop() {
	clear_credentials(mut result.credentials)
	for result.errors.len > 0 {
		mut owner := result.errors.pop()
		owner.drop()
	}
	unsafe {
		result.credentials.free()
		result.errors.free()
	}
	result.busy.drop()
}

fn result_cell() arc.Arc[SharedResult] {
	return arc.new(SharedResult{ busy: arc.new_atomic(false) })
}

fn publish_result(owner &arc.Arc[SharedResult], status PollState, credentials []Credentials, errors []arc.Arc[Failure]) {
	mut cell := unsafe { owner.get() }
	if !cell.busy.compare_and_swap(false, true) { panic('SuperGrok result is already borrowed') }
	assert cell.status == .pending
	cell.credentials = credentials
	cell.errors = errors
	cell.status = status
	cell.busy.store(false)
}

@[noinit]
pub struct SharedTask implements Drop {
mut:
	result   arc.Arc[SharedResult]
	native   []arc.Arc[Resource]
	released bool
}

pub fn (task &SharedTask) clone() SharedTask {
	mut native := []arc.Arc[Resource]{}
	for index in 0 .. task.native.len { native << task.native[index].clone() }
	return SharedTask{ result: task.result.clone(), native: native }
}

pub fn (task &SharedTask) poll() Poll[Credentials] {
	cell := task.result.get()
	if !cell.busy.compare_and_swap(false, true) { panic('SuperGrok result is already borrowed') }
	defer { cell.busy.store(false) }
	mut values := []Credentials{}
	for index in 0 .. cell.credentials.len { values << cell.credentials[index].clone() }
	return Poll[Credentials]{ state: cell.status, values: values, error_value: if cell.errors.len > 0 {
		cell.errors[0].get().clone()
	} else {
		Failure{}
	} }
}

@[markused]
pub fn (mut task SharedTask) drop() {
	if task.released { return }
	task.released = true
	release_resources(mut task.native)
	unsafe { task.native.free() }
	task.result.drop()
}

pub fn new_state(http arc.Arc[Resource], provider arc.Arc[Resource], mut host Host) StateHandle {
	state := StateHandle{ owner: arc.new(StateCell{ id: host.new_state_id(), busy: arc.new_atomic(false), value: State{ credentials_provider: provider, http: http } }) }
	mut cell := acquire(&state)
	provider_capture := cell.value.credentials_provider.clone()
	cell.release()
	output := result_cell()
	native := host.spawn_auth(AuthWork{ kind: .load, target: state.downgrade(), output: output.clone(), providers: [provider_capture] })
	mut store := acquire(&state)
	store.value.load_tasks << SharedTask{ result: output, native: [native] }
	store.release()
	return state
}

pub fn (state &StateHandle) sign_in(mut host Host) {
	mut cell := acquire(state)
	if cell.value.is_signing_in() {
		cell.release()
		return
	}
	http := cell.value.http.clone()
	cell.release()
	output := result_cell()
	native := host.spawn_auth(AuthWork{ kind: .sign_in, target: state.downgrade(), output: output, oauth: [do_oauth_flow(http)] })
	mut store := acquire(state)
	clear_errors(mut store.value.last_errors)
	store.value.sign_in_tasks << native
	id := store.id
	store.release()
	host.notify(id)
}

pub fn (state &StateHandle) sign_out(mut host Host) SignOutTask {
	mut cell := acquire(state)
	cell.value.auth_generation++
	clear_credentials(mut cell.value.credentials)
	release_resources(mut cell.value.sign_in_tasks)
	clear_shared_tasks(mut cell.value.refresh_tasks)
	clear_errors(mut cell.value.last_errors)
	provider := cell.value.credentials_provider.clone()
	id := cell.id
	cell.release()
	host.notify(id)
	output := result_cell()
	native := host.spawn_auth(AuthWork{ kind: .delete, target: state.downgrade(), output: output.clone(), providers: [provider] })
	return SignOutTask{ tasks: [SharedTask{ result: output, native: [native] }] }
}

pub enum AuthKind {
	load
	sign_in
	delete
	refresh
}

pub struct AuthWork implements Drop {
mut:
	kind       AuthKind
	target     StateWeak
	output     arc.Arc[SharedResult]
	providers  []arc.Arc[Resource]
	clients    []arc.Arc[Resource]
	operations []arc.Arc[Resource]
	oauth      []OAuthFlow
	exchanges  []TokenExchange
	previous   []Credentials
	refreshed  []Credentials
	errors     []Failure
	generation u64
	phase      int
	done       bool
	released   bool
}

fn (mut work AuthWork) succeed(credentials []Credentials) {
	publish_result(&work.output, .ready, credentials, []arc.Arc[Failure]{})
	work.done = true
}

fn (mut work AuthWork) fail(problem Failure) {
	publish_result(&work.output, .failed, []Credentials{}, [arc.new(problem)])
	work.done = true
}

fn unavailable() Failure { return failure('entity has been released') }

fn (mut work AuthWork) clear_refresh() {
	if mut state := work.target.upgrade() {
		mut cell := acquire(&state)
		clear_shared_tasks(mut cell.value.refresh_tasks)
		cell.release()
		state.drop()
	}
}

fn (mut work AuthWork) poll_load(mut host Host) {
	if work.phase == 0 {
		work.operations << host.read_credentials(&work.providers[0], &credentials_key)
		work.phase = 1
	}
	mut result := host.poll_read_credentials(&work.operations[0])
	if result.state == .pending { return }
	mut state := work.target.upgrade() or {
		work.fail(unavailable())
		return
	}
	defer { state.drop() }
	mut cell := acquire(&state)
	clear_shared_tasks(mut cell.value.load_tasks)
	id := cell.id
	generation := cell.value.auth_generation
	cell.release()
	host.notify(id)
	if generation != 0 {
		work.succeed([]Credentials{})
		return
	}
	if result.state == .failed {
		host.log(.error, 'Failed to load SuperGrok credentials: ${result.error_value.details()}')
		work.succeed([]Credentials{})
		return
	}
	loaded := result.values.pop()
	if loaded.present {
		credentials := credentials_from_bytes(&loaded.bytes) or {
			host.log(.warning, 'Failed to deserialize SuperGrok credentials: ${err.msg()}')
			work.succeed([]Credentials{})
			return
		}
		mut update := acquire(&state)
		update.value.auth_generation++
		clear_credentials(mut update.value.credentials)
		update.value.credentials << credentials
		update.release()
	}
	work.succeed([]Credentials{})
}

fn (mut work AuthWork) sign_in_failed(message string, mut host Host) {
	if mut state := work.target.upgrade() {
		mut cell := acquire(&state)
		release_resources(mut cell.value.sign_in_tasks)
		clear_errors(mut cell.value.last_errors)
		cell.value.last_errors << core.shared_string(message)
		id := cell.id
		cell.release()
		host.notify(id)
		state.drop()
	} else {
		problem := unavailable()
		host.log(.error, problem.details())
	}
	work.succeed([]Credentials{})
}

fn (mut work AuthWork) poll_sign_in(mut host Host) {
	if work.phase == 0 {
		mut result := work.oauth[0].poll(mut host)
		if result.state == .pending { return }
		if result.state == .failed {
			host.log(.error, 'SuperGrok sign-in failed: ${result.error_value.debug()}')
			work.sign_in_failed('Sign-in failed. Please try again.', mut host)
			return
		}
		work.refreshed << result.values.pop()
		mut state := work.target.upgrade() or {
			host.log(.error, 'SuperGrok sign-in failed to persist credentials: ${unavailable().debug()}')
			work.sign_in_failed('Failed to save credentials. Please try again.', mut host)
			return
		}
		mut cell := acquire(&state)
		work.providers << cell.value.credentials_provider.clone()
		cell.release()
		state.drop()
		username := 'Bearer'
		work.operations << host.write_credentials(&work.providers[0], &credentials_key, &username, credentials_to_bytes(&work.refreshed[0]))
		work.phase = 1
	}
	result := host.poll_unit(&work.operations[0])
	if result.state == .pending { return }
	if result.state == .failed {
		host.log(.error, 'SuperGrok sign-in failed to persist credentials: ${result.error_value.debug()}')
		work.sign_in_failed('Failed to save credentials. Please try again.', mut host)
		return
	}
	mut state := work.target.upgrade() or {
		work.fail(unavailable())
		return
	}
	mut cell := acquire(&state)
	cell.value.auth_generation++
	clear_credentials(mut cell.value.credentials)
	cell.value.credentials << work.refreshed[0].clone()
	clear_errors(mut cell.value.last_errors)
	release_resources(mut cell.value.sign_in_tasks)
	id := cell.id
	cell.release()
	state.drop()
	host.notify(id)
	work.succeed([]Credentials{})
}

fn (mut work AuthWork) poll_delete(mut host Host) {
	if work.phase == 0 {
		work.operations << host.delete_credentials(&work.providers[0], &credentials_key)
		work.phase = 1
	}
	result := host.poll_unit(&work.operations[0])
	if result.state == .pending { return }
	if result.state == .failed {
		work.fail(contextual('Failed to delete SuperGrok credentials from keychain', &result.error_value))
		return
	}
	work.succeed([]Credentials{})
}

fn refreshed_credentials(tokens &TokenResponse, previous &Credentials, mut host Host) Credentials {
	mut email := token_email(tokens)
	if !email.present { email = previous.email.clone() }
	return Credentials{ access_token: tokens.access_token.clone(), refresh_token: if tokens.refresh_token.present {
		tokens.refresh_token.value.clone()
	} else {
		previous.refresh_token.clone()
	}, expires_at_ms: now_ms(mut host) + tokens.expires_in * 1000, email: email }
}

fn (mut work AuthWork) refresh_failure(kind RefreshErrorKind, problem Failure, mut host Host) {
	if kind == .transient {
		host.log(.warning, 'SuperGrok token refresh failed transiently: ${problem.debug()}')
		work.clear_refresh()
		work.fail(problem)
		return
	}
	host.log(.error, 'SuperGrok token refresh failed fatally: ${problem.debug()}')
	mut state := work.target.upgrade() or {
		work.fail(problem)
		return
	}
	mut cell := acquire(&state)
	current := cell.value.auth_generation == work.generation
	clear_shared_tasks(mut cell.value.refresh_tasks)
	if current {
		clear_credentials(mut cell.value.credentials)
		clear_errors(mut cell.value.last_errors)
		cell.value.last_errors << core.shared_string('Your SuperGrok session has expired. Sign in again.')
		work.providers << cell.value.credentials_provider.clone()
	}
	id := cell.id
	cell.release()
	state.drop()
	if !current {
		work.fail(problem)
		return
	}
	host.notify(id)
	work.errors << problem
	work.operations << host.delete_credentials(&work.providers[0], &credentials_key)
	work.phase = 3
}

fn (mut work AuthWork) poll_refresh(mut host Host) {
	if work.phase == 0 {
		work.exchanges << refresh_token(&work.clients[0], &work.previous[0].refresh_token, mut host)
		work.phase = 1
	}
	if work.phase == 1 {
		mut result := work.exchanges[0].poll(mut host)
		if result.state == .pending { return }
		if result.state == .failed {
			work.refresh_failure(result.error_kind, result.error_value.clone(), mut host)
			return
		}
		tokens := result.tokens.pop()
		mut state := work.target.upgrade() or {
			work.clear_refresh()
			work.fail(unavailable())
			return
		}
		mut cell := acquire(&state)
		current := cell.value.auth_generation == work.generation
		if current { work.providers << cell.value.credentials_provider.clone() }
		cell.release()
		state.drop()
		if !current {
			work.clear_refresh()
			work.fail(failure('Sign-out occurred during token refresh'))
			return
		}
		work.refreshed << refreshed_credentials(&tokens, &work.previous[0], mut host)
		username := 'Bearer'
		work.operations << host.write_credentials(&work.providers[0], &credentials_key, &username, credentials_to_bytes(&work.refreshed[0]))
		work.phase = 2
	}
	if work.phase == 2 {
		result := host.poll_unit(&work.operations[0])
		if result.state == .pending { return }
		if result.state == .failed {
			work.clear_refresh()
			work.fail(result.error_value.clone())
			return
		}
		mut state := work.target.upgrade() or {
			work.clear_refresh()
			work.fail(unavailable())
			return
		}
		mut cell := acquire(&state)
		clear_credentials(mut cell.value.credentials)
		cell.value.credentials << work.refreshed[0].clone()
		clear_shared_tasks(mut cell.value.refresh_tasks)
		cell.release()
		state.drop()
		work.succeed([work.refreshed[0].clone()])
		return
	}
	if work.phase == 3 {
		result := host.poll_unit(&work.operations[0])
		if result.state == .pending { return }
		if result.state == .failed { host.log(.error, result.error_value.details()) }
		work.fail(work.errors[0].clone())
	}
}

pub fn (mut work AuthWork) poll(mut host Host) bool {
	if work.done { return true }
	match work.kind {
		.load { work.poll_load(mut host) }
		.sign_in { work.poll_sign_in(mut host) }
		.delete { work.poll_delete(mut host) }
		.refresh { work.poll_refresh(mut host) }
	}
	return work.done
}

@[markused]
pub fn (mut work AuthWork) drop() {
	if work.released { return }
	work.released = true
	if !work.done { work.fail(failure('task was cancelled')) }
	work.target.drop()
	work.output.drop()
	release_resources(mut work.providers)
	release_resources(mut work.clients)
	release_resources(mut work.operations)
	for work.oauth.len > 0 {
		mut value := work.oauth.pop()
		value.drop()
	}
	for work.exchanges.len > 0 {
		mut value := work.exchanges.pop()
		value.drop()
	}
	clear_credentials(mut work.previous)
	clear_credentials(mut work.refreshed)
	unsafe {
		work.providers.free()
		work.clients.free()
		work.operations.free()
		work.oauth.free()
		work.exchanges.free()
		work.previous.free()
		work.refreshed.free()
		work.errors.free()
	}
}

pub struct CredentialsPoll {
pub:
	state       PollState
	error_value core.LanguageModelCompletionError
pub mut:
	values []Credentials
}

pub struct FreshCredentialsFuture implements Drop {
mut:
	target   StateWeak
	clients  []arc.Arc[Resource]
	tasks    []SharedTask
	done     bool
	released bool
}

pub fn get_fresh_credentials(state &StateWeak, http &arc.Arc[Resource]) FreshCredentialsFuture {
	return FreshCredentialsFuture{ target: state.clone(), clients: [http.clone()] }
}

fn other_error(message string) core.LanguageModelCompletionError {
	return core.LanguageModelCompletionError{ kind: .other, message: message }
}

pub fn (mut future FreshCredentialsFuture) poll(mut host Host) CredentialsPoll {
	if future.done { return CredentialsPoll{} }
	if future.tasks.len == 0 {
		mut state := future.target.upgrade() or {
			future.done = true
			return CredentialsPoll{ state: .failed, error_value: other_error(unavailable().msg()) }
		}
		mut cell := acquire(&state)
		if cell.value.credentials.len == 0 {
			cell.release()
			state.drop()
			future.done = true
			return CredentialsPoll{ state: .failed, error_value: core.LanguageModelCompletionError{ kind: .no_api_key, provider: provider_name } }
		}
		credentials := cell.value.credentials[0].clone()
		generation := cell.value.auth_generation
		mut existing := []SharedTask{}
		if cell.value.refresh_tasks.len > 0 { existing << cell.value.refresh_tasks[0].clone() }
		cell.release()
		if !credentials.is_expired(mut host) {
			clear_shared_tasks(mut existing)
			state.drop()
			future.done = true
			return CredentialsPoll{ state: .ready, values: [credentials] }
		}
		if existing.len > 0 {
			future.tasks << existing.pop()
			state.drop()
		} else {
			output := result_cell()
			native := host.spawn_auth(AuthWork{ kind: .refresh, target: future.target.clone(), output: output.clone(), clients: [future.clients[0].clone()], previous: [credentials], generation: generation })
			task := SharedTask{ result: output, native: [native] }
			mut update := acquire(&state)
			update.value.refresh_tasks << task.clone()
			update.release()
			state.drop()
			future.tasks << task
		}
	}
	mut result := future.tasks[0].poll()
	if result.state == .pending { return CredentialsPoll{} }
	future.done = true
	clear_shared_tasks(mut future.tasks)
	if result.state == .failed {
		return CredentialsPoll{ state: .failed, error_value: other_error(result.error_value.msg()) }
	}
	return CredentialsPoll{ state: .ready, values: [result.values.pop()] }
}

@[markused]
pub fn (mut future FreshCredentialsFuture) drop() {
	if future.released { return }
	future.released = true
	future.target.drop()
	release_resources(mut future.clients)
	clear_shared_tasks(mut future.tasks)
	unsafe {
		future.clients.free()
		future.tasks.free()
	}
}

// The source sign-out Task is exclusive; only load/refresh receipts are shared.
@[noinit]
pub struct SignOutTask implements Owned, Drop {
mut:
	tasks    []SharedTask
	released bool
}

pub fn (task &SignOutTask) poll() Poll[Unit] {
	result := task.tasks[0].poll()
	if result.state == .ready { return ready(Unit{}) }
	if result.state == .failed { return failed[Unit](result.error_value.clone()) }
	return Poll[Unit]{}
}

@[markused]
pub fn (mut task SignOutTask) drop() {
	if task.released { return }
	task.released = true
	clear_shared_tasks(mut task.tasks)
	unsafe { task.tasks.free() }
}
