// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

// Replay is an explicit coroutine transformation: completed external operations
// and local state checkpoints are memoized, so resuming recomputes only pure
// locals. Neither I/O nor notifications are repeated. Native pending operations
// retain their real resources until completion/cancellation.
struct Memo implements Owned, IClone, Drop {
mut:
	replies []Reply
	tasks   []Task
}

@[markused]
fn (mut memo Memo) drop() {
	for i in 0 .. memo.replies.len { memo.replies[i].drop() }
	memo.replies = []Reply{}
	for i in 0 .. memo.tasks.len { memo.tasks[i].drop() }
	memo.tasks = []Task{}
}

struct Runner implements Owned, Drop {
mut:
	dependencies Dependencies
	records      []Memo
	cursor       int
	active       []NativeOperation
	groups       []PendingGroup
	slots        []int
	finished     []bool
	deadlines    []u64
	timeouts     []u64
	descriptions []string
	replies      []Reply
	started      bool
	reserved     []string
	closed       bool
}

struct Yield implements IError {}

fn (_ Yield) msg() string { return 'extensionhost coroutine pending' }

fn (_ Yield) code() int { return -21001 }

fn is_yield(failure IError) bool { return failure.code() == -21001 }

fn (mut run Runner) restart() { run.cursor = 0 }

fn (mut run Runner) cached() ?&Memo {
	index := run.cursor
	run.cursor++
	if index < run.records.len { return &run.records[index] }
	assert index == run.records.len
	return none
}

fn (mut run Runner) remember(value Memo) { run.records << value }

struct RequestBatch implements Owned, Drop {
mut:
	values []NativeRequest
}

@[markused]
fn (mut batch RequestBatch) drop() { batch.values = []NativeRequest{} }

// Synchronous sibling parsers run as soon as their file is ready. A failed
// required config cancels pending siblings, preserving Rust try_join behavior.
fn (mut run Runner) raw_many(requests []NativeRequest, config_slot int, tasks_slot int, host &Host) ![]Reply {
	mut batch := RequestBatch{ values: requests }
	defer { batch.drop() }
	if cached := run.cached() { return cached.replies.clone() }
	if !run.started {
		run.started = true
		run.finished = []bool{len: batch.values.len}
		run.deadlines = []u64{len: batch.values.len}
		run.timeouts = []u64{len: batch.values.len}
		run.descriptions = []string{len: batch.values.len}
		run.replies = []Reply{len: batch.values.len}
		for index in 0 .. batch.values.len {
			run.timeouts[index] = batch.values[index].timeout_ms
			run.descriptions[index] = batch.values[index].timeout_description.clone()
			run.deadlines[index] = host.monotonic_ms() + batch.values[index].timeout_ms
			if operation := host.begin(&run.dependencies, batch.values[index].clone()) {
				run.active << operation
				run.slots << index
			} else {
				run.finished[index] = true
				run.replies[index] = Reply{ failure: err.msg() }
			}
		}
	}
	for index in 0 .. run.active.len {
		if config_slot >= 0 && run.finished[config_slot] && run.replies[config_slot].failure.len > 0 {
			break
		}
		slot := run.slots[index]
		if run.finished[slot] { continue }
		mut value := run.active[index].poll()
		defer { value.drop() }
		if value.status == .pending {
			if run.timeouts[slot] > 0 && host.monotonic_ms() >= run.deadlines[slot] {
				run.replies[slot] = Reply{ failure: 'timed out after ${duration_debug(run.timeouts[slot])} while ${run.descriptions[slot]}' }
				run.finished[slot] = true
				run.active[index].drop()
			}
			continue
		}
		if slot == config_slot && value.reply.failure.len == 0 {
			value.reply = decode_file_reply(&run.dependencies, &value.reply, .parse_language, host)
		} else if slot == tasks_slot && value.reply.failure.len == 0 {
			value.reply = decode_file_reply(&run.dependencies, &value.reply, .parse_tasks, host)
			if value.reply.failure.len > 0 { host.log(&value.reply.failure) }
		}
		run.replies[slot] = value.reply.clone()
		run.finished[slot] = true
		run.active[index].drop()
	}
	if config_slot >= 0 && run.finished[config_slot] && run.replies[config_slot].failure.len > 0 {
		for i in 0 .. run.active.len { run.active[i].drop() }
	} else {
		for done in run.finished { if !done { return Yield{} } }
	}
	result := run.replies.clone()
	run.remember(Memo{ replies: result.clone() })
	run.active = []NativeOperation{}
	run.slots = []int{}
	run.finished = []bool{}
	run.deadlines = []u64{}
	run.timeouts = []u64{}
	run.descriptions = []string{}
	run.replies = []Reply{}
	run.started = false
	return result
}

fn (mut run Runner) raw(request NativeRequest, host &Host) !Reply {
	mut values := run.raw_many([request], -1, -1, host)!
	defer {
		for i in 0 .. values.len { values[i].drop() }
		values = []Reply{}
	}
	return values[0].clone()
}

fn (mut run Runner) require(request NativeRequest, host &Host) !Reply {
	value := run.raw(request, host)!
	if value.failure.len > 0 { return error(value.failure.clone()) }
	return value
}

fn (mut run Runner) log(message string, host &Host) {
	if _ := run.cached() { return }
	host.log(&message)
	run.remember(Memo{})
}

fn (mut run Runner) emit(event Event, host &Host) {
	if _ := run.cached() { return }
	host.emit(event)
	run.remember(Memo{})
}

fn (mut run Runner) notify(host &Host) {
	if _ := run.cached() { return }
	host.notify()
	run.remember(Memo{})
}

fn (mut run Runner) await_task(task &Task) !Outcome {
	if cached := run.cached() { return outcome_from_reply(&cached.replies[0]) }
	if outcome := task.poll() {
		run.remember(Memo{ replies: [reply_from_outcome(&outcome)] })
		return outcome
	}
	return Yield{}
}

fn outcome_from_reply(reply &Reply) Outcome {
	return Outcome{ failure: reply.failure.clone(), extensions: reply.extensions.clone(), index: reply.index.clone(), language: LoadedLanguage{ config: reply.language.clone() }, text: reply.text.clone(), fingerprint: reply.fingerprint, resources: reply.resources.clone() }
}

fn reply_from_outcome(value &Outcome) Reply {
	return Reply{ failure: value.failure.clone(), extensions: value.extensions.clone(), index: value.index.clone(), language: value.language.config.clone(), text: value.text.clone(), fingerprint: value.fingerprint, resources: value.resources.clone() }
}

@[markused]
fn (mut run Runner) drop() {
	if run.closed { return }
	run.closed = true
	for index in 0 .. run.active.len { run.active[index].drop() }
	run.active = []NativeOperation{}
	run.groups = []PendingGroup{}
	run.records = []Memo{}
	run.replies = []Reply{}
	run.slots = []int{}
	run.finished = []bool{}
	run.deadlines = []u64{}
	run.timeouts = []u64{}
	run.descriptions = []string{}
	run.reserved = []string{}
	run.dependencies.drop()
}

fn copy_option[T](value ?T) ?T {
	if item := value {
		$if T is string || T is $struct || T is $array || T is $map {
			return item.clone()
		} $else {
			return item
		}
	}
	return none
}

// This task races a real native future against a monotonic deadline. The source
// select_biased polls the future first, including when both become ready.
pub struct TimeoutTask implements Owned, Drop {
mut:
	operation   NativeOperation
	timeout_ms  u64
	deadline    u64
	description string
	closed      bool
}

pub fn with_remote_sync_timeout(operation NativeOperation, timeout u64, description string, now u64) TimeoutTask {
	return TimeoutTask{ operation: operation, timeout_ms: timeout, deadline: now + timeout, description: description }
}

pub fn (mut task TimeoutTask) poll(now u64) NativePoll {
	if task.closed { return NativePoll{ status: .done } }
	result := task.operation.poll()
	if result.status != .pending {
		task.operation.drop()
		task.closed = true
		return result
	}
	if now >= task.deadline {
		task.operation.drop()
		task.closed = true
		return NativePoll{ status: .ready, reply: Reply{ failure: 'timed out after ${duration_debug(task.timeout_ms)} while ${task.description}' } }
	}
	return result
}

fn duration_debug(value u64) string {
	return if value % 1000 == 0 { '${value / 1000}s' } else { '${value}ms' }
}

@[markused]
pub fn (mut task TimeoutTask) drop() {
	task.operation.drop()
	unsafe { task.description.free() }
}

fn (mut run Runner) timestamp(host &Host) u64 {
	if cached := run.cached() { return cached.replies[0].fingerprint }
	value := host.monotonic_ms()
	run.remember(Memo{ replies: [Reply{ fingerprint: value }] })
	return value
}

fn (mut run Runner) release_resources_since(start int) {
	if _ := run.cached() { return }
	for i in start .. run.records.len {
		for j in 0 .. run.records[i].replies.len {
			for k in 0 .. run.records[i].replies[j].resources.len {
				run.records[i].replies[j].resources[k].drop()
			}
			run.records[i].replies[j].resources = []Service{}
		}
	}
	run.remember(Memo{})
}

struct PendingGroup implements Owned, Drop {
mut:
	operations []NativeOperation
	finished   []bool
}

@[markused]
fn (mut group PendingGroup) drop() {
	for i in 0 .. group.operations.len { group.operations[i].drop() }
	group.operations = []NativeOperation{}
	group.finished = []bool{}
}

fn (mut run Runner) start_group(requests []NativeRequest, host &Host) int {
	if cached := run.cached() { return int(cached.replies[0].fingerprint) }
	mut group := PendingGroup{}
	for request in requests {
		if operation := host.begin(&run.dependencies, request.clone()) {
			group.operations << operation
			group.finished << false
		}
	}
	index := run.groups.len
	run.groups << group
	run.remember(Memo{ replies: [Reply{ fingerprint: u64(index) }] })
	return index
}

fn (mut run Runner) finish_group(index int) ! {
	if _ := run.cached() { return }
	mut pending := false
	for i in 0 .. run.groups[index].operations.len {
		if run.groups[index].finished[i] { continue }
		result := run.groups[index].operations[i].poll()
		if result.status == .pending {
			pending = true
		} else {
			run.groups[index].finished[i] = true
			run.groups[index].operations[i].drop()
		}
	}
	if pending { return Yield{} }
	run.groups[index].drop()
	run.remember(Memo{})
}

fn (mut run Runner) release_resource_range(start int, end int) {
	if _ := run.cached() { return }
	for i in start .. end {
		for j in 0 .. run.records[i].replies.len {
			for k in 0 .. run.records[i].replies[j].resources.len {
				run.records[i].replies[j].resources[k].drop()
			}
			run.records[i].replies[j].resources = []Service{}
		}
	}
	run.remember(Memo{})
}

fn block_native(host &Host, dependencies &Dependencies, requests []NativeRequest) ![]Reply {
	mut batch := RequestBatch{ values: requests }
	defer { batch.drop() }
	return host.block_on(dependencies, &batch.values)!
}

struct ReplyBatch implements Owned, Drop {
mut:
	values []Reply
}

@[markused]
fn (mut batch ReplyBatch) drop() {
	for i in 0 .. batch.values.len { batch.values[i].drop() }
	batch.values = []Reply{}
}

fn decode_file_reply(dependencies &Dependencies, reply &Reply, kind NativeKind, host &Host) Reply {
	mut decoded := ReplyBatch{ values: block_native(host, dependencies, [NativeRequest{ kind: kind, text: reply.text.clone() }]) or { return Reply{ failure: err.msg() } } }
	defer { decoded.drop() }
	if decoded.values.len != 1 {
		return Reply{ failure: 'extensionhost: synchronous parser returned wrong arity' }
	}
	return decoded.values[0].clone()
}
