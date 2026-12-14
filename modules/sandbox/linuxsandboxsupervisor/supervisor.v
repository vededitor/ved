// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxsupervisor

import modules.sandbox.linuxsandboxruntime as rt
import sync.arc
import strconv

#flag -lpthread
#include "@VMODROOT/modules/sandbox/linuxsandboxsupervisor/condition.h"
struct C.lss_condition {}
fn C.lss_new() &C.lss_condition
fn C.lss_free(&C.lss_condition)
fn C.lss_lock(&C.lss_condition)
fn C.lss_unlock(&C.lss_condition)
fn C.lss_wait_second(&C.lss_condition)
fn C.lss_broadcast(&C.lss_condition)

pub const supervisor_flag = '--zed-sandbox-linux-supervisor'
pub const control_fd = 3
pub const max_receivers = 64
pub const spare_receivers = 2
const recent_decisions = 64
pub const pollin = 1
pub const pollerr = 8
pub const pollhup = 16
pub const pollnval = 32

struct Condition implements Owned, Drop { ptr &C.lss_condition = C.lss_new() }
fn (mut cond Condition) drop() { C.lss_free(cond.ptr) }
@[heap]
pub struct SandboxState {
pub:
	id u64
mut:
	policy_owner arc.Arc[rt.WirePolicy]
	lock rt.MutexOwner
}
pub fn new_sandbox_state(id u64, policy rt.WirePolicy) SandboxState {
	return SandboxState{id: id, policy_owner: arc.new(policy), lock: rt.MutexOwner{}}
}
pub fn (state &SandboxState) policy() arc.Arc[rt.WirePolicy] {
	state.lock.ptr.lock(); defer { state.lock.ptr.unlock() }
	return state.policy_owner.clone()
}
pub fn (state &SandboxState) modify_policy(modify fn (mut rt.WirePolicy)) {
	state.lock.ptr.lock(); defer { state.lock.ptr.unlock() }
	mut current := state.policy_owner.get().clone()
	modify(mut current)
	mut writable := unsafe { state }
	writable.policy_owner = arc.new(current)
}
pub fn (state &SandboxState) replace_policy(policy rt.WirePolicy) {
	state.lock.ptr.lock(); defer { state.lock.ptr.unlock() }
	mut writable := unsafe { state }; writable.policy_owner = arc.new(policy)
}
pub struct PromptReply implements Owned { pub: allow bool; remember []rt.WireRule }
pub interface Network { close(); ensure_udp_ports(shared_state &Shared, execution &Execution) }
pub struct Notification implements Owned { pub: bytes []u8 }
pub struct PollFd { pub: fd int; events int; revents int }
pub struct AttachInfo implements Owned { pub: present bool; helper_pid int; pub mut: descriptors []rt.OwnedFd }
pub struct ControlMessage implements Owned { pub: present bool; message rt.ZedMessage; descriptors []rt.OwnedFd }
pub struct FdEntry implements IClone { pub: name string; path ?string; directory bool; info ?string }
pub enum Permission { read write }

// Missing protocol, broker, process-tree, DNS/network and native syscall
// operations are explicit typed boundaries. No policy decision is guessed.
pub interface Native {
	ignore_sigpipe()
	set_parent_death_signal() !
	inherited_control() !rt.OwnedFd
	open_host_root() !rt.OwnedFd
	poll(descriptors &[]PollFd) ![]PollFd
	receive_control(fd int) !ControlMessage
	receive_attach(fd int) !AttachInfo
	send(fd int, message &rt.SupervisorMessage) !
	set_listener_flags(fd int, request u64, flags u64)
	spawn_receiver(work ReceiverWork) !
	receive_notification(fd int) ?Notification
	handle_notification(shared_state &Shared, execution &Execution, notification Notification)
	new_network(socket rt.OwnedFd) Network
	start_network(shared_state &Shared, execution &Execution, descriptors []rt.OwnedFd)
	access(policy &rt.WirePolicy, request &rt.RequestedAccess) rt.WireAccess
	fs_access(policy &rt.WirePolicy, path &string, permission Permission) rt.WireAccess
	processes(helper_pid int) []int
	fd_entries(pid int) ![]FdEntry
	executable(pid int) ?string
}

struct Receivers {
	leader rt.MutexOwner
	idle arc.Atomic[int]
	threads arc.Atomic[int]
}
@[heap]
pub struct Execution {
pub:
	listener rt.OwnedFd
	sandbox arc.Arc[SandboxState]
	helper_pid int
	network arc.Arc[Network]
	root_lock rt.MutexOwner = rt.MutexOwner{}
mut:
	root []rt.OwnedFd
	receivers Receivers
}
// The broker opens the mount namespace root once. The slot never changes after
// initialization, so its borrowed descriptor remains tied to this execution.
pub fn (execution &Execution) initialize_root(root rt.OwnedFd) bool {
	execution.root_lock.ptr.lock()
	defer { execution.root_lock.ptr.unlock() }
	if execution.root.len > 0 { return false }
	mut state := unsafe { execution }
	state.root << root
	return true
}
pub fn (execution &'a Execution) root_fd['a]() ?&'a rt.OwnedFd {
	execution.root_lock.ptr.lock()
	defer { execution.root_lock.ptr.unlock() }
	if execution.root.len == 0 { return none }
	return &execution.root[0]
}
pub struct ReceiverWork implements Owned { shared_state arc.Arc[Shared]; execution arc.Arc[Execution] }
pub fn (work ReceiverWork) run() { run_receiver(&work.shared_state, &work.execution) }
pub fn start_receiver(shared_state &arc.Arc[Shared], execution &arc.Arc[Execution]) {
	receivers := &execution.get().receivers
	if receivers.threads.add(1) >= max_receivers { receivers.threads.sub(1); return }
	receivers.idle.add(1)
	shared_state.get().native.get().spawn_receiver(ReceiverWork{shared_state.clone(), execution.clone()}) or {
		receivers.threads.sub(1); receivers.idle.sub(1)
		eprintln('zed sandbox supervisor: starting a receiver: ${err}')
	}
}
fn receiver_exit(receivers &Receivers) { receivers.idle.sub(1); receivers.threads.sub(1) }
pub fn run_receiver(shared_state &arc.Arc[Shared], execution &arc.Arc[Execution]) {
	receivers := &execution.get().receivers
	for {
		receivers.leader.ptr.lock()
		notification := receive_one(shared_state.get(), execution.get()) or { receivers.leader.ptr.unlock(); receiver_exit(receivers); return }
		receivers.leader.ptr.unlock()
		// The last idle worker hands leadership to a new receiver before it
		// handles a potentially blocking prompt/filesystem operation itself.
		if receivers.idle.sub(1) == 1 { start_receiver(shared_state, execution) }
		shared_state.get().native.get().handle_notification(shared_state.get(), execution.get(), notification)
		if receivers.idle.add(1) >= spare_receivers { receiver_exit(receivers); return }
	}
}
fn receive_one(shared_state &Shared, execution &Execution) ?Notification {
	for {
		fds := [poll_fd(execution.listener.fd)]
		ready := shared_state.native.get().poll(&fds) or { if err.code() == 4 { continue }; return none }
		if ready.len != 1 { return none }
		if ready[0].revents & pollin != 0 {
			if notification := shared_state.native.get().receive_notification(execution.listener.fd) { return notification }
		} else if ready[0].revents & (pollhup | pollerr | pollnval) != 0 { return none }
	}
}

pub enum AskOutcomeKind { decided retry }
pub struct AskOutcome { pub: kind AskOutcomeKind; allow bool }
struct RecentDecision implements Owned { number u64; requests []rt.RequestedAccess; allow bool }
@[heap]
pub struct PromptQueue {
	changed Condition
mut:
	open bool
	requests []rt.RequestedAccess
	finished u64
	recent []RecentDecision
}
pub fn (queue &PromptQueue) lock() { C.lss_lock(queue.changed.ptr) }
fn clone_requests(requests &[]rt.RequestedAccess) []rt.RequestedAccess {
	mut result := []rt.RequestedAccess{}
	for i in 0 .. requests.len { result << requests[i].clone() }
	return result
}
fn identical_requests(a &[]rt.RequestedAccess, b &[]rt.RequestedAccess) bool {
	if a.len != b.len { return false }
	for i in 0 .. a.len { if !a[i].equals(unsafe { &b[i] }) { return false } }
	return true
}
@[heap]
struct ReplySlot { changed Condition; mut: replies []PromptReply }
@[heap]
pub struct Shared {
	control rt.OwnedFd
	root rt.OwnedFd
	native arc.Arc[Native]
	lock rt.MutexOwner
	next_prompt arc.Atomic[u64]
	connected arc.Atomic[bool]
mut:
	prompts map[u64]arc.Arc[ReplySlot]
	queues map[string]arc.Arc[PromptQueue]
}
pub fn (shared_state &'a Shared) host_root['a]() &'a rt.OwnedFd { return &shared_state.root }
pub fn (shared_state &Shared) send(message &rt.SupervisorMessage) {
	// SEQPACKET messages are atomic across worker/main-thread sends.
	shared_state.native.get().send(shared_state.control.fd, message) or { eprintln('zed sandbox supervisor: ${err}') }
}
fn (shared_state &Shared) queue_for(sandbox u64, handler u64) arc.Arc[PromptQueue] {
	key := '${sandbox}:${handler}'
	shared_state.lock.ptr.lock(); defer { shared_state.lock.ptr.unlock() }
	mut state := unsafe { shared_state }
	if key !in state.queues { state.queues[key] = arc.new(PromptQueue{changed: Condition{}}) }
	return state.queues[key].clone()
}
pub fn (shared_state &Shared) ask(sandbox &SandboxState, handler u64, requests []rt.RequestedAccess, tid int, still_valid fn () bool) AskOutcome {
	queue_owner := shared_state.queue_for(sandbox.id, handler)
	queue := queue_owner.get()
	queue.lock()
	if queue.open {
		identical := identical_requests(&queue.requests, &requests)
		awaited := queue.finished + 1
		for queue.finished < awaited {
			if !still_valid() { C.lss_unlock(queue.changed.ptr); return AskOutcome{kind: .decided} }
			C.lss_wait_second(queue.changed.ptr)
		}
		for i in 0 .. queue.recent.len {
			recent := &queue.recent[i]
			if recent.number == awaited && identical && identical_requests(&recent.requests, &requests) {
				allow := recent.allow
				C.lss_unlock(queue.changed.ptr)
				return AskOutcome{kind: .decided, allow: allow}
			}
		}
		C.lss_unlock(queue.changed.ptr)
		return AskOutcome{kind: .retry}
	}
	mut state := unsafe { queue }
	state.open = true; state.requests = clone_requests(&requests)
	C.lss_unlock(queue.changed.ptr)
	allow := shared_state.prompt(sandbox, handler, clone_requests(&requests), tid, still_valid)
	queue.lock()
	state.open = false; state.requests.clear(); state.finished++
	state.recent << RecentDecision{state.finished, requests, allow}
	if state.recent.len > recent_decisions { state.recent.delete(0) }
	C.lss_broadcast(queue.changed.ptr)
	C.lss_unlock(queue.changed.ptr)
	return AskOutcome{kind: .decided, allow: allow}
}
pub fn (shared_state &Shared) prompt(sandbox &SandboxState, handler u64, requests []rt.RequestedAccess, tid int, still_valid fn () bool) bool {
	prompt := shared_state.next_prompt.add(1)
	slot := arc.new(ReplySlot{changed: Condition{}})
	shared_state.lock.ptr.lock(); mut state := unsafe { shared_state }; state.prompts[prompt] = slot.clone(); shared_state.lock.ptr.unlock()
	message := rt.SupervisorMessage{kind: .prompt, prompt: prompt, sandbox: sandbox.id, handler: handler, access: rt.AccessRequest{items: requests, pid: tid, executable: shared_state.native.get().executable(tid)}}
	shared_state.send(&message)
	C.lss_lock(slot.get().changed.ptr)
	for slot.get().replies.len == 0 && shared_state.connected.load() {
		C.lss_wait_second(slot.get().changed.ptr)
		if slot.get().replies.len == 0 && !still_valid() { break }
	}
	mut reply_state := unsafe { slot.get() }
	mut replies := []PromptReply{}
	if reply_state.replies.len > 0 { replies << reply_state.replies.pop() }
	C.lss_unlock(slot.get().changed.ptr)
	shared_state.lock.ptr.lock(); state.prompts.delete(prompt); shared_state.lock.ptr.unlock()
	if replies.len == 0 { shared_state.send(&rt.SupervisorMessage{kind: .prompt_cancelled, prompt: prompt}); return false }
	reply := replies.pop()
	if reply.remember.len > 0 {
		// Add remembered rules before notifying waiting requests, so retries
		// observe policy extension rather than creating duplicate prompts.
		sandbox.lock.ptr.lock()
		mut policy := sandbox.policy_owner.get().clone()
		for i in 0 .. reply.remember.len { policy.add(reply.remember[i].clone()) }
		mut sandbox_state := unsafe { sandbox }; sandbox_state.policy_owner = arc.new(policy)
		sandbox.lock.ptr.unlock()
	}
	return reply.allow
}
pub fn (shared_state &Shared) authorize(sandbox &SandboxState, request &rt.RequestedAccess, tid int, still_valid fn () bool) bool {
	mut allowed := false
	for {
		policy := sandbox.policy()
		access := shared_state.native.get().access(policy.get(), request)
		match access.kind {
			.allow { allowed = true; break }
			.deny { break }
			.ask {
				outcome := shared_state.ask(sandbox, access.handler, [request.clone()], tid, still_valid)
				if outcome.kind == .decided { allowed = outcome.allow; break }
				// Retry re-evaluates a policy that another prompt may extend.
			}
		}
	}
	if !allowed { shared_state.report_denial(sandbox.id, [request.clone()], tid) }
	return allowed
}
pub fn (shared_state &Shared) report_denial(sandbox u64, requests []rt.RequestedAccess, tid int) {
	shared_state.send(&rt.SupervisorMessage{kind: .denied, sandbox: sandbox, denial: rt.Denial{requests: requests, pid: tid, executable: shared_state.native.get().executable(tid)}})
}
pub fn (shared_state &Shared) reply(prompt u64, reply PromptReply) {
	shared_state.lock.ptr.lock(); defer { shared_state.lock.ptr.unlock() }
	mut state := unsafe { shared_state }
	if prompt !in state.prompts { return }
	slot := state.prompts[prompt].clone(); state.prompts.delete(prompt)
	C.lss_lock(slot.get().changed.ptr)
	mut reply_state := unsafe { slot.get() }; reply_state.replies << reply
	C.lss_broadcast(slot.get().changed.ptr); C.lss_unlock(slot.get().changed.ptr)
}
fn (shared_state &Shared) disconnect() {
	shared_state.connected.store(false)
	shared_state.lock.ptr.lock(); defer { shared_state.lock.ptr.unlock() }
	for id in shared_state.prompts.keys() { slot := shared_state.prompts[id].clone(); C.lss_lock(slot.get().changed.ptr); C.lss_broadcast(slot.get().changed.ptr); C.lss_unlock(slot.get().changed.ptr) }
	mut state := unsafe { shared_state }; state.prompts.clear()
}

struct PendingAttach implements Owned { socket rt.OwnedFd; sandbox arc.Arc[SandboxState] }
pub struct Supervisor implements Owned {
	shared_state arc.Arc[Shared]
mut:
	sandboxes map[u64]arc.Arc[SandboxState]
	pending []PendingAttach
	executions []arc.Arc[Execution]
}
pub fn new_supervisor(native Native) !Supervisor {
	// Broken relay peers are ordinary errors, not reasons for SIGPIPE death.
	native.ignore_sigpipe(); native.set_parent_death_signal()!
	control := native.inherited_control()!
	root := native.open_host_root()!
	return Supervisor{shared_state: arc.new(Shared{control: control, root: root, native: arc.new(native), lock: rt.MutexOwner{}, next_prompt: arc.new_atomic(u64(0)), connected: arc.new_atomic(true)})}
}
pub fn run(native Native) {
	mut supervisor := new_supervisor(native) or { eprintln('zed sandbox supervisor: ${err}'); exit(1) }
	supervisor.run()
	exit(0)
}
pub fn (mut supervisor Supervisor) run() {
	for {
		mut fds := [poll_fd(supervisor.shared_state.get().control.fd)]
		for i in 0 .. supervisor.pending.len { fds << poll_fd(supervisor.pending[i].socket.fd) }
		// Main polls listeners only for hangs; receiver threads read notifications.
		for i in 0 .. supervisor.executions.len { fds << PollFd{fd: supervisor.executions[i].get().listener.fd} }
		ready := supervisor.shared_state.get().native.get().poll(&fds) or { if err.code() == 4 { continue }; eprintln('zed sandbox supervisor: poll failed: ${err}'); return }
		if ready.len != fds.len { eprintln('invalid native poll result'); return }
		pending_count := supervisor.pending.len
		// Walk backwards so removal does not shift unvisited indices.
		for i := supervisor.executions.len - 1; i >= 0; i-- {
			if ready[1 + pending_count + i].revents & (pollhup | pollerr | pollnval) != 0 {
				supervisor.executions[i].get().network.get().close()
				supervisor.executions.delete(i)
			}
		}
		for i := pending_count - 1; i >= 0; i-- {
			if ready[1+i].revents == 0 { continue }
			supervisor.attach_pending(i)
		}
		if ready[0].revents != 0 && !supervisor.handle_control() { return }
	}
}
fn (mut supervisor Supervisor) attach_pending(index int) {
	// Move through pop/swap to retain one owner of each live descriptor.
	mut tail := []PendingAttach{}
	for supervisor.pending.len > index + 1 { tail << supervisor.pending.pop() }
	entry := supervisor.pending.pop()
	for tail.len > 0 { supervisor.pending << tail.pop() }
	mut info := supervisor.shared_state.get().native.get().receive_attach(entry.socket.fd) or { eprintln('zed sandbox supervisor: attach failed: ${err}'); return }
	if !info.present || info.descriptors.len == 0 { return }
	listener := info.descriptors.pop_left()
	// Linux 6.6 synchronous wake is only an optimization; old-kernel errors
	// from SET_FLAGS are deliberately ignored.
	supervisor.shared_state.get().native.get().set_listener_flags(listener.fd, 0x40082104, 1)
	network := supervisor.shared_state.get().native.get().new_network(entry.socket)
	execution := arc.new(Execution{listener: listener, sandbox: entry.sandbox, helper_pid: info.helper_pid, network: arc.new(network), receivers: Receivers{leader: rt.MutexOwner{}, idle: arc.new_atomic(0), threads: arc.new_atomic(0)}})
	start_receiver(&supervisor.shared_state, &execution)
	supervisor.shared_state.get().native.get().start_network(supervisor.shared_state.get(), execution.get(), info.descriptors)
	supervisor.executions << execution
}
pub fn (mut supervisor Supervisor) handle_control() bool {
	read := supervisor.shared_state.get().native.get().receive_control(supervisor.shared_state.get().control.fd) or { eprintln('zed sandbox supervisor: bad control message: ${err}'); supervisor.shared_state.get().disconnect(); return false }
	if !read.present { supervisor.shared_state.get().disconnect(); return false }
	if read.message.kind == .prompt_reply {
		supervisor.shared_state.get().reply(read.message.prompt, PromptReply{read.message.allow, read.message.remember})
	} else {
		id := read.message.id
		response := supervisor.handle_request(read.message.request, read.descriptors) or { rt.Response{kind: .error, message: err.msg()} }
		supervisor.shared_state.get().send(&rt.SupervisorMessage{kind: .response, id: id, response: response})
	}
	return true
}
struct DescriptorList implements Owned { mut: values []rt.OwnedFd }
pub fn (mut supervisor Supervisor) handle_request(request rt.Request, incoming []rt.OwnedFd) !rt.Response {
	id := request.sandbox
	match request.kind {
		.create_sandbox {
			if id in supervisor.sandboxes { return error('sandbox ${id} already exists') }
			supervisor.sandboxes[id] = arc.new(SandboxState{id: id, policy_owner: arc.new(request.policy), lock: rt.MutexOwner{}})
			return rt.Response{}
		}
		.update_policy {
			state := supervisor.sandbox(id)!
			state.get().replace_policy(request.policy)
			policy := state.get().policy()
			mut still_open := []rt.OpenFile{}
			for i in 0 .. supervisor.executions.len {
				execution := supervisor.executions[i].get()
				if arc.ptr_eq(&execution.sandbox, &state) {
					still_open << open_files_beyond(execution, policy.get(), supervisor.shared_state.get().native.get())
					execution.network.get().ensure_udp_ports(supervisor.shared_state.get(), execution)
				}
			}
			return rt.Response{kind: .policy_updated, still_open: still_open}
		}
		.destroy_sandbox {
			supervisor.sandboxes.delete(id)
			shared_state := supervisor.shared_state.get(); shared_state.lock.ptr.lock(); mut state := unsafe { shared_state }
			prefix := '${id}:'
			for key in state.queues.keys() { if key.starts_with(prefix) { state.queues.delete(key) } }
			shared_state.lock.ptr.unlock()
			return rt.Response{}
		}
		.attach_execution {
			state := supervisor.sandbox(id)!
			if incoming.len != 1 { return error('attach request needs exactly one socket') }
			mut owned_fds := DescriptorList{values: incoming}
			supervisor.pending << PendingAttach{owned_fds.values.pop(), state}
			return rt.Response{}
		}
	}
}
pub fn (supervisor &Supervisor) sandbox(id u64) !arc.Arc[SandboxState] {
	if id !in supervisor.sandboxes { return error('unknown sandbox ${id}') }
	return supervisor.sandboxes[id].clone()
}
pub fn open_files_beyond(execution &Execution, policy &rt.WirePolicy, native &Native) []rt.OpenFile {
	mut result := []rt.OpenFile{}
	for pid in native.processes(execution.helper_pid) {
		entries := native.fd_entries(pid) or { continue }
		for i in 0 .. entries.len {
			path := entries[i].path or { continue }
			if !path.starts_with('/') || entries[i].directory { continue }
			info := entries[i].info or { continue }
			mut flag_text := ''
			for line in info.split_into_lines() { if line.starts_with('flags:') { flag_text = line[6..].trim_space(); break } }
			flags := int(strconv.parse_int(flag_text, 8, 32) or { continue })
			if flags & 0x200000 != 0 { continue }
			mode := flags & 3
			read := mode != 1 && native.fs_access(policy, &path, .read).kind != .allow
			write := mode != 0 && native.fs_access(policy, &path, .write).kind != .allow
			if read || write { result << rt.OpenFile{pid: pid, path: path.clone(), read: read, write: write} }
		}
	}
	return result
}
pub fn poll_fd(fd int) PollFd { return PollFd{fd: fd, events: pollin} }
