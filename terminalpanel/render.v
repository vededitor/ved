// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpanel

pub enum PanelAction {
	toggle
	toggle_focus
}

pub struct ActionDescriptor implements IClone {
pub:
	name        string
	namespace   string
	description string
	action      PanelAction
}

pub struct ActionDescriptors implements Owned {
pub:
	values []ActionDescriptor
}

pub fn action_descriptors() ActionDescriptors {
	return ActionDescriptors{
		values: [
			ActionDescriptor{ name: 'terminal_panel::Toggle', namespace: 'terminal_panel', description: 'Toggles the terminal panel.', action: .toggle },
			ActionDescriptor{ name: 'terminal_panel::ToggleFocus', namespace: 'terminal_panel', description: 'Toggles focus on the terminal panel.', action: .toggle_focus },
		]
	}
}

pub fn default_toggle() PanelAction { return .toggle }

pub fn default_toggle_focus() PanelAction { return .toggle_focus }

pub fn clone_action(action PanelAction) PanelAction { return action }

pub fn action_eq(a PanelAction, b PanelAction) bool { return a == b }

pub fn action_name(action PanelAction) string {
	return if action == .toggle { 'terminal_panel::Toggle' } else { 'terminal_panel::ToggleFocus' }
}

pub fn action_debug(action PanelAction) string {
	return if action == .toggle { 'Toggle' } else { 'ToggleFocus' }
}

pub fn build_action(action PanelAction, _ &string) PanelAction {
	return action
}

pub fn action_has_json_schema() bool { return false }

pub fn action_deprecated_aliases() Texts { return Texts{} }

pub fn action_deprecation_message() Texts { return Texts{} }

pub fn action_documentation(action PanelAction) string {
	return if action == .toggle {
		'Toggles the terminal panel.'
	} else {
		'Toggles focus on the terminal panel.'
	}
}

pub fn render_tab_bar_buttons(panel &TerminalPanel, pane &Native) !Element {
	host := panel_host(panel)
	state := panel_snapshot(panel)
	return render_tab_bar_buttons_with_assistant(&host, pane, state.assistant_enabled)
}

pub fn render_tab_bar_buttons_with_assistant(host &Host, pane &Native, assistant bool) !Element {
	view := pane_snapshot(host, pane)!
	mut split_context := []Native{}
	mut rename_focused := false
	if index := view.active_index {
		if index >= 0 && index < view.items.len && view.items[index].is_terminal {
			split_context = view.items[index].focus.clone()
			rename_focused = view.items[index].rename_focused
		}
	}
	if !view.has_focus && !view.context_menu_focused && !rename_focused {
		return Element{ kind: 'none' }
	}
	mut children := []Element{}
	children << new_terminal_menu(&view.focus, &view.new_item_menu)
	if assistant && split_context.len == 1 {
		children << render_inline_assist(InlineAssistTabBarButton{ focus: split_context.clone() })
	}
	children << split_menu(&split_context, &view.split_menu)
	children << Element{
		kind:             'icon_button'
		id:               'toggle_zoom'
		icon:             'maximize'
		selected_icon:    'minimize'
		selected:         view.zoomed
		tooltip:          if view.zoomed {
			'Zoom Out'
		} else {
			'Zoom In'
		}
		styles:           ['icon_size:small', 'tooltip:for_action']
		bindings:         [UiBinding{ action: .toggle_zoom, context: [clone_native(pane)] }]
		tooltip_bindings: [UiBinding{ action: .toggle_zoom }]
	}
	return Element{ kind: 'h_flex', styles: ['gap:DynamicSpacing::Base02'], children: children }
}

fn new_terminal_menu(focus &[]Native, menu_handles &[]Native) Element {
	mut captures := focus.clone()
	for handle in menu_handles { captures << clone_native(handle) }
	return Element{
		kind:     'popover_menu'
		id:       'terminal-tab-bar-popover-menu'
		icon:     'plus'
		tooltip:  'New…'
		styles:   [
			'icon_size:small',
			'anchor:top_right',
			'handle:pane.new_item_context_menu_handle',
		]
		captures: captures
		children: [
			menu_action('New Terminal', .new_terminal, focus),
			menu_action('Spawn Task', .spawn_modal, focus),
		]
	}
}

fn split_menu(focus &[]Native, menu_handles &[]Native) Element {
	mut captures := focus.clone()
	for handle in menu_handles { captures << clone_native(handle) }
	return Element{
		kind:     'popover_menu'
		id:       'terminal-pane-tab-bar-split'
		icon:     'split'
		tooltip:  'Split Pane'
		styles:   [
			'trigger_id:terminal-pane-split',
			'icon_size:small',
			'anchor:top_right',
			'handle:pane.split_item_context_menu_handle',
		]
		captures: captures
		children: [menu_action('Split Right', .split_right, focus),
			menu_action('Split Left', .split_left, focus), menu_action('Split Up', .split_up, focus),
			menu_action('Split Down', .split_down, focus)]
	}
}

fn menu_action(label string, action UiAction, focus &[]Native) Element {
	return Element{ kind: 'menu_action', text: label, bindings: [UiBinding{ action: action, context: focus.clone() }] }
}

pub fn failed_focus_handle(view &FailedToSpawnTerminal) Natives {
	return Natives{ values: view.focus.clone() }
}

pub fn failed_tab_content_text() string { return 'Failed to spawn terminal' }

pub fn render_failed(view &FailedToSpawnTerminal) Element {
	popover := Element{
		kind:     'popover_menu'
		id:       'settings-popover'
		icon:     'chevron_down'
		styles:   [
			'trigger_id:icon-button-popover',
			'icon_size:xsmall',
			'anchor:top_right',
			'offset:0,2px',
		]
		children: [
			Element{ kind: 'menu_action', text: 'Open Settings', bindings: [UiBinding{ action: .open_settings }] },
			Element{ kind: 'menu_action', text: 'Edit settings.json', bindings: [UiBinding{ action: .open_settings_file }] },
		]
	}
	button := Element{ kind: 'button_like', id: 'open-settings-ui', text: 'Edit Settings', styles: ['label_size:small'], bindings: [UiBinding{ action: .open_settings }] }
	return Element{
		kind:     'v_flex'
		captures: view.focus.clone()
		styles:   [
			'track_focus',
			'size_full',
			'p:4',
			'items_center',
			'justify_center',
			'background:editor_background',
		]
		children: [Element{
			kind:     'v_flex'
			styles:   ['max_w:112', 'items_center', 'justify_center', 'text_center']
			children: [Element{ kind: 'label', text: failed_tab_content_text() }, Element{
				kind:   'label'
				text:   view.error_text.clone()
				styles: [
					'label_size:small',
					'color:muted',
					'mb:4',
				]
			}, Element{
				kind:     'split_button'
				children: [
					button,
					popover,
				]
			}]
		}]
	}
}

pub fn render_panel(panel &TerminalPanel) !Element {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	wrapped := call(&host, Request{ op: .search_wrap, handles: state.active_pane.clone(), element: Element{ kind: 'div' } })!
	all := panes(panel)!
	mut no_items := true
	for pane in all.values {
		view := pane_snapshot(&host, &pane)!
		if view.items.len > 0 {
			no_items = false
			break
		}
	}
	mut placeholder := []Element{}
	if (state.restoring || state.pending_terminals_to_add > 0) && no_items {
		placeholder << Element{
			kind:     'h_flex'
			styles:   ['absolute', 'inset:0', 'justify_center', 'gap:2']
			children: [
				Element{
					kind:   'icon'
					icon:   'arrow_circle'
					styles: ['color:muted', 'size:small', 'rotate_animation:2']
				},
				Element{
					kind:   'label'
					text:   if state.restoring {
						'Restoring terminals…'
					} else {
						'Starting terminal…'
					}
					styles: ['color:muted']
				},
			]
		}
	}
	ws := workspace_snapshot(&host, &state.workspace[0]) or { return Element{ kind: 'div' } }
	mut context := state.center.clone()
	for native in state.active_pane { context << clone_native(&native) }
	for native in ws.zoomed_item { context << clone_native(&native) }
	for native in ws.project { context << clone_native(&native) }
	for native in ws.app_state { context << clone_native(&native) }
	for native in ws.active_call { context << clone_native(&native) }
	group := call(&host, Request{
		op:      .render_group
		handles: context
		weak:    state.workspace.clone()
		texts:   [
			'follower_states:empty',
			'secondary:none',
		]
	})!
	mut element := wrapped.element.clone()
	if element.kind.len == 0 { element.kind = 'div' }
	for value in ['track_focus', 'size_full', 'relative'] { element.styles << value }
	element.children << group.element.clone()
	for child in placeholder { element.children << child.clone() }
	for focus in state.focus { element.captures << clone_native(&focus) }
	bindings := panel_action_bindings(panel)
	for binding in bindings { element.bindings << binding.clone() }
	return element
}

fn panel_action_bindings(panel &TerminalPanel) []UiBinding {
	mut bindings := []UiBinding{}
	for action in [UiAction.activate_left, .activate_right, .activate_up, .activate_down, .next_pane,
		.previous_pane, .activate_pane, .swap_left, .swap_right, .swap_up, .swap_down, .move_left,
		.move_right, .move_up, .move_down, .move_item, .move_item_direction] {
		bindings << UiBinding{ action: action, panel: [downgrade_panel(panel)] }
	}
	return bindings
}

pub fn dispatch_panel_action(panel &TerminalPanel, binding &UiBinding, mut runtime Runtime) ! {
	host := panel_host(panel)
	state := panel_snapshot(panel)
	match binding.action {
		.activate_left { activate_pane_in_direction(panel, .left)! }
		.activate_right { activate_pane_in_direction(panel, .right)! }
		.activate_up { activate_pane_in_direction(panel, .up)! }
		.activate_down { activate_pane_in_direction(panel, .down)! }
		.swap_left { swap_pane_in_direction(panel, .left)! }
		.swap_right { swap_pane_in_direction(panel, .right)! }
		.swap_up { swap_pane_in_direction(panel, .up)! }
		.swap_down { swap_pane_in_direction(panel, .down)! }
		.move_left { move_pane_to_border(panel, .left)! }
		.move_right { move_pane_to_border(panel, .right)! }
		.move_up { move_pane_to_border(panel, .up)! }
		.move_down { move_pane_to_border(panel, .down)! }
		.next_pane, .previous_pane {
			cycle_pane(panel, binding.action == .next_pane)!
		}
		.activate_pane {
			all := panes(panel)!
			if binding.index >= 0 && binding.index < all.values.len {
				focus_pane(&host, &all.values[binding.index])!
			} else {
				child := new_pane_with_active_terminal(panel, true, mut runtime)!
				task := new_task(TaskState{ kind: .activate_new_pane, target: [downgrade_panel(panel)], host: host.clone(), direction: .right, children: [child] }, mut runtime)
				detach(task, mut runtime)
			}
		}
		.move_item {
			all := panes(panel)!
			if binding.index >= 0 && binding.index < all.values.len {
				effect(&host, Request{
					op:          .move_active_item
					handles:     [
						clone_native(&state.active_pane[0]),
						clone_native(&all.values[binding.index]),
					]
					flag:        binding.focus
					second_flag: true
				})!
			}
		}
		.move_item_direction {
			reply := call(&host, Request{
				op:        .group_find_direction
				handles:   [
					clone_native(&state.center[0]),
					clone_native(&state.active_pane[0]),
				]
				direction: binding.direction
			})!
			if reply.handles.len == 1 {
				effect(&host, Request{
					op:          .move_active_item
					handles:     [
						clone_native(&state.active_pane[0]),
						clone_native(&reply.handles[0]),
					]
					flag:        binding.focus
					second_flag: true
				})!
			}
		}
		else { dispatch_ui_binding(&host, binding)! }
	}
}

fn cycle_pane(panel &TerminalPanel, next bool) ! {
	host := panel_host(panel)
	state := panel_snapshot(panel)
	all := panes(panel)!
	for index, pane in all.values {
		if pane.id == state.active_pane[0].id {
			selected := if next {
				(index + 1) % all.values.len
			} else if index == 0 {
				all.values.len - 1
			} else {
				index - 1
			}
			focus_pane(&host, &all.values[selected])!
			return
		}
	}
}

pub fn dispatch_ui_binding(host &Host, binding &UiBinding) ! {
	if binding.action == .spawn_modal && binding.context.len > 0 {
		effect(host, Request{ op: .focus, handles: binding.context.clone() })!
	}
	effect(host, Request{
		op:       if binding.action == .inline_assist {
			Op.focus_dispatch
		} else {
			Op.dispatch_action
		}
		handles:  binding.context.clone()
		bindings: [binding.clone()]
	})!
}

pub fn render_inline_assist(button InlineAssistTabBarButton) Element {
	return Element{
		kind:             'icon_button'
		id:               'terminal_inline_assistant'
		icon:             'zed_assistant'
		tooltip:          'Inline Assist'
		styles:           [
			'icon_size:small',
			'tooltip:for_action_in',
		]
		captures:         button.focus.clone()
		bindings:         [UiBinding{ action: .inline_assist, context: button.focus.clone() }]
		tooltip_bindings: [UiBinding{ action: .inline_assist, context: button.focus.clone() }]
	}
}

pub fn inline_assist_into_element(button InlineAssistTabBarButton) Element {
	return render_inline_assist(button)
}

pub fn example_summary() string {
	return 'TerminalPanel: owned pane/task continuations, modal-aware terminal startup, 50 ms persistence debounce'
}
