// vtest vflags: -ownership
module apikeystate

import sync.arc

struct Mutation {
	url string
	key ?[]u8
}

struct Host {
	released arc.Atomic[u64]
mut:
	keys map[string][]u8
	read_urls map[u64]string
	mutations map[u64]Mutation
	reads []string
	next_id u64
	gate_closed bool
	gate_awake bool
	defer_reads bool
	defer_mutations bool
	fail_reads bool
	fail_mutations bool
	gate_installed bool
}

fn noop_release(_ u64) {}
fn provider() arc.Arc[CredentialsProvider] { return arc.new(CredentialsProvider{ id: 1, lease: NativeLease{ id: 1, release: noop_release } }) }
fn make_host() Host { return Host{ released: arc.new_atomic(u64(0)) } }
fn (mut h Host) next_lease() NativeLease {
	h.next_id++
	counter := h.released.clone()
	return NativeLease{ id: h.next_id, release: fn [counter] (id u64) { counter.store(id) } }
}
fn (mut h Host) install_gate(gate CredentialsReadGate) { h.gate_installed = true; h.gate_closed = gate.is_disabled() }
fn (mut h Host) gate_disabled() bool { return h.gate_closed }
fn (mut h Host) subscribe_gate() !NativeLease { return h.next_lease() }
fn (mut h Host) poll_gate(id u64) !bool { return h.gate_awake }
fn (mut h Host) start_read(provider u64, url &string) !NativeLease {
	lease := h.next_lease()
	h.reads << url.clone()
	h.read_urls[lease.id] = url.clone()
	return lease
}
fn (mut h Host) poll_read(request u64) ReadPoll {
	if h.defer_reads { return ReadPoll{} }
	if h.fail_reads { return ReadPoll{ state: .failed, error: 'keychain unavailable' } }
	url := h.read_urls[request]
	if url !in h.keys { return ReadPoll{ state: .ready } }
	return ReadPoll{ state: .ready, present: true, username: 'ignored', secret: h.keys[url].clone() }
}
fn (mut h Host) start_write(provider u64, url &string, username &string, key &[]u8) !NativeLease {
	assert *username == 'Bearer'
	lease := h.next_lease()
	h.mutations[lease.id] = Mutation{ url: url.clone(), key: key.clone() }
	return lease
}
fn (mut h Host) start_delete(provider u64, url &string) !NativeLease {
	lease := h.next_lease()
	h.mutations[lease.id] = Mutation{ url: url.clone() }
	return lease
}
fn (mut h Host) poll_mutation(request u64) MutationPoll {
	if h.defer_mutations { return MutationPoll{} }
	if h.fail_mutations { return MutationPoll{ state: .failed, error: 'keychain write unavailable' } }
	mutation := h.mutations[request] or { return MutationPoll{ state: .failed, error: 'missing request' } }
	if key := mutation.key { h.keys[mutation.url] = key.clone() } else { h.keys.delete(mutation.url) }
	return MutationPoll{ state: .ready }
}

fn test_environment_precedence_url_mismatch_and_store_rejection() {
	state := new('first', EnvVar{ name: 'TEST_KEY', value: 'env-secret' })
	completion := state.load_if_needed('first', provider())
	assert completion.is_ready() && state.has_key() && state.is_from_env_var()
	assert state.env_var_name() == 'TEST_KEY'
	url := 'other'
	mut log := KeyLog{}
	key := state.key(&url, mut log) or { panic('env key must remain usable') }
	assert *key.get() == 'env-secret'
	assert log.warnings.len == 1
	if _ := state.store('other', 'not-stored', provider()) { assert false } else { assert err.msg().contains('from env var') }
	state.handle_url_change('other', provider())
	assert state.current_url() == 'first'
    changed := state.load_if_needed('other', provider())
    assert changed.is_ready() && state.is_from_env_var() && state.current_url() == 'other'
}

fn test_cached_miss_error_and_explicit_retry() {
	for failure in [false, true] {
		state := new('provider', EnvVar{ name: 'TEST_KEY' })
		mut host := make_host()
		host.fail_reads = failure
		first := state.load_cached('provider', provider())
		state.poll(mut host)
		assert first.is_ready() && !state.has_key()
		host.fail_reads = false
		host.keys['provider'] = 'late-key'.bytes()
		cached := state.load_cached('provider', provider())
		assert cached.is_ready() && host.reads == ['provider']
		retry := state.load_if_needed('provider', provider())
		state.poll(mut host)
		assert retry.is_ready() && state.has_key()
		assert host.reads == ['provider', 'provider']
		url := 'provider'
		mut log := KeyLog{}
		key := state.key(&url, mut log) or { panic('loaded key') }
		assert *key.get() == 'late-key'
	}
}

fn drop_waiter(state &ApiKeyState) { waiter := state.load_if_needed('provider', provider()); assert !waiter.is_ready() }

fn test_dropping_waiter_does_not_cancel_and_gate_rechecks() {
	state := new('provider', EnvVar{ name: 'TEST_KEY' })
	mut host := make_host()
	host.keys['provider'] = 'secret'.bytes()
	host.gate_closed = true
	drop_waiter(&state)
	state.poll(mut host)
	assert host.reads.len == 0
	host.gate_awake = true
	state.poll(mut host)
	assert host.reads.len == 0
	host.gate_closed = false
	host.defer_reads = true
	state.poll(mut host)
	assert host.reads == ['provider']
	host.gate_closed = true
	host.defer_reads = false
	state.poll(mut host)
	assert state.has_key()
}

fn test_superseded_load_and_mutation_cancel_stale_read() {
	state := new('provider', EnvVar{ name: 'TEST_KEY' })
	mut host := make_host()
	host.defer_reads = true
	old := state.load_if_needed('provider', provider())
	state.poll(mut host)
	old_request := host.next_id
	new_waiter := state.load_if_needed('other', provider())
	assert old.is_ready() && host.released.load() == old_request
	state.poll(mut host)
	mut mutation := state.store('other', 'saved', provider()) or { panic(err) }
	assert mutation.poll(mut host) or { panic(err) }
	assert new_waiter.is_ready()
    assert state.load_kind() == .loaded
	url := 'other'
	mut log := KeyLog{}
	key := state.key(&url, mut log) or { panic('stored') }
	assert *key.get() == 'saved'
	assert host.reads == ['provider', 'other']
}

fn test_mutation_tracks_url_identity_and_logs_native_failure() {
	state := new('one', EnvVar{ name: 'KEY' })
	mut host := make_host()
	host.defer_mutations = true
	mut mutation := state.store('one', 'saved', provider()) or { panic(err) }
	assert !(mutation.poll(mut host) or { panic(err) })
	new_url := state.load_if_needed('two', provider())
	assert !new_url.is_ready()
	host.defer_mutations = false
	assert mutation.poll(mut host) or { panic(err) }
	assert state.current_url() == 'two' && !state.has_key()
	assert host.keys['one'].bytestr() == 'saved'
	host.fail_mutations = true
	mut failed := state.store('two', 'local-only', provider()) or { panic(err) }
	assert failed.poll(mut host) or { panic(err) }
	assert failed.logged_errors.len == 1
    assert state.load_kind() == .loaded
}

fn test_utf8_empty_url_and_authenticate_errors() {
	mut host := make_host()
	host.keys['bad'] = [u8(0xff)]
	mut bad := load_from_system_keychain('bad', provider())
	if _ := bad.poll(mut host) { assert false } else { assert err.msg() == 'API key for URL bad is not utf8' }
	mut empty := load_from_system_keychain('', provider())
	if _ := empty.poll(mut host) { assert false } else { assert err.code() == 1 }
	assert host.reads == ['bad']
	host.keys['good'] = 'valid'.bytes()
	mut good := load_from_system_keychain('good', provider())
	result := good.poll(mut host) or { panic(err) }
	key := result.key() or { panic('missing key') }
	assert *key.key() == 'valid'
}

fn make_orphaned_mutation() StoreTask {
	state := new('one', EnvVar{ name: 'KEY' })
	return state.store('one', 'orphaned', provider()) or { panic(err) }
}

fn test_store_task_weak_target_does_not_retain_state() {
	mut task := make_orphaned_mutation()
	mut host := make_host()
	if _ := task.poll(mut host) { assert false } else { assert err.msg() == 'API key state was released' }
}
