// SPDX-License-Identifier: GPL-3.0-or-later
module externalagents

import sync.arc

pub enum ElementKind {
	div
	vflex
	hflex
	label
	icon
	button
	icon_button
	divider
	ai_setting_item
	popover
	context_menu
	menu_entry
	menu_header
	settings_item
	editor
}

pub enum Color {
	default_color
	muted
	error
	border
	border_focused
	editor_background
	transparent_black
}

pub enum Size {
	normal
	small
	medium
}

pub enum ButtonStyle {
	normal
	outlined
	subtle
	filled
}

pub enum ActionKind {
	configure
	remove
	install_registry
	add_custom
	docs
	remove_env
	add_env
	cancel
	save
}

pub struct Style {
pub:
	full_size         bool
	full_width        bool
	padding           f32
	padding_top       f32
	padding_bottom    f32
	padding_x         f32
	padding_y         f32
	gap               f32
	min_width         f32
	height            f32
	border            f32
	border_color      Color
	border_opacity    f32 = 1
	border_dashed     bool
	rounded           Size
	background        Color
	justify_center    bool
	justify_end       bool
	items_center      bool
	items_start       bool
	overflow_y_scroll bool
	color             Color
	size              Size
	button_style      ButtonStyle
	tab_index         ?int
	tab_stop          bool
	focus_border      ?Color
}

pub struct Callback implements Owned {
pub:
	kind            ActionKind
	ids             []AgentId
	source          ExternalAgentSource
	index           int
	settings        []WeakEntity
	original_window ?WindowHandle
}

pub struct MenuCapture implements Owned {
pub:
	settings        WeakEntity @[required]
	original_window ?WindowHandle
}

// A complete typed render tree, with real owning captures and focus/editor
// leases. The imported GPUI adapter materializes its nodes and wires callbacks.
pub struct Element implements Owned {
pub:
	kind          ElementKind
	id            string
	text          string
	description   string
	icon          string
	external_svg  ?string
	tooltip       string
	style         Style
	icon_color    Color
	icon_size     Size
	icon_at_end   bool
	source        ?ExternalAgentSource
	status        string
	anchor        string
	scroll_handle []Entity
	focus         []Entity
	editors       []Entity
	menus         []MenuCapture
	handlers      []arc.Arc[Callback]
pub mut:
	children []Element
}

fn label(text string, small bool, color Color) Element {
	return Element{
		kind:  .label
		text:  text
		style: Style{
			size:  if small {
				.small
			} else {
				.normal
			}
			color: color
		}
	}
}

pub fn render_external_agents_page(settings &SettingsWindow, scroll &Entity, mut host Host) Element {
	mut list := Element{}
	if mut store := get_agent_server_store(settings, mut host) {
		agents := collect_agents(&store, mut host)
		list = if agents.len == 0 {
			render_empty_state()
		} else {
			render_agent_list(agents, &settings.entity)
		}
		store.drop()
	} else {
		list = render_no_project_state()
	}
	return Element{
		kind:          .vflex
		id:            'external-agents-page'
		style:         Style{ full_size: true, padding_top: 2.5, padding_x: 8, padding_bottom: 16, overflow_y_scroll: true }
		scroll_handle: [scroll.clone()]
		children:      [label('External Agents', false, .default_color),
			label('Agents connected through the Agent Client Protocol.', true, .muted), list]
	}
}

pub fn render_empty_state() Element {
	return Element{ kind: .hflex, style: Style{ padding: 4, justify_center: true, border: 1, border_dashed: true, border_color: .border, border_opacity: 0.6, rounded: .small }, children: [label('No external agents added yet. Click "Add Agent" to get started.', true, .muted)] }
}

pub fn render_no_project_state() Element {
	return Element{ kind: .hflex, style: Style{ padding: 4, justify_center: true, border: 1, border_dashed: true, border_color: .border, border_opacity: 0.6, rounded: .small }, children: [label('No active project found. Open a workspace to manage external agents.', true, .muted)] }
}

pub fn render_agent_list(agents []AgentRow, settings &Entity) Element {
	mut children := []Element{}
	for ix in 0 .. agents.len {
		if ix > 0 { children << Element{ kind: .divider } }
		row := &agents[ix]
		children << render_agent(row.id.clone(), row.icon, row.display_name.clone(), row.source, settings)
	}
	return Element{ kind: .vflex, style: Style{ full_width: true, gap: 1 }, children: children }
}

pub fn render_agent(id AgentId, icon ?string, display_name string, source ExternalAgentSource, settings &Entity) Element {
	id_string := id.text()
	mut children := []Element{}
	// Only custom agents are editable here; registry agents are managed via the
	// ACP registry and only support removal.
	if source == .custom {
		children << Element{
			kind:       .icon_button
			id:         'configure-${id_string}'
			icon:       'Settings'
			icon_color: .muted
			icon_size:  .small
			style:      Style{ size: .medium, tab_index: 0 }
			tooltip:    'Configure Agent'
			handlers:   [arc.new(Callback{ kind: .configure, ids: [id.clone()], settings: [settings.downgrade()] })]
		}
	}
	children << Element{
		kind:       .icon_button
		id:         'uninstall-${id_string}'
		icon:       'Trash'
		icon_color: .muted
		icon_size:  .small
		style:      Style{ size: .medium, tab_index: 0 }
		tooltip:    if source == .registry {
			'Remove Registry Agent'
		} else {
			'Remove Custom Agent'
		}
		handlers:   [arc.new(Callback{ kind: .remove, ids: [id.clone()], source: source })]
	}
	// The connection status of an external agent is tracked per agent-panel
	// session (via the agent panel's `AgentConnectionStore`), which isn't
	// available from the settings window. We therefore render a neutral status;
	// the row still shows the agent's source and supports configure/removal.
	return Element{
		kind:         .ai_setting_item
		id:           id_string
		text:         display_name
		status:       'Stopped'
		source:       source
		icon:         if icon == none { 'Sparkle' } else { '' }
		external_svg: icon
		icon_size:    .small
		icon_color:   .muted
		children:     children
	}
}

pub fn render_add_agent_popover(settings &SettingsWindow, mut host Host) Element {
	// Stable handle so the button keeps focus state across renders and can show a
	// focus ring even when the page is opened (and the button auto-focused) via a
	// mouse click, where `focus_visible` styling is suppressed.
	focus := &settings.external_agent_add_focus_handle
	color := focus_ring_color(focus, mut host)
	return Element{
		kind:     .div
		style:    Style{ rounded: .medium, border: 1, border_color: color }
		children: [Element{
			kind:     .popover
			id:       'add-agent-server-popover'
			anchor:   'TopRight'
			menus:    [MenuCapture{ settings: settings.entity.downgrade(), original_window: settings.original_window }]
			children: [Element{
				kind:       .button
				id:         'add-agent'
				text:       'Add Agent'
				icon:       'Plus'
				icon_color: .muted
				icon_size:  .small
				focus:      [focus.clone()]
				style:      Style{ button_style: .outlined, size: .small, tab_index: 0, tab_stop: true }
			}]
		}]
	}
}

pub fn open_add_agent_menu(capture &MenuCapture) Element {
	return Element{
		kind:     .context_menu
		children: [
			Element{ kind: .menu_entry, text: 'Install from Registry', handlers: [arc.new(Callback{ kind: .install_registry, original_window: capture.original_window })] },
			Element{ kind: .menu_entry, text: 'Add Custom Agent', handlers: [arc.new(Callback{ kind: .add_custom, settings: [capture.settings.clone()] })] },
			Element{ kind: .divider },
			Element{ kind: .menu_header, text: 'Learn More' },
			Element{ kind: .menu_entry, text: 'ACP Docs', icon: 'ArrowUpRight', icon_color: .muted, icon_at_end: true, handlers: [arc.new(Callback{ kind: .docs })] },
		]
	}
}

// These callbacks only capture imported global services/window handles; they
// remain callable without manufacturing a SettingsWindow after it closes.
pub fn (callback &Callback) fire_global(mut host Host) bool {
	match callback.kind {
		.remove { remove_agent(&callback.ids[0], callback.source, mut host) }
		.install_registry {
			if window := callback.original_window {
				host.activate(true)
				host.activate_window(window) or {
					host.log_error(err.msg())
					return true
				}
				host.dispatch_acp_registry(window)
			}
		}
		.docs { host.open_url('https://agentclientprotocol.com/') }
		else { return false }
	}
	return true
}

pub fn (callback &Callback) fire(mut settings SettingsWindow, mut host Host) {
	if callback.fire_global(mut host) { return }
	if callback.settings.len == 0 { return }
	mut owner := callback.settings[0].upgrade() or {
		host.log_error('settings window has been dropped')
		return
	}
	defer { owner.drop() }
	if owner.get().id != settings.entity.id() { return }
	match callback.kind {
		.configure {
			mut existing := ?ExistingAgent(none)
			if content := custom_agent_settings(&callback.ids[0], mut host) {
				existing = ExistingAgent{ id: callback.ids[0].clone(), settings: content }
			}
			open_custom_agent_form(mut settings, existing, mut host)
		}
		.add_custom { open_custom_agent_form(mut settings, none, mut host) }
		.remove_env {
			if settings.custom_agent_form.len > 0 && callback.index < settings.custom_agent_form[0].env.len && callback.index >= 0 {
				settings.custom_agent_form[0].env.delete(callback.index)
			}
			host.notify()
		}
		.add_env {
			row := new_kv_row(none, none, mut host)
			mut focus := host.editor_focus(&row.key)
			if settings.custom_agent_form.len > 0 { settings.custom_agent_form[0].env << row }
			// Focus the new key so the user can type immediately and tab
			// through the new row (key -> value -> ... -> Add button).
			host.focus(&focus)
			focus.drop()
			host.notify()
		}
		.cancel {
			settings.custom_agent_form = []CustomAgentForm{}
			host.pop_sub_page()
		}
		.save { save_custom_agent_form(mut settings, mut host) }
		else {}
	}
}

pub fn render_custom_agent_form_page(settings &SettingsWindow, scroll &Entity, mut host Host) Element {
	if settings.custom_agent_form.len == 0 { return Element{} }
	form := &settings.custom_agent_form[0]
	mut fields := Element{
		kind:     .vflex
		style:    Style{ full_width: true, gap: 4 }
		children: [
			settings_item('Agent Name', 'Required. A unique name used to identify this agent.', input_box(&form.name, mut host)),
			settings_item('Command', 'Required. Path to the executable that launches the agent.', input_box(&form.command, mut host)),
			settings_item('Arguments', 'Space-separated arguments passed to the command.', input_box(&form.args, mut host)),
			render_env_section(settings, &form.env, mut host),
		]
	}
	if error := form.error { fields.children << render_form_error(error.clone()) }
	fields.children << render_form_actions(settings, form, mut host)
	return Element{ kind: .vflex, id: 'custom-agent-form-page', style: Style{ full_size: true, padding_top: 2.5, padding_x: 8, padding_bottom: 16, overflow_y_scroll: true }, scroll_handle: [scroll.clone()], children: [fields] }
}

fn settings_item(title string, description string, control Element) Element {
	// render_settings_item_layout: trailing optional controls/setting IDs are
	// None and its final flag is false for every source form field.
	return Element{ kind: .settings_item, text: title, description: description, children: [control] }
}

pub fn input_box(editor &Entity, mut host Host) Element {
	// All form inputs share tab index 0, so tab order follows render (insertion)
	// order. Tracking the editor's focus handle makes the field a tab stop and
	// routes keyboard focus into the editor when tabbed to.
	return Element{ kind: .hflex, style: Style{ min_width: 64, padding_y: 1, padding_x: 2, height: 8, rounded: .medium, border: 1, border_color: .border, background: .editor_background, tab_index: 0, tab_stop: true, focus_border: .border_focused }, focus: [host.editor_focus(editor)], children: [Element{ kind: .editor, editors: [editor.clone()] }] }
}

pub fn render_env_section(settings &SettingsWindow, rows &[]KeyValueRow, mut host Host) Element {
	mut control := Element{ kind: .vflex, style: Style{ min_width: 64, gap: 2 } }
	for ix in 0 .. rows.len {
		row := &(*rows)[ix]
		// The right-hand control column is narrower than a full row, so each
		// variable stacks its key above its value (with the remove affordance next
		// to the value) to stay readable.
		control.children << Element{
			kind:     .vflex
			style:    Style{ gap: 1 }
			children: [
				input_box(&row.key, mut host),
				Element{
					kind:     .hflex
					style:    Style{ gap: 1, items_center: true }
					children: [
						input_box(&row.value, mut host),
						Element{ kind: .icon_button, id: 'custom-agent-env-remove:${ix}', icon: 'Close', icon_color: .muted, icon_size: .small, tooltip: 'Remove', style: Style{ tab_index: 0 }, handlers: [arc.new(Callback{ kind: .remove_env, index: ix, settings: [settings.entity.downgrade()] })] },
					]
				},
			]
		}
	}
	control.children << Element{ kind: .button, id: 'custom-agent-env-add', text: 'Add', icon: 'Plus', icon_color: .muted, icon_size: .small, style: Style{ button_style: .outlined, size: .small, tab_index: 0 }, handlers: [arc.new(Callback{ kind: .add_env, settings: [settings.entity.downgrade()] })] }
	return settings_item('Environment Variables', 'Environment variables provided to the agent process.', control)
}

pub fn render_form_error(error string) Element {
	return Element{
		kind:     .hflex
		style:    Style{ full_width: true, gap: 2, items_start: true }
		children: [
			Element{ kind: .icon, icon: 'XCircle', icon_color: .error, icon_size: .small },
			label(error, true, .error),
		]
	}
}

pub fn render_form_actions(settings &SettingsWindow, form &CustomAgentForm, mut host Host) Element {
	return Element{
		kind:     .hflex
		style:    Style{ full_width: true, gap: 2, justify_end: true, padding_top: 2 }
		children: [
			Element{ kind: .div, style: Style{ rounded: .medium, border: 1, border_color: focus_ring_color(&form.cancel_focus_handle, mut host) }, children: [Element{ kind: .button, id: 'custom-agent-form-cancel', text: 'Cancel', style: Style{ button_style: .subtle, tab_index: 0, tab_stop: true }, focus: [form.cancel_focus_handle.clone()], handlers: [arc.new(Callback{ kind: .cancel, settings: [settings.entity.downgrade()] })] }] },
			Element{ kind: .div, style: Style{ rounded: .medium, border: 1, border_color: focus_ring_color(&form.save_focus_handle, mut host) }, children: [Element{ kind: .button, id: 'custom-agent-form-save', text: 'Save', style: Style{ button_style: .filled, tab_index: 0, tab_stop: true }, focus: [form.save_focus_handle.clone()], handlers: [arc.new(Callback{ kind: .save, settings: [settings.entity.downgrade()] })] }] },
		]
	}
}

/// Returns the border color for a button's focus ring: visible when focused
/// (keyboard or programmatic), transparent otherwise.
pub fn focus_ring_color(focus &Entity, mut host Host) Color {
	return if host.is_focused(focus) { .border_focused } else { .transparent_black }
}
