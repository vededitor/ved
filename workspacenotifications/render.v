// SPDX-License-Identifier: GPL-3.0-or-later
// Owning render projections and the source's event closures.
module workspacenotifications

import sync.arc

pub fn render_secondary_menu(message &MessageNotification, owner &arc.Arc[NotificationEntity]) SecondaryMenu {
	return SecondaryMenu{ notification: owner.downgrade(), host: owner.get().host.clone(), entries: message.secondary_menu_entries.clone(), window_id: owner.get().window_id }
}

pub fn render_message(owner &arc.Arc[NotificationEntity], env &RenderEnvironment) !MessageView {
	mut model := owner.get().model.snapshot()
	defer { model.drop() }
	if model.kind != .message { return error('not a message notification') }
	host := owner.get().host.get()
	target := owner.get().native.resource().id
	mut message := model.message[0].clone()
	defer { message.drop() }
	if message.auto_hide.len > 0 && message.auto_hide[0].refresh_animation(host)! {
		host.perform(Effect{ kind: .emit_dismiss, target: target, window_id: env.window_id })!
	}
	if message.needs_animation_frame() && !env.reduce_motion {
		host.perform(Effect{ kind: .request_animation_frame, window_id: env.window_id })!
	}
	opacity := message.opacity(host)!
	suppress := message.suppress_button && env.shift
	mut content := message.content.get().render(host, target, env.window_id)!
	defer { content.drop() }
	mut view := MessageView{ notification: owner.downgrade(), host: owner.get().host.clone(), window_id: env.window_id, entity_id: target, view_id: env.current_view, opacity: opacity, hover_listener: message.auto_hide.len > 0, modifiers_listener: message.close_button, title: message.title.clone(), copy_text: message.copy_text_value.clone(), content: content.clone(), scroll: message.scroll.clone(), content_max_height: env.viewport_height * 0.6, secondary_text: message.secondary_text.clone(), suffix_present: message.primary_text.len > 0 || message.secondary_message_value.len > 0 || message.more_info_text.len > 0, icon_wrapper_height: env.line_height }
	defer { view.drop() }
	if message.close_button {
		view.close << CloseControl{
			id:       if suppress { 'suppress' } else { 'close' }
			icon:     if suppress {
				.minimize
			} else {
				.close
			}
			suppress: suppress
			tooltip:  if suppress { 'Suppress' } else { 'Close' }
			action:   if suppress {
				'SuppressNotification'
			} else {
				'menu::Cancel'
			}
			meta:     if suppress {
				['Click to Close']
			} else if message.suppress_button {
				['Shift-click to Suppress']
			} else {
				[]string{}
			}
		}
	}
	if message.primary_text.len > 0 {
		view.buttons << ButtonView{ kind: .primary, id: 'notification-primary:${target}', label: message.primary_text[0].clone(), style: message.button_style_value, icon: message.primary_icon_value, icon_color: message.primary_color or { Color.muted } }
	}
	if message.secondary_message_value.len > 0 {
		view.buttons << ButtonView{ kind: .secondary, id: 'notification-secondary:${target}', label: message.secondary_message_value[0].clone(), style: message.button_style_value, icon: message.secondary_icon_value, icon_color: message.secondary_color or { Color.muted }, split: message.secondary_menu_entries.len > 0, split_transparent: message.secondary_menu_entries.len > 0 }
		if message.secondary_menu_entries.len > 0 {
			view.secondary_menu << render_secondary_menu(&message, owner)
		}
	}
	if message.more_info_text.len > 0 && message.more_info_url_value.len > 0 {
		view.buttons << ButtonView{ kind: .more_info, id: message.more_info_text[0].clone(), label: message.more_info_text[0].clone(), icon: ActionIcon{ name: .arrow_up_right, position: .end }, icon_size: 'Indicator', url: [message.more_info_url_value[0].clone()] }
	}
	if icon := message.content_icon_value {
		if color := message.content_color {
			view.content_icon = icon
			view.content_color = color
		}
	}
	model.message[0] = message.clone()
	owner.get().model.replace(model.clone())
	return view.clone()
}

pub fn (view &MessageView) click_close() ! {
	if view.close.len == 0 { return }
	if acquired := view.notification.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		view.host.get().perform(Effect{
			kind:      if view.close[0].suppress {
				.emit_suppress
			} else {
				.emit_dismiss
			}
			target:    owner.get().native.resource().id
			window_id: view.window_id
		})!
	}
}

pub fn (view &MessageView) copy() ! {
	if view.copy_text.len > 0 {
		view.host.get().perform(Effect{ kind: .copy_text, window_id: view.window_id, text: view.copy_text[0].clone() })!
	}
}

pub fn (view &MessageView) modifiers_changed() ! {
	if view.modifiers_listener {
		view.host.get().perform(Effect{ kind: .notify, target: view.view_id, window_id: view.window_id })!
	}
}

pub fn (view &MessageView) hover_changed(hovered bool) ! {
	if !view.hover_listener { return }
	if acquired := view.notification.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		mut model := owner.get().model.snapshot()
		defer { model.drop() }
		model.message[0].on_hover_changed(hovered, view.host.get(), owner.get().native.resource().id, view.window_id)!
		owner.get().model.replace(model.clone())
	}
}

pub fn (view &MessageView) click_button(index int) ! {
	if index < 0 || index >= view.buttons.len {
		return error('notification button index out of range')
	}
	if acquired := view.notification.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		target := owner.get().native.resource().id
		if view.buttons[index].kind == .more_info {
			if view.buttons[index].url.len > 0 {
				view.host.get().perform(Effect{ kind: .open_url, text: view.buttons[index].url[0].get().clone(), window_id: view.window_id })!
			}
			return
		}
		mut model := owner.get().model.snapshot()
		defer { model.drop() }
		if view.buttons[index].kind == .primary {
			if model.message[0].primary_callback.len > 0 {
				model.message[0].primary_callback[0].get().call(view.host.get(), target, view.window_id)!
			}
		} else {
			if model.message[0].secondary_callback.len > 0 {
				model.message[0].secondary_callback[0].get().call(view.host.get(), target, view.window_id)!
			}
		}
		model.message[0].dismiss(view.host.get(), target, view.window_id)!
	}
}

pub fn (menu &SecondaryMenu) click(index int) ! {
	if index < 0 || index >= menu.entries.len {
		return error('secondary notification menu index out of range')
	}
	if acquired := menu.notification.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		menu.entries[index].callback.get().call(menu.host.get(), owner.get().native.resource().id, menu.window_id)!
		menu.host.get().perform(Effect{ kind: .emit_dismiss, target: owner.get().native.resource().id, window_id: menu.window_id })!
	}
}

pub fn render_prompt(owner &arc.Arc[NotificationEntity], env &RenderEnvironment) !PromptView {
	mut model := owner.get().model.snapshot()
	defer { model.drop() }
	if model.kind != .language_server { return error('not a language server prompt') }
	mut view := PromptView{ notification: owner.downgrade(), host: owner.get().host.clone(), window_id: env.window_id }
	defer { view.drop() }
	if model.prompt[0].request.len == 0 {
		view.empty = true
		return view.clone()
	}
	mut request := model.prompt[0].request[0].clone()
	defer { request.drop() }
	view.icon = match request.level {
		.info { Icon.info }
		.warning { Icon.warning }
		.critical { Icon.x_circle }
	}
	view.icon_color = match request.level {
		.info { Color.muted }
		.warning { Color.warning }
		.critical { Color.error }
	}
	view.max_height = env.viewport_height * 0.8
	view.scroll = [model.prompt[0].scroll.clone()]
	view.lsp_name = request.lsp_name.clone()
	view.copy_text = request.message.clone()
	view.close << CloseControl{
		id:       if env.shift { 'suppress' } else { 'close' }
		icon:     if env.shift {
			.minimize
		} else {
			.close
		}
		suppress: env.shift
		tooltip:  if env.shift { 'Suppress' } else { 'Close' }
		action:   if env.shift {
			'SuppressNotification'
		} else {
			'menu::Cancel'
		}
		meta:     [if env.shift { 'Click to close' } else { 'Suppress with shift-click' }]
	}
	view.markdown = [model.prompt[0].markdown.clone()]
	view.markdown_style = markdown_style(&env.theme)
	for i in 0 .. request.actions.len {
		view.buttons << PromptButton{ owner: owner.clone(), index: i, title: request.actions[i].title.clone() }
	}
	return view.clone()
}

pub fn (view &PromptView) modifiers_changed() ! {
	if view.empty { return }
	if acquired := view.notification.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		view.host.get().perform(Effect{ kind: .notify, target: owner.get().native.resource().id, window_id: view.window_id })!
	}
}

pub fn (view &PromptView) copy() ! {
	if !view.empty {
		view.host.get().perform(Effect{ kind: .copy_text, window_id: view.window_id, text: view.copy_text.clone() })!
	}
}

pub fn (view &PromptView) click_close() ! {
	if view.empty { return }
	if acquired := view.notification.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		if view.close[0].suppress {
			view.host.get().perform(Effect{ kind: .emit_suppress, target: owner.get().native.resource().id, window_id: view.window_id })!
		} else {
			mut model := owner.get().model.snapshot()
			defer { model.drop() }
			model.prompt[0].dismiss_notification(view.host.get(), owner.get().native.resource().id, view.window_id)!
			owner.get().model.replace(model.clone())
		}
	}
}

pub struct WorkspaceHandles implements Owned, Drop {
pub mut:
	values []arc.Weak[Workspace]
}

pub fn (view &PromptView) click_url(url &string) ! {
	mut handles := WorkspaceHandles{ values: view.host.get().workspace_for_window(view.host.get().resource.resource(), view.window_id)! }
	defer { handles.drop() }
	if handles.values.len > 0 {
		if acquired := handles.values[0].upgrade() {
			mut owner := acquired
			defer { owner.drop() }
			view.host.get().perform(Effect{ kind: .open_url_or_file, target: owner.get().native.resource().id, window_id: view.window_id, text: url.clone() })!
			return
		}
	}
	view.host.get().perform(Effect{ kind: .open_url, window_id: view.window_id, text: url.clone() })!
}

pub fn (button &PromptButton) click() ! {
	mut response := select_option(&button.owner, button.index) or {
		button.owner.get().host.get().perform(Effect{ kind: .log_error, text: err.msg() })!
		return
	}
	defer { response.drop() }
	button.owner.get().host.get().schedule_response(button.owner.get().host.get().resource.resource(), &response)!
}
