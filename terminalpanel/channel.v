// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpanel

import sync.arc
import time

fn new_channel() Channel {
	receiver := Delivery{ core: arc.new(DeliveryCore{ storage: DeliveryStorage{ outcomes: [Outcome{}] } }) }
	sender := Sender{ core: arc.new(SenderCore{ delivery: clone_delivery(&receiver) }) }
	return Channel{ sender: sender, receiver: receiver }
}

pub fn clone_delivery(value &Delivery) Delivery { return Delivery{ core: value.core.clone() } }

pub fn (value &Delivery) clone() Delivery { return clone_delivery(value) }

pub fn clone_sender(value &Sender) Sender { return Sender{ core: value.core.clone() } }

pub fn (value &Sender) clone() Sender { return clone_sender(value) }

@[markused]
pub fn (mut value Delivery) drop() { value.core.drop() }

@[markused]
pub fn (mut value Sender) drop() { value.core.drop() }

@[markused]
fn (mut value DeliveryCore) drop() {
	lock value.storage {
		value.storage.outcomes.clear()
	}
}

@[markused]
fn (mut value SenderCore) drop() {
	cancel_delivery(&value.delivery)
	value.delivery.core.drop()
}

fn cancel_delivery(delivery &Delivery) {
	mut core := delivery.core.get()
	lock core.storage {
		if core.storage.outcomes[0].kind == .pending {
			core.storage.outcomes[0] = Outcome{ kind: .failed, error_text: 'oneshot sender was cancelled' }
		}
	}
}

fn send_outcome(sender &Sender, outcome &Outcome) {
	mut core := sender.core.get().delivery.core.get()
	lock core.storage {
		if core.storage.outcomes[0].kind == .pending { core.storage.outcomes[0] = outcome.clone() }
	}
}

fn delivery_outcome(delivery &Delivery) Outcome {
	mut core := delivery.core.get()
	rlock core.storage {
		return core.storage.outcomes[0].clone()
	}
}

fn monotonic_ns() u64 { return u64(time.sys_mono_now()) }

fn duration_debug(ns u64) string {
	if ns == 0 { return '0ns' }
	if ns < 1000 { return '${ns}ns' }
	if ns < 1000000 { return duration_decimal(ns, 1000, 3, 'µs') }
	if ns < 1000000000 { return duration_decimal(ns, 1000000, 6, 'ms') }
	return duration_decimal(ns, 1000000000, 9, 's')
}

fn duration_decimal(ns u64, unit u64, digits int, label string) string {
	whole := ns / unit
	remainder := ns % unit
	if remainder == 0 { return '${whole}${label}' }
	raw := remainder.str()
	padding := '0'.repeat(digits - raw.len)
	fraction := '${padding}${raw}'.trim_right('0')
	return '${whole}.${fraction}${label}'
}
