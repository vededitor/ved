// SPDX-License-Identifier: GPL-3.0-or-later
module imageviewer

import math
import encoding.utf8

// Rust's str::trim uses Unicode White_Space, and u32::from_str permits one
// leading plus sign. Check the decimal range before another digit can overflow.
fn parse_zoom_percentage(input string) !u32 {
	runes := input.runes()
	mut start := 0
	mut end := runes.len
	for start < end && utf8.is_space(runes[start]) { start++ }
	for end > start && utf8.is_space(runes[end - 1]) { end-- }
	if start < end && runes[start] == `+` { start++ }
	if start == end { return error('empty zoom percentage') }
	mut value := u64(0)
	for i in start .. end {
		if runes[i] < `0` || runes[i] > `9` { return error('invalid zoom percentage') }
		value = value * 10 + u64(runes[i] - `0`)
		if value > u64(4294967295) { return error('zoom percentage overflow') }
	}
	return u32(value)
}

// Rust float-to-integer casts saturate and map NaN to zero.
fn rounded_zoom_percentage(zoom f32) int {
	value := math.round(f64(zoom * 100))
	if math.is_nan(value) { return 0 }
	if value >= 2147483647.0 { return 2147483647 }
	if value <= -2147483648.0 { return -2147483648 }
	return int(value)
}

pub fn new_toolbar(identity &Entity) ImageViewToolbarControls {
	return ImageViewToolbarControls{ identity: identity.downgrade() }
}

fn (toolbar &ImageViewToolbarControls) image_owner() ?Entity {
	if toolbar.image_view.len == 0 { return none }
	return toolbar.image_view[0].upgrade()
}

fn (toolbar &ImageViewToolbarControls) editor_owner() ?Entity {
	if toolbar.zoom_editor.len == 0 { return none }
	return toolbar.zoom_editor[0].clone()
}

pub fn (mut toolbar ImageViewToolbarControls) start_editing_zoom(mut host Host) {
	mut owner := toolbar.image_owner() or { return }
	defer { owner.release() }
	zoom := host.read_zoom(&owner)
	percentage := rounded_zoom_percentage(zoom)
	editor := host.new_single_line_editor()
	host.set_editor_text(&editor, percentage.str())
	mut settings := host.settings()
	defer { settings.drop() }
	host.set_editor_style(&editor, settings.text_color.clone(), true, settings.small_text_rems)
	host.select_all(&editor)
	subscription := host.subscribe_editor(&editor, ZoomEditorHandler{ toolbar: toolbar.identity.clone() })
	host.focus_editor(&editor)
	toolbar.zoom_editor = [editor]
	toolbar.zoom_subscription = [subscription]
	host.notify(&toolbar.identity)
}

pub fn (mut toolbar ImageViewToolbarControls) commit_edit(mut host Host) {
	mut editor := toolbar.editor_owner() or {
		toolbar.cancel_edit(mut host)
		return
	}
	defer { editor.release() }
	input := host.editor_text(&editor)
	value := parse_zoom_percentage(input) or {
		toolbar.cancel_edit(mut host)
		return
	}
	if value == 0 {
		toolbar.cancel_edit(mut host)
		return
	}
	toolbar.zoom_subscription = []Entity{}
	toolbar.zoom_editor = []Entity{}
	zoom := clamp_zoom(f32(value) / 100)
	if mut owner := toolbar.image_owner() {
		host.mutate_view(&owner, ViewMutation{ action: .set_zoom, zoom: zoom })
		owner.release()
	}
	host.notify(&toolbar.identity)
}

pub fn (mut toolbar ImageViewToolbarControls) cancel_edit(mut host Host) {
	toolbar.zoom_editor = []Entity{}
	toolbar.zoom_subscription = []Entity{}
	host.notify(&toolbar.identity)
}

pub fn (handler &ZoomEditorHandler) handle(mut toolbar ImageViewToolbarControls, editor &Entity, event EditorEvent, mut host Host) {
	mut owner := handler.toolbar.upgrade() or { return }
	defer { owner.release() }
	match event {
		.blurred { toolbar.commit_edit(mut host) }
		.edited {
			text := host.editor_text(editor)
			mut sanitized := []u8{}
			for byte in text.bytes() {
				if byte >= `0` && byte <= `9` {
					sanitized << byte
					if sanitized.len == zoom_editor_max_digits { break }
				}
			}
			value := sanitized.bytestr()
			if value != text { host.set_editor_text(editor, value) }
			host.notify(&toolbar.identity)
		}
		.other {}
	}
}

pub fn (handler &ObserveHandler) handle(mut host Host) {
	mut owner := handler.toolbar.upgrade() or { return }
	defer { owner.release() }
	host.notify(&handler.toolbar)
}

pub fn (binding &ToolbarBinding) handle(mut toolbar ImageViewToolbarControls, event KeyEvent, mut host Host) {
	if binding.action == .key_filter {
		if event.control || event.platform { return }
		if text := event.key_char {
			for byte in text.bytes() {
				if byte < `0` || byte > `9` {
					host.stop_propagation()
					return
				}
			}
		}
		return
	}
	if binding.action == .confirm {
		host.blur()
		return
	}
	mut owner := binding.target.upgrade() or { return }
	defer { owner.release() }
	match binding.action {
		.start_edit { toolbar.start_editing_zoom(mut host) }
		.cancel { toolbar.cancel_edit(mut host) }
		else {}
	}
}

fn toolbar_icon(id string, icon string, label string, action ViewAction, owner &Entity) Node {
	return Node{
		kind:          .icon_button
		id:            id
		text:          icon
		properties:    {
			'icon_size': 'small'
		}
		tooltip:       [Tooltip{ label: label, action: action.str() }]
		view_bindings: [ViewBinding{ event: .click, target: owner.downgrade(), mutation: ViewMutation{ action: action } }]
	}
}

pub fn (toolbar &ImageViewToolbarControls) render(mut host Host) Node {
	mut owner := toolbar.image_owner() or { return Node{} }
	defer { owner.release() }
	mut children := [toolbar_icon('zoom-out', 'Dash', 'Zoom Out', .zoom_out, &owner)]
	if mut editor := toolbar.editor_owner() {
		defer { editor.release() }
		// Grow with input, defaulting to 3-digit zoom.
		text := host.editor_text(&editor)
		length := text.runes().len
		digits := if length < zoom_editor_min_digits {
			zoom_editor_min_digits
		} else if length > zoom_editor_max_digits {
			zoom_editor_max_digits
		} else {
			length
		}
		width := f32(digits) * zoom_editor_approx_char_width + zoom_editor_horizontal_padding
		// Only allow digits to be entered
		children << Node{
			kind:             .h_flex
			properties:       {
				'width': width.str()
			}
			toolbar_bindings: [
				ToolbarBinding{ target: toolbar.identity.clone(), action: .key_filter },
				ToolbarBinding{ target: toolbar.identity.clone(), action: .confirm },
				ToolbarBinding{ target: toolbar.identity.clone(), action: .cancel },
			]
			children:         [Node{ kind: .editor, native: [editor.clone()] }]
		}
	} else {
		zoom := host.read_zoom(&owner)
		percentage := '${rounded_zoom_percentage(zoom)}%'
		children << Node{
			kind:             .h_flex
			id:               'zoom-label'
			properties:       {
				'padding_x': '1'
				'cursor':    'pointer'
			}
			children:         [Node{
				kind:       .label
				text:       percentage
				properties: {
					'size': 'small'
				}
			}]
			tooltip:          [Tooltip{ label: 'Edit Zoom', meta: 'Right-click to reset to 100%.' }]
			toolbar_bindings: [ToolbarBinding{ target: toolbar.identity.clone(), action: .start_edit }]
			view_bindings:    [ViewBinding{ event: .mouse_down_right, target: owner.downgrade(), mutation: ViewMutation{ action: .reset_zoom } }]
		}
	}
	children << toolbar_icon('zoom-in', 'Plus', 'Zoom In', .zoom_in, &owner)
	children << toolbar_icon('fit-to-view', 'Maximize', 'Fit to View', .fit_to_view, &owner)
	return Node{
		kind:       .h_flex
		properties: {
			'gap': '1'
		}
		children:   children
	}
}

pub fn (mut toolbar ImageViewToolbarControls) set_active_pane_item(active_image_view &[]Entity, mut host Host) Location {
	toolbar.image_view = []WeakEntity{}
	toolbar.subscription = []Entity{}
	toolbar.zoom_editor = []Entity{}
	toolbar.zoom_subscription = []Entity{}
	if active_image_view.len > 0 {
		mut item := active_image_view[0].clone()
		defer { item.release() }
		toolbar.subscription = [host.observe_image(&item, ObserveHandler{ toolbar: toolbar.identity.clone() })]
		toolbar.image_view = [item.downgrade()]
		host.notify(&toolbar.identity)
		return .primary_right
	}
	return .hidden
}
