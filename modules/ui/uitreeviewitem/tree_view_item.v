// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/ui/src/components/tree_view_item.rs at 1ee5d079.
module uitreeviewitem

import sync.arc

pub struct Color {
pub:
	r f32
	g f32
	b f32
	a f32 = 1
}
pub fn (color Color) opacity(amount f32) Color { return Color{r: color.r, g: color.g, b: color.b, a: color.a*amount} }
pub struct Theme {
pub:
	rem_pixels f32 = 16
	element_active Color
	border Color
	border_focused Color
	element_hover Color
	border_variant Color
	panel_background Color
}

pub struct NativeOwner implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut owner NativeOwner) drop() { owner.release(owner.id) }

pub struct EventContext { pub mut: notifications u64 }
pub struct ClickEvent { pub: count int = 1 }
pub struct MouseDownEvent { pub: x f32 y f32 right bool = true }

pub struct ClickHandler {
pub:
	payload []string
	owners []arc.Arc[NativeOwner]
	invoke fn (&[]string, &ClickEvent, mut EventContext) @[required]
}
pub struct HoverHandler {
pub:
	payload []string
	owners []arc.Arc[NativeOwner]
	invoke fn (&[]string, bool, mut EventContext) @[required]
}
pub struct MouseHandler {
pub:
	payload []string
	owners []arc.Arc[NativeOwner]
	invoke fn (&[]string, &MouseDownEvent, mut EventContext) @[required]
}
pub struct TooltipBuilder {
pub:
	payload []string
	owners []arc.Arc[NativeOwner]
	build fn (&[]string, mut EventContext) string @[required]
}

pub struct TreeViewItem {
mut:
	id string
	group_value ?string
	label string
	expanded_value bool
	selected_value bool
	disabled_value bool
	focused_value bool
	root_value bool
	tooltip_value ?TooltipBuilder
	click_value ?ClickHandler
	hover_value ?HoverHandler
	toggle_value ?arc.Arc[ClickHandler]
	secondary_value ?MouseHandler
	tab_value ?int
	focus_value ?arc.Arc[NativeOwner]
}

pub fn new_item(id string, label string) TreeViewItem { return TreeViewItem{id: id, label: label} }
pub fn (item TreeViewItem) group_name(name string) TreeViewItem { mut owned := item; owned.group_value = name; return owned }
pub fn (item TreeViewItem) on_click(handler ClickHandler) TreeViewItem { mut owned := item; owned.click_value = handler; return owned }
pub fn (item TreeViewItem) on_hover(handler HoverHandler) TreeViewItem { mut owned := item; owned.hover_value = handler; return owned }
pub fn (item TreeViewItem) on_secondary_mouse_down(handler MouseHandler) TreeViewItem { mut owned := item; owned.secondary_value = handler; return owned }
pub fn (item TreeViewItem) tooltip(builder TooltipBuilder) TreeViewItem { mut owned := item; owned.tooltip_value = builder; return owned }
pub fn (item TreeViewItem) tab_index(index int) TreeViewItem { mut owned := item; owned.tab_value = index; return owned }
pub fn (item TreeViewItem) expanded(toggle bool) TreeViewItem { mut owned := item; owned.expanded_value = toggle; return owned }
pub fn (item TreeViewItem) on_toggle(handler ClickHandler) TreeViewItem { mut owned := item; owned.toggle_value = arc.new(handler); return owned }
pub fn (item TreeViewItem) root_item(root bool) TreeViewItem { mut owned := item; owned.root_value = root; return owned }
pub fn (item TreeViewItem) focused(focused bool) TreeViewItem { mut owned := item; owned.focused_value = focused; return owned }
pub fn (item TreeViewItem) track_focus(handle &arc.Arc[NativeOwner]) TreeViewItem { mut owned := item; owned.focus_value = handle.clone(); return owned }
pub fn (item TreeViewItem) disabled(disabled bool) TreeViewItem { mut owned := item; owned.disabled_value = disabled; return owned }
pub fn (item TreeViewItem) toggle_state(selected bool) TreeViewItem { mut owned := item; owned.selected_value = selected; return owned }

pub struct RenderedItem {
pub:
	id string
	group_name ?string
	outer_full_width bool = true
	inner_id string = 'inner_tree_view_item'
	inner_role string = 'tree_item'
	aria_label string
	aria_selected bool
	aria_level int
	aria_expanded ?bool
	cursor_pointer bool = true
	inner_size_full bool = true
	height_rems f32
	padding_left_units f32 = 0.5
	padding_right_units f32 = 1
	gap_units f32 = 2
	rounded_small bool = true
	border_pixels f32 = 1
	border_color Color
	focus_visible_border Color
	background ?Color
	hover_background Color
	label string
	label_muted bool
	disclosure bool
	disclosure_id string = 'toggle'
	disclosure_expanded bool
	opened_icon string = 'chevron_down'
	closed_icon string = 'chevron_right'
	indent_width_pixels f32
	indent_line_width_pixels f32
	indent_line_color Color
	nested_inner_id ?string
	nested_full_width bool
	nested_flex_grow bool
	focus_handle ?arc.Arc[NativeOwner]
	tab_index ?int
	on_click ?ClickHandler
	on_hover ?HoverHandler
	on_toggle ?arc.Arc[ClickHandler]
	on_secondary_mouse_down ?MouseHandler
	tooltip ?TooltipBuilder
}

pub fn (item TreeViewItem) render(theme &Theme) RenderedItem {
	mut owned := item
	selected_bg := theme.element_active.opacity(0.5)
	transparent_border := theme.border.opacity(0)
	selected_border := theme.border.opacity(0.4)
	aria_label := owned.label.clone()
	root := owned.root_value
	expanded := owned.expanded_value
	selected := owned.selected_value
	if owned.disabled_value { owned.click_value = none }
	// The accessible role and state live on this element
	// because it also carries the click handler and focus, so
	// assistive technology reports a single actionable tree
	// item rather than an inert container.
	return RenderedItem{
		id: owned.id
		group_name: owned.group_value
		aria_label: aria_label
		aria_selected: selected
		aria_level: if root { 1 } else { 2 }
		aria_expanded: if root { ?bool(expanded) } else { none }
		height_rems: 28 / theme.rem_pixels
		border_color: if selected { selected_border } else { transparent_border }
		focus_visible_border: theme.border_focused
		background: if selected { ?Color(selected_bg) } else { none }
		hover_background: theme.element_hover
		label: owned.label
		label_muted: !selected
		disclosure: root
		disclosure_expanded: expanded
		indent_width_pixels: if root { 0 } else { 22 }
		indent_line_width_pixels: if root { 0 } else { 1 }
		indent_line_color: theme.border.opacity(0.5)
		nested_inner_id: if root { none } else { ?string('nested_inner_tree_view_item'.to_owned()) }
		nested_full_width: !root
		nested_flex_grow: !root
		focus_handle: owned.focus_value
		tab_index: owned.tab_value
		on_click: owned.click_value
		on_hover: owned.hover_value
		on_toggle: if root { owned.toggle_value } else { none }
		on_secondary_mouse_down: owned.secondary_value
		tooltip: owned.tooltip_value
	}
}

pub fn (item &RenderedItem) click(event &ClickEvent, mut context EventContext) bool {
	if handler := item.on_click { handler.invoke(&handler.payload, event, mut context); return true }
	return false
}
pub fn (item &RenderedItem) hover(hovered bool, mut context EventContext) bool {
	if handler := item.on_hover { handler.invoke(&handler.payload, hovered, mut context); return true }
	return false
}
pub fn (item &RenderedItem) toggle(event &ClickEvent, mut context EventContext) bool {
	if handler := item.on_toggle { callback := handler.get(); callback.invoke(&callback.payload, event, mut context); return true }
	return false
}
pub fn (item &RenderedItem) secondary_mouse_down(event &MouseDownEvent, mut context EventContext) bool {
	if !event.right { return false }
	if handler := item.on_secondary_mouse_down { handler.invoke(&handler.payload, event, mut context); return true }
	return false
}
pub fn (item &RenderedItem) open_tooltip(mut context EventContext) ?string {
	if builder := item.tooltip { return builder.build(&builder.payload, mut context) }
	return none
}

pub fn scope() string { return 'Navigation' }
pub fn description() string { return 'A hierarchical list of items that may have a parent-child relationship where children can be toggled into view by expanding or collapsing their parent item.' }

pub struct Example {
pub:
	name string
	padding_units int = 2
	width_units int = 64
	border_pixels int = 1
	border_color Color
	background Color
	items []RenderedItem
}

pub fn preview(theme &Theme) []Example {
	return [
		Example{name: 'Basic Tree View', border_color: theme.border_variant, background: theme.panel_background, items: [
			new_item('index-1', 'Tree Item Root #1').root_item(true).toggle_state(true).render(theme),
			new_item('index-2', 'Tree Item #2').render(theme), new_item('index-3', 'Tree Item #3').render(theme),
			new_item('index-4', 'Tree Item Root #2').root_item(true).render(theme),
			new_item('index-5', 'Tree Item #5').render(theme), new_item('index-6', 'Tree Item #6').render(theme)]},
		Example{name: 'Active Child', border_color: theme.border_variant, background: theme.panel_background, items: [
			new_item('index-1', 'Tree Item Root #1').root_item(true).render(theme),
			new_item('index-2', 'Tree Item #2').toggle_state(true).render(theme), new_item('index-3', 'Tree Item #3').render(theme)]},
		Example{name: 'Focused Parent', border_color: theme.border_variant, background: theme.panel_background, items: [
			new_item('index-1', 'Tree Item Root #1').root_item(true).focused(true).toggle_state(true).render(theme),
			new_item('index-2', 'Tree Item #2').render(theme), new_item('index-3', 'Tree Item #3').render(theme)]},
		Example{name: 'Focused Child', border_color: theme.border_variant, background: theme.panel_background, items: [
			new_item('index-1', 'Tree Item Root #1').root_item(true).toggle_state(true).render(theme),
			new_item('index-2', 'Tree Item #2').focused(true).render(theme), new_item('index-3', 'Tree Item #3').render(theme)]},
	]
}

pub interface Renderer { render(RenderedItem) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ RenderedItem) ! { return error('missing TreeViewItem GPUI renderer adapter') }
