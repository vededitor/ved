// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module useragentsmd

import modules.settings.settingsfile as settings
import sync.arc

__global (
	md_closed int
)

fn closed(_ u64) { md_closed++ }

struct Host {
mut:
	text string
	failure int
	reads int
	messages []string
}

fn (mut h Host) new_channel() (settings.SettingsSender, settings.SettingsReceiver) {
	return settings.SettingsSender{id: 1, close: closed}, settings.SettingsReceiver{id: 1, close: closed}
}

fn (mut h Host) canonicalize(_ &settings.FsIdentity, path &string) !string { return path.clone() }

fn (mut h Host) load(fs &settings.FsIdentity, path &string) !string {
	assert fs.id == 7 && *path == 'config/AGENTS.md'
	h.reads++
	if h.failure != 0 { return error_with_code('read failed', h.failure) }
	return h.text.clone()
}

fn (mut h Host) metadata_exists(_ &settings.FsIdentity, _ &string) !bool { return true }

fn (mut h Host) watch(_ &settings.FsIdentity, _ &string, latency int) settings.WatchStream {
	assert latency == 100
	return settings.WatchStream{id: 3, close: closed}
}

fn (mut h Host) next_events(_ u64) settings.EventPoll { return settings.EventPoll{kind: .batch} }
fn (mut h Host) send(_ u64, text string) ! { h.messages << text }
fn (mut h Host) detach(_ settings.WatchTask) { panic('detached watcher') }
fn (mut h Host) update_global_settings(_ arc.Arc[settings.FsIdentity], _ settings.SettingsUpdate) {}
fn (mut h Host) update_global_settings_with_completion(_ arc.Arc[settings.FsIdentity], _ settings.SettingsUpdate) settings.CompletionReceiver {
	return settings.CompletionReceiver{}
}

struct History {
mut:
	states []UserAgentsMdState
}

fn (mut history History) on_change(state &UserAgentsMdState) {
	history.states << UserAgentsMdState{kind: state.kind, text: state.text.clone()}
}

fn start(mut app App, mut h Host) Subscription {
	return init_user_agents_md(mut app, arc.new(settings.FsIdentity{id: 7}), 'config/AGENTS.md'.to_owned(), mut h)
}

fn step(mut app App, sub Subscription, mut h Host, mut history History) {
	running := app.poll(sub, mut h)
	assert running && h.messages.len == 1
	raw := h.messages.pop()
	app.receive(sub, &raw, mut h, mut history)
	assert app.slot[0].current.kind == history.states.last().kind
}

fn test_load_and_change() {
	mut app := App{}
	mut h := Host{text: '\u3000be concise\nnow\u00a0'}
	mut history := History{}
	assert app.global() == none
	sub := start(mut app, mut h)
	assert app.global()?.state().kind == .empty
	step(mut app, sub, mut h, mut history)
	assert app.global()?.content()? == 'be concise\nnow'
	assert app.global()?.error() == none
	snapshot := app.global()?
	h.text = 'second'
	step(mut app, sub, mut h, mut history)
	step(mut app, sub, mut h, mut history)
	assert history.states.len == 3 && history.states[0].text == 'be concise\nnow'
	assert app.global()?.content()? == 'second'
	assert snapshot.content()? == 'be concise\nnow'
	assert h.reads == 3
}

fn test_missing_whitespace_error_and_recovery() {
	mut app := App{}
	mut h := Host{failure: 2}
	mut history := History{}
	sub := start(mut app, mut h)
	step(mut app, sub, mut h, mut history)
	assert app.global()?.state().kind == .empty
	h.failure = 0
	h.text = ' \t\n\u2007'
	step(mut app, sub, mut h, mut history)
	assert app.global()?.content() == none && app.global()?.error() == none
	h.failure = 13
	step(mut app, sub, mut h, mut history)
	assert app.global()?.content() == none
	assert app.global()?.error()? == 'read failed'
	assert h.reads == 6
	h.failure = 0
	h.text = 'restored'
	step(mut app, sub, mut h, mut history)
	assert app.global()?.content()? == 'restored' && app.global()?.error() == none
	h.failure = 2
	step(mut app, sub, mut h, mut history)
	assert app.global()?.state().kind == .empty
}

fn test_replacement_and_removal_cancel_and_ignore_stale_events() {
	mut app := App{}
	mut h := Host{text: 'old'}
	mut history := History{}
	md_closed = 0
	old := start(mut app, mut h)
	step(mut app, old, mut h, mut history)
	fresh := start(mut app, mut h)
	assert md_closed == 3
	assert !app.poll(old, mut h)
	late := 'late'
	app.receive(old, &late, mut h, mut history)
	assert history.states.len == 1 && app.global()?.content() == none
	step(mut app, fresh, mut h, mut history)
	app.remove()
	assert md_closed == 6 && app.global() == none
	assert !app.poll(fresh, mut h)
}
