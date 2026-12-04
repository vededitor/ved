// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/keymap_editor/src/ui_components/keystroke_input.rs.
module keystrokeinput

import sync.arc

pub const key_context_value = 'KeystrokeInput'
pub const close_capture_timeout_ms = u64(300)
pub const keystroke_count_max = 3

pub enum CloseKeystrokeResult { partial close no_match }
pub fn (left CloseKeystrokeResult) eq(right CloseKeystrokeResult) bool { return left == right }

// Shared storage protects escaped aggregate loans on current V. A legal Rust
// mutation has no live immutable view and therefore takes the unique path;
// only a mutation accepted through a missing V loan forks the stored values.
pub struct StrokeStore implements Drop {
mut:
	values []KeybindingKeystroke
	dropped bool
}
@[markused]
fn (mut store StrokeStore) drop() {
	if store.dropped { return }; store.dropped = true
	release_bindings(mut store.values)
	unsafe { store.values.free() }
}
fn clone_bindings(values &[]KeybindingKeystroke) []KeybindingKeystroke {
	mut result := []KeybindingKeystroke{cap: values.len}
	for index in 0 .. values.len { result << (*values)[index].clone() }
	return result
}

@[noinit]
pub struct StrokeView['a] implements Drop {
	origin &'a KeystrokeInput
	end int
mut:
	storage arc.Arc[StrokeStore]
}
fn input_reference['a](input &'a KeystrokeInput) &'a KeystrokeInput { return input }
pub fn (view &StrokeView['a]) len['a]() int { return view.end }
pub fn (view &StrokeView['a]) get['a](index int) &KeybindingKeystroke {
	assert index >= 0 && index < view.end
	return &view.storage.get().values[index]
}
pub fn (view &StrokeView['a]) downgrade['a]() arc.Weak[StrokeStore] { return view.storage.downgrade() }
@[markused]
fn (mut view StrokeView['a]) drop['a]() { view.storage.drop() }

pub struct KeystrokeInput implements Drop {
mut:
	strokes arc.Arc[StrokeStore]
	placeholders []arc.Arc[StrokeStore]
	outer_focus arc.Arc[NativeHandle]
	inner_focus arc.Arc[NativeHandle]
	target arc.Weak[NativeHandle]
	intercept []arc.Arc[NativeHandle]
	focus_subscriptions []arc.Arc[NativeHandle]
	search bool
	// The sequence of close keystrokes being typed.
	close_sets [][]Keystroke
	close_start ?int
	previous_modifiers Modifiers
	// Timeout lets input end with a prefix of the stop-recording binding.
	clear_close_timer []arc.Arc[NativeHandle]
	actions []arc.Arc[NativeHandle]
	dropped bool
}

pub fn new_input(placeholder_keystrokes ?[]KeybindingKeystroke, mut host Host) KeystrokeInput {
	outer := host.new_focus_handle()
	inner := host.new_focus_handle()
	target := host.current_input()
	subscriptions := [host.subscribe_focus(inner.get().id, InputHandler{kind: .focus_in, target: target.clone()}), host.subscribe_focus(inner.get().id, InputHandler{kind: .focus_out, target: target.clone()})]
	mut placeholders := []arc.Arc[StrokeStore]{}
	if values := placeholder_keystrokes { placeholders << arc.new(StrokeStore{values: values}) }
	return KeystrokeInput{strokes: arc.new(StrokeStore{}), placeholders: placeholders, outer_focus: outer, inner_focus: inner, target: target, focus_subscriptions: subscriptions}
}

fn (mut input KeystrokeInput) unique_strokes() {
	if input.strokes.strong_count() == 1 { return }
	values := clone_bindings(&input.strokes.get().values)
	input.strokes = arc.new(StrokeStore{values: values})
}

pub fn (mut input KeystrokeInput) set_keystrokes(values []KeybindingKeystroke, mut host Host) {
	input.strokes = arc.new(StrokeStore{values: values})
	input.keystrokes_changed(mut host)
}
pub fn (mut input KeystrokeInput) set_search(search bool) { input.search = search }

pub fn (input &'a KeystrokeInput) keystrokes['a]() StrokeView['a] {
	if input.placeholders.len > 0 && input.strokes.get().values.len == 0 {
		return StrokeView['a]{origin: input_reference(input), storage: input.placeholders[0].clone(), end: input.placeholders[0].get().values.len}
	}
	mut end := input.strokes.get().values.len
	if !input.search && end > 0 && input.strokes.get().values[end - 1].key().len == 0 { end-- }
	return StrokeView['a]{origin: input_reference(input), storage: input.strokes.clone(), end: end}
}

fn dummy(modifiers Modifiers) KeybindingKeystroke { return from_keystroke(Keystroke{modifiers: modifiers, key: ''.to_owned()}) }
fn (input &KeystrokeInput) keystrokes_changed(mut host Host) { host.emit_changed(); host.notify_input() }
pub fn key_context() KeyContext { return KeyContext{identifiers: [key_context_value]} }
fn determine_stop_recording_binding(mut host Host) StopBinding { context := key_context(); return host.stop_recording_binding(&context) }

fn close_prefix_length(captured &[]Keystroke, binding &[]KeybindingKeystroke, mut host Host) int {
	mut index := 0
	for index < captured.len && index < binding.len {
		position := index
		if !host.should_match(&(*captured)[position], &(*binding)[position]) { break }
		index++
	}
	return index
}

fn (mut input KeystrokeInput) upsert_close_keystrokes_start(start int, mut host Host) {
	if input.close_start != none { return }
	input.close_start = start
	input.update_clear_close_keystrokes_timer(mut host)
}
fn (mut input KeystrokeInput) update_clear_close_keystrokes_timer(mut host Host) {
	// Evaluate the replacement before destroying the previous task.
	timer := host.schedule_capture_timeout(close_capture_timeout_ms, InputHandler{kind: .capture_timeout, target: input.target.clone()})
	release_handles(mut input.clear_close_timer)
	input.clear_close_timer << timer
}

// Interrupt capture without removing any close keystrokes from the input.
pub fn (mut input KeystrokeInput) end_close_keystrokes_capture() ?int {
	for input.close_sets.len > 0 { mut values := input.close_sets.pop(); release_keystrokes(mut values) }
	release_handles(mut input.clear_close_timer)
	start := input.close_start; input.close_start = none
	return start
}

fn (mut input KeystrokeInput) handle_possible_close_keystroke(key &Keystroke, mut host Host) CloseKeystrokeResult {
	mut binding := determine_stop_recording_binding(mut host)
	defer { binding.drop() }
	if !binding.present { host.trace_missing_stop_binding(); input.end_close_keystrokes_capture(); return .no_match }
	if input.close_sets.len > 0 {
		mut captured := input.close_sets.pop()
		index := close_prefix_length(&captured, &binding.keystrokes, mut host)
		if index == captured.len {
			if index >= binding.keystrokes.len { input.end_close_keystrokes_capture(); return .no_match }
			if host.should_match(key, &binding.keystrokes[index]) {
				captured << key.clone()
				if captured.len == binding.keystrokes.len { return .close }
				input.close_sets << captured
				input.update_clear_close_keystrokes_timer(mut host)
				return .partial
			}
			input.end_close_keystrokes_capture(); return .no_match
		}
	} else if binding.keystrokes.len > 0 && host.should_match(key, &binding.keystrokes[0]) {
		input.close_sets << [key.clone()]
		return .partial
	}
	input.end_close_keystrokes_capture()
	return .no_match
}

pub fn (mut input KeystrokeInput) on_modifiers_changed(modifiers Modifiers, mut host Host) {
	host.stop_propagation()
	length := input.strokes.get().values.len
	if input.previous_modifiers.modified() && modifiers.is_subset_of(input.previous_modifiers) {
		input.previous_modifiers = input.previous_modifiers.intersection(modifiers)
		return
	}
	input.keystrokes_changed(mut host)
	input.unique_strokes()
	mut table := unsafe { input.strokes.get() }
	if table.values.len > 0 && table.values[table.values.len - 1].key().len == 0 && length <= keystroke_count_max {
		if !input.search && !modifiers.modified() { value := table.values.pop(); drop_owned(value); return }
		if input.search {
			if input.previous_modifiers.modified() {
				combined := table.values[table.values.len - 1].modifiers().union(modifiers)
				table.values[table.values.len - 1].set_modifiers(combined)
			} else { table.values << dummy(modifiers) }
			input.previous_modifiers = input.previous_modifiers.union(modifiers)
		} else { table.values[table.values.len - 1].set_modifiers(modifiers); return }
	} else if length < keystroke_count_max {
		table.values << dummy(modifiers)
		if input.search { input.previous_modifiers = input.previous_modifiers.union(modifiers) }
	}
	if length >= keystroke_count_max { input.clear_keystrokes(mut host) }
}

pub fn (mut input KeystrokeInput) handle_keystroke(key &Keystroke, mut host Host) {
	host.stop_propagation()
	close_result := input.handle_possible_close_keystroke(key, mut host)
	if close_result.eq(.close) { input.stop_recording(mut host); return }
	mapped := host.map_keystroke(key.clone(), false)
	input.unique_strokes()
	mut table := unsafe { input.strokes.get() }
	if table.values.len > 0 && table.values[table.values.len - 1].key().len == 0 && (!input.search || input.previous_modifiers.modified()) {
		value := table.values.pop(); drop_owned(value)
	}
	if close_result.eq(.partial) {
		input.upsert_close_keystrokes_start(table.values.len, mut host)
		if table.values.len >= keystroke_count_max { return }
	}
	if table.values.len >= keystroke_count_max { input.clear_keystrokes(mut host); return }
	table.values << mapped
	input.keystrokes_changed(mut host)
	// Window modifiers include Shift even when a produced character such as
	// ctrl-$ reports only Ctrl in the keystroke's native modifier information.
	real_modifiers := host.window_modifiers()
	if input.search { input.previous_modifiers = real_modifiers; return }
	if table.values.len < keystroke_count_max && real_modifiers.modified() { table.values << dummy(real_modifiers) }
}

pub fn (mut input KeystrokeInput) on_inner_focus_in(mut host Host) {
	if input.intercept.len == 0 { input.intercept << host.intercept_keystrokes(InputHandler{kind: .keystroke, target: input.target.clone()}) }
}
pub fn (mut input KeystrokeInput) on_inner_focus_out(mut host Host) { release_handles(mut input.intercept); host.notify_input() }
pub fn (mut input KeystrokeInput) start_recording(mut host Host) {
	host.focus_handle(input.inner_focus.get().id)
	input.clear_keystrokes(mut host)
	input.previous_modifiers = host.window_modifiers()
	host.stop_propagation()
}
pub fn (mut input KeystrokeInput) stop_recording(mut host Host) {
	if !input.is_recording(mut host) { return }
	host.focus_handle(input.outer_focus.get().id)
	start := input.close_start; input.close_start = none
	if index := start {
		if index < input.strokes.get().values.len {
			input.unique_strokes(); mut table := unsafe { input.strokes.get() }
			for table.values.len > index { value := table.values.pop(); drop_owned(value) }
			input.keystrokes_changed(mut host)
		}
	}
	input.end_close_keystrokes_capture()
	host.notify_input()
}
pub fn (mut input KeystrokeInput) clear_keystrokes(mut host Host) {
	input.unique_strokes(); mut table := unsafe { input.strokes.get() }; release_bindings(mut table.values)
	input.keystrokes_changed(mut host)
	input.end_close_keystrokes_capture()
}
pub fn (input &KeystrokeInput) is_recording(mut host Host) bool {
	// Native focus, which also installs the interceptor, is the authoritative
	// recording state; a separate production boolean could become out of sync.
	return host.is_focused(input.inner_focus.get().id)
}
pub fn (input KeystrokeInput) actions_slot(action arc.Arc[NativeHandle]) KeystrokeInput {
	mut owner := input
	release_handles(mut owner.actions); owner.actions << action
	return owner
}
pub fn (input &KeystrokeInput) focus_handle() arc.Arc[NativeHandle] { return input.outer_focus.clone() }

@[markused]
fn (mut input KeystrokeInput) drop() {
	if input.dropped { return }; input.dropped = true
	input.end_close_keystrokes_capture(); release_handles(mut input.intercept); release_handles(mut input.focus_subscriptions); release_handles(mut input.actions)
	for input.placeholders.len > 0 { value := input.placeholders.pop(); drop_owned(value) }
	input.strokes.drop(); input.outer_focus.drop(); input.inner_focus.drop(); input.target.drop()
	unsafe { input.placeholders.free(); input.intercept.free(); input.focus_subscriptions.free(); input.close_sets.free(); input.clear_close_timer.free(); input.actions.free() }
}
