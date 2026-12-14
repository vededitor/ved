// Zed crates/watch/src/snapshot.rs.
module watchsnapshot
import sync.arc

// Provides a latest-value channel with independently owned snapshots.
//
// Channel synchronization uses atomic publication rather than reader/writer
// locks. Retaining a snapshot never prevents publication.
//
// Example: send(2) after snapshot of 1; previous snapshot remains 1.
pub struct Versioned[T] {pub: value T version u64}
// The missing ArcSwap/AtomicWaker sibling provides atomic publication,
// wake registration, weak receiver removal and sequentially consistent close.
// These are typed host operations, not a lock-free implementation claim.
pub interface StateHost[T] {
	latest() arc.Arc[Versioned[T]]
	closed() bool
mut:
	subscribe() u64
	unsubscribe(receiver u64)
	publish(value arc.Arc[Versioned[T]])
	wake_receivers() bool
	close()
	register(receiver u64,waker u64)
	clear_waker(receiver u64)
}
pub struct Snapshot[T] {owner arc.Arc[Versioned[T]]}
pub fn (s &Snapshot[T]) clone() Snapshot[T] {return Snapshot[T]{owner:s.owner.clone()}}
pub fn (s &'a Snapshot[T]) value['a]() &'a T {return &s.owner.get().value}
pub struct Sender[T] implements Owned {
mut:
	active bool = true
}
pub fn new_sender[T]() Sender[T] { return Sender[T]{} }
// Publishes values to all receivers without waiting for snapshots to be released.
// Creates a channel whose initial value is already considered seen.
// Use Receiver.snapshot to read the initial value. Each send counts as a
// change, even when the value is equal; slow receivers skip intermediate values.
// Host creates the state with version 0 and shares it with both endpoints.
pub fn channel[T](value T,mut host StateHost[T]) Receiver[T] {
	host.publish(arc.new(Versioned[T]{value:value,version:0}))
	return subscribe[T](0,mut host)
}
// Creates a receiver with the current version already considered seen.
pub fn (s &Sender[T]) receiver(mut host StateHost[T]) Receiver[T] {
	current:=host.latest()
	return subscribe[T](current.get().version,mut host)
}
// Replaces the latest value and wakes receivers.
//
// Returns NoReceiverError if no receivers remain. The value is still
// stored and can be read by a subsequently created receiver.
pub fn (mut s Sender[T]) send(value T,mut host StateHost[T]) ! {
	if !s.active { return error('NoSenderError') }
	current:=host.latest()
	host.publish(arc.new(Versioned[T]{value:value,version:current.get().version+1}))
	if !host.wake_receivers() {return error('NoReceiverError')}
}
pub fn (mut s Sender[T]) close(mut host StateHost[T]) {if s.active {s.active=false;host.close();_=host.wake_receivers()}}
// Observes publications independently of other receivers.
//
// Cloning copies the last-seen version but creates an independent wake
// registration. A snapshot does not require the value to implement Clone.
pub struct Receiver[T] {mut: id u64 version u64}
fn subscribe[T](version u64,mut host StateHost[T]) Receiver[T] {return Receiver[T]{id:host.subscribe(),version:version}}
pub fn (r &Receiver[T]) clone_receiver(mut host StateHost[T]) Receiver[T] {return subscribe[T](r.version,mut host)}
pub fn (mut r Receiver[T]) close(mut host StateHost[T]) {if r.id!=0 {host.unsubscribe(r.id);r.id=0}}
// Returns an owned snapshot and marks its version as seen.
// The snapshot remains valid after further sends or after the channel is
// dropped, and does not prevent either operation.
pub fn (mut r Receiver[T]) snapshot(host &StateHost[T]) Snapshot[T] {
	value:=host.latest()
	r.version=value.get().version
	return Snapshot[T]{owner:value}
}
pub enum Poll {ready pending no_sender}
// Waits for an unseen publication and marks that version as seen.
// Dropping a pending future unregisters its waker without marking any
// publication as seen.
// Returns NoSenderError after the sender is dropped and the final publication has been seen.
pub fn (mut r Receiver[T]) changed(waker u64,mut host StateHost[T]) Poll {
	// Register before checking so a racing publication cannot go unnoticed.
	host.register(r.id,waker)
	// Observing closure must precede loading the value, so closure cannot
	// hide a final publication that raced with this poll.
	closed:=host.closed()
	value:=host.latest()
	if value.get().version!=r.version {r.version=value.get().version;host.clear_waker(r.id);return .ready}
	if closed {host.clear_waker(r.id);return .no_sender}
	return .pending
}
pub fn (r &Receiver[T]) cancel_changed(mut host StateHost[T]) {host.clear_waker(r.id)}
// Creates a fixed-value receiver whose change futures remain pending forever.
pub fn constant[T](value T,mut host StateHost[T]) Receiver[T] {return channel(value,mut host)}
// Waits for an unseen publication and clones the latest value.
// Caller awaits changed before using recv; no sender produces NoSenderError.
pub fn (mut r Receiver[T]) recv(host &StateHost[T],clone_value fn (&T) T) T {
	s:=r.snapshot(host)
	return clone_value(s.value())
}
