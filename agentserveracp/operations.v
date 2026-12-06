// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

pub interface NativeConnect {
	wait() !Entity
	cancel()
	release()
}

pub struct ConnectOperation implements Drop {
mut:
	native  []NativeConnect
	settled bool
}

pub fn own_connectoperation(native NativeConnect) ConnectOperation {
	return ConnectOperation{ native: [native] }
}

pub fn (mut operation ConnectOperation) wait() !Entity {
	assert !operation.settled && operation.native.len == 1, 'operation already consumed'
	operation.settled = true
	return operation.native[0].wait()
}

@[markused]
pub fn (mut operation ConnectOperation) drop() {
	if operation.native.len > 0 {
		native := operation.native.pop()
		if !operation.settled { native.cancel() }
		native.release()
		drop_owned(native)
	}
	operation.native = []NativeConnect{}
}

pub interface NativeCommand {
	wait() !ResolvedCommand
	cancel()
	release()
}

pub struct CommandOperation implements Drop {
mut:
	native  []NativeCommand
	settled bool
}

pub fn own_commandoperation(native NativeCommand) CommandOperation {
	return CommandOperation{ native: [native] }
}

pub fn (mut operation CommandOperation) wait() !ResolvedCommand {
	assert !operation.settled && operation.native.len == 1, 'operation already consumed'
	operation.settled = true
	return operation.native[0].wait()
}

@[markused]
pub fn (mut operation CommandOperation) drop() {
	if operation.native.len > 0 {
		native := operation.native.pop()
		if !operation.settled { native.cancel() }
		native.release()
		drop_owned(native)
	}
	operation.native = []NativeCommand{}
}

pub interface NativePrompt {
	wait(cancellation &Cancellation) !Response
	cancel()
	release()
}

pub struct PromptTask implements Drop {
mut:
	native  []NativePrompt
	settled bool
}

pub fn own_prompttask(native NativePrompt) PromptTask { return PromptTask{ native: [native] } }

pub fn (mut operation PromptTask) wait(cancellation &Cancellation) !Response {
	assert !operation.settled && operation.native.len == 1, 'operation already consumed'
	operation.settled = true
	return operation.native[0].wait(cancellation)
}

@[markused]
pub fn (mut operation PromptTask) drop() {
	if operation.native.len > 0 {
		native := operation.native.pop()
		if !operation.settled { native.cancel() }
		native.release()
		drop_owned(native)
	}
	operation.native = []NativePrompt{}
}

pub interface NativeDrain {
	wait(timeout_ms u64) !bool
	cancel()
	release()
}

pub struct DrainTask implements Drop {
mut:
	native  []NativeDrain
	settled bool
}

pub fn own_draintask(native NativeDrain) DrainTask { return DrainTask{ native: [native] } }

pub fn (mut operation DrainTask) wait(timeout_ms u64) !bool {
	assert !operation.settled && operation.native.len == 1, 'operation already consumed'
	operation.settled = true
	return operation.native[0].wait(timeout_ms)
}

@[markused]
pub fn (mut operation DrainTask) drop() {
	if operation.native.len > 0 {
		native := operation.native.pop()
		if !operation.settled { native.cancel() }
		native.release()
		drop_owned(native)
	}
	operation.native = []NativeDrain{}
}

pub interface NativeAcknowledgment {
	wait() !bool
	cancel()
	release()
}

pub struct Acknowledgment implements Drop {
mut:
	native  []NativeAcknowledgment
	settled bool
}

pub fn own_acknowledgment(native NativeAcknowledgment) Acknowledgment {
	return Acknowledgment{ native: [native] }
}

pub fn (mut operation Acknowledgment) wait() !bool {
	assert !operation.settled && operation.native.len == 1, 'operation already consumed'
	operation.settled = true
	return operation.native[0].wait()
}

@[markused]
pub fn (mut operation Acknowledgment) drop() {
	if operation.native.len > 0 {
		native := operation.native.pop()
		if !operation.settled { native.cancel() }
		native.release()
		drop_owned(native)
	}
	operation.native = []NativeAcknowledgment{}
}
