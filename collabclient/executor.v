// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import sync.arc

struct Pending implements IError {}

fn (_ Pending) msg() string { return 'collaboration coroutine pending' }

fn (_ Pending) code() int { return -32081 }

fn is_pending(error IError) bool { return error.code() == -32081 }

struct Runner implements Owned, Drop {
mut:
	records []Reply
	cursor  int
	active  []Operation
}

@[markused]
fn (mut value Runner) drop() {
	for i in 0 .. value.records.len { value.records[i].drop() }
	value.records = []Reply{}
	for i in 0 .. value.active.len { value.active[i].drop() }
	value.active = []Operation{}
}

fn (mut value Runner) restart() { value.cursor = 0 }

fn (mut value Runner) snapshot(reply Reply) Reply {
	mut current := reply
	defer { current.drop() }
	index := value.cursor
	value.cursor++
	if index < value.records.len { return value.records[index].clone() }
	assert index == value.records.len
	value.records << current.clone()
	return current.clone()
}

fn (mut value Runner) once() bool {
	index := value.cursor
	value.cursor++
	if index < value.records.len { return false }
	assert index == value.records.len
	value.records << Reply{}
	return true
}

fn (mut value Runner) raw(host &Host, request NativeRequest) !Reply {
	mut input := request
	defer { input.drop() }
	index := value.cursor
	value.cursor++
	if index < value.records.len { return value.records[index].clone() }
	assert index == value.records.len
	if value.active.len == 0 {
		operation := host.backend.begin(input.clone()) or {
			reply := Reply{ failure: err.msg(), error_kind: .other }
			value.records << reply.clone()
			return reply
		}
		value.active << operation
	}
	mut result := value.active[0].poll()
	defer { result.drop() }
	if !result.ready { return Pending{} }
	value.records << result.reply.clone()
	value.active[0].drop()
	value.active = []Operation{}
	return result.reply.clone()
}

fn (mut value Runner) require(host &Host, request NativeRequest) !Reply {
	mut reply := value.raw(host, request)!
	if reply.failure.len > 0 {
		failure := reply.failure.clone()
		reply.drop()
		return error(failure)
	}
	return reply
}

fn (mut value Runner) immediate(host &Host, request NativeRequest) !Reply {
	mut input := request
	defer { input.drop() }
	index := value.cursor
	value.cursor++
	if index < value.records.len { return value.records[index].clone() }
	assert index == value.records.len
	reply := host.backend.call(input.clone()) or { Reply{ failure: err.msg(), error_kind: .other } }
	value.records << reply.clone()
	return reply
}

fn (mut value Runner) immediate_void(host &Host, request NativeRequest) ! {
	mut reply := value.immediate(host, request)!
	defer { reply.drop() }
	if reply.failure.len > 0 { return error(reply.failure.clone()) }
}

fn (mut value Runner) concurrent(host &Host, request NativeRequest) !Reply {
	mut input := request
	defer { input.drop() }
	index := value.cursor
	value.cursor++
	if index < value.records.len { return value.records[index].clone() }
	assert index == value.records.len
	operation := host.backend.begin(input.clone())!
	reply := Reply{ operations: [operation] }
	value.records << reply.clone()
	return reply
}

pub enum TaskKind {
	read_credentials
	write_credentials
	delete_credentials
	has_credentials
	sign_in
	sign_in_optional
	connect
	connect_credentials
	set_connection
	authenticate_browser
	authenticate_admin
	rpc_url
	websocket
	sign_out
	cached_token
	refresh_token
	clear_refresh_token
	llm_request
	request
	request_envelope
	request_stream
	request_dynamic
	request_stream_dynamic
	handler
	response_handler
	optional_staff
	io_monitor
	incoming_reader
	reconnect_loop
	cloud_loop
	reconnect_action
}

struct Job implements Owned, Drop {
mut:
	kind     TaskKind
	clients  []Client
	host     Host
	input    NativeRequest
	runner   Runner
	stage    int
	delay    u64 = initial_reconnection_delay_ms
	deadline u64
	values   Reply
}

@[markused]
fn (mut value Job) drop() {
	value.runner.drop()
	value.input.drop()
	value.values.drop()
	for i in 0 .. value.clients.len { value.clients[i].drop() }
	value.clients = []Client{}
	value.host.drop()
}

struct TaskCell implements Owned, Drop {
mut:
	job       []Job
	done      bool
	cancelled bool
	result    Reply
}

@[markused]
fn (mut value TaskCell) drop() {
	for i in 0 .. value.job.len { value.job[i].drop() }
	value.job = []Job{}
	value.result.drop()
}

pub struct Task implements Owned, IClone, Drop {
	owner arc.Arc[TaskCell]
}

pub fn (value &Task) clone() Task { return Task{ owner: value.owner.clone() } }

@[markused]
pub fn (mut value Task) drop() { value.owner.drop() }

fn task(client Client, kind TaskKind, input NativeRequest) Task {
	return Task{ owner: arc.new(TaskCell{ job: [Job{ host: client.owner.get().host.clone(), clients: [client], kind: kind, input: input }] }) }
}

fn ready_task(reply Reply) Task {
	return Task{ owner: arc.new(TaskCell{ done: true, result: reply }) }
}

pub fn (value &Task) poll() NativePoll {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut cell := unsafe { value.owner.get() }
	if cell.cancelled && !cell.done {
		for i in 0 .. cell.job.len { cell.job[i].drop() }
		cell.job = []Job{}
		cell.done = true
		cell.result = Reply{ failure: 'task cancelled' }
	}
	if cell.done { return NativePoll{ ready: true, reply: cell.result.clone() } }
	cell.job[0].runner.restart()
	reply := execute_job(mut cell.job[0]) or {
		if is_pending(err) { return NativePoll{} }
		Reply{ failure: err.msg(), error_kind: .other }
	}
	cell.result = reply
	cell.job[0].drop()
	cell.job = []Job{}
	cell.done = true
	return NativePoll{ ready: true, reply: cell.result.clone() }
}

struct TaskLease implements Owned, Drop {
	owner arc.Weak[TaskCell]
}

@[markused]
fn (mut value TaskLease) drop() {
	if owner := value.owner.upgrade() {
		mut task := Task{ owner: owner }
		mut cell := unsafe { task.owner.get() }
		cell.cancelled = true
		task.drop()
	}
	value.owner.drop()
}

struct Executor implements Owned, Drop {
mut:
	tasks []Task
}

@[markused]
fn (mut value Executor) drop() {
	for i in 0 .. value.tasks.len { value.tasks[i].drop() }
	value.tasks = []Task{}
}

fn (value &Host) spawn(task Task) !TaskLease {
	mut owned := task
	defer { owned.drop() }
	if value.executor.len == 0 { return error('application executor unavailable') }
	mut owner := value.executor[0].upgrade() or { return error('application executor unavailable') }
	defer { owner.drop() }
	mut executor := unsafe { owner.get() }
	executor.tasks << owned.clone()
	return TaskLease{ owner: owned.owner.downgrade() }
}

fn (value &Host) detach(task Task) ! {
	mut owned := task
	defer { owned.drop() }
	if value.executor.len == 0 { return error('application executor unavailable') }
	mut owner := value.executor[0].upgrade() or { return error('application executor unavailable') }
	defer { owner.drop() }
	mut executor := unsafe { owner.get() }
	executor.tasks << owned.clone()
}
