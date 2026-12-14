// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdate

pub struct AutoUpdateSetting {
pub:
	enabled bool
}

pub fn from_settings(auto_update ?bool) AutoUpdateSetting {
	return AutoUpdateSetting{auto_update or { panic('auto_update setting must be resolved') }}
}

pub struct Application implements Drop {
mut:
	updaters         []AutoUpdater
	polling          []PollingTask
	subscriptions    []NativeLease
	observe_settings bool
}

pub fn init(client Handle, mut host Host) Application {
	workspace := host.register(.workspace_created, 0, 0)
	config := host.config()
	updater := new_auto_updater(config.version.clone(), client, mut host)
	mut subscriptions := [workspace]
	mut polling := []PollingTask{}
	enabled := config.compile_explanation == none && config.environment_explanation == none && config.channel != .unset && config.poll_for_updates
	if enabled {
		if config.auto_update { polling << updater.start_polling(mut host) }
		subscriptions << host.register(.settings_changed, updater.entity.id(), 0)
	}
	return Application{ updaters: [updater], polling: polling, subscriptions: subscriptions, observe_settings: enabled }
}

// The native workspace-created registration dispatches this local callback.
// Its action handlers dispatch check() and view_release_notes() above.
pub fn (app &Application) workspace_created(workspace_id u64, mut host Host) {
	host.register_workspace_actions(workspace_id, [Action.check, Action.view_release_notes])
}

pub fn (mut app Application) settings_changed(enabled bool, mut host Host) {
	if !app.observe_settings || app.updaters.len == 0 { return }
	if enabled {
		if app.polling.len == 0 { app.polling << app.updaters[0].start_polling(mut host) }
	} else {
		app.polling = []PollingTask{}
	}
}

pub fn (mut app Application) step(mut host Host) ! {
	if app.updaters.len == 0 { return }
	if app.polling.len > 0 {
		mut polling := app.polling.pop()
		polling.step(mut app.updaters[0], mut host) or {
			drop_owned(polling)
			return err
		}
		app.polling << polling
	}
	app.updaters[0].step(mut host)
}

pub fn get(app &Application) ?Handle {
	if app.updaters.len == 0 { return none }
	return app.updaters[0].entity.clone()
}

pub fn check(mut app Application, mut host Host) {
	config := host.config()
	if message := clone_string_option(config.compile_explanation) {
		host.prompt('Zed was installed via a package manager.', message)
		return
	}
	if message := clone_string_option(config.environment_explanation) {
		host.prompt('Zed was installed via a package manager.', message)
		return
	}
	if config.channel == .unset || !config.poll_for_updates { return }
	if app.updaters.len > 0 {
		app.updaters[0].poll(.manual, mut host)
	} else {
		host.prompt('Could not check for updates', 'Auto-updates disabled for non-bundled app.')
	}
}

pub fn release_notes_url(app &Application, mut host Host) ?string {
	config := host.config()
	match config.channel {
		.unset { return none }
		.stable, .preview {
			if app.updaters.len == 0 { return none }
			version := app.updaters[0].current_version_value.release()
			path := '/releases/${config.channel.dev_name()}/${version.str()}'
			return host.build_url(&app.updaters[0].client, path)
		}
		.nightly { return 'https://github.com/zed-industries/zed/commits/nightly/' }
		.dev { return 'https://github.com/zed-industries/zed/commits/main/' }
	}
}

pub fn view_release_notes(app &Application, mut host Host) ?bool {
	url := release_notes_url(app, mut host) or { return none }
	host.open_url(url)
	return none
}

@[markused]
pub fn (mut app Application) drop() {
	app.polling = []PollingTask{}
	app.subscriptions = []NativeLease{}
	app.updaters = []AutoUpdater{}
}
