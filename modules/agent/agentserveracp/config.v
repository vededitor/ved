// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

import sync.arc

pub struct Options {
pub mut:
	items []ConfigOption
}

struct WatchState {
mut:
	version u64
	closed  bool
}

struct WatchSender implements Drop {
mut:
	state SharedCell[WatchState]
}

@[markused]
fn (mut sender WatchSender) drop() {
	mut guard := write_recover(&sender.state)
	mut state := unsafe { guard.get() }
	state.closed = true
	release_guard(guard)
	sender.state.drop()
}

pub struct WatchReceiver implements IClone, Drop {
mut:
	state    SharedCell[WatchState]
	observed u64
}

pub fn (receiver &WatchReceiver) clone() WatchReceiver {
	return WatchReceiver{ state: receiver.state.clone(), observed: receiver.observed }
}

pub fn (receiver &WatchReceiver) has_changed() bool {
	mut guard := read_recover(&receiver.state)
	defer { guard.drop() }
	return guard.get().version != receiver.observed
}

pub fn (receiver &WatchReceiver) is_closed() bool {
	mut guard := read_recover(&receiver.state)
	defer { guard.drop() }
	return guard.get().closed
}

pub fn (mut receiver WatchReceiver) mark_seen() {
	mut guard := read_recover(&receiver.state)
	defer { guard.drop() }
	receiver.observed = guard.get().version
}

@[markused]
pub fn (mut receiver WatchReceiver) drop() { receiver.state.drop() }

pub struct ConfigOptions implements IClone, Drop {
pub:
	options SharedCell[Options]
mut:
	sender   arc.Arc[WatchSender]
	receiver WatchReceiver
}

pub fn new_config_options(options SharedCell[Options]) ConfigOptions {
	state := shared_cell(WatchState{})
	return ConfigOptions{ options: options, sender: arc.new(WatchSender{ state: state.clone() }), receiver: WatchReceiver{ state: state } }
}

pub fn (config &ConfigOptions) clone() ConfigOptions {
	return ConfigOptions{ options: config.options.clone(), sender: config.sender.clone(), receiver: config.receiver.clone() }
}

pub fn (config &ConfigOptions) replace(options []ConfigOption) {
	mut guard := write_recover(&config.options)
	mut state := unsafe { guard.get() }
	state.items = options
	release_guard(guard)
	mut watch_guard := write_recover(&config.sender.get().state)
	mut watch := unsafe { watch_guard.get() }
	watch.version++
	release_guard(watch_guard)
}

@[markused]
pub fn (mut config ConfigOptions) drop() {
	config.options.drop()
	config.sender.drop()
	config.receiver.drop()
}

pub struct ReadOnlyConfigOptions {
pub:
	config ConfigOptions
	format DescriptionFormat
}

pub fn (options &ReadOnlyConfigOptions) description_format() DescriptionFormat {
	return options.format
}

pub fn (options &ReadOnlyConfigOptions) config_options() []ConfigOption {
	mut guard := read_recover(&options.config.options)
	defer { guard.drop() }
	return guard.get().items.clone()
}

pub fn (options &ReadOnlyConfigOptions) is_read_only() bool { return true }

pub struct ReadyConfigTask {
	error AcpError
}

pub fn (options &ReadOnlyConfigOptions) set_config_option(config_id string, value string) ReadyConfigTask {
	drop_owned(config_id)
	drop_owned(value)
	return ReadyConfigTask{ error: failure('Subagent configuration is read-only') }
}

pub fn (task &ReadyConfigTask) wait() ![]ConfigOption { return task.error.clone() }

pub fn (options &ReadOnlyConfigOptions) watch() ?WatchReceiver {
	return options.config.receiver.clone()
}
