// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/settings/src/settings_file.rs.
module settingsfile

import sync.arc

pub const empty_theme_name = 'empty-theme'
pub const watch_latency_ms = 100

pub struct FsIdentity {
pub:
	id u64
}

pub enum PathEventKind { removed created changed rescan unknown }
pub struct PathEvent {
pub:
	path string
	kind PathEventKind
}
pub enum PollKind { pending batch end }
pub struct EventPoll {
pub:
	kind PollKind
	events []PathEvent
}

pub struct SettingsReceiver implements Drop {
pub:
	id u64
	close fn (u64) = no_close
}
fn (mut receiver SettingsReceiver) drop() { receiver.close(receiver.id) }

// The producer lease is distinct from the receiver: ending or cancelling a
// watcher closes its output even while the caller still owns the receiver.
pub struct SettingsSender implements Drop {
pub:
	id u64
	close fn (u64) = no_close
mut:
	closed bool
}
pub fn (mut sender SettingsSender) close_channel() {
	if sender.closed { return }
	sender.closed = true
	sender.close(sender.id)
}
fn (mut sender SettingsSender) drop() { sender.close_channel() }

pub struct CompletionReceiver implements Drop {
pub:
	id u64
	close fn (u64) = no_close
}
fn (mut receiver CompletionReceiver) drop() { receiver.close(receiver.id) }

pub struct WatchStream implements Drop {
pub:
	id u64
	close fn (u64) = no_close
}
fn no_close(_ u64) {}
fn (mut stream WatchStream) drop() { stream.close(stream.id) }

// Sibling settings/FS/runtime types are explicit adapters. SettingsContent
// carries JSON until the full SettingsStore host supplies its schema-backed
// object; Ui2App is the stable application identity borrowed by an update.
pub struct Ui2App {
pub:
	id u64
}
pub struct SettingsContent {
pub mut:
	json string
}
pub type SettingsUpdateFn = fn (mut SettingsContent, &Ui2App)

// Rust transfers a FnOnce closure into SettingsStore. Keeping the callable
// private and consuming this owner on call makes a second invocation a move
// error, including when the host queues an update for a later UI2 turn.
pub struct SettingsUpdate implements Owned {
	@[required]
	callback SettingsUpdateFn
}
pub fn settings_update(callback SettingsUpdateFn) SettingsUpdate {
	return SettingsUpdate{callback: callback}
}
pub fn (update SettingsUpdate) call(mut content SettingsContent, app &Ui2App) {
	update.callback(mut content, app)
}

pub interface Ui2SettingsHost {
mut:
	new_channel() (SettingsSender, SettingsReceiver)
	canonicalize(fs &FsIdentity, path &string) !string
	load(fs &FsIdentity, path &string) !string
	metadata_exists(fs &FsIdentity, path &string) !bool
	watch(fs &FsIdentity, path &string, latency_ms int) WatchStream
	next_events(stream_id u64) EventPoll
	send(receiver_id u64, contents string) !
	detach(task WatchTask)
	update_global_settings(fs arc.Arc[FsIdentity], update SettingsUpdate)
	update_global_settings_with_completion(fs arc.Arc[FsIdentity], update SettingsUpdate) CompletionReceiver
}

// A task owns the shared Fs lease, watched paths and native watch stream. Its
// poll method is scheduled by UI2. This preserves pending/end distinctions
// while allowing deterministic tests without a Rust futures runtime.
pub struct WatchTask {
	fs arc.Arc[FsIdentity]
	directory bool
mut:
	sender SettingsSender
	path string
	config_paths []string
	stream ?WatchStream
	started bool
	empty_on_reload_error bool
	finished bool
}

pub fn watch_config_file(fs arc.Arc[FsIdentity], path string, mut host Ui2SettingsHost) (SettingsReceiver, WatchTask) {
	sender, receiver := host.new_channel()
	task := WatchTask{fs: fs, sender: sender, path: path}
	return receiver, task
}

pub fn watch_config_dir(fs arc.Arc[FsIdentity], dir_path string, config_paths []string, mut host Ui2SettingsHost) SettingsReceiver {
	sender, receiver := host.new_channel()
	// Rust accepts a HashSet: preserve membership/uniqueness even when the V
	// caller supplies repeated paths. Each retained string owns its bytes.
	mut unique := []string{}
	for path in config_paths {
		if path !in unique { unique << path.clone() }
	}
	host.detach(WatchTask{fs: fs, sender: sender, path: dir_path,
		config_paths: unique, directory: true})
	return receiver
}

// Consumers that probe empty reads need a signal on deletion and read failure.
pub fn (mut task WatchTask) emit_empty_on_reload_error() {
	task.empty_on_reload_error = true
}

pub fn (task &WatchTask) is_finished() bool { return task.finished }

fn (mut task WatchTask) finish() bool {
	task.finished = true
	// A completed Rust future drops its local stream and sender immediately;
	// retaining the task's completion handle must not retain either resource.
	task.stream = none
	task.sender.close_channel()
	return false
}

fn (task &WatchTask) stream_id() ?u64 {
	return task.stream?.id
}

fn (mut task WatchTask) send_loaded(path &string, mut host Ui2SettingsHost) bool {
	contents := host.load(task.fs.get(), path) or {
		if !task.empty_on_reload_error { return true }
		''.to_owned()
	}
	host.send(task.sender.id, contents) or { return task.finish() }
	return true
}

fn (mut task WatchTask) reload_all(mut host Ui2SettingsHost) bool {
	// Clone only path headers into independent owned values before calling a
	// mutable method; no task field is moved through the borrow.
	for i in 0 .. task.config_paths.len {
		path := task.config_paths[i].clone()
		if !task.send_loaded(&path, mut host) { return false }
	}
	return true
}

// true means the task remains scheduled; false means stream/send completion.
pub fn (mut task WatchTask) poll(mut host Ui2SettingsHost) bool {
	if task.finished { return false }
	if !task.started {
		task.started = true
		if task.directory {
			for i in 0 .. task.config_paths.len {
				path := task.config_paths[i].clone()
				exists := host.metadata_exists(task.fs.get(), &path) or { false }
				if exists && !task.send_loaded(&path, mut host) { return false }
			}
			task.stream = host.watch(task.fs.get(), &task.path, watch_latency_ms)
		} else {
			// Resolve symlinked parents before both watching and loading. On
			// failure keep the original path, exactly as unwrap_or_else does.
			if canonical := host.canonicalize(task.fs.get(), &task.path) { task.path = canonical }
			task.stream = host.watch(task.fs.get(), &task.path, watch_latency_ms)
			contents := host.load(task.fs.get(), &task.path) or { ''.to_owned() }
			host.send(task.sender.id, contents) or { return task.finish() }
		}
		return true
	}
	stream_id := task.stream_id() or { return task.finish() }
	event_poll := host.next_events(stream_id)
	match event_poll.kind {
		.pending { return true }
		.end { return task.finish() }
		.batch {}
	}
	if !task.directory {
		// Any batch, including an empty one, triggers a file reload.
		path := task.path.clone()
		return task.send_loaded(&path, mut host)
	}
	for event in event_poll.events {
		if event.path in task.config_paths {
			match event.kind {
				.removed {
					host.send(task.sender.id, ''.to_owned()) or { return task.finish() }
				}
				.created, .changed { if !task.send_loaded(&event.path, mut host) { return false } }
				.rescan { if !task.reload_all(mut host) { return false } }
				.unknown {}
			}
		} else if event.kind == .rescan && event.path == task.path {
			if !task.reload_all(mut host) { return false }
		}
	}
	return true
}

pub fn update_settings_file(fs arc.Arc[FsIdentity], update SettingsUpdate, mut host Ui2SettingsHost) {
	host.update_global_settings(fs, update)
}

pub fn update_settings_file_with_completion(fs arc.Arc[FsIdentity], update SettingsUpdate, mut host Ui2SettingsHost) CompletionReceiver {
	return host.update_global_settings_with_completion(fs, update)
}
