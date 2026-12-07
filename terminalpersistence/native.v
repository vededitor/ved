// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpersistence

import sync.arc

pub enum NativeKind { workspace project panel pane item terminal job connection }

// Missing GPUI/terminal/database/executor APIs. Every returned entity/job id is
// one owned native lease. Synchronous borrowed arguments must never be retained.
// start_* starts work immediately; await_* drives the native executor until that
// already-started operation resolves. No successful fallback is supplied here.
pub interface NativeApi {
	release(kind NativeKind, id u64, weak bool)
	downgrade(kind NativeKind, id u64) u64
	upgrade(kind NativeKind, weak_id u64) ?u64
	begin_panel_update(panel u64) !
	end_panel_update(panel u64)
	begin_pane_update(pane u64) !
	end_pane_update(pane u64)
	panel_active_pane(panel u64) u64
	panel_panes(panel u64) []u64
	pane_snapshot(pane u64) PaneSnapshot
	new_terminal_pane(workspace_weak u64, project u64, zoomed bool) u64
	start_terminal(project u64, workspace_weak u64, workspace_id i64, item_id u64) !u64
	await_terminal(job u64) !u64
	item_id(item u64) u64
	add_item(pane u64, item u64, activate bool, focus bool)
	index_for_item(pane u64, item_id u64) ?uint
	activate_item(pane u64, index uint, activate_pane bool, focus bool)
	set_pinned_count(pane u64, count uint)
	default_working_directory(workspace_weak u64) !Paths
	start_shell(project u64, cwd &Paths) u64
	await_shell(job u64) !u64
	new_terminal_view(terminal u64, workspace_weak u64, workspace_id i64, project_weak u64) u64
	replace_center(panel u64, root &Member, active_pane u64)
	split_right(panel u64, restored_pane u64, interim_pane u64)
	set_active_pane(panel u64, pane u64)
	start_write(connection u64, query &Query) u64
	await_write(job u64) !
	query_row(connection u64, query &Query) !Row
	log_error(message &string)
	log_debug(message &string)
}

pub struct Runtime implements Owned, Drop {
mut:
	inner arc.Arc[NativeApi] @[required]
}

// SAFETY: api must own every retained capture; its implementation must release
// concrete captures on Drop. Borrowed requests cannot escape a method. Every
// returned native id must carry a fresh lease, and entity updates must execute
// within the native UI context. Await must preserve cooperative executor rules.
@[unsafe]
pub fn runtime(api NativeApi) Runtime {
	$if !ownership ? { $compile_error('terminalpersistence requires V -ownership') }
	return Runtime{inner: arc.new(api)}
}

pub fn (runtime &Runtime) clone() Runtime { return Runtime{inner: runtime.inner.clone()} }
pub fn (mut runtime Runtime) drop() { runtime.inner.drop() }
fn (runtime &'a Runtime) api['a]() &'a NativeApi { return runtime.inner.get() }

struct NativeCore implements Owned, Drop {
	id u64
	kind NativeKind
	weak bool
mut:
	runtime Runtime @[required]
	released bool
}

fn (mut core NativeCore) drop() {
	if core.released { return }
	core.released = true
	core.runtime.api().release(core.kind, core.id, core.weak)
	core.runtime.drop()
}

pub struct Native implements Owned, Drop {
mut:
	core arc.Arc[NativeCore] @[required]
}

pub struct WeakNative implements Owned, Drop {
mut:
	core arc.Arc[NativeCore] @[required]
}

fn adopt(runtime &Runtime, kind NativeKind, id u64) Native {
	return Native{core: arc.new(NativeCore{id: id, kind: kind, runtime: runtime.clone()})}
}

// SAFETY: transfer exactly one existing strong native lease from this runtime.
// The id and kind must identify the live resource represented by that lease.
@[unsafe]
pub fn admit_native(runtime &Runtime, kind NativeKind, id u64) Native { return adopt(runtime, kind, id) }

pub fn (native &Native) clone() Native { return Native{core: native.core.clone()} }
pub fn (mut native Native) drop() { native.core.drop() }
pub fn (native &Native) id() u64 { return native.core.get().id }
pub fn (native &Native) kind() NativeKind { return native.core.get().kind }
pub fn (native &Native) strong_count() u64 { return native.core.strong_count() }
pub fn (native &Native) downgrade() WeakNative {
	core := native.core.get()
	id := core.runtime.api().downgrade(core.kind, core.id)
	return WeakNative{core: arc.new(NativeCore{id: id, kind: core.kind, weak: true, runtime: core.runtime.clone()})}
}

pub fn (native &WeakNative) clone() WeakNative { return WeakNative{core: native.core.clone()} }
pub fn (mut native WeakNative) drop() { native.core.drop() }
pub fn (native &WeakNative) id() u64 { return native.core.get().id }
pub fn (native &WeakNative) upgrade() ?Native {
	core := native.core.get()
	id := core.runtime.api().upgrade(core.kind, core.id) or { return none }
	return adopt(&core.runtime, core.kind, id)
}

fn same_native(left &Native, right &Native) bool {
	return left.id() == right.id() && left.kind() == right.kind()
}
