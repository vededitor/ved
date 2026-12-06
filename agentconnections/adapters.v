// SPDX-License-Identifier: GPL-3.0-or-later
module agentconnections

import sync.arc

pub struct LoadError implements IClone {
pub:
	kind string = 'other'
	message string
}
pub fn (error &LoadError) msg() string { return error.message.clone() }
pub fn (error &LoadError) code() int { return 1 }
pub enum PollStatus { pending connected failed }

pub struct ConnectionPoll {
pub:
	status PollStatus
	connection ?arc.Arc[Connection]
	error LoadError
}

pub struct NativeLease implements Drop {
pub:
	id u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease NativeLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.release(lease.id)
}

fn release_nothing(_ u64) {}

pub struct Project {
pub:
	id u64
	lease NativeLease
}
pub struct Server {
pub:
	id u64
	lease NativeLease
}

pub struct Connection {
pub:
	id u64
	kind ConnectionKind
	agent_id string
	lease NativeLease
	shutdown fn (u64) @[required]
	agent_version fn (u64) ?string @[required]
	subscribe_debug fn (u64) ?DebugSubscription @[required]
}

pub struct DebugSubscription {
pub:
	history []string
	receiver NativeLease
}

pub struct OptionalText { pub: value ?string }
pub struct WatchBatch { pub: values []OptionalText closed bool }

// The missing AgentServer/GPUI host starts a nonblocking connection and returns
// a lease that cancels outstanding native work. Its polls consume watch events.
pub interface ConnectionHost {
mut:
	start(server u64, project u64) !NativeLease
	poll_connection(task u64) ConnectionPoll
	poll_versions(task u64) WatchBatch
	poll_loading_status(task u64) WatchBatch
}

pub struct MissingConnectionHost {}
pub fn (mut host MissingConnectionHost) start(server u64, project u64) !NativeLease { return error('AgentServer/GPUI connection host is not connected') }
pub fn (mut host MissingConnectionHost) poll_connection(task u64) ConnectionPoll { return ConnectionPoll{ status: .failed, error: LoadError{ message: 'AgentServer/GPUI connection host is not connected' } } }
pub fn (mut host MissingConnectionHost) poll_versions(task u64) WatchBatch { return WatchBatch{ closed: true } }
pub fn (mut host MissingConnectionHost) poll_loading_status(task u64) WatchBatch { return WatchBatch{ closed: true } }
