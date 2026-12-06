// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

struct LeaderMessage implements Copy {
	peer ?u64
}

struct PendingUpdate implements Drop {
mut:
	leaders       []LeaderMessage
	update        UpdateSlot
	sender_closed bool
}

@[markused]
fn (mut pending PendingUpdate) drop() {
	pending.leaders = []LeaderMessage{}
	pending.update = UpdateSlot{}
}

struct EventState implements Drop {
mut:
	pending  SharedCell[PendingUpdate]
	autosave []Entity
}

@[markused]
fn (mut state EventState) drop() {
	mut guard := write_recover(&state.pending)
	mut pending := unsafe { guard.get() }
	pending.sender_closed = true
	guard.drop()
	state.pending.drop()
	for state.autosave.len > 0 {
		mut task := state.autosave.pop()
		task.drop()
	}
	state.autosave = []Entity{}
}

struct PaneEventCallback implements Drop {
mut:
	workspace WeakWorkspace  @[required]
	item      WeakItemHandle @[required]
	state     SharedCell[EventState]
}

@[markused]
fn (mut callback PaneEventCallback) drop() {
	callback.workspace.drop()
	callback.item.drop()
	callback.state.drop()
}

fn (callback &PaneEventCallback) fire(event &Event, window &Window, cx &App) {
	mut workspace := callback.workspace.upgrade() or { return }
	defer { workspace.drop() }
	mut item := callback.item.upgrade() or { return }
	defer { item.drop() }
	mut pane := workspace.pane_for_item(item.item_id()) or { return }
	defer { pane.drop() }
	mut followable := item.to_followable_item_handle(cx)
	if followable.len > 0 {
		leader := cx.host().leader_for_pane(workspace.id(), pane.id())
		if id := leader {
			if action := followable[0].to_follow_event(event) {
				if action == .unfollow { cx.host().unfollow(workspace.id(), id, window) }
			}
		}
		mut focus := item.item_focus_handle(cx)
		focused := cx.host().contains_focused(focus.id(), window)
		focus.drop()
		if focused {
			mut send := true
			mut peer := ?u64(none)
			if id := leader {
				if id.kind == .agent { send = false } else { peer = id.peer_id }
			}
			if send {
				mut state_guard := read_recover(&callback.state)
				mut pending_guard := write_recover(&state_guard.get().pending)
				mut pending := unsafe { pending_guard.get() }
				followable[0].add_event_to_update_proto(event, mut pending.update, window, cx)
				if !pending.sender_closed { pending.leaders << LeaderMessage{ peer: peer } }
				pending_guard.drop()
				state_guard.drop()
			}
		}
	}
	followable = []FollowableItemHandle{}
	mut serializable := item.to_serializable_item_handle(cx)
	if serializable.len > 0 && serializable[0].should_serialize(event, cx) {
		value := serializable[0].clone()
		cx.host().enqueue_serialization(workspace.id(), value) or { drop_owned(err) }
	}
	serializable = []SerializableItemHandle{}
	events := item.item_events(event)
	for mapped in events {
		match mapped {
			.close_item {
				cx.host().detach_task(cx.host().close_item(pane.id(), item.item_id(), window))
			}
			.update_tab {
				cx.host().update_item_dirty_state(workspace.id(), &item, window)
				if item.has_deleted_file(cx) && !item.is_dirty(cx) && item.workspace_settings(cx).close_on_file_delete {
					task := cx.host().close_item(pane.id(), item.item_id(), window)
					id := cx.host().spawn(workspace.id(), AfterCloseJob{ pane: pane.clone(), item_id: item.item_id(), tasks: [task] })
					cx.host().detach_task(native_task(own_entity(&cx.runtime, .task, id, 0)))
				} else {
					cx.host().emit_change_item_title(pane.id())
					cx.host().notify_pane(pane.id())
				}
			}
			.update_breadcrumbs {
				if active := cx.host().active_pane_id(workspace.id()) {
					if active == pane.id() {
						if active_item := cx.host().active_item_id(pane.id()) {
							if active_item == item.item_id() {
								cx.host().active_item_path_changed(workspace.id(), false, window)
							}
						}
					}
				}
			}
			.edit {
				autosave := item.workspace_settings(cx).autosave
				if autosave.kind == .after_delay {
					mut guard := write_recover(&callback.state)
					mut state := unsafe { guard.get() }
					for state.autosave.len > 0 {
						mut old := state.autosave.pop()
						old.drop()
					}
					state.autosave = []Entity{}
					id := cx.host().spawn(workspace.id(), AutosaveJob{ workspace: workspace.downgrade(), item: item.clone(), tasks: [cx.host().timer(autosave.milliseconds)] })
					state.autosave << own_entity(&cx.runtime, .task, id, 0)
					guard.drop()
				}
				cx.host().handle_item_edit(pane.id(), item.item_id())
			}
		}
	}
}

struct FollowerJob implements Drop {
	is_project_item bool
mut:
	workspace WeakWorkspace            @[required]
	item      WeakFollowableItemHandle @[required]
	pending   SharedCell[PendingUpdate]
	timers    []Task
}

fn (mut job FollowerJob) poll(window &Window, cx &App) !bool {
	if job.timers.len > 0 {
		result := job.timers[0].poll()!
		defer { drop_owned(result) }
		if result.pending { return false }
		job.timers = []Task{}
	}
	mut guard := write_recover(&job.pending)
	mut pending := unsafe { guard.get() }
	if pending.leaders.len == 0 {
		closed := pending.sender_closed
		guard.drop()
		return closed
	}
	leader := pending.leaders.last().peer
	pending.leaders = []LeaderMessage{}
	guard.drop()
	mut workspace := job.workspace.upgrade() or { return error('workspace was released') }
	defer { workspace.drop() }
	if live := job.item.upgrade() {
		mut item := live
		mut update_guard := write_recover(&job.pending)
		mut data := unsafe { update_guard.get() }
		mut variant := []ProtocolValue{}
		for data.update.value.len > 0 { variant << data.update.value.pop() }
		data.update.value = []ProtocolValue{}
		variant.reverse_in_place()
		update_guard.drop()
		mut proto_id := ?ProtoViewId(none)
		if id := item.remote_id(workspace.id(), window, cx) { proto_id = id.to_proto() }
		cx.host().update_followers(workspace.id(), job.is_project_item, FollowerUpdate{ id: proto_id, variant: variant, leader_id: leader }, window)
		item.drop()
	}
	job.timers << cx.host().timer(leader_update_throttle_ms)
	return false
}

@[markused]
fn (mut job FollowerJob) drop() {
	job.workspace.drop()
	job.item.drop()
	job.pending.drop()
	for job.timers.len > 0 {
		mut task := job.timers.pop()
		task.drop()
	}
	job.timers = []Task{}
}

struct AfterCloseJob implements Drop {
	item_id u64
mut:
	pane  Entity @[required]
	tasks []Task
}

fn (mut job AfterCloseJob) poll(_window &Window, cx &App) !bool {
	if job.tasks.len == 0 { return true }
	result := job.tasks[0].poll()!
	defer { drop_owned(result) }
	if result.pending { return false }
	job.tasks = []Task{}
	cx.host().remove_item_history(job.pane.id(), job.item_id)
	return true
}

@[markused]
fn (mut job AfterCloseJob) drop() {
	job.pane.drop()
	for job.tasks.len > 0 {
		mut task := job.tasks.pop()
		task.drop()
	}
	job.tasks = []Task{}
}

struct AutosaveJob implements Drop {
mut:
	workspace WeakWorkspace @[required]
	item      ItemHandle    @[required]
	tasks     []Task
	saving    bool
}

fn (mut job AutosaveJob) poll(window &Window, cx &App) !bool {
	if job.tasks.len == 0 { return true }
	result := job.tasks[0].poll()!
	defer { drop_owned(result) }
	if result.pending { return false }
	job.tasks = []Task{}
	if job.saving { return true }
	mut workspace := job.workspace.upgrade() or { return true }
	defer { workspace.drop() }
	job.saving = true
	job.tasks << cx.host().autosave_item(&job.item, cx.host().workspace_project(workspace.id()), window)
	return false
}

@[markused]
fn (mut job AutosaveJob) drop() {
	job.workspace.drop()
	job.item.drop()
	for job.tasks.len > 0 {
		mut task := job.tasks.pop()
		task.drop()
	}
	job.tasks = []Task{}
}

struct PaneFocusCallback implements Drop {
mut:
	workspace WeakWorkspace  @[required]
	item      WeakItemHandle @[required]
}

fn (callback &PaneFocusCallback) fire(window &Window, cx &App) {
	mut workspace := callback.workspace.upgrade() or { return }
	defer { workspace.drop() }
	mut item := callback.item.upgrade() or { return }
	defer { item.drop() }
	if item.workspace_settings(cx).autosave.kind != .on_focus_change { return }
	// Only trigger autosave if focus has truly left the item.
	// If focus is still within the item's hierarchy (e.g., moved to a context menu),
	// don't trigger autosave to avoid unwanted formatting and cursor jumps.
	mut focus := item.item_focus_handle(cx)
	inside := cx.host().contains_focused(focus.id(), window)
	focus.drop()
	if inside { return }
	// Add the item to a deferred save list. The actual save will happen when
	// focus lands on a pane or panel (via handle_pane_focused or
	// handle_panel_focused), or when the window deactivates.
	// This avoids saving when opening modals and skips saving if focus
	// returns to the same item.
	workspace.defer_save(&item)
	// Defer the flush to ensure all focus events are processed first.
	// This is needed because on_focus_out fires before handle_pane_focused
	// when switching items.
	cx.host().defer_callback(workspace.id(), FlushSavesCallback{ workspace: workspace.downgrade() })
}

@[markused]
fn (mut callback PaneFocusCallback) drop() {
	callback.workspace.drop()
	callback.item.drop()
}

struct FlushSavesCallback implements Drop {
mut:
	workspace WeakWorkspace @[required]
}

fn (callback &FlushSavesCallback) fire(window &Window, cx &App) {
	mut workspace := callback.workspace.upgrade() or { return }
	defer { workspace.drop() }
	// Don't flush if a modal is active - the user might return
	// to the original item when the modal is dismissed.
	if !cx.host().has_active_modal(workspace.id(), window) {
		cx.host().flush_deferred_saves(&workspace, window, cx)
	}
}

@[markused]
fn (mut callback FlushSavesCallback) drop() { callback.workspace.drop() }

struct SerializeWorkspaceCallback implements Drop {
mut:
	workspace WeakWorkspace @[required]
}

fn (callback &SerializeWorkspaceCallback) fire(window &Window, cx &App) {
	mut workspace := callback.workspace.upgrade() or { return }
	cx.host().serialize_workspace(workspace.id(), window)
	workspace.drop()
}

@[markused]
fn (mut callback SerializeWorkspaceCallback) drop() { callback.workspace.drop() }

struct PaneReleaseObserver implements Drop {
	item_id u64
mut:
	workspace     WeakWorkspace @[required]
	subscriptions []Entity
	workers       []Entity
}

fn (mut callback PaneReleaseObserver) fire(_window &Window, _cx &App) {
	if live := callback.workspace.upgrade() {
		mut workspace := live
		workspace.remove_item(callback.item_id)
		workspace.drop()
	}
	callback.release_captures()
}

fn (mut callback PaneReleaseObserver) release_captures() {
	for callback.subscriptions.len > 0 {
		mut value := callback.subscriptions.pop()
		value.drop()
	}
	callback.subscriptions = []Entity{}
	for callback.workers.len > 0 {
		mut value := callback.workers.pop()
		value.drop()
	}
	callback.workers = []Entity{}
}

@[markused]
fn (mut callback PaneReleaseObserver) drop() {
	callback.release_captures()
	callback.workspace.drop()
}
