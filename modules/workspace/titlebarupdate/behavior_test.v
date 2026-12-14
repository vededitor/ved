// SPDX-License-Identifier: GPL-3.0-or-later
module titlebarupdate

import modules.application.autoupdate
import modules.ui.uiupdatebutton

__global released_timers []u64

struct Fixture {
mut:
	available bool = true
	kind autoupdate.StatusKind
	check_type autoupdate.UpdateCheckType
	version string = '1.0.0'
	progress ?f32
	dismissed []autoupdate.AutoUpdateStatus
	events []string
	generation u64
	notifications int
}

fn (host &Fixture) current() ?Snapshot {
	if !host.available { return none }
	version := autoupdate.parse_version(host.version.clone()) or { panic(err) }
	status := if host.kind == .errored { autoupdate.error_status('offline') }
		else { autoupdate.status(host.kind, version, host.progress) }
	mut dismissed := ?autoupdate.AutoUpdateStatus(none)
	if host.dismissed.len > 0 { dismissed = host.dismissed[0].clone() }
	return Snapshot{status, host.check_type, dismissed}
}

fn (mut host Fixture) observe_updater() { host.events << 'observe' }
fn (mut host Fixture) subscribe_updater() { host.events << 'subscribe' }
fn (mut host Fixture) notify() { host.notifications++ }
fn (mut host Fixture) reload_workspace() { host.events << 'reload' }
fn (mut host Fixture) open_log() { host.events << 'log' }
fn (mut host Fixture) dismiss_status(status autoupdate.AutoUpdateStatus) {
	host.dismissed = [status]
	host.events << 'dismiss'
}

fn release_timer(id u64) { released_timers << id }

fn (mut host Fixture) start_timer(delay_ms int, generation u64) autoupdate.NativeLease {
	assert delay_ms == 4000
	host.generation = generation
	return autoupdate.NativeLease{id: generation, release: release_timer}
}

fn test_manual_checks_and_timer_replacement() {
	released_timers = []u64{}
	mut host := Fixture{kind: .checking, check_type: .manual}
	mut view := new(mut host)
	theme := uiupdatebutton.Theme{}
	assert host.events == ['observe', 'subscribe']
	assert view.render(&theme) == none
	view.on_change(mut host)
	assert view.render(&theme)?.message == 'Checking for Zed Updates…'
	view.on_event(.up_to_date, mut host)
	host.kind = .idle
	view.on_change(mut host)
	assert view.render(&theme)?.message == 'Up to Date'
	view.on_event(.up_to_date, mut host)
	assert released_timers == [u64(1)]
	view.on_timer(1, mut host)
	assert view.render(&theme)?.message == 'Up to Date'
	view.on_timer(2, mut host)
	assert view.render(&theme) == none
	assert host.notifications == 3
	view.on_event(.up_to_date, mut host)
	host.kind = .checking
	host.check_type = .automatic
	view.on_change(mut host)
	view.on_timer(3, mut host)
	assert host.notifications == 4
	assert released_timers == [u64(1), 2, 3]
	assert view.render(&theme) == none
}

fn test_download_live_tooltip_and_fallback() {
	mut host := Fixture{kind: .downloading, progress: f32(0.25)}
	view := new(mut host)
	theme := uiupdatebutton.Theme{}
	button := view.render(&theme)?
	assert button.icon.circular_progress == ?f32(0.25)
	host.progress = f32(0.454)
	assert render_tooltip(&button, &host)? == 'Update to Version: 1.0.0 (45% downloaded)'
	host.version = '1.1.0'
	host.progress = f32(1.5)
	assert render_tooltip(&button, &host)? == 'Update to Version: 1.1.0 (100% downloaded)'
	host.progress = none
	assert render_tooltip(&button, &host)? == 'Update to Version: 1.1.0'
	host.kind = .installing
	assert render_tooltip(&button, &host)? == 'Update to Version: 1.0.0'
	host.available = false
	assert render_tooltip(&button, &host)? == 'Update to Version: 1.0.0'
}

fn test_updated_dismissal_and_menu() {
	mut host := Fixture{kind: .updated, version: '1.0.0+nightly.14d9a4189f058d8736339b06ff2340101eaea5af'}
	mut view := new(mut host)
	theme := uiupdatebutton.Theme{}
	event := uiupdatebutton.ClickEvent{}
	button := view.render(&theme)?
	assert render_tooltip(&button, &host)? == 'Update to Version: ' + host.version
	assert !view.show_update_in_menu_bar()
	mut cx := uiupdatebutton.Context{}
	button.click(&event, mut cx)
	button.dismiss(&event, mut cx)
	view.dispatch(cx, mut host)
	assert host.events == ['observe', 'subscribe', 'reload', 'dismiss']
	assert view.render(&theme) == none
	assert view.show_update_in_menu_bar()
	restored := new(mut host)
	assert restored.show_update_in_menu_bar()
	host.version = '1.0.0+nightly.new'
	view.on_change(mut host)
	assert !view.show_update_in_menu_bar()
	assert view.render(&theme)?.message == 'Restart to Update'
}

fn test_simulation_without_updater() {
	mut host := Fixture{available: false}
	mut view := new(mut host)
	theme := uiupdatebutton.Theme{}
	event := uiupdatebutton.ClickEvent{}
	assert view.render(&theme) == none
	for label in ['Checking for Zed Updates…', 'Downloading Zed Update…', 'Installing Zed Update…',
		'Restart to Update', 'Failed to Update'] {
		view.update_simulation(mut host)
		button := view.render(&theme)?
		assert button.message == label
		if label == 'Downloading Zed Update…' { assert button.icon.circular_progress == ?f32(0.5) }
		if label == 'Installing Zed Update…' {
			assert render_tooltip(&button, &host)? == 'Update to Version: 1.99.0'
		}
		if button.show_dismiss {
			mut cx := uiupdatebutton.Context{}
			if label == 'Failed to Update' {
				assert render_tooltip(&button, &host)? == 'Network timeout'
				button.click(&event, mut cx)
			}
			button.dismiss(&event, mut cx)
			view.dispatch(cx, mut host)
			assert view.render(&theme) == none
			assert view.show_update_in_menu_bar() == (label == 'Restart to Update')
		}
	}
	view.update_simulation(mut host)
	assert view.render(&theme) == none
	assert host.events == ['log']
	assert host.notifications == 8
}
