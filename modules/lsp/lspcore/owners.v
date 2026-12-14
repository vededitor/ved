// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

import sync.arc

// Native payloads are owned values, never numeric lifetime substitutes.
pub interface NativeResource {
	release()
}

struct ResourceOwner implements Drop {
mut:
	values []NativeResource
}

@[markused]
fn (mut owner ResourceOwner) drop() {
	for owner.values.len > 0 {
		value := owner.values.pop()
		value.release()
		drop_owned(value)
	}
	owner.values = []NativeResource{}
}

pub struct Resource implements IClone, Drop {
mut:
	owner arc.Arc[ResourceOwner]
}

pub fn resource(value NativeResource) Resource {
	return Resource{ owner: arc.new(ResourceOwner{ values: [value] }) }
}

pub fn (value &Resource) clone() Resource { return Resource{ owner: value.owner.clone() } }

pub fn (value &Resource) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &'a Resource) borrow['a]() &'a NativeResource { return &value.owner.get().values[0] }

@[markused]
pub fn (mut value Resource) drop() { value.owner.drop() }

pub interface NativeDecoder {
	is_unit() bool
	decode(raw string) !Payload
	release()
}

struct DecoderOwner implements Drop {
mut:
	values []NativeDecoder
}

@[markused]
fn (mut owner DecoderOwner) drop() {
	for owner.values.len > 0 {
		value := owner.values.pop()
		value.release()
		drop_owned(value)
	}
	owner.values = []NativeDecoder{}
}

pub struct Decoder implements IClone, Drop {
mut:
	owner arc.Arc[DecoderOwner]
}

pub fn decoder(value NativeDecoder) Decoder {
	return Decoder{ owner: arc.new(DecoderOwner{ values: [value] }) }
}

pub fn (value &Decoder) clone() Decoder { return Decoder{ owner: value.owner.clone() } }

pub fn (value &Decoder) is_unit() bool { return value.owner.get().values[0].is_unit() }

pub fn (value &Decoder) decode(raw string) !Payload {
	return value.owner.get().values[0].decode(raw)
}

@[markused]
pub fn (mut value Decoder) drop() { value.owner.drop() }

pub interface JobPayload {
mut:
	poll() !bool
}

pub struct Job implements Drop {
mut:
	values []JobPayload
}

pub fn job(value JobPayload) Job { return Job{ values: [value] } }

pub fn (mut value Job) poll() !bool {
	assert value.values.len == 1
	return value.values[0].poll()
}

@[markused]
pub fn (mut value Job) drop() {
	for value.values.len > 0 {
		payload := value.values.pop()
		drop_owned(payload)
	}
	value.values = []JobPayload{}
}

pub interface NativeTask {
	poll() !TaskPoll
	cancel()
	detach()
	release()
}

pub struct Task implements Drop {
mut:
	values    []NativeTask
	completed bool
}

pub fn task(value NativeTask) Task { return Task{ values: [value] } }

pub fn (mut value Task) poll() !TaskPoll {
	assert value.values.len == 1
	result := value.values[0].poll()!
	if result != .pending { value.completed = true }
	return result
}

pub fn (mut value Task) detach() {
	assert value.values.len == 1
	native := value.values.pop()
	native.detach()
	native.release()
	drop_owned(native)
	value.completed = true
}

@[markused]
pub fn (mut value Task) drop() {
	for value.values.len > 0 {
		native := value.values.pop()
		if !value.completed { native.cancel() }
		native.release()
		drop_owned(native)
	}
	value.values = []NativeTask{}
}

pub interface NativeTimer {
	poll() bool
	cancel()
	release()
}

pub struct Timer implements Drop {
mut:
	values    []NativeTimer
	completed bool
pub:
	duration_ns u64
	never       bool
}

pub fn timer(value NativeTimer, duration_ns u64) Timer {
	return Timer{ values: [value], duration_ns: duration_ns }
}

pub fn never_timer() Timer { return Timer{ never: true } }

pub fn (mut value Timer) poll() bool {
	if value.never { return false }
	if value.completed { return true }
	assert value.values.len == 1
	value.completed = value.values[0].poll()
	return value.completed
}

@[markused]
pub fn (mut value Timer) drop() {
	for value.values.len > 0 {
		native := value.values.pop()
		if !value.completed { native.cancel() }
		native.release()
		drop_owned(native)
	}
	value.values = []NativeTimer{}
}

pub interface NativeExecutor {
	spawn(work Job, foreground bool) Task
	timer(duration_ns u64) Timer
	now_ns() u64
	yield_now()
	log(level LogLevel, message string)
	release()
}

pub enum LogLevel {
	trace
	debug
	info
	warning
	error
}

struct ExecutorOwner implements Drop {
mut:
	values []NativeExecutor
}

@[markused]
fn (mut owner ExecutorOwner) drop() {
	for owner.values.len > 0 {
		native := owner.values.pop()
		native.release()
		drop_owned(native)
	}
	owner.values = []NativeExecutor{}
}

pub struct Executor implements IClone, Drop {
mut:
	owner arc.Arc[ExecutorOwner]
}

pub fn executor(value NativeExecutor) Executor {
	return Executor{ owner: arc.new(ExecutorOwner{ values: [value] }) }
}

pub fn (value &Executor) clone() Executor { return Executor{ owner: value.owner.clone() } }

pub fn (value &Executor) spawn(work Job, foreground bool) Task {
	return value.owner.get().values[0].spawn(work, foreground)
}

pub fn (value &Executor) detach(work Job, foreground bool) {
	mut pending := value.spawn(work, foreground)
	pending.detach()
}

pub fn (value &Executor) timer(duration_ns u64) Timer {
	return value.owner.get().values[0].timer(duration_ns)
}

pub fn (value &Executor) now_ns() u64 { return value.owner.get().values[0].now_ns() }

pub fn (value &Executor) yield_now() { value.owner.get().values[0].yield_now() }

pub fn (value &Executor) log(level LogLevel, message string) {
	value.owner.get().values[0].log(level, message)
}

@[markused]
pub fn (mut value Executor) drop() { value.owner.drop() }

fn log_error(executor &Executor, error IError) {
	message := error.msg()
	executor.log(.error, message.clone())
	drop_owned(message)
	drop_owned(error)
}

pub struct ResponsePoll {
pub:
	ready bool
pub mut:
	values []Payload
}

pub interface NativeResponseFuture {
	poll() !ResponsePoll
	cancel()
	release()
}

pub struct ResponseFuture implements Drop {
mut:
	values    []NativeResponseFuture
	completed bool
}

pub fn response_future(value NativeResponseFuture) ResponseFuture {
	return ResponseFuture{ values: [value] }
}

pub fn (mut future ResponseFuture) poll() !ResponsePoll {
	assert future.values.len == 1
	result := future.values[0].poll() or {
		future.completed = true
		return take_connection_error(err)
	}
	if result.ready { future.completed = true }
	return result
}

@[markused]
pub fn (mut future ResponseFuture) drop() {
	for future.values.len > 0 {
		native := future.values.pop()
		if !future.completed { native.cancel() }
		native.release()
		drop_owned(native)
	}
	future.values = []NativeResponseFuture{}
}

pub interface NativeReader {
	poll_line() !ReadPoll
	cancel()
	release()
}

pub struct Reader implements Drop {
mut:
	values []NativeReader
}

pub fn reader(value NativeReader) Reader { return Reader{ values: [value] } }

pub fn (mut value Reader) poll_line() !ReadPoll {
	assert value.values.len == 1
	return value.values[0].poll_line()
}

@[markused]
pub fn (mut value Reader) drop() {
	for value.values.len > 0 {
		native := value.values.pop()
		native.cancel()
		native.release()
		drop_owned(native)
	}
	value.values = []NativeReader{}
}

pub interface NativeWriteFuture {
	poll() !bool
	cancel()
	release()
}

pub struct WriteFuture implements Drop {
mut:
	values    []NativeWriteFuture
	completed bool
}

pub fn write_future(value NativeWriteFuture) WriteFuture { return WriteFuture{ values: [value] } }

pub fn (mut value WriteFuture) poll() !bool {
	assert value.values.len == 1
	value.completed = value.values[0].poll() or {
		value.completed = true
		return take_connection_error(err)
	}
	return value.completed
}

@[markused]
pub fn (mut value WriteFuture) drop() {
	for value.values.len > 0 {
		native := value.values.pop()
		if !value.completed { native.cancel() }
		native.release()
		drop_owned(native)
	}
	value.values = []NativeWriteFuture{}
}

pub interface NativeWriter {
	write_all(bytes []u8) WriteFuture
	flush() WriteFuture
	release()
}

pub struct Writer implements Drop {
mut:
	values []NativeWriter
}

pub fn writer(value NativeWriter) Writer { return Writer{ values: [value] } }

pub fn (value &Writer) write_all(bytes []u8) WriteFuture { return value.values[0].write_all(bytes) }

pub fn (value &Writer) flush() WriteFuture { return value.values[0].flush() }

@[markused]
pub fn (mut value Writer) drop() {
	for value.values.len > 0 {
		native := value.values.pop()
		native.release()
		drop_owned(native)
	}
	value.values = []NativeWriter{}
}

pub interface NativeProcess {
	id() u32
	kill() !
	release()
}

pub struct Process implements Drop {
mut:
	values []NativeProcess
}

pub fn process(value NativeProcess) Process { return Process{ values: [value] } }

pub fn (value &Process) id() u32 { return value.values[0].id() }

pub fn (mut value Process) kill() ! { return value.values[0].kill() }

@[markused]
pub fn (mut value Process) drop() {
	for value.values.len > 0 {
		native := value.values.pop()
		native.release()
		drop_owned(native)
	}
	value.values = []NativeProcess{}
}

pub struct ProcessState {
pub mut:
	values []Process
}

pub interface NativeInputHandler {
	next() !IncomingPoll
	finish() !bool
	cancel()
	release()
}

pub struct InputHandler implements Drop {
mut:
	values []NativeInputHandler
}

pub fn input_handler(value NativeInputHandler) InputHandler {
	return InputHandler{ values: [value] }
}

pub fn (mut value InputHandler) next() !IncomingPoll { return value.values[0].next() }

pub fn (mut value InputHandler) finish() !bool { return value.values[0].finish() }

@[markused]
pub fn (mut value InputHandler) drop() {
	for value.values.len > 0 {
		native := value.values.pop()
		native.cancel()
		native.release()
		drop_owned(native)
	}
	value.values = []NativeInputHandler{}
}

// fetch_add uses sequentially consistent atomic storage, as in AtomicI32.
pub struct AtomicId implements IClone, Drop {
mut:
	value arc.Atomic[int]
}

pub fn atomic_id(initial int) AtomicId { return AtomicId{ value: arc.new_atomic(initial) } }

pub fn (id &AtomicId) clone() AtomicId { return AtomicId{ value: id.value.clone() } }

pub fn (id &AtomicId) next() int { return id.value.add(1) }

pub fn (id &AtomicId) load() int { return id.value.load() }

@[markused]
pub fn (mut id AtomicId) drop() { id.value.drop() }

// Native executors preserve the Option<()> result of the joined input task.
// An error from poll is logged by the executor and produces none_value.
pub fn (value &Job) completion() TaskPoll {
	payload := &value.values[0]
	if payload is EmptyInputJob { return .none_value }
	if payload is JoinInputJob {
		return if payload.values[0] || payload.values[1] { .value } else { .none_value }
	}
	if payload is LoggedJob {
		return if payload.failed { .none_value } else { payload.jobs[0].completion() }
	}
	return .value
}

struct LoggedJob implements Drop {
mut:
	jobs     []Job
	executor Executor
	failed   bool
}

fn logged_job(work Job, executor Executor) Job {
	return job(LoggedJob{ jobs: [work], executor: executor })
}

fn (mut work LoggedJob) poll() !bool {
	return work.jobs[0].poll() or {
		log_error(&work.executor, err)
		work.failed = true
		true
	}
}

@[markused]
fn (mut work LoggedJob) drop() {
	work.jobs = []Job{}
	work.executor.drop()
}
