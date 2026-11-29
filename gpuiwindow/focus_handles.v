// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub struct FocusId {
pub:
	value u64
}

pub fn (id FocusId) is_focused(window &Window) bool { return window.state.focus == ?u64(id.value) }

fn model_live_focused_id(window &Window, cx &App) ?u64 {
	id := window.state.focus?
	if !cx.models.focus_map.alive { return none }
	if entry := cx.models.focus_map.handles[id] {
		if entry.ref_count > 0 { return id }
	}
	return none
}

pub fn (id FocusId) contains_focused(window &Window, cx &App) bool {
	focused := model_live_focused_id(window, cx) or { return false }
	return id.contains(FocusId{ value: focused }, window)
}

pub fn (id FocusId) within_focused(window &Window, cx &App) bool {
	focused := model_live_focused_id(window, cx) or { return false }
	return (FocusId{ value: focused }).contains(id, window)
}

pub fn (id FocusId) contains(other FocusId, window &Window) bool {
	return window.rendered_frame.dispatch_tree.focus_contains(id.value, other.value)
}

// Owned leases are distinct from non-owning transport snapshots. Rust Clone is
// retain(mut cx); clone() below copies only metadata for a captured native tree.
pub struct FocusHandle implements Owned {
pub mut:
	id              u64
	registry_id     u64
	tab_index_value i64
	tab_stop_value  bool
	owned_lease     bool
}

pub fn (handle &FocusHandle) str() string { return 'FocusHandle(${handle.id})' }

pub fn FocusHandle.new(mut cx App) FocusHandle {
	initialize_models(mut cx)
	id := cx.allocate_id()
	cx.models.focus_map.handles[id] = FocusRef{ ref_count: 1 }
	return FocusHandle{ id: id, registry_id: cx.models.focus_map.registry_id, owned_lease: true }
}

pub fn FocusHandle.for_id(id u64, mut cx App) ?FocusHandle {
	if !cx.models.focus_map.alive { return none }
	mut entry := (&cx.models.focus_map).handles[id] or { return none }
	if entry.ref_count == 0 { return none }
	entry.ref_count++
	cx.models.focus_map.handles[id] = entry
	return FocusHandle{ id: id, registry_id: cx.models.focus_map.registry_id, tab_index_value: entry.tab_index, tab_stop_value: entry.tab_stop, owned_lease: true }
}

pub fn (handle &FocusHandle) clone() FocusHandle {
	return FocusHandle{ id: handle.id, registry_id: handle.registry_id, tab_index_value: handle.tab_index_value, tab_stop_value: handle.tab_stop_value }
}

pub fn (handle &FocusHandle) retain(mut cx App) FocusHandle {
	assert handle.registry_id == cx.models.focus_map.registry_id, 'focus registry mismatch'
	return FocusHandle.for_id(handle.id, mut cx) or { panic('focus handle missing') }
}

pub fn (mut handle FocusHandle) tab_index(index i64, mut cx App) {
	handle.tab_index_value = index
	if handle.registry_id != cx.models.focus_map.registry_id { return }
	if original := (&cx.models.focus_map).handles[handle.id] {
		mut entry := original
		entry.tab_index = index
		cx.models.focus_map.handles[handle.id] = entry
	}
}

pub fn (mut handle FocusHandle) tab_stop(stop bool, mut cx App) {
	handle.tab_stop_value = stop
	if handle.registry_id != cx.models.focus_map.registry_id { return }
	if original := (&cx.models.focus_map).handles[handle.id] {
		mut entry := original
		entry.tab_stop = stop
		cx.models.focus_map.handles[handle.id] = entry
	}
}

pub fn (handle &FocusHandle) downgrade() WeakFocusHandle {
	return WeakFocusHandle{ id: handle.id, registry_id: handle.registry_id }
}

pub fn (handle &FocusHandle) focus(mut window Window, mut cx App) ! {
	window.focus(handle, mut cx)!
}

pub fn (handle &FocusHandle) is_focused(window &Window) bool {
	return (FocusId{ value: handle.id }).is_focused(window)
}

pub fn (handle &FocusHandle) contains_focused(window &Window, cx &App) bool {
	return (FocusId{ value: handle.id }).contains_focused(window, cx)
}

pub fn (handle &FocusHandle) within_focused(window &Window, cx &App) bool {
	return (FocusId{ value: handle.id }).within_focused(window, cx)
}

pub fn (handle &FocusHandle) contains(other &FocusHandle, window &Window) bool {
	return (FocusId{ value: handle.id }).contains(FocusId{ value: other.id }, window)
}

pub fn (handle &FocusHandle) is_rendered(window &Window) bool {
	return window.rendered_frame.dispatch_tree.focusable_node_id(handle.id) != none
}

pub fn (handle &FocusHandle) dispatch_action(action &Action, mut window Window, mut cx App) ! {
	if node_id := window.rendered_frame.dispatch_tree.focusable_node_id(handle.id) {
		window.dispatch_action_on_node(node_id, action, mut cx)!
	}
}

pub fn (handle &FocusHandle) equals(other &FocusHandle) bool { return handle.id == other.id }

pub fn (mut handle FocusHandle) release(mut cx App) {
	if !handle.owned_lease { return }
	assert handle.registry_id == cx.models.focus_map.registry_id, 'focus registry mismatch'
	mut entry := (&cx.models.focus_map).handles[handle.id] or { panic('focus handle missing') }
	previous := entry.ref_count
	assert previous > 0, 'over-released focus handle'
	entry.ref_count--
	cx.models.focus_map.handles[handle.id] = entry
	if previous == 1 { cx.models.focus_map.dropped_handles << handle.id }
	handle.owned_lease = false
}

pub struct WeakFocusHandle {
pub mut:
	id          u64
	registry_id u64
}

pub fn (handle &WeakFocusHandle) upgrade(mut cx App) ?FocusHandle {
	if handle.registry_id != cx.models.focus_map.registry_id || !cx.models.focus_map.alive {
		return none
	}
	return FocusHandle.for_id(handle.id, mut cx)
}

pub fn (handle &WeakFocusHandle) equals(other &WeakFocusHandle) bool {
	return handle.id == other.id
}

pub fn (handle &WeakFocusHandle) equals_strong(other &FocusHandle) bool {
	return handle.id == other.id
}

pub fn (handle &FocusHandle) equals_weak(other &WeakFocusHandle) bool {
	return handle.id == other.id
}

pub interface Focusable {
	focus_handle(mut cx App) FocusHandle
}

pub struct FocusableEntity {
pub mut:
	entity_id u64
}

pub fn (entity FocusableEntity) focus_handle(mut cx App) FocusHandle {
	// Entity<V>::read and V::focus_handle are external. Resolve the actual
	// current handle through that view, then acquire the local owned lease.
	focus := cx.native_value[NativeId](HostRequest{ kind: 'entity.focus_handle', entity_id: entity.entity_id }) or { panic(err.msg()) }
	return FocusHandle.for_id(focus.value, mut cx) or { panic('focusable entity has no live focus handle') }
}
