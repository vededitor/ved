// SPDX-License-Identifier: GPL-3.0-or-later
module apikeystate

pub struct EnvVar implements IClone {
pub:
	name string
	value ?string
}

pub struct CredentialsProvider {
pub:
	id u64
	lease NativeLease
}

pub struct NativeLease implements Drop {
pub:
	id u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease NativeLease) drop() { if !lease.released { lease.released = true; lease.release(lease.id) } }

pub struct KeyLog {
pub mut:
	warnings []string
	errors []string
}

pub struct AuthenticateError {
pub:
	credentials_not_found bool
	message string
}
pub fn (error &AuthenticateError) msg() string { return error.message.clone() }
pub fn (error &AuthenticateError) code() int { return if error.credentials_not_found { 1 } else { 2 } }

pub enum PollState { pending ready failed }
pub struct ReadPoll {
pub:
	state PollState
	present bool
	username string
	secret []u8
	error string
}
pub struct MutationPoll { pub: state PollState error string }
pub struct AuthenticationPoll {
	keys []ApiKey
pub:
	ready bool
}

// Borrow the completed poll and retain its Arc when exposing the result.
// This prevents an optional aggregate projection from producing two owners
// of the same Arc handle without incrementing its shared reference count.
pub fn (poll &AuthenticationPoll) key() ?ApiKey {
	if poll.keys.len == 0 { return none }
	return poll.keys[0].clone()
}

pub struct CredentialsReadGate {
pub:
	is_disabled fn () bool @[required]
	subscribe fn () !NativeLease @[required]
}

// Nonblocking keychain and GPUI gate boundary. Every returned lease cancels and
// releases its operation on drop; subscribers wake once the gate becomes enabled.
// Calls are serialized on the owning UI executor and must not reenter key state.
pub interface CredentialsHost {
mut:
	install_gate(gate CredentialsReadGate)
	gate_disabled() bool
	subscribe_gate() !NativeLease
	poll_gate(subscription u64) !bool
	start_read(provider u64, url &string) !NativeLease
	poll_read(request u64) ReadPoll
	start_write(provider u64, url &string, username &string, key &[]u8) !NativeLease
	start_delete(provider u64, url &string) !NativeLease
	poll_mutation(request u64) MutationPoll
}

pub fn unavailable_keychain() IError { return error('CredentialsProvider/GPUI host is not connected') }
