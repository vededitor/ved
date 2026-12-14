// SPDX-License-Identifier: GPL-3.0-or-later
module uilistitem

import modules.ui.buttonlike
import sync.arc

pub struct Theme {
	buttonlike.Theme
pub:
	ghost_element_selected buttonlike.Hsla
}

pub enum ListItemSpacing {
	dense
	extra_dense
	sparse
}

pub enum DockSide {
	left
	right
}

pub enum EndSlotVisibility {
	always
	on_hover
	swap_on_hover
}

pub struct ListStyle {
pub:
	border_width       f32
	left_border_width  f32
	right_border_width f32
	border_color       ?buttonlike.Hsla
	background         ?buttonlike.Hsla
	hover_background   ?buttonlike.Hsla
	active_background  ?buttonlike.Hsla
	margin_left        f32
	padding_x_rems     f32
	padding_y_pixels   f32
	padding_y_rems     f32
	rounded            bool
	overflow_hidden    bool
}

pub struct Accessibility {
pub:
	role              ?string
	label             ?string
	keyshortcuts      ?string
	selected          ?bool
	checked           ?bool
	active_descendant bool
}

pub struct RenderedListItem {
pub:
	id                      string
	group_name              ?string
	outer                   ListStyle
	inner                   ListStyle
	accessibility           Accessibility
	content                 []buttonlike.Node
	end_slot                ?buttonlike.Node
	hover_slot              ?buttonlike.Node
	end_visibility          EndSlotVisibility
	disclosure              ?bool
	disclosure_hover_only   bool
	content_overflow_hidden bool
	justify_between         bool
	height                  ?buttonlike.Length
	pointer_cursor          bool
	click                   []buttonlike.Callback
	hover                   []buttonlike.Callback
	secondary               []buttonlike.Callback
	tooltip                 []buttonlike.Callback
	toggle                  []arc.Arc[buttonlike.Callback]
}

pub interface ListRuntime {
mut:
	click(u64, &buttonlike.ClickEvent)
	hover(u64, bool)
	secondary(u64, &buttonlike.MouseDownEvent)
	tooltip(u64) buttonlike.NativeView
}

pub fn (item &RenderedListItem) click(event &buttonlike.ClickEvent, mut runtime ListRuntime) {
	for i in 0 .. item.click.len {
		if item.click[i].is_native() { runtime.click(item.click[i].callback_id(), event) }
	}
}

pub fn (item &RenderedListItem) hover(value bool, mut runtime ListRuntime) {
	for i in 0 .. item.hover.len {
		if item.hover[i].is_native() { runtime.hover(item.hover[i].callback_id(), value) }
	}
}

pub fn (item &RenderedListItem) secondary_mouse_down(event &buttonlike.MouseDownEvent, mut runtime ListRuntime) {
	if event.button != .right { return }
	for i in 0 .. item.secondary.len {
		if item.secondary[i].is_native() {
			runtime.secondary(item.secondary[i].callback_id(), event)
		}
	}
}

pub fn (item &RenderedListItem) toggle_click(event &buttonlike.ClickEvent, mut runtime ListRuntime) {
	if item.disclosure == none { return }
	for i in 0 .. item.toggle.len {
		handler := item.toggle[i].get()
		if handler.is_native() { runtime.click(handler.callback_id(), event) }
	}
}

pub struct ListItem implements Owned {
mut:
	id                     string
	group_value            ?string
	disabled_value         bool
	selected_value         bool
	spacing_value          ListItemSpacing
	indent_level_value     uint
	indent_step_size_value f32 = 12
	start_slot_value       []buttonlike.Node
	end_slot_value         ?buttonlike.Node
	hover_slot_value       ?buttonlike.Node
	end_visibility         EndSlotVisibility
	toggle_value           ?bool
	inset_value            bool
	click_value            []buttonlike.Callback
	hover_value            []buttonlike.Callback
	toggle_handler         []arc.Arc[buttonlike.Callback]
	tooltip_value          []buttonlike.Callback
	secondary_value        []buttonlike.Callback
	children               []buttonlike.Node
	selectable_value       bool = true
	always_show_value      bool
	outlined_value         bool
	rounded_value          bool
	overflow_value         bool
	focused_value          ?bool
	dock_value             ?DockSide
	height_value           ?buttonlike.Length
	aria_role_value        ?string
	aria_label_value       ?string
	aria_shortcut_value    ?string
	aria_checked_value     ?bool
	aria_active_value      bool
}

pub fn new_item(id string) ListItem { return ListItem{ id: id } }

pub fn (item ListItem) on_click(handler buttonlike.Callback) ListItem {
	mut next := item
	next.click_value = [handler]
	return next
}

pub fn (item ListItem) on_hover(handler buttonlike.Callback) ListItem {
	mut next := item
	next.hover_value = [handler]
	return next
}

pub fn (item ListItem) on_secondary_mouse_down(handler buttonlike.Callback) ListItem {
	mut next := item
	next.secondary_value = [handler]
	return next
}

pub fn (item ListItem) tooltip(handler buttonlike.Callback) ListItem {
	mut next := item
	next.tooltip_value = [handler]
	return next
}

pub fn (item ListItem) on_toggle(handler buttonlike.Callback) ListItem {
	mut next := item
	next.toggle_handler = [arc.new(handler)]
	return next
}

pub fn (item ListItem) start_slot(value ?buttonlike.Node) ListItem {
	mut next := item
	next.start_slot_value = []buttonlike.Node{}
	if node := value { next.start_slot_value << node }
	return next
}

pub fn (item ListItem) end_slot_on_hover(value buttonlike.Node) ListItem {
	mut next := item
	next.end_visibility = .swap_on_hover
	next.hover_slot_value = value
	return next
}

pub fn (item ListItem) show_end_slot_on_hover() ListItem {
	mut next := item
	next.end_visibility = .on_hover
	return next
}

pub fn (mut item ListItem) extend(elements []buttonlike.Node) {
	mut values := consume_nodes(elements)
	for values.len > 0 { item.children << values.pop_left() }
}

pub fn (item ListItem) child(child buttonlike.Node) ListItem {
	mut next := item
	next.children << child
	return next
}

pub fn (item ListItem) render(theme &Theme) RenderedListItem {
	mut owned := item
	active := owned.selectable_value && !owned.disabled_value
	focused := owned.focused_value or { false }
	indent := f32(owned.indent_level_value) * owned.indent_step_size_value
	// When an item is inset draw the indent spacing outside of the item
	outer := ListStyle{
		margin_left:        if owned.inset_value { indent } else { f32(0) }
		padding_x_rems:     if owned.inset_value { theme.spacing_rem(4).value } else { f32(0) }
		border_width:       if !owned.inset_value && owned.focused_value != none {
			f32(1)
		} else {
			f32(0)
		}
		left_border_width:  if !owned.inset_value && owned.focused_value != none && owned.dock_value != none && (owned.dock_value or { DockSide.left }) == DockSide.left {
			f32(2)
		} else {
			f32(0)
		}
		right_border_width: if !owned.inset_value && owned.focused_value != none && owned.dock_value != none && (owned.dock_value or { DockSide.left }) == DockSide.right {
			f32(2)
		} else {
			f32(0)
		}
		border_color:       if !owned.inset_value && focused && !owned.disabled_value {
			?buttonlike.Hsla(theme.border_focused)
		} else {
			none
		}
		background:         if !owned.inset_value && active && owned.selected_value {
			?buttonlike.Hsla(theme.ghost_element_selected)
		} else {
			none
		}
		hover_background:   if !owned.inset_value && active {
			?buttonlike.Hsla(theme.ghost_element_hover)
		} else {
			none
		}
		active_background:  if !owned.inset_value && active {
			?buttonlike.Hsla(theme.ghost_element_active)
		} else {
			none
		}
		rounded:            owned.rounded_value || (!owned.inset_value && active && owned.outlined_value)
	}
	// When an item is not inset draw the indent spacing inside of the item
	inner := ListStyle{
		margin_left:       if owned.inset_value { f32(0) } else { indent }
		padding_x_rems:    theme.spacing_rem(6).value
		padding_y_pixels:  if owned.spacing_value == .extra_dense { f32(-1) } else { f32(0) }
		padding_y_rems:    if owned.spacing_value == .sparse { f32(0.25) } else { f32(0) }
		border_width:      if owned.outlined_value || (owned.inset_value && owned.focused_value != none) {
			f32(1)
		} else {
			f32(0)
		}
		border_color:      if owned.outlined_value {
			?buttonlike.Hsla(theme.border)
		} else if owned.inset_value && focused && !owned.disabled_value {
			?buttonlike.Hsla(theme.border_focused)
		} else {
			none
		}
		background:        if owned.inset_value && active && owned.selected_value {
			?buttonlike.Hsla(theme.ghost_element_selected)
		} else {
			none
		}
		hover_background:  if owned.inset_value && active {
			?buttonlike.Hsla(theme.ghost_element_hover)
		} else {
			none
		}
		active_background: if owned.inset_value && active {
			?buttonlike.Hsla(theme.ghost_element_active)
		} else {
			none
		}
		rounded:           owned.inset_value || owned.outlined_value
		overflow_hidden:   owned.outlined_value
	}
	// The accessible role/label live here, alongside the click
	// handler, so assistive technology reports one actionable
	// node (e.g. a menu item) rather than an inert container.
	has_role := owned.aria_role_value != none
	accessibility := Accessibility{
		role:              owned.aria_role_value
		label:             owned.aria_label_value
		keyshortcuts:      owned.aria_shortcut_value
		selected:          if has_role {
			?bool(owned.selected_value)
		} else {
			none
		}
		checked:           if has_role {
			if checked := owned.aria_checked_value { ?bool(checked) } else { owned.toggle_value }
		} else {
			none
		}
		active_descendant: has_role && owned.aria_active_value
	}
	mut content := []buttonlike.Node{}
	for owned.start_slot_value.len > 0 { content << owned.start_slot_value.pop_left() }
	for owned.children.len > 0 { content << owned.children.pop_left() }
	mut click := []buttonlike.Callback{}
	if !owned.disabled_value {
		for owned.click_value.len > 0 { click << owned.click_value.pop_left() }
	}
	pointer := click.len > 0
	has_end := owned.end_slot_value != none
	return RenderedListItem{
		id:                      owned.id
		group_name:              owned.group_value
		outer:                   outer
		inner:                   inner
		accessibility:           accessibility
		content:                 content
		end_slot:                owned.end_slot_value
		hover_slot:              owned.hover_slot_value
		end_visibility:          owned.end_visibility
		disclosure:              owned.toggle_value
		disclosure_hover_only:   (owned.toggle_value or { false }) && !owned.always_show_value
		content_overflow_hidden: !owned.overflow_value
		justify_between:         has_end
		height:                  owned.height_value
		pointer_cursor:          pointer
		click:                   click
		hover:                   owned.hover_value
		secondary:               owned.secondary_value
		tooltip:                 owned.tooltip_value
		toggle:                  owned.toggle_handler
	}
}

pub fn scope() string { return 'DataDisplay' }

pub fn description() string {
	return 'A flexible list item component with support for icons, actions, disclosure toggles, and hierarchical display.'
}

pub struct ExampleGroup {
pub:
	title string
	items []ListItem
}

pub fn preview() []ExampleGroup {
	return [
		ExampleGroup{
			title: 'Basic List Items'
			items: [
				new_item('simple').child(buttonlike.Node{ kind: .label, text: 'Simple list item' }),
				new_item('with_icon').start_slot(buttonlike.Node{ kind: .icon, text: 'File' }).child(buttonlike.Node{ kind: .label, text: 'List item with icon' }),
				new_item('selected').toggle_state(true).start_slot(buttonlike.Node{ kind: .icon, text: 'Check' }).child(buttonlike.Node{ kind: .label, text: 'Selected item' }),
			]
		},
		ExampleGroup{
			title: 'List Item Spacing'
			items: [
				new_item('dense').spacing(.dense).child(buttonlike.Node{ kind: .label, text: 'Dense spacing' }),
				new_item('extra_dense').spacing(.extra_dense).child(buttonlike.Node{ kind: .label, text: 'Extra dense spacing' }),
				new_item('sparse').spacing(.sparse).child(buttonlike.Node{ kind: .label, text: 'Sparse spacing' }),
			]
		},
		ExampleGroup{
			title: 'With Slots'
			items: [
				new_item('end_slot').child(buttonlike.Node{ kind: .label, text: 'Item with end slot' }).end_slot(buttonlike.Node{ kind: .icon, text: 'ChevronRight' }),
				new_item('with_toggle').toggle(true).child(buttonlike.Node{ kind: .label, text: 'Expandable item' }),
			]
		},
		ExampleGroup{
			title: 'States'
			items: [
				new_item('disabled').disabled(true).child(buttonlike.Node{ kind: .label, text: 'Disabled item' }),
				new_item('non_selectable').selectable(false).child(buttonlike.Node{ kind: .label, text: 'Non-selectable item' }),
			]
		},
	]
}

pub fn (item ListItem) aria_role(value string) ListItem {
	mut next := item
	next.aria_role_value = value
	return next
}

pub fn (item ListItem) aria_label(value string) ListItem {
	mut next := item
	next.aria_label_value = value
	return next
}

pub fn (item ListItem) aria_keyshortcuts(value string) ListItem {
	mut next := item
	next.aria_shortcut_value = value
	return next
}

pub fn (item ListItem) aria_checked(value bool) ListItem {
	mut next := item
	next.aria_checked_value = value
	return next
}

pub fn (item ListItem) group_name(value string) ListItem {
	mut next := item
	next.group_value = value
	return next
}

pub fn (item ListItem) spacing(value ListItemSpacing) ListItem {
	mut next := item
	next.spacing_value = value
	return next
}

pub fn (item ListItem) selectable(value bool) ListItem {
	mut next := item
	next.selectable_value = value
	return next
}

pub fn (item ListItem) always_show_disclosure_icon(value bool) ListItem {
	mut next := item
	next.always_show_value = value
	return next
}

pub fn (item ListItem) inset(value bool) ListItem {
	mut next := item
	next.inset_value = value
	return next
}

pub fn (item ListItem) indent_level(value uint) ListItem {
	mut next := item
	next.indent_level_value = value
	return next
}

pub fn (item ListItem) indent_step_size(value f32) ListItem {
	mut next := item
	next.indent_step_size_value = value
	return next
}

pub fn (item ListItem) toggle(value ?bool) ListItem {
	mut next := item
	next.toggle_value = value
	return next
}

pub fn (item ListItem) end_slot(value ?buttonlike.Node) ListItem {
	mut next := item
	next.end_slot_value = value
	return next
}

pub fn (item ListItem) focused(value bool) ListItem {
	mut next := item
	next.focused_value = value
	return next
}

pub fn (item ListItem) dock(value ?DockSide) ListItem {
	mut next := item
	next.dock_value = value
	return next
}

pub fn (item ListItem) height(value buttonlike.Length) ListItem {
	mut next := item
	next.height_value = value
	return next
}

pub fn (item ListItem) disabled(value bool) ListItem {
	mut next := item
	next.disabled_value = value
	return next
}

pub fn (item ListItem) toggle_state(value bool) ListItem {
	mut next := item
	next.selected_value = value
	return next
}

pub fn (item ListItem) aria_active_descendant() ListItem {
	mut next := item
	next.aria_active_value = true
	return next
}

pub fn (item ListItem) outlined() ListItem {
	mut next := item
	next.outlined_value = true
	return next
}

pub fn (item ListItem) rounded() ListItem {
	mut next := item
	next.rounded_value = true
	return next
}

pub fn (item ListItem) overflow_x() ListItem {
	mut next := item
	next.overflow_value = true
	return next
}

fn consume_nodes(elements []buttonlike.Node) []buttonlike.Node { return elements }
