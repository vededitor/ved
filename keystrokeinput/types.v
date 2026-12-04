// SPDX-License-Identifier: GPL-3.0-or-later
// Typed GPUI leaf contracts for keymap_editor/ui_components/keystroke_input.rs.
module keystrokeinput

import sync.arc

pub interface NativeRelease {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releases []NativeRelease
	dropped bool
}

pub fn native_handle(id u64, release NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{id: id, releases: [release]})
}

@[markused]
fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }; handle.dropped = true
	for handle.releases.len > 0 { mut release := handle.releases.pop(); release.release(handle.id); drop_owned(release) }
	unsafe { handle.releases.free() }
}

pub struct Modifiers implements Copy {
pub:
	control bool
	alt bool
	shift bool
	platform bool
	function bool
}

pub fn (m Modifiers) modified() bool { return m.control || m.alt || m.shift || m.platform || m.function }
pub fn (m Modifiers) is_subset_of(other Modifiers) bool {
	return (!m.control || other.control) && (!m.alt || other.alt) && (!m.shift || other.shift) && (!m.platform || other.platform) && (!m.function || other.function)
}
pub fn (m Modifiers) intersection(other Modifiers) Modifiers {
	return Modifiers{control: m.control && other.control, alt: m.alt && other.alt, shift: m.shift && other.shift, platform: m.platform && other.platform, function: m.function && other.function}
}
pub fn (m Modifiers) union(other Modifiers) Modifiers {
	return Modifiers{control: m.control || other.control, alt: m.alt || other.alt, shift: m.shift || other.shift, platform: m.platform || other.platform, function: m.function || other.function}
}

pub struct Keystroke implements IClone {
pub mut:
	modifiers Modifiers
	key string
	key_char ?string
}
pub fn (key &Keystroke) clone() Keystroke {
	mut key_char := ?string(none)
	if value := key.key_char { key_char = value.clone() }
	return Keystroke{modifiers: key.modifiers, key: key.key.clone(), key_char: key_char}
}

// The platform mapper supplies both native and display forms. On Windows these
// may differ; on other platforms they are identical. set_modifiers updates both.
pub struct KeybindingKeystroke implements IClone {
pub mut:
	inner Keystroke
	display_modifiers Modifiers
	display_key string
}
pub fn from_keystroke(key Keystroke) KeybindingKeystroke {
	return KeybindingKeystroke{display_modifiers: key.modifiers, display_key: key.key.clone(), inner: key}
}
pub fn (key &KeybindingKeystroke) clone() KeybindingKeystroke {
	return KeybindingKeystroke{inner: key.inner.clone(), display_modifiers: key.display_modifiers, display_key: key.display_key.clone()}
}
pub fn (key &KeybindingKeystroke) key() &string { return &key.display_key }
pub fn (key &KeybindingKeystroke) modifiers() Modifiers { return key.display_modifiers }
pub fn (mut key KeybindingKeystroke) set_modifiers(modifiers Modifiers) {
	key.inner.modifiers = modifiers; key.display_modifiers = modifiers
}

pub struct StopBinding implements Drop {
pub:
	present bool
pub mut:
	keystrokes []KeybindingKeystroke
mut:
	dropped bool
}
@[markused]
fn (mut binding StopBinding) drop() {
	if binding.dropped { return }; binding.dropped = true
	release_bindings(mut binding.keystrokes)
	unsafe { binding.keystrokes.free() }
}

pub struct KeyContext {
pub:
	identifiers []string
}

pub enum InputEventKind { focus_in focus_out modifiers keystroke start_recording stop_recording clear_keystrokes capture_timeout }
pub struct InputEvent implements Drop {
pub:
	modifiers Modifiers
pub mut:
	keystrokes []Keystroke
mut:
	dropped bool
}
@[markused]
fn (mut event InputEvent) drop() {
	if event.dropped { return }; event.dropped = true
	release_keystrokes(mut event.keystrokes)
	unsafe { event.keystrokes.free() }
}

// Native subscriptions, timers and rendered listeners own this weak callback.
// The native dispatcher upgrades/borrows the entity only for one synchronous
// command; no mutable model borrow crosses an asynchronous timer wait.
pub struct InputHandler implements Drop {
pub:
	kind InputEventKind
pub mut:
	target arc.Weak[NativeHandle]
}
pub fn (handler &InputHandler) invoke(event InputEvent, mut host Host) bool {
	owner := handler.target.upgrade() or { return false }
	host.dispatch_input(InputCommand{owner: owner, kind: handler.kind, event: event})
	return true
}
@[markused]
fn (mut handler InputHandler) drop() { handler.target.drop() }

pub struct InputCommand implements Drop {
pub:
	kind InputEventKind
pub mut:
	owner arc.Arc[NativeHandle]
	event InputEvent
}
pub fn (command &InputCommand) apply(mut input KeystrokeInput, mut host Host) {
	match command.kind {
		.focus_in { input.on_inner_focus_in(mut host) }
		.focus_out { input.on_inner_focus_out(mut host) }
		.modifiers { input.on_modifiers_changed(command.event.modifiers, mut host) }
		.keystroke { if command.event.keystrokes.len > 0 { input.handle_keystroke(&command.event.keystrokes[0], mut host) } }
		.start_recording { input.start_recording(mut host) }
		.stop_recording { input.stop_recording(mut host) }
		.clear_keystrokes { input.clear_keystrokes(mut host) }
		.capture_timeout { input.end_close_keystrokes_capture() }
	}
}
@[markused]
fn (mut command InputCommand) drop() { command.event.drop(); command.owner.drop() }

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}
pub struct Palette implements Copy {
pub:
	editor_background Hsla
	text_accent Hsla
	border Hsla
	border_focused Hsla
	border_variant Hsla
	error Hsla
	accent Hsla
	muted Hsla
	default_color Hsla
}

pub interface Host {
mut:
	current_input() arc.Weak[NativeHandle]
	new_focus_handle() arc.Arc[NativeHandle]
	subscribe_focus(focus_id u64, handler InputHandler) arc.Arc[NativeHandle]
	intercept_keystrokes(handler InputHandler) arc.Arc[NativeHandle]
	schedule_capture_timeout(milliseconds u64, handler InputHandler) arc.Arc[NativeHandle]
	dispatch_input(command InputCommand)
	stop_propagation()
	emit_changed()
	notify_input()
	focus_handle(focus_id u64)
	is_focused(focus_id u64) bool
	contains_focused(focus_id u64) bool
	window_modifiers() Modifiers
	stop_recording_binding(context &KeyContext) StopBinding
	should_match(typed &Keystroke, target &KeybindingKeystroke) bool
	map_keystroke(keystroke Keystroke, use_key_equivalents bool) KeybindingKeystroke
	trace_missing_stop_binding()
	theme_palette() Palette
	color_opacity(color Hsla, opacity f32) Hsla
	color_blend(base Hsla, overlay Hsla) Hsla
}

fn release_handles(mut values []arc.Arc[NativeHandle]) { for values.len > 0 { value := values.pop(); drop_owned(value) } }
fn release_bindings(mut values []KeybindingKeystroke) { for values.len > 0 { value := values.pop(); drop_owned(value) } }
fn release_keystrokes(mut values []Keystroke) { for values.len > 0 { value := values.pop(); drop_owned(value) } }

