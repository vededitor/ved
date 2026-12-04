// SPDX-License-Identifier: GPL-3.0-or-later
module remoteconnections

import sync.arc

struct Signal implements Drop {
mut:
	sent arc.Atomic[bool]
	closed arc.Atomic[bool]
}
fn signal() arc.Arc[Signal] { return arc.new(Signal{ sent: arc.new_atomic(false), closed: arc.new_atomic(false) }) }
@[markused]
fn (mut value Signal) drop() { value.sent.drop(); value.closed.drop() }

pub struct CancellationSender implements Drop { mut: state arc.Arc[Signal] }
pub struct CancellationReceiver implements Drop { mut: state arc.Arc[Signal] }
struct CancellationChannel { mut: senders []CancellationSender; receivers []CancellationReceiver }
fn cancellation_channel() CancellationChannel {
	state := signal()
	return CancellationChannel{ senders: [CancellationSender{ state: state.clone() }], receivers: [CancellationReceiver{ state: state }] }
}
pub fn (sender &CancellationSender) send() { sender.state.get().sent.store(true) }
pub fn (receiver &CancellationReceiver) is_ready() bool { return receiver.state.get().sent.load() || receiver.state.get().closed.load() }
@[markused]
pub fn (mut sender CancellationSender) drop() { sender.state.get().closed.store(true); sender.state.drop() }
@[markused]
pub fn (mut receiver CancellationReceiver) drop() { receiver.state.drop() }

// Captured Option<oneshot::Sender> is taken only once. Closing the observer also
// wakes its receiver, matching reconnect_ended_rx.await.ok().
pub struct ReconnectObserver implements Drop { mut: state arc.Arc[Signal] }
pub fn (observer &ReconnectObserver) changed(state ConnectionState) {
	if state != .reconnecting { observer.state.get().sent.compare_and_swap(false, true) }
}
@[markused]
pub fn (mut observer ReconnectObserver) drop() { observer.state.get().closed.store(true); observer.state.drop() }

pub struct ReconnectTask implements Drop {
mut:
	state arc.Arc[Signal]
	subscriptions []NativeOwner
}
pub fn wait_while_reconnecting(client &arc.Arc[Entity], mut host Host) ReconnectTask {
	state := signal()
	subscription := host.observe_remote_client(client.clone(), ReconnectObserver{ state: state.clone() })
	return ReconnectTask{ state: state, subscriptions: [subscription] }
}
pub fn (task &ReconnectTask) poll() bool { return task.state.get().sent.load() || task.state.get().closed.load() }
@[markused]
pub fn (mut task ReconnectTask) drop() {
	for task.subscriptions.len > 0 { drop_owned(task.subscriptions.pop()) }
	unsafe { task.subscriptions.free() }
	task.state.drop()
}
