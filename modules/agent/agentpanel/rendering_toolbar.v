// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// agent_panel.rs:5999
pub fn (panel &AgentPanel) render_toolbar(mut window conversation.Window, mut cx PanelContext) conversation.UiElement {
	can_create_entries := panel.has_open_project(&cx)
	supports_terminal := panel.supports_terminal(&cx)
	showing_terminal := panel.visible_surface().kind == .terminal
	mut custom_icon := ?string(none)
	mut agent_label := panel.selected_agent.label()
	if showing_terminal {
		agent_label = 'Terminal'
	} else if panel.selected_agent.kind == .external {
		if icon_path := panel.project.model.agent_server_store.icons[panel.selected_agent.external_id] {
			custom_icon = icon_path.clone()
		}
		if name := panel.project.model.agent_server_store.display_names[panel.selected_agent.external_id] {
			agent_label = name.clone()
		}
		if name := panel.project.agent_server_display_names[panel.selected_agent.external_id] {
			agent_label = name.clone()
		}
		for item in ui_external_agent_items(panel, &cx) {
			if item.id != panel.selected_agent.external_id { continue }
			custom_icon = item.icon_path
			agent_label = item.display_name or { panel.selected_agent.label() }
			break
		}
	}
	mut selected := conversation.UiElement{
		kind:    'div'
		id:      'selected_agent_icon'
		style:   {
			'padding_x':    '0.5'
			'tooltip_meta': 'Selected Agent'
		}
		tooltip: agent_label.clone()
	}
	if icon := custom_icon {
		selected.children << conversation.UiElement{
			kind:  'icon'
			style: {
				'external_svg': icon.clone()
				'color':        'muted'
				'size':         'small'
			}
		}
	} else if showing_terminal || !panel.selected_agent.is_native() {
		builtin := if showing_terminal { 'terminal' } else { 'sparkle' }
		selected.children << conversation.UiElement{
			kind:  'icon'
			style: {
				'icon':  builtin
				'color': 'muted'
			}
		}
	}
	if current := panel.active_conversation_view() {
		if current.is_loading() {
			selected.style['animation'] = 'pulsating-icon'
			selected.style['animation_duration_seconds'] = '1'
			selected.style['animation_repeat'] = 'true'
			selected.style['animation_easing'] = 'pulsating'
			selected.style['animation_min'] = '0.2'
			selected.style['animation_max'] = '0.6'
			selected.style['animation_property'] = 'opacity'
		}
	}
	mode := if panel.base_view.kind == .terminal {
		'terminal'
	} else if panel.active_thread_has_messages(&cx) {
		'active_thread'
	} else {
		'empty_thread'
	}
	is_full_screen := panel.is_zoomed()
	icon := if is_full_screen { 'minimize' } else { 'maximize' }
	mut full_screen := ui_button('toggle-full-screen', '', icon, ui_action('toggle_zoom', {}))
	full_screen.style['toggle_state'] = is_full_screen.str()
	full_screen.tooltip = if is_full_screen { 'Disable Full Screen' } else { 'Enable Full Screen' }
	full_screen.style['tooltip_action'] = 'ToggleZoom'
	mut container := conversation.UiElement{
		kind:  'h_flex'
		style: {
			'size':    'full'
			'flex':    'none'
			'justify': 'between'
		}
	}
	if mode in ['empty_thread', 'active_thread'] {
		if max_width := cx.settings.max_content_width {
			container.style['max_width'] = max_width.str()
			container.style['margin_x'] = 'auto'
		}
	}
	title := if mode == 'empty_thread' {
		conversation.UiElement{
			kind:  'label'
			text:  'New ${agent_label} Thread'
			style: {
				'color':    'muted'
				'truncate': 'true'
			}
		}
	} else {
		panel.render_title_view(mut window, mut cx)
	}
	container.children << conversation.UiElement{
		kind:     'h_flex'
		style:    {
			'position':          'relative'
			'height':            'full'
			'flex':              '1'
			'min_width':         '0'
			'overflow':          'hidden'
			'gap_rems':          cx.ui.theme.base04_rems.str()
			'padding_left_rems': cx.ui.theme.base04_rems.str()
		}
		children: [selected, title]
	}
	mut controls := conversation.UiElement{
		kind:  'h_flex'
		style: {
			'padding_x': '1'
			'height':    'full'
			'flex':      'none'
			'gap':       '1'
		}
	}
	if current := panel.active_conversation_view() {
		if mut thread_view := current.root_thread_view() {
			if sandbox_status := thread_view.render_sandbox_status(mut cx.conv) {
				controls.children << sandbox_status
			}
		}
	}
	if can_create_entries {
		controls.children << panel.render_new_thread_menu(showing_terminal, supports_terminal, mut cx)
	}
	controls.children << full_screen
	controls.children << panel.render_panel_options_menu(mut window, mut cx)
	container.children << controls
	return conversation.UiElement{
		kind:     'h_flex'
		id:       'agent-panel-toolbar'
		style:    {
			'height':        cx.ui.theme.tab_container_height.str()
			'flex_shrink':   '0'
			'max_width':     'full'
			'background':    cx.ui.theme.tab_bar_background.clone()
			'border_bottom': '1'
			'border_color':  cx.ui.theme.border.clone()
		}
		children: [container]
	}
}
