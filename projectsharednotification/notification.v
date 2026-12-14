// Zed crates/collab_ui/src/notifications/project_shared_notification.rs, rank 1289.
module projectsharednotification

import sync.arc
import ui
import log

pub struct User {
pub:
	legacy_id u64
	username string
	avatar_uri ?string
}

pub struct AppState {
pub:
	id u64
}

pub struct ProjectSharedNotification {
pub:
	project_id u64
	worktree_root_names []string
	owner arc.Arc[User]
	app_state arc.Weak[AppState]
}

pub enum RoomEventKind {
	remote_project_shared
	remote_project_unshared
	remote_project_joined
	remote_project_invitation_discarded
	room_left
	other
}

pub struct RoomEvent {
pub:
	kind RoomEventKind
	project_id u64
	owner []arc.Arc[User]
	worktree_root_names []string
}

// Missing ActiveCall, room and workspace services are typed V UI boundaries.
// The application owns windows and dispatches events to the notification owner.
pub interface NotificationHost {
	displays() []u64
mut:
	subscribe_active_call()
	open_notification(screen u64, width f64, height f64, notification ProjectSharedNotification) !u64
	remove_window(window u64)
	join_in_room_project(project_id u64, legacy_id u64, app_state arc.Arc[AppState]) !
	discard_invitation(project_id u64)
	avatar(uri &string, frame ui.Rect) ui.Element
}

pub struct Notifications {
mut:
	app_state arc.Weak[AppState]
	windows map[u64][]u64
}

pub fn init(app_state &arc.Arc[AppState], mut host NotificationHost) Notifications {
	host.subscribe_active_call()
	return Notifications{app_state: app_state.downgrade(), windows: map[u64][]u64{}}
}

pub fn (mut notifications Notifications) on_event(event &RoomEvent, mut host NotificationHost) {
	match event.kind {
		.remote_project_shared {
			if event.owner.len == 0 { return }
			for screen in host.displays() {
				notification := ProjectSharedNotification{
					project_id: event.project_id
					worktree_root_names: event.worktree_root_names.clone()
					owner: event.owner[0].clone()
					app_state: notifications.app_state.clone()
				}
				window := host.open_notification(screen, 400, 72, notification) or {
					log.error(err.msg())
					continue
				}
				mut windows := notifications.windows[event.project_id].clone()
				windows << window
				notifications.windows[event.project_id] = windows
			}
		}
		.remote_project_unshared, .remote_project_joined, .remote_project_invitation_discarded {
			if event.project_id in notifications.windows {
				windows := notifications.windows[event.project_id].clone()
				notifications.windows.delete(event.project_id)
				for window in windows { host.remove_window(window) }
			}
		}
		.room_left {
			for _, windows in notifications.windows {
				for window in windows { host.remove_window(window) }
			}
			notifications.windows.clear()
		}
		.other {}
	}
}

pub fn (notification &ProjectSharedNotification) join(mut host NotificationHost) {
	if app_state := notification.app_state.upgrade() {
		host.join_in_room_project(notification.project_id, notification.owner.get().legacy_id, app_state) or {
			log.error(err.msg())
		}
	}
}

pub fn (notification &ProjectSharedNotification) dismiss(mut host NotificationHost) {
	host.discard_invitation(notification.project_id)
}

pub fn (notification &ProjectSharedNotification) render(frame ui.Rect, muted u32, mut host NotificationHost) ui.Element {
	owner := notification.owner.get()
	no_roots := notification.worktree_root_names.len == 0
	punctuation := if no_roots { '' } else { ':' }
	main_label := '${owner.username} is sharing a project with you${punctuation}'
	mut children := []ui.Element{}
	if uri := owner.avatar_uri {
		children << host.avatar(&uri, ui.rect(12, 14, 40, 40))
	}
	children << ui.label('', main_label, ui.rect(62, 10, frame.width - 74, 22), ui.TextStyle{size: 13})
	if !no_roots {
		children << ui.label('', notification.worktree_root_names.join(', '), ui.rect(62, 33, frame.width - 216, 24), ui.TextStyle{size: 12, color: muted})
	}
	children << ui.Element{kind: .button, id: 'open', action_id: 'open', text: 'Open', frame: ui.rect(frame.width - 150, 37, 62, 26), enabled: true}
	children << ui.Element{kind: .button, id: 'dismiss', action_id: 'dismiss', text: 'Dismiss', frame: ui.rect(frame.width - 82, 37, 72, 26), enabled: true}
	return ui.view('project-shared-notification', frame, ui.BoxStyle{}, children)
}
