// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/picker/src/footer.rs.
module picker

pub enum PickerActionKind {
	entry
	header
	separator
}

/// Line in the Actions menu on the default footer.
pub struct PickerAction implements IClone {
pub:
	kind PickerActionKind
	label string
	action Action
	// A host action can carry retained native payloads instead of a picker command.
	objects []Object
pub mut:
	checked ?bool
}

pub fn button(label string, action Action) PickerAction {
	return PickerAction{label: label, action: action}
}

/// A non-clickable section title.
pub fn header(label string) PickerAction {
	return PickerAction{kind: .header, label: label}
}

/// A divider between groups of entries.
pub fn separator() PickerAction {
	return PickerAction{kind: .separator}
}

/// Make it possible to turn the previous item on and off
pub fn (item PickerAction) toggled(value bool) PickerAction {
	mut result := item
	if result.kind == .entry { result.checked = value }
	return result
}

fn (item &PickerAction) add_to_menu(mut menu Element, builder &Binding) {
	match item.kind {
		.header { menu.children << Element{kind: .menu_header, text: item.label.clone()} }
		.separator { menu.children << Element{kind: .divider} }
		.entry {
			handler := Binding{
				kind: .menu_action
				view: builder.view.clone()
				backend: builder.backend.clone()
				focus: [builder.focus[0].clone()]
				items: [item.clone()]
			}
			menu.children << Element{
				kind: .menu_entry
				text: item.label.clone()
				selected: item.checked or { false }
				style: Style{toggle_at_end: item.checked != none}
				bindings: [handler]
			}
		}
	}
}

fn (builder &Binding) build_menu() !Element {
	if builder.focus.len != 1 { return error('picker actions menu requires a focus handle') }
	mut menu := Element{kind: .context_menu, objects: [builder.focus[0].clone()]}
	for i in 0 .. builder.items.len {
		builder.items[i].add_to_menu(mut menu, builder)
	}
	return menu
}

// Expose the associated command for menu shortcut lookup without consuming the handler.
pub fn (handler &Binding) menu_command() ?PickerAction {
	if handler.kind != .menu_action || handler.items.len != 1 { return none }
	return handler.items[0].clone()
}

fn (handler &Binding) dispatch_menu_action() ! {
	if handler.items.len != 1 || handler.focus.len != 1 {
		return error('picker menu entry requires an action and focus handle')
	}
	item := &handler.items[0]
	focus := handler.focus[0].raw()
	if item.checked != none {
		handler.backend.call(NativeCall{op: .focus, object: focus})!
	}
	if item.objects.len > 0 {
		handler.backend.call(NativeCall{op: .dispatch_menu_action, object: focus,
			action: item.action, objects: item.objects.clone()})!
	} else if view := handler.view.upgrade() {
		defer { drop_owned(view) }
		view.dispatch_action(item.action, false)!
	}
}

pub fn (view &Picker) render_footer() ![]Element {
	custom := view.delegate().render_footer(view)!
	if custom.len > 0 { return custom }
	return view.render_default_footer()
}

fn (view &Picker) render_default_footer() ![]Element {
	actions := view.delegate().actions_menu(view)!
	has_preview := view.preview_layout() != none
	if !has_preview && actions.len == 0 { return []Element{} }
	focus := view.focus_handle()!
	defer { drop_owned(focus) }
	mut footer := Element{
		kind: .hflex
		style: Style{full_width: true, padding_rem: 0.375, justify_between: true,
			border_top_1: true, border_variant: true}
	}
	if has_preview { footer.children << view.render_preview_controls(&focus)! }
	if actions.len > 0 { footer.children << view.render_actions_button(actions, &focus)! }
	return [footer]
}

fn (view &Picker) footer_trigger(id string, label string, action Action, focus &Object, style Style) !Element {
	key := view.object(NativeCall{op: .key_binding, object: focus.raw(), action: action})!
	mut click := view.binding(.footer_click, 0)
	click.action = action
	return Element{
		kind: .button
		id: id
		text: label
		style: style
		children: [Element{kind: .key_binding, style: Style{key_size_px: 12}, objects: [key]}]
		bindings: [click]
	}
}

fn (view &Picker) layout_button(id string, icon string, selected bool, action Action, focus &Object) Element {
	mut click := view.binding(.footer_click, 0)
	click.action = action
	mut tooltip := view.binding(.footer_tooltip, 0)
	tooltip.action = action
	tooltip.focus << focus.clone()
	return Element{kind: .icon_button, id: id, text: icon, selected: selected,
		style: Style{small_icon: true}, bindings: [click, tooltip]}
}

fn (binding &Binding) footer_tooltip() !Element {
	if binding.focus.len != 1 { return error('picker preview tooltip requires a focus handle') }
	mut reply := binding.backend.call(NativeCall{op: .key_binding,
		object: binding.focus[0].raw(), action: binding.action})!
	defer { drop_owned(reply) }
	key := take_object(mut reply, 'preview tooltip')!
	label := if binding.action == .set_preview_below { 'Preview Below' } else { 'Preview to the Right' }
	return Element{kind: .hflex, children: [Element{kind: .label, text: label},
		Element{kind: .key_binding, objects: [key]}]}
}

fn (view &Picker) render_preview_controls(focus &Object) !Element {
	layout := view.preview_layout() or { PreviewLayout.hidden }
	visible := layout != .hidden
	split := if view.is_auto_vertical()! { 'DiffSplitAuto' } else { 'DiffSplit' }
	trigger := view.footer_trigger('picker-preview-toggle', 'Preview', .toggle_preview,
		focus, Style{accent: visible})!
	mut controls := Element{kind: .hflex, children: [trigger]}
	if visible {
		controls.children << Element{kind: .divider, style: Style{vertical: true, margin_x_rem: 0.25}}
		controls.children << view.layout_button('picker-preview-below', 'DiffUnified',
			layout == .below, .set_preview_below, focus)
		controls.children << view.layout_button('picker-preview-right', split,
			layout == .right, .set_preview_right, focus)
	}
	return controls
}

fn (view &Picker) render_actions_button(actions []PickerAction, focus &Object) !Element {
	trigger := view.footer_trigger('picker-actions-trigger', 'Actions…', .toggle_actions_menu,
		focus, Style{selected_tinted_accent: true})!
	mut builder := view.binding(.build_menu, 0)
	builder.focus << focus.clone()
	builder.items = actions
	return Element{
		kind: .popover_menu
		id: 'picker-actions-menu'
		style: Style{attach_top_right: true, anchor_bottom_right: true, offset_px: Point{y: -2}}
		objects: [view.menu_object()]
		children: [trigger]
		bindings: [builder]
	}
}
