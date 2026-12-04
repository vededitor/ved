// SPDX-License-Identifier: GPL-3.0-or-later
// Deferred application-wide notification creation and dismissal.
module workspacenotifications

import sync.arc

pub fn app_controller(host arc.Arc[Backend]) arc.Arc[AppController] {
	return arc.new(AppController{ registry: share(AppNotifications{}), windows: share(WindowList{}), host: host })
}

pub fn (mut app AppNotifications) insert(id NotificationId, builder arc.Arc[NotificationBuilder]) {
	app.remove(&id)
	app.app_notifications << AppEntry{ id: id, builder: builder }
}

pub fn (mut app AppNotifications) remove(id &NotificationId) {
	mut retained := []AppEntry{}
	for i in 0 .. app.app_notifications.len {
		if app.app_notifications[i].id != *id { retained << app.app_notifications[i].clone() }
	}
	app.app_notifications = retained
}

pub fn show_app_notification(app &arc.Arc[AppController], id NotificationId, builder arc.Arc[NotificationBuilder]) ! {
	mut operation := DeferredAppOperation{ app: app.clone(), id: id, builder: [builder] }
	defer { operation.drop() }
	app.get().host.get().schedule_deferred(app.get().host.get().resource.resource(), &operation)!
}

pub fn dismiss_app_notification(app &arc.Arc[AppController], id &NotificationId) ! {
	mut operation := DeferredAppOperation{ kind: .dismiss, app: app.clone(), id: id.clone() }
	defer { operation.drop() }
	app.get().host.get().schedule_deferred(app.get().host.get().resource.resource(), &operation)!
}

pub fn (mut operation DeferredAppOperation) run() ! {
	if operation.completed { return }
	operation.completed = true
	mut registry := operation.app.get().registry.snapshot()
	defer { registry.drop() }
	if operation.kind == .show {
		registry.insert(operation.id.clone(), operation.builder[0].clone())
	} else {
		registry.remove(&operation.id)
	}
	operation.app.get().registry.replace(registry.clone())
	mut windows := operation.app.get().windows.snapshot()
	defer { windows.drop() }
	for i in 0 .. windows.values.len {
		if !windows.values[i].is_multi_workspace { continue }
		for j in 0 .. windows.values[i].workspaces.len {
			if acquired := windows.values[i].workspaces[j].upgrade() {
				mut owner := acquired
				defer { owner.drop() }
				if operation.kind == .show {
					show_notification_without_handling_dismiss_events(&owner, &operation.id, &operation.builder[0], .application)!
				} else {
					owner.get().dismiss_notification(&operation.id)!
				}
			}
		}
	}
}

pub fn handle_notification_event(app &arc.Arc[AppController], workspace &arc.Weak[Workspace], id &NotificationId, kind ObservationKind, scope NotificationScope) ! {
	if kind == .dismiss && scope == .application {
		dismiss_app_notification(app, id)!
		return
	}
	if acquired := workspace.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		if kind == .suppress {
			owner.get().suppress_notification(id)!
		} else {
			owner.get().dismiss_notification(id)!
		}
	}
}
