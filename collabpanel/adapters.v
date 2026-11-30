// SPDX-License-Identifier: GPL-3.0-or-later
module collabpanel

// The scheduler consumes a complete Work owner. It must retain that value until
// execution/completion, honor cancellation receivers, and deliver actual results.
// Other callbacks borrow; a native host retaining their arguments must clone.
pub struct Host {
pub:
	effect              fn (&Effect) ! = missing_effect
	schedule            fn (Work) !    = missing_schedule
	observe             fn (Watch, &WeakHandle, &NativeHandle) !NativeHandle = missing_observe
	detach_observe      fn (Watch, &WeakHandle, &NativeHandle) !             = missing_detach_observe
	match_strings       fn (&[]Candidate, &string) ![]StringMatch            = missing_matches
	read_kvp            fn (&string) !Lookup             = missing_read
	create_menu         fn (&MenuModel) !MenuResources   = missing_menu
	create_toast_focus  fn () !NativeHandle              = missing_toast_focus
	show_toast          fn (Toast) !                     = missing_show_toast
	channel_link        fn (u64, bool) !string           = missing_link
	workspace_app_state fn (&NativeHandle) !NativeHandle = missing_app_state
}

fn missing_effect(_ &Effect) ! { return error('missing GPUI/editor/workspace effect adapter') }

fn missing_schedule(work Work) ! {
	owned := work
	_ = owned.kind
	return error('missing collaboration/background task scheduler')
}

fn missing_observe(_ Watch, _ &WeakHandle, _ &NativeHandle) !NativeHandle {
	return error('missing GPUI observe/subscribe adapter')
}

fn missing_detach_observe(_ Watch, _ &WeakHandle, _ &NativeHandle) ! {
	return error('missing detached editor subscription adapter')
}

fn missing_matches(_ &[]Candidate, _ &string) ![]StringMatch {
	return error('missing fuzzy::match_strings adapter')
}

fn missing_read(_ &string) !Lookup { return error('missing KeyValueStore read adapter') }

fn missing_menu(_ &MenuModel) !MenuResources {
	return error('missing ContextMenu resource adapter')
}

fn missing_toast_focus() !NativeHandle { return error('missing toast FocusHandle constructor') }

fn missing_show_toast(toast Toast) ! {
	owned := toast
	_ = owned.text.len
	return error('missing workspace show_notification adapter')
}

fn missing_link(_ u64, _ bool) !string { return error('missing Channel link/notes_link adapter') }

fn missing_app_state(_ &NativeHandle) !NativeHandle {
	return error('missing Workspace app_state clone adapter')
}

fn emit(mut p CollabPanel, effect Effect) {
	p.host.effect(&effect) or {
		p.errors << err.msg()
		p.effects << effect
		return
	}
	p.effects << effect
}

fn notify(mut p CollabPanel) { emit(mut p, Effect{ kind: .notify, target: p.resources.panel.id }) }

fn focus_id(mut p CollabPanel, id u64) { emit(mut p, Effect{ kind: .focus, target: id }) }

fn panel_work(p &CollabPanel, kind WorkKind) Work {
	return Work{ kind: kind, weak: [downgrade_handle(&p.resources.panel), p.workspace.clone()] }
}

fn schedule(mut p CollabPanel, work Work) {
	p.host.schedule(work) or { p.errors << err.msg() }
}

pub fn dispatch_work(work Work, host &Host) ! { host.schedule(work)! }

fn start_attached(mut p CollabPanel, work Work) !PendingTask {
	mut request := work
	token := p.next_token
	p.next_token++
	id := request.id
	guard, receiver := task_pair()
	request.token = token
	request.cancel = [receiver]
	p.host.schedule(request)!
	return PendingTask{ token: token, id: id, guard: guard }
}

pub fn work_is_cancelled(work &Work) bool {
	return work.cancel.len > 0 && task_status(&work.cancel[0]) == .cancelled
}

pub struct EffectBatch implements Owned {
pub:
	items []Effect
}

pub fn take_effects(mut p CollabPanel) EffectBatch {
	mut values := []Effect{}
	for p.effects.len > 0 { values << p.effects.pop_left() }
	return EffectBatch{ items: values }
}

fn callback(p &CollabPanel, kind CallbackKind, id u64) Callback {
	return Callback{ kind: kind, target: downgrade_handle(&p.resources.panel), id: id }
}

fn workspace_alive(p &CollabPanel) bool { return weak_alive(&p.workspace) }

pub fn init(host &Host) ! {
	host.effect(&Effect{ kind: .register_workspace_actions, text: 'ToggleFocus,Toggle,OpenChannelNotes,OpenChannelNotesById,Mute,Deafen,LeaveCall,CopyRoomId,ShareProject,ScreenShare' })!
}

pub enum WorkspaceAction {
	toggle_focus
	toggle
	open_channel_notes
	open_channel_notes_by_id
	mute
	deafen
	leave_call
	copy_room_id
	share_project
	screen_share
}

// Result of the native toggle is supplied by the host; this preserves the
// source's close-on-failed-toggle behavior without fabricating focus success.
pub fn workspace_action(mut p CollabPanel, action WorkspaceAction, id u64, toggle_succeeded bool) {
	match action {
		.toggle_focus {
			emit(mut p, Effect{ kind: .toggle_panel_focus })
			if p.filter_focused {
				emit(mut p, Effect{ kind: .select_all, target: p.resources.filter_editor.id })
			}
		}
		.toggle {
			emit(mut p, Effect{ kind: .toggle_panel_focus })
			if !toggle_succeeded { emit(mut p, Effect{ kind: .close_panel }) }
		}
		.open_channel_notes {
			if cid := p.snapshot.room.channel_id {
				if p.snapshot.room.present { workspace_open_notes(mut p, cid) }
			}
		}
		.open_channel_notes_by_id { workspace_open_notes(mut p, id) }
		.mute { schedule(mut p, panel_work(&p, .mute)) }
		.deafen { schedule(mut p, panel_work(&p, .deafen)) }
		.leave_call { leave_call(mut p) }
		.copy_room_id {
			if !p.snapshot.room.present {
				emit(mut p, Effect{ kind: .notify_workspace_error, text: 'There’s no active call; join one first.' })
				return
			}
			mut work := panel_work(&p, .room_id)
			work.strong = p.snapshot.room.owners.clone()
			work.error_title = 'Failed to get livekit room'
			schedule(mut p, work)
		}
		.share_project {
			emit(mut p, Effect{ kind: .debug_print, target: p.resources.project.id, text: 'project' })
			mut work := panel_work(&p, .deferred_share_project)
			work.deferred = true
			work.strong = [p.resources.project.clone()]
			schedule(mut p, work)
		}
		.screen_share {
			if !p.snapshot.room.present { return }
			mut work := panel_work(&p, .deferred_screen_share)
			work.deferred = true
			work.accept = true
			work.strong = p.snapshot.room.owners.clone()
			schedule(mut p, work)
		}
	}
}

// Run at the native window.defer turn. Project sharing reads the current room;
// screen sharing reads fresh facts for the room retained in work.strong.
pub fn execute_deferred_work(work &Work, fresh &Snapshot, host &Host) !bool {
	if work_is_cancelled(work) { return false }
	if work.kind == .deferred_share_project {
		if !fresh.room.present { return false }
		host.effect(&Effect{ kind: .debug_print, text: 'room' })!
		mut next := Work{
			kind:   if fresh.room.sharing_project {
				.unshare_project
			} else {
				.share_project
			}
			strong: work.strong.clone()
			weak:   work.weak.clone()
		}
		next.strong << fresh.room.owners.clone()
		host.schedule(next)!
		return true
	}
	if work.kind == .deferred_screen_share {
		kind := if fresh.room.local.sharing_screen {
			WorkKind.unshare_screen
		} else if fresh.is_linux && fresh.is_wayland {
			WorkKind.share_wayland
		} else {
			WorkKind.capture_sources
		}
		if kind == .capture_sources {
			mut room_weak := []WeakHandle{}
			for i in 0 .. work.strong.len { room_weak << downgrade_handle(&work.strong[i]) }
			host.schedule(Work{ kind: kind, weak: work.weak.clone(), room_weak: room_weak })!
			return true
		}
		host.schedule(Work{ kind: kind, accept: true, strong: work.strong.clone(), weak: work.weak.clone() })!
		return true
	}
	return false
}

// Consumes the source vector. The first native capture source moves into the
// sharing request, and every unselected source is released when this call ends.
pub fn complete_capture_sources(work &Work, sources ScreenSources, host &Host) !bool {
	mut owned := sources
	if work_is_cancelled(work) || work.kind != .capture_sources || owned.items.len == 0 {
		return false
	}
	if work.room_weak.len == 0 { return error('capture_sources requires a weak room target') }
	if room := upgrade_handle(&work.room_weak[0]) {
		first := owned.items[0].clone()
		owned.items.clear()
		next := Work{ kind: .share_screen, id: first.id, other_id: room.id, text: first.name.clone(), weak: work.weak.clone(), room_weak: work.room_weak.clone(), sources: [first] }
		host.schedule(next)!
		return true
	}
	host.effect(&Effect{ kind: .log_error, text: 'screen capture room was released before enumeration completed' })!
	return false
}

fn workspace_open_notes(mut p CollabPanel, id u64) {
	mut work := panel_work(&p, .open_notes)
	work.id = id
	work.deferred = true
	work.text = 'workspace_action'
	if owner := upgrade_handle(&p.workspace) { work.strong = [owner] }
	schedule(mut p, work)
}
