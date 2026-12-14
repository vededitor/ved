// SPDX-License-Identifier: GPL-3.0-or-later
module livekitclient

pub struct NativeEventPoll implements Owned {
pub:
	closed bool
pub mut:
	events []NativeEvent
}

pub struct RoomEventPoll implements Owned {
pub:
	closed bool
pub mut:
	events []RoomEvent
}

pub struct NativeEventStream implements Owned {
pub mut:
	native Resource
	@[required]
	next fn (&Resource) !NativeEventPoll
	@[required]
	wait_io fn () !
}

pub struct EventSender implements Owned {
pub mut:
	native Resource
	@[required]
	send fn (&Resource, RoomEvent) !
}

pub struct EventReceiver implements Owned {
pub mut:
	native Resource
	@[required]
	next fn (&Resource) !RoomEventPoll
}

pub fn (receiver &EventReceiver) poll() !RoomEventPoll {
	return receiver.next(&receiver.native)!
}

pub struct EventChannel implements Owned {
pub mut:
	sender EventSender
	receiver EventReceiver
}

pub struct EventForwarder implements Owned {
pub:
	events NativeEventStream
	sender EventSender
	@[required]
	trace fn (&string)
}

fn take_event_stream(mut stream NativeEventStream) NativeEventStream {
	return NativeEventStream{ native: take_resource(mut stream.native), next: stream.next, wait_io: stream.wait_io }
}

fn take_event_sender(mut sender EventSender) EventSender {
	return EventSender{ native: take_resource(mut sender.native), send: sender.send }
}

fn take_event_receiver(mut receiver EventReceiver) EventReceiver {
	return EventReceiver{ native: take_resource(mut receiver.native), next: receiver.next }
}

// The GPUI background adapter owns this entire worker. Cancellation must drop
// it, closing the SDK event stream and the converted channel's sender.
pub fn run_event_forwarder(forwarder EventForwarder) ! {
	for {
		mut poll := forwarder.events.next(&forwarder.events.native)!
		if poll.closed {
			if poll.events.len > 0 { return error('closed native event stream returned an event') }
			return
		}
		if poll.events.len == 0 {
			forwarder.events.wait_io()!
			continue
		}
		poll.events.reverse_in_place()
		for poll.events.len > 0 {
			if event := room_event_from_livekit(poll.events.pop(), forwarder.trace) {
				// Rust intentionally ignores tx.send(event).await errors and keeps
				// receiving native events until the SDK stream closes.
				forwarder.sender.send(&forwarder.sender.native, event) or {}
			}
		}
	}
}
