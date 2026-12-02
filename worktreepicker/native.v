// SPDX-License-Identifier: GPL-3.0-or-later
module worktreepicker

import sync.arc

// Missing Fs/Git/GPUI/project/workspace/fuzzy primitives. The request enum names
// individual external calls, not picker algorithms. Async control flow remains
// in V and poll() never blocks the foreground executor. start() must return a
// unique nonzero task lease; release_task cancels when cancelled is true.
pub struct NativeApi {
pub:
	start                 fn (u64, &Request) !u64                 = missing_start
	poll                  fn (u64, u64) Reply                     = missing_poll
	query                 fn (u64, &Query) QueryReply             = missing_query
	action                fn (u64, &Action)                       = missing_action
	multi_workspace       fn (u64, u64) ?WeakEntity               = missing_multi_workspace
	create_remote_project fn (u64, &Entity) !u64                  = missing_project
	open_remote_window    fn (u64, &Entity, &WindowPosition) !u64 = missing_window
	release_task          fn (u64, u64, bool)                     = no_task_release
	retain_entity         fn (u64, u64) !u64                      = missing_retain_entity
	release_entity        fn (u64, u64)     = no_resource_release
	release_subscription  fn (u64, u64)     = no_resource_release
	log                   fn (u64, &string) = default_log
	release               fn (u64)          = no_release
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('worktreepicker requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (h &Host) clone() Host { return Host{ core: h.core.clone() } }

pub fn (h &Host) strong_count() u64 { return h.core.strong_count() }

@[markused]
pub fn (mut h Host) drop() { h.core.drop() }

@[markused]
fn (mut h HostCore) drop() { h.api.release(h.id) }

// Acquire a fresh native retention for an ID obtained from a borrowed snapshot.
pub fn (host &Host) retain_entity(id u64) !Entity {
	core := host.core.get()
	retained := core.api.retain_entity(core.id, id)!
	return new_entity(host, retained)
}

pub fn new_entity(host &Host, id u64) Entity {
	return Entity{ core: arc.new(EntityCore{ host: host.clone(), id: id }) }
}

pub fn (e &Entity) clone() Entity { return Entity{ core: e.core.clone() } }

pub fn (e &Entity) id() u64 { return e.core.get().id }

pub fn (e &Entity) downgrade() WeakEntity { return WeakEntity{ core: e.core.downgrade() } }

pub fn (w &WeakEntity) clone() WeakEntity { return WeakEntity{ core: w.core.clone() } }

pub fn (w &WeakEntity) upgrade() ?Entity { return Entity{ core: w.core.upgrade()? } }

@[markused]
pub fn (mut e Entity) drop() { e.core.drop() }

@[markused]
pub fn (mut w WeakEntity) drop() { w.core.drop() }

@[markused]
fn (mut e EntityCore) drop() {
	c := e.host.core.get()
	c.api.release_entity(c.id, e.id)
	e.host.drop()
}

fn (h &Host) query(q &Query) QueryReply {
	c := h.core.get()
	return c.api.query(c.id, q)
}

fn (h &Host) action(a &Action) {
	c := h.core.get()
	c.api.action(c.id, a)
}

fn (h &Host) log(message &string) {
	c := h.core.get()
	c.api.log(c.id, message)
}

fn (h &Host) start(r &Request) !TaskLease {
	c := h.core.get()
	id := c.api.start(c.id, r)!
	assert id != 0, 'native task must have a nonzero lease identity'
	return TaskLease{ host: h.clone(), id: id }
}

fn (h &Host) start_detached(r &Request) !TaskLease {
	mut task := h.start(r)!
	task.cancel_on_drop = false
	return task
}

fn (mut t TaskLease) poll() Reply {
	c := t.host.core.get()
	r := c.api.poll(c.id, t.id)
	if r.ready { t.complete = true }
	return r
}

@[markused]
pub fn (mut t TaskLease) drop() {
	if t.closed { return }
	t.closed = true
	c := t.host.core.get()
	if t.id != 0 { c.api.release_task(c.id, t.id, t.cancel_on_drop && !t.complete) }
	t.host.drop()
}

@[markused]
pub fn (mut s Subscription) drop() {
	if s.closed { return }
	s.closed = true
	c := s.host.core.get()
	if s.id != 0 { c.api.release_subscription(c.id, s.id) }
	s.host.drop()
}

fn subscriptions(h &Host, q &Query) []Subscription {
	r := h.query(q)
	mut values := []Subscription{}
	for id in r.resource_ids { values << Subscription{ host: h.clone(), id: id } }
	return values
}

fn (d &WorktreePickerDelegate) environment() Environment {
	mut workspace := d.workspace.upgrade() or { return Environment{ workspace_alive: false } }
	r := d.host.query(&Query{ kind: .environment, entity_id: d.project.id(), workspace_id: workspace.id() })
	workspace.drop()
	return r.environment
}

fn (d &WorktreePickerDelegate) notify() { d.host.action(&Action{ kind: .notify }) }

fn (d &WorktreePickerDelegate) dismiss() { d.host.action(&Action{ kind: .dismiss }) }

fn (d &WorktreePickerDelegate) workspace_id() u64 {
	mut w := d.workspace.upgrade() or { return 0 }
	id := w.id()
	w.drop()
	return id
}

fn (h &Host) environment_for(workspace u64) Environment {
	return h.query(&Query{ kind: .environment, workspace_id: workspace }).environment
}

fn missing_start(_ u64, _ &Request) !u64 {
	return error('missing Fs/Git/GPUI/project/workspace/fuzzy start adapter')
}

fn missing_poll(_ u64, _ u64) Reply { panic('missing native task poll adapter') }

fn missing_query(_ u64, _ &Query) QueryReply {
	panic('missing project/workspace/path service query adapter')
}

fn missing_action(_ u64, _ &Action) { panic('missing GPUI/workspace action adapter') }

fn missing_project(_ u64, _ &Entity) !u64 { return error('missing Project::remote adapter') }

fn missing_window(_ u64, _ &Entity, _ &WindowPosition) !u64 {
	return error('missing WindowOptions/Workspace/MultiWorkspace constructor adapter')
}

fn no_task_release(_ u64, _ u64, _ bool) {}

fn no_resource_release(_ u64, _ u64) {}

fn no_release(_ u64) {}

fn default_log(_ u64, message &string) { eprintln(*message) }

fn present_path(paths &[]string, path &string) bool {
	for p in *paths { if p == *path { return true } }
	return false
}

fn without_path(paths &[]string, path &string) []string {
	mut out := []string{}
	for p in *paths { if p != *path { out << p.clone() } }
	return out
}

fn unique_path(mut paths []string, path &string) {
	if !present_path(&paths, path) { paths << path.clone() }
}

fn join_path(base &string, child &string, style PathStyle) string {
	if child.starts_with('/') || (style == .windows && (child.starts_with('\\') || (child.len > 1 && (*child)[1] == `:`))) {
		return child.clone()
	}
	separator := if style == .windows { '\\' } else { '/' }
	return base.trim_right('/\\') + separator + *child
}

fn (h &Host) identity_path(path &string, style PathStyle) string {
	return h.query(&Query{ kind: .identity_path, path: path.clone(), path_style: style }).text.value
}

fn (h &Host) compact_path(path &string) string {
	return h.query(&Query{ kind: .compact_path, path: path.clone() }).text.value
}

fn parse_remote_branch(value &Text) Branch {
	if !value.present { return Branch{} }
	index := value.value.index('/') or { return Branch{} }
	if index == 0 || index == value.value.len - 1 { return Branch{} }
	return Branch{ present: true, value: RemoteBranchName{ remote_name: value.value[..index], branch_name: value.value[index + 1..] } }
}

fn missing_retain_entity(_ u64, _ u64) !u64 {
	return error('missing native Entity retention adapter')
}

// The adapter borrows the current window's root and returns its independently
// cloned weak identity. Its strong owner belongs to the native window, not to
// the source workspace or the picker.
fn missing_multi_workspace(_ u64, _ u64) ?WeakEntity {
	panic('missing native window MultiWorkspace weak-handle adapter')
}
