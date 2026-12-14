// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

import sync.arc

pub fn new_native(id u64, kind NativeKind, release fn (NativeKind, u64)) Native {
	$if !ownership ? {
		$compile_error('debuggersession requires V -ownership')
	}
	return Native{ id: id, kind: kind, core: arc.new(NativeCore{ id: id, kind: kind, release: release, storage: NativeStorage{} }) }
}

pub fn clone_native(n &Native) Native {
	return Native{ id: n.id, kind: n.kind, core: n.core.clone() }
}

pub fn (n &Native) clone() Native { return clone_native(n) }

@[markused]
pub fn (mut n Native) drop() { n.core.drop() }

@[markused]
fn (mut n NativeCore) drop() { release_native(mut n) }

fn release_native(mut n NativeCore) {
	n.release(n.kind, n.id)
	mut retained := Natives{}
	lock n.storage {
		retained.values = n.storage.parents.clone()
		n.storage.parents.clear()
	}
}

pub fn native_count(n &Native) u64 { return n.core.strong_count() }

pub fn downgrade_native(n &Native) WeakNative {
	return WeakNative{ id: n.id, kind: n.kind, core: n.core.downgrade() }
}

pub fn (n &WeakNative) clone() WeakNative {
	return WeakNative{ id: n.id, kind: n.kind, core: n.core.clone() }
}

@[markused]
pub fn (mut n WeakNative) drop() { n.core.drop() }

pub fn upgrade_native(n &WeakNative) Natives {
	if core := n.core.upgrade() {
		return Natives{ values: [Native{ id: n.id, kind: n.kind, core: core }] }
	}
	return Natives{}
}

pub fn retain_native(n &Native, parent &Native) Native {
	if !arc.ptr_eq(&n.core, &parent.core) {
		core := n.core.get()
		lock core.storage {
			mut found := false
			for p in core.storage.parents { if arc.ptr_eq(&p.core, &parent.core) { found = true } }
			if !found { core.storage.parents << clone_native(parent) }
		}
	}
	return clone_native(n)
}

fn retain_handle(n &Native, host &Host) Native {
	for parent in host.owners {
		retained := retain_native(n, &parent)
		_ = retained.id
	}
	return clone_native(n)
}

fn retain_reply(reply &Reply, host &Host) Reply {
	mut result := reply.clone()
	result.handles.clear()
	for n in reply.handles { result.handles << retain_handle(&n, host) }
	return result.clone()
}

fn call(host &Host, request &Request) !Reply {
	result := host.request(host.context_id, request)!
	return retain_reply(&result, host)
}

fn call_owned(host &Host, request Request) !Reply {
	result := call(host, &request)!
	return result.clone()
}

fn sync_call(host &Host, request Request) Reply {
	result := call(host, &request) or { panic(err.msg()) }
	if result.state == .pending { panic('synchronous native primitive returned pending') }
	return result.clone()
}

fn effect(host &Host, request Request) {
	result := sync_call(host, request)
	if result.state == .failed { panic(result.error) }
}

fn missing_release(_ NativeKind, _ u64) { panic('missing native release adapter') }

fn missing_request(_ u64, _ &Request) !Reply {
	return error('missing typed debugger native/sibling adapter')
}

fn missing_poll(_ u64, _ &Native) !Reply {
	return error('missing debugger native receiver adapter')
}

fn missing_enqueue(_ u64, _ WeakTask) { panic('missing foreground/background task scheduler') }

fn missing_detach(_ u64, _ Task) { panic('missing detached task owner registry') }

fn default_log(_ u64, _ LogLevel, message string) { eprintln(message) }

fn log_message(host &Host, level LogLevel, message string) {
	host.log(host.context_id, level, message)
}

fn validate_host(host &Host) ! {
	if !host.static_context && host.owners.len == 0 {
		return error('Host requires owned callback context or explicit static_context')
	}
}

pub fn (s &Session) clone() Session { return Session{ core: s.core.clone() } }

pub fn downgrade_session(s &Session) WeakSession { return WeakSession{ core: s.core.downgrade() } }

pub fn (s &WeakSession) clone() WeakSession { return WeakSession{ core: s.core.clone() } }

pub fn upgrade_session(s &WeakSession) Sessions {
	if core := s.core.upgrade() { return Sessions{ values: [Session{ core: core }] } }
	return Sessions{}
}

pub fn session_count(s &Session) u64 { return s.core.strong_count() }

@[markused]
pub fn (mut s Session) drop() { s.core.drop() }

@[markused]
pub fn (mut s WeakSession) drop() { s.core.drop() }

@[markused]
fn (mut c SessionCore) drop() { drop_session_core(mut c) }

fn drop_session_core(mut c SessionCore) {
	lock c.storage {
		c.storage.values.clear()
	}
	c.host.owners.clear()
}

pub fn (t &Task) clone() Task { return Task{ core: t.core.clone() } }

pub fn downgrade_task(t &Task) WeakTask { return WeakTask{ core: t.core.downgrade() } }

pub fn (t &WeakTask) clone() WeakTask { return WeakTask{ core: t.core.clone() } }

pub fn upgrade_task(t &WeakTask) Tasks {
	if core := t.core.upgrade() { return Tasks{ values: [Task{ core: core }] } }
	return Tasks{}
}

@[markused]
pub fn (mut t Task) drop() { t.core.drop() }

@[markused]
pub fn (mut t WeakTask) drop() { t.core.drop() }

@[markused]
fn (mut t TaskCore) drop() { drop_task_core(mut t) }

fn drop_task_core(mut t TaskCore) {
	lock t.storage {
		t.storage.values.clear()
	}
	t.host.owners.clear()
}

pub fn task_count(t &Task) u64 { return t.core.strong_count() }

pub fn (c &Command) clone() Command { return Command{ core: c.core.clone() } }

@[markused]
pub fn (mut c Command) drop() { c.core.drop() }

pub fn new_command(kind CommandKind, args Arguments, cacheable bool) Command {
	return Command{ core: arc.new(CommandData{ kind: kind, type_key: kind.str(), args: args.clone(), cacheable: cacheable }) }
}

pub fn custom_command(type_key string, args Arguments, cacheable bool) Command {
	return Command{ core: arc.new(CommandData{ kind: .custom, type_key: type_key.clone(), args: args.clone(), cacheable: cacheable }) }
}

pub fn command_kind(c &Command) CommandKind { return c.core.get().kind }

pub fn command_arguments(c &Command) Arguments { return c.core.get().args.clone() }

pub fn command_type(c &Command) string { return c.core.get().type_key.clone() }

pub fn cacheable_dyn_eq(c &Command, rhs &Command, host &Host) bool {
	if command_type(c) != command_type(rhs) { return false }
	reply := sync_call(host, Request{ op: .command_equal, commands: [c.clone(), rhs.clone()] })
	return reply.flags.len > 0 && reply.flags[0]
}

pub fn cacheable_dyn_hash(c &Command, hasher &Native, host &Host) {
	effect(host, Request{ op: .hash_command, commands: [c.clone()], handles: [clone_native(hasher)] })
}

pub fn cacheable_as_any_arc(c &Command) Command { return c.clone() }

pub fn (c &Command) dyn_eq(rhs &Command, host &Host) bool { return cacheable_dyn_eq(c, rhs, host) }

pub fn (c &Command) dyn_hash(hasher &Native, host &Host) { cacheable_dyn_hash(c, hasher, host) }

pub fn (c &Command) as_any_arc() Command { return cacheable_as_any_arc(c) }

pub fn request_slot_from(c Command) RequestSlot { return RequestSlot{ command: c.clone() } }

pub fn request_slot_eq(a &RequestSlot, b &RequestSlot, host &Host) bool {
	return cacheable_dyn_eq(&a.command, &b.command, host)
}

pub fn request_slot_hash(s &RequestSlot, hasher &Native, host &Host) {
	cacheable_dyn_hash(&s.command, hasher, host)
	effect(host, Request{ op: .hash_type, handles: [clone_native(hasher)], texts: [command_type(&s.command)] })
}

pub fn new_task(data TaskState, host &Host) Task {
	mut prepared := data.clone()
	prepared.executor = source_executor(&data)
	task := Task{ core: arc.new(TaskCore{ storage: TaskStorage{ values: [prepared.clone()] }, host: host.clone() }) }
	if !data.done { host.enqueue(host.context_id, downgrade_task(&task)) }
	return task.clone()
}

pub fn ready_task(host &Host, outcome Outcome) Task {
	return new_task(TaskState{ kind: .ready, done: true, outcome: outcome.clone() }, host)
}

pub fn detach_task(task Task) {
	core := task.core.get()
	core.host.detach(core.host.context_id, task.clone())
}

pub fn consume_native(n Native) { _ = n.id }

pub fn consume_session(s Session) { _ = session_count(&s) }

pub fn consume_task(t Task) { _ = task_count(&t) }

pub fn consume_command(c Command) { _ = command_kind(&c) }
