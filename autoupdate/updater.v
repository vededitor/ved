// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdate

pub struct AutoUpdater implements Drop {
	entity            Handle      @[required]
	client            Handle      @[required]
	wake_subscription NativeLease @[required]
	wake              WeakHandle  @[required]
mut:
	current_version_value Version
	status_value          AutoUpdateStatus
	pending_poll          []UpdateTask
	quit_subscription     []NativeLease
	restart_subscription  []NativeLease
	check_type            UpdateCheckType
	dismissed             []AutoUpdateStatus
}

pub fn new_auto_updater(current_version Version, client Handle, mut host Host) AutoUpdater {
	entity := host.new_entity()
	config := host.config()
	mut quit := []NativeLease{}
	if config.os == 'windows' { quit << host.register(.app_quit, entity.id(), 0) }
	restart := host.register(.app_restart, entity.id(), 0)
	wake_subscription := host.register(.system_wake, entity.id(), 0)
	weak := entity.downgrade()
	return AutoUpdater{ entity: entity, client: client, wake_subscription: wake_subscription, wake: weak, current_version_value: current_version, status_value: status(.idle, Version{}, none), quit_subscription: quit, restart_subscription: [restart], check_type: .automatic }
}

pub fn (updater &AutoUpdater) entity_handle() Handle { return updater.entity.clone() }

pub fn (updater &AutoUpdater) wake_handle() WeakHandle { return updater.wake.clone() }

pub fn (updater &'a AutoUpdater) borrowed_version['a]() &'a Version {
	return &updater.current_version_value
}

pub fn (updater &AutoUpdater) current_version() Version {
	return updater.current_version_value.clone()
}

pub fn (updater &AutoUpdater) status() AutoUpdateStatus { return updater.status_value.clone() }

pub fn (updater &AutoUpdater) update_check_type() UpdateCheckType { return updater.check_type }

pub fn (updater &AutoUpdater) dismissed_status() ?AutoUpdateStatus {
	if updater.dismissed.len == 0 { return none }
	return updater.dismissed[0].clone()
}

pub fn (mut updater AutoUpdater) dismiss_status(value AutoUpdateStatus, mut host Host) {
	updater.dismissed = [value]
	host.notify(updater.entity.id())
}

pub fn (mut updater AutoUpdater) dismiss(mut host Host) bool {
	if updater.status_value.kind == .idle { return false }
	updater.status_value = status(.idle, Version{}, none)
	host.notify(updater.entity.id())
	return true
}

pub fn (mut updater AutoUpdater) on_app_restart() { updater.quit_subscription = []NativeLease{} }

pub fn (mut updater AutoUpdater) on_system_wake(mut host Host) {
	owner := updater.wake.upgrade() or { return }
	defer { drop_owned(owner) }
	updater.restart_after_wake(mut host)
}

pub fn (mut updater AutoUpdater) restart_after_wake(mut host Host) {
	// Only network phases can be safely restarted. `Installing` is a local
	// operation (mounting a dmg, rsync, etc.) that must not be interrupted.
	if updater.status_value.kind !in [.checking, .downloading] { return }
	check_type := updater.check_type
	updater.pending_poll = []UpdateTask{}
	updater.status_value = status(.idle, Version{}, none)
	updater.poll(check_type, mut host)
}

pub fn (mut updater AutoUpdater) poll(check_type UpdateCheckType, mut host Host) {
	if check_type.is_manual() { updater.dismissed = []AutoUpdateStatus{} }
	if updater.pending_poll.len > 0 {
		if updater.check_type == .automatic {
			updater.check_type = check_type
			host.notify(updater.entity.id())
		}
		return
	}
	updater.check_type = check_type
	host.notify(updater.entity.id())
	updater.pending_poll << update(&updater, check_type, mut host)
}

pub fn (updater &AutoUpdater) has_pending_poll() bool { return updater.pending_poll.len > 0 }

pub fn (mut updater AutoUpdater) step(mut host Host) {
	if updater.pending_poll.len == 0 { return }
	mut task := updater.pending_poll.pop()
	completed := task.step(mut updater, mut host) or {
		updater.finish_error(task.check_type, err, mut host)
		host.task_completed(task.lease.id)
		drop_owned(task)
		return
	}
	if completed {
		host.task_completed(task.lease.id)
		drop_owned(task)
	} else {
		updater.pending_poll << task
	}
}

fn (mut updater AutoUpdater) finish_error(check_type UpdateCheckType, failure IError, mut host Host) {
	missing_dependency := failure is MissingDependencyError
	message := failure.msg()
	if check_type == .automatic && missing_dependency {
		host.log(.warning, 'auto-update: ${message}')
		updater.status_value = error_status_from_error(failure)
	} else if check_type == .automatic {
		// Be quiet if the check was automated (e.g. when offline)
		host.log(.info, 'auto-update check failed: error:${message}')
		updater.status_value = status(.idle, Version{}, none)
		drop_owned(failure)
	} else {
		host.log(.error, 'auto-update failed: error:${message}')
		updater.status_value = error_status_from_error(failure)
	}
	host.notify(updater.entity.id())
}

@[markused]
pub fn (mut updater AutoUpdater) drop() {
	updater.pending_poll = []UpdateTask{}
	updater.quit_subscription = []NativeLease{}
	updater.restart_subscription = []NativeLease{}
	updater.dismissed = []AutoUpdateStatus{}
	updater.status_value.drop()
	updater.current_version_value.pre = ''
	updater.current_version_value.build = ''
	updater.wake_subscription.drop()
	updater.wake.drop()
	updater.client.drop()
	updater.entity.drop()
}

pub enum UpdatePhase {
	start
	fetch
	download
	install
}

pub struct UpdateTask implements Drop {
	entity     Handle      @[required]
	client     Handle      @[required]
	lease      NativeLease @[required]
	check_type UpdateCheckType
mut:
	phase     UpdatePhase
	previous  []AutoUpdateStatus
	installed Version
	newer     Version
	channel   ReleaseChannel
	requests  []AssetRequest
	downloads []DownloadTask
	installer []InstallerDir
	target    string
}

pub fn update(updater &AutoUpdater, check_type UpdateCheckType, mut host Host) UpdateTask {
	return UpdateTask{ entity: updater.entity.clone(), client: updater.client.clone(), lease: host.register(.update_task, updater.entity.id(), 0), check_type: check_type }
}

pub fn (mut task UpdateTask) step(mut updater AutoUpdater, mut host Host) !bool {
	if task.entity.id() != updater.entity.id() {
		return error('update task driven with a different updater')
	}
	match task.phase {
		.start {
			task.previous << updater.status_value.clone()
			task.installed = updater.current_version_value.clone()
			config := host.config()
			task.channel = if config.channel == .unset {
				ReleaseChannel.stable
			} else {
				config.channel
			}
			check_dependencies(mut host)!
			updater.status_value = status(.checking, Version{}, none)
			host.log(.info, 'Auto Update: checking for updates')
			host.notify(updater.entity.id())
			task.requests << new_asset_request(&task.client, task.channel, none, 'zed', config.os, config.arch, mut host)!
			task.phase = .fetch
			return false
		}
		.fetch {
			if !task.requests[0].step(mut host)! { return false }
			release := task.requests[0].take()!
			task.requests = []AssetRequest{}
			config := host.config()
			result := check_if_fetched_version_is_newer(task.channel, clone_string_option(config.commit_sha), config.commit_lookup_failed, &task.installed, release.version, &task.previous[0])!
			if newer := result.value {
				task.newer = newer
			} else {
				if task.previous[0].kind == .updated {
					updater.status_value = task.previous[0].clone()
				} else {
					if updater.check_type.is_manual() { host.emit_up_to_date(updater.entity.id()) }
					updater.status_value = status(.idle, Version{}, none)
				}
				host.notify(updater.entity.id())
				return true
			}
			updater.status_value = status(.downloading, task.newer.clone(), none)
			host.notify(updater.entity.id())
			directory := new_installer_dir(mut host) or { return contextual(err, 'Failed to create installer dir') }
			task.target = target_path(&directory, config.os)!
			task.installer << directory
			task.downloads << new_download_task(task.target, &release, &task.client, mut host) or { return contextual(err, 'Failed to download update to ${task.target}') }
			task.phase = .download
			return false
		}
		.download {
			tick := task.downloads[0].step(mut host) or { return contextual(err, 'Failed to download update to ${task.target}') }
			for progress in tick.progress {
				if updater.status_value.kind == .downloading {
					updater.status_value.progress = progress
					host.notify(updater.entity.id())
				}
			}
			if !tick.done { return false }
			task.downloads = []DownloadTask{}
			updater.status_value = status(.installing, task.newer.clone(), none)
			host.notify(updater.entity.id())
			task.phase = .install
			return false
		}
		.install {
			config := host.config()
			if config.app_path_error.len > 0 { return error(config.app_path_error) }
			directory := task.installer.pop()
			executor := host.background_executor()
			installed := install_release(directory, task.target.clone(), config.running_app_path.clone(), config.channel.dev_name(), executor, mut host) or { return contextual(err, 'Failed to install update at: ${task.target}') }
			if path := installed.value { host.set_restart_path(path) }
			notification := updater.set_should_show_update_notification(true, mut host)
			host.spawn_notification(notification)
			updater.status_value = status(.updated, task.newer.clone(), none)
			host.notify(updater.entity.id())
			return true
		}
	}
}

@[markused]
pub fn (mut task UpdateTask) drop() {
	task.requests = []AssetRequest{}
	task.downloads = []DownloadTask{}
	task.installer = []InstallerDir{}
	task.previous = []AutoUpdateStatus{}
	task.installed.pre = ''
	task.installed.build = ''
	task.newer.pre = ''
	task.newer.build = ''
	task.target = ''
	task.lease.drop()
	task.client.drop()
	task.entity.drop()
}

pub struct CleanupTask {}

pub fn (task CleanupTask) run(mut host Host) { cleanup_stale_installer_dirs(mut host) }

pub struct PollingTask implements Drop {
	weak  WeakHandle  @[required]
	lease NativeLease @[required]
pub:
	interval_seconds i64
mut:
	initialized bool
	next_poll   i64
}

pub fn (updater &AutoUpdater) start_polling(mut host Host) PollingTask {
	config := host.config()
	interval := if config.channel == .nightly {
		nightly_poll_interval_seconds
	} else {
		poll_interval_seconds
	}
	return PollingTask{ weak: updater.entity.downgrade(), lease: host.register(.poll_loop, updater.entity.id(), interval), interval_seconds: interval }
}

pub fn (mut polling PollingTask) step(mut updater AutoUpdater, mut host Host) ! {
	if !polling.initialized {
		config := host.config()
		if config.os == 'windows' {
			cleanup_windows(mut host) or { host.log(.error, 'failed to cleanup old directories: ${err.msg()}') }
		} else {
			host.spawn_cleanup(CleanupTask{})
		}
		polling.initialized = true
	}
	owner := polling.weak.upgrade() or { return error('auto-updater entity was released') }
	defer { drop_owned(owner) }
	if owner.id() != updater.entity.id() {
		return error('polling task driven with a different updater')
	}
	now := host.now_seconds()
	if now < polling.next_poll { return }
	updater.poll(.automatic, mut host)
	polling.next_poll = now + polling.interval_seconds
}

@[markused]
pub fn (mut polling PollingTask) drop() {
	polling.lease.drop()
	polling.weak.drop()
}
