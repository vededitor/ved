// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxruntime

import os
import sync
import sync.arc
import time

#include "@VMODROOT/modules/sandbox/linuxsandboxruntime/native.h"
fn C.lsr_pair(&int) int
fn C.lsr_duplicate(int) int
fn C.lsr_shutdown(int) int
fn C.lsr_mkdir(&char) int
fn C.lsr_temp_id() u64
fn C.close(int) int

pub const supervisor_flag = '--zed-sandbox-linux-supervisor'
pub const helper_flag = '--zed-sandbox-linux-helper'
pub const control_fd = 3
pub const setup_fd = 3
pub const attach_fd = 4
const default_devices = ['/dev/null','/dev/zero','/dev/full','/dev/random','/dev/urandom','/dev/tty','/dev/ptmx','/dev/pts']

pub struct MutexOwner implements Owned, Drop { pub: ptr &sync.Mutex = sync.new_mutex() }
pub fn (mut owner MutexOwner) drop() { owner.ptr.destroy(); unsafe { free(owner.ptr) } }
pub struct OwnedFd implements Owned, Drop { pub: fd int; mut: closed bool }
pub fn (mut fd OwnedFd) drop() { if fd.closed { return }; fd.closed = true; if fd.fd >= 0 { C.close(fd.fd) } }
pub struct UntrustedCommand implements IClone { pub mut: cmd string; args []string; env map[string]string; cwd string }
pub interface AccessData { equal(other &AccessData) bool }
pub struct RequestedAccess implements Owned { pub: payload arc.Arc[AccessData] }
pub fn new_access(payload AccessData) RequestedAccess { return RequestedAccess{arc.new(payload)} }
pub fn (access &RequestedAccess) clone() RequestedAccess { return RequestedAccess{access.payload.clone()} }
pub fn (access &RequestedAccess) equals(other &RequestedAccess) bool { return access.payload.get().equal(other.payload.get()) }
pub struct AccessRequest implements IClone { pub: items []RequestedAccess; pid int; executable ?string }
pub struct Denial implements IClone { pub: requests []RequestedAccess; pid int; executable ?string }
pub struct OpenFile implements IClone { pub: pid int; path string; read bool; write bool }
pub enum AccessKind { allow deny ask }
pub struct WireAccess { pub: kind AccessKind; handler u64 }
pub struct WireFsRule implements IClone { pub: path string; literal bool; read ?WireAccess; write ?WireAccess; connect ?WireAccess }
pub struct WireNetRule implements IClone { pub: target string; access WireAccess }
pub struct WirePolicy implements IClone { pub mut: fs []WireFsRule; net []WireNetRule }
pub enum RuleKind { filesystem network }
pub struct WireRule implements IClone { pub: kind RuleKind; fs WireFsRule; net WireNetRule }
pub fn (mut policy WirePolicy) add(rule WireRule) { if rule.kind == .filesystem { policy.fs << rule.fs } else { policy.net << rule.net } }
pub interface PolicyRule { to_wire(mut registrar HandlerRegistrar) !WireRule }
pub struct SandboxPolicy implements Owned { pub: fs []PolicyRule; net []PolicyRule }
pub struct Decision implements Owned { pub: allow bool; remember []PolicyRule }
pub fn deny() Decision { return Decision{} }
pub interface AccessHandler { call(request AccessRequest, responder Responder) ! }
pub struct Handler implements Owned { pub: callback arc.Arc[AccessHandler] }
pub fn new_handler(callback AccessHandler) Handler { return Handler{arc.new(callback)} }
pub fn (handler &Handler) clone() Handler { return Handler{handler.callback.clone()} }
pub interface DenialHandler { call(denial Denial) ! }
pub enum RequestKind { create_sandbox update_policy destroy_sandbox attach_execution }
pub struct Request implements Owned { pub: kind RequestKind; sandbox u64; policy WirePolicy }
pub enum ResponseKind { done policy_updated error }
pub struct Response implements Owned { pub: kind ResponseKind; message string; still_open []OpenFile }
pub enum ZedMessageKind { request prompt_reply }
pub struct ZedMessage implements Owned { pub: kind ZedMessageKind; id u64; request Request; prompt u64; allow bool; remember []WireRule }
pub enum SupervisorMessageKind { response prompt prompt_cancelled denied }
pub struct SupervisorMessage implements Owned {
pub:
	kind SupervisorMessageKind
	id u64
	response Response
	sandbox u64
	handler u64
	prompt u64
	access AccessRequest
	denial Denial
}
pub struct ReceiveResult implements Owned { pub: message ?SupervisorMessage }
pub struct FdMap { pub: source int; target int }
pub struct ProcessSpec implements IClone { pub mut: executable string; args []string; stdin_null bool; mappings []FdMap }
pub interface ProcessChild { wait() ! }
pub struct CommandOutput implements Owned { pub: status int; stdout []u8; stderr []u8 }
// These are precisely the missing protocol/process/sys module operations.
// An unconnected implementation must return errors, never simulate a sandbox.
pub interface NativeOps {
	send(fd int, message &ZedMessage, descriptors &[]int) !
	receive(fd int) !ReceiveResult
	send_setup(fd int, command &UntrustedCommand) !
	spawn(command &ProcessSpec) !ProcessChild
	output(command &ProcessSpec) !CommandOutput
}
pub interface HiddenEntrypoints { supervisor() !; helper() ! }

pub struct HandlerEntry implements Owned { pub: sandbox u64; handler Handler }
@[heap]
pub struct HandlerTable {
	lock MutexOwner = MutexOwner{}
mut:
	handlers map[u64]HandlerEntry
	denial_handlers map[u64]arc.Arc[DenialHandler]
	prompts map[u64]arc.Atomic[bool]
	next u64
}
// Native V mutexes do not poison; panic aborts. Acquiring this lock is the
// equivalent of Rust's recovered MutexGuard rather than losing shared state.
pub fn (table &HandlerTable) state() &sync.Mutex { return table.lock.ptr }
pub fn (table &HandlerTable) register(sandbox u64, handler &Handler) u64 {
	table.state().lock(); defer { table.state().unlock() }
	for id in table.handlers.keys() {
		entry := unsafe { &table.handlers[id] }
		if entry.sandbox == sandbox && arc.ptr_eq(&entry.handler.callback, &handler.callback) { return id }
	}
	mut state := unsafe { table }
	id := state.next; state.next++
	state.handlers[id] = HandlerEntry{sandbox, handler.clone()}
	return id
}
pub fn (table &HandlerTable) get(id u64) ?HandlerEntry {
	table.state().lock(); defer { table.state().unlock() }
	if id !in table.handlers { return none }
	entry := unsafe { &table.handlers[id] }
	return HandlerEntry{entry.sandbox, entry.handler.clone()}
}
pub fn (table &HandlerTable) retain(sandbox u64, keep &[]u64) {
	table.state().lock(); defer { table.state().unlock() }
	mut state := unsafe { table }
	for id in state.handlers.keys() { if state.handlers[id].sandbox == sandbox && id !in keep { state.handlers.delete(id) } }
}
pub fn (table &HandlerTable) denial_handler(sandbox u64) ?arc.Arc[DenialHandler] {
	table.state().lock(); defer { table.state().unlock() }
	if sandbox !in table.denial_handlers { return none }
	return table.denial_handlers[sandbox].clone()
}
pub fn (table &HandlerTable) track_prompt(prompt u64) arc.Atomic[bool] {
	cancelled := arc.new_atomic(false)
	table.state().lock()
	mut state := unsafe { table }
	state.prompts[prompt] = cancelled.clone()
	table.state().unlock()
	return cancelled
}
pub fn (table &HandlerTable) forget_prompt(prompt u64) {
	table.state().lock(); defer { table.state().unlock() }
	mut state := unsafe { table }; state.prompts.delete(prompt)
}
pub fn (table &HandlerTable) cancel_prompt(prompt u64) {
	table.state().lock(); defer { table.state().unlock() }
	mut state := unsafe { table }
	if prompt in state.prompts { state.prompts[prompt].store(true); state.prompts.delete(prompt) }
}
pub fn (table &HandlerTable) cancel_all_prompts() {
	table.state().lock(); defer { table.state().unlock() }
	mut state := unsafe { table }
	for id in state.prompts.keys() { state.prompts[id].store(true) }
	state.prompts.clear()
}

pub struct Control implements Owned { pub: descriptor OwnedFd; native arc.Arc[NativeOps] }
pub struct HandlerRegistrar implements Owned { pub: sandbox u64; table arc.Arc[HandlerTable]; pub mut: used []u64 }
pub fn (mut registrar HandlerRegistrar) register(handler &Handler) u64 {
	id := registrar.table.get().register(registrar.sandbox, handler)
	if id !in registrar.used { registrar.used << id }
	return id
}
pub struct Responder implements Owned, Drop {
pub:
	prompt u64
	sandbox u64
	handlers arc.Arc[HandlerTable]
	control arc.Arc[Control]
	cancelled arc.Atomic[bool]
mut:
	answered bool
}
pub fn (responder Responder) respond(decision Decision) { mut owned := responder; owned.send(decision) }
pub fn (responder &Responder) is_cancelled() bool { return responder.cancelled.load() }
pub fn (mut responder Responder) send(decision Decision) {
	if responder.answered { return }
	responder.answered = true
	responder.handlers.get().forget_prompt(responder.prompt)
	mut registrar := HandlerRegistrar{sandbox: responder.sandbox, table: responder.handlers.clone()}
	mut remember := []WireRule{}
	mut conversion_failed := false
	for i in 0 .. decision.remember.len {
		rule := decision.remember[i].to_wire(mut registrar) or { eprintln(err); conversion_failed = true; break }
		remember << rule
	}
	if conversion_failed { remember.clear() }
	reply := ZedMessage{kind: .prompt_reply, prompt: responder.prompt, allow: decision.allow && !conversion_failed, remember: remember}
	responder.control.get().native.get().send(responder.control.get().descriptor.fd, &reply, &[]int{}) or { eprintln('zed sandbox: answering prompt failed: ${err}') }
}
pub fn (mut responder Responder) drop() {
	if !responder.answered {
		bug := !responder.is_cancelled()
		// Deny before diagnosing: unanswered prompts have no timeout.
		responder.send(deny())
		if bug {
			$if debug { panic('a sandbox Responder was dropped without responding') }
			eprintln('[sandbox] a Responder was dropped without responding; denying')
		}
	}
	responder.handlers.drop(); responder.control.drop(); responder.cancelled.drop()
}

pub fn run_hidden_entrypoint_if_invoked(args &[]string, entries &HiddenEntrypoints) {
	if args.len < 2 { return }
	if args[1] == supervisor_flag { run_supervisor(entries) }
	if args[1] == helper_flag { entries.helper() or { eprintln(err); exit(1) }; exit(0) }
}
pub fn run_supervisor(entries &HiddenEntrypoints) { entries.supervisor() or { eprintln(err); exit(1) }; exit(0) }

@[heap]
struct ResponseSlot { lock MutexOwner = MutexOwner{}; done arc.Atomic[bool]; mut: response []Response }
@[heap]
struct Pending { lock MutexOwner = MutexOwner{}; mut: requests map[u64]arc.Arc[ResponseSlot] }
@[heap]
pub struct ContextInner implements Owned, Drop {
	executable string
	control arc.Arc[Control]
	pending arc.Arc[Pending]
	handlers arc.Arc[HandlerTable]
	next_request arc.Atomic[u64]
	next_sandbox arc.Atomic[u64]
mut:
	supervisors []ProcessChild
	readers []thread
	disposed bool
}
pub struct SandboxContext implements Owned { inner arc.Arc[ContextInner] }
pub fn new_context(native NativeOps) !SandboxContext { return with_executable(os.executable(), native) }
pub fn with_executable(executable string, native NativeOps) !SandboxContext {
	ours, theirs := seqpacket_pair()!
	mut command := ProcessSpec{executable: executable.clone(), args: [supervisor_flag], stdin_null: true}
	mappings := [FdMap{source: theirs.fd, target: control_fd}]
	child_fds := inherit_fds(mut command, &mappings)!
	supervisor := native.spawn(&command)!
	drop_owned(child_fds)
	control := arc.new(Control{ours, arc.new(native)})
	pending := arc.new(Pending{})
	handlers := arc.new(HandlerTable{})
	reader := spawn read_control(control.clone(), pending.clone(), handlers.clone())
	return SandboxContext{arc.new(ContextInner{executable: executable, control: control, pending: pending, handlers: handlers, next_request: arc.new_atomic(u64(0)), next_sandbox: arc.new_atomic(u64(0)), supervisors: [supervisor], readers: [reader]})}
}
pub fn (context &SandboxContext) create_sandbox(policy SandboxPolicy) !Sandbox {
	id := context.inner.get().next_sandbox.add(1)
	temp_dir := create_temp_dir()!
	// On failure, dropping this uncreated sandbox cleans the directory and
	// handlers without sending DestroySandbox to the supervisor.
	mut sandbox := Sandbox{context: context.inner.clone(), id: id, directory: temp_dir}
	wire := sandbox.to_wire(&policy)!
	context.inner.get().call(Request{kind: .create_sandbox, sandbox: id, policy: wire}, &[]int{})!
	sandbox.created = true
	return sandbox
}
fn read_control(control arc.Arc[Control], pending arc.Arc[Pending], handlers arc.Arc[HandlerTable]) {
	for {
		received := control.get().native.get().receive(control.get().descriptor.fd) or { eprintln('zed sandbox: reading from supervisor failed: ${err}'); break }
		message := received.message or { break }
		match message.kind {
			.response {
				pending.get().lock.ptr.lock()
				mut state := unsafe { pending.get() }
				if message.id in state.requests {
					slot := state.requests[message.id].clone()
					state.requests.delete(message.id)
					slot.get().lock.ptr.lock()
					mut response_slot := unsafe { slot.get() }
					response_slot.response << message.response
					slot.get().done.store(true)
					slot.get().lock.ptr.unlock()
				}
				pending.get().lock.ptr.unlock()
			}
			.prompt {
				entry := handlers.get().get(message.handler) or { deny_unknown(&control, message.prompt); continue }
				// A removed or cross-sandbox handler must never authorize a request.
				if entry.sandbox != message.sandbox { deny_unknown(&control, message.prompt); continue }
				responder := Responder{prompt: message.prompt, sandbox: message.sandbox, handlers: handlers.clone(), control: control.clone(), cancelled: handlers.get().track_prompt(message.prompt)}
				entry.handler.callback.get().call(message.access, responder) or { eprintln('zed sandbox: access handler failed; denying: ${err}') }
			}
			.prompt_cancelled { handlers.get().cancel_prompt(message.prompt) }
			.denied { if callback := handlers.get().denial_handler(message.sandbox) { callback.get().call(message.denial) or { eprintln('zed sandbox: denial handler failed: ${err}') } } }
		}
	}
	// Fail every waiter and cancel every outstanding responder when EOF arrives.
	pending.get().lock.ptr.lock()
	mut state := unsafe { pending.get() }
	for id in state.requests.keys() { state.requests[id].get().done.store(true) }
	state.requests.clear()
	pending.get().lock.ptr.unlock()
	handlers.get().cancel_all_prompts()
}
fn deny_unknown(control &arc.Arc[Control], prompt u64) {
	reply := ZedMessage{kind: .prompt_reply, prompt: prompt}
	control.get().native.get().send(control.get().descriptor.fd, &reply, &[]int{}) or { eprintln('zed sandbox: answering prompt failed: ${err}') }
}
pub fn (inner &ContextInner) call(request Request, fds &[]int) !Response {
	id := inner.next_request.add(1)
	slot := arc.new(ResponseSlot{done: arc.new_atomic(false)})
	inner.pending.get().lock.ptr.lock()
	mut pending := unsafe { inner.pending.get() }
	pending.requests[id] = slot.clone()
	inner.pending.get().lock.ptr.unlock()
	message := ZedMessage{kind: .request, id: id, request: request}
	inner.control.get().native.get().send(inner.control.get().descriptor.fd, &message, fds)!
	for !slot.get().done.load() { time.sleep(time.millisecond) }
	slot.get().lock.ptr.lock()
	mut response_slot := unsafe { slot.get() }
	if response_slot.response.len == 0 { slot.get().lock.ptr.unlock(); return error('sandbox supervisor exited') }
	response := response_slot.response.pop()
	slot.get().lock.ptr.unlock()
	if response.kind == .error { return error(response.message) }
	return response
}
pub fn (mut inner ContextInner) drop() {
	if inner.disposed { return }; inner.disposed = true
	// Shutdown, not close: reader and unanswered prompts share this socket.
	C.lsr_shutdown(inner.control.get().descriptor.fd)
	for inner.supervisors.len > 0 { child := inner.supervisors.pop(); child.wait() or { eprintln(err) } }
	for inner.readers.len > 0 { reader := inner.readers.pop(); reader.wait() }
	inner.control.drop(); inner.pending.drop(); inner.handlers.drop(); inner.next_request.drop(); inner.next_sandbox.drop()
	drop_owned(inner.executable)
	unsafe { inner.supervisors.free(); inner.readers.free() }
}

pub struct Sandbox implements Owned, Drop { context arc.Arc[ContextInner]; pub: id u64; mut: directory string; created bool; disposed bool }
pub fn (sandbox &'a Sandbox) temp_dir['a]() &'a string { return &sandbox.directory }
pub fn (sandbox &Sandbox) on_denial(handler DenialHandler) {
	table := sandbox.context.get().handlers.get()
	table.state().lock(); defer { table.state().unlock() }
	mut state := unsafe { table }; state.denial_handlers[sandbox.id] = arc.new(handler)
}
pub fn (sandbox &Sandbox) update_policy(policy &SandboxPolicy) ![]OpenFile {
	wire := sandbox.to_wire(policy)!
	response := sandbox.context.get().call(Request{kind: .update_policy, sandbox: sandbox.id, policy: wire}, &[]int{})!
	if response.kind != .policy_updated { return error('unexpected supervisor response: ${response.kind}') }
	return response.still_open
}
pub fn (sandbox &Sandbox) to_wire(policy &SandboxPolicy) !WirePolicy {
	mut registrar := HandlerRegistrar{sandbox: sandbox.id, table: sandbox.context.get().handlers.clone()}
	mut fs := []WireFsRule{}
	for device in default_devices { fs << allow_all(device.clone(), false) }
	for i in 0 .. policy.fs.len { rule := policy.fs[i].to_wire(mut registrar)!; fs << rule.fs }
	// Default devices come first, private TMPDIR last, so only defaults can
	// be overridden by user policy. Drop handlers no longer referenced.
	fs << allow_all(sandbox.directory.clone(), true)
	mut net := []WireNetRule{}
	for i in 0 .. policy.net.len { rule := policy.net[i].to_wire(mut registrar)!; net << rule.net }
	registrar.table.get().retain(sandbox.id, &registrar.used)
	return WirePolicy{fs, net}
}
fn allow_all(path string, literal bool) WireFsRule { return WireFsRule{path: path, literal: literal, read: WireAccess{kind: .allow}, write: WireAccess{kind: .allow}, connect: WireAccess{kind: .allow}} }
pub fn (sandbox &Sandbox) execute(command &UntrustedCommand) !ProcessChild { return sandbox.prepare(command)!.spawn() }
pub fn (sandbox &Sandbox) prepare(command &UntrustedCommand) !SandboxedCommand {
	supervisor_end, helper_attach := seqpacket_pair()!
	fds := [supervisor_end.fd]
	sandbox.context.get().call(Request{kind: .attach_execution, sandbox: sandbox.id}, &fds)!
	mut setup := command.clone()
	setup.env['TMPDIR'] = sandbox.directory.clone()
	zed_setup, helper_setup := seqpacket_pair()!
	// The setup message waits in the socket buffer until the helper reads it.
	sandbox.context.get().control.get().native.get().send_setup(zed_setup.fd, &setup)!
	mut process := ProcessSpec{executable: sandbox.context.get().executable.clone(), args: [helper_flag]}
	mappings := [FdMap{helper_setup.fd, setup_fd}, FdMap{helper_attach.fd, attach_fd}]
	child_fds := inherit_fds(mut process, &mappings)!
	return SandboxedCommand{process: process, descriptors: child_fds, native: sandbox.context.get().control.get().native.clone()}
}
pub fn (mut sandbox Sandbox) drop() {
	if sandbox.disposed { return }; sandbox.disposed = true
	sandbox.context.get().handlers.get().retain(sandbox.id, &[]u64{})
	if sandbox.created { sandbox.context.get().call(Request{kind: .destroy_sandbox, sandbox: sandbox.id}, &[]int{}) or { eprintln('zed sandbox: destroying sandbox failed: ${err}') } }
	// Destroy round-trip follows all earlier denials through the reader.
	table := sandbox.context.get().handlers.get()
	table.state().lock(); mut state := unsafe { table }; state.denial_handlers.delete(sandbox.id); table.state().unlock()
	os.rmdir_all(sandbox.directory) or { eprintln('zed sandbox: removing ${sandbox.directory} failed: ${err}') }
	sandbox.context.drop(); drop_owned(sandbox.directory)
}
pub struct SandboxedCommand implements Owned { mut: process ProcessSpec; descriptors []OwnedFd; native arc.Arc[NativeOps] }
pub fn (mut command SandboxedCommand) command_mut() &ProcessSpec { return &command.process }
pub fn (command SandboxedCommand) spawn() !ProcessChild { return command.native.get().spawn(&command.process) }
pub fn (command SandboxedCommand) output() !CommandOutput { return command.native.get().output(&command.process) }

pub fn create_temp_dir() !string {
	base := os.real_path(os.temp_dir())
	if base.len == 0 { return error('resolving the temporary directory') }
	path := os.join_path(base, 'zed-sandbox-${os.getpid()}-${C.lsr_temp_id()}-${time.now().nanosecond}')
	if C.lsr_mkdir(path.str) < 0 { return error('creating ${path}: ${os.last_error()}') }
	return path
}
pub fn seqpacket_pair() !(OwnedFd, OwnedFd) {
	mut fds := [2]int{}
	if C.lsr_pair(&fds[0]) < 0 { return error('creating sandbox socketpair: ${os.last_error()}') }
	return OwnedFd{fd: fds[0]}, OwnedFd{fd: fds[1]}
}
pub fn inherit_fds(mut command ProcessSpec, fds &[]FdMap) ![]OwnedFd {
	mut moved := []OwnedFd{}
	for mapping in fds {
		// Move every source above target range so dup2 cannot clobber another.
		high := C.lsr_duplicate(mapping.source)
		if high < 0 { return error('duplicating descriptor: ${os.last_error()}') }
		moved << OwnedFd{fd: high}
		command.mappings << FdMap{source: high, target: mapping.target}
	}
	// NativeOps.spawn must apply these mappings with async-signal-safe dup2
	// between fork/exec; dup2 clears CLOEXEC on the target descriptor.
	return moved
}
