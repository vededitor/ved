module extensionsuggestions

import sync.arc

pub fn init(mut app App) {
	services := app.services.get()
	services.register_observer(services.id, Observer{kind: .new_workspace}) or { panic(err) }
}

pub fn observe_new_workspace(mut workspace Workspace, has_window bool, mut app App) {
	if !has_window { return }
	services := app.services.get()
	for kind in [ObserverKind.language_detected, .item_added, .extensions_updated] {
		services.register_observer(services.id, Observer{kind: kind, workspace_id: workspace.id}) or { panic(err) }
	}
}

pub fn dispatch_event(mut workspace Workspace, event Event, mut app App) {
	match event.kind {
		.language_detected {
			if event.buffers.len == 1 { suggest_for_buffer(mut workspace, event.buffers[0].clone(), mut app) }
		}
		.item_added {
			if event.item.kind == .editor && event.item.buffer_count == 1 && event.item.buffers.len == 1 {
				suggest_for_buffer(mut workspace, event.item.buffers[0].clone(), mut app)
			}
		}
		.extensions_updated {
			for extension_id in app.store.installed_extensions {
				id := notification_id(&extension_id)
				dismiss_notification(mut workspace, &id)
			}
		}
		.other {}
	}
}

pub fn language_extension_key(extension_id &string) string {
	return '${*extension_id}_extension_suggest'
}

pub fn suggestion_dismissed(extension_id &string, mut app App) bool {
	key := language_extension_key(extension_id)
	services := app.services.get()
	result := services.read_kvp(services.id, &key) or {
		app.errors << err.msg()
		return true
	}
	return result.value != none
}

pub fn dismiss_suggestion(extension_id &string, mut app App) {
	key := language_extension_key(extension_id)
	app.pending_writes << WriteTask{services: app.services.clone(), key: key, value: 'dismissed'.to_owned()}
	id := notification_id(extension_id)
	services := app.services.get()
	for workspace_id in services.workspace_ids(services.id) {
		services.dismiss_workspace(services.id, workspace_id, &id) or {}
	}
}

pub fn notification_id(extension_id &string) NotificationId {
	return NotificationId{extension_id: extension_id.clone()}
}

pub fn is_active_in_some_pane(workspace &Workspace, buffer &arc.Arc[Buffer]) bool {
	for pane in workspace.panes {
		if pane.active_item.kind == .editor && pane.active_item.buffer_count == 1 && pane.active_item.buffers.len == 1 {
			if pane.active_item.buffers[0].get().id == buffer.get().id { return true }
		}
	}
	return false
}

pub fn suggest_for_buffer(mut workspace Workspace, owner arc.Arc[Buffer], mut app App) {
	if !is_active_in_some_pane(&workspace, &owner) { return }
	buffer := owner.get()
	file := buffer.file or { return }
	services := app.services.get()
	if language := buffer.language {
		if !language.plain_text {
			suggestion := services.additional_suggestion(services.id, &language.name) or { return }
			builder := MarkdownBuilder{suggestion: suggestion.clone()}
			show_suggestion(mut workspace, &suggestion.extension_id, mut app, builder)
			return
		}
	}
	if services.language_for_file(services.id, &file, &buffer.rope) { return }
	suggestion := services.file_suggestion(services.id, &file.path) or { return }
	builder := FileBuilder{suggestion: suggestion.clone()}
	show_suggestion(mut workspace, &suggestion.extension_id, mut app, builder)
}

pub struct MarkdownBuilder {
pub:
	suggestion AdditionalSuggestion
}

pub fn (builder &MarkdownBuilder) build() NotificationContent {
	return NotificationContent{
		body: NotificationBody{kind: .markdown, markdown: [arc.new(Markdown{text: builder.suggestion.description.clone()})]}
		title: builder.suggestion.title.clone()
		more_info_message: 'Learn more'
		more_info_url: builder.suggestion.docs_url.clone()
		primary_message: builder.suggestion.install_message.clone()
		secondary_message: "Don't show again"
	}
}

pub struct FileBuilder {
pub:
	suggestion SuggestedExtension
}

pub fn (builder &FileBuilder) build() NotificationContent {
	return NotificationContent{
		body: NotificationBody{kind: .plain, text: "Do you want to install the recommended '${builder.suggestion.extension_id}' extension for '${builder.suggestion.file_name_or_extension}' files?"}
		primary_message: 'Yes, install extension'
		secondary_message: "No, don't install it"
	}
}

pub fn has_notification(workspace &Workspace, id &NotificationId) bool {
	for notification in workspace.notifications {
		if notification.id.namespace == id.namespace && notification.id.extension_id == id.extension_id { return true }
	}
	return false
}

pub fn dismiss_notification(mut workspace Workspace, id &NotificationId) {
	mut keep := []Notification{}
	for workspace.notifications.len > 0 {
		entry := workspace.notifications.pop_left()
		if entry.id.namespace == id.namespace && entry.id.extension_id == id.extension_id {
			drop_owned(entry)
		} else { keep << entry }
	}
	workspace.notifications = keep
}

pub fn show_suggestion(mut workspace Workspace, extension_id &string, mut app App, builder NotificationBuilder) {
	id := notification_id(extension_id)
	if has_notification(&workspace, &id) || !app.settings.suggest_extensions { return }
	if *extension_id in app.store.installed_extensions || *extension_id in app.store.outstanding_operations { return }
	if app.settings.auto_install_extensions[*extension_id] { return }
	if suggestion_dismissed(extension_id, mut app) { return }
	shared_id := arc.new(extension_id.clone())
	workspace.notifications << Notification{
		id: id
		content: builder.build()
		primary: ExtensionAction{extension_id: shared_id.clone()}
		secondary: ExtensionAction{extension_id: shared_id.clone(), dismiss: true}
	}
}

pub fn activate(action &ExtensionAction, mut app App) {
	if action.dismiss {
		dismiss_suggestion(action.extension_id.get(), mut app)
	} else {
		services := app.services.get()
		services.install_latest_extension(services.id, action.extension_id.clone()) or { app.errors << err.msg() }
	}
}

pub fn render_markdown(notification &Notification, window Window, app &App) !MarkdownElement {
	if notification.content.body.kind != .markdown || notification.content.body.markdown.len != 1 {
		return error('notification has no markdown body')
	}
	services := app.services.get()
	return MarkdownElement{
		markdown: notification.content.body.markdown[0].clone()
		style: services.markdown_style(services.id, window)
		text_size_rem: services.default_text_size_rem(services.id)
	}
}

pub fn disable_extension_suggestions(mut app App) {
	app.pending_settings << SettingsTask{services: app.services.clone()}
}

pub fn activate_menu(action SuggestionMenuAction, mut app App) {
	match action {
		.disable_suggestions { disable_extension_suggestions(mut app) }
	}
}
