// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/auto_update_ui/src/auto_update_ui.rs.
module autoupdateui

pub struct NotificationTask implements Owned {
	lease NativeLease @[required]
	updater Handle @[required]
	flag_request Handle @[required]
}
pub struct ClearFlagTask implements Owned { lease NativeLease @[required] updater Handle @[required] }

pub struct ShownNotification implements Owned {
	lease NativeLease @[required]
pub:
	id u64
	workspace_id u64
	kind NotificationKind
	message string
	primary_message string
	show_suppress_button bool
	announcement ?AnnouncementToastNotification
	workspace WeakHandle @[required]
}

// The missing workspace helper retains a factory for the UpdateNotification
// type, presents it in future workspaces, and propagates dismissal globally.
struct NotificationTemplate implements IClone {
	kind NotificationKind
	content AnnouncementContent
	message string
}

pub struct Application implements Drop {
mut:
	subscriptions []NativeLease
	release_notes_tasks []ReleaseNotesTask
	notification_tasks []NotificationTask
	clear_flag_tasks []ClearFlagTask
	notifications []ShownNotification
	active_template []NotificationTemplate
	next_id u64 = 1
}

pub fn init(mut host Host) Application {
	mut app := Application{}
	notify_if_app_was_updated(mut app, mut host)
	app.subscriptions << host.observe_workspaces()
	return app
}

pub fn (mut app Application) workspace_created(workspace &Handle, mut host Host) {
	host.register_action(workspace, .view_release_notes_locally)
	if host.channel() in [.nightly, .dev] { host.register_action(workspace, .show_update_notification) }
	if app.active_template.len > 0 {
		template := app.active_template[0].clone()
		show_template_in_workspace(mut app, workspace, &template, mut host)
		drop_owned(template)
	}
}

pub fn (mut app Application) dispatch_action(workspace &Handle, action WorkspaceAction, mut host Host) {
	match action {
		.view_release_notes_locally { view_release_notes_locally(mut app, workspace, mut host) }
		.show_update_notification { show_update_notification(mut app, mut host) }
	}
}

pub fn show_update_notification(mut app Application, mut host Host) {
	updater := host.updater() or { return }
	current := host.current_version(&updater)
	version := current.release()
	app_name := host.channel().display_name()
	mut template := NotificationTemplate{kind: .message, message: 'Updated to ${app_name} ${version.str()}'}
	if content := announcement_for_version(&version, mut host) {
		template = NotificationTemplate{kind: .announcement, content: content}
	}
	workspaces := host.workspaces()
	show_template_in_workspaces(mut app, template, workspaces, mut host)
}

fn show_template_in_workspaces(mut app Application, template NotificationTemplate, workspaces []Handle, mut host Host) {
	app.active_template = [template.clone()]
	for index in 0 .. workspaces.len {
		show_template_in_workspace(mut app, &workspaces[index], &template, mut host)
	}
	// End the owned window snapshot here. The retained presentations use Weak
	// handles; they must not prolong the workspace lifetime through this list.
	drop_owned(workspaces)
	drop_owned(template)
}

fn show_template_in_workspace(mut app Application, workspace &Handle, template &NotificationTemplate, mut host Host) {
	id := app.next_id
	app.next_id++
	if template.kind == .announcement {
		announcement := new_announcement(template.content.clone(), mut host)
		notification := ShownNotification{lease: host.show_notification(workspace, id, .announcement), id: id,
			workspace_id: workspace.id(), kind: .announcement, announcement: announcement, workspace: workspace.downgrade()}
		store_notification(mut app, notification)
	} else {
		notification := ShownNotification{lease: host.show_notification(workspace, id, .message), id: id,
			workspace_id: workspace.id(), kind: .message, message: template.message.clone(), primary_message: 'View Release Notes',
			show_suppress_button: false, workspace: workspace.downgrade()}
		store_notification(mut app, notification)
	}
}

fn store_notification(mut app Application, notification ShownNotification) {
	mut replace_index := -1
	for index in 0 .. app.notifications.len { if app.notifications[index].workspace_id == notification.workspace_id { replace_index = index; break } }
	if replace_index >= 0 { app.notifications[replace_index] = notification } else { app.notifications << notification }
}

pub fn (app &Application) notification_count() int { return app.notifications.len }
pub fn (app &Application) notification_id(index int) u64 { return app.notifications[index].id }
pub fn (app &Application) notification_message(index int) string { return app.notifications[index].message.clone() }
pub fn (app &Application) notification_kind(index int) NotificationKind { return app.notifications[index].kind }
pub fn (app &Application) render_notification(index int, width f32, rem_size f32) ?RenderedAnnouncement {
	if toast := app.notifications[index].announcement { return toast.render(width, rem_size) }
	return none
}

pub fn (mut app Application) click_notification(id u64, click Click, mut host Host) {
	mut selected := -1
	for index in 0 .. app.notifications.len { if app.notifications[index].id == id { selected = index; break } }
	if selected < 0 { return }
	if app.notifications[selected].kind == .announcement {
		if view := app.render_notification(selected, 400, 16) {
			action := match click { .primary { view.primary_action.clone() } .secondary { view.secondary_action.clone() } .dismiss { view.dismiss_action.clone() } }
			invoke_toast_action(action, id, mut host)
			drop_owned(view)
		}
		if click != .secondary { clear_presentations(mut app) }
	} else if click == .primary {
		weak := app.notifications[selected].workspace.clone()
		if workspace := weak.upgrade() {
			view_release_notes_locally(mut app, &workspace, mut host)
			drop_owned(workspace)
		}
		drop_owned(weak)
		host.emit_dismiss(id)
		clear_presentations(mut app)
	} else if click == .dismiss { host.emit_dismiss(id); clear_presentations(mut app) }
}

fn clear_presentations(mut app Application) {
	app.notifications = []ShownNotification{}
	app.active_template = []NotificationTemplate{}
}

/// Shows a notification across all workspaces if an update was previously automatically installed
/// and this notification had not yet been shown.
pub fn notify_if_app_was_updated(mut app Application, mut host Host) {
	updater := host.updater() or { return }
	if host.channel() == .nightly { return }
	request := host.request_notification_flag(&updater)
	app.notification_tasks << NotificationTask{lease: host.spawn_task(.update_notification), updater: updater, flag_request: request}
}

pub fn (mut app Application) run_pending(mut host Host) {
	for app.notification_tasks.len > 0 {
		task := app.notification_tasks.pop()
		run_notification_task(task, mut app, mut host)
	}
	for app.release_notes_tasks.len > 0 { run_release_notes(app.release_notes_tasks.pop(), mut host) }
	for app.clear_flag_tasks.len > 0 { run_clear_flag(app.clear_flag_tasks.pop(), mut host) }
}

fn run_notification_task(task NotificationTask, mut app Application, mut host Host) {
	should_show := host.await_notification_flag(&task.flag_request) or { return }
	if should_show && host.begin_app_update() {
		show_update_notification(mut app, mut host)
		app.clear_flag_tasks << ClearFlagTask{lease: host.spawn_task(.clear_notification_flag), updater: task.updater.clone()}
	}
}

fn run_clear_flag(task ClearFlagTask, mut host Host) {
	host.clear_notification_flag(&task.updater) or { message := err.msg(); host.log_error(&message) }
}

@[markused]
pub fn (mut app Application) drop() {
	app.subscriptions = []NativeLease{}
	app.release_notes_tasks = []ReleaseNotesTask{}
	app.notification_tasks = []NotificationTask{}
	app.clear_flag_tasks = []ClearFlagTask{}
	app.notifications = []ShownNotification{}
	app.active_template = []NotificationTemplate{}
}
