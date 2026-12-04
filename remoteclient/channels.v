// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

import sync.arc

struct Flag {
mut:
	complete bool
}

struct BarrierToken implements Owned, Drop {
	flag arc.Arc[Flag]
}

@[markused]
fn (mut value BarrierToken) drop() {
	C.zrc_lock()
	mut flag := unsafe { value.flag.get() }
	flag.complete = true
	C.zrc_unlock()
	value.flag.drop()
}

struct Barrier implements Owned, IClone, Drop {
	token arc.Arc[BarrierToken]
}

fn (value &Barrier) clone() Barrier { return Barrier{ token: value.token.clone() } }

@[markused]
fn (mut value Barrier) drop() { value.token.drop() }

struct BarrierWait implements Owned, IClone, Drop {
	flag arc.Arc[Flag]
}

fn (value &BarrierWait) clone() BarrierWait { return BarrierWait{ flag: value.flag.clone() } }

@[markused]
fn (mut value BarrierWait) drop() { value.flag.drop() }

fn (value &BarrierWait) done() bool {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	return value.flag.get().complete
}

fn barrier() (Barrier, BarrierWait) {
	flag := arc.new(Flag{})
	return Barrier{ token: arc.new(BarrierToken{ flag: flag.clone() }) }, BarrierWait{ flag: flag.clone() }
}

pub struct Delivery implements Owned, IClone, Drop {
pub mut:
	message Envelope
	failure string
mut:
	barriers []Barrier
}

@[markused]
pub fn (mut value Delivery) drop() {
	value.message.drop()
	value.failure = ''
	for i in 0 .. value.barriers.len { value.barriers[i].drop() }
	value.barriers = []Barrier{}
}

struct QueueData implements Owned, Drop {
mut:
	items         []Delivery
	senders       int  = 1
	receiver_open bool = true
	capacity      int
}

@[markused]
fn (mut value QueueData) drop() {
	for i in 0 .. value.items.len { value.items[i].drop() }
	value.items = []Delivery{}
}

pub struct Sender implements Owned, IClone, Drop {
mut:
	owner arc.Arc[QueueData]
	open  bool = true
}

pub struct Receiver implements Owned, Drop {
mut:
	owner arc.Arc[QueueData]
	open  bool = true
}

pub struct QueuePoll implements Owned, Drop {
pub mut:
	status PollStatus
	items  []Delivery
}

@[markused]
pub fn (mut value QueuePoll) drop() {
	for i in 0 .. value.items.len { value.items[i].drop() }
	value.items = []Delivery{}
}

pub fn channel(capacity int) (Sender, Receiver) {
	owner := arc.new(QueueData{ capacity: capacity })
	return Sender{ owner: owner.clone() }, Receiver{ owner: owner.clone() }
}

pub fn (value &Sender) clone() Sender {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if value.open { data.senders++ }
	return Sender{ owner: value.owner.clone(), open: value.open }
}

@[markused]
pub fn (mut value Sender) drop() {
	if value.open {
		C.zrc_lock()
		mut data := unsafe { value.owner.get() }
		data.senders--
		C.zrc_unlock()
		value.open = false
	}
	value.owner.drop()
}

@[markused]
pub fn (mut value Receiver) drop() {
	if value.open {
		C.zrc_lock()
		mut data := unsafe { value.owner.get() }
		data.receiver_open = false
		for i in 0 .. data.items.len { data.items[i].drop() }
		data.items = []Delivery{}
		C.zrc_unlock()
		value.open = false
	}
	value.owner.drop()
}

pub fn (value &Sender) send(message Envelope) ! { value.deliver(Delivery{ message: message })! }

fn (value &Sender) deliver(delivery Delivery) ! {
	mut item := delivery
	defer { item.drop() }
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := value.owner.get()
	if !value.open || !data.receiver_open { return error('channel closed') }
	if data.capacity > 0 && data.items.len >= data.capacity { return error('channel full') }
	mut target := unsafe { value.owner.get() }
	target.items << item.clone()
}

pub fn (value &Receiver) poll() QueuePoll {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.items.len > 0 {
		item := data.items[0].clone()
		data.items[0].drop()
		data.items.delete(0)
		return QueuePoll{ status: .ready, items: [item] }
	}
	return QueuePoll{ status: if data.senders == 0 || !value.open {
		PollStatus.closed
	} else {
		PollStatus.pending
	} }
}

struct SignalData[T] implements Owned, Drop {
mut:
	values []T
	closed bool
}

@[markused]
fn (mut value SignalData[T]) drop() { value.values = []T{} }

pub struct Signal[T] implements Owned, Drop {
mut:
	owner arc.Arc[SignalData[T]]
	open  bool = true
}

pub struct SignalWait[T] implements Owned, IClone, Drop {
	owner arc.Arc[SignalData[T]]
}

pub struct SignalPoll[T] implements Owned {
pub mut:
	status PollStatus
	values []T
}

pub fn signal[T]() Signal[T] { return Signal[T]{ owner: arc.new(SignalData[T]{}) } }

pub fn (mut value Signal[T]) set(item T) {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	if !value.open { drop_owned(item); return }
	mut data := unsafe { value.owner.get() }
	data.values = [item]
	data.closed = true
	value.open = false
}

pub fn (value &Signal[T]) wait() SignalWait[T] {
	return SignalWait[T]{ owner: value.owner.clone() }
}

pub fn (value &SignalWait[T]) clone() SignalWait[T] {
	return SignalWait[T]{ owner: value.owner.clone() }
}

pub fn (value &SignalWait[T]) poll() SignalPoll[T] {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := value.owner.get()
	return SignalPoll[T]{ status: if data.values.len > 0 {
		PollStatus.ready
	} else if data.closed {
		PollStatus.closed
	} else {
		PollStatus.pending
	}, values: data.values.clone() }
}

@[markused]
pub fn (mut value Signal[T]) drop() {
	if value.open {
		C.zrc_lock()
		mut data := unsafe { value.owner.get() }
		data.closed = true
		C.zrc_unlock()
		value.open = false
	}
	value.owner.drop()
}

@[markused]
pub fn (mut value SignalWait[T]) drop() { value.owner.drop() }
