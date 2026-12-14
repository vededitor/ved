// SPDX-License-Identifier: GPL-3.0-or-later
// Complete owned GPUI element description for the translated render methods.
module keystrokeinput

import sync.arc
import modules.gpui.gpuianimation

pub enum NodeKind { h_flex icon label icon_button keybinding native_element }
pub enum StyleKind {
	h_4 pr_1 gap_0p5 border_1 border_color background rounded_sm icon_small icon_color
	label_xsmall semibold py_2 px_3 gap_2 min_h_10 w_full flex_1 justify_between rounded_md overflow_hidden
	width_px justify_start flex_none size_full min_w_0 justify_center flex_wrap gap_1 justify_end
	focused_border_color square_button
}
pub struct StyleOp implements Copy {
pub:
	kind StyleKind
	value f32
	color Hsla
}
pub enum ListenerRoute { action click modifiers }
pub struct Listener implements Drop {
pub:
	route ListenerRoute
pub mut:
	handler InputHandler
}
@[markused]
fn (mut listener Listener) drop() { listener.handler.drop() }

pub struct TooltipSpec {
pub:
	present bool
	title string
	action InputEventKind
	metadata string
}
pub struct Pulse implements Copy {
pub:
	duration_ms u64 = 2000
	repeat bool = true
	minimum_opacity f32 = 0.4
	maximum_opacity f32 = 0.8
	base Hsla
}
pub fn (pulse Pulse) color_at(delta f32, mut host Host) Hsla {
	easing := gpuianimation.pulsating_between(pulse.minimum_opacity, pulse.maximum_opacity)
	return host.color_opacity(pulse.base, easing.apply(delta))
}

pub struct RenderNode implements Drop {
pub mut:
	kind NodeKind
	id string
	icon string
	text string
	styles []StyleOp
	children []RenderNode
	listeners []Listener
	tracked_focus []arc.Arc[NativeHandle]
	context_identifiers []string
	tooltip TooltipSpec
	pulses []Pulse
	keybindings []KeybindingKeystroke
	keybinding_color Hsla
	keybinding_size_rems f32
	keybinding_vim_mode bool
	// PlatformStyle::platform() is resolved by the native keybinding renderer.
	native_elements []arc.Arc[NativeHandle]
mut:
	dropped bool
}
@[markused]
fn (mut node RenderNode) drop() {
	if node.dropped { return }; node.dropped = true
	for node.children.len > 0 { value := node.children.pop(); drop_owned(value) }
	for node.listeners.len > 0 { value := node.listeners.pop(); drop_owned(value) }
	release_handles(mut node.tracked_focus); release_handles(mut node.native_elements); release_bindings(mut node.keybindings)
	for node.context_identifiers.len > 0 { value := node.context_identifiers.pop(); drop_owned(value) }
	unsafe { node.id.free(); node.icon.free(); node.text.free(); node.tooltip.title.free(); node.tooltip.metadata.free(); node.styles.free(); node.children.free(); node.listeners.free(); node.tracked_focus.free(); node.context_identifiers.free(); node.pulses.free(); node.keybindings.free(); node.native_elements.free() }
}

fn style(kind StyleKind) StyleOp { return StyleOp{kind: kind} }
fn color_style(kind StyleKind, color Hsla) StyleOp { return StyleOp{kind: kind, color: color} }
fn (input &KeystrokeInput) listener(route ListenerRoute, kind InputEventKind) Listener {
	return Listener{route: route, handler: InputHandler{kind: kind, target: input.target.clone()}}
}

fn (input &KeystrokeInput) render_keystrokes(recording bool, color Hsla) []RenderNode {
	mut result := []RenderNode{}
	if input.placeholders.len > 0 && input.strokes.get().values.len == 0 {
		if recording { return result }
		for key in input.placeholders[0].get().values { result << keybinding_node(&key, color) }
	} else {
		for key in input.strokes.get().values { result << keybinding_node(&key, color) }
	}
	return result
}
fn keybinding_node(key &KeybindingKeystroke, color Hsla) RenderNode {
	return RenderNode{kind: .h_flex, children: [RenderNode{kind: .keybinding, keybindings: [key.clone()], keybinding_color: color, keybinding_size_rems: 0.875, keybinding_vim_mode: false}]}
}

fn recording_indicator(search bool, palette Palette, background Hsla) RenderNode {
	tint := if search { palette.accent } else { palette.error }
	return RenderNode{kind: .h_flex,
		styles: [style(.h_4), style(.pr_1), style(.gap_0p5), style(.border_1), color_style(.border_color, palette.border), color_style(.background, background), style(.rounded_sm)],
		children: [
			RenderNode{kind: .icon, id: 'recording-pulse', icon: 'Circle', styles: [style(.icon_small), color_style(.icon_color, palette.error)], pulses: [Pulse{base: tint}]},
			RenderNode{kind: .label, text: if search { 'SEARCH' } else { 'REC' }, styles: [style(.label_xsmall), style(.semibold), color_style(.icon_color, tint)]},
		]}
}

pub fn (mut input KeystrokeInput) render(mut host Host) arc.Arc[RenderNode] {
	palette := host.theme_palette()
	focused := host.contains_focused(input.outer_focus.get().id)
	recording := input.is_recording(mut host)
	recording_background := host.color_blend(palette.editor_background, host.color_opacity(palette.text_accent, 0.1))
	mut root := RenderNode{kind: .h_flex, id: 'keystroke-input', tracked_focus: [input.outer_focus.clone()], context_identifiers: [key_context_value],
		listeners: [input.listener(.action, .start_recording), input.listener(.action, .clear_keystrokes)],
		styles: [style(.py_2), style(.px_3), style(.gap_2), style(.min_h_10), style(.w_full), style(.flex_1), style(.justify_between), style(.rounded_md), style(.overflow_hidden), color_style(.background, if recording { recording_background } else { palette.editor_background }), style(.border_1), color_style(.border_color, if focused { palette.border_focused } else { palette.border_variant })]}
	mut indicator_slot := RenderNode{kind: .h_flex, styles: [StyleOp{kind: .width_px, value: 64}, style(.gap_0p5), style(.justify_start), style(.flex_none)]}
	if recording { indicator_slot.children << recording_indicator(input.search, palette, recording_background) }
	root.children << indicator_slot
	mut inner := RenderNode{kind: .h_flex, id: 'keystroke-input-inner', tracked_focus: [input.inner_focus.clone()], listeners: [input.listener(.modifiers, .modifiers)]}
	if !input.search { inner.styles << color_style(.focused_border_color, palette.border_focused) }
	inner.styles << [style(.size_full), style(.min_w_0), style(.justify_center), style(.flex_wrap), style(.gap_1)]
	inner.children = input.render_keystrokes(recording, palette.default_color)
	root.children << inner
	mut actions := RenderNode{kind: .h_flex, styles: [StyleOp{kind: .width_px, value: 64}, style(.gap_0p5), style(.justify_end), style(.flex_none)]}
	if recording {
		actions.children << RenderNode{kind: .icon_button, id: 'stop-record-btn', icon: 'Stop', styles: [style(.square_button), color_style(.icon_color, palette.error)], tooltip: TooltipSpec{present: true, title: if input.search { 'Stop Searching' } else { 'Stop Recording' }, action: .stop_recording}, listeners: [input.listener(.click, .stop_recording)]}
	} else {
		mut button := RenderNode{kind: .icon_button, id: 'record-btn', icon: if input.search { 'MagnifyingGlass' } else { 'PlayFilled' }, styles: [style(.square_button)], tooltip: TooltipSpec{present: true, title: if input.search { 'Start Searching' } else { 'Start Recording' }, action: .start_recording}, listeners: [input.listener(.click, .start_recording)]}
		if !focused { button.styles << color_style(.icon_color, palette.muted) }
		actions.children << button
	}
	if input.actions.len > 0 { actions.children << RenderNode{kind: .native_element, native_elements: [input.actions.pop()]} }
	if recording {
		mut button := RenderNode{kind: .icon_button, id: 'clear-btn', icon: 'Backspace', styles: [style(.square_button)], tooltip: TooltipSpec{present: true, title: 'Clear Keystrokes', action: .clear_keystrokes, metadata: 'Hit it three times to execute'}, listeners: [input.listener(.click, .clear_keystrokes)]}
		if !focused { button.styles << color_style(.icon_color, palette.muted) }
		actions.children << button
	}
	root.children << actions
	return arc.new(root)
}
