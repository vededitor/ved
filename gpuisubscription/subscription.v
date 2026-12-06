// SPDX-License-Identifier: Apache-2.0
module gpuisubscription

import sync.arc
import sync

pub enum SubscriberState {
	pending
	active
	dropped
}

struct Subscriber[K, T] implements Drop {
	id    uint
	key   arc.Arc[K]
	state arc.Atomic[int]
mut:
	callback []CallbackValue[T]
}

fn (mut subscriber Subscriber[K, T]) drop() {
	subscriber.key.drop()
	subscriber.state.drop()
	for subscriber.callback.len > 0 {
		mut payload := subscriber.callback.pop()
		payload.drop()
	}
	unsafe { subscriber.callback.free() }
}

// A mutable callback slot supports both primitive and aggregate V payloads.
pub struct CallbackValue[T] implements Drop {
pub mut:
	value T
mut:
	transferred bool
}

interface PayloadDestructor {
mut:
	drop()
}

pub fn (mut payload CallbackValue[T]) drop() {
	if payload.transferred { return }
	payload.transferred = true
	$if T is PayloadDestructor {
		payload.value.drop()
	} $else {
		drop_owned(payload.value)
	}
}

pub interface RetainVisitor[T] {
mut:
	call(mut value CallbackValue[T]) bool
}

fn (mut subscriber Subscriber[K, T]) retain(mut visitor RetainVisitor[T]) bool {
	state := SubscriberState(subscriber.state.load())
	match state {
		.pending { return true }
		.dropped { return false }
		.active {
			keep := visitor.call(mut subscriber.callback[0])
			return keep && SubscriberState(subscriber.state.load()) != .dropped
		}
	}
	return false
}

@[heap]
struct SubscriberSetState[K, T] implements Drop {
mut:
	subscribers        []Subscriber[K, T]
	next_subscriber_id uint
	disposed           bool
	lock               MutexOwner = MutexOwner{}
}

interface StateStorage {
	pointer() voidptr
mut:
	cancel(id uint)
	dispose()
}

struct SharedStateOwner implements Drop {
mut:
	states []StateStorage
}

fn (mut owner SharedStateOwner) drop() {
	for owner.states.len > 0 {
		mut state := owner.states.pop()
		state.dispose()
		drop_owned(state)
	}
	unsafe { owner.states.free() }
}

fn (state &SubscriberSetState[K, T]) pointer() voidptr { return unsafe { voidptr(state) } }

fn (mut state SubscriberSetState[K, T]) dispose() { state.drop() }

fn (mut state SubscriberSetState[K, T]) cancel(id uint) {
	state.lock.lock()
	for i in 0 .. state.subscribers.len {
		if state.subscribers[i].id == id {
			state.subscribers.delete(i)
			break
		}
	}
	state.lock.unlock()
}

fn (mut state SubscriberSetState[K, T]) drop() {
	if state.disposed { return }
	state.disposed = true
	for state.subscribers.len > 0 {
		mut subscriber := state.subscribers.pop()
		subscriber.drop()
	}
	unsafe { state.subscribers.free() }
	state.lock.drop()
}

struct MutexOwner implements Drop {
	pointer &sync.Mutex = sync.new_mutex()
mut:
	disposed bool
}

fn (mutex &MutexOwner) lock() { mutex.pointer.lock() }

fn (mutex &MutexOwner) unlock() { mutex.pointer.unlock() }

fn (mut mutex MutexOwner) drop() {
	if mutex.disposed { return }
	mutex.disposed = true
	mutex.pointer.destroy()
	unsafe { free(mutex.pointer) }
}

/// Stores subscriptions for emitters.
pub struct SubscriberSet[K, T] implements Drop {
	state arc.Arc[SharedStateOwner]
}

pub fn new_subscriber_set[K, T]() SubscriberSet[K, T] {
	return SubscriberSet[K, T]{ state: arc.new(SharedStateOwner{ states: [StateStorage(SubscriberSetState[K, T]{})] }) }
}

pub fn (mut set SubscriberSet[K, T]) drop() { set.state.drop() }

pub fn (set &SubscriberSet[K, T]) clone() SubscriberSet[K, T] {
	return SubscriberSet[K, T]{ state: set.state.clone() }
}

pub struct Activation implements Owned {
	state arc.Atomic[int]
}

pub fn (activation Activation) activate() {
	activation.state.compare_and_swap(int(SubscriberState.pending), int(SubscriberState.active))
	drop_owned(activation)
}

/// Inserts an immediately active subscription for the given emitter.
pub fn (set &SubscriberSet[K, T]) insert(key K, callback T) Subscription {
	subscription, activation := set.insert_pending(key, callback)
	activation.activate()
	return subscription
}

/// Inserts a pending subscription and returns its handle and activation function.
///
/// Pending callbacks are skipped by `retain` and excluded from `remove` until activated.
pub fn (set &SubscriberSet[K, T]) insert_pending(key K, callback T) (Subscription, Activation) {
	status := arc.new_atomic(int(SubscriberState.pending))
	mut state := unsafe { &SubscriberSetState[K, T](set.state.get().states[0].pointer()) }
	state.lock.lock()
	id := state.next_subscriber_id
	state.next_subscriber_id++
	key_owner := arc.new(key)
	state.subscribers << Subscriber[K, T]{ id: id, key: key_owner.clone(), state: status.clone(), callback: [CallbackValue[T]{ value: callback }] }
	state.lock.unlock()
	subscription := new_subscription(SetCancellation{ owner: set.state.clone(), status: status.clone(), id: id, keys: [RetainedKey(KeyLease[K]{ key: key_owner })] })
	return subscription, Activation{ state: status }
}

interface RetainedKey {
mut:
	dispose()
}

struct KeyLease[K] implements Drop {
	key arc.Arc[K]
}

fn (mut lease KeyLease[K]) dispose() { lease.drop() }

fn (mut lease KeyLease[K]) drop() { lease.key.drop() }

struct SetCancellation implements Drop {
	owner  arc.Arc[SharedStateOwner]
	status arc.Atomic[int]
	id     uint
mut:
	keys     []RetainedKey
	disposed bool
}

fn (mut action SetCancellation) drop() {
	if action.disposed { return }
	action.disposed = true
	action.owner.drop()
	action.status.drop()
	for action.keys.len > 0 {
		mut key := action.keys.pop()
		key.dispose()
		drop_owned(key)
	}
	unsafe { action.keys.free() }
}

fn (mut action SetCancellation) run() {
	action.status.store(int(SubscriberState.dropped))
	mut owner := unsafe { action.owner.get() }
	owner.states[0].cancel(action.id)
}

// Taking entries leaves later insertions in the shared set while callbacks run.
fn (set &SubscriberSet[K, T]) take_emitter(key &K) []Subscriber[K, T] {
	mut state := unsafe { &SubscriberSetState[K, T](set.state.get().states[0].pointer()) }
	state.lock.lock()
	mut work := []Subscriber[K, T]{}
	mut others := []Subscriber[K, T]{}
	for state.subscribers.len > 0 {
		entry := state.subscribers.pop_left()
		if *entry.key.get() == *key { work << entry } else { others << entry }
	}
	state.subscribers = others
	state.lock.unlock()
	return work
}

// The source's filter_map is lazy: activation and cancellation remain visible
// after removal, until each owned subscriber is consumed by next().
pub struct RemovedCallbacks[K, T] implements Owned {
mut:
	subscribers []Subscriber[K, T]
}

pub fn (mut removed RemovedCallbacks[K, T]) next() ?T {
	for removed.subscribers.len > 0 {
		mut subscriber := removed.subscribers.pop_left()
		if SubscriberState(subscriber.state.load()) == .active {
			mut payload := subscriber.callback.pop()
			payload.transferred = true
			subscriber.drop()
			return payload.value
		}
		subscriber.drop()
	}
	return none
}

pub fn (removed RemovedCallbacks[K, T]) collect() []T {
	mut iterator := removed
	mut values := []T{}
	for {
		value := iterator.next() or { break }
		values << value
	}
	drop_owned(iterator)
	return values
}

pub fn (set &SubscriberSet[K, T]) remove(key &K) RemovedCallbacks[K, T] {
	return RemovedCallbacks[K, T]{ subscribers: set.take_emitter(key) }
}

/// Call the given callback for each subscriber to the given emitter.
/// If the callback returns false, the subscriber is removed.
pub fn (set &SubscriberSet[K, T]) retain(key &K, mut visitor RetainVisitor[T]) {
	// We do not remove here upfront to reduce BTreeMap shuffling churn
	// The V ordered vector moves entries, retaining the shared set identity.
	mut work := set.take_emitter(key)
	mut retained := []Subscriber[K, T]{}
	for work.len > 0 {
		mut subscriber := work.pop_left()
		if subscriber.retain(mut visitor) { retained << subscriber } else { subscriber.drop() }
	}
	// Add any new subscribers that were added while invoking the callback.
	mut state := unsafe { &SubscriberSetState[K, T](set.state.get().states[0].pointer()) }
	state.lock.lock()
	for retained.len > 0 { state.subscribers << retained.pop_left() }
	state.subscribers.sort(a.id < b.id)
	state.lock.unlock()
}

/// Stores subscriptions for a single emitter.
pub struct SingleSubscriberSet[T] implements Drop {
	set SubscriberSet[int, T]
}

pub fn new_single_subscriber_set[T]() SingleSubscriberSet[T] {
	return SingleSubscriberSet[T]{ set: new_subscriber_set[int, T]() }
}

pub fn (mut set SingleSubscriberSet[T]) drop() { set.set.drop() }

pub fn (set &SingleSubscriberSet[T]) clone() SingleSubscriberSet[T] {
	return SingleSubscriberSet[T]{ set: set.set.clone() }
}

/// Inserts an immediately active subscription.
pub fn (set &SingleSubscriberSet[T]) insert(callback T) Subscription {
	return set.set.insert(0, callback)
}

/// Inserts a pending subscription and returns its handle and activation function.
///
/// Pending callbacks are skipped by `retain` and excluded from `remove` until activated.
pub fn (set &SingleSubscriberSet[T]) insert_pending(callback T) (Subscription, Activation) {
	return set.set.insert_pending(0, callback)
}

/// Removes all subscriptions and returns the active callbacks in registration order.
pub fn (set &SingleSubscriberSet[T]) remove() RemovedCallbacks[int, T] {
	key := 0
	return set.set.remove(&key)
}

/// Invokes each active callback, removing subscriptions for which `f` returns false.
pub fn (set &SingleSubscriberSet[T]) retain(mut visitor RetainVisitor[T]) {
	key := 0
	set.set.retain(&key, mut visitor)
}

pub interface UnsubscribeAction {
mut:
	run()
	drop()
}

/// A handle to a subscription created by GPUI. When dropped, the subscription
/// is cancelled and the callback will no longer be invoked.
pub struct Subscription implements Drop {
mut:
	actions        []UnsubscribeAction
	cancel_on_drop bool = true
	disposed       bool
}

/// Creates a new subscription with a callback that gets invoked when
/// this subscription is dropped.
pub fn new_subscription(unsubscribe UnsubscribeAction) Subscription {
	return Subscription{ actions: [unsubscribe] }
}

/// Detaches the subscription from this handle. The callback will
/// continue to be invoked until the entities it has been
/// subscribed to are dropped
pub fn (subscription Subscription) detach() {
	mut detached := subscription
	detached.cancel_on_drop = false
	drop_owned(detached)
}

/// Joins two subscriptions into a single subscription. Detach will
/// detach both interior subscriptions.
pub fn join(subscription_a Subscription, subscription_b Subscription) Subscription {
	mut a := subscription_a
	mut b := subscription_b
	mut actions := []UnsubscribeAction{}
	for a.actions.len > 0 { actions << a.actions.pop_left() }
	for b.actions.len > 0 { actions << b.actions.pop_left() }
	return Subscription{ actions: actions }
}

pub fn (mut subscription Subscription) drop() {
	if subscription.disposed { return }
	subscription.disposed = true
	for subscription.actions.len > 0 {
		mut action := subscription.actions.pop_left()
		if subscription.cancel_on_drop { action.run() }
		drop_owned(action)
	}
	unsafe { subscription.actions.free() }
}

pub fn (_ &Subscription) str() string { return 'Subscription' }
