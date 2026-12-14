module whichkey

import sync.arc

struct TestMapper { calls arc.Atomic[int] }
fn (mapper &TestMapper) map_key_equivalent(keystroke Keystroke, use_equivalents bool) KeybindingKeystroke {
	assert !use_equivalents
	mapper.calls.add(1)
	return KeybindingKeystroke{inner: keystroke, display_key: '2', display_modifiers: 'Control-Shift'}
}
struct TestWindow { bindings []KeyBinding }
fn (window &TestWindow) possible_bindings_for_input(_ &[]Keystroke) []KeyBinding {
	mut result := []KeyBinding{}
	for binding in window.bindings {
		mut strokes := []KeybindingKeystroke{}
		for stroke in binding.keystrokes { strokes << stroke.clone() }
		mut task := ?string(none)
		if name := binding.action.spawn_task_name { task = name.clone() }
		result << KeyBinding{keystrokes: strokes, action: Action{name: binding.action.name.clone(), spawn_task_name: task}}
	}
	return result
}
fn (_ &TestWindow) humanize_action_name(name &string) string { return 'humanized:${*name}' }
fn key(token string) KeybindingKeystroke { return KeybindingKeystroke{inner: constant_keystroke(&token)} }

fn test_pending_keys_use_mapper_and_task_labels_are_preserved() {
	mapper := TestMapper{calls: arc.new_atomic(0)}
	keys := [Keystroke{key: '@', control: true}]
	result := map_pending_keystrokes(&keys, &mapper)
	assert mapper.calls.load() == 1
	assert result[0].inner == keys[0]
	assert result[0].display_key == '2'
	window := TestWindow{}
	assert binding_label(&Action{name: 'zed::Spawn', spawn_task_name: 'lazygit'}, &window) == 'lazygit'
	assert binding_label(&Action{name: 'editor::MoveDown'}, &window) == 'humanized:editor::MoveDown'
}

fn test_only_which_key_filters_prefixes_and_retains_shadowed_candidates() {
	window := TestWindow{bindings: [
		KeyBinding{keystrokes: [key('g'), key('j')], action: Action{name: 'first'}},
		KeyBinding{keystrokes: [key('g'), key('x'), key('z')], action: Action{name: 'long'}},
		KeyBinding{keystrokes: [key('g'), key('x')], action: Action{name: 'short'}},
		KeyBinding{keystrokes: [key('g')], action: Action{name: 'complete'}},
	]}
	pending := [Keystroke{key: 'g'}]
	all := bindings_for_pending_input(&window, &pending)
	which := bindings_for_which_key(&window, &pending)
	assert all.len == 3
	assert which.len == 2
	assert which[0].remaining_keystrokes.len == 2
	assert *which[0].action_name.get() == 'humanized:long'
	assert filtered_keystrokes().len == 19
}

struct TestUi2Host {
mut:
	registered bool
	observing bool
	pending bool
	enabled bool = true
	popup ?u64
	scheduled []u64
	created int
	dismiss_subscriptions int
}
fn (mut host TestUi2Host) register_settings() { host.registered = true }
fn (mut host TestUi2Host) observe_new_workspaces() { host.observing = true }
fn (_ &TestUi2Host) observe_pending_input(_ u64) {}
fn (host &TestUi2Host) settings() Settings { return Settings{enabled: host.enabled, delay_ms: 42} }
fn (host &TestUi2Host) has_pending_input(_ u64) bool { return host.pending }
fn (mut host TestUi2Host) set_pending_popup(_ u64, popup ?u64) { host.popup = popup }
fn (host &TestUi2Host) pending_popup(_ u64) ?u64 { return host.popup }
fn (mut host TestUi2Host) schedule_timer(_ u64, generation u64, delay u64) TimerTask {
	assert delay == 42
	host.scheduled << generation
	return timer_task(generation, empty_cancel)
}
fn (mut host TestUi2Host) new_which_key_modal(_ u64) !u64 { host.created++; return 7 }
fn (mut host TestUi2Host) subscribe_popup_dismissed(_ u64, _ u64) { host.dismiss_subscriptions++ }
fn (_ &TestUi2Host) log_error(_ &string) {}

fn test_popup_timer_replacement_dismissal_and_disabled_settings() {
	mut host := TestUi2Host{}
	mut runtime := init(mut host)
	assert host.registered && host.observing
	workspace := arc.new(WorkspaceIdentity{id: 1})
	runtime.workspace_created(&workspace, false, mut host)
	assert runtime.observers.len == 0
	runtime.workspace_created(&workspace, true, mut host)
	host.pending = true
	runtime.pending_input_changed(1, mut host)
	runtime.pending_input_changed(1, mut host)
	runtime.timer_fired(1, 1, mut host)
	assert host.created == 0
	runtime.timer_fired(1, 2, mut host)
	runtime.timer_fired(1, 2, mut host)
	assert host.created == 1 && host.dismiss_subscriptions == 1
	popup_dismissed(1, mut host)
	assert host.popup == none
	host.pending = false
	runtime.pending_input_changed(1, mut host)
	runtime.timer_fired(1, 2, mut host)
	assert host.created == 1
	host.pending = true
	host.enabled = false
	runtime.pending_input_changed(1, mut host)
	assert host.scheduled == [u64(1), 2]
}
