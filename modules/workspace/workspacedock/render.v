// SPDX-License-Identifier: GPL-3.0-or-later
module workspacedock

import strconv

pub struct KeyContext implements Owned {
pub:
	platform_os string
	identifiers []string
}

pub struct ResizeHandlePlan {
pub:
	id                        string = 'resize-handle'
	position                  DockPosition
	anchor_side               string
	offset                    f32  = -3
	thickness                 f32  = resize_handle_size
	full_cross_axis           bool = true
	absolute                  bool = true
	deferred                  bool = true
	occludes                  bool = true
	cursor                    string
	stop_drag_propagation     bool = true
	stop_left_mouse_down      bool = true
	double_click_resets_sizes bool = true
}

pub struct DockRenderPlan implements Owned {
pub:
	id                  string = 'dock-panel'
	context             KeyContext
	focus               FocusHandle
	focus_follows_mouse bool
	visible             bool
	fill_width          bool
	fill_height         bool
	direction           Axis
	background_role     string
	border_role         string
	border_side         string
	border_width        f32
	overflow_hidden     bool
	child_cached        bool
	child_vertical_flex bool
	panels              []AnyView
	resize_handles      []ResizeHandlePlan
}

pub fn (d &Dock) render() DockRenderPlan {
	context := d.dispatch_context()
	entry := d.visible_entry() or { return DockRenderPlan{ context: context, focus: d.focus } }
	mut handles := []ResizeHandlePlan{}
	if d.resizable() {
		handles << ResizeHandlePlan{
			position:    d.dock_position
			anchor_side: match d.dock_position {
				.left { 'right' }
				.bottom { 'top' }
				.right { 'left' }
			}
			cursor:      if d.dock_position == .bottom { 'row-resize' } else { 'col-resize' }
		}
	}
	// Width and height are always set on the workspace wrapper in
	// render_dock, so fill whatever space the wrapper provides.
	return DockRenderPlan{
		context:             context
		focus:               d.focus
		visible:             true
		focus_follows_mouse: d.environment.settings().focus_follows_mouse
		fill_width:          true
		fill_height:         true
		direction:           d.dock_position.axis()
		background_role:     'panel_background'
		border_role:         'border'
		border_side:         match d.dock_position {
			.left { 'right' }
			.bottom { 'top' }
			.right { 'left' }
		}
		border_width:        1
		overflow_hidden:     true
		child_cached:        true
		child_vertical_flex: true
		panels:              [entry.panel.to_any()]
		resize_handles:      handles
	}
}

pub struct PanelButtons implements Owned, Drop {
mut:
	dock                  DockHandle
	settings_subscription Subscription
}

pub fn new_panel_buttons(dock DockHandle) PanelButtons {
	env := dock.owner.get().dock.environment.clone()
	id := dock.owner.get().dock.entity_id
	host := env.owner.get()
	host.api.detach(&host.resource, env.subscribe(.buttons_observe, id, []PanelHandle{}))
	sub := env.subscribe(.settings, id, []PanelHandle{})
	return PanelButtons{ dock: dock, settings_subscription: sub }
}

@[markused]
fn (mut b PanelButtons) drop() {
	b.settings_subscription.drop()
	b.dock.drop()
}

pub struct ButtonPlan implements Owned {
pub:
	name               string
	icon               string
	icon_tooltip       string
	tooltip            string
	active             bool
	icon_label         []string
	focus              FocusHandle
	action             Action
	menu_anchor        Anchor
	menu_attach        Anchor
	dock_position      DockPosition
	supports_flexible  bool
	currently_flexible bool
	panel              PanelHandle
	dock               DockHandle
	workspace          WeakWorkspace
	environment        Environment
}

pub struct TriggerPlan implements Owned {
pub:
	id_name         string
	id_active       u64
	icon_size       string = 'small'
	toggled         bool
	tab_index       int
	aria_label      string
	tooltip_enabled bool
	badge           ?u64
}

pub fn (button &ButtonPlan) trigger(menu_active bool) TriggerPlan {
	// Include active state in element ID to invalidate the cached
	// tooltip when panel state changes (e.g., via keyboard shortcut)
	mut badge := ?u64(none)
	if !button.active {
		if button.icon_label.len > 0 { badge = parse_badge(&button.icon_label[0]) }
	}
	return TriggerPlan{
		id_name:         button.name.clone()
		id_active:       if button.active { u64(1) } else { u64(0) }
		toggled:         button.active
		tab_index:       0
		aria_label:      button.icon_tooltip.clone()
		tooltip_enabled: !menu_active
		badge:           badge
	}
}

fn parse_badge(value &string) ?u64 {
	if value.len == 0 { return none }
	parsed := strconv.parse_uint(*value, 10, 64) or { return none }
	return parsed
}

pub fn (button &ButtonPlan) click() {
	env := button.environment.owner.get()
	env.api.focus(&env.resource, button.focus)
	action := button.action.clone()
	env.api.dispatch_action(&env.resource, &action)
}

pub struct MenuItem implements Owned {
pub:
	kind     MenuKind
	label    string
	checked  bool
	position DockPosition
	hide     []HideStatusItem
}

pub struct MenuPlan implements Owned {
pub:
	items              []MenuItem
	panel              PanelHandle
	dock               DockHandle
	workspace          WeakWorkspace
	environment        Environment
	currently_flexible bool
}

pub fn (button &ButtonPlan) open_menu() MenuPlan {
	mut items := []MenuItem{}
	mut has_positions := false
	for position in [DockPosition.left, .right, .bottom] {
		if button.panel.position_is_valid(position) {
			items << MenuItem{ kind: .position, label: 'Dock ${position.label()}', checked: position == button.dock_position, position: position }
			has_positions = true
		}
	}
	if button.supports_flexible {
		if has_positions { items << MenuItem{ kind: .separator } }
		items << MenuItem{ kind: .flex_width, label: 'Flex Width', checked: button.currently_flexible }
		items << MenuItem{ kind: .fixed_width, label: 'Fixed Width', checked: !button.currently_flexible }
	}
	if hide := button.panel.hide_button_setting() {
		items << MenuItem{ kind: .separator }
		items << MenuItem{ kind: .hide, label: 'Hide Button', hide: [hide] }
	}
	return MenuPlan{
		items:              items
		panel:              button.panel.clone()
		dock:               button.dock.clone()
		workspace:          button.workspace.clone()
		environment:        button.environment.clone()
		currently_flexible: button.currently_flexible
	}
}

pub fn (menu &MenuPlan) select(index int) {
	if index < 0 || index >= menu.items.len { return }
	item := &menu.items[index]
	match item.kind {
		.position {
			if !item.checked { menu.panel.set_position(item.position) }
		}
		.flex_width, .fixed_width {
			if (item.kind == .flex_width && !menu.currently_flexible) || (item.kind == .fixed_width && menu.currently_flexible) {
				if owned_workspace := menu.workspace.upgrade() {
					mut workspace := owned_workspace
					defer { workspace.drop() }
					w := workspace.owner.get()
					w.api.toggle_panel_flexible(&w.resource, &menu.dock, &menu.panel)
				}
			}
		}
		.hide {
			if item.hide.len > 0 {
				env := menu.environment.owner.get()
				env.api.hide_button(&env.resource, &item.hide[0])
			}
		}
		.separator {}
	}
}

pub struct ButtonsRenderPlan implements Owned {
pub:
	buttons          []ButtonPlan
	leading_divider  bool
	trailing_divider bool
	gap              f32    = 1
	divider_vertical bool   = true
	divider_color    string = 'border'
}

pub fn (buttons &PanelButtons) render() ButtonsRenderPlan {
	mut view := buttons.dock.view()
	defer { view.drop() }
	d := view.dock()
	mut result := []ButtonPlan{}
	for i in 0 .. d.panel_entries.len {
		entry := &d.panel_entries[i]
		icon := entry.panel.icon() or { continue }
		tooltip := entry.panel.icon_tooltip() or {
			message := "can't render a panel button without an icon tooltip"
			d.environment.log_error(&message)
			continue
		}
		active := d.active_index == ?int(i) && d.opened
		action := if active { d.toggle_action() } else { entry.panel.toggle_action() }
		caption := if active { 'Close ${d.dock_position.label()} Dock' } else { tooltip.clone() }
		mut labels := []string{}
		if label := entry.panel.icon_label() { labels << label }
		result << ButtonPlan{
			name:               entry.panel.persistent_name()
			icon:               icon
			icon_tooltip:       tooltip
			tooltip:            caption
			active:             active
			icon_label:         labels
			focus:              d.panel_button_focus_handle()
			action:             action
			menu_anchor:        if d.dock_position == .left { .bottom_left } else { .bottom_right }
			menu_attach:        if d.dock_position == .left { .top_left } else { .top_right }
			dock_position:      d.dock_position
			supports_flexible:  entry.panel.supports_flexible_size()
			currently_flexible: entry.panel.has_flexible_size()
			panel:              entry.panel.clone()
			dock:               buttons.dock.clone()
			workspace:          d.workspace.clone()
			environment:        d.environment.clone()
		}
	}
	if d.dock_position == .right { result.reverse_in_place() }
	has_buttons := result.len > 0
	return ButtonsRenderPlan{ buttons: result, leading_divider: has_buttons && d.dock_position != .left, trailing_divider: has_buttons && d.dock_position == .left }
}

pub fn (mut buttons PanelButtons) set_active_pane_item(_ ?u64) {
	// Nothing to do, panel buttons don't depend on the active center item
}

pub fn (buttons &PanelButtons) hide_setting() ?HideStatusItem {
	// Panel buttons are hidden on a per-panel basis through each panel
	// button's own context menu.
	return none
}
