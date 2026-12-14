// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// agent_panel.rs:5509
pub fn (panel &AgentPanel) is_title_editor_focused(window &conversation.Window, cx &PanelContext) bool {
	surface := panel.visible_surface()
	match surface.kind {
		.agent_thread {
			thread_view := surface.conversation.root_thread_view() or { return false }
			return window.is_focused(thread_view.core.title_editor.focus_handle)
		}
		.terminal {
			id := panel.active_terminal_id() or { return false }
			terminal := panel.terminals[id] or { return false }
			editor := terminal.title_editor or { return false }
			return window.is_focused(editor.focus_handle)
		}
		.uninitialized { return false }
	}
}

// agent_panel.rs:5524
pub fn (panel &AgentPanel) should_show_title_edit(window &conversation.Window, cx &PanelContext) bool {
	return panel.visible_surface().kind in [.agent_thread, .terminal] && panel.has_open_project(cx) && !panel.is_title_editor_focused(window, cx)
}

// agent_panel.rs:5532
pub fn (panel &AgentPanel) render_title_view(mut window conversation.Window, mut cx PanelContext) conversation.UiElement {
	surface := panel.visible_surface()
	mut content := conversation.UiElement{}
	match surface.kind {
		.agent_thread {
			view := surface.conversation
			mut generating := false
			mut generation_error := ?string(none)
			if native := view.as_native_thread(&cx.conv) {
				if title_state := cx.threads.native_titles[native.session_id] {
					generating = title_state.generating
					generation_error = title_state.error
				}
			}
			if thread_view := view.root_thread_view() {
				if generating {
					content = conversation.UiElement{
						kind:  'label'
						text:  view.title(&cx.conv)
						style: {
							'color':                      'muted'
							'truncate':                   'true'
							'animation':                  'generating_title'
							'animation_duration_seconds': '2'
							'animation_repeat':           'true'
							'animation_easing':           'pulsating'
							'animation_min':              '0.4'
							'animation_max':              '0.8'
							'animation_property':         'alpha'
						}
					}
				} else {
					mut editable := conversation.UiElement{
						kind:     'div'
						style:    {
							'flex': '1'
						}
						actions:  [
							ui_action('title_editor_confirm', {
								'conversation': view.entity_id.clone()
							}),
							ui_action('title_editor_cancel', {
								'conversation': view.entity_id.clone()
							}),
						]
						children: [conversation.UiElement{
							kind:  'editor'
							id:    thread_view.core.title_editor.focus_handle.clone()
							text:  thread_view.core.title_editor.contents_text()
							style: {
								'buffer': thread_view.core.title_editor.buffer_id.clone()
							}
						}]
					}
					if message := generation_error {
						cx.ui.callback_conversations[view.entity_id.clone()] = view
						cx.ui.callback_conversation_owners[view.entity_id.clone()] = panel.id.clone()
						mut retry := ui_button('retry-thread-title', '', 'x_circle', ui_action('regenerate_thread_title', {
							'conversation': view.entity_id.clone()
							'workspace':    panel.workspace.clone()
						}))
						retry.style['icon_color'] = 'error'
						retry.tooltip = 'Title generation failed. Click to retry.'
						retry.style['tooltip_meta'] = message.clone()
						content = conversation.UiElement{
							kind:     'h_flex'
							style:    {
								'width': 'full'
								'gap':   '1'
							}
							children: [editable, retry]
						}
					} else {
						editable.style['width'] = 'full'
						content = editable
					}
				}
			} else {
				content = conversation.UiElement{
					kind:  'label'
					text:  view.title(&cx.conv)
					style: {
						'color':    'muted'
						'truncate': 'true'
					}
				}
			}
		}
		.terminal {
			mut found := false
			if id := panel.active_terminal_id() {
				if terminal := panel.terminals[id] {
					found = true
					if editor := terminal.title_editor {
						content = conversation.UiElement{
							kind:     'div'
							style:    {
								'flex': '1'
							}
							actions:  [
								ui_action('terminal_title_confirm', {
									'terminal': id.clone()
								}),
								ui_action('terminal_title_cancel', {
									'terminal': id.clone()
								}),
							]
							children: [conversation.UiElement{
								kind:  'editor'
								id:    editor.id.clone()
								text:  editor.text.clone()
								style: {
									'focus_handle': editor.focus_handle.clone()
								}
							}]
						}
					} else {
						content = conversation.UiElement{
							kind:     'div'
							id:       'terminal-title'
							style:    {
								'flex':       '1'
								'cursor':     'text'
								'overflow_x': 'scroll'
							}
							children: [conversation.UiElement{
								kind:  'label'
								text:  terminal.title(&cx)
								style: {
									'color':       'muted'
									'single_line': 'true'
								}
							}]
							actions:  [ui_action('edit_terminal_title', {
								'terminal': id.clone()
							})]
						}
					}
				}
			}
			if !found { content = conversation.UiElement{ kind: 'label', text: 'Terminal' } }
		}
		.uninitialized {
			content = conversation.UiElement{
				kind:  'label'
				text:  'Agent'
				style: {
					'truncate': 'true'
				}
			}
		}
	}
	mut title_view := conversation.UiElement{
		kind:     'h_flex'
		style:    {
			'key_context': 'TitleEditor'
			'group':       'title_editor'
			'flex_grow':   '1'
			'width':       'full'
			'min_width':   '0'
			'max_width':   'full'
			'overflow_x':  'hidden'
		}
		children: [content]
	}
	if panel.should_show_title_edit(&window, &cx) {
		// The fade gradient renders as a visible patch on transparent windows
		// (the title already truncates).
		if cx.ui.theme.opaque_window {
			title_view.children << conversation.UiElement{
				kind:  'gradient_fade'
				style: {
					'from':          cx.ui.theme.tab_bar_background.clone()
					'via':           cx.ui.theme.tab_bar_background.clone()
					'to':            cx.ui.theme.tab_bar_background.clone()
					'width':         '64'
					'right':         '0'
					'gradient_stop': '0.75'
				}
			}
		}
		mut edit := conversation.UiElement{
			kind:    'icon_button'
			id:      'edit_tile'
			style:   {
				'icon':      'pencil'
				'icon_size': 'small'
			}
			tooltip: 'Edit Thread Title'
		}
		// The source button participates in the enclosing editor's click/focus
		// target; it does not install a second independent click callback.
		edit.style['event_target'] = 'title_editor'
		title_view.children << conversation.UiElement{
			kind:     'h_flex'
			style:    {
				'visible_on_hover': 'title_editor'
				'position':         'absolute'
				'right':            '0'
				'height':           'full'
				'background':       cx.ui.theme.tab_bar_background.clone()
			}
			children: [edit]
		}
	}
	return title_view.clone()
}
