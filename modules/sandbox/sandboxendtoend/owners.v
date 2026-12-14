// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxendtoend

import sync.arc

// Missing native sandbox APIs must implement these contracts. A resource ID
// alone never owns a resource; these wrappers retain the actual adapter value.
pub interface NativeResponder {
	respond(decision Decision) !
	// Fail closed after response failure. This must also be harmless when a
	// native response completed before its adapter returned an error.
	cancel()
	release()
}

pub struct Responder implements Drop {
mut:
	native []NativeResponder
}

pub fn responder(native NativeResponder) Responder { return Responder{ native: [native] } }

pub fn (mut value Responder) respond(decision Decision) ! {
	if value.native.len != 1 { return error('responder already consumed') }
	native := value.native.pop()
	defer { native.release(); drop_owned(native) }
	native.respond(decision) or { native.cancel(); return err }
}

@[markused]
pub fn (mut value Responder) drop() {
	if value.native.len > 0 {
		native := value.native.pop()
		native.cancel()
		native.release()
		drop_owned(native)
	}
	value.native = []NativeResponder{}
}

pub struct PromptJob implements Drop {
mut:
	responders []Responder
	answer Answer
}

// The scheduler consumes the job, retains it until the delay expires and drops
// it when cancelled. Dropping an unanswered job denies through cancel().
pub interface Scheduler {
	schedule(delay_ms i64, job PromptJob) !
}

pub fn (mut job PromptJob) finish() ! {
	if job.responders.len != 1 { return error('prompt job already consumed') }
	mut reply := job.responders.pop()
	defer { reply.drop() }
	answer_the(mut reply, &job.answer)!
}

@[markused]
pub fn (mut job PromptJob) drop() {
	for job.responders.len > 0 {
		mut reply := job.responders.pop()
		reply.drop()
	}
	job.responders = []Responder{}
	job.answer = Answer{}
}

pub struct PromptHandler implements IClone, Drop {
mut:
	counter arc.Atomic[u64]
	ask Ask
}

/// The `Ask` handler for one scenario: counts its prompts and answers
/// them as told.
pub fn ask_handler(ask Ask) PromptHandler {
	return PromptHandler{ counter: arc.new_atomic(u64(0)), ask: ask }
}

pub fn (handler &PromptHandler) clone() PromptHandler {
	return PromptHandler{ counter: handler.counter.clone(), ask: handler.ask.clone() }
}

pub fn (handler &PromptHandler) prompts() u64 { return handler.counter.load() }

pub fn (handler &PromptHandler) on_prompt(reply Responder, scheduler &Scheduler) ! {
	handler.counter.add(1)
	mut job := PromptJob{ responders: [reply], answer: handler.ask.answer.clone() }
	if handler.ask.delay_ms > 0 {
		scheduler.schedule(handler.ask.delay_ms, job)!
	} else {
		job.finish()!
	}
}

@[markused]
pub fn (mut handler PromptHandler) drop() {
	handler.counter.drop()
	handler.ask = Ask{}
}

pub fn answer_the(mut reply Responder, answer &Answer) ! {
	match answer.kind {
		.allow { reply.respond(Decision{ allow: true })! }
		.deny { reply.respond(Decision{ allow: false })! }
		.remember {
			reply.respond(Decision{ allow: true, remember: [FsRule{
				path: answer.pattern.clone()
				write: .allow
			}] })!
		}
		.panic_handler {
			// The adapter's fail-closed cancellation replaces unwinding across an
			// FFI callback; the observable answer remains a denial.
			return error('test handler panics on purpose')
		}
	}
}

pub interface NativeSandbox {
	run(request &OperationRequest, home &string) !Output
	denials() []RequestedAccess
	release()
}

struct SandboxOwner implements Drop {
mut:
	native []NativeSandbox
}

@[markused]
fn (mut owner SandboxOwner) drop() {
	if owner.native.len > 0 {
		native := owner.native.pop()
		native.release()
		drop_owned(native)
	}
	owner.native = []NativeSandbox{}
}

pub struct Sandbox implements IClone, Drop {
mut:
	owner arc.Arc[SandboxOwner]
}

pub fn sandbox(native NativeSandbox) Sandbox {
	return Sandbox{ owner: arc.new(SandboxOwner{ native: [native] }) }
}
pub fn (value &Sandbox) clone() Sandbox { return Sandbox{ owner: value.owner.clone() } }
pub fn (value &'a Sandbox) borrow['a]() &'a NativeSandbox { return &value.owner.get().native[0] }
pub fn (value &Sandbox) downgrade() WeakSandbox { return WeakSandbox{ owner: value.owner.downgrade() } }
@[markused]
pub fn (mut value Sandbox) drop() { value.owner.drop() }

pub struct WeakSandbox implements IClone, Drop {
mut:
	owner arc.Weak[SandboxOwner]
}
pub fn (value &WeakSandbox) clone() WeakSandbox { return WeakSandbox{ owner: value.owner.clone() } }
pub fn (value &WeakSandbox) upgrade() ?Sandbox {
	owner := value.owner.upgrade() or { return none }
	return Sandbox{ owner: owner }
}
@[markused]
pub fn (mut value WeakSandbox) drop() { value.owner.drop() }

pub interface NativePeer {
	port() u16
	path() string
	cancel()
	release()
}
pub struct Peer implements Drop {
pub:
	port u16
pub mut:
	path string
mut:
	native []NativePeer
}
pub fn peer(native NativePeer) Peer {
	port := native.port()
	path := native.path()
	return Peer{ port: port, path: path, native: [native] }
}
@[markused]
pub fn (mut value Peer) drop() {
	if value.native.len > 0 {
		native := value.native.pop()
		native.cancel()
		native.release()
		drop_owned(native)
	}
	value.native = []NativePeer{}
	value.path = ''
}
