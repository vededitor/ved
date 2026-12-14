// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/title_bar/src/update_version.rs at 1ee5d079.
module titlebarupdate

import modules.application.autoupdate
import modules.ui.uiupdatebutton

const up_to_date_display_ms = 4000

pub struct Snapshot implements Owned {
pub:
	status autoupdate.AutoUpdateStatus
pub mut:
	check_type autoupdate.UpdateCheckType
	dismissed ?autoupdate.AutoUpdateStatus
}

pub fn snapshot(updater &autoupdate.AutoUpdater) Snapshot {
	return Snapshot{
		status: updater.status()
		check_type: updater.update_check_type()
		dismissed: updater.dismissed_status()
	}
}

// Scoped to a single title-bar entity. Observers and timers call the matching
// event methods on that entity only while it is alive.
pub interface Host {
	current() ?Snapshot
mut:
	observe_updater()
	subscribe_updater()
	start_timer(delay_ms int, generation u64) autoupdate.NativeLease
	dismiss_status(status autoupdate.AutoUpdateStatus)
	notify()
	reload_workspace()
	open_log()
}

pub struct UpdateVersion implements Owned {
mut:
	state Snapshot
	timer []autoupdate.NativeLease
	generation u64
}

pub fn new(mut host Host) UpdateVersion {
	mut initial := host.current() or { return UpdateVersion{} }
	host.observe_updater()
	host.subscribe_updater()
	initial.check_type = .automatic
	return UpdateVersion{state: initial}
}

pub fn (mut view UpdateVersion) on_change(mut host Host) {
	state := host.current() or { return }
	view.state = state
	if view.state.status.kind != .idle { view.hide_up_to_date() }
	host.notify()
}

pub fn (mut view UpdateVersion) on_event(event autoupdate.AutoUpdateEvent, mut host Host) {
	match event {
		.up_to_date { view.show_up_to_date(mut host) }
	}
}

fn (mut view UpdateVersion) show_up_to_date(mut host Host) {
	view.generation++
	view.timer = [host.start_timer(up_to_date_display_ms, view.generation)]
}

fn (mut view UpdateVersion) hide_up_to_date() {
	view.timer = []autoupdate.NativeLease{}
}

pub fn (mut view UpdateVersion) on_timer(generation u64, mut host Host) {
	if view.timer.len == 0 || generation != view.generation { return }
	view.hide_up_to_date()
	host.notify()
}

pub fn (mut view UpdateVersion) update_simulation(mut host Host) {
	version := autoupdate.Version{major: 1, minor: 99}
	next := match view.state.status.kind {
		.idle { autoupdate.status(.checking, autoupdate.Version{}, none) }
		.checking { autoupdate.status(.downloading, version.clone(), f32(0.5)) }
		.downloading { autoupdate.status(.installing, version.clone(), none) }
		.installing { autoupdate.status(.updated, version.clone(), none) }
		.updated { autoupdate.error_status('Network timeout') }
		.errored { autoupdate.status(.idle, autoupdate.Version{}, none) }
	}
	view.state = Snapshot{status: next, check_type: .manual}
	view.hide_up_to_date()
	host.notify()
}

pub fn (view &UpdateVersion) show_update_in_menu_bar() bool {
	return view.is_dismissed() && view.state.status.is_updated()
}

fn (view &UpdateVersion) is_dismissed() bool {
	if dismissed := view.state.dismissed { return dismissed.eq(&view.state.status) }
	return false
}

fn (mut view UpdateVersion) dismiss(mut host Host) {
	view.state.dismissed = view.state.status.clone()
	if _ := host.current() { host.dismiss_status(view.state.status.clone()) }
	host.notify()
}

fn version_tooltip_message(version &autoupdate.Version) string {
	text := version.str()
	return uiupdatebutton.version_tooltip_message(&text)
}

fn download_tooltip(payload &[]string, cx &uiupdatebutton.Context) string {
	if download := cx.download {
		return uiupdatebutton.downloading_tooltip_message(&download.version, download.progress)
	}
	return (*payload)[0].clone()
}

fn action(payload &[]string, _ &uiupdatebutton.ClickEvent, mut cx uiupdatebutton.Context) {
	cx.actions << (*payload)[0].clone()
}

fn handler(name string) uiupdatebutton.ClickHandler {
	return uiupdatebutton.ClickHandler{payload: [name], handler: action}
}

pub fn (view &UpdateVersion) render(theme &uiupdatebutton.Theme) ?uiupdatebutton.ButtonView {
	if view.is_dismissed() { return none }
	if view.timer.len > 0 { return uiupdatebutton.up_to_date().render(theme) }
	status := &view.state.status
	button := match status.kind {
		.idle { return none }
		.checking {
			if !view.state.check_type.is_manual() { return none }
			uiupdatebutton.checking()
		}
		.downloading {
			uiupdatebutton.downloading(status.progress).tooltip_fn(uiupdatebutton.TooltipBuilder{
				payload: [version_tooltip_message(&status.version)]
				builder: download_tooltip
			})
		}
		.installing { uiupdatebutton.installing(version_tooltip_message(&status.version)) }
		.updated {
			uiupdatebutton.updated(version_tooltip_message(&status.version))
				.on_click(handler('reload')).on_dismiss(handler('dismiss'))
		}
		.errored {
			uiupdatebutton.errored(status.error_message())
				.on_click(handler('open_log')).on_dismiss(handler('dismiss'))
		}
	}
	return button.render(theme)
}

// Read the updater at hover time, even if the button has not been redrawn.
pub fn render_tooltip(button &uiupdatebutton.ButtonView, host &Host) ?string {
	mut cx := uiupdatebutton.Context{}
	if live := host.current() {
		if live.status.kind == .downloading {
			cx.download = uiupdatebutton.Download{version: live.status.version.str(), progress: live.status.progress}
		}
	}
	return button.render_tooltip(&cx)
}

pub fn (mut view UpdateVersion) dispatch(cx uiupdatebutton.Context, mut host Host) {
	for name in cx.actions {
		match name {
			'reload' { host.reload_workspace() }
			'open_log' { host.open_log() }
			'dismiss' { view.dismiss(mut host) }
			else {}
		}
	}
}
