// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete destructors release the actual owned fields; arrays drop entries before freeing storage.
module workspacenotifications

import sync.arc

pub fn (mut value NotificationId) drop() {
	unsafe { value.type_key.free() }
	value.type_key = ''
	unsafe { value.element_id.free() }
	value.element_id = ''
	unsafe { value.name.free() }
	value.name = ''
}

pub fn (mut value Action) drop() {
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
	unsafe { value.url.free() }
	value.url = ''
}

pub fn (mut value Callback) drop() {
	value.capture.clear()
	unsafe { value.capture.free() }
	value.capture = []Native{}
	value.action.clear()
	unsafe { value.action.free() }
	value.action = []Action{}
}

pub fn (mut value ErrorAction) drop() {
	unsafe { value.label.free() }
	value.label = ''
	value.tooltip.clear()
	unsafe { value.tooltip.free() }
	value.tooltip = []string{}
	value.action.clear()
	unsafe { value.action.free() }
	value.action = []Action{}
}

pub fn (mut value WorkspaceError) drop() {
	unsafe { value.type_key.free() }
	value.type_key = ''
	unsafe { value.primary_text.free() }
	value.primary_text = ''
	value.secondary_text.clear()
	unsafe { value.secondary_text.free() }
	value.secondary_text = []string{}
	value.primary_action.drop()
	value.secondary_action.clear()
	unsafe { value.secondary_action.free() }
	value.secondary_action = []ErrorAction{}
}

pub fn (mut value ErrorInfo) drop() {
	unsafe { value.display.free() }
	value.display = ''
	unsafe { value.debug.free() }
	value.debug = ''
	unsafe { value.chain.free() }
	value.chain = ''
}

pub fn (mut value PromptAction) drop() {
	unsafe { value.title.free() }
	value.title = ''
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
}

pub fn (mut value PromptRequest) drop() {
	unsafe { value.lsp_name.free() }
	value.lsp_name = ''
	unsafe { value.message.free() }
	value.message = ''
	value.actions.clear()
	unsafe { value.actions.free() }
	value.actions = []PromptAction{}
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
}

pub fn (mut value PromptResponse) drop() {
	value.notification.drop()
	value.task.drop()
}

pub fn (mut value Content) drop() {
	unsafe { value.text.free() }
	value.text = ''
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
}

pub fn (mut value ContentBuilder) drop() {
	unsafe { value.text.free() }
	value.text = ''
	value.capture.clear()
	unsafe { value.capture.free() }
	value.capture = []Native{}
}

pub fn (mut value MenuEntry) drop() {
	unsafe { value.label.free() }
	value.label = ''
	value.callback.drop()
}

pub fn (mut value AutoHideState) drop() {
	value.fade.clear()
	unsafe { value.fade.free() }
	value.fade = []AutoHideFade{}
	value.task.clear()
	unsafe { value.task.free() }
	value.task = []Native{}
}

pub fn (mut value MessageNotification) drop() {
	value.focus.drop()
	value.scroll.drop()
	value.content.drop()
	value.secondary_text.clear()
	unsafe { value.secondary_text.free() }
	value.secondary_text = []string{}
	value.copy_text_value.clear()
	unsafe { value.copy_text_value.free() }
	value.copy_text_value = []string{}
	value.primary_text.clear()
	unsafe { value.primary_text.free() }
	value.primary_text = []string{}
	value.primary_callback.clear()
	unsafe { value.primary_callback.free() }
	value.primary_callback = []arc.Arc[Callback]{}
	value.secondary_message_value.clear()
	unsafe { value.secondary_message_value.free() }
	value.secondary_message_value = []string{}
	value.secondary_callback.clear()
	unsafe { value.secondary_callback.free() }
	value.secondary_callback = []arc.Arc[Callback]{}
	value.secondary_menu_entries.clear()
	unsafe { value.secondary_menu_entries.free() }
	value.secondary_menu_entries = []MenuEntry{}
	value.more_info_text.clear()
	unsafe { value.more_info_text.free() }
	value.more_info_text = []string{}
	value.more_info_url_value.clear()
	unsafe { value.more_info_url_value.free() }
	value.more_info_url_value = []arc.Arc[string]{}
	value.title.clear()
	unsafe { value.title.free() }
	value.title = []string{}
	value.auto_hide.clear()
	unsafe { value.auto_hide.free() }
	value.auto_hide = []AutoHideState{}
}

pub fn (mut value LanguageServerPrompt) drop() {
	value.focus.drop()
	value.request.clear()
	unsafe { value.request.free() }
	value.request = []PromptRequest{}
	value.scroll.drop()
	value.markdown.drop()
	value.dismiss_task.clear()
	unsafe { value.dismiss_task.free() }
	value.dismiss_task = []Native{}
}

pub fn (mut value NotificationModel) drop() {
	value.message.clear()
	unsafe { value.message.free() }
	value.message = []MessageNotification{}
	value.prompt.clear()
	unsafe { value.prompt.free() }
	value.prompt = []LanguageServerPrompt{}
}

pub fn (mut value NativeList) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []Native{}
}

pub fn (mut value NotificationEntity) drop() {
	value.native.drop()
	value.model.drop()
	value.subscriptions.drop()
	value.host.drop()
}

pub fn (mut value View) drop() {
	value.entities.clear()
	unsafe { value.entities.free() }
	value.entities = []arc.Arc[NotificationEntity]{}
	value.foreign.clear()
	unsafe { value.foreign.free() }
	value.foreign = []Native{}
}

pub fn (mut value Entry) drop() {
	value.id.drop()
	value.view.drop()
}

pub fn (mut value Notifications) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []Entry{}
}

pub fn (mut value WorkspaceData) drop() {
	value.notifications.drop()
	value.suppressed.clear()
	unsafe { value.suppressed.free() }
	value.suppressed = []NotificationId{}
}

pub fn (mut value Workspace) drop() {
	value.native.drop()
	value.state.drop()
	value.host.drop()
	value.toast_tasks.drop()
}

pub fn (mut value Toast) drop() {
	value.id.drop()
	unsafe { value.message.free() }
	value.message = ''
	value.on_click.clear()
	unsafe { value.on_click.free() }
	value.on_click = []ToastClick{}
}

pub fn (mut value ToastClick) drop() {
	unsafe { value.message.free() }
	value.message = ''
	value.callback.drop()
}

pub fn (mut value ToastTask) drop() {
	value.id.drop()
	value.task.drop()
}

pub fn (mut value ToastTasks) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []ToastTask{}
}

pub fn (mut value NotificationBuilder) drop() {
	unsafe { value.message.free() }
	value.message = ''
	value.error_value.clear()
	unsafe { value.error_value.free() }
	value.error_value = []WorkspaceError{}
	value.prompt.clear()
	unsafe { value.prompt.free() }
	value.prompt = []PromptRequest{}
	value.capture.clear()
	unsafe { value.capture.free() }
	value.capture = []Native{}
}

pub fn (mut value AppEntry) drop() {
	value.id.drop()
	value.builder.drop()
}

pub fn (mut value AppNotifications) drop() {
	value.app_notifications.clear()
	unsafe { value.app_notifications.free() }
	value.app_notifications = []AppEntry{}
}

pub fn (mut value WindowWorkspaces) drop() {
	value.workspaces.clear()
	unsafe { value.workspaces.free() }
	value.workspaces = []arc.Weak[Workspace]{}
}

pub fn (mut value WindowList) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []WindowWorkspaces{}
}

pub fn (mut value AppController) drop() {
	value.registry.drop()
	value.windows.drop()
	value.host.drop()
}

pub fn (mut value DeferredAppOperation) drop() {
	value.app.drop()
	value.id.drop()
	value.builder.clear()
	unsafe { value.builder.free() }
	value.builder = []arc.Arc[NotificationBuilder]{}
}

pub fn (mut value ErrorPrompt) drop() {
	unsafe { value.message.free() }
	value.message = ''
	unsafe { value.detail.free() }
	value.detail = ''
	value.actions.clear()
	unsafe { value.actions.free() }
	value.actions = []string{}
}

pub fn (mut value ErrorDetailCallback) drop() {
	value.capture.clear()
	unsafe { value.capture.free() }
	value.capture = []Native{}
}

pub fn (mut value NotifyTask) drop() {
	value.source.drop()
	value.workspace.clear()
	unsafe { value.workspace.free() }
	value.workspace = []arc.Weak[Workspace]{}
	value.host.drop()
	unsafe { value.prompt_message.free() }
	value.prompt_message = ''
	value.detail.clear()
	unsafe { value.detail.free() }
	value.detail = []arc.Arc[ErrorDetailCallback]{}
	value.prompt_task.clear()
	unsafe { value.prompt_task.free() }
	value.prompt_task = []Native{}
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []Native{}
}

pub fn (mut value Effect) drop() {
	unsafe { value.text.free() }
	value.text = ''
	value.actions.clear()
	unsafe { value.actions.free() }
	value.actions = []Action{}
}

pub fn (mut value CreateRequest) drop() {
	unsafe { value.text.free() }
	value.text = ''
}

pub fn (mut value TaskReply) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []Native{}
	value.error_info.drop()
}

pub fn (mut value Observation) drop() {
	value.id.drop()
	value.notification.clear()
	unsafe { value.notification.free() }
	value.notification = []arc.Weak[NotificationEntity]{}
	value.workspace.clear()
	unsafe { value.workspace.free() }
	value.workspace = []arc.Weak[Workspace]{}
}

pub fn (mut value Backend) drop() {
	value.resource.drop()
}

pub fn (mut value ErrorOwner) drop() {
	value.value.drop()
}

pub fn (mut value Fallbacks) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []string{}
}

pub fn (mut value TextStyle) drop() {
	unsafe { value.font_family.free() }
	value.font_family = ''
	value.fallbacks.drop()
	value.native.clear()
	unsafe { value.native.free() }
	value.native = []Native{}
}

pub fn (mut value TextRefinement) drop() {
	value.font_family.clear()
	unsafe { value.font_family.free() }
	value.font_family = []string{}
	value.fallbacks.drop()
}

pub fn (mut value ThemeInputs) drop() {
	unsafe { value.ui_font_family.free() }
	value.ui_font_family = ''
	value.ui_fallbacks.drop()
	unsafe { value.buffer_font_family.free() }
	value.buffer_font_family = ''
	value.buffer_fallbacks.drop()
	value.base_style.drop()
}

pub fn (mut value MarkdownStyle) drop() {
	value.base.drop()
	value.inline_code.drop()
	value.link.drop()
}

pub fn (mut value RenderEnvironment) drop() {
	value.theme.drop()
}

pub fn (mut value ButtonView) drop() {
	unsafe { value.id.free() }
	value.id = ''
	unsafe { value.label.free() }
	value.label = ''
	unsafe { value.icon_size.free() }
	value.icon_size = ''
	value.url.clear()
	unsafe { value.url.free() }
	value.url = []arc.Arc[string]{}
}

pub fn (mut value CloseControl) drop() {
	unsafe { value.id.free() }
	value.id = ''
	unsafe { value.tooltip.free() }
	value.tooltip = ''
	unsafe { value.action.free() }
	value.action = ''
	value.meta.clear()
	unsafe { value.meta.free() }
	value.meta = []string{}
}

pub fn (mut value SecondaryMenu) drop() {
	value.notification.drop()
	value.host.drop()
	value.entries.clear()
	unsafe { value.entries.free() }
	value.entries = []MenuEntry{}
	unsafe { value.id.free() }
	value.id = ''
	unsafe { value.trigger_id.free() }
	value.trigger_id = ''
	unsafe { value.icon_size.free() }
	value.icon_size = ''
	unsafe { value.tooltip.free() }
	value.tooltip = ''
}

pub fn (mut value MessageView) drop() {
	value.notification.drop()
	value.host.drop()
	unsafe { value.wrapper_id.free() }
	value.wrapper_id = ''
	unsafe { value.frame_id.free() }
	value.frame_id = ''
	unsafe { value.content_id.free() }
	value.content_id = ''
	value.title.clear()
	unsafe { value.title.free() }
	value.title = []string{}
	value.copy_text.clear()
	unsafe { value.copy_text.free() }
	value.copy_text = []string{}
	unsafe { value.copy_id.free() }
	value.copy_id = ''
	unsafe { value.copy_tooltip.free() }
	value.copy_tooltip = ''
	value.close.clear()
	unsafe { value.close.free() }
	value.close = []CloseControl{}
	unsafe { value.icon_size.free() }
	value.icon_size = ''
	unsafe { value.max_width_token.free() }
	value.max_width_token = ''
	value.content.drop()
	value.scroll.drop()
	value.secondary_text.clear()
	unsafe { value.secondary_text.free() }
	value.secondary_text = []string{}
	value.buttons.clear()
	unsafe { value.buttons.free() }
	value.buttons = []ButtonView{}
	value.secondary_menu.clear()
	unsafe { value.secondary_menu.free() }
	value.secondary_menu = []SecondaryMenu{}
}

pub fn (mut value PromptButton) drop() {
	value.owner.drop()
	unsafe { value.title.free() }
	value.title = ''
}

pub fn (mut value PromptView) drop() {
	value.notification.drop()
	value.host.drop()
	unsafe { value.id.free() }
	value.id = ''
	unsafe { value.group.free() }
	value.group = ''
	value.scroll.clear()
	unsafe { value.scroll.free() }
	value.scroll = []Native{}
	unsafe { value.lsp_name.free() }
	value.lsp_name = ''
	unsafe { value.copy_id.free() }
	value.copy_id = ''
	unsafe { value.copy_text.free() }
	value.copy_text = ''
	unsafe { value.copy_tooltip.free() }
	value.copy_tooltip = ''
	value.close.clear()
	unsafe { value.close.free() }
	value.close = []CloseControl{}
	value.markdown.clear()
	unsafe { value.markdown.free() }
	value.markdown = []Native{}
	value.markdown_style.drop()
	value.buttons.clear()
	unsafe { value.buttons.free() }
	value.buttons = []PromptButton{}
}

pub fn (mut value WorkspaceHandles) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []arc.Weak[Workspace]{}
}

pub fn (mut value StringList) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []string{}
}

pub fn (mut value PreviewExample) drop() {
	unsafe { value.label.free() }
	value.label = ''
	value.notification.drop()
}

pub fn (mut value PreviewGroup) drop() {
	unsafe { value.title.free() }
	value.title = ''
	value.examples.clear()
	unsafe { value.examples.free() }
	value.examples = []PreviewExample{}
}

pub fn (mut value Preview) drop() {
	value.groups.clear()
	unsafe { value.groups.free() }
	value.groups = []PreviewGroup{}
}
