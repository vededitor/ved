// SPDX-License-Identifier: GPL-3.0-or-later
module pickerrender

import sync.arc

pub struct PickerConfig implements Copy {
pub:
	shape                  Shape = Shape{ kind: .horizontally_centered }
	size_bounds            SizeBounds
	draws_own_container    bool
	resizable              bool
	fill_height            bool
	show_scrollbar         bool
	select_instead_of_open bool
}

struct BoundsCell {
mut:
	value ?Bounds
}

struct PickerState {
	delegate               PickerDelegate
	host                   RenderHost
	head                   Head
	container              ElementContainer
	size_bounds            SizeBounds
	draws_own_container    bool
	resizable              bool
	fill_height            bool
	show_scrollbar         bool
	select_instead_of_open bool
	bounds                 arc.Arc[BoundsCell]
mut:
	shape       Shape
	preview     Preview
	has_preview bool
	item_bounds map[u64]Bounds
}

pub struct Picker implements Owned {
	state arc.Arc[PickerState]
}

pub fn new_picker(delegate PickerDelegate, host RenderHost, head Head, container ElementContainer, config PickerConfig) Picker {
	return Picker{arc.new(PickerState{
		delegate:               delegate
		host:                   host
		head:                   head
		container:              container
		size_bounds:            config.size_bounds
		draws_own_container:    config.draws_own_container
		resizable:              config.resizable
		fill_height:            config.fill_height
		show_scrollbar:         config.show_scrollbar
		select_instead_of_open: config.select_instead_of_open
		shape:                  config.shape
		bounds:                 arc.new(BoundsCell{})
		preview:                preview(.hidden, MissingPreview{})
	})}
}

pub fn (picker Picker) with_preview(value Preview) Picker {
	mut state := unsafe { &PickerState(picker.state.get()) }
	state.preview = value
	state.has_preview = true
	return picker
}

pub fn (mut picker Picker) set_item_bounds(index u64, bounds Bounds) {
	mut state := unsafe { &PickerState(picker.state.get()) }
	state.item_bounds[index] = bounds
}

pub fn (picker &Picker) shape() Shape { return picker.state.get().shape.clone() }

pub fn (picker &Picker) preview_layout() ?Layout {
	state := picker.state.get()
	return if state.has_preview { ?Layout(state.preview.layout) } else { none }
}

fn (picker &Picker) preview_layout_rendered() ?Layout {
	state := picker.state.get()
	return state.host.preview_layout_rendered(state.shape, picker.preview_layout(), state.size_bounds)
}

pub struct BoundsCallback {
	bounds arc.Arc[BoundsCell]
}

pub fn (callback &BoundsCallback) prepaint(bounds Bounds) {
	mut cell := unsafe { &BoundsCell(callback.bounds.get()) }
	cell.value = bounds
}

pub fn (callback &BoundsCallback) paint() {}

pub struct ActionHandler {
pub:
	action          Action
	window_dispatch bool
mut:
	picker arc.Weak[PickerState]
}

pub fn (handler &ActionHandler) invoke() bool {
	mut picker := handler.picker.upgrade() or { return false }
	defer { picker.drop() }
	if handler.window_dispatch {
		picker.get().host.dispatch_window_action(handler.action)
	} else {
		picker.get().host.dispatch_picker_action(handler.action)
	}
	return true
}

pub struct TooltipSpec {
pub:
	title  string
	action Action
	focus  Handle
}

pub fn (tooltip &TooltipSpec) render(host &RenderHost) Element {
	return host.tooltip_for_action(tooltip.title.clone(), tooltip.action, tooltip.focus.id())
}

pub fn picker_actions() []Action {
	return [.select_next, .select_previous, .editor_move_down, .editor_move_up, .select_first,
		.select_last, .select_child, .select_parent, .cancel, .confirm, .secondary_confirm,
		.confirm_completion, .confirm_input, .toggle_preview, .set_preview_right, .set_preview_below,
		.set_preview_hidden, .toggle_actions_menu, .toggle_multi_select, .multi_select_next]
}
