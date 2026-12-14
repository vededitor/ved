// SPDX-License-Identifier: GPL-3.0-or-later
module collabpanel

pub fn on_notification_event(mut p CollabPanel, kind NotificationEventKind, entry &NotificationEntry) {
	match kind {
		.new_notification { add_toast(mut p, entry) }
		.removed, .read { remove_toast(mut p, entry.id) }
		.updated {}
	}
	notify(mut p)
}

pub fn present_notification(p &CollabPanel, entry &NotificationEntry) NotificationPresentation {
	ix := user_index(&p.snapshot, entry.notification.user_id) or { return NotificationPresentation{} }
	name := p.snapshot.users[ix].username.clone()
	text := match entry.notification.kind {
		.contact_request { name + ' wants to add you as a contact' }
		.contact_request_accepted { name + ' accepted your contact request' }
		.channel_invitation {
			name + ' invited you to join the #' + entry.notification.channel_name + ' channel'
		}
	}
	return NotificationPresentation{ present: true, actor: [p.snapshot.users[ix].clone()], text: text }
}

pub fn add_toast(mut p CollabPanel, entry &NotificationEntry) {
	presentation := present_notification(&p, entry)
	if !presentation.present { return }
	mut work := panel_work(&p, .toast_timer)
	work.id = entry.id
	work.duration_ms = toast_duration_ms
	task := start_attached(mut p, work) or {
		p.errors << err.msg()
		return
	}
	p.current_toast = [ToastState{ id: entry.id, task: task }]
	if !workspace_alive(&p) { return }
	focus := p.host.create_toast_focus() or {
		p.errors << err.msg()
		return
	}
	mut notification := []Notification{}
	if entry.notification.kind in [.contact_request, .channel_invitation] {
		notification << entry.notification.clone()
	}
	toast := Toast{ actor: presentation.actor.clone(), text: presentation.text.clone(), notification: notification, workspace: p.workspace.clone(), panel: downgrade_handle(&p.resources.panel), focus: focus }
	emit(mut p, Effect{ kind: .dismiss_toast, target: p.workspace.id })
	p.host.show_toast(toast) or {
		p.errors << err.msg()
		return
	}
	emit(mut p, Effect{ kind: .show_toast, target: p.workspace.id, id: entry.id })
}

pub fn dispatch_toast(toast Toast, host &Host) ! { host.show_toast(toast)! }

pub fn mark_notification_read(mut p CollabPanel, id u64) {
	for i in 0 .. p.mark_read_tasks.len { if p.mark_read_tasks[i].id == id { return } }
	mut work := panel_work(&p, .mark_notification_read)
	work.id = id
	work.strong = [p.resources.client.clone()]
	task := start_attached(mut p, work) or {
		p.errors << err.msg()
		return
	}
	p.mark_read_tasks << task
}

pub fn mark_contact_request_accepted_notifications_read(mut p CollabPanel, user_id u64) {
	mut ids := []u64{}
	for i in 0 .. p.snapshot.notifications.len {
		entry := &p.snapshot.notifications[i]
		if !entry.is_read && entry.notification.kind == .contact_request_accepted && entry.notification.user_id == user_id {
			ids << entry.id
		}
	}
	for id in ids { mark_notification_read(mut p, id) }
}

pub fn remove_toast(mut p CollabPanel, id u64) {
	if p.current_toast.len > 0 && p.current_toast[0].id == id { dismiss_toast(mut p) }
}

pub fn dismiss_toast(mut p CollabPanel) {
	p.current_toast.clear()
	if workspace_alive(&p) { emit(mut p, Effect{ kind: .dismiss_toast, target: p.workspace.id }) }
}

pub fn toast_focus_handle(toast &Toast) NativeHandle { return toast.focus.clone() }

pub fn toast_focus_collab_panel(toast &Toast, host &Host) ! {
	if weak_alive(&toast.workspace) {
		host.effect(&Effect{ kind: .focus_panel, target: toast.workspace.id, value: true })!
	}
}

pub fn toast_respond(mut toast Toast, mut p CollabPanel, accept bool) {
	if toast.notification.len > 0 {
		notification := toast.notification.pop()
		if toast.panel.id == p.resources.panel.id && weak_alive(&toast.panel) {
			match notification.kind {
				.contact_request { respond_to_contact_request(mut p, notification.user_id, accept) }
				.channel_invitation {
					respond_to_channel_invite(mut p, notification.channel_id, accept)
				}
				.contact_request_accepted {}
			}
		}
	}
	emit(mut p, Effect{ kind: .dismiss_notification, target: toast.focus.id })
}

pub fn invoke_toast_callback(mut toast Toast, mut p CollabPanel, kind CallbackKind) bool {
	match kind {
		.toast_accept {
			toast_respond(mut toast, mut p, true)
			emit(mut p, Effect{ kind: .stop_propagation })
		}
		.toast_decline {
			toast_respond(mut toast, mut p, false)
			emit(mut p, Effect{ kind: .stop_propagation })
		}
		.toast_dismiss {
			emit(mut p, Effect{ kind: .dismiss_notification, target: toast.focus.id })
		}
		.toast_focus {
			toast_focus_collab_panel(&toast, &p.host) or { p.errors << err.msg() }
			emit(mut p, Effect{ kind: .dismiss_notification, target: toast.focus.id })
		}
		else { return false }
	}
	return true
}

pub fn render_toast(toast &Toast) RowModel {
	response := toast.notification.len > 0
	accept := if response { CallbackKind.toast_accept } else { CallbackKind.toast_dismiss }
	decline := if response { CallbackKind.toast_decline } else { CallbackKind.toast_dismiss }
	return RowModel{
		id:         'collab_notification_toast'
		kind:       'toast'
		label:      toast.text.clone()
		avatar_uri: if toast.actor.len > 0 { toast.actor[0].avatar_uri.clone() } else { '' }
		callbacks:  [Callback{ kind: .toast_focus, target: toast.panel.clone() }]
		controls:   [
			Control{
				id:        if response { 'accept' } else { 'dismiss' }
				label:     if response {
					'Accept'
				} else {
					'Dismiss'
				}
				callbacks: [Callback{ kind: accept, target: toast.panel.clone() }]
			},
			Control{
				id:        if response { 'decline' } else { 'close' }
				label:     if response {
					'Decline'
				} else {
					'Close'
				}
				callbacks: [Callback{ kind: decline, target: toast.panel.clone() }]
			},
		]
	}
}

pub fn work_error_detail(work &Work, result &WorkResult) string {
	if work.kind == .set_visibility && result.error_code == 'BadPublicNesting' {
		return if result.error_direction == 'parent' {
			'To make a channel public, its parent channel must be public.'
		} else {
			'To make a channel private, all of its subchannels must be private.'
		}
	}
	if work.kind == .move_channel {
		match result.error_code {
			'BadPublicNesting' { return 'Public channels must have public parents' }
			'CircularNesting' { return 'You cannot move a channel into itself' }
			'WrongMoveTarget' { return 'You cannot move a channel into a different root channel' }
			else {}
		}
	}
	if work.kind == .set_participant_role && work.role == .member && result.error_code == 'NeedsCla' {
		return 'This user has not yet signed the CLA at https://zed.dev/cla.'
	}
	if work.kind == .join_project { return result.error_message.clone() }
	return ''
}

fn work_error_effects(work &Work, result &WorkResult) []Effect {
	if result.success { return []Effect{} }
	if work.kind in [.remove_channel, .remove_contact, .connect, .room_id] {
		if work.weak.len > 1 && weak_alive(&work.weak[1]) {
			message := if work.kind == .room_id {
				work.error_title + ': ' + result.error_message
			} else {
				result.error_message.clone()
			}
			return [Effect{ kind: .notify_workspace_error, target: work.weak[1].id, text: message }]
		}
		return []Effect{}
	}
	if work.error_title.len > 0 {
		detail := work_error_detail(work, result)
		return [Effect{
			kind: .prompt_error
			text: work.error_title + if detail.len > 0 {
				': ' + detail
			} else {
				''
			}
		}]
	}
	if work.kind in [.write_panel, .write_favorites, .write_filter, .delete_filter, .share_project,
		.share_wayland, .capture_sources, .share_screen] || (work.kind == .open_notes && work.text == 'workspace_action') {
		return [Effect{ kind: .log_error, text: result.error_message.clone() }]
	}
	return []Effect{}
}

fn report_work_error(mut p CollabPanel, work &Work, result &WorkResult) {
	effects := work_error_effects(work, result)
	for i in 0 .. effects.len {
		if effects[i].kind == .log_error { p.errors << effects[i].text.clone() }
		emit(mut p, effects[i].clone())
	}
}

fn task_matches(tasks &[]PendingTask, work &Work) bool {
	return tasks.len > 0 && tasks[0].token == work.token
}

// Detached closures capturing stores/rooms continue without a CollabPanel.
// The host uses this entry point when the weak panel has expired. No operation
// is reported complete before the host supplies its real result.
pub fn resume_detached(work &Work, result &WorkResult, host &Host) !bool {
	if work_is_cancelled(work) { return false }
	if !result.success {
		effects := work_error_effects(work, result)
		for i in 0 .. effects.len { host.effect(&effects[i])! }
		return false
	}
	if (work.kind == .prompt_leave && result.answer == 0) || (work.kind == .create_channel && work.accept) {
		if work.weak.len == 0 || !weak_alive(&work.weak[0]) {
			host.effect(&Effect{ kind: .prompt_error, text: work.error_title + ': collaboration panel was released before continuation' })!
			return false
		}
		return error('live panel continuation requires complete_work')
	}
	if work.kind in [.prompt_remove_contact, .prompt_remove_channel] && result.answer == 0 {
		mut next := Work{
			kind:   if work.kind == .prompt_remove_contact {
				.remove_contact
			} else {
				.remove_channel
			}
			id:     work.id
			strong: work.strong.clone()
			weak:   work.weak.clone()
		}
		next.error_title = work.error_title.clone()
		host.schedule(next)!
		return true
	}
	if work.kind == .room_id && work.weak.len > 1 && weak_alive(&work.weak[1]) {
		host.effect(&Effect{ kind: .clipboard, text: result.text.clone() })!
		host.effect(&Effect{ kind: .show_toast, target: work.weak[1].id, text: 'Room ID copied to clipboard', value: true })!
		return true
	}
	return false
}

pub fn complete_work(mut p CollabPanel, work &Work, result &WorkResult) bool {
	if work_is_cancelled(work) { return false }
	if work.weak.len > 0 && (work.weak[0].id != p.resources.panel.id || !weak_alive(&work.weak[0])) {
		return false
	}
	match work.kind {
		.write_panel {
			if !task_matches(&p.pending_panel, work) { return false }
			complete_guard(&p.pending_panel[0].guard)
			p.pending_panel.clear()
		}
		.write_favorites {
			if !task_matches(&p.pending_favorites, work) { return false }
			complete_guard(&p.pending_favorites[0].guard)
			p.pending_favorites.clear()
		}
		.write_filter, .delete_filter {
			if !task_matches(&p.pending_filter, work) { return false }
			complete_guard(&p.pending_filter[0].guard)
			p.pending_filter.clear()
		}
		.toast_timer {
			if p.current_toast.len == 0 || p.current_toast[0].task.token != work.token || p.current_toast[0].id != work.id {
				return false
			}
			complete_guard(&p.current_toast[0].task.guard)
			remove_toast(mut p, work.id)
		}
		.mark_notification_read {
			mut index := -1
			for i in 0 .. p.mark_read_tasks.len {
				if p.mark_read_tasks[i].id == work.id && p.mark_read_tasks[i].token == work.token {
					index = i
					break
				}
			}
			if index < 0 { return false }
			complete_guard(&p.mark_read_tasks[index].guard)
			p.mark_read_tasks.delete(index)
		}
		else {}
	}
	report_work_error(mut p, work, result)
	if work.kind == .remove_channel { activate_focus(mut p) }
	if !result.success { return true }
	match work.kind {
		.create_channel {
			if work.accept { show_channel_modal(mut p, result.id, .invite_members) }
		}
		.prompt_leave {
			if result.answer == 0 {
				mut next := panel_work(&p, .remove_member)
				next.id = work.id
				next.other_id = work.other_id
				next.error_title = 'Failed to leave channel'
				next.strong = [p.resources.channel_store.clone()]
				schedule(mut p, next)
			}
		}
		.prompt_remove_contact, .prompt_remove_channel, .room_id {
			resume_detached(work, result, &p.host) or { p.errors << err.msg() }
		}
		else {}
	}
	return true
}
