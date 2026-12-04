// SPDX-License-Identifier: GPL-3.0-or-later
// Typed placeholders for util::command and command_json's async evaluation.
module devcontainerdocker

import sync.arc

pub interface NativeRelease {
mut:
	release_ticket(id u64)
	drop()
}

pub struct Ticket implements Drop {
pub:
	id u64
mut:
	releasers []NativeRelease
	dropped bool
}

pub fn native_ticket(id u64, release NativeRelease) arc.Arc[Ticket] {
	return arc.new(Ticket{id: id, releasers: [release]})
}

@[markused]
fn (mut ticket Ticket) drop() {
	if ticket.dropped { return }
	ticket.dropped = true
	for ticket.releasers.len > 0 {
		mut releaser := ticket.releasers.pop()
		releaser.release_ticket(ticket.id)
		drop_owned(releaser)
	}
	unsafe { ticket.releasers.free() }
}

pub struct ProcessOutput {
pub:
	success bool
	// Native boundary converts bytes using Rust String::from_utf8_lossy.
	stdout string
	stderr string
}

pub struct ProcessPoll {
pub:
	ready bool
	output ProcessOutput
}

pub struct InspectPoll {
pub:
	ready bool
	value ?DockerInspect
}

pub struct ComposePoll {
pub:
	ready bool
	value ?DockerComposeConfig
}

pub interface Host {
mut:
	start_process(command Command) !arc.Arc[Ticket]
	poll_process(id u64) !ProcessPoll
	start_inspect(command Command) !arc.Arc[Ticket]
	poll_inspect(id u64) !InspectPoll
	start_compose_config(command Command) !arc.Arc[Ticket]
	poll_compose_config(id u64) !ComposePoll
	parse_json(raw &string) !Value
	parse_json_stream(raw &string) ![]Value
	serialize_json(value &Value) string
	log(level LogLevel, message string)
}
