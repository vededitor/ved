// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent_settings/src/user_agents_md.rs.
module useragentsmd

import modules.settings.settingsfile as settings
import sync.arc

pub enum Kind {
	empty
	loaded
	error
}

pub struct UserAgentsMdState implements Owned {
pub:
	kind Kind
	text string
}

pub fn (s &UserAgentsMdState) content() ?string {
	if s.kind == .loaded { return s.text.clone() }
	return none
}

pub fn (s &UserAgentsMdState) error() ?string {
	if s.kind == .error { return s.text.clone() }
	return none
}

// Snapshots remain valid after the foreground replaces the watcher.
pub struct UserAgentsMd implements Owned {
	current UserAgentsMdState
}

struct Watcher implements Owned {
	fs       arc.Arc[settings.FsIdentity]
	path     string
	receiver settings.SettingsReceiver
mut:
	current UserAgentsMdState
	task    settings.WatchTask
}

pub fn (md &'a UserAgentsMd) state['a]() &'a UserAgentsMdState {
	return &md.current
}

pub fn (md &UserAgentsMd) content() ?string {
	return md.current.content()
}

pub fn (md &UserAgentsMd) error() ?string {
	return md.current.error()
}

// One slot per application. The generation distinguishes queued callbacks
// even when the underlying host recycles a channel ID.
pub struct App implements Owned {
mut:
	slot []Watcher
	generation u64
}

pub fn (app &App) global() ?UserAgentsMd {
	if app.slot.len == 0 { return none }
	s := &app.slot[0].current
	return UserAgentsMd{current: UserAgentsMdState{kind: s.kind, text: s.text.clone()}}
}

pub fn (mut app App) remove() {
	app.slot.clear()
}

fn spawn_watcher(fs arc.Arc[settings.FsIdentity], path string, mut host settings.Ui2SettingsHost) Watcher {
	receiver, mut task := settings.watch_config_file(fs.clone(), path.clone(), mut host)
	task.emit_empty_on_reload_error()
	return Watcher{fs: fs, path: path, receiver: receiver, task: task}
}

pub struct Subscription implements Copy {
pub:
	receiver_id u64
	generation u64
}

pub fn init_user_agents_md(mut app App, fs arc.Arc[settings.FsIdentity], path string, mut host settings.Ui2SettingsHost) Subscription {
	watcher := spawn_watcher(fs, path, mut host)
	app.remove()
	app.generation++
	app.slot << watcher
	return Subscription{receiver_id: app.slot[0].receiver.id, generation: app.generation}
}

// Called by the background scheduler. A false result stops further polling.
pub fn (mut app App) poll(subscription Subscription, mut host settings.Ui2SettingsHost) bool {
	if !app.active(subscription) { return false }
	return app.slot[0].task.poll(mut host)
}

fn (app &App) active(subscription Subscription) bool {
	return app.slot.len != 0 && app.generation == subscription.generation
		&& app.slot[0].receiver.id == subscription.receiver_id
}

// Fs adapters preserve the OS error code for a missing file (ENOENT).
fn probe_read_error(md &Watcher, mut host settings.Ui2SettingsHost) ?string {
	host.load(md.fs.get(), &md.path) or {
		if err.code() == 2 { return none }
		return err.msg().clone()
	}
	return none
}

pub interface Notifier {
mut:
	on_change(state &UserAgentsMdState)
}

// Dispatch each raw receiver message on the foreground after polling.
pub fn (mut app App) receive(subscription Subscription, raw &string, mut host settings.Ui2SettingsHost, mut notifier Notifier) {
	if !app.active(subscription) { return }
	trimmed := raw.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
	app.slot[0].current = if trimmed.len != 0 {
		UserAgentsMdState{kind: .loaded, text: trimmed.clone()}
	} else if message := probe_read_error(&app.slot[0], mut host) {
		UserAgentsMdState{kind: .error, text: message}
	} else {
		UserAgentsMdState{}
	}
	notifier.on_change(&app.slot[0].current)
}
