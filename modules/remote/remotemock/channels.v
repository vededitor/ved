// SPDX-License-Identifier: GPL-3.0-or-later
module remotemock

import sync.arc

#flag -I @VMODROOT/modules/remote/remotemock
#include "mock_lock.h"
fn C.zrm_lock()
fn C.zrm_unlock()
fn C.zrm_next_id() u64

// The RPC envelope remains a typed external protobuf payload. The mock moves
// its bytes unchanged except when the configured interceptor modifies them.
pub struct Envelope implements IClone { pub mut: id u64 payload []u8 }
struct Queue implements Drop {
mut:
 messages []Envelope
 senders int = 1
 receiver bool = true
 capacity int
 dropped bool
}
fn (mut queue Queue) drop() { if queue.dropped { return }; queue.dropped = true; drop_owned(queue.messages) }
pub struct Sender implements IClone, Drop { owner arc.Arc[Queue] mut: open bool = true }
pub struct Receiver implements Drop { owner arc.Arc[Queue] mut: open bool = true }
pub struct QueuePoll { pub: ready bool closed bool message Envelope }
pub fn channel(capacity int) (Sender, Receiver) {
 owner := arc.new(Queue{capacity: capacity})
 return Sender{owner: owner.clone()}, Receiver{owner: owner}
}
pub fn (sender &Sender) clone() Sender {
 assert sender.open
 C.zrm_lock()
 mut queue := unsafe { sender.owner.get() }
 queue.senders++
 C.zrm_unlock()
 return Sender{owner: sender.owner.clone()}
}
fn (mut sender Sender) close_locked() {
 if !sender.open { return }; sender.open = false
 mut queue := unsafe { sender.owner.get() }
 queue.senders--
 sender.owner.drop()
}
pub fn (mut sender Sender) drop() {
 if !sender.open { return }
 C.zrm_lock(); sender.close_locked(); C.zrm_unlock()
}
fn (mut receiver Receiver) close_locked() {
 if !receiver.open { return }; receiver.open = false
 mut queue := unsafe { receiver.owner.get() }
 queue.receiver = false
 queue.messages.clear()
 receiver.owner.drop()
}
pub fn (mut receiver Receiver) drop() {
 if !receiver.open { return }
 C.zrm_lock(); receiver.close_locked(); C.zrm_unlock()
}
fn (sender &Sender) send_locked(message Envelope) ! {
 if !sender.open { return error('channel sender is closed') }
 mut queue := unsafe { sender.owner.get() }
 if !queue.receiver { return error('channel receiver is closed') }
 if queue.capacity > 0 && queue.messages.len >= queue.capacity { return error('channel is full') }
 queue.messages << message
}
pub fn (sender &Sender) send(message Envelope) ! {
 C.zrm_lock(); defer { C.zrm_unlock() }
 sender.send_locked(message)!
}
fn (receiver &Receiver) poll_locked() QueuePoll {
 if !receiver.open { return QueuePoll{closed: true} }
 mut queue := unsafe { receiver.owner.get() }
 if queue.messages.len > 0 {
  message := queue.messages[0].clone()
  queue.messages.delete(0)
  return QueuePoll{ready: true, message: message}
 }
 return QueuePoll{closed: queue.senders == 0}
}
pub fn (receiver &Receiver) poll() QueuePoll {
 C.zrm_lock(); defer { C.zrm_unlock() }
 return receiver.poll_locked()
}

struct ServerState implements Drop {
mut:
 incoming Receiver
 outgoing Sender
 generation u64
 dropped bool
}
fn (mut state ServerState) drop() {
 if state.dropped { return }; state.dropped = true
 state.incoming.drop(); state.outgoing.drop()
}
pub struct ServerClient implements IClone, Drop {
 owner arc.Arc[ServerState]
mut:
 dropped bool
}
fn new_server_client() ServerClient {
 mut outgoing, mut discarded_incoming := channel(0)
 mut discarded_outgoing, mut incoming := channel(0)
 discarded_incoming.drop(); discarded_outgoing.drop()
 return ServerClient{owner: arc.new(ServerState{incoming: incoming, outgoing: outgoing})}
}
pub fn (server &ServerClient) clone() ServerClient { return ServerClient{owner: server.owner.clone()} }
pub fn (mut server ServerClient) drop() { if server.dropped { return }; server.dropped = true; server.owner.drop() }
pub fn (server &ServerClient) reconnect(incoming Receiver, outgoing Sender) {
 C.zrm_lock(); defer { C.zrm_unlock() }
 mut state := unsafe { server.owner.get() }
 state.incoming.close_locked(); state.outgoing.close_locked()
 state.incoming = incoming; state.outgoing = outgoing; state.generation++
}
pub fn (server &ServerClient) send(message Envelope) ! {
 C.zrm_lock(); defer { C.zrm_unlock() }
 server.owner.get().outgoing.send_locked(message)!
}
pub fn (server &ServerClient) poll() QueuePoll {
 C.zrm_lock(); defer { C.zrm_unlock() }
 return server.owner.get().incoming.poll_locked()
}
pub fn (server &ServerClient) generation() u64 { C.zrm_lock(); defer { C.zrm_unlock() }; return server.owner.get().generation }
