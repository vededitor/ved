// SPDX-License-Identifier: GPL-3.0-or-later
module profileselector

import modules.ui.buttonlike as ui
import sync.arc

// Typed native component recipes: Button, ListItem, HighlightedLabel,
// KeyBinding and PickerPopoverMenu are imported UI services, not new widgets.
pub enum NodeKind { empty container button label highlighted_label icon key_binding list_item picker_popover }
pub enum IdKind { none name profile_picker_item }
pub enum Anchor { none bottom_right }

pub struct PlanId implements IClone {
pub:
	kind IdKind
	text string
	index u64
}

pub struct Layout implements Copy {
pub:
	direction ui.Direction
	full_width bool
	gap_rems f32
	justify_between bool
	padding_rems f32
	padding_x_rems f32
	padding_top_rems f32
	padding_bottom_rems f32
	padding_right_rems f32
	margin_top_rems f32
	border_top_pixels f32
	border_color ?ui.Hsla
}

pub struct HoverListener implements Owned {
	index u64
	weak_picker NativeRef @[required]
}

pub struct Node implements Owned {
pub:
	kind NodeKind
	id PlanId
	profile_ids []ProfileId
	text string
	label_size ui.LabelSize
	color ui.Color
	icon_size ui.IconSize
	layout Layout
	disabled bool
	button_style ?ui.ButtonStyle
	button_full_width bool
	inset bool
	sparse_spacing bool
	selected bool
	positions []u64
	children []Node
	start_icons []Node
	end_icons []Node
	end_slot []Node
	keybindings []KeyBinding
	tooltip_text ?string
	profile_tooltip bool
	hover_listeners []HoverListener
	click_actions []Action
	picker_handles []NativeRef
	menu_handles []NativeRef
	anchor Anchor
}

fn label(text string, size ui.LabelSize, color ui.Color) Node { return Node{ kind: .label, text: text, label_size: size, color: color } }
fn icon(text string, size ui.IconSize, color ui.Color) Node { return Node{ kind: .icon, text: text, icon_size: size, color: color } }
fn named(text string) PlanId { return PlanId{ kind: .name, text: text } }

pub fn (node &Node) dispatch_click(mut host Host) {
	for action in node.click_actions { host.dispatch_action(action) }
}

pub fn (node &Node) dispatch_hover(hovered bool, mut picker ProfilePickerDelegate, mut host Host) {
	for listener in node.hover_listeners {
		if update_guard := host.try_update_picker(&listener.weak_picker) {
			if hovered { picker.hovered = listener.index }
			else if picker.hovered == ?u64(listener.index) { picker.hovered = none }
			host.notify()
			drop_owned(update_guard)
		}
	}
}

pub fn (mut selector ProfileSelector) render(theme &ui.Theme, mut host Host) Node {
	if !selector.provider.get().model_selected(mut host) { return Node{ kind: .empty } }
	if !selector.provider.get().profiles_supported(mut host) {
		return Node{ kind: .button, id: named('tools-not-supported-button'), text: 'Tools Unsupported', disabled: true, label_size: .small, color: .muted, tooltip_text: 'This model does not support tools.' }
	}
	picker := selector.ensure_picker(mut host)
	id := selector.provider.get().profile_id(mut host)
	selected_profile := if profile := host.profile_settings(&id) { profile.name.clone() } else { 'Unknown' }
	icon_name := if host.picker_is_deployed(&selector.picker_handle) { 'ChevronUp' } else { 'ChevronDown' }
	// Warn when the active profile is affected by a restricted workspace:
	// either it was downgraded to `minimal`, or it still enables tools that
	// are forbidden while restricted.
	show_warning := selector.provider.get().is_restricted(mut host) && (selector.provider.get().profile_downgraded(mut host) || restricted_forbidden_tools(&id, mut host).len > 0)
	mut start_icons := []Node{}
	if show_warning { start_icons << icon('Warning', .xsmall, .warning) }
	trigger := Node{ kind: .button, id: named('profile-selector'), text: selected_profile, label_size: .small, color: .muted, start_icons: start_icons, end_icons: [icon(icon_name, .xsmall, .muted)] }
	// The tooltip is built lazily by render_profile_tooltip with current theme
	// and action bindings, just as the native Tooltip::element closure is.
	_ = theme
	return Node{ kind: .picker_popover, picker_handles: [picker], menu_handles: [selector.picker_handle.clone()], children: [trigger], profile_tooltip: true, anchor: .bottom_right }
}

pub fn render_profile_tooltip(theme &ui.Theme, mut host Host) Node {
	mut first_children := [label('Change Profile', .default_, .default_)]
	focus := []NativeRef{}
	if binding := host.key_binding(.toggle_profile_selector, &focus) {
		first_children << Node{ kind: .key_binding, keybindings: [binding] }
	}
	first := Node{ kind: .container, layout: Layout{ direction: .row, gap_rems: 0.25, justify_between: true }, children: first_children }
	mut second_children := [label('Cycle Through Profiles', .default_, .default_)]
	if binding := host.key_binding(.cycle_mode_selector, &focus) {
		second_children << Node{ kind: .key_binding, keybindings: [binding] }
	}
	second := Node{ kind: .container, layout: Layout{ direction: .row, gap_rems: 0.25, justify_between: true, padding_top_rems: 0.25, border_top_pixels: 1, border_color: theme.border_variant }, children: second_children }
	return Node{ kind: .container, layout: Layout{ direction: .column, gap_rems: 0.25 }, children: [first, second] }
}

pub fn (picker &ProfilePickerDelegate) render_match(index u64, selected bool, theme &ui.Theme, mut host Host) ?Node {
	if index >= u64(picker.filtered_entries.len) { return none }
	entry := &picker.filtered_entries[int(index)]
	if entry.kind == .header {
		layout := if index > 0 {
			Layout{ padding_x_rems: 0.625, padding_bottom_rems: 0.125, margin_top_rems: 0.375, padding_top_rems: 0.5, border_top_pixels: 1, border_color: theme.border_variant }
		} else { Layout{ padding_x_rems: 0.625, padding_bottom_rems: 0.125 } }
		return Node{ kind: .container, layout: layout, children: [label(entry.header.clone(), .xsmall, .muted)] }
	}
	if entry.candidate_index >= u64(picker.candidates.len) { return none }
	candidate := &picker.candidates[int(entry.candidate_index)]
	active_id := picker.provider.get().profile_id(mut host)
	is_active := active_id.equals(&candidate.id)
	has_documentation := documentation(candidate) != none
	has_warning := picker.provider.get().is_restricted(mut host) && restricted_forbidden_tools(&candidate.id, mut host).len > 0
	// The warning details are merged into the documentation aside,
	// so hovering either the row or the icon shows a single popup.
	mut hover_listeners := []HoverListener{}
	if has_documentation || has_warning { hover_listeners << HoverListener{ index: index, weak_picker: host.weak_picker() } }
	mut end_slot := []Node{}
	if is_active || has_warning {
		mut icons := []Node{}
		if has_warning { icons << icon('Warning', .small, .warning) }
		if is_active { icons << icon('Check', .default_, .accent) }
		end_slot << Node{ kind: .container, layout: Layout{ direction: .row, gap_rems: 0.25, padding_right_rems: 0.5 }, children: icons }
	}
	item := Node{ kind: .list_item, profile_ids: [candidate.id.clone()], inset: true, sparse_spacing: true, selected: selected, children: [Node{ kind: .highlighted_label, text: candidate.name.clone(), positions: entry.positions.clone() }], end_slot: end_slot }
	return Node{ kind: .container, id: PlanId{ kind: .profile_picker_item, index: index, text: 'profile-picker-item' }, hover_listeners: hover_listeners, children: [item] }
}

pub struct AsideCapture {
	description ?string
	forbidden_tools []string
}

pub struct DocumentationAside implements IClone {
pub:
	side DocumentationSide
	capture arc.Arc[AsideCapture] @[required]
}

pub fn (picker &ProfilePickerDelegate) documentation_aside(mut host Host) ?DocumentationAside {
	index := picker.hovered or { return none }
	if index >= u64(picker.filtered_entries.len) { return none }
	entry := &picker.filtered_entries[int(index)]
	if entry.kind == .header || entry.candidate_index >= u64(picker.candidates.len) { return none }
	candidate := &picker.candidates[int(entry.candidate_index)]
	description := documentation(candidate)
	forbidden := if picker.provider.get().is_restricted(mut host) { restricted_forbidden_tools(&candidate.id, mut host) } else { []string{} }
	// Nothing to show: no description and no restricted-tool warning.
	if description == none && forbidden.len == 0 { return none }
	return DocumentationAside{ side: host.documentation_side(), capture: arc.new(AsideCapture{ description: description, forbidden_tools: forbidden }) }
}

pub fn (aside &DocumentationAside) render(theme &ui.Theme) Node {
	data := aside.capture.get()
	mut children := []Node{}
	if description := data.description { children << label(description.clone(), .default_, .default_) }
	if data.forbidden_tools.len > 0 {
		if data.description != none { children << Node{ kind: .container, layout: Layout{ border_top_pixels: 1, border_color: theme.border_variant } } }
		heading := Node{ kind: .container, layout: Layout{ direction: .row, gap_rems: 0.25 }, children: [icon('Warning', .xsmall, .warning), label('Disabled in Restricted Mode', .small, .default_)] }
		mut warning_children := [heading]
		for tool in data.forbidden_tools { warning_children << label('• ${tool}', .small, .muted) }
		children << Node{ kind: .container, layout: Layout{ direction: .column, gap_rems: 0.125 }, children: warning_children }
	}
	return Node{ kind: .container, layout: Layout{ direction: .column, gap_rems: 0.375 }, children: children }
}

pub fn (picker &ProfilePickerDelegate) documentation_aside_index() ?u64 { return picker.hovered }

pub fn (picker &ProfilePickerDelegate) render_footer(theme &ui.Theme, mut host Host) ?Node {
	focus := [picker.focus.clone()]
	is_restricted := picker.provider.get().is_restricted(mut host)
	mut keybindings := []KeyBinding{}
	if binding := host.key_binding(.manage_profiles, &focus) {
		keybindings << KeyBinding{ keystrokes: binding.keystrokes.clone(), native: binding.native.clone(), size_rems: f32(12.0 / 16.0) }
	}
	configure := Node{ kind: .button, id: named('configure'), text: 'Configure', button_full_width: true, button_style: ui.ButtonStyle{ kind: .outlined }, keybindings: keybindings, click_actions: [.manage_profiles] }
	row_layout := Layout{ direction: .row, full_width: true, border_top_pixels: 1, border_color: theme.border_variant, padding_rems: 0.375 }
	mut rows := [Node{ kind: .container, layout: row_layout, children: [configure] }]
	if is_restricted {
		restricted := Node{ kind: .button, id: named('restricted-mode'), text: 'Restricted Mode', button_full_width: true, button_style: ui.ButtonStyle{ kind: .tinted, tint: .warning }, color: .warning, start_icons: [icon('Warning', .small, .warning)], tooltip_text: 'Some tools are disabled. Click to review trust settings.', click_actions: [.toggle_worktree_security] }
		rows << Node{ kind: .container, layout: row_layout, children: [restricted] }
	}
	return Node{ kind: .container, layout: Layout{ direction: .column, full_width: true }, children: rows }
}

pub fn (selector &ProfileSelector) picker_render_match(index u64, selected bool, theme &ui.Theme, mut host Host) ?Node {
	if selector.pickers.len == 0 { return none }
	return selector.pickers[0].delegate.render_match(index, selected, theme, mut host)
}
pub fn (selector &ProfileSelector) picker_documentation_aside(mut host Host) ?DocumentationAside {
	if selector.pickers.len == 0 { return none }
	return selector.pickers[0].delegate.documentation_aside(mut host)
}
pub fn (selector &ProfileSelector) picker_render_footer(theme &ui.Theme, mut host Host) ?Node {
	if selector.pickers.len == 0 { return none }
	return selector.pickers[0].delegate.render_footer(theme, mut host)
}
pub fn (mut selector ProfileSelector) picker_hover(node &Node, hovered bool, mut host Host) {
	if selector.pickers.len > 0 { node.dispatch_hover(hovered, mut selector.pickers[0].delegate, mut host) }
}
