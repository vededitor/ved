// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import json2

pub fn (mut view ConversationView) notify_with_sound(caption string, icon string, mut window Window, mut cx ViewContext) {
	if cx.ui.settings.audio_enabled { view.play_notification_sound(&window, mut cx) }
	view.show_notification(caption, icon, mut window, mut cx)
}

pub fn (view &ConversationView) is_visible(multi_workspace &MultiWorkspaceSnapshot, cx &ViewContext) bool {
	workspace := &cx.ui.workspace
	if !workspace.available || workspace.id != view.workspace { return false }
	return (multi_workspace.sidebar_open && multi_workspace.threads_list_view_active)
		|| (multi_workspace.workspace_id == workspace.id && view.is_visible_in_agent_panel(workspace, cx))
}

pub fn (view &ConversationView) is_visible_in_agent_panel(workspace &WorkspaceSnapshot, cx &ViewContext) bool {
	return workspace.available && workspace.agent_panel_visible && workspace.panel_exists
		&& workspace.visible_conversation_id == view.entity_id
}

pub fn (view &ConversationView) agent_status_visible(window &Window, cx &ViewContext) bool {
	if !window.active { return false }
	if multi := window.multi_workspace { return view.is_visible(&multi, cx) }
	return cx.ui.workspace.available && cx.ui.workspace.id == view.workspace
		&& view.is_visible_in_agent_panel(&cx.ui.workspace, cx)
}

pub fn (view &ConversationView) play_notification_sound(window &Window, mut cx ViewContext) {
	visible := view.agent_status_visible(window, cx)
	policy := cx.ui.settings.play_sound_when_agent_done
	if policy == .always || (policy == .when_hidden && !visible) {
		cx.effect(HostEffect{
			kind:    'audio.play_sound'
			payload: {
				'sound': 'agent_done'
			}
		})
	}
}

pub fn (mut view ConversationView) show_notification(caption string, icon string, mut window Window, mut cx ViewContext) {
	if view.notifications.len > 0 { return }
	if view.agent_status_visible(&window, cx) { return }
	root := view.root_thread_view() or { return }
	root_work_dirs := root.thread.work_dirs()
	mut root_title := view.title_override(cx)
	if root_title == none { root_title = root.thread.title() }
	title := view.title_override(cx) or { root.thread.title() or { view.agent.id.clone() } }
	match cx.ui.settings.notify_when_agent_waiting {
		.primary_screen {
			cx.effect(HostEffect{
				kind:    'request_attention'
				payload: {
					'window': window.id.clone()
				}
			})
			if primary := cx.ui.primary_display {
				view.pop_up(icon.clone(), caption.clone(), title.clone(), view.thread_id.clone(), root_work_dirs, root_title, mut window, primary, mut cx)
			}
		}
		.all_screens {
			cx.effect(HostEffect{
				kind:    'request_attention'
				payload: {
					'window': window.id.clone()
				}
			})
			displays := cx.ui.displays.clone()
			for display in displays {
				view.pop_up(icon.clone(), caption.clone(), title.clone(), view.thread_id.clone(), root_work_dirs, root_title, mut window, display, mut cx)
			}
		}
		.never {
			// Don't show anything.
		}
	}
}

pub fn (mut view ConversationView) pop_up(icon string, caption string, title string, root_thread_id string, root_work_dirs ?[]string, root_title ?string, mut window Window, screen DisplaySnapshot, mut cx ViewContext) {
	mut project_name := ?string(none)
	if cx.ui.workspace.available && cx.ui.workspace.id == view.workspace && cx.ui.workspace.project_root_names.len > 0 {
		project_name = cx.ui.workspace.project_root_names[0].clone()
	}
	cx.ui.next_notification_id++
	id := '${view.entity_id}:notification:${cx.ui.next_notification_id}'
	descriptor := NotificationWindow{
		id:             id.clone()
		display_id:     screen.id.clone()
		owner_id:       view.entity_id.clone()
		icon:           icon
		caption:        caption
		title:          title
		project_name:   project_name
		root_thread_id: root_thread_id
		root_work_dirs: root_work_dirs
		root_title:     root_title
		workspace:      view.workspace.clone()
	}
	cx.ui.pending_notifications[id] = descriptor.clone()
	cx.effect(HostEffect{
		kind:    'open_agent_notification_window'
		payload: {
			'notification_id': id.clone()
			'descriptor':      json2.encode(descriptor)
		}
	})
}

// Opening a platform window is external. A failed open is logged; only an actual
// returned handle enters notifications and receives lifecycle subscriptions.
pub fn (mut view ConversationView) complete_notification_open(id string, failure ?string, mut window Window, mut cx ViewContext) {
	descriptor := cx.ui.pending_notifications[id] or { return }
	if descriptor.owner_id != view.entity_id { return }
	cx.ui.pending_notifications.delete(id.clone())
	if message := failure {
		cx.log_error(message.clone())
		return
	}
	view.notifications << descriptor.clone()
	mut subscriptions := ['notification_event', 'window_activation']
	if window.multi_workspace != none { subscriptions << 'multi_workspace_changed' }
	if cx.ui.workspace.available && cx.ui.workspace.id == view.workspace && cx.ui.workspace.panel_exists {
		subscriptions << 'agent_panel_active_view_changed'
		subscriptions << 'agent_panel_active_view_focused'
	}
	view.notification_subscriptions[id] = subscriptions.clone()
	cx.effect(HostEffect{
		kind:    'subscribe_notification'
		payload: {
			'notification_id': id.clone()
			'subscriptions':   json2.encode(subscriptions)
		}
	})
}

pub fn (mut view ConversationView) handle_notification_event(id string, accepted bool, mut window Window, mut cx ViewContext) {
	mut descriptor := ?NotificationWindow(none)
	for notification in view.notifications {
		if notification.id == id {
			descriptor = notification.clone()
			break
		}
	}
	notification := descriptor or { return }
	if accepted {
		if window.multi_workspace == none {
			cx.log_error('root view should be a MultiWorkspace')
			return
		}
		cx.effect(HostEffect{
			kind:    'activate_application'
			payload: {
				'ignoring_other_apps': 'true'
			}
		})
		cx.effect(HostEffect{
			kind:    'defer_activate_notification_thread'
			payload: {
				'window':    window.id.clone()
				'workspace': notification.workspace.clone()
				'agent':     view.connection_key.clone()
				'thread_id': notification.root_thread_id.clone()
				'work_dirs': json2.encode(notification.root_work_dirs)
				'title':     json2.encode(notification.root_title)
				'focus':     'true'
				'source':    'agent_panel'
			}
		})
	}
	view.dismiss_notifications(mut cx)
}

// Delivery of the deferred window callback preserves its workspace weak-handle
// check and the source reveal/load/focus sequence.
pub fn (view &ConversationView) complete_notification_activation(notification NotificationWindow, mut window Window, mut cx ViewContext) {
	window.active = true
	cx.effect(HostEffect{
		kind:    'activate_window'
		payload: {
			'window': window.id.clone()
		}
	})
	if !cx.ui.workspace.available || cx.ui.workspace.id != notification.workspace { return }
	cx.effect(HostEffect{
		kind:    'activate_workspace'
		payload: {
			'workspace': notification.workspace.clone()
		}
	})
	cx.effect(HostEffect{
		kind:    'reveal_agent_panel'
		payload: {
			'workspace': notification.workspace.clone()
		}
	})
	if cx.ui.workspace.panel_exists {
		cx.effect(HostEffect{
			kind:    'load_agent_thread'
			payload: {
				'agent':     view.connection_key.clone()
				'thread_id': notification.root_thread_id.clone()
				'work_dirs': json2.encode(notification.root_work_dirs)
				'title':     json2.encode(notification.root_title)
				'focus':     'true'
				'source':    'agent_panel'
			}
		})
	}
	cx.effect(HostEffect{
		kind:    'focus_agent_panel'
		payload: {
			'workspace': notification.workspace.clone()
		}
	})
}

pub fn (view &ConversationView) notification_visibility_changed(window &Window, mut cx ViewContext) {
	if !view.agent_status_visible(window, cx) { return }
	for notification in view.notifications {
		cx.effect(HostEffect{
			kind:    'dismiss_agent_notification'
			payload: {
				'notification_id': notification.id.clone()
			}
		})
	}
}

pub fn (mut view ConversationView) dismiss_notifications(mut cx ViewContext) bool {
	had_notifications := view.notifications.len > 0
	for notification in view.notifications {
		cx.effect(HostEffect{
			kind:    'remove_window'
			payload: {
				'window': notification.id.clone()
			}
		})
		view.notification_subscriptions.delete(notification.id)
	}
	view.notifications.clear()
	return had_notifications
}

pub fn (mut view ConversationView) agent_ui_font_size_changed(mut window Window, mut cx ViewContext) {
	if active := view.active_thread() {
		cx.effect(HostEffect{
			kind:       'entry_view_state.agent_ui_font_size_changed'
			session_id: active.session_id.clone()
			payload:    {
				'entry_view_state_id': active.entry_view_state_id.clone()
			}
		})
	}
}

pub fn (mut view ConversationView) invalidate_mermaid_caches(mut window Window, mut cx ViewContext) {
	current_theme_id := cx.ui.theme.id.clone()
	if previous := view.last_theme_id {
		if previous == current_theme_id { return }
	}
	view.last_theme_id = current_theme_id
	if connected := view.as_connected() {
		for _, acp_thread in connected.conversation.threads {
			acp_thread.invalidate_mermaid_caches(mut cx.acp)
		}
	}
}
