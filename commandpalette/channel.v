// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

import sync
import sync.arc

struct ChannelData implements Owned {
mut:
	messages     []MatchPayload
	sender_alive bool = true
	receivers    int  = 1
}

struct ChannelCell implements Owned {
mut:
	mutex NativeMutex
	data  ChannelData
}

struct ChannelGuard['a] implements Owned, Drop {
mut:
	cell   &'a ChannelCell
	data   &'a ChannelData
	locked bool = true
}

fn (cell &'a ChannelCell) borrow_mut['a]() ChannelGuard['a] {
	mut c := unsafe { cell }
	c.mutex.value.lock()
	return ChannelGuard{ cell: cell, data: unsafe { &c.data } }
}

@[markused]
fn (mut guard ChannelGuard) drop() {
	if guard.locked {
		mut c := unsafe { guard.cell }
		c.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct Sender implements Owned, Drop {
mut:
	owner arc.Arc[commandpalette.ChannelCell]
}

pub struct Receiver implements Owned, IClone, Drop {
mut:
	owner arc.Arc[commandpalette.ChannelCell]
}

struct Channel implements Owned {
mut:
	senders   []Sender
	receivers []Receiver
}

fn channel() Channel {
	owner := arc.new(ChannelCell{})
	mut c := unsafe { owner.get() }
	c.mutex.value = sync.new_mutex()
	c.mutex.initialized = true
	mut senders := []Sender{}
	senders << Sender{ owner: owner.clone() }
	mut receivers := []Receiver{}
	receivers << Receiver{ owner: owner }
	return Channel{ senders: senders, receivers: receivers }
}

@[markused]
fn (mut sender Sender) drop() {
	if sender.owner.strong_count() > 0 {
		mut guard := sender.owner.get().borrow_mut()
		guard.data.sender_alive = false
		drop_owned(guard)
	}
	sender.owner.drop()
}

pub fn (receiver &Receiver) clone() Receiver {
	mut guard := receiver.owner.get().borrow_mut()
	guard.data.receivers++
	drop_owned(guard)
	return Receiver{ owner: receiver.owner.clone() }
}

@[markused]
fn (mut receiver Receiver) drop() {
	if receiver.owner.strong_count() > 0 {
		mut abandoned := []MatchPayload{}
		mut guard := receiver.owner.get().borrow_mut()
		guard.data.receivers--
		if guard.data.receivers == 0 {
			for guard.data.messages.len > 0 { abandoned << guard.data.messages.pop() }
		}
		drop_owned(guard)
		drop_owned(abandoned)
	}
	receiver.owner.drop()
}

fn (sender &Sender) send(payload MatchPayload) ! {
	mut values := []MatchPayload{}
	values << payload
	mut guard := sender.owner.get().borrow_mut()
	available := guard.data.receivers > 0 && guard.data.messages.len == 0
	if available { guard.data.messages << values.pop() }
	drop_owned(guard)
	drop_owned(values)
	if !available { return error('command match channel is closed or full') }
}

pub enum DeliveryKind {
	pending
	value
	closed
	timeout
}

pub struct Delivery implements Owned {
pub:
	kind DeliveryKind
pub mut:
	values []MatchPayload
}

pub fn (receiver &Receiver) poll() Delivery {
	mut guard := receiver.owner.get().borrow_mut()
	mut values := []MatchPayload{}
	mut kind := DeliveryKind.pending
	if guard.data.messages.len > 0 {
		values << guard.data.messages.pop_left()
		kind = .value
	} else if !guard.data.sender_alive {
		kind = .closed
	}
	drop_owned(guard)
	return Delivery{ kind: kind, values: values }
}
