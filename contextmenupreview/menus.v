// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenupreview

fn label(text string, color Color, small bool) Element {
	return Element{ kind: .label, text: text, style: Style{ color: color, small: small } }
}

fn icon(name string, color Color, small bool) Element {
	return Element{ kind: .icon, text: name, style: Style{ color: color, small: small } }
}

fn header(text string) MenuItem { return MenuItem{ kind: .header, text: text } }

fn separator() MenuItem { return MenuItem{ kind: .separator } }

fn entry(text string, preview &MenuPreview, operation Operation) MenuItem {
	return MenuItem{ kind: .entry, text: text, handlers: [handler(preview, operation, '')] }
}

fn submenu(text string, preview &MenuPreview, kind BuilderKind) MenuItem {
	return MenuItem{ kind: .submenu, text: text, submenus: [Builder{ preview: preview.clone(), kind: kind }] }
}

pub fn filter_entries(menu Menu, preview &MenuPreview) Menu {
	mut result := menu
	append_filters(mut result, preview)
	return result
}

fn append_filters(mut menu Menu, preview &MenuPreview) {
	values := preview.values()
	menu.keep_open_on_confirm = true
	menu.items << header('Confirmed ${values.confirmations} times')
	menu.items << MenuItem{ kind: .entry, text: 'Include archived', toggle: Toggle{ position: .start, checked: values.archived }, handlers: [handler(preview, .toggle_archived, '')] }
	menu.items << MenuItem{ kind: .entry, text: 'Archived-only option', disabled: !values.archived, handlers: [handler(preview, .no_op, '')] }
	menu.items << separator()
	menu.items << MenuItem{ kind: .custom_entry, handlers: [handler(preview, .no_op, '')], custom_content: [Element{ kind: .h_flex, style: Style{ width_full: true, gap: 3, justify_between: true }, children: [
		label('Custom counter row', .default_, false),
		label(values.confirmations.str(), .muted, false),
	] }] }
}

pub fn build_menu(menu Menu, preview &MenuPreview) Menu {
	mut result := menu
	append_main(mut result, preview)
	return result
}

fn append_main(mut menu Menu, preview &MenuPreview) {
	match preview.example() {
		.standard {
			menu.focus_owners << preview.focus()
			menu.items << header('Commands')
			menu.items << MenuItem{ kind: .action, text: 'Dispatch preview action', action_name: 'context_menu_preview::PreviewAction' }
			menu.items << MenuItem{ kind: .entry, text: 'Disabled command', disabled: true, handlers: [handler(preview, .no_op, '')] }
			menu.items << MenuItem{ kind: .label, text: 'This label is not selectable' }
			menu.items << separator()
			menu.items << submenu('Ordinary submenu', preview, .ordinary)
			menu.items << MenuItem{ kind: .submenu, text: 'Disabled submenu', disabled: true, submenus: [Builder{ preview: preview.clone(), kind: .disabled }] }
			menu.items << entry('Last command', preview, .no_op)
		}
		.persistent { append_filters(mut menu, preview) }
		.submenu {
			menu.items << MenuItem{ kind: .submenu, text: 'Filters', icon: 'Filter', submenus: [Builder{ preview: preview.clone(), kind: .filters }] }
			menu.items << entry('Parent command', preview, .no_op)
		}
		.removal {
			menu.items << submenu('Active filters', preview, .removal)
			menu.items << entry('Parent command', preview, .no_op)
		}
		.parent_refresh {
			values := preview.values()
			menu.keep_open_on_confirm = false
			menu.items << entry('Before filters', preview, .no_op)
			if values.trigger_moved { menu.items << entry('Inserted neighbor', preview, .no_op) }
			if values.trigger_state != .removed {
				disabled := values.trigger_state == .disabled
				color := if disabled { Color.disabled } else { Color.muted }
				menu.items << MenuItem{ kind: .submenu, id: 'filters', text: 'Filters (${values.confirmations} changes)', disabled: disabled, submenus: [Builder{ preview: preview.clone(), kind: .parent_filters }], custom_trigger: [Element{ kind: .h_flex, style: Style{ width_full: true, gap: 3, justify_between: true }, children: [
					label('Filters', if disabled { Color.disabled } else { Color.default_ }, false),
					Element{ kind: .h_flex, style: Style{ gap: 1 }, children: [
						label('${values.confirmations} changes', color, false),
						icon('ChevronRight', color, true),
					] },
				] }] }
			}
			menu.items << entry('After filters', preview, .no_op)
		}
		.nested { menu.items << submenu('Filters', preview, .nested_status) }
		.content { append_content(mut menu, preview) }
		.placement {
			menu.items << header('Window edges')
			menu.items << entry('First command', preview, .no_op)
			menu.items << submenu('Open toward available space', preview, .placement)
			menu.items << entry('Last command', preview, .no_op)
		}
	}
}

fn build_submenu(menu Menu, builder &Builder) Menu {
	mut result := menu
	append_submenu(mut result, builder)
	return result
}

fn append_submenu(mut menu Menu, builder &Builder) {
	preview := &builder.preview
	match builder.kind {
		.ordinary { menu.items << entry('Run child command', preview, .no_op) }
		.disabled { menu.items << MenuItem{ kind: .label, text: 'This submenu should not open' } }
		.removal {
			values := preview.values()
			menu.keep_open_on_confirm = true
			menu.items << header('${values.filters.len} remaining')
			menu.items << MenuItem{ kind: .label, text: 'Select a filter to remove it' }
			for filter in &values.filters {
				menu.items << MenuItem{ kind: .entry, text: filter.clone(), toggle: Toggle{ position: .end, checked: true }, handlers: [handler(preview, .remove_filter, filter.clone())] }
			}
		}
		.parent_filters {
			append_filters(mut menu, preview)
			menu.rebuild_parent_on_confirm = true
			menu.items << separator()
			menu.items << entry('Move trigger', preview, .move_trigger)
			menu.items << entry('Disable trigger', preview, .disable_trigger)
			menu.items << entry('Remove trigger', preview, .remove_trigger)
		}
		.nested_status {
			menu.items << submenu('Status', preview, .filters)
			menu.items << entry('Intermediate command', preview, .no_op)
		}
		.placement {
			menu.items << entry('Submenu command', preview, .no_op)
			menu.items << entry('Another submenu command', preview, .no_op)
		}
		.main { append_main(mut menu, preview) }
		.filters { append_filters(mut menu, preview) }
	}
}

fn append_content(mut menu Menu, preview &MenuPreview) {
	menu.items << header('Content variants')
	menu.items << MenuItem{ kind: .entry, text: 'Leading colored icon', icon: 'Filter', icon_color: .accent, handlers: [handler(preview, .no_op, '')] }
	menu.items << MenuItem{ kind: .entry, text: 'Trailing icon', icon: 'ArrowUpRight', icon_position: .end, handlers: [handler(preview, .no_op, '')] }
	menu.items << MenuItem{ kind: .entry, text: 'Checked option', toggle: Toggle{ position: .end, checked: true }, handlers: [handler(preview, .no_op, '')] }
	menu.items << separator()
	menu.items << MenuItem{ kind: .entry, text: 'Documentation on the right', documentation: [Documentation{ side: .right, element: Element{ kind: .v_flex, style: Style{ padding: 3, gap: 1 }, children: [
		label('Documentation aside', .default_, false),
		label('Shown on hover or keyboard selection.', .default_, true),
	] } }], handlers: [handler(preview, .no_op, '')] }
	menu.items << MenuItem{ kind: .entry, text: 'Disabled with documentation', disabled: true, documentation: [Documentation{ side: .left, element: Element{ kind: .div, style: Style{ padding: 3 }, children: [label('Unavailable, but still explains why.', .default_, false)] } }] }
	menu.items << MenuItem{ kind: .custom_row, custom_content: [label('Non-selectable custom row', .muted, true)] }
	menu.items << MenuItem{ kind: .custom_entry, custom_content: [Element{ kind: .h_flex, style: Style{ gap: 2 }, children: [
		icon('Check', .success, false),
		label('Selectable custom row', .default_, false),
	] }], handlers: [handler(preview, .no_op, '')] }
	menu.items << separator()
	menu.end_slot_action = true
	menu.items << MenuItem{ kind: .entry, text: 'Always-visible end slot', handlers: [handler(preview, .no_op, '')], end_slot_icon: 'Settings', end_slot_title: 'Secondary action', end_slot_handlers: [handler(preview, .no_op, '')] }
	menu.items << MenuItem{ kind: .entry, text: 'Hover-only end slot', handlers: [handler(preview, .no_op, '')], end_slot_icon: 'Settings', end_slot_title: 'Secondary action', end_slot_handlers: [handler(preview, .no_op, '')], end_slot_on_hover: true }
}
