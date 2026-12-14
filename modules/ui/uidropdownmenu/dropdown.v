// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/ui/src/components/dropdown_menu.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module uidropdownmenu

import sync.arc

pub enum DropdownStyle {
	solid
	outlined
	subtle
	ghost
}

pub enum ButtonStyle {
	filled
	outlined
	subtle
	transparent
}

pub enum ButtonSize {
	default_size
	small
	large
}

pub enum IconName {
	chevron_up_down
	zed_predict
	settings
}

pub enum Anchor {
	top_left
	top_right
	bottom_left
	bottom_right
}

pub fn (anchor Anchor) other_side_vertical() Anchor {
	return match anchor {
		.top_left { .bottom_left }
		.top_right { .bottom_right }
		.bottom_left { .top_left }
		.bottom_right { .top_right }
	}
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Element implements IClone {
pub:
	kind     string
	text     string
	children []Element
}

pub struct TextLabel {
pub:
	text string
}

pub struct ElementLabel {
pub:
	element Element
}

pub type LabelKind = TextLabel | ElementLabel

pub struct MenuItem implements IClone {
pub:
	label     string
	separator bool
	toggled   bool
	icon      ?IconName
	submenu   []MenuItem
}

struct MenuState {
	items    []MenuItem
	selected arc.Atomic[int]
}

// MenuEntity is the owned GPUI Entity<ContextMenu> adapter. Clones retain the
// same menu, while selection remains shared between callbacks and the caller.
pub struct MenuEntity implements IClone {
	state arc.Arc[MenuState]
}

pub fn new_menu(items []MenuItem) MenuEntity {
	state := MenuState{items, arc.new_atomic(-1)}
	return MenuEntity{arc.new(state)}
}

pub fn (menu &MenuEntity) clone() MenuEntity { return MenuEntity{menu.state.clone()} }

pub fn (menu &MenuEntity) selected() int { return menu.state.get().selected.load() }

pub fn (menu &MenuEntity) items() []MenuItem { return menu.state.get().items.clone() }

pub fn (menu &MenuEntity) select_toggled_or_first() {
	mut first := -1
	for i, item in menu.state.get().items {
		if item.separator { continue }
		if first < 0 { first = i }
		if item.toggled {
			menu.state.get().selected.store(i)
			return
		}
	}
	menu.state.get().selected.store(first)
}

pub struct PopoverMenuHandle implements IClone {
	deployed arc.Atomic[bool]
}

pub fn new_handle() PopoverMenuHandle { return PopoverMenuHandle{arc.new_atomic(false)} }

pub fn (handle &PopoverMenuHandle) clone() PopoverMenuHandle {
	return PopoverMenuHandle{handle.deployed.clone()}
}

pub fn (handle &PopoverMenuHandle) is_deployed() bool { return handle.deployed.load() }

pub fn (handle &PopoverMenuHandle) show() { handle.deployed.store(true) }

pub fn (handle &PopoverMenuHandle) hide() { handle.deployed.store(false) }

pub struct TooltipContext {
pub mut:
	requests int
}

pub type TooltipCallback = fn (mut TooltipContext) Element

pub struct DropdownMenu {
mut:
	id                     string
	label                  LabelKind
	trigger_size_value     ButtonSize
	trigger_tooltip_value  ?TooltipCallback
	trigger_icon_value     ?IconName = IconName.chevron_up_down
	style_value            DropdownStyle
	menu                   MenuEntity
	full_width_value       bool
	disabled_value         bool
	handle_value           ?PopoverMenuHandle
	attach_value           ?Anchor
	offset_value           ?Point
	tab_index_value        ?int
	aria_label_value       ?string
	aria_description_value ?string
	aria_value_value       ?string
}

pub fn new_dropdown(id string, label string, menu MenuEntity) DropdownMenu {
	return DropdownMenu{ id: id, label: TextLabel{label}, menu: menu }
}

pub fn new_with_element(id string, label Element, menu MenuEntity) DropdownMenu {
	return DropdownMenu{ id: id, label: ElementLabel{label}, menu: menu }
}

// Builder receivers consume their previous owned value, matching Rust mut self.
pub fn (self DropdownMenu) style(style DropdownStyle) DropdownMenu {
	mut result := self
	result.style_value = style
	return result
}

pub fn (self DropdownMenu) trigger_size(size ButtonSize) DropdownMenu {
	mut result := self
	result.trigger_size_value = size
	return result
}

pub fn (self DropdownMenu) trigger_tooltip(tooltip TooltipCallback) DropdownMenu {
	mut result := self
	result.trigger_tooltip_value = tooltip
	return result
}

pub fn (self DropdownMenu) trigger_icon(icon IconName) DropdownMenu {
	mut result := self
	result.trigger_icon_value = icon
	return result
}

pub fn (self DropdownMenu) full_width(full_width bool) DropdownMenu {
	mut result := self
	result.full_width_value = full_width
	return result
}

pub fn (self DropdownMenu) handle(handle PopoverMenuHandle) DropdownMenu {
	mut result := self
	result.handle_value = handle
	return result
}

/// Defines which corner of the trigger the menu lines up with. The default,
/// [`Anchor::BottomLeft`], opens the menu below the trigger with their left edges lined
/// up. Use [`Anchor::BottomRight`] to line up the right edges instead, for a trigger at
/// the right end of a row.
pub fn (self DropdownMenu) attach(attach Anchor) DropdownMenu {
	mut result := self
	result.attach_value = attach
	return result
}

/// Offsets the position of the menu by that many pixels.
pub fn (self DropdownMenu) offset(offset Point) DropdownMenu {
	mut result := self
	result.offset_value = offset
	return result
}

pub fn (self DropdownMenu) tab_index(index int) DropdownMenu {
	mut result := self
	result.tab_index_value = index
	return result
}

/// Sets the label announced by assistive technology.
/// Defaults to the trigger's visible label (typically the current value).
pub fn (self DropdownMenu) aria_label(label string) DropdownMenu {
	mut result := self
	result.aria_label_value = label
	return result
}

/// Sets the supplementary description announced by assistive technology
/// after the combobox's name, role, and value.
pub fn (self DropdownMenu) aria_description(description string) DropdownMenu {
	mut result := self
	result.aria_description_value = description
	return result
}

/// Sets the current value announced by assistive technology (the selected
/// option). Defaults to the trigger's visible text label.
pub fn (self DropdownMenu) aria_value(value string) DropdownMenu {
	mut result := self
	result.aria_value_value = value
	return result
}

pub fn (self DropdownMenu) disabled(disabled bool) DropdownMenu {
	mut result := self
	result.disabled_value = disabled
	return result
}

pub struct TriggerButton {
pub:
	id               string
	text             ?string
	element          ?Element
	aria_role        string = 'ComboBox'
	aria_label       ?string
	aria_description ?string
	aria_value       ?string
	aria_expanded    bool
	style            ButtonStyle
	icon             ?IconName
	icon_size        string = 'XSmall'
	icon_color       string = 'Muted'
	full_width       bool
	size             ButtonSize
	disabled         bool
	tab_index        ?int
	show_handle      PopoverMenuHandle
	hide_handle      PopoverMenuHandle
}

pub fn (button &TriggerButton) expand() { button.show_handle.show() }

pub fn (button &TriggerButton) collapse() { button.hide_handle.hide() }

pub struct Popover {
pub:
	id            string
	full_width    bool
	handle        PopoverMenuHandle
	trigger       TriggerButton
	tooltip       ?TooltipCallback
	attach        Anchor
	anchor        Anchor
	offset        ?Point
	menu_for_open MenuEntity
	menu_factory  MenuEntity
}

pub fn (popover &Popover) on_open() { popover.menu_for_open.select_toggled_or_first() }

pub fn (popover &Popover) menu() MenuEntity { return popover.menu_factory.clone() }

pub fn (popover &Popover) expand() {
	was_open := popover.handle.is_deployed()
	popover.trigger.expand()
	if !was_open { popover.on_open() }
}

pub fn (popover &Popover) collapse() { popover.trigger.collapse() }

pub fn (popover &Popover) click() {
	if popover.trigger.disabled { return }
	if popover.handle.is_deployed() { popover.collapse() } else { popover.expand() }
}

pub fn (popover &Popover) tooltip_view(mut cx TooltipContext) ?Element {
	if callback := popover.tooltip { return callback(mut cx) }
	return none
}

fn copy_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

pub fn (self DropdownMenu) render() Popover {
	button_style := match self.style_value {
		.solid { ButtonStyle.filled }
		.subtle { ButtonStyle.subtle }
		.outlined { ButtonStyle.outlined }
		.ghost { ButtonStyle.transparent }
	}
	// Ensure a handle exists so assistive technology can open/close the menu
	// via the Expand/Collapse accessibility actions (used by UIA on Windows
	// and AX on macOS; on Linux/AT-SPI the click action is used instead).
	handle := if provided := self.handle_value { provided.clone() } else { new_handle() }
	expanded := handle.is_deployed()
	// A combobox should announce its current value (the selected option).
	// Default to the trigger's visible text label when no explicit value
	// is provided.
	mut value := copy_string(self.aria_value_value)
	mut text := ?string(none)
	mut element := ?Element(none)
	mut icon := self.trigger_icon_value
	match self.label {
		TextLabel {
			text = self.label.text.clone()
			if value == none { value = self.label.text.clone() }
		}
		ElementLabel {
			element = self.label.element.clone()
			icon = IconName.chevron_up_down
		}
	}
	button := TriggerButton{
		id:               self.id.clone()
		text:             text
		element:          element
		aria_label:       copy_string(self.aria_label_value)
		aria_description: copy_string(self.aria_description_value)
		aria_value:       value
		aria_expanded:    expanded
		style:            button_style
		icon:             icon
		full_width:       self.full_width_value
		size:             self.trigger_size_value
		disabled:         self.disabled_value
		tab_index:        self.tab_index_value
		show_handle:      handle.clone()
		hide_handle:      handle.clone()
	}
	// When the menu opens, move the selection to the current value (or the
	// first item) so assistive technology announces a meaningful item
	// immediately, instead of focusing the bare menu container and
	// announcing only "menu". See the ARIA menu button pattern.
	attach := self.attach_value or { Anchor.bottom_left }
	return Popover{
		id:            '${self.id}/popover'
		full_width:    self.full_width_value
		handle:        handle
		trigger:       button
		tooltip:       self.trigger_tooltip_value
		attach:        attach
		anchor:        attach.other_side_vertical()
		offset:        self.offset_value
		menu_for_open: self.menu.clone()
		menu_factory:  self.menu.clone()
	}
}

pub fn scope() string { return 'Input' }

pub fn name() string { return 'DropdownMenu' }

pub fn description() string {
	return 'A dropdown menu displays a list of actions or options. A dropdown menu is always activated by clicking a trigger (or via a keybinding).'
}

pub struct PreviewExample {
pub:
	label    string
	dropdown Popover
}

pub struct PreviewGroup {
pub:
	title    string
	examples []PreviewExample
}

pub struct Preview {
pub:
	styles []string
	groups []PreviewGroup
}

pub fn preview() Preview {
	menu := new_menu([MenuItem{ label: 'Option 1' }, MenuItem{ label: 'Option 2' },
		MenuItem{ label: 'Option 3' }, MenuItem{ separator: true }, MenuItem{ label: 'Option 4' }])
	submenu := new_menu([
		MenuItem{ label: 'Toggle All Docks' },
		MenuItem{
			label:   'Editor Layout'
			submenu: [MenuItem{ label: 'Split Up' }, MenuItem{ label: 'Split Down' },
				MenuItem{ separator: true }, MenuItem{ label: 'Split Side' }]
		},
		MenuItem{ separator: true },
		MenuItem{ label: 'Project Panel' },
		MenuItem{ label: 'Outline Panel' },
		MenuItem{ separator: true },
		MenuItem{ label: 'Autofill', submenu: [MenuItem{ label: 'Contact…' },
			MenuItem{ label: 'Passwords…' }] },
		MenuItem{
			label:   'Predict'
			icon:    IconName.zed_predict
			submenu: [MenuItem{ label: 'Everywhere' }, MenuItem{ label: 'At Cursor' },
				MenuItem{ label: 'Over Here' }, MenuItem{ label: 'Over There' }]
		},
	])
	return Preview{
		styles: ['v_flex', 'gap_6']
		groups: [
			PreviewGroup{'Basic Usage', [
				PreviewExample{'Default', new_dropdown('default', 'Select an option', menu.clone()).render()},
				PreviewExample{'Full Width', new_dropdown('full-width', 'Full Width Dropdown', menu.clone()).full_width(true).render()},
			]},
			PreviewGroup{'Submenus', [PreviewExample{'With Submenus', new_dropdown('submenu', 'Submenu', submenu).render()}]},
			PreviewGroup{'Styles', [
				PreviewExample{'Outlined', new_dropdown('outlined', 'Outlined Dropdown', menu.clone()).style(.outlined).render()},
				PreviewExample{'Ghost', new_dropdown('ghost', 'Ghost Dropdown', menu.clone()).style(.ghost).render()},
			]},
			PreviewGroup{'States', [PreviewExample{'Disabled', new_dropdown('disabled', 'Disabled Dropdown', menu).disabled(true).render()}]},
		]
	}
}
