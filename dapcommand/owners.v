// SPDX-License-Identifier: GPL-3.0-or-later
module dapcommand

import sync.arc

struct LocalOwner[A, D, R] implements Drop {
mut:
	commands []LocalDapCommand[A, D, R]
}

@[markused]
fn (mut owner LocalOwner[A, D, R]) drop() {
	for owner.commands.len > 0 {
		command := owner.commands.pop()
		drop_owned(command)
	}
	owner.commands = []LocalDapCommand[A, D, R]{}
}

pub struct SharedLocalCommand[A, D, R] implements Owned, IClone, Drop {
	owner arc.Arc[LocalOwner[A, D, R]]
}

pub fn shared_local_command[C, A, D, R](command C) SharedLocalCommand[A, D, R] {
	return SharedLocalCommand[A, D, R]{ owner: arc.new(LocalOwner[A, D, R]{ commands: [LocalDapCommand[A, D, R](command)] }) }
}

pub fn (command &SharedLocalCommand[A, D, R]) clone() SharedLocalCommand[A, D, R] {
	return SharedLocalCommand[A, D, R]{ owner: command.owner.clone() }
}

fn (command &'a SharedLocalCommand[A, D, R]) borrow['a, A, D, R]() &'a LocalDapCommand[A, D, R] {
	return &command.owner.get().commands[0]
}

pub fn (command &SharedLocalCommand[A, D, R]) is_supported(capabilities &Capabilities) bool {
	return command.borrow().is_supported(capabilities)
}

// The Rust Arc blanket impl does not override the trait's CACHEABLE constant.
pub fn (_ &SharedLocalCommand[A, D, R]) cacheable() bool { return local_command_cacheable() }

pub fn (command &SharedLocalCommand[A, D, R]) to_dap() A { return command.borrow().to_dap() }

pub fn (command &SharedLocalCommand[A, D, R]) response_from_dap(message D) !R {
	return command.borrow().response_from_dap(message)
}

pub fn (command &SharedLocalCommand[A, D, R]) strong_count() u64 {
	return command.owner.strong_count()
}

@[markused]
pub fn (mut command SharedLocalCommand[A, D, R]) drop() { command.owner.drop() }

struct RemoteOwner[C, A, D, R, P, Q] implements Drop {
mut:
	commands []DapCommand[C, A, D, R, P, Q]
}

@[markused]
fn (mut owner RemoteOwner[C, A, D, R, P, Q]) drop() {
	for owner.commands.len > 0 {
		command := owner.commands.pop()
		drop_owned(command)
	}
	owner.commands = []DapCommand[C, A, D, R, P, Q]{}
}

pub struct SharedDapCommand[C, A, D, R, P, Q] implements Owned, IClone, Drop {
	owner arc.Arc[RemoteOwner[C, A, D, R, P, Q]]
}

pub fn shared_dap_command[C, A, D, R, P, Q](command C) SharedDapCommand[C, A, D, R, P, Q] {
	return SharedDapCommand[C, A, D, R, P, Q]{ owner: arc.new(RemoteOwner[C, A, D, R, P, Q]{ commands: [DapCommand[C, A, D, R, P, Q](command)] }) }
}

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) clone() SharedDapCommand[C, A, D, R, P, Q] {
	return SharedDapCommand[C, A, D, R, P, Q]{ owner: command.owner.clone() }
}

fn (command &'a SharedDapCommand[C, A, D, R, P, Q]) borrow['a, C, A, D, R, P, Q]() &'a DapCommand[C, A, D, R, P, Q] {
	return &command.owner.get().commands[0]
}

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) is_supported(capabilities &Capabilities) bool {
	return command.borrow().is_supported(capabilities)
}

pub fn (_ &SharedDapCommand[C, A, D, R, P, Q]) cacheable() bool { return local_command_cacheable() }

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) to_dap() A { return command.borrow().to_dap() }

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) response_from_dap(message D) !R {
	return command.borrow().response_from_dap(message)
}

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) client_id_from_proto(request &P) SessionId {
	return command.borrow().client_id_from_proto(request)
}

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) from_proto(request &P, conversions &ProtoConversions) SharedDapCommand[C, A, D, R, P, Q] {
	return shared_dap_command[C, A, D, R, P, Q](command.borrow().from_proto(request, conversions))
}

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) to_proto(client SessionId, project u64, conversions &ProtoConversions) P {
	return command.borrow().to_proto(client, project, conversions)
}

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) response_to_proto(client SessionId, response R, conversions &ProtoConversions) Q {
	return command.borrow().response_to_proto(client, response, conversions)
}

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) response_from_proto(response Q, conversions &ProtoConversions) !R {
	return command.borrow().response_from_proto(response, conversions)
}

pub fn (command &SharedDapCommand[C, A, D, R, P, Q]) strong_count() u64 {
	return command.owner.strong_count()
}

@[markused]
pub fn (mut command SharedDapCommand[C, A, D, R, P, Q]) drop() { command.owner.drop() }
