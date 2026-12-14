// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module keystrokeinput

import sync.arc

struct NoRelease implements Drop, NativeRelease {}
fn (mut r NoRelease) release(_ u64) {}
fn (mut r NoRelease) drop() {}

struct CounterRelease implements Drop, NativeRelease {
mut:
	count arc.Atomic[int]
}
fn (mut r CounterRelease) release(_ u64) { r.count.add(1) }
fn (mut r CounterRelease) drop() { r.count.drop() }

struct HandlerBox implements Drop {
mut:
	handlers []InputHandler
}
@[markused]
fn (mut box HandlerBox) drop() {
	for box.handlers.len > 0 { value := box.handlers.pop(); drop_owned(value) }
	unsafe { box.handlers.free() }
}
struct CallbackRelease implements Drop, NativeRelease {
mut:
	box arc.Arc[HandlerBox]
	count arc.Atomic[int]
}
fn (mut r CallbackRelease) release(_ u64) { r.count.add(1) }
fn (mut r CallbackRelease) drop() { r.box.drop(); r.count.drop() }

struct MockHost {
mut:
	component arc.Arc[NativeHandle] = native_handle(1, NoRelease{})
	next_id u64 = 10
	focused u64
	contains_focus bool
	modifiers Modifiers
	binding_present bool = true
	binding []KeybindingKeystroke = [from_keystroke(Keystroke{key: 'escape'}), from_keystroke(Keystroke{key: 'escape'}), from_keystroke(Keystroke{key: 'escape'})]
	emits int
	notifies int
	stops int
	missing_traces int
	mapper_flags []bool
	mapped_display_key ?string
	mapped_display_modifiers ?Modifiers
	callback_ids []u64
	callback_kinds []InputEventKind
	callback_weaks []arc.Weak[HandlerBox]
	timer_ids []u64
	delays []u64
	commands []InputCommand
	focus_releases arc.Atomic[int] = arc.new_atomic(0)
	callback_releases arc.Atomic[int] = arc.new_atomic(0)
	palette Palette = Palette{editor_background: Hsla{l: 0.1, a: 1}, text_accent: Hsla{h: 0.7, s: 0.6, l: 0.8, a: 1}, border: Hsla{l: 0.3, a: 1}, border_focused: Hsla{l: 0.8, a: 1}, border_variant: Hsla{l: 0.5, a: 1}, error: Hsla{h: 0.1, s: 1, l: 0.5, a: 1}, accent: Hsla{h: 0.7, s: 1, l: 0.5, a: 1}, muted: Hsla{l: 0.2, a: 1}, default_color: Hsla{l: 0.9, a: 1}}
}

fn (mut host MockHost) next() u64 { host.next_id++; return host.next_id }
fn (mut host MockHost) current_input() arc.Weak[NativeHandle] { return host.component.downgrade() }
fn (mut host MockHost) new_focus_handle() arc.Arc[NativeHandle] { return native_handle(host.next(), CounterRelease{count: host.focus_releases.clone()}) }
fn (mut host MockHost) register(handler InputHandler) arc.Arc[NativeHandle] {
	kind := handler.kind
	box := arc.new(HandlerBox{handlers: [handler]})
	id := host.next()
	host.callback_ids << id; host.callback_kinds << kind; host.callback_weaks << box.downgrade()
	return native_handle(id, CallbackRelease{box: box, count: host.callback_releases.clone()})
}
fn (mut host MockHost) subscribe_focus(_ u64, handler InputHandler) arc.Arc[NativeHandle] { return host.register(handler) }
fn (mut host MockHost) intercept_keystrokes(handler InputHandler) arc.Arc[NativeHandle] { return host.register(handler) }
fn (mut host MockHost) schedule_capture_timeout(milliseconds u64, handler InputHandler) arc.Arc[NativeHandle] {
	result := host.register(handler); host.delays << milliseconds; host.timer_ids << result.get().id
	return result
}
fn (mut host MockHost) dispatch_input(command InputCommand) { host.commands << command }
fn (mut host MockHost) stop_propagation() { host.stops++ }
fn (mut host MockHost) emit_changed() { host.emits++ }
fn (mut host MockHost) notify_input() { host.notifies++ }
fn (mut host MockHost) focus_handle(id u64) { host.focused = id; host.contains_focus = true }
fn (mut host MockHost) is_focused(id u64) bool { return host.focused == id }
fn (mut host MockHost) contains_focused(_ u64) bool { return host.contains_focus }
fn (mut host MockHost) window_modifiers() Modifiers { return host.modifiers }
fn (mut host MockHost) stop_recording_binding(context &KeyContext) StopBinding {
	assert context.identifiers == ['KeystrokeInput']
	return StopBinding{present: host.binding_present, keystrokes: clone_bindings(&host.binding)}
}
fn (mut host MockHost) should_match(typed &Keystroke, target &KeybindingKeystroke) bool {
	return typed.key == target.inner.key && typed.modifiers == target.inner.modifiers
}
fn (mut host MockHost) map_keystroke(key Keystroke, use_key_equivalents bool) KeybindingKeystroke {
	host.mapper_flags << use_key_equivalents
	mut mapped := from_keystroke(key)
	if name := host.mapped_display_key { mapped.display_key = name.clone() }
	if modifiers := host.mapped_display_modifiers { mapped.display_modifiers = modifiers }
	return mapped
}
fn (mut host MockHost) trace_missing_stop_binding() { host.missing_traces++ }
fn (mut host MockHost) theme_palette() Palette { return host.palette }
fn (mut host MockHost) color_opacity(color Hsla, opacity f32) Hsla { return Hsla{h: color.h, s: color.s, l: color.l, a: color.a * opacity} }
fn (mut host MockHost) color_blend(base Hsla, overlay Hsla) Hsla { return Hsla{h: base.h * (1 - overlay.a) + overlay.h * overlay.a, s: base.s * (1 - overlay.a) + overlay.s * overlay.a, l: base.l * (1 - overlay.a) + overlay.l * overlay.a, a: base.a} }
fn (mut host MockHost) fire(id u64, event InputEvent) bool {
	for index in 0 .. host.callback_ids.len {
		if host.callback_ids[index] != id { continue }
		mut box := host.callback_weaks[index].upgrade() or { return false }
		result := box.get().handlers[0].invoke(event, mut host)
		box.drop()
		return result
	}
	return false
}
fn (mut host MockHost) flush(mut input KeystrokeInput) {
	for host.commands.len > 0 {
		command := host.commands.pop_left()
		command.apply(mut input, mut host)
		drop_owned(command)
	}
}

fn fixture_binding(name string) KeybindingKeystroke { return from_keystroke(Keystroke{key: name}) }
fn send_key(mut input KeystrokeInput, key string, modifiers Modifiers, mut host MockHost) {
	stroke := Keystroke{key: key, modifiers: modifiers}
	input.handle_keystroke(&stroke, mut host)
}
fn keys(input &KeystrokeInput) []string {
	view := input.keystrokes()
	mut result := []string{}
	for index in 0 .. view.len() { result << view.get(index).key().clone() }
	return result
}
fn consume_input(input KeystrokeInput) { mut focus := input.focus_handle(); assert focus.get().id > 0; focus.drop() }

fn test_constructor_setters_placeholder_and_dummy_visibility() {
	mut host := MockHost{}
	mut input := new_input([fixture_binding('placeholder')], mut host)
	assert host.callback_kinds == [.focus_in, .focus_out]
	assert keys(&input) == ['placeholder']
	input.set_keystrokes([fixture_binding('a'), dummy(Modifiers{control: true})], mut host)
	assert host.emits == 1 && host.notifies == 1
	assert keys(&input) == ['a']
	input.set_search(true)
	assert keys(&input) == ['a', '']
	input.clear_keystrokes(mut host)
	assert keys(&input) == ['placeholder']
	mut outer := input.focus_handle()
	assert outer.get().id == input.outer_focus.get().id
	outer.drop()
}

fn test_views_keep_original_storage_after_owner_move_and_conditional_mutation() {
	mut host := MockHost{}
	mut input := new_input(none, mut host)
	input.set_keystrokes([fixture_binding('original')], mut host)
	mut view := input.keystrokes(); weak := view.downgrade()
	bytes := uint(view.get(0).key().str)
	input.set_keystrokes([fixture_binding('replacement')], mut host)
	assert *view.get(0).key() == 'original'
	assert uint(view.get(0).key().str) == bytes
	mut later := input.keystrokes(); later_weak := later.downgrade()
	consume_input(input)
	assert *later.get(0).key() == 'replacement'
	mut retained := weak.upgrade() or { panic('original view expired') }; retained.drop()
	view.drop(); assert weak.upgrade() == none
	later.drop()
	assert later_weak.upgrade() == none
}

fn test_modifier_release_subsets_do_not_emit_and_normal_mode_replaces_or_removes_dummy() {
	mut host := MockHost{}
	mut input := new_input(none, mut host)
	input.start_recording(mut host)
	before := host.emits
	input.on_modifiers_changed(Modifiers{control: true}, mut host)
	assert host.emits == before + 1 && keys(&input).len == 0
	assert input.strokes.get().values.len == 1 && input.strokes.get().values[0].modifiers().control
	input.on_modifiers_changed(Modifiers{control: true, shift: true}, mut host)
	assert input.strokes.get().values.len == 1 && input.strokes.get().values[0].modifiers().shift
	input.on_modifiers_changed(Modifiers{}, mut host)
	assert input.strokes.get().values.len == 0
	input.previous_modifiers = Modifiers{control: true, shift: true}
	count := host.emits
	input.on_modifiers_changed(Modifiers{control: true}, mut host)
	assert host.emits == count && input.previous_modifiers == Modifiers{control: true}
	input.on_modifiers_changed(Modifiers{}, mut host)
	assert host.emits == count && !input.previous_modifiers.modified()
}

fn test_search_mode_accumulates_modifier_chords_and_separates_released_sequences() {
	mut host := MockHost{}
	mut input := new_input(none, mut host); input.set_search(true)
	input.start_recording(mut host)
	input.on_modifiers_changed(Modifiers{control: true}, mut host)
	input.on_modifiers_changed(Modifiers{shift: true}, mut host)
	assert keys(&input) == ['']
	assert input.strokes.get().values[0].modifiers() == Modifiers{control: true, shift: true}
	input.on_modifiers_changed(Modifiers{}, mut host)
	input.on_modifiers_changed(Modifiers{alt: true}, mut host)
	assert keys(&input) == ['', '']
	assert input.strokes.get().values[1].modifiers() == Modifiers{alt: true}
}

fn test_keyboard_mapping_and_real_window_modifiers_are_kept_distinct() {
	mut host := MockHost{modifiers: Modifiers{control: true, shift: true}, mapped_display_key: '4', mapped_display_modifiers: Modifiers{control: true, shift: true}}
	mut input := new_input(none, mut host); input.start_recording(mut host)
	send_key(mut input, '$', Modifiers{control: true}, mut host)
	assert host.mapper_flags == [false]
	assert keys(&input) == ['4']
	assert input.strokes.get().values.len == 2
	assert input.strokes.get().values[0].inner.key == '$'
	assert input.strokes.get().values[0].inner.modifiers == Modifiers{control: true}
	assert input.strokes.get().values[1].modifiers() == Modifiers{control: true, shift: true}
	input.set_search(true)
	send_key(mut input, 'x', Modifiers{control: true}, mut host)
	assert input.previous_modifiers == host.modifiers
	assert input.strokes.get().values.len == 2
}

fn test_keystroke_limit_clears_overflow_and_modifier_dummy_counts_toward_limit() {
	mut host := MockHost{}
	mut input := new_input(none, mut host); input.start_recording(mut host)
	for value in ['a', 'b', 'c'] { send_key(mut input, value, Modifiers{}, mut host) }
	assert keys(&input) == ['a', 'b', 'c']
	send_key(mut input, 'd', Modifiers{}, mut host)
	assert keys(&input).len == 0
	input.set_search(true)
	input.set_keystrokes([fixture_binding('a'), fixture_binding('b'), dummy(Modifiers{control: true})], mut host)
	input.on_modifiers_changed(Modifiers{alt: true}, mut host)
	assert keys(&input).len == 0
}

fn test_close_sequence_trims_only_captured_suffix_and_replaces_owned_timeout() {
	mut host := MockHost{}
	mut input := new_input(none, mut host); input.start_recording(mut host)
	send_key(mut input, 'a', Modifiers{}, mut host)
	send_key(mut input, 'escape', Modifiers{}, mut host)
	assert keys(&input) == ['a', 'escape'] && input.close_start == ?int(1)
	assert host.delays == [u64(300)]
	first := host.timer_ids[0]
	send_key(mut input, 'escape', Modifiers{}, mut host)
	assert keys(&input) == ['a', 'escape', 'escape'] && host.delays == [u64(300), 300]
	assert !host.fire(first, InputEvent{}) && host.callback_releases.load() == 1
	send_key(mut input, 'escape', Modifiers{}, mut host)
	assert !input.is_recording(mut host)
	assert keys(&input) == ['a'] && input.close_start == none && input.close_sets.len == 0
	assert input.clear_close_timer.len == 0 && host.callback_releases.load() == 2
	assert host.focused == input.outer_focus.get().id
}

fn test_partial_close_at_capacity_does_not_clear_existing_input() {
	mut host := MockHost{}
	mut input := new_input(none, mut host); input.start_recording(mut host)
	input.set_keystrokes([fixture_binding('a'), fixture_binding('b'), fixture_binding('c')], mut host)
	for _ in 0 .. 3 { send_key(mut input, 'escape', Modifiers{}, mut host) }
	assert keys(&input) == ['a', 'b', 'c'] && !input.is_recording(mut host)
}

fn test_timeout_ends_capture_without_removing_the_typed_close_prefix() {
	mut host := MockHost{}
	mut input := new_input(none, mut host); input.start_recording(mut host)
	send_key(mut input, 'a', Modifiers{}, mut host)
	send_key(mut input, 'escape', Modifiers{}, mut host)
	assert host.fire(host.timer_ids[0], InputEvent{}) && host.component.strong_count() == 2
	host.flush(mut input)
	assert host.component.strong_count() == 1
	assert input.close_start == none && input.clear_close_timer.len == 0 && input.close_sets.len == 0
	assert keys(&input) == ['a', 'escape'] && input.is_recording(mut host)
	send_key(mut input, 'escape', Modifiers{}, mut host)
	assert input.close_start == ?int(2) && keys(&input) == ['a', 'escape', 'escape']
}

fn test_close_sequence_mismatch_changed_binding_empty_and_missing_binding_reset_capture() {
	mut host := MockHost{}
	mut input := new_input(none, mut host); input.start_recording(mut host)
	send_key(mut input, 'escape', Modifiers{}, mut host)
	send_key(mut input, 'x', Modifiers{}, mut host)
	assert keys(&input) == ['escape', 'x'] && input.close_start == none
	input.clear_keystrokes(mut host)
	send_key(mut input, 'escape', Modifiers{}, mut host)
	host.binding = [fixture_binding('q'), fixture_binding('q')]
	send_key(mut input, 'q', Modifiers{}, mut host)
	assert keys(&input) == ['escape', 'q'] && input.close_start == none
	host.binding_present = false
	send_key(mut input, 'z', Modifiers{}, mut host)
	assert host.missing_traces == 1
	host.binding_present = true; host.binding = []KeybindingKeystroke{}
	input.clear_keystrokes(mut host)
	send_key(mut input, 'a', Modifiers{}, mut host)
	assert host.missing_traces == 1 && keys(&input) == ['a']
}

fn test_single_close_binding_and_shortened_binding_preserve_source_partial_behavior() {
	mut host := MockHost{binding: [fixture_binding('escape')]}
	mut input := new_input(none, mut host); input.start_recording(mut host)
	send_key(mut input, 'escape', Modifiers{}, mut host)
	assert input.is_recording(mut host) && input.close_start == ?int(0)
	send_key(mut input, 'escape', Modifiers{}, mut host)
	assert input.is_recording(mut host) && input.close_start == none && keys(&input) == ['escape', 'escape']
	input.clear_keystrokes(mut host)
	host.binding = [fixture_binding('escape'), fixture_binding('escape'), fixture_binding('escape')]
	send_key(mut input, 'escape', Modifiers{}, mut host)
	send_key(mut input, 'escape', Modifiers{}, mut host)
	host.binding = [fixture_binding('escape')]
	send_key(mut input, 'escape', Modifiers{}, mut host)
	assert input.close_start == none && input.is_recording(mut host)
}

fn test_focus_interceptor_is_owned_idempotent_and_released_on_focus_out() {
	mut host := MockHost{}
	mut input := new_input(none, mut host)
	input.on_inner_focus_in(mut host); input.on_inner_focus_in(mut host)
	assert host.callback_kinds == [.focus_in, .focus_out, .keystroke]
	interceptor := input.intercept[0].get().id
	assert host.fire(interceptor, InputEvent{keystrokes: [Keystroke{key: 'a'}]})
	host.flush(mut input)
	assert keys(&input) == ['a']
	input.on_inner_focus_out(mut host)
	assert input.intercept.len == 0 && host.callback_releases.load() == 1
	assert !host.fire(interceptor, InputEvent{})
	count := host.notifies; input.stop_recording(mut host); assert host.notifies == count
}

fn test_weak_timer_and_focus_callbacks_cancel_without_retaining_the_input_entity() {
	mut host := MockHost{}
	mut input := new_input(none, mut host)
	input.start_recording(mut host)
	send_key(mut input, 'escape', Modifiers{}, mut host)
	weak := host.component.downgrade()
	assert host.component.strong_count() == 1
	host.component.drop()
	assert weak.upgrade() == none
	assert !host.fire(host.timer_ids[0], InputEvent{})
	input.drop()
	assert host.focus_releases.load() == 2
	assert host.callback_releases.load() == 3
	for callback in host.callback_weaks { assert callback.upgrade() == none }
}

fn test_retained_view_protects_original_bytes_during_an_unsupported_overlapping_mutation() {
	mut host := MockHost{}
	mut input := new_input(none, mut host)
	input.set_keystrokes([fixture_binding('first')], mut host)
	mut view := input.keystrokes()
	weak := view.downgrade()
	bytes := uint(view.get(0).key().str)
	send_key(mut input, 'second', Modifiers{}, mut host)
	assert keys(&input) == ['first', 'second']
	assert view.len() == 1 && *view.get(0).key() == 'first'
	assert uint(view.get(0).key().str) == bytes
	view.drop()
	assert weak.upgrade() == none
}

fn style_color(node &RenderNode, kind StyleKind) ?Hsla {
	for item in node.styles { if item.kind == kind { return item.color } }
	return none
}

fn test_idle_render_preserves_placeholder_layout_focus_and_owned_action_listeners() {
	mut host := MockHost{}
	mut input := new_input([fixture_binding('placeholder')], mut host)
	mut rendered := input.render(mut host)
	root := rendered.get()
	assert root.id == 'keystroke-input' && root.context_identifiers == ['KeystrokeInput']
	assert root.listeners.len == 2 && root.listeners[0].handler.kind == .start_recording
	assert root.listeners[1].handler.kind == .clear_keystrokes
	assert root.children.len == 3 && root.children[0].children.len == 0
	assert root.children[0].styles[0].value == 64 && root.children[2].styles[0].value == 64
	assert style_color(root, .background) == ?Hsla(host.palette.editor_background)
	assert style_color(root, .border_color) == ?Hsla(host.palette.border_variant)
	inner := &root.children[1]
	assert inner.id == 'keystroke-input-inner' && inner.listeners[0].route == .modifiers
	assert style_color(inner, .focused_border_color) == ?Hsla(host.palette.border_focused)
	leaf := &inner.children[0].children[0]
	assert *leaf.keybindings[0].key() == 'placeholder'
	assert leaf.keybinding_size_rems == 0.875 && !leaf.keybinding_vim_mode
	assert leaf.keybinding_color == host.palette.default_color
	button := &root.children[2].children[0]
	assert button.icon == 'PlayFilled' && button.tooltip.title == 'Start Recording'
	assert style_color(button, .icon_color) == ?Hsla(host.palette.muted)
	assert button.listeners[0].handler.invoke(InputEvent{}, mut host)
	host.flush(mut input)
	assert input.is_recording(mut host)
	rendered.drop()
}

fn test_search_render_pulse_stop_clear_and_placeholder_hiding() {
	mut host := MockHost{}
	mut input := new_input([fixture_binding('placeholder')], mut host)
	input.set_search(true)
	input.start_recording(mut host)
	mut rendered := input.render(mut host)
	root := rendered.get()
	indicator := &root.children[0].children[0]
	icon := &indicator.children[0]
	assert icon.id == 'recording-pulse' && icon.icon == 'Circle'
	assert style_color(icon, .icon_color) == ?Hsla(host.palette.error)
	pulse := &icon.pulses[0]
	assert pulse.duration_ms == 2000 && pulse.repeat
	assert pulse.minimum_opacity == 0.4 && pulse.maximum_opacity == 0.8
	assert pulse.base == host.palette.accent
	assert pulse.color_at(0, mut host).a == 0.6
	assert pulse.color_at(0.25, mut host).a == 0.8
	assert pulse.color_at(0.75, mut host).a == 0.4
	assert indicator.children[1].text == 'SEARCH'
	assert root.children[1].children.len == 0
	assert style_color(&root.children[1], .focused_border_color) == none
	buttons := &root.children[2].children
	assert buttons.len == 2 && (*buttons)[0].tooltip.title == 'Stop Searching'
	assert (*buttons)[1].tooltip.metadata == 'Hit it three times to execute'
	assert style_color(&(*buttons)[1], .icon_color) == none
	assert (*buttons)[0].listeners[0].handler.invoke(InputEvent{}, mut host)
	host.flush(mut input)
	assert !input.is_recording(mut host)
	rendered.drop()
	mut later := input.render(mut host)
	assert later.get().children[2].children[0].icon == 'MagnifyingGlass'
	assert later.get().children[2].children[0].tooltip.title == 'Start Searching'
	later.drop()
}

fn test_actions_slot_moves_once_and_render_tree_releases_native_owners_exactly_once() {
	mut host := MockHost{}
	action_releases := arc.new_atomic(0)
	first := native_handle(99, CounterRelease{count: action_releases.clone()})
	second := native_handle(100, CounterRelease{count: action_releases.clone()})
	weak := second.downgrade()
	input := new_input(none, mut host)
	with_first := input.actions_slot(first)
	mut with_second := with_first.actions_slot(second)
	assert action_releases.load() == 1
	mut rendered := with_second.render(mut host)
	assert with_second.actions.len == 0
	assert rendered.get().children[2].children[1].native_elements[0].get().id == 100
	with_second.drop()
	assert action_releases.load() == 1 && host.focus_releases.load() == 0
	rendered.drop()
	assert action_releases.load() == 2 && weak.upgrade() == none
	assert host.focus_releases.load() == 2 && host.callback_releases.load() == 2
}
