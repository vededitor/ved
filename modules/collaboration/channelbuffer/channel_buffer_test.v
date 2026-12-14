// vtest vflags: -ownership -enable-globals
module channelbuffer

import modules.collaboration.channelstore
import modules.collaboration.channelview
import modules.collaboration.dbbuffers
import sync.arc

__global released_subscriptions int

fn unsubscribe(_ u64) { released_subscriptions++ }

struct Fixture {
mut:
	id u64 = 77
	invalid bool
	fail_subscription bool
	subscriptions int
	opens int
	leaves int
	applied int
	sent []dbbuffers.OperationKind
	removed []u16
	events []channelview.BufferEvent
	handlers []Handler
	notifications int
	clock u32
	acks []Acknowledgement
	detached []Acknowledgement
}

fn peer(server u32, replica u32) dbbuffers.Collaborator {
	return dbbuffers.Collaborator{
		peer_id: dbbuffers.ConnectionId{owner_id: server, id: 1}
		replica_id: replica
		user_id: 12
		committer_name: 'user-${server}'
	}
}

fn (mut h Fixture) register(handler Handler) { h.handlers << handler }

fn (mut h Fixture) join(id u64) !dbbuffers.JoinedBuffer {
	assert id == 5
	return dbbuffers.JoinedBuffer{
		buffer_id: h.id
		replica_id: 65539
		epoch: 9
		base_text: 'abc'
		operations: [dbbuffers.Operation{kind: if h.invalid { dbbuffers.OperationKind.absent } else { dbbuffers.OperationKind.edit }}]
		collaborators: [peer(1, 4), peer(2, 6)]
	}
}

fn (mut h Fixture) capability(channel u64) channelstore.Capability {
	assert channel == 5
	return .read_only
}

fn (mut h Fixture) open_remote(channel u64, id u64, replica u16, capability channelstore.Capability, text string) !arc.Arc[channelstore.NativeBuffer] {
	h.opens++
	assert capability == .read_only
	assert replica == 3 && text == 'abc'
	return arc.new(channelstore.NativeBuffer{id: id, channel_id: channel})
}

fn (mut h Fixture) apply(id u64, ops []dbbuffers.Operation) ! {
	assert id == 77
	h.applied += ops.len
}

fn (mut h Fixture) subscribe(id u64) !channelstore.Subscription {
	assert h.applied > 0
	if h.fail_subscription { return error('offline') }
	h.subscriptions++
	return channelstore.Subscription{id: id, release: unsubscribe}
}

fn (mut h Fixture) remove_peer(_ u64, replica u16) { h.removed << replica }
fn (mut h Fixture) send_operation(_ u64, op dbbuffers.Operation) ! { h.sent << op.kind }
fn (mut h Fixture) leave(id u64) ! {
	assert id == 5
	h.leaves++
}
fn (mut h Fixture) version(id u64) dbbuffers.GlobalVersion {
	assert id == 77
	mut version := dbbuffers.GlobalVersion{}
	version.observe(2, h.clock)
	return version
}
fn (mut h Fixture) acknowledge(ack Acknowledgement) ! { h.acks << ack }
fn (mut h Fixture) detach(ack Acknowledgement) { h.detached << ack }
fn (mut h Fixture) find_channel(id u64) ?arc.Arc[channelstore.Channel] {
	return arc.new(channelstore.Channel{id: id})
}
fn (mut h Fixture) emit(event channelview.BufferEvent) { h.events << event }
fn (mut h Fixture) notify() { h.notifications++ }

fn open_fixture(mut host Fixture) !ChannelBuffer {
	return new(5, arc.new(channelstore.NativeUserStore{id: 8}), mut host)
}

fn test_join_and_collaborator_replacement() ! {
	mut h := Fixture{}
	init(mut h)
	assert h.handlers == [Handler.operations, .collaborators]
	mut b := open_fixture(mut h)!
	assert b.remote_id() == 77 && b.epoch() == 9 && b.replica_id() == 3
	assert b.buffer().get().channel_id == 5
	assert b.user_store().get().id == 8
	channel := b.channel(mut h) or { panic('missing channel') }
	assert channel.get().id == 5
	before := b.collaborators()
	assert before.len == 2
	b.handle_update_channel_buffer_collaborators([peer(2, 6), peer(2, 7)], mut h)
	assert h.removed == [u16(4)]
	assert b.collaborators().len == 1
	key := peer_key(dbbuffers.ConnectionId{owner_id: 2, id: 1})
	assert b.collaborators()[key].replica_id == 7
	assert (before[key].committer_name or { '' }) == 'user-2'
	assert h.events == [channelview.BufferEvent.collaborators_changed, .collaborators_changed]
	assert h.notifications == 2
	b.release(mut h)
}

fn test_join_and_update_validation() ! {
	for failure in 0 .. 3 {
		mut h := Fixture{id: if failure == 0 { u64(0) } else { u64(77) }, invalid: failure == 1, fail_subscription: failure == 2}
		open_fixture(mut h) or {
			assert h.opens == if failure == 2 { 1 } else { 0 }
			assert h.notifications == 0
			continue
		}
		assert false
	}
	mut host := Fixture{}
	b := open_fixture(mut host)!
	b.handle_update_channel_buffer([dbbuffers.Operation{kind: .edit}], mut host)!
	b.handle_update_channel_buffer([dbbuffers.Operation{kind: .edit}, dbbuffers.Operation{}], mut host) or {
		assert host.applied == 2 && host.notifications == 2
		b.release(mut host)
		return
	}
	assert false
}

fn test_edit_forwarding_and_reconnection() ! {
	released_subscriptions = 0
	mut h := Fixture{}
	mut b := open_fixture(mut h)!
	weak := b.remote.downgrade()
	b.connected(mut h)
	assert h.subscriptions == 1
	b.on_buffer_update(BufferUpdate{kind: .remote_operation}, false, mut h)
	b.on_buffer_update(BufferUpdate{kind: .edited}, false, mut h)
	for active in [true, false] {
		b.on_buffer_update(BufferUpdate{kind: .local_operation, operation: dbbuffers.Operation{kind: .update_selections}, empty_selections: true}, active, mut h)
	}
	b.set_rejoining(true)
	b.on_buffer_update(BufferUpdate{kind: .local_operation, operation: dbbuffers.Operation{kind: .edit}}, false, mut h)
	b.disconnect(mut h)
	b.disconnect(mut h)
	assert !b.is_connected()
	assert released_subscriptions == 1
	h.fail_subscription = true
	b.connected(mut h)
	assert b.is_connected() && h.subscriptions == 1
	h.fail_subscription = false
	b.connected(mut h)
	b.channel_changed(mut h)
	b.on_buffer_update(BufferUpdate{kind: .local_operation, operation: dbbuffers.Operation{kind: .edit}}, false, mut h)
	assert h.sent == [dbbuffers.OperationKind.update_selections, .edit]
	assert h.events == [channelview.BufferEvent.collaborators_changed, .buffer_edited, .disconnected, .connected, .channel_changed]
	assert h.notifications == 3
	b.release(mut h)
	assert h.leaves == 1
	assert released_subscriptions == 2
	assert weak.upgrade() == none
}

fn test_acknowledgement_debounce_and_release() ! {
	mut h := Fixture{clock: 5}
	mut b := open_fixture(mut h)!
	b.acknowledge_buffer_version(0, mut h)
	h.clock = 8
	b.acknowledge_buffer_version(200, mut h)
	h.clock = 10
	b.poll(449, mut h)
	assert h.acks.len == 0
	b.poll(450, mut h)
	b.poll(500, mut h)
	assert h.acks.len == 1
	assert h.acks[0].buffer_id == 77 && h.acks[0].epoch == 9
	assert h.acks[0].version[2].timestamp == 8
	b.acknowledge_buffer_version(600, mut h)
	b.release(mut h)
	assert h.leaves == 1 && h.detached.len == 1
	assert h.detached[0].version[2].timestamp == 10
	assert !h.detached[0].due(849) && h.detached[0].due(850)
	mut other := open_fixture(mut h)!
	other.acknowledge_buffer_version(700, mut h)
	other.disconnect(mut h)
	other.release(mut h)
	assert h.leaves == 1 && h.detached.len == 1
}
