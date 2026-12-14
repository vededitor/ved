module watchchannel

import sync
import sync.arc

pub struct NoReceiverError {}
pub fn (err NoReceiverError) msg() string { return 'no receivers' }
pub fn (err NoReceiverError) code() int { return 1 }
pub struct NoSenderError {}
pub fn (err NoSenderError) msg() string { return 'no sender' }
pub fn (err NoSenderError) code() int { return 2 }

struct WakeCallback implements Drop {
	call fn (voidptr) @[required]
	release fn (voidptr) @[required]
mut:
	context voidptr
}

fn (mut callback WakeCallback) drop() {
	if isnil(callback.context) { return }
	callback.release(callback.context)
	callback.context = unsafe { nil }
}

@[heap]
struct WakeContext[T] {
	value T
	call fn (&T) @[required]
}

fn call_wake_context[T](pointer voidptr) {
	context := unsafe { &WakeContext[T](pointer) }
	context.call(&context.value)
}

fn release_wake_context[T](pointer voidptr) {
	mut context := unsafe { &WakeContext[T](pointer) }
	drop_owned(context.value)
	unsafe { free(context) }
}

pub struct Waker implements IClone, Drop {
	callback arc.Arc[WakeCallback]
mut:
	dropped bool
}

// Context is consumed and retained across every registration and Waker clone.
// Pass a non-capturing function; captures belong in the explicit owned context.
pub fn new_waker[T](context T, callback fn (&T)) Waker {
	value := &WakeContext[T]{value: context, call: callback}
	return Waker{callback: arc.new(WakeCallback{context: value,
		call: call_wake_context[T], release: release_wake_context[T]})}
}

pub fn (waker &Waker) clone() Waker {
	assert !waker.dropped, 'waker already released'
	return Waker{callback: waker.callback.clone()}
}

pub fn (mut waker Waker) drop() {
	if waker.dropped { return }
	waker.dropped = true
	waker.callback.drop()
}

fn (waker &Waker) wake() {
	assert !waker.dropped, 'waker already released'
	callback := waker.callback.get()
	callback.call(callback.context)
}

struct WakerId {
mut:
	value u64
}

fn (mut id WakerId) post_inc() u64 {
	id.value = if id.value == max_u64 { u64(0) } else { id.value + 1 }
	return id.value
}

@[heap]
struct State[T] implements Owned, Drop {
mut:
	value T
	wakers map[u64]Waker
	next_waker_id WakerId
	version u64
	closed bool
	lock sync.RwMutex
	initialized bool
	dropped bool
}

fn (mut state State[T]) drop() {
	if state.dropped { return }
	state.dropped = true
	drop_owned(state.value)
	drop_owned(state.wakers)
	if state.initialized { state.lock.destroy() }
}

// A non-generic owner ensures final cleanup reaches the concrete generic state.
// Its erased pointer is created together with the matching release function.
struct StateOwner implements Drop {
mut:
 pointer voidptr
 release fn (voidptr) @[required]
}

fn (mut owner StateOwner) drop() {
 if !isnil(owner.pointer) {
  owner.release(owner.pointer)
  owner.pointer = unsafe { nil }
 }
}

fn release_state[T](pointer voidptr) {
 mut state := unsafe { &State[T](pointer) }
 state.drop()
 unsafe { free(state) }
}

fn state_data[T](owner &arc.Arc[StateOwner]) &State[T] {
 return unsafe { &State[T](owner.get().pointer) }
}

pub struct Sender[T] implements Owned, Drop {
	state arc.Arc[StateOwner]
mut:
	dropped bool
}

struct Cursor {
 version arc.Atomic[u64]
 active arc.Atomic[bool]
}

fn new_cursor(version u64) arc.Arc[Cursor] {
 return arc.new(Cursor{version: arc.new_atomic(version), active: arc.new_atomic(false)})
}

pub struct Receiver[T] implements Owned, IClone, Drop {
 state arc.Arc[StateOwner]
 cursor arc.Arc[Cursor]
mut:
 dropped bool
}

pub fn (mut receiver Receiver[T]) drop() {
 if receiver.dropped { return }
 receiver.dropped = true
 receiver.cursor.drop()
 receiver.state.drop()
}

fn new_state[T](value T) arc.Arc[StateOwner] {
 mut state := &State[T]{value: value}
 state.lock.init()
 state.initialized = true
 return arc.new(StateOwner{pointer: state, release: release_state[T]})
}

pub fn channel[T](value T) (Sender[T], Receiver[T]) {
	state := new_state(value)
	return Sender[T]{state: state.clone()}, Receiver[T]{state: state, cursor: new_cursor(0)}
}

pub fn (sender &Sender[T]) receiver() Receiver[T] {
	mut state := unsafe { state_data[T](&sender.state) }
	state.lock.rlock()
	version := state.version
	state.lock.runlock()
	return Receiver[T]{state: sender.state.clone(), cursor: new_cursor(version)}
}

pub fn (receiver &Receiver[T]) clone() Receiver[T] {
	return Receiver[T]{state: receiver.state.clone(), cursor: new_cursor(receiver.cursor.get().version.load())}
}

pub fn (mut sender Sender[T]) send(value T) ! {
	mut state := unsafe { state_data[T](&sender.state) }
	state.lock.lock()
	state.value = value
	if sender.state.strong_count() == 1 {
		assert state.wakers.len == 0
		state.lock.unlock()
		return NoReceiverError{}
	}
	state.version = if state.version == max_u64 { u64(0) } else { state.version + 1 }
	mut wakers := []Waker{cap: state.wakers.len}
	mut ids := state.wakers.keys()
	defer { drop_owned(wakers); drop_owned(ids) }
	ids.sort()
	for id in ids { wakers << state.wakers[id].clone() }
	state.wakers.clear()
	state.lock.unlock()
	for waker in &wakers { waker.wake() }
}

pub fn (mut sender Sender[T]) drop() {
	if sender.dropped { return }
	sender.dropped = true
	{
		mut state := unsafe { state_data[T](&sender.state) }
		state.lock.lock()
		state.closed = true
		mut wakers := []Waker{cap: state.wakers.len}
		mut ids := state.wakers.keys()
		defer { drop_owned(wakers); drop_owned(ids) }
		ids.sort()
		for id in ids { wakers << state.wakers[id].clone() }
		state.wakers.clear()
		state.lock.unlock()
		for waker in &wakers { waker.wake() }
	}
	sender.state.drop()
}

pub enum Poll {
	pending
	ready
	closed
}

// A future retains its original receiver's cursor and state. An exclusive
// cursor lease prevents overlapping mutable receiver operations at runtime.
pub struct Changed[T] implements Owned, Drop {
 state arc.Arc[StateOwner]
 cursor arc.Arc[Cursor]
mut:
 pending_waker_id ?u64
 dropped bool
}

pub fn (mut receiver Receiver[T]) changed() Changed[T] {
 assert receiver.cursor.get().active.compare_and_swap(false, true), 'receiver already borrowed'
 return Changed[T]{state: receiver.state.clone(), cursor: receiver.cursor.clone()}
}

pub fn (mut future Changed[T]) poll(waker &Waker) Poll {
 assert !future.dropped, 'changed future already released'
 mut state := unsafe { state_data[T](&future.state) }
 state.lock.lock()
 defer { state.lock.unlock() }
 if state.version != future.cursor.get().version.load() {
  future.pending_waker_id = none
  future.cursor.get().version.store(state.version)
  return .ready
 }
 if state.closed { return .closed }
 if id := future.pending_waker_id { state.wakers.delete(id) }
 id := state.next_waker_id.post_inc()
 state.wakers[id] = waker.clone()
 future.pending_waker_id = id
 return .pending
}

pub fn (mut future Changed[T]) drop() {
 if future.dropped { return }
 future.dropped = true
 if id := future.pending_waker_id {
  mut state := unsafe { state_data[T](&future.state) }
  state.lock.lock()
  state.wakers.delete(id)
  state.lock.unlock()
  future.pending_waker_id = none
 }
 future.cursor.get().active.store(false)
 future.cursor.drop()
 future.state.drop()
}

pub struct ReadGuard[T] implements Owned, Drop {
 state arc.Arc[StateOwner]
 cursor arc.Arc[Cursor]
mut:
 locked bool = true
}

pub fn (mut receiver Receiver[T]) borrow() ReadGuard[T] {
 assert receiver.cursor.get().active.compare_and_swap(false, true), 'receiver already borrowed'
 mut state := unsafe { state_data[T](&receiver.state) }
 state.lock.rlock()
 receiver.cursor.get().version.store(state.version)
 return ReadGuard[T]{state: receiver.state.clone(), cursor: receiver.cursor.clone()}
}

pub fn (guard &'a ReadGuard[T]) get['a]() &'a T {
 assert guard.locked, 'read guard already released'
 return &state_data[T](&guard.state).value
}

pub fn (mut guard ReadGuard[T]) drop() {
 if !guard.locked { return }
 guard.locked = false
 {
  mut state := unsafe { state_data[T](&guard.state) }
  state.lock.runlock()
 }
 guard.cursor.get().active.store(false)
 guard.cursor.drop()
 guard.state.drop()
}

pub fn (receiver &Receiver[T]) is_borrowed() bool { return receiver.cursor.get().active.load() }

// Scoped access always releases the lock, including on early callback return.
pub fn (mut receiver Receiver[T]) read(visitor fn (&T)) {
 mut guard := receiver.borrow()
 defer { guard.drop() }
 visitor(guard.get())
}

pub fn constant[T](value T) Receiver[T] {
 return Receiver[T]{state: new_state(value), cursor: new_cursor(0)}
}

// The executor owns the wait primitive; it must retain an early wake until wait
// is called, and must not block the task's event-loop thread.
pub interface Executor {
	waker() Waker
mut:
	wait()
}

fn clone_value[T](value &T) T {
	$if T is string {
		return value.clone()
	} $else $if T is $array {
		return value.clone()
	} $else $if T is $map {
		return value.clone()
	} $else $if T is $struct {
		return value.clone()
	} $else {
		return *value
	}
}

pub fn (mut receiver Receiver[T]) recv(mut executor Executor) !T {
	{
		mut future := receiver.changed()
		defer { future.drop() }
		mut waker := executor.waker()
		defer { waker.drop() }
		for {
			match future.poll(&waker) {
				.ready { break }
				.closed { return NoSenderError{} }
				.pending { executor.wait() }
			}
		}
	}
	mut guard := receiver.borrow()
	defer { guard.drop() }
	return clone_value(guard.get())
}

// Scoped construction also covers current compiler cleanup gaps for tuple
// owners declared inside nested blocks. The callback cannot take either owner.
pub fn scoped_channel[T](value T, visitor fn (mut Sender[T], mut Receiver[T])) {
 mut sender, mut receiver := channel(value)
 defer { receiver.drop(); sender.drop() }
 visitor(mut sender, mut receiver)
}
