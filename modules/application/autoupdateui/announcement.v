// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdateui

pub const delta_announcement_key = 'delta_announcement_dismissed'

pub struct AnnouncementContent implements IClone {
pub:
	heading string
	description string
	bullet_items []string
	primary_action_label string
	secondary_action_label string
	primary_action_url string
	secondary_action_url string
}

pub fn announcement_for_version(version &Version, mut host Host) ?AnnouncementContent {
	if version.major < 1 || (version.major == 1 && version.minor < 22)
		|| (version.major == 1 && version.minor == 22 && version.patch == 0 && version.pre.len > 0)
		|| host.disable_ai() || host.announcement_dismissed(&delta_announcement_key) { return none }
	return AnnouncementContent{heading: 'Introducing Delta',
		description: 'Built on DeltaDB, so your threads and code stay in sync across machines and teammates.',
		bullet_items: ['Made by the Zed team, with the same quality and performance',
			'Work with teammates and agents in the same thread, live or later',
			'Pick up your thread on the web or your phone, without committing or pushing'],
		primary_action_label: 'Try Delta', secondary_action_label: 'Learn More',
		primary_action_url: 'https://delta.dev/', secondary_action_url: 'https://delta.dev/docs/getting-started'}
}

pub struct AnnouncementToastNotification implements Owned {
	focus Handle @[required]
pub:
	content AnnouncementContent
}

pub fn new_announcement(content AnnouncementContent, mut host Host) AnnouncementToastNotification {
	return AnnouncementToastNotification{focus: host.focus_handle(), content: content}
}

pub fn (notification &AnnouncementToastNotification) dismiss(id u64, mut host Host) {
	host.emit_dismiss(id)
	host.set_announcement_dismissed(&delta_announcement_key, true)
}

pub fn (notification &AnnouncementToastNotification) focus_handle() Handle { return notification.focus.clone() }

pub struct ListBulletItem implements IClone { pub: text string }
pub struct ToastAction implements IClone { pub: kind Click url string event string dismiss bool }
pub struct RenderedAnnouncement implements IClone {
pub:
	self_end bool
	flex_none bool
	width_rem f32
	max_width_px f32
	illustration string
	heading string
	description string
	bullet_items []ListBulletItem
	primary_action_label string
	secondary_action_label string
	primary_action ToastAction
	secondary_action ToastAction
	dismiss_action ToastAction
}

pub fn (notification &AnnouncementToastNotification) render(viewport_width f32, rem_size f32) RenderedAnnouncement {
	mut bullets := []ListBulletItem{}
	for index in 0 .. notification.content.bullet_items.len { bullets << ListBulletItem{text: notification.content.bullet_items[index].clone()} }
	maximum := viewport_width - rem_size * 1.5
	return RenderedAnnouncement{self_end: true, flex_none: true, width_rem: 25, max_width_px: if maximum > 0 { maximum } else { 0 },
		illustration: 'Delta', heading: notification.content.heading.clone(), description: notification.content.description.clone(),
		bullet_items: bullets, primary_action_label: notification.content.primary_action_label.clone(),
		secondary_action_label: notification.content.secondary_action_label.clone(),
		primary_action: ToastAction{kind: .primary, url: notification.content.primary_action_url.clone(), event: 'Delta Announcement Main Click', dismiss: true},
		secondary_action: ToastAction{kind: .secondary, url: notification.content.secondary_action_url.clone(), event: 'Delta Announcement Secondary Click'},
		dismiss_action: ToastAction{kind: .dismiss, event: 'Delta Announcement Dismiss', dismiss: true}}
}

pub fn invoke_toast_action(action ToastAction, id u64, mut host Host) {
	host.telemetry(&action.event)
	if action.kind != .dismiss { host.open_url(&action.url) }
	if action.dismiss {
		host.emit_dismiss(id)
		host.set_announcement_dismissed(&delta_announcement_key, true)
	}
}
