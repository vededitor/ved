// SPDX-License-Identifier: GPL-3.0-or-later
// Ownership-bearing render plans for missing GPUI elements and callbacks.
module quickactionbar

import sync.arc

pub enum NodeKind {
	empty
	row
	column
	icon_button
	popover
	deferred
	anchored
	external
}

pub enum Icon {
	none
	search
	zed_assistant
	bolt_outlined
	cursor_i_beam
	filter
}

pub enum ButtonStyle {
	default_
	subtle
}

pub enum HandlerKind {
	none
	search
	dispatch
	code_actions
	editor_action
	diff_base
	vim_mode
	helix_mode
}

// This is an owned closure environment, not a numeric callback registry. Strong
// and weak captures mirror each Rust closure; actions are independently cloned.
pub struct Handler implements Owned {
pub:
	kind HandlerKind
	action Action
	strong []arc.Arc[NativeLease]
	weak []arc.Weak[NativeLease]
	captured_toggle bool
	focus_id u64
}

pub fn (handler &Handler) invoke(mut host Host) {
	match handler.kind {
		.none {}
		.search {
			if handler.strong.len > 0 { host.toggle_search(&handler.strong[0], &handler.action) }
		}
		.dispatch { host.dispatch_action(&handler.action, handler.focus_id) }
		.code_actions {
			if handler.strong.len > 0 { host.editor_action(&handler.strong[0], &handler.action) }
		}
		.editor_action {
			if handler.weak.len > 0 {
				if mut editor := handler.weak[0].upgrade() {
					host.editor_action(&editor, &handler.action)
					editor.drop()
				}
			}
		}
		.diff_base {
			if handler.strong.len > 0 {
				value := if handler.captured_toggle { DiffBase.head } else { DiffBase.default_branch }
				host.update_diff_base(&handler.strong[0], value)
			}
		}
		.vim_mode {
			host.override_vim_mode(!handler.captured_toggle)
			host.override_helix_mode(false)
			host.refresh_window()
		}
		.helix_mode {
			host.override_helix_mode(!handler.captured_toggle)
			host.override_vim_mode(false)
			host.refresh_window()
		}
	}
}

pub struct Tooltip implements Owned {
pub:
	text string
	action Action
	focus_handles []arc.Arc[NativeLease]
	for_action bool
}

pub struct MenuEntry implements Owned {
pub:
	label string
	separator bool
	toggleable bool
	toggled bool
	icon_at_start bool
	disabled bool
	action Action
	documentation string
	documentation_on_left bool
	handler Handler
}

pub fn (entry &MenuEntry) activate(mut host Host) {
	if !entry.separator && !entry.disabled { entry.handler.invoke(mut host) }
}

// A native adapter materializes menu_entries on popover deployment. Their data
// is captured at render time, exactly as in the original menu closures.
pub struct Node implements Owned {
pub:
	kind NodeKind
	id string
	icon Icon
	small_icon bool
	style ButtonStyle
	toggled bool
	disabled bool
	tooltip []Tooltip
	click []Handler
	children []Node
	menu_entries []MenuEntry
	focus_handles []arc.Arc[NativeLease]
	popover_handles []arc.Arc[NativeLease]
	anchor_top_right bool
	local_position bool
	x_px f32
	y_px f32
	gap_rems f32
}

pub fn (node &Node) activate(mut host Host) {
	if !node.disabled {
		for index in 0 .. node.click.len { node.click[index].invoke(mut host) }
	}
}

pub struct QuickActionBarButton implements Owned {
	id string
	icon Icon
	toggled bool
	action Action
	focus_handle arc.Arc[NativeLease] @[required]
	tooltip string
	on_click []Handler
}

pub fn new_button(id string, icon Icon, toggled bool, action Action,
	focus_handle arc.Arc[NativeLease], tooltip string, on_click Handler) QuickActionBarButton {
	return QuickActionBarButton{id: id, icon: icon, toggled: toggled, action: action,
		focus_handle: focus_handle, tooltip: tooltip, on_click: [on_click]}
}

pub fn (button QuickActionBarButton) render() Node {
	// All fields leave the consumed builder. The Rust clones are immediately
	// followed by destruction of the originals; moving their owners is equivalent.
	return Node{kind: .icon_button, id: button.id, icon: button.icon, small_icon: true,
		style: .subtle, toggled: button.toggled,
		tooltip: [Tooltip{text: button.tooltip, action: button.action,
			focus_handles: [button.focus_handle], for_action: true}], click: button.on_click}
}
