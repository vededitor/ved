// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/extension_host/src/wasm_host/wit/since_v0_8_0.rs.
module wasmhostv080

import sync.arc
import sync

pub enum NativeKind {
	state
	executor
	linker
	worktree
	project
	key_value_store
	request
	response
	response_stream
	stream_guard
	reader
	archive
	main_thread
	future
	url
	native_error
}

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	kind    NativeKind
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut value NativeLease) drop() {
	if !value.released {
		value.released = true
		value.release(value.id)
	}
}

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease]
}

pub struct WeakHandle implements Owned, IClone, Drop {
	owner arc.Weak[NativeLease]
}

pub fn handle(id u64, kind NativeKind, release fn (u64)) Handle {
	return Handle{ owner: arc.new(NativeLease{ id: id, kind: kind, release: release }) }
}

pub fn (value &Handle) clone() Handle { return Handle{ owner: value.owner.clone() } }

pub fn (value &Handle) id() u64 { return value.owner.get().id }

pub fn (value &Handle) kind() NativeKind { return value.owner.get().kind }

pub fn (value &'a Handle) lease['a]() &'a NativeLease { return value.owner.get() }

pub fn (value &Handle) downgrade() WeakHandle {
	return WeakHandle{ owner: value.owner.downgrade() }
}

pub fn (value &WeakHandle) clone() WeakHandle { return WeakHandle{ owner: value.owner.clone() } }

pub fn (value &WeakHandle) upgrade() ?Handle {
	owner := value.owner.upgrade() or { return none }
	return Handle{ owner: owner }
}

pub fn (mut value Handle) drop() { value.owner.drop() }

pub fn (mut value WeakHandle) drop() { value.owner.drop() }

// The native WasmState owns its resource table, host services and capability
// granter. Every asynchronous continuation retains that real native owner.
pub struct WasmState implements Owned, IClone {
pub:
	native Handle @[required]
}

pub fn (state &WasmState) clone() WasmState { return WasmState{ native: state.native.clone() } }

pub enum ResourceOwnership {
	borrowed
	owned
}

pub struct Resource implements Owned {
pub:
	id        u32
	ownership ResourceOwnership
}

pub struct Unit implements Copy {}

pub struct Failure implements Owned, IError, IClone {
pub:
	display string
	debug   string
	// Native anyhow/Wasmtime causes remain owned until an outer trap is consumed.
	native_errors []Handle
}

pub fn (value &Failure) msg() string { return value.display.clone() }

pub fn (_ &Failure) code() int { return 1 }

pub fn failure(message string) Failure {
	return Failure{ display: message.clone(), debug: message }
}

pub fn failure_from(err IError) Failure {
	converted := failure_from_borrowed(&err)
	// Explicitly consume boxed error payloads; native causes now belong to the
	// returned Failure rather than an abandoned IError result allocation.
	drop_owned(err)
	return converted
}

fn failure_from_borrowed(err &IError) Failure {
	if err is Failure {
		mut owners := []Handle{cap: err.native_errors.len}
		for i in 0 .. err.native_errors.len { owners << err.native_errors[i].clone() }
		return Failure{ display: err.display.clone(), debug: err.debug.clone(), native_errors: owners }
	}
	return failure(err.msg().clone())
}

pub enum NativePollState {
	pending
	ready
	failed
}

pub struct NativePoll[T] {
pub:
	state NativePollState
pub mut:
	values []T
	errors []Failure
}

pub fn native_pending[T]() NativePoll[T] { return NativePoll[T]{} }

pub fn native_ready[T](value T) NativePoll[T] {
	return NativePoll[T]{ state: .ready, values: [value] }
}

pub fn native_failed[T](error Failure) NativePoll[T] {
	return NativePoll[T]{ state: .failed, errors: [error] }
}

pub fn (mut result NativePoll[T]) take[T]() T {
	assert result.state == .ready && result.values.len == 1
	return result.values.pop()
}

pub fn (mut result NativePoll[T]) take_error[T]() Failure {
	assert result.state == .failed && result.errors.len == 1
	return result.errors.pop()
}

// A native future is an owned imported resource and a typed polling function.
// Its required release callback cancels pending work or releases completed work.
pub struct Job[T] implements Owned, Drop {
mut:
	native Handle                     @[required]
	next   fn (&Handle) NativePoll[T] @[required]
}

pub fn job[T](native Handle, next fn (&Handle) NativePoll[T]) Job[T] {
	return Job[T]{ native: native, next: next }
}

pub fn (mut task Job[T]) poll[T]() NativePoll[T] { return task.next(&task.native) }

@[markused]
pub fn (mut task Job[T]) drop[T]() { task.native.drop() }

// trap is the outer Wasmtime error; failed is the guest-visible inner error.
pub enum CallState {
	pending
	ready
	failed
	trap
}

pub struct CallPoll[T] {
pub:
	state   CallState
	message string
pub mut:
	values      []T
	trap_errors []Failure
}

pub fn call_pending[T]() CallPoll[T] { return CallPoll[T]{} }

pub fn call_ready[T](value T) CallPoll[T] { return CallPoll[T]{ state: .ready, values: [value] } }

pub fn call_error[T](value Failure, trap bool, display_only bool) CallPoll[T] {
	if trap {
		message := value.debug.clone()
		return CallPoll[T]{ state: .trap, message: message, trap_errors: [value] }
	}
	return CallPoll[T]{ state: .failed, message: inner_failure_message(value, display_only) }
}

// Consume the native error before constructing the generic guest result.
// This keeps its destruction in a concrete function on the upstream compiler.
fn inner_failure_message(value Failure, display_only bool) string {
	message := if display_only {
		value.display.clone()
	} else {
		value.debug.clone()
	}
	return message
}

pub fn (mut result CallPoll[T]) take[T]() T {
	assert result.state == .ready && result.values.len == 1
	return result.values.pop()
}

pub struct CallTask[T, U] implements Owned {
mut:
	owners         []Handle
	jobs           []Job[T]
	errors         []Failure
	trap           bool
	display_errors bool
	done           bool
	convert        fn (T) U @[required]
}

pub fn call_task[T, U](owner Handle, native Job[T], convert fn (T) U, display_errors bool) CallTask[T, U] {
	return CallTask[T, U]{ owners: [owner], jobs: [native], convert: convert, display_errors: display_errors }
}

pub fn failed_task[T, U](owner Handle, error Failure, trap bool, convert fn (T) U) CallTask[T, U] {
	return CallTask[T, U]{ owners: [owner], errors: [error], trap: trap, convert: convert }
}

pub fn (mut task CallTask[T, U]) poll[T, U]() CallPoll[U] {
	assert !task.done, 'polled completed host call'
	if task.errors.len > 0 {
		task.done = true
		task.owners = []Handle{}
		return call_error[U](task.errors.pop(), task.trap, task.display_errors)
	}
	mut native := task.jobs[0].poll()
	if native.state == .pending { return call_pending[U]() }
	task.done = true
	task.jobs = []Job[T]{}
	task.owners = []Handle{}
	if native.state == .failed {
		return call_error[U](native.take_error(), false, task.display_errors)
	}
	return call_ready[U](task.convert(native.take()))
}

pub struct LinkerCache implements Owned, Drop {
mut:
	lock     sync.Mutex
	values   []Handle
	released bool
}

pub interface LinkerHost {
mut:
	new_linker(executor Handle) Handle
	add_extension_to_linker(linker &Handle)
}

// Native integration owns one process-wide cache, representing Rust's static
// OnceLock. Returned Arc owners safely outlive the caller's reference to it.
pub fn linker(executor &Handle, mut cache LinkerCache, mut host LinkerHost) Handle {
	assert !cache.released, 'linker cache was released'
	cache.lock.lock()
	defer { cache.lock.unlock() }
	if cache.values.len == 0 {
		value := host.new_linker(executor.clone())
		host.add_extension_to_linker(&value)
		cache.values << value
	}
	return cache.values[0].clone()
}

pub fn (mut cache LinkerCache) drop() {
	if cache.released { return }
	cache.released = true
	for cache.values.len > 0 { drop_owned(cache.values.pop()) }
	unsafe { cache.values.free() }
	cache.lock.destroy()
}
