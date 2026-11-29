// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

pub fn (mut pane Pane) render_tab_bar(mut window Window, mut cx Context) Element {
	if cx.workspace(pane.workspace.id) == none { return Element{ kind: 'empty' } }
	mut backward := icon_button('navigate_backward', 'ArrowLeft', UiBinding{ event: 'click', callback: .navigate_back }, Tooltip{ text: 'Go Back', action: Action{ name: 'pane::GoBack' }, fallback_focus: pane.focus.clone(), use_current_focus: true })
	backward.attributes['disabled'] = (!pane.can_navigate_backward(cx)).str()
	mut forward := icon_button('navigate_forward', 'ArrowRight', UiBinding{ event: 'click', callback: .navigate_forward }, Tooltip{ text: 'Go Forward', action: Action{ name: 'pane::GoForward' }, fallback_focus: pane.focus.clone(), use_current_focus: true })
	forward.attributes['disabled'] = (!pane.can_navigate_forward(cx)).str()
	details := tab_details(pane.item_list)
	mut tabs := []Element{}
	for index, item in pane.item_list {
		tabs << pane.render_tab(index, item, details[index], pane.focus, window, cx)
	}
	count := tabs.len
	if pane.is_tab_pinned(count) {
		cx.effect(Effect{ kind: .log_warning, text: 'Pinned tab count (${pane.pinned_tab_count}) exceeds actual tab count (${count}). This should not happen. If possible, add reproduction steps, in a comment, to https://github.com/zed-industries/zed/issues/33342' })
		pane.pinned_tab_count = count
	}
	pinned := tabs[..pane.pinned_tab_count].clone()
	unpinned := tabs[pane.pinned_tab_count..].clone()
	if cx.settings.show_pinned_tabs_in_separate_row && pinned.len > 0 && unpinned.len > 0 {
		return pane.render_two_row_tab_bar(pinned, unpinned, count, backward, forward, mut window, mut cx)
	}
	return pane.render_single_row_tab_bar(pinned, unpinned, count, backward, forward, mut window, mut cx)
}

pub fn (mut pane Pane) configure_tab_bar_start(bar &Element, backward &Element, forward &Element, mut window Window, mut cx Context) Element {
	mut result := bar.clone()
	if pane.nav_buttons or { false } {
		result.start_children << backward.clone()
		result.start_children << forward.clone()
	}
	if pane.show_tab_bar_buttons {
		if callback := pane.render_buttons {
			left, right := callback(mut pane, mut window, mut cx)
			if node := left { result.start_children << node.clone() }
			if node := right { result.end_children << node.clone() }
		} else {
			left, right := default_render_tab_bar_buttons(mut pane, window, cx)
			if node := left { result.start_children << node.clone() }
			if node := right { result.end_children << node.clone() }
		}
	}
	return result
}

pub fn (mut pane Pane) render_single_row_tab_bar(pinned []Element, unpinned []Element, count int, backward &Element, forward &Element, mut window Window, mut cx Context) Element {
	mut bar := pane.configure_tab_bar_start(element('tab_bar', 'tab_bar'), backward, forward, mut window, mut cx)
	if pinned.len > 0 {
		mut row := Element{ kind: 'h_flex', children: pinned.clone() }
		// Check real scrollability as well as offset, and avoid a border-induced
		// feedback loop when the maximum offset is smaller than two pixels.
		if pane.max_scroll_offset > 2 && pane.scroll_offset < 0 {
			row.styles['border_right'] = if pane.active_index >= pane.pinned_tab_count {
				'2px'
			} else {
				'1px'
			}
			row.styles['border_color'] = 'theme.border'
		}
		bar.children << row
	}
	bar.children << pane.render_unpinned_tabs_container(unpinned, count)
	return bar.clone()
}

pub fn (mut pane Pane) render_two_row_tab_bar(pinned []Element, unpinned []Element, count int, backward &Element, forward &Element, mut window Window, mut cx Context) Element {
	mut pinned_bar := pane.configure_tab_bar_start(element('tab_bar', 'pinned_tab_bar'), backward, forward, mut window, mut cx)
	mut row := Element{
		kind:       'h_flex'
		id:         'pinned_tabs_row'
		attributes: {
			'debug_selector': 'pinned_tabs_row'
		}
		styles:     {
			'overflow_x': 'scroll'
			'width':      'full'
		}
		children:   pinned.clone()
	}
	row.children << pane.render_pinned_tab_bar_drop_target()
	pinned_bar.children << row
	return Element{
		kind:     'v_flex'
		styles:   {
			'width': 'full'
			'flex':  'none'
		}
		children: [pinned_bar.clone(),
			Element{ kind: 'tab_bar', id: 'unpinned_tab_bar', children: [pane.render_unpinned_tabs_container(unpinned, count)] }]
	}
}

pub fn (pane &Pane) render_unpinned_tabs_container(unpinned []Element, count int) Element {
	mut row := Element{
		kind:     'h_flex'
		id:       'unpinned tabs'
		styles:   {
			'overflow_x': 'scroll'
			'width':      'full'
		}
		native:   pane.scroll_handle.clone()
		bindings: [UiBinding{ event: 'scroll', callback: .scroll }]
		children: unpinned.clone()
	}
	row.children << pane.render_tab_bar_drop_target(count)
	return row
}

pub fn (pane &Pane) render_tab_bar_drop_target(count int) Element {
	return Element{
		kind:       'div'
		id:         'tab_bar_drop_target'
		styles:     {
			'min_width': '6'
			'height':    'Tab.container_height'
			'flex_grow': '1'
		}
		// The empty child forces the minimum-width drop target to participate.
		children:   [Element{ kind: 'text', text: '' }]
		drag_rules: [
			DragRule{
				payload_kind: 'DraggedTab'
				styles:       {
					'background': 'theme.drop_target_background'
				}
			},
			DragRule{
				payload_kind: 'DraggedSelection'
				styles:       {
					'background': 'theme.drop_target_background'
				}
			},
		]
		bindings:   [
			UiBinding{ event: 'drop:DraggedTab', callback: .drop_tab, clear_split: true, use_current_length: true },
			UiBinding{ event: 'drop:DraggedSelection', callback: .drop_entry, clear_split: true, index: count },
			UiBinding{ event: 'drop:ExternalPaths', callback: .drop_paths, clear_split: true },
			UiBinding{ event: 'click', callback: .double_click },
		]
	}
}

pub fn (pane &Pane) render_pinned_tab_bar_drop_target() Element {
	return Element{
		kind:       'div'
		id:         'pinned_tabs_border'
		attributes: {
			'debug_selector': 'pinned_tabs_border'
		}
		styles:     {
			'min_width':    '6'
			'height':       'Tab.container_height'
			'flex_grow':    '1'
			'border_left':  '1px'
			'border_color': 'theme.border'
		}
		children:   [Element{ kind: 'text', text: '' }]
		drag_rules: [
			DragRule{
				payload_kind: 'DraggedTab'
				styles:       {
					'background': 'theme.drop_target_background'
				}
			},
			DragRule{
				payload_kind: 'DraggedSelection'
				styles:       {
					'background': 'theme.drop_target_background'
				}
			},
		]
		bindings:   [
			UiBinding{ event: 'drop:DraggedTab', callback: .drop_tab, clear_split: true, use_pinned_count: true },
			UiBinding{ event: 'drop:DraggedSelection', callback: .drop_entry, clear_split: true, use_pinned_count: true },
			UiBinding{ event: 'drop:ExternalPaths', callback: .drop_paths, clear_split: true },
			UiBinding{ event: 'click', callback: .double_click },
		]
	}
}

pub fn default_render_tab_bar_buttons(mut pane Pane, window &Window, cx &Context) (?Element, ?Element) {
	_ = cx
	if !pane.has_focus(window) && !pane.context_menu_focused(window) { return none, none }
	mut can_clone := false
	mut can_move := false
	if item := pane.active_item() {
		if item.can_split { can_clone = true } else { can_move = pane.items_len() > 1 }
	}
	mut new_menu := Menu{}
	new_menu.action('New File', Action{ name: 'workspace::NewFile' })
	new_menu.action('Open File', Action{ name: 'workspace::ToggleFileFinder' })
	new_menu.separator()
	new_menu.action('Search Project', Action{ name: 'pane::DeploySearch' })
	new_menu.action('Search Symbols', Action{ name: 'workspace::ToggleProjectSymbols' })
	new_menu.separator()
	new_menu.action('New Terminal', Action{ name: 'workspace::NewTerminal' })
	new_menu.action('New Center Terminal', Action{ name: 'workspace::NewCenterTerminal' })
	new_button := Element{
		kind:       'popover_menu'
		id:         'pane-tab-bar-popover-menu'
		attributes: {
			'anchor': 'top_right'
		}
		native:     pane.new_menu_handle.clone()
		tooltip:    Tooltip{ text: 'New…' }
		children:   [Element{
			kind:       'icon_button'
			id:         'plus'
			attributes: {
				'icon':      'Plus'
				'icon_size': 'small'
			}
		}]
		menu:       new_menu.clone()
	}
	mut split_menu := Menu{}
	mode := if can_move { SplitMode.move_pane } else { SplitMode.clone_pane }
	split_menu.action('Split Right', Action{ name: 'pane::SplitRight', mode: mode })
	split_menu.action('Split Left', Action{ name: 'pane::SplitLeft', mode: mode })
	split_menu.action('Split Up', Action{ name: 'pane::SplitUp', mode: mode })
	split_menu.action('Split Down', Action{ name: 'pane::SplitDown', mode: mode })
	split_button := Element{
		kind:       'popover_menu'
		id:         'pane-tab-bar-split'
		attributes: {
			'anchor': 'top_right'
		}
		native:     pane.split_menu_handle.clone()
		tooltip:    Tooltip{ text: 'Split Pane' }
		children:   [Element{
			kind:       'icon_button'
			id:         'split'
			attributes: {
				'icon':      'Split'
				'icon_size': 'small'
				'disabled':  (!can_clone && !can_move).str()
			}
		}]
		menu:       split_menu.clone()
	}
	mut zoom := icon_button('toggle_zoom', 'Maximize', UiBinding{ event: 'click', callback: .action, action: Action{ name: 'workspace::ToggleZoom' } }, Tooltip{
		text:   if pane.zoomed {
			'Zoom Out'
		} else {
			'Zoom In'
		}
		action: Action{ name: 'workspace::ToggleZoom' }
	})
	zoom.attributes['selected'] = pane.zoomed.str()
	zoom.attributes['selected_icon'] = 'Minimize'
	// Match TabBar end-slot spacing because these children form one view.
	return none, Element{
		kind:     'h_flex'
		styles:   {
			'gap': 'DynamicSpacing.Base04.rems'
		}
		children: [new_button.clone(), split_button.clone(), zoom.clone()]
	}
}

pub fn (mut pane Pane) render(mut window Window, mut cx Context) Element {
	mut context := ['platform:' + window.platform, 'Pane']
	if pane.active_item() == none { context << 'EmptyPane' }
	context << window.toolbar_context.clone()
	display_bar := if callback := pane.show_tab_bar {
		callback(window, mut cx)
	} else {
		cx.settings.show_tab_bar
	}
	project := cx.project(pane.project.id) or { return Element{ kind: 'div', focus: pane.focus.clone() } }
	// WSL accepts original host paths; the drop continuation translates them.
	accepts_paths := project.is_local || project.is_via_wsl
	mut root := Element{
		kind:        'v_flex'
		key_context: context.clone()
		focus:       pane.focus.clone()
		styles:      {
			'size':     'full'
			'flex':     'none'
			'overflow': 'hidden'
		}
	}
	root.actions = ['SplitLeft', 'SplitUp', 'SplitHorizontal', 'SplitVertical', 'SplitRight',
		'SplitDown', 'SplitAndMoveUp', 'SplitAndMoveDown', 'SplitAndMoveLeft', 'SplitAndMoveRight',
		'JoinIntoNext', 'JoinAll', 'ToggleZoom', 'ZoomIn', 'ZoomOut', 'GoBack', 'GoForward',
		'GoToOlderTag', 'GoToNewerTag', 'ActivateItem', 'AlternateFile', 'ActivateLastItem',
		'ActivatePreviousItem', 'ActivateNextItem', 'SwapItemLeft', 'SwapItemRight', 'TogglePinTab',
		'UnpinAllTabs']
	if cx.settings.preview_tabs_enabled { root.actions << 'TogglePreviewTab' }
	root.actions << ['CloseActiveItem', 'CloseOtherItems', 'CloseCleanItems', 'CloseItemsToTheLeft',
		'CloseItemsToTheRight', 'CloseAllItems', 'CloseMultibufferItems', 'RevealInProjectPanel',
		'menu::Cancel']
	if pane.active_item() != none && display_bar {
		if callback := pane.render_bar {
			root.children << callback(mut pane, mut window, mut cx)
		} else {
			root.children << pane.render_tab_bar(mut window, mut cx)
		}
	}
	mut content := Element{
		kind:     'div'
		styles:   {
			'flex':     '1'
			'position': 'relative'
			'group':    ''
			'overflow': 'hidden'
		}
		bindings: [UiBinding{ event: 'drag_move:DraggedTab', callback: .drag_move },
			UiBinding{ event: 'drag_move:DraggedSelection', callback: .drag_move }]
	}
	if accepts_paths {
		content.bindings << UiBinding{ event: 'drag_move:ExternalPaths', callback: .drag_move }
	}
	content.id = 'pane_placeholder'
	content.styles['size'] = 'full'
	content.focus_follows_mouse = pane.focus_follows_mouse
	if item := pane.active_item() {
		content.styles['display'] = 'v_flex'
		content.children << Element{ kind: 'native_view', native: pane.toolbar_handle.clone() }
		content.children << Element{ kind: 'native_item_view', item: item.clone() }
	} else {
		content.styles['display'] = 'h_flex'
		content.styles['justify_content'] = 'center'
		content.bindings << UiBinding{ event: 'click', callback: .double_click }
		has_worktrees := project.worktrees.any(it.visible)
		if !has_worktrees && pane.should_display_welcome_page {
			if pane.welcome_page == none {
				if factory := cx.welcome_factory {
					welcome := factory(pane.workspace, true, mut window, mut cx) or {
						cx.log_error(err.msg())
						NativeWelcome{}
					}
					if welcome.page.id != 0 {
						pane.welcome_page = welcome.page.clone()
						pane.welcome_page_focus = welcome.focus.clone()
					}
				} else {
					cx.log_error('WelcomePage::new requires the native/sibling factory')
				}
			}
			if welcome := pane.welcome_page {
				content.children << Element{ kind: 'native_view', native: welcome.clone() }
			}
		}
	}
	mut target := Element{
		kind:       'div'
		styles:     {
			'visibility': 'invisible'
			'position':   'absolute'
			'background': 'theme.drop_target_background'
		}
		can_drop:   pane.can_drop_predicate
		drag_rules: [
			DragRule{ payload_kind: 'DraggedTab', group: '', visible: true },
			DragRule{ payload_kind: 'DraggedSelection', group: '', visible: true },
		]
		bindings:   [
			UiBinding{ event: 'drop:DraggedTab', callback: .drop_tab, use_active_index: true, pane_target: true },
			UiBinding{ event: 'drop:DraggedSelection', callback: .drop_selection },
			UiBinding{ event: 'drop:ExternalPaths', callback: .drop_paths },
		]
	}
	if accepts_paths {
		target.drag_rules << DragRule{ payload_kind: 'ExternalPaths', group: '', visible: true }
	}
	if direction := pane.drag_direction {
		match direction {
			.up {
				target.styles['top'] = '0'
				target.styles['left'] = '0'
				target.styles['right'] = '0'
				target.styles['height'] = '50%'
			}
			.down {
				target.styles['left'] = '0'
				target.styles['bottom'] = '0'
				target.styles['right'] = '0'
				target.styles['height'] = '50%'
			}
			.left {
				target.styles['top'] = '0'
				target.styles['left'] = '0'
				target.styles['bottom'] = '0'
				target.styles['width'] = '50%'
			}
			.right {
				target.styles['top'] = '0'
				target.styles['bottom'] = '0'
				target.styles['right'] = '0'
				target.styles['width'] = '50%'
			}
		}
	} else {
		for side in ['top', 'right', 'bottom', 'left'] { target.styles[side] = '0' }
	}
	content.children << target
	root.children << content
	root.bindings << UiBinding{ event: 'mouse_down:NavigateBack', callback: .navigate_back }
	root.bindings << UiBinding{ event: 'mouse_down:NavigateForward', callback: .navigate_forward }
	return root.clone()
}
