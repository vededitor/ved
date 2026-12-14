// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

import sync.arc


pub struct EntryIcons implements IClone {
pub:
	chevron ?string
	icon    ?string
}

pub enum CallbackKind {
	workspace_file_history
	action
	row_mouse_down
	row_click
	row_aux_click
	row_context_menu
	component_mouse_down
	component_drag
	component_drop_selection
	component_drop_external
	row_drag_external
	row_drag_selection
	row_drop_external
	row_drop_selection
	start_drag
	external_drag_payload
	panel_drag_move
	panel_mouse_exit
	panel_file_drop_exit
	modifiers_changed
	blank_scroll
	blank_drag_external
	blank_drag_selection
	blank_drop_external
	blank_drop_selection
	blank_click
	blank_context_menu
	blank_double_click
	open_project
	clone_repository
	empty_drop
	indent_click
	menu_dismiss
}

pub struct Callback implements IClone {
pub:
	kind              CallbackKind
	weak_panel        WeakPanel
	action            string
	selection         SelectedEntry
	entry_id          u64
	path              string
	index             int
	target_entry_id   ?u64
	folded_target     ?FoldedDirectoryDragTarget
	is_file           bool
	is_sticky         bool
	show_editor       bool
	sticky_index      int
	marked_selections SharedSelections
	details           ?EntryDetails
}

pub struct UiEvent implements IClone {
pub:
	position       Point
	bounds         Bounds
	modifiers      Modifiers
	right_click    bool
	middle_click   bool
	standard_click bool = true
	keyboard       bool
	click_count    int = 1
	paths          []string
	selections     DraggedSelection
	delta          Point
	line_delta     bool
	click_offset   Point
}

pub struct Element implements IClone {
pub mut:
	id               string
	kind             string
	label            string
	icon             string
	color            string
	background       string
	border           string
	hover_background string
	hover_border     string
	styles           []string
	properties       map[string]string
	tooltip          ?string
	tooltip_delay    ?i64
	entity_id        u64
	children         []Element
	callbacks        []Callback
}

pub struct RenderFrame implements Owned {
mut:
	panel_owners []arc.Arc[PanelLifetime]
pub mut:
	id           u64
	root         Element
	retained_ids []u64
	alive        bool = true
}

pub struct RenderedIndentGuide implements IClone {
pub:
	bounds    Bounds
	layout    IndentGuideLayout
	is_active bool
	hitbox    ?Bounds
}

pub struct IndentRenderParams implements IClone {
pub:
	guides              []IndentGuideLayout
	continues_offscreen []bool
	indent_size         f32
	item_height         f32
	left_offset         f32
}

pub fn (mut frame RenderFrame) release(mut cx PanelContext) {
	if !frame.alive { return }
	frame.panel_owners.clear()
	cx.collect_cleanup()
	frame.retained_ids.clear()
	frame.root = Element{}
	frame.alive = false
}

pub fn (mut element Element) add_style(style string) { element.styles << style }

pub fn (mut element Element) on(callback Callback) { element.callbacks << callback.clone() }

pub fn label_element(label string, color string) Element {
	return Element{ kind: 'Label', label: label, color: color, styles: ['single_line'] }
}

pub fn icon_element(icon string, color string) Element {
	return Element{ kind: 'Icon', icon: icon, color: color }
}

pub fn get_item_color(is_sticky bool) ItemColors {
	return ItemColors{
		normal:    if is_sticky {
			'panel_overlay_background'
		} else {
			'panel_background'
		}
		hover:     if is_sticky { 'panel_overlay_hover' } else { 'element_hover' }
		drag_over: 'drop_target_background'
		marked:    'element_selected'
		focused:   'panel_focused_border'
	}
}

pub fn (mut frame RenderFrame) release_with_panel(mut panel ProjectPanel, mut cx PanelContext) {
	frame.release(mut cx)
	panel.collect_released(mut cx)
}
