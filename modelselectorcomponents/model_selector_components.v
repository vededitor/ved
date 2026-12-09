// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/language_model_selector/src/model_selector_components.rs.
module modelselectorcomponents

import sync.arc

pub enum Color {
	default_color
	accent
	disabled
	muted
}

pub enum IconKind {
	name
	external_svg
}

pub struct ModelIcon implements IClone {
pub:
	kind IconKind
	value string
}

pub struct ClickEvent {
pub:
	button int
	click_count int
}

// The UI2 host owns native focus/dispatch resources; action data remains owned by V.
pub struct Action implements IClone {
pub:
	name string
	payload string
}

pub struct FocusResource implements Drop {
	id u64
	release fn (u64) @[required]
}

pub fn (mut resource FocusResource) drop() { resource.release(resource.id) }

pub struct FocusHandle implements IClone {
	resource arc.Arc[FocusResource]
}

pub fn new_focus_handle(id u64, release fn (u64)) FocusHandle {
	return FocusHandle{resource: arc.new(FocusResource{id: id, release: release})}
}

pub fn (handle &FocusHandle) id() u64 { return handle.resource.get().id }

pub interface FavoriteHandler {
	on_click(&ClickEvent, mut Ui2Runtime) !
}

pub struct KeyBindingResult {
pub:
	value ?string
}

pub interface Ui2Runtime {
mut:
	key_binding(&Action, ?u64) !KeyBindingResult
	dispatch_action(Action) !
	show_header(RenderedHeader) !
	show_list_item(RenderedListItem) !
	show_footer(RenderedFooter) !
	show_tooltip(RenderedTooltip) !
}

// A disconnected UI2 host reports missing integration instead of dropping actions.
pub struct MissingUi2Runtime {}

pub fn (mut host MissingUi2Runtime) key_binding(_ &Action, _ ?u64) !KeyBindingResult {
	return error('missing ui2 key-binding adapter')
}

pub fn (mut host MissingUi2Runtime) dispatch_action(_ Action) ! {
	return error('missing ui2 action-dispatch adapter')
}

pub fn (mut host MissingUi2Runtime) show_header(_ RenderedHeader) ! {
	return error('missing ui2 model-selector header renderer')
}

pub fn (mut host MissingUi2Runtime) show_list_item(_ RenderedListItem) ! {
	return error('missing ui2 model-selector list-item renderer')
}

pub fn (mut host MissingUi2Runtime) show_footer(_ RenderedFooter) ! {
	return error('missing ui2 model-selector footer renderer')
}

pub fn (mut host MissingUi2Runtime) show_tooltip(_ RenderedTooltip) ! {
	return error('missing ui2 model-selector tooltip renderer')
}

pub struct ModelSelectorHeader implements Owned {
	title string
	has_border bool
}

pub struct RenderedHeader {
pub:
	title string
	label_size string = 'xsmall'
	label_color Color = .muted
	padding_x f32 = 2
	padding_bottom f32 = 1
	margin_top f32
	padding_top f32
	border_top f32
	border_color string = 'border_variant'
}

pub fn new_header(title string, has_border bool) ModelSelectorHeader {
	return ModelSelectorHeader{title: title, has_border: has_border}
}

pub fn (header ModelSelectorHeader) render() RenderedHeader {
	return RenderedHeader{
		title: header.title
		margin_top: if header.has_border { f32(1) } else { f32(0) }
		padding_top: if header.has_border { f32(2) } else { f32(0) }
		border_top: if header.has_border { f32(1) } else { f32(0) }
	}
}

pub struct ModelSelectorListItem implements Owned {
mut:
	index int
	title string
	icon_value ?ModelIcon
	selected bool
	focused bool
	latest bool
	favorite bool
	disabled_reason ?string
	favorite_handler ?FavoriteHandler
	cost ?string
}

pub struct Chip {
pub:
	text string
	tooltip ?string
}

pub struct RenderedListItem implements Owned {
pub:
	index int
	title string
	icon ?ModelIcon
	icon_color Color
	icon_size string = 'small'
	label_color Color
	truncate bool = true
	inset bool = true
	spacing string = 'sparse'
	toggle_state bool
	disabled bool
	tooltip ?string
	content_full_width bool = true
	content_gap f32 = 1.5
	latest_chip ?Chip
	cost_chip ?Chip
	end_slot_padding_right f32 = 2
	end_slot_gap f32 = 1.5
	selected_check bool
	selected_check_color Color = .accent
	disabled_info bool
	disabled_info_color Color = .muted
	hover_slot_enabled bool
	hover_slot_padding_right f32 = 1.5
	favorite_button_id string
	favorite_icon string
	favorite_color Color
	favorite_tooltip string
	favorite_layer string = 'elevated_surface'
	favorite_icon_size string = 'small'
	favorite_handler ?FavoriteHandler
}

pub fn new_list_item(index int, title string) ModelSelectorListItem {
	return ModelSelectorListItem{index: index, title: title}
}

pub fn (item ModelSelectorListItem) icon(name string) ModelSelectorListItem {
	mut next := item
	next.icon_value = ModelIcon{kind: .name, value: name}
	return next
}

pub fn (item ModelSelectorListItem) icon_path(path string) ModelSelectorListItem {
	mut next := item
	next.icon_value = ModelIcon{kind: .external_svg, value: path}
	return next
}

pub fn (item ModelSelectorListItem) is_selected(value bool) ModelSelectorListItem {
	mut next := item
	next.selected = value
	return next
}

pub fn (item ModelSelectorListItem) disabled(value ?string) ModelSelectorListItem {
	mut next := item
	next.disabled_reason = value
	return next
}

pub fn (item ModelSelectorListItem) is_focused(value bool) ModelSelectorListItem {
	mut next := item
	next.focused = value
	return next
}

pub fn (item ModelSelectorListItem) is_latest(value bool) ModelSelectorListItem {
	mut next := item
	next.latest = value
	return next
}

pub fn (item ModelSelectorListItem) is_favorite(value bool) ModelSelectorListItem {
	mut next := item
	next.favorite = value
	return next
}

pub fn (item ModelSelectorListItem) on_toggle_favorite(handler FavoriteHandler) ModelSelectorListItem {
	mut next := item
	next.favorite_handler = handler
	return next
}

pub fn (item ModelSelectorListItem) cost_info(value ?string) ModelSelectorListItem {
	mut next := item
	next.cost = value
	return next
}

pub fn (item ModelSelectorListItem) render() RenderedListItem {
	is_disabled := item.disabled_reason != none
	icon_color := if item.selected { Color.accent } else if is_disabled { Color.disabled } else { Color.muted }
	mut cost_chip := ?Chip(none)
	if cost := item.cost {
		tooltip := if cost.ends_with('×') {
			'Cost Multiplier: ${cost}'
		} else if cost.contains('$') {
			'Cost per Million Tokens: ${cost}'
		} else {
			'Cost: ${cost}'
		}
		cost_chip = Chip{text: cost.clone(), tooltip: tooltip}
	}
	return RenderedListItem{
		index: item.index
		title: item.title
		icon: item.icon_value
		icon_color: icon_color
		label_color: if is_disabled { Color.disabled } else { Color.default_color }
		toggle_state: item.focused
		disabled: is_disabled
		tooltip: item.disabled_reason
		latest_chip: if item.latest { ?Chip(Chip{text: 'Latest'}) } else { none }
		cost_chip: cost_chip
		selected_check: item.selected
		disabled_info: is_disabled
		hover_slot_enabled: !is_disabled
		favorite_button_id: 'toggle-favorite:${item.index}'
		favorite_icon: if item.favorite { 'star_filled' } else { 'star' }
		favorite_color: if item.favorite { Color.accent } else { Color.default_color }
		favorite_tooltip: if item.favorite { 'Unfavorite Model' } else { 'Favorite Model' }
		favorite_handler: if !is_disabled { item.favorite_handler } else { none }
	}
}

pub fn (item &RenderedListItem) click_favorite(event &ClickEvent, mut host Ui2Runtime) ! {
	if item.disabled { return }
	if handler := item.favorite_handler {
		handler.on_click(event, mut host)!
	}
}

pub struct ModelSelectorFooter implements Owned {
	action Action
	focus_handle FocusHandle
}

pub struct RenderedFooter implements Owned {
pub:
	action Action
	focus_handle FocusHandle
	id string = 'configure'
	label string = 'Configure'
	full_width bool = true
	padding f32 = 1.5
	border_top f32 = 1
	border_color string = 'border_variant'
	style string = 'outlined'
	key_binding ?string
	key_binding_size_px f32 = 12
}

pub fn new_footer(action Action, focus_handle FocusHandle) ModelSelectorFooter {
	return ModelSelectorFooter{action: action, focus_handle: focus_handle}
}

pub fn (footer ModelSelectorFooter) render(mut host Ui2Runtime) !RenderedFooter {
	binding := host.key_binding(&footer.action, footer.focus_handle.id())!
	return RenderedFooter{action: footer.action, focus_handle: footer.focus_handle, key_binding: binding.value}
}

pub fn (footer &RenderedFooter) click(mut host Ui2Runtime) ! {
	host.dispatch_action(footer.action.clone())!
}

pub struct ModelSelectorTooltip implements Owned {
mut:
	cycle_row bool = true
}

pub struct TooltipRow {
pub:
	label string
	key_binding ?string
	gap f32 = 2
	justify_between bool = true
	padding_top f32
	border_top f32
	border_color string = 'border_variant'
}

pub struct RenderedTooltip {
pub:
	gap f32 = 1
	change_model TooltipRow
	cycle_favorites ?TooltipRow
}

pub fn new_tooltip() ModelSelectorTooltip { return ModelSelectorTooltip{} }

pub fn (tooltip ModelSelectorTooltip) show_cycle_row(show bool) ModelSelectorTooltip {
	mut next := tooltip
	next.cycle_row = show
	return next
}

pub fn (tooltip ModelSelectorTooltip) render(mut host Ui2Runtime) !RenderedTooltip {
	toggle := Action{name: 'agent::ToggleModelSelector'}
	toggle_binding := host.key_binding(&toggle, none)!
	mut cycle_row := ?TooltipRow(none)
	if tooltip.cycle_row {
		cycle := Action{name: 'agent::CycleFavoriteModels'}
		cycle_binding := host.key_binding(&cycle, none)!
		cycle_row = TooltipRow{label: 'Cycle Favorite Models', key_binding: cycle_binding.value, padding_top: 1, border_top: 1}
	}
	return RenderedTooltip{
		change_model: TooltipRow{label: 'Change Model', key_binding: toggle_binding.value}
		cycle_favorites: cycle_row
	}
}
