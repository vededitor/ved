// SPDX-License-Identifier: GPL-3.0-or-later
module multiworkspace

import sync.arc

#flag -I @VMODROOT/modules/workspace/multiworkspace
#include "fixture.h"

fn C.mw_reset()
fn C.mw_create(&char) int
fn C.mw_release(int)
fn C.mw_created_count() int
fn C.mw_released_count() int
fn C.mw_dump()
fn C.mw_flag_set(int, int)
fn C.mw_flag(int) int
fn C.mw_record(int, int, int, int, int, &char)
fn C.mw_event_count(int) int
fn C.mw_event_first(int) int
fn C.mw_event_id(int) int
fn C.mw_text() &char
fn C.mw_count() int
fn C.mw_side() int
fn C.mw_paths(char)
fn C.mw_paths_get() &char
fn C.mw_width_set(f32)
fn C.mw_width() f32
fn C.mw_workspace(int, &char, &char, int, int, int)
fn C.mw_key(int) &char
fn C.mw_roots(int) &char
fn C.mw_local(int) int
fn C.mw_visible(int) int
fn C.mw_remote(int) int
fn C.mw_disconnect_set(int, int)
fn C.mw_disconnect(int) int
fn C.mw_db_set(int, i64)
fn C.mw_db(int) i64
fn C.mw_chrome(int, int, int)
fn C.mw_title(int) int
fn C.mw_statusbar(int) int
fn C.mw_put_ptr(voidptr, int, int) int
fn C.mw_ptr(int) voidptr
fn C.mw_take_ptr(int) voidptr
fn C.mw_find_ptr(int, int) int
fn C.mw_ptr_count() int
fn C.mw_script(int, int, int, int, int, int, int, &char)
fn C.mw_query_new(int, int, int, int, int, int, int) int
fn C.mw_query_tick(int) int
fn C.mw_query_ready(int) int
fn C.mw_query_present(int) int
fn C.mw_query_flag(int) int
fn C.mw_query_result(int) int
fn C.mw_query_kind(int) int
fn C.mw_query_error(int) &char
fn C.mw_query_integrate(int) int

fn mw_release(resource &NativeResource) {
	if resource.kind.starts_with('scheduled@') {
		pointer := C.mw_take_ptr(int(resource.id))
		if pointer != unsafe { nil } {
			mut task := unsafe { &Task(pointer) }
			task.drop()
			unsafe { free(task) }
		}
	} else if resource.kind.starts_with('binding@') {
		pointer := C.mw_take_ptr(int(resource.id))
		if pointer != unsafe { nil } {
			mut binding := unsafe { &Binding(pointer) }
			binding.drop()
			unsafe { free(binding) }
		}
	}
	C.mw_release(resource.kind.all_after_last('@').int())
}

fn mw_native(kind string, id u64) Native {
	token := C.mw_create(kind.str)
	return native(NativeResource{ id: id, kind: '${kind}@${token}', release: mw_release })
}

fn mw_paths(input string) PathList {
	if input.len == 0 { return PathList{} }
	parts := input.split('|')
	mut paths := []Path{}
	for p in parts { paths << Path{ identity: p.clone(), display: p.clone() } }
	return mw_path_list(&paths)
}

fn mw_path_list(paths &[]Path) PathList {
	mut indices := []int{len: paths.len, init: index}
	for i in 1 .. indices.len {
		mut j := i
		for j > 0 && paths[indices[j]].identity < paths[indices[j - 1]].identity {
			indices[j], indices[j - 1] = indices[j - 1], indices[j]
			j--
		}
	}
	mut result := PathList{}
	defer { result.drop() }
	for i in indices {
		result.paths << paths[i].clone()
		result.order << i
	}
	return result.clone()
}

fn mw_group(path string) ProjectGroupKey { return ProjectGroupKey{ paths: mw_paths(path) } }

fn mw_snapshot(id int) WorkspaceSnapshot {
	key := mw_string(C.mw_key(id))
	roots := mw_string(C.mw_roots(id))
	mut remote := []RemoteOptions{}
	if C.mw_remote(id) > 0 { remote << RemoteOptions{ identity: 'host-${C.mw_remote(id)}' } }
	db := C.mw_db(id)
	return WorkspaceSnapshot{
		project:                mw_native('project', u64(id))
		key:                    ProjectGroupKey{ paths: mw_paths(key.clone()), host: remote.clone() }
		root_paths:             mw_paths(roots)
		remote:                 remote
		git_paths:              WorktreePaths{ main: mw_paths(key) }
		app_state:              mw_native('app_state', 1000)
		is_local:               C.mw_local(id) != 0
		disconnected:           C.mw_disconnect(id) != 0
		visible_worktree_count: C.mw_visible(id)
		database_id:            if db < 0 { none } else { u64(db) }
		has_title_bar:          C.mw_title(id) != 0
		has_status_bar:         C.mw_statusbar(id) != 0
		modal_layer:            [mw_native('modal_layer', 2000 + u64(id))]
		key_context:            'workspace-${id}'
	}
}

fn mw_owner() ?MultiWorkspace {
	slot := C.mw_find_ptr(2, int(BindingKind.settings))
	if slot == 0 { return none }
	binding := unsafe { &Binding(C.mw_ptr(slot)) }
	return binding.owner.upgrade()
}

fn mw_query(call &Call, result int, present bool, flag bool, integrate bool) Native {
	id := if call.objects.len > 0 { int(call.objects[0].resource().id) } else { -1 }
	q := C.mw_query_new(int(call.kind), id, 1, int(present), int(flag), result, int(integrate))
	return mw_native('query', u64(q))
}

fn mw_call(_ &NativeResource, call &Call) !Reply {
	id := if call.objects.len > 0 { int(call.objects[0].resource().id) } else { -1 }
	C.mw_record(int(call.kind), id, call.count, int(call.side), int(call.flag), call.text.str)
	match call.kind {
		.settings {
			return Reply{ settings: Settings{ agent_enabled: C.mw_flag(0) != 0, disable_ai: C.mw_flag(1) != 0, position: if C.mw_flag(8) == 0 {
				.left
			} else {
				.right
			} } }
		}
		.snapshot { return Reply{ snapshots: [mw_snapshot(id)] } }
		.path_list { return Reply{ path_lists: [mw_path_list(&call.paths)] } }
		.global_fs, .global_kvp, .setup_ui_font, .theme_text_color, .workspace_actions,
		.new_dragged_sidebar {
			return Reply{ native: [mw_native(call.kind.str(), 3000 + u64(int(call.kind)))] }
		}
		.window_is_multi_workspace { return Reply{ flag: C.mw_flag(2) != 0 } }
		.window_available { return Reply{ flag: C.mw_flag(3) != 0 } }
		.window_focused {
			return Reply{ native: if C.mw_flag(4) != 0 {
				[mw_native('focus', 4001)]
			} else {
				[]Native{}
			} }
		}
		.focus_contains { return Reply{ flag: C.mw_flag(5) != 0 } }
		.focus_rendered { return Reply{ flag: C.mw_flag(6) != 0 } }
		.fallback_focus { return Reply{ native: [mw_native('fallback_focus', u64(id) + 4100)] } }
		.visibility_for_paths { return Reply{ flag: C.mw_flag(7) != 0 } }
		.refresh_window_state {
			mut owner := mw_owner() or { return error('fixture root missing') }
			defer { owner.drop() }
			assert owner.active_id() == u64(id)
			return Reply{}
		}
		.new_local_project { return Reply{ native: [mw_native('project', 50)] } }
		.new_workspace {
			C.mw_workspace(50, c'', c'', 1, 0, 0)
			return Reply{ native: [mw_native('workspace', 50)] }
		}
		.new_remote_project { return Reply{ native: [mw_native('project', 60)] } }
		.new_local_workspace, .open_remote_project { return mw_create_workspace_reply(call)! }
		.connect_remote { return Reply{ native: [mw_query(call, 70, true, true, false)] } }
		.resolve_abs_path {
			if C.mw_flag(13) != 0 {
				C.mw_record(int(CallKind.log_error), id, 0, 0, 0, c'transport failure swallowed by resolve_abs_path')
			}
			return Reply{ native: [mw_query(call, 0, C.mw_flag(13) == 0, true, false)] }
		}
		.metadata { return Reply{ native: [mw_query(call, 0, true, true, false)] } }
		.prepare_window_close, .prepare_workspace_close, .flush_windows_serialization,
		.flush_workspace_serialization, .write_multi_workspace_state, .database_clear_binding {
			return Reply{ native: [mw_query(call, 0, false, true, false)] }
		}
		.open_paths { return Reply{ native: [mw_query(call, 0, false, true, false)] } }
		.panel, .active_modal, .focus_panel, .active_item, .items_of_type {
			return Reply{ native: [mw_native('projection', 5001)] }
		}
		.set_multi_workspace {
			assert call.owners.len == 1 && call.active_ids.len == 1
			return Reply{}
		}
		.set_sidebar_focus, .focus, .window_remove, .notify, .emit, .telemetry,
		.update_sidebar_position, .clear_workspace_binding, .clear_workspace_serialize_tasks,
		.show_error, .add_panel, .toggle_modal, .toggle_dock, .stop_propagation, .log_error {
			return Reply{}
		}
	}
}

fn mw_poll(_ &NativeResource, query &Native) !PollReply {
	if query.resource().kind.starts_with('scheduled@') {
		mut task := unsafe { &Task(C.mw_ptr(int(query.resource().id))) }
		if unsafe { task == nil } { return error('scheduled fixture task missing') }
		ready := task.poll() or { return PollReply{ status: .failed, error_message: err.msg().clone() } }
		if !ready { return PollReply{ status: .pending } }
		return PollReply{ status: .ready, flag: task.result_flag, native: task.result_workspace.clone() }
	}
	id := int(query.resource().id)
	status := C.mw_query_tick(id)
	if status == 0 { return PollReply{ status: .pending } }
	if status == 2 {
		return PollReply{ status: .failed, error_message: mw_string(C.mw_query_error(id)) }
	}
	result := C.mw_query_result(id)
	mut values := NativeList{}
	defer { values.drop() }
	if result > 0 { values.values << mw_native('workspace', u64(result)) }
	if result > 0 && C.mw_query_integrate(id) != 0 {
		mut owner := mw_owner() or { return error('fixture requesting window disappeared') }
		defer { owner.drop() }
		owner.activate(values.values[0].clone(), []WeakNative{})!
	}
	return PollReply{ status: .ready, present: C.mw_query_present(id) != 0, flag: C.mw_query_flag(id) != 0, native: values.values.clone(), errors: if C.mw_query_kind(id) == int(CallKind.open_paths) && C.mw_flag(11) != 0 {
		['first error'.clone(), 'second error'.clone()]
	} else {
		[]string{}
	} }
}

fn mw_ready(_ &NativeResource, query &Native) !bool {
	if query.resource().kind.starts_with('scheduled@') {
		task := unsafe { &Task(C.mw_ptr(int(query.resource().id))) }
		return task.completed
	}
	return C.mw_query_ready(int(query.resource().id)) != 0
}

fn mw_launch(_ &NativeResource, task &Task) !Native {
	mut stored := unsafe { &Task(calloc(1, sizeof(Task))) }
	unsafe { *stored = task.clone() }
	slot := C.mw_put_ptr(stored, 1, int(task.kind))
	C.mw_record(1000 + int(task.kind), slot, 0, 0, 0, c'')
	return mw_native('scheduled', u64(slot))
}

fn mw_detach(resource &NativeResource, query &Native, log_errors bool) ! {
	C.mw_record(900, int(query.resource().id), 0, 0, int(log_errors), c'')
	for _ in 0 .. 100 {
		mut reply := mw_poll(resource, query)!
		defer { reply.drop() }
		if reply.status == .failed {
			if log_errors {
				C.mw_record(901, 0, 0, 0, 0, reply.error_message.str)
				return
			}
			return error(reply.error_message.clone())
		}
		if reply.status == .ready { return }
	}
	return error('fixture task did not finish')
}

fn mw_bind(_ &NativeResource, binding &Binding) !Native {
	mut stored := unsafe { &Binding(calloc(1, sizeof(Binding))) }
	unsafe { *stored = binding.clone() }
	stored.object.clear()
	slot := C.mw_put_ptr(stored, 2, int(binding.kind))
	return mw_native('binding', u64(slot))
}

fn mw_defer(_ &NativeResource, deferred &Deferred) ! {
	mut stored := unsafe { &Deferred(calloc(1, sizeof(Deferred))) }
	unsafe { *stored = deferred.clone() }
	C.mw_put_ptr(stored, 3, int(deferred.kind))
}

fn mw_drain() ! {
	for {
		slot := C.mw_find_ptr(3, -1)
		if slot == 0 { return }
		mut deferred := unsafe { &Deferred(C.mw_take_ptr(slot)) }
		defer {
			deferred.drop()
			unsafe { free(deferred) }
		}
		deferred.run()!
	}
}

fn mw_backend() arc.Arc[Backend] {
	return backend(Backend{ resource: mw_native('backend', 9999), call: mw_call, poll: mw_poll, is_ready: mw_ready, launch: mw_launch, detach: mw_detach, bind: mw_bind, defer_call: mw_defer })
}

fn mw_root(host &arc.Arc[Backend]) !MultiWorkspace {
	return multi_workspace(mw_native('workspace', 1), host.clone(), 7)!
}

fn mw_end() {
	mw_drain() or { panic(err) }
	if C.mw_created_count() != C.mw_released_count() { C.mw_dump() }
	assert C.mw_created_count() == C.mw_released_count()
	assert C.mw_ptr_count() == 0
}

fn mw_wait(mut task Task) ! {
	for _ in 0 .. 100 { if task.poll()! { return } }
	return error('fixture continuation did not finish')
}

fn mw_script(kind CallKind, wid int, wait int, status Status, present bool, flag bool, result int, message string) {
	C.mw_script(int(kind), wid, wait, int(status), int(present), int(flag), result, message.str)
}

fn mw_set(id int, key string, roots string, local bool, visible int, remote int) {
	C.mw_workspace(id, key.str, roots.str, int(local), visible, remote)
}

fn mw_keys(value &MultiWorkspace) []string {
	mut keys := value.project_group_keys()
	defer { keys.drop() }
	mut result := []string{}
	for i in 0 .. keys.values.len {
		result << if keys.values[i].paths.paths.len > 0 {
			keys.values[i].paths.paths[0].identity.clone()
		} else {
			''.clone()
		}
	}
	return result
}

fn mw_sidebar_width(_ &NativeResource) !f32 { return C.mw_width() }

fn mw_sidebar_set_width(_ &NativeResource, width ?f32) ! {
	if w := width { C.mw_width_set(w) } else { C.mw_width_set(240) }
	C.mw_record(800, 0, 0, 0, int(width != none), c'')
}

fn mw_sidebar_focus(_ &NativeResource) !Native { return mw_native('sidebar_focus', 4002) }

fn mw_sidebar_notifications(_ &NativeResource) !bool { return C.mw_flag(9) != 0 }

fn mw_sidebar_side(_ &NativeResource) !SidebarSide {
	return if C.mw_flag(8) == 0 { .left } else { .right }
}

fn mw_sidebar_toggle(_ &NativeResource, last bool, _ u64) ! {
	C.mw_record(801, 0, 0, 0, int(last), c'')
}

fn mw_sidebar_cycle_project(_ &NativeResource, forward bool, _ u64) ! {
	C.mw_record(802, 0, 0, 0, int(forward), c'')
}

fn mw_sidebar_cycle_thread(_ &NativeResource, forward bool, _ u64) ! {
	C.mw_record(803, 0, 0, 0, int(forward), c'')
}

fn mw_sidebar_prepare(_ &NativeResource, _ u64) ! { C.mw_record(804, 0, 0, 0, 0, c'') }

fn mw_sidebar_serialized(_ &NativeResource) ![]string { return ['{"sidebar":true}'.clone()] }

fn mw_sidebar_restore(_ &NativeResource, state &string, _ u64) ! {
	C.mw_record(805, 0, 0, 0, 0, state.str)
}

fn mw_sidebar_retains(_ &NativeResource, _ &WorktreePaths, _ &WorktreePaths) !bool {
	return C.mw_flag(12) != 0
}

fn mw_sidebar(host &arc.Arc[Backend]) SidebarHandle {
	return sidebar_handle(mw_native('sidebar', 300), host.clone(), SidebarCallbacks{ width: mw_sidebar_width, set_width: mw_sidebar_set_width, focus_handle: mw_sidebar_focus, has_notifications: mw_sidebar_notifications, side: mw_sidebar_side, prepare_for_focus: mw_sidebar_prepare, toggle_thread_switcher: mw_sidebar_toggle, cycle_project: mw_sidebar_cycle_project, cycle_thread: mw_sidebar_cycle_thread, serialized_state: mw_sidebar_serialized, restore_serialized_state: mw_sidebar_restore, retains_project_group: mw_sidebar_retains }, 7)
}

fn test_workspace_activation_and_exact_owner_cleanup() {
	C.mw_reset()
	mw_case_activation() or { panic(err) }
	mw_end()
}

fn mw_case_activation() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mw_set(2, 'b', 'b', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	assert owner.active_id() == 1 && !owner.active_workspace_is_retained()
	mut second := mw_native('workspace', 2)
	defer { second.drop() }
	owner.activate(second.clone(), []WeakNative{})!
	assert owner.active_id() == 2 && owner.active_workspace_is_retained()
	assert mw_keys(&owner) == ['b', 'a']
	mut state := owner.snapshot()
	defer { state.drop() }
	assert state.held.len == 2 && state.held[0].pinned && state.held[1].pinned
	assert state.held[1].activated_at == ?u64(1)
	before := C.mw_event_count(int(CallKind.refresh_window_state))
	owner.activate(second.clone(), []WeakNative{})!
	assert C.mw_event_count(int(CallKind.refresh_window_state)) == before
	C.mw_flag_set(0, 0)
	owner.settings_changed()!
	mut collapsed := owner.snapshot()
	defer { collapsed.drop() }
	assert collapsed.held.len == 1 && !collapsed.held[0].pinned && collapsed.project_groups.len == 0
	assert C.mw_event_count(int(CallKind.clear_workspace_binding)) == 1
}

fn test_project_group_collision_order_and_saved_sidebar_retention() {
	C.mw_reset()
	mw_case_groups() or { panic(err) }
	mw_end()
}

fn mw_case_groups() ! {
	mw_set(1, 'x', 'x', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	owner.restore_project_groups([
		SerializedProjectGroupState{ key: mw_group('a'), expanded: false },
		SerializedProjectGroupState{ key: mw_group('b'), expanded: true },
		SerializedProjectGroupState{ key: mw_group('a'), expanded: true },
		SerializedProjectGroupState{ key: mw_group('') },
	])
	assert mw_keys(&owner) == ['a', 'b']
	mut old := mw_group('a')
	defer { old.drop() }
	mut new := mw_group('c')
	defer { new.drop() }
	owner.rekey_project_group(&old, &new, true)!
	assert mw_keys(&owner) == ['c', 'a', 'b']
	mut groups := owner.snapshot()
	defer { groups.drop() }
	assert !groups.project_groups[0].expanded && !groups.project_groups[1].expanded
	owner.restore_project_groups([
		SerializedProjectGroupState{ key: mw_group('a'), expanded: false },
		SerializedProjectGroupState{ key: mw_group('c'), expanded: true },
		SerializedProjectGroupState{ key: mw_group('b'), expanded: true },
	])
	owner.rekey_project_group(&old, &new, false)!
	assert mw_keys(&owner) == ['c', 'b']
	restored := owner.group_state_by_key(&new) or { panic('missing c') }
	assert !restored.expanded
	assert !owner.move_project_group_up(&new)!
	assert owner.move_project_group_down(&new)!
	assert mw_keys(&owner) == ['b', 'c']
	assert !owner.move_project_group_down(&new)!
	owner.replace_project_group(&new, [mw_group('d'), mw_group('b'), mw_group(''), mw_group('d')])!
	assert mw_keys(&owner) == ['b', 'd', '']
	owner.set_all_groups_expanded(false)
	mut current := owner.snapshot()
	defer { current.drop() }
	for group in current.project_groups {
		assert !group.expanded
	}
	mut neighbors := owner.neighbor_group_keys(1)
	defer { neighbors.drop() }
	assert neighbors.values.len == 2 && neighbors.values[0].paths.paths.len == 0 && neighbors.values[1].paths.paths[0].identity == 'b'
	assert C.mw_event_count(int(CallKind.emit)) == 1
}

fn test_rekey_collision_active_winner_and_other_pinned_workspace() {
	C.mw_reset()
	mw_case_other_group() or { panic(err) }
	mw_end()
}

fn mw_case_other_group() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mw_set(2, 'a', 'a', true, 1, 0)
	mw_set(3, 'b', 'b', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	owner.add(mw_native('workspace', 1))!
	owner.add(mw_native('workspace', 2))!
	owner.add(mw_native('workspace', 3))!
	assert mw_keys(&owner) == ['b', 'a']
	mw_set(1, 'b', 'b', true, 1, 0)
	mut a := mw_group('a')
	defer { a.drop() }
	mut b := mw_group('b')
	defer { b.drop() }
	owner.rekey_project_group(&a, &b, false)!
	assert mw_keys(&owner) == ['a', 'b']
	C.mw_disconnect_set(2, 1)
	mut member := owner.live_member_for_group(&a, []Native{})!
	defer { member.drop() }
	assert member.values.len == 0
	C.mw_disconnect_set(2, 0)
	mut all := owner.workspaces_for_project_group(&a)!
	defer { all.drop() }
	assert all.values.len == 1 && all.values[0].resource().id == 2
}

fn test_sidebar_focus_menu_overlay_render_and_deferred_actions() {
	C.mw_reset()
	mw_case_sidebar() or { panic(err) }
	mw_end()
}

fn mw_case_sidebar() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	mut menu := sidebar_side_context_menu('side'.clone(), host.clone())!
	defer { menu.drop() }
	C.mw_flag_set(8, 1)
	mut built := menu.build()!
	defer { built.drop() }
	assert built.entries.len == 2 && built.entries[0].checked && !built.entries[1].checked
	built.click(1)!
	assert C.mw_event_count(int(CallKind.update_sidebar_position)) == 1 && C.mw_side() == 1
	owner.register_sidebar(mw_sidebar(&host))!
	assert owner.is_threads_list_view_active()! && !owner.sidebar_has_notifications()!
	C.mw_flag_set(9, 1)
	assert owner.sidebar_has_notifications()!
	before := C.mw_event_count(int(CallKind.notify))
	owner.set_pending_bindings_popup([]Native{})!
	assert C.mw_event_count(int(CallKind.notify)) == before
	owner.set_pending_bindings_popup([mw_native('popup', 6001)])!
	owner.set_sidebar_overlay([mw_native('overlay', 6002)])!
	toggle_events := C.mw_event_count(int(CallKind.telemetry))
	owner.restore_open_sidebar()!
	assert C.mw_event_count(int(CallKind.telemetry)) == toggle_events
	assert owner.sidebar_open() && owner.active_workspace_is_retained()
	mut view := owner.render()!
	defer { view.drop() }
	assert view.sidebar.len == 1 && view.sidebar_on_right && view.drag_move_registered
	assert !view.corners.top_left && view.corners.top_right && view.corners.bottom_right && !view.corners.bottom_left
	assert view.overlay_priority == 2 && view.pending_popup_priority == 3 && view.sidebar[0].resize_width == 6
	assert ActionKind.new_thread !in view.registered_actions && ActionKind.move_project_to_new_window !in view.registered_actions
	view.drag_move(1100, 1000)!
	assert C.mw_width() == -100
	stops := C.mw_event_count(int(CallKind.stop_propagation))
	view.resize_mouse_up(1)!
	assert C.mw_event_count(int(CallKind.stop_propagation)) == stops
	view.resize_mouse_up(2)!
	assert C.mw_width() == 240 && C.mw_event_count(int(CallKind.stop_propagation)) == stops + 1
	view.overlay_mouse_down()!
	assert view.dispatch(.next_project, false)!
	assert C.mw_event_count(802) == 0
	mw_drain()!
	assert C.mw_event_count(802) == 1
	C.mw_flag_set(5, 0)
	owner.focus_sidebar()!
	assert C.mw_event_count(804) == 1
	C.mw_flag_set(5, 1)
	owner.focus_sidebar()!
	assert C.mw_event_id(int(CallKind.focus)) == 4001
	owner.close_sidebar()!
	assert !owner.sidebar_open()
	mut state := owner.snapshot()
	defer { state.drop() }
	assert state.previous_focus_handle.len == 0
}

fn test_all_consent_precedes_any_removal_and_cancellation_is_atomic() {
	C.mw_reset()
	mw_case_consent() or { panic(err) }
	mw_end()
}

fn mw_case_consent() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mw_set(2, 'b', 'b', true, 1, 0)
	mw_set(3, 'c', 'c', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	owner.add(mw_native('workspace', 1))!
	owner.add(mw_native('workspace', 2))!
	owner.add(mw_native('workspace', 3))!
	mw_script(.prepare_workspace_close, 2, 1, .ready, false, true, 0, '')
	mw_script(.prepare_workspace_close, 3, 0, .ready, false, false, 0, '')
	mut task := owner.remove([mw_native('workspace', 2), mw_native('workspace', 3)], .close_project)!
	defer { task.drop() }
	assert !task.poll()!
	assert mw_keys(&owner) == ['c', 'b', 'a'] && C.mw_event_count(int(CallKind.clear_workspace_binding)) == 0
	mw_wait(mut task)!
	assert !task.bool_result()!
	assert mw_keys(&owner) == ['c', 'b', 'a'] && C.mw_event_count(int(CallKind.clear_workspace_binding)) == 0
}

fn test_removal_uses_same_group_then_restores_prompt_switched_display() {
	C.mw_reset()
	mw_case_remove() or { panic(err) }
	mw_end()
}

fn mw_case_remove() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mw_set(2, 'a', 'a', true, 1, 0)
	mw_set(3, 'c', 'c', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	owner.add(mw_native('workspace', 1))!
	owner.add(mw_native('workspace', 2))!
	owner.add(mw_native('workspace', 3))!
	owner.activate(mw_native('workspace', 2), []WeakNative{})!
	C.mw_disconnect_set(1, 1)
	mut same := owner.remove([mw_native('workspace', 2)], .close_project)!
	defer { same.drop() }
	mw_wait(mut same)!
	assert same.bool_result()! && owner.active_id() == 1
	assert mw_keys(&owner) == ['c', 'a']
	mw_set(2, 'b', 'b', true, 1, 0)
	owner.add(mw_native('workspace', 2))!
	mw_script(.prepare_workspace_close, 2, 1, .ready, false, true, 0, '')
	mut prompted := owner.remove([mw_native('workspace', 2)], .close_project)!
	defer { prompted.drop() }
	assert !prompted.poll()!
	owner.activate(mw_native('workspace', 3), []WeakNative{})!
	mw_wait(mut prompted)!
	assert owner.active_id() == 1 && prompted.bool_result()!
}

fn test_keep_project_reopens_roots_after_switching_to_neighbor() {
	C.mw_reset()
	mw_case_keep_project() or { panic(err) }
	mw_end()
}

fn mw_case_keep_project() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mw_set(2, 'b', 'b', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	owner.add(mw_native('workspace', 1))!
	owner.add(mw_native('workspace', 2))!
	mut task := owner.remove([mw_native('workspace', 1)], .keep_project)!
	defer { task.drop() }
	mw_wait(mut task)!
	assert task.bool_result()! && owner.active_id() == 20
	assert C.mw_event_count(int(CallKind.new_local_workspace)) == 1
	paths_result_1 := mw_string(C.mw_paths_get())
	assert paths_result_1 == 'a'
	mut state := owner.snapshot()
	defer { state.drop() }
	assert state.held.len == 2
}

fn test_closing_last_live_group_uses_empty_then_adjacent_local_saved_group() {
	C.mw_reset()
	mw_case_adjacent() or { panic(err) }
	mw_end()
}

fn mw_case_adjacent() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	owner.add(mw_native('workspace', 1))!
	owner.restore_project_groups([
		SerializedProjectGroupState{ key: mw_group('a'), expanded: true },
		SerializedProjectGroupState{ key: mw_group('b'), expanded: true },
	])
	mut task := owner.remove([mw_native('workspace', 1)], .close_project)!
	defer { task.drop() }
	mw_wait(mut task)!
	assert task.bool_result()! && owner.active_id() == 20
	assert C.mw_event_count(int(CallKind.new_workspace)) == 1
	paths_result_2 := mw_string(C.mw_paths_get())
	assert paths_result_2 == 'b'
	assert C.mw_event_first(int(CallKind.prepare_workspace_close)) < C.mw_event_first(int(CallKind.clear_workspace_binding))
}

fn test_local_creation_fallback_rechecks_only_this_window_and_preserves_real_errors() {
	C.mw_reset()
	mw_case_local_find() or { panic(err) }
	mw_end()
}

fn mw_case_local_find() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mw_set(2, 'b', 'b', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	mw_script(.metadata, -1, 1, .ready, false, true, 0, '')
	mut missing := owner.find_or_create_local_workspace(FindRequest{ paths: mw_paths('z'), provisional: [mw_group('b')], open_mode: .new_window })!
	defer { missing.drop() }
	assert !missing.poll()!
	owner.add(mw_native('workspace', 2))!
	mw_wait(mut missing)!
	mut found := missing.workspace_result()!
	defer { found.drop() }
	assert found.values[0].resource().id == 2 && owner.active_id() == 2
	assert C.mw_event_count(int(CallKind.new_local_workspace)) == 0
	mw_script(.metadata, -1, 0, .failed, false, false, 0, 'permission denied')
	mut errored := owner.find_or_create_local_workspace(FindRequest{ paths: mw_paths('z'), provisional: [mw_group('b')] })!
	defer { errored.drop() }
	mw_wait(mut errored)!
	paths_result_3 := mw_string(C.mw_paths_get())
	assert owner.active_id() == 20 && paths_result_3 == 'z'
	C.mw_flag_set(10, 21)
	mut empty := owner.find_or_create_local_workspace(FindRequest{ paths: PathList{}, provisional: [mw_group('b')] })!
	defer { empty.drop() }
	mw_wait(mut empty)!
	paths_result_4 := mw_string(C.mw_paths_get())
	assert paths_result_4 == ''
	mw_set(3, 'a|b', 'a|b', true, 2, 0)
	owner.add(mw_native('workspace', 3))!
	mut a := mw_paths('a')
	defer { a.drop() }
	mut original := owner.workspace_for_paths(&a, []RemoteOptions{})!
	defer { original.drop() }
	assert original.values.len == 1 && original.values[0].resource().id == 1
	mut duplicate := mw_paths('a|a')
	defer { duplicate.drop() }
	mut no_match := owner.workspace_for_paths(&duplicate, []RemoteOptions{})!
	defer { no_match.drop() }
	assert no_match.values.len == 0
}

fn test_remote_cancellation_and_all_missing_resolution_fallback() {
	C.mw_reset()
	mw_case_remote_find() or { panic(err) }
	mw_end()
}

fn mw_case_remote_find() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	mw_script(.connect_remote, -1, 0, .ready, false, false, 0, '')
	mut cancelled := owner.find_or_create_workspace(FindRequest{ paths: mw_paths('z'), host: [RemoteOptions{ identity: 'host-1' }], connect_remote: [mw_native('connector', 500)] })!
	defer { cancelled.drop() }
	assert C.mw_event_count(int(CallKind.connect_remote)) == 1
	cancelled.poll() or {
		assert err.msg() == 'Remote connection was cancelled'
		false
	}
	assert cancelled.completed && C.mw_event_count(int(CallKind.new_remote_project)) == 0
	C.mw_flag_set(13, 1) // The real sibling converts transport errors into None.
	mw_script(.resolve_abs_path, -1, 1, .ready, false, true, 0, '')
	mut remote_group := mw_group('b')
	defer { remote_group.drop() }
	remote_group.host = [RemoteOptions{ identity: 'host-1' }]
	mut task := owner.find_or_create_workspace(FindRequest{ paths: mw_paths('z'), host: [RemoteOptions{ identity: 'host-1' }], provisional: [remote_group.clone()], connect_remote: [mw_native('connector', 500)], init: [mw_native('unused_remote_init', 501)], open_mode: .new_window })!
	defer { task.drop() }
	assert !task.poll()!
	mw_wait(mut task)!
	paths_result_5 := mw_string(C.mw_paths_get())
	assert owner.active_id() == 20 && paths_result_5 == 'b'
	assert C.mw_event_count(int(CallKind.open_remote_project)) == 1 && C.mw_event_count(int(CallKind.log_error)) == 1
	C.mw_flag_set(2, 0)
	mut invalid := owner.find_or_create_workspace(FindRequest{ paths: mw_paths('different'), host: [RemoteOptions{ identity: 'host-1' }], connect_remote: [mw_native('connector', 500)] })!
	defer { invalid.drop() }
	invalid.poll() or {
		assert err.msg() == 'Window is not a MultiWorkspace'
		false
	}
	assert invalid.completed && C.mw_event_count(int(CallKind.open_remote_project)) == 1
}

fn test_open_project_enabled_empty_consent_and_disabled_reuse_errors() {
	C.mw_reset()
	mw_case_open_modes() or { panic(err) }
	mw_end()
}

fn mw_case_open_modes() ! {
	mw_set(1, '', '', true, 0, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	mw_script(.prepare_workspace_close, 1, 0, .ready, false, false, 0, '')
	mut stopped := owner.open_project([Path{ identity: 'b', display: 'b' }], .new_window)!
	defer { stopped.drop() }
	mw_wait(mut stopped)!
	mut original := stopped.workspace_result()!
	defer { original.drop() }
	assert original.values[0].resource().id == 1 && C.mw_event_count(int(CallKind.new_local_workspace)) == 0
	mut created := owner.open_project([Path{ identity: 'b', display: 'b' }], .new_window)!
	defer { created.drop() }
	mw_wait(mut created)!
	assert owner.active_id() == 20 && C.mw_event_id(920) == int(OpenMode.activate)
	mut state := owner.snapshot()
	defer { state.drop() }
	assert state.held.len == 1 && state.held[0].workspace.resource().id == 20
	C.mw_flag_set(0, 0)
	C.mw_flag_set(7, 1)
	C.mw_flag_set(11, 1)
	before := C.mw_event_count(int(CallKind.prepare_workspace_close))
	mut reused := owner.open_project([Path{ identity: 'b/file', display: 'b/file' }], .activate)!
	defer { reused.drop() }
	mw_wait(mut reused)!
	assert C.mw_event_count(int(CallKind.prepare_workspace_close)) == before && C.mw_event_count(int(CallKind.show_error)) == 2
	mut reused_result := reused.workspace_result()!
	defer { reused_result.drop() }
	assert reused_result.values[0].resource().id == 20
	mw_script(.prepare_workspace_close, 20, 0, .ready, false, false, 0, '')
	mut declined := owner.open_project([Path{ identity: 'c', display: 'c' }], .new_window)!
	defer { declined.drop() }
	mw_wait(mut declined)!
	assert owner.active_id() == 20 && C.mw_event_count(int(CallKind.open_paths)) == 1
}

fn test_flush_captures_state_and_removal_writes_detach_on_release() {
	C.mw_reset()
	mw_case_serialization() or { panic(err) }
	mw_end()
}

fn mw_case_serialization() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mw_set(2, 'b', 'b', true, 1, 0)
	C.mw_db_set(1, 101)
	C.mw_db_set(2, 102)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	owner.register_sidebar(mw_sidebar(&host))!
	owner.add(mw_native('workspace', 1))!
	mut captured := owner.serialize_now()!
	defer { captured.drop() }
	owner.add(mw_native('workspace', 2))!
	owner.activate(mw_native('workspace', 2), []WeakNative{})!
	assert captured.serialization[0].active_workspace_id == ?u64(101) && captured.serialization[0].project_groups.len == 1
	assert captured.serialization[0].sidebar_state == ['{"sidebar":true}']
	mw_wait(mut captured)!
	mw_script(.database_clear_binding, -1, 2, .ready, false, true, 0, '')
	mut first := mw_native('workspace', 1)
	defer { first.drop() }
	owner.detach_workspace(&first)!
	mut state := owner.snapshot()
	defer { state.drop() }
	assert state.pending_removal_tasks.len == 1
	mut drained := owner.take_pending_removal_tasks()!
	defer { drained.drop() }
	assert drained.values.len == 1
	mut native_write := native_task(&host, &drained.values[0])
	defer { native_write.drop() }
	mw_wait(mut native_write)!
	mut all := owner.flush_pending_serialization()!
	defer { all.drop() }
	assert all.values.len == 2
	for i in 0 .. all.values.len { mw_wait(mut all.values[i])! }
	owner.serialize()!
}

fn test_new_window_starts_flushes_before_removal_and_uses_input_path_order() {
	C.mw_reset()
	mw_case_new_window() or { panic(err) }
	mw_end()
}

fn mw_case_new_window() ! {
	mw_set(1, 'z|b', 'z|b', true, 2, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	defer { mw_drain() or { panic(err) } }
	owner.add(mw_native('workspace', 1))!
	mut key := mw_group('z|b')
	defer { key.drop() }
	mw_script(.flush_workspace_serialization, 1, 1, .ready, false, true, 0, '')
	mut task := owner.open_project_group_in_new_window(&key)!
	defer { task.drop() }
	assert C.mw_event_count(1000 + int(TaskKind.remove)) == 1
	assert C.mw_event_first(int(CallKind.flush_workspace_serialization)) < C.mw_event_first(1000 + int(TaskKind.remove))
	assert !task.poll()!
	mw_wait(mut task)!
	paths_result_6 := mw_string(C.mw_paths_get())
	assert paths_result_6 == 'z|b'
	assert owner.active_id() == 50 && C.mw_event_id(920) == int(OpenMode.new_window)
	mut empty := owner.remove([]Native{}, .keep_project)!
	defer { empty.drop() }
	assert empty.completed && !empty.bool_result()!
}

fn test_trait_defaults_missing_adapters_and_member_forwarding() {
	C.mw_reset()
	mw_case_defaults() or { panic(err) }
	mw_end()
}

fn mw_case_defaults() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mut missing := backend(Backend{})
	defer { missing.drop() }
	missing.get().get_settings() or {
		assert err.msg().contains('adapter unavailable')
		Settings{}
	}
	mut host := mw_backend()
	defer { host.drop() }
	mut native_sidebar := mw_native('sidebar_default', 301)
	defer { native_sidebar.drop() }
	assert sidebar_default_threads_active(native_sidebar.resource())!
	assert !sidebar_default_retains(native_sidebar.resource(), &WorktreePaths{}, &WorktreePaths{})!
	sidebar_default_prepare(native_sidebar.resource(), 7)!
	sidebar_default_toggle(native_sidebar.resource(), true, 7)!
	sidebar_default_cycle_project(native_sidebar.resource(), false, 7)!
	sidebar_default_cycle_thread(native_sidebar.resource(), true, 7)!
	assert sidebar_default_serialized(native_sidebar.resource())!.len == 0
	blob := '{}'
	sidebar_default_restore(native_sidebar.resource(), &blob, 7)!
	mut sidebar := sidebar_handle(native_sidebar.clone(), host.clone(), SidebarCallbacks{}, 7)
	defer { sidebar.drop() }
	sidebar.width() or {
		assert err.msg().contains('unavailable')
		f32(0)
	}
	assert sidebar.entity_id() == 301
	mut view := sidebar.to_any()
	defer { view.drop() }
	assert view.resource().id == 301
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	panel_type := 'Panel'
	modal_type := 'Modal'
	editor_type := 'Editor'
	item_type := 'Item'
	mut panel := owner.panel(&panel_type)!
	defer { panel.drop() }
	mut modal := owner.active_modal(&modal_type)!
	defer { modal.drop() }
	mut focused := owner.focus_panel(&panel_type)!
	defer { focused.drop() }
	mut active := owner.active_item_as(&editor_type)!
	defer { active.drop() }
	mut items := owner.items_of_type(&item_type)!
	defer { items.drop() }
	assert panel.values.len == 1 && modal.values.len == 1 && focused.values.len == 1 && active.values.len == 1 && items.values.len == 1
	owner.add_panel(mw_native('panel', 600))!
	owner.toggle_modal(&modal_type, mw_native('builder', 601))!
	owner.toggle_dock(.bottom)!
	assert owner.database_id()!.value == none
}

fn test_close_window_veto_context_and_flush_before_remove() {
	C.mw_reset()
	mw_case_close_window() or { panic(err) }
	mw_end()
}

fn mw_case_close_window() ! {
	mw_set(1, 'a', 'a', true, 1, 0)
	mut host := mw_backend()
	defer { host.drop() }
	mut owner := mw_root(&host)!
	defer { owner.drop() }
	C.mw_flag_set(2, 0)
	owner.close_window()!
	assert C.mw_event_count(int(CallKind.log_error)) == 1 && C.mw_event_count(int(CallKind.prepare_window_close)) == 0
	C.mw_flag_set(2, 1)
	mw_script(.prepare_window_close, -1, 0, .ready, false, false, 0, '')
	owner.close_window()!
	assert C.mw_event_count(int(CallKind.window_remove)) == 0
	mw_script(.prepare_window_close, -1, 0, .failed, false, false, 0, 'save failed')
	owner.close_window()!
	assert C.mw_event_count(901) == 1
	mw_script(.prepare_window_close, -1, 1, .ready, false, true, 0, '')
	owner.close_window()!
	assert C.mw_event_count(int(CallKind.window_remove)) == 1
	assert C.mw_event_first(int(CallKind.flush_windows_serialization)) < C.mw_event_first(int(CallKind.window_remove))
}

fn mw_string(value &char) string { return unsafe { cstring_to_vstring(value) } }

struct MwStrings implements Owned, Drop {
mut:
	values []string
	text   string
}

fn (mut value MwStrings) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []string{}
	unsafe { value.text.free() }
	value.text = ''
}

fn mw_create_workspace_reply(call &Call) !Reply {
	C.mw_record(920, int(call.open_mode), call.paths.len, 0, int(call.flag), c'')
	result := C.mw_flag(10)
	mut names := MwStrings{}
	defer { names.drop() }
	for i in 0 .. call.paths.len {
		if i > 0 { names.text += '|' }
		names.text += call.paths[i].identity
	}
	C.mw_paths(names.text.str)
	remote := if call.kind == .open_remote_project { 1 } else { 0 }
	C.mw_workspace(result, names.text.str, names.text.str, 1 - remote, call.paths.len, remote)
	return Reply{ native: [mw_query(call, result, true, true, call.flag || call.kind == .open_remote_project)] }
}
