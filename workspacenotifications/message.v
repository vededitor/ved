// SPDX-License-Identifier: GPL-3.0-or-later
// MessageNotification constructors, fluent owned builders and callbacks.
module workspacenotifications

import sync.arc

pub fn new_message(message string, host &Backend, window_id u64) !MessageNotification {
	return new_from_builder(arc.new(ContentBuilder{ text: message }), host, window_id)!
}

pub fn new_from_builder(content arc.Arc[ContentBuilder], host &Backend, window_id u64) !MessageNotification {
	mut owner := content
	defer { owner.drop() }
	mut focus := host.construct(CreateRequest{ kind: .focus, window_id: window_id })!
	defer { focus.drop() }
	mut scroll := host.construct(CreateRequest{ kind: .scroll, window_id: window_id })!
	defer { scroll.drop() }
	return MessageNotification{ focus: focus.clone(), scroll: scroll.clone(), content: owner.clone() }
}

pub fn (message &MessageNotification) focus_handle() Native { return message.focus.clone() }

pub fn (mut message MessageNotification) dismiss(host &Backend, target u64, window_id u64) ! {
	host.perform(Effect{ kind: .emit_dismiss, target: target, window_id: window_id })!
}

pub fn (mut message MessageNotification) on_hover_changed(hovering bool, host &Backend, target u64, window_id u64) ! {
	if message.auto_hide.len > 0 {
		message.auto_hide[0].set_hovered(hovering, host, target, window_id)!
	}
}

pub fn (message &MessageNotification) opacity(host &Backend) !f32 {
	if message.auto_hide.len > 0 { return message.auto_hide[0].opacity(host)! }
	return 1
}

pub fn (message &MessageNotification) needs_animation_frame() bool {
	return message.auto_hide.len > 0 && message.auto_hide[0].needs_animation_frame()
}

pub fn (message MessageNotification) auto_dismiss(severity ErrorSeverity, host &Backend) !MessageNotification {
	mut value := message
	defer { value.drop() }
	if duration := severity_delay(severity) { value.auto_hide = [auto_hide_state(duration, host)!] }
	return value.clone()
}

pub fn from_workspace_error(error_value WorkspaceError, host &Backend, window_id u64) !MessageNotification {
	mut input := ErrorOwner{ value: error_value }
	defer { input.drop() }
	mut value := new_message(input.value.primary_text.clone(), host, window_id)!
	defer { value.drop() }
	value.content_icon_value = .warning
	value.content_color = .error
	value.button_style_value = .outlined
	value.copy_text_value = [input.value.primary_text.clone()]
	value.suppress_button = false
	value.secondary_text = input.value.secondary_text.clone()
	value.primary_text = [input.value.primary_action.label.clone()]
	value.primary_icon_value = input.value.primary_action.icon
	value.primary_callback = [callback_for_action(&input.value.primary_action)]
	if input.value.secondary_action.len > 0 {
		mut action := input.value.secondary_action[0].clone()
		defer { action.drop() }
		value.secondary_message_value = [action.label.clone()]
		value.secondary_icon_value = action.icon
		value.secondary_callback = [callback_for_action(&action)]
	}
	if duration := severity_delay(input.value.severity) {
		value.auto_hide = [auto_hide_state(duration, host)!]
	}
	return value.clone()
}

fn callback_for_action(action &ErrorAction) arc.Arc[Callback] {
	return arc.new(Callback{
		kind:   if action.handler == .dismiss {
			CallbackKind.dismiss
		} else {
			CallbackKind.dispatch_action
		}
		action: action.action.clone()
	})
}

pub struct ErrorOwner implements Owned, Drop {
pub mut:
	value WorkspaceError
}

pub fn (message MessageNotification) button_style(style ButtonStyle) MessageNotification {
	mut value := message
	value.button_style_value = style
	return value
}

pub fn (message MessageNotification) primary_message(text string) MessageNotification {
	mut value := message
	value.primary_text = [text]
	return value
}

pub fn (message MessageNotification) primary_icon(icon Icon) MessageNotification {
	mut value := message
	value.primary_icon_value = ActionIcon{ name: icon }
	return value
}

pub fn (message MessageNotification) primary_end_icon(icon Icon) MessageNotification {
	mut value := message
	value.primary_icon_value = ActionIcon{ name: icon, position: .end }
	return value
}

pub fn (message MessageNotification) primary_icon_color(color Color) MessageNotification {
	mut value := message
	value.primary_color = color
	return value
}

pub fn (message MessageNotification) primary_on_click(callback Callback) MessageNotification {
	mut value := message
	value.primary_callback = [arc.new(callback)]
	return value
}

pub fn (message MessageNotification) primary_on_click_arc(callback arc.Arc[Callback]) MessageNotification {
	mut value := message
	value.primary_callback = [callback]
	return value
}

pub fn (message MessageNotification) secondary_message(text string) MessageNotification {
	mut value := message
	value.secondary_message_value = [text]
	return value
}

pub fn (message MessageNotification) secondary_icon(icon Icon) MessageNotification {
	mut value := message
	value.secondary_icon_value = ActionIcon{ name: icon }
	return value
}

pub fn (message MessageNotification) secondary_end_icon(icon Icon) MessageNotification {
	mut value := message
	value.secondary_icon_value = ActionIcon{ name: icon, position: .end }
	return value
}

pub fn (message MessageNotification) secondary_icon_color(color Color) MessageNotification {
	mut value := message
	value.secondary_color = color
	return value
}

pub fn (message MessageNotification) secondary_on_click(callback Callback) MessageNotification {
	mut value := message
	value.secondary_callback = [arc.new(callback)]
	return value
}

pub fn (message MessageNotification) more_info_message(text string) MessageNotification {
	mut value := message
	value.more_info_text = [text]
	return value
}

pub fn (message MessageNotification) more_info_url(url string) MessageNotification {
	mut value := message
	value.more_info_url_value = [arc.new(url)]
	return value
}

pub fn (message MessageNotification) show_close_button(show bool) MessageNotification {
	mut value := message
	value.close_button = show
	return value
}

pub fn (message MessageNotification) show_suppress_button(show bool) MessageNotification {
	mut value := message
	value.suppress_button = show
	return value
}

pub fn (message MessageNotification) with_title(title string) MessageNotification {
	mut value := message
	value.title = [title]
	return value
}

pub fn (message MessageNotification) secondary_content(text string) MessageNotification {
	mut value := message
	value.secondary_text = [text]
	return value
}

pub fn (message MessageNotification) copy_text(text string) MessageNotification {
	mut value := message
	value.copy_text_value = [text]
	return value
}

pub fn (message MessageNotification) secondary_menu_entry(label string, callback Callback) MessageNotification {
	mut value := message
	value.secondary_menu_entries << MenuEntry{ label: label, callback: arc.new(callback) }
	return value
}

pub fn (message MessageNotification) content_icon(icon Icon, color Color) MessageNotification {
	mut value := message
	value.content_icon_value = icon
	value.content_color = color
	return value
}
