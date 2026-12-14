// SPDX-License-Identifier: Apache-2.0
module iosplatform

import sync.arc

pub struct CredentialResult implements Owned, IClone {
pub:
	credentials []Credentials
}

pub struct TaskResult implements Owned, IClone {
pub:
	errors        []string
	paths_present bool
	paths         []string
	credentials   []Credentials
}

pub fn (result &TaskResult) ensure() ! {
	if result.errors.len > 0 { return error(result.errors[0].clone()) }
}

struct ChannelData {
mut:
	result        []TaskResult
	sender_open   bool = true
	receiver_open bool = true
	completed     bool
}

struct ChannelState implements Owned, Drop {
mut:
	data StateCell[ChannelData]
}

fn (mut state ChannelState) drop() { state.data.drop() }

pub struct Sender implements Owned, Drop {
mut:
	state    arc.Arc[ChannelState]
	released bool
}

pub struct Receiver implements Owned, Drop {
mut:
	state    arc.Arc[ChannelState]
	released bool
}

pub fn channel() (Sender, Receiver) {
	mut state := arc.new(ChannelState{ data: state_cell(ChannelData{}) })
	defer { state.drop() }
	return Sender{ state: state.clone() }, Receiver{ state: state.clone() }
}

pub fn (sender &Sender) send(result TaskResult) bool {
	state := sender.state.get()
	state.data.acquire()
	{
		defer { state.data.release() }
		mut data := unsafe { &state.data.value }
		if !data.receiver_open || data.completed {
			drop_owned(result)
			return false
		}
		data.completed = true
		data.result << result
		return true
	}
	return false
}

pub fn (mut sender Sender) drop() {
	if sender.released { return }
	sender.released = true
	state := sender.state.get()
	state.data.acquire()
	{
		defer { state.data.release() }
		mut data := unsafe { &state.data.value }
		data.sender_open = false
	}
	sender.state.drop()
}

pub fn (mut receiver Receiver) drop() {
	if receiver.released { return }
	receiver.released = true
	state := receiver.state.get()
	state.data.acquire()
	{
		defer { state.data.release() }
		mut data := unsafe { &state.data.value }
		data.receiver_open = false
		data.result = []TaskResult{}
	}
	receiver.state.drop()
}

pub fn (receiver &Receiver) try_receive() ?TaskResult {
	state := receiver.state.get()
	state.data.acquire()
	{
		defer { state.data.release() }
		mut data := unsafe { &state.data.value }
		if data.result.len > 0 { return data.result.pop() }
		if !data.sender_open && !data.completed {
			return TaskResult{ errors: ['oneshot sender was dropped'] }
		}
	}
	return none
}

pub struct Task implements Owned, Drop {
pub mut:
	receiver Receiver @[required]
	native   []Resource
}

pub fn (mut task Task) drop() {
	for mut value in task.native { value.drop() }
	task.native = []Resource{}
	task.receiver.drop()
}

pub fn (task &Task) try_receive() ?TaskResult { return task.receiver.try_receive() }

pub fn ready_task(result TaskResult) Task {
	mut sender, receiver := channel()
	sender.send(result)
	sender.drop()
	return Task{ receiver: receiver }
}

pub enum CredentialOperation {
	write
	read
	delete_
}

pub struct CredentialJob implements Owned, Drop {
pub:
	operation CredentialOperation
pub mut:
	native   Resource
	url      string
	username string
	password []u8
pub:
	api NativeApi
}

pub fn (mut job CredentialJob) drop() {
	job.native.drop()
	job.url = ''
	job.username = ''
	job.password = []u8{}
}

pub fn (job CredentialJob) execute() TaskResult {
	mut owned := job
	defer { owned.drop() }
	match owned.operation {
		.write {
			owned.api.keychain_write(&owned.native, &owned.url, &owned.username, &owned.password) or { return TaskResult{ errors: [err.msg()] } }
		}
		.read {
			result := owned.api.keychain_read(&owned.native, &owned.url) or { return TaskResult{ errors: [err.msg()] } }
			return TaskResult{ credentials: result.credentials.clone() }
		}
		.delete_ {
			owned.api.keychain_delete(&owned.native, &owned.url) or { return TaskResult{ errors: [err.msg()] } }
		}
	}
	return TaskResult{}
}
