// SPDX-License-Identifier: GPL-3.0-or-later
// Workspace notification insertion, suppression, subscriptions and toast policy.
module workspacenotifications

import sync.arc

pub fn workspace(owner Native, host arc.Arc[Backend], window_id u64) arc.Arc[Workspace] {
	return arc.new(Workspace{ native: owner, state: share(WorkspaceData{}), host: host, window_id: window_id, toast_tasks: share(ToastTasks{}) })
}

pub fn (notifications &'a Notifications) deref['a]() &'a []Entry { return &notifications.values }

pub fn (mut notifications Notifications) deref_mut(update fn (mut []Entry)) {
	update(mut notifications.values)
}

pub fn (workspace &Workspace) has_notification(id &NotificationId) bool {
	mut state := workspace.state.snapshot()
	defer { state.drop() }
	for i in 0 .. state.notifications.values.len {
		if state.notifications.values[i].id == *id { return true }
	}
	return false
}

pub fn (workspace &Workspace) is_notification_suppressed(id NotificationId) bool {
	mut state := workspace.state.snapshot()
	defer { state.drop() }
	return id in state.suppressed
}

pub fn (workspace &Workspace) dismiss_notification(id &NotificationId) ! {
	mut state := workspace.state.snapshot()
	defer { state.drop() }
	mut retained := []Entry{}
	for i in 0 .. state.notifications.values.len {
		if state.notifications.values[i].id == *id {
			workspace.host.get().perform(Effect{ kind: .notify, target: workspace.native.resource().id, window_id: workspace.window_id })!
		} else {
			retained << state.notifications.values[i].clone()
		}
	}
	state.notifications.values = retained
	workspace.state.replace(state.clone())
}

pub fn (workspace &Workspace) clear_all_notifications() ! {
	mut state := workspace.state.snapshot()
	defer { state.drop() }
	state.notifications.values.clear()
	workspace.state.replace(state.clone())
	workspace.host.get().perform(Effect{ kind: .notify, target: workspace.native.resource().id, window_id: workspace.window_id })!
}

pub fn (workspace &Workspace) suppress_notification(id &NotificationId) ! {
	workspace.dismiss_notification(id)!
	mut state := workspace.state.snapshot()
	defer { state.drop() }
	if *id !in state.suppressed { state.suppressed << id.clone() }
	workspace.state.replace(state.clone())
}

pub fn show_notification(owner &arc.Arc[Workspace], id NotificationId, builder arc.Arc[NotificationBuilder]) ! {
	mut build := builder
	defer { build.drop() }
	show_notification_without_handling_dismiss_events(owner, &id, &build, .workspace)!
}

pub fn show_notification_without_handling_dismiss_events(owner &arc.Arc[Workspace], id &NotificationId, builder &arc.Arc[NotificationBuilder], events ?NotificationScope) ! {
	if owner.get().is_notification_suppressed(id.clone()) { return }
	owner.get().dismiss_notification(id)!
	mut view := build_view(builder.get(), owner)!
	defer { view.drop() }
	if scope := events {
		for i in 0 .. view.entities.len {
			mut entity := view.entities[i].clone()
			defer { entity.drop() }
			subscribe_notification(&entity, owner, id, scope)!
		}
	}
	mut state := owner.get().state.snapshot()
	defer { state.drop() }
	state.notifications.values << Entry{ id: id.clone(), view: view.clone() }
	owner.get().state.replace(state.clone())
	owner.get().host.get().perform(Effect{ kind: .notify, target: owner.get().native.resource().id, window_id: owner.get().window_id })!
}

fn subscribe_notification(notification &arc.Arc[NotificationEntity], workspace &arc.Arc[Workspace], id &NotificationId, scope NotificationScope) ! {
	mut subscriptions := notification.get().subscriptions.snapshot()
	defer { subscriptions.drop() }
	for kind in [ObservationKind.dismiss, .suppress] {
		mut subscription := workspace.get().host.get().subscribe(Observation{ kind: kind, scope: scope, id: id.clone(), notification: [notification.downgrade()], workspace: [workspace.downgrade()] })!
		defer { subscription.drop() }
		subscriptions.values << subscription.clone()
	}
	notification.get().subscriptions.replace(subscriptions.clone())
}

fn build_view(builder &NotificationBuilder, workspace &arc.Arc[Workspace]) !View {
	match builder.kind {
		.custom { return builder.build(builder, workspace.get())! }
		.message {
			message := new_message(builder.message.clone(), workspace.get().host.get(), workspace.get().window_id)!
			return View{ entities: [message_entity(message, workspace.get().host.clone(), workspace.get().window_id)!] }
		}
		.error {
			message := from_workspace_error(builder.error_value[0].clone(), workspace.get().host.get(), workspace.get().window_id)!
			return View{ entities: [message_entity(message, workspace.get().host.clone(), workspace.get().window_id)!] }
		}
		.language_server {
			prompt := new_language_prompt(builder.prompt[0].clone(), workspace.get().host.get(), workspace.get().window_id)!
			return View{ entities: [prompt_entity(prompt, workspace.get().host.clone(), workspace.get().window_id)!] }
		}
	}
}

pub fn message_entity(message MessageNotification, host arc.Arc[Backend], window_id u64) !arc.Arc[NotificationEntity] {
	mut value := message
	defer { value.drop() }
	mut service := host
	defer { service.drop() }
	mut entity := service.get().construct(CreateRequest{ kind: .message_entity, window_id: window_id })!
	defer { entity.drop() }
	return arc.new(NotificationEntity{ native: entity.clone(), model: share(NotificationModel{ message: [value.clone()] }), subscriptions: share(NativeList{}), host: service.clone(), window_id: window_id })
}

pub fn prompt_entity(prompt LanguageServerPrompt, host arc.Arc[Backend], window_id u64) !arc.Arc[NotificationEntity] {
	mut value := prompt
	defer { value.drop() }
	mut service := host
	defer { service.drop() }
	mut entity := service.get().construct(CreateRequest{ kind: .prompt_entity, window_id: window_id })!
	defer { entity.drop() }
	return arc.new(NotificationEntity{ native: entity.clone(), model: share(NotificationModel{ kind: .language_server, prompt: [value.clone()] }), subscriptions: share(NativeList{}), host: service.clone(), window_id: window_id })
}

pub fn show_error(owner &arc.Arc[Workspace], error_value WorkspaceError) ! {
	mut value := ErrorOwner{ value: error_value }
	defer { value.drop() }
	show_notification(owner, unique_type(value.value.type_key.clone()), arc.new(NotificationBuilder{ kind: .error, error_value: [value.value.clone()] }))!
}

pub fn show_toast(owner &arc.Arc[Workspace], toast Toast) ! {
	mut value := toast
	defer { value.drop() }
	owner.get().dismiss_notification(&value.id)!
	if !owner.get().is_notification_suppressed(value.id.clone()) {
		owner.get().dismiss_notification(&value.id)!
		mut message := new_message(value.message.clone(), owner.get().host.get(), owner.get().window_id)!
		defer { message.drop() }
		if value.on_click.len > 0 {
			message.primary_text = [value.on_click[0].message.clone()]
			message.primary_callback = [value.on_click[0].callback.clone()]
		}
		mut entity := message_entity(message.clone(), owner.get().host.clone(), owner.get().window_id)!
		defer { entity.drop() }
		subscribe_notification(&entity, owner, &value.id, .workspace)!
		mut state := owner.get().state.snapshot()
		defer { state.drop() }
		state.notifications.values << Entry{ id: value.id.clone(), view: View{ entities: [entity.clone()] } }
		owner.get().state.replace(state.clone())
		owner.get().host.get().perform(Effect{ kind: .notify, target: owner.get().native.resource().id, window_id: owner.get().window_id })!
	}
	if value.autohide {
		mut task := owner.get().host.get().start_timer(5_000_000_000)!
		defer { task.drop() }
		mut tasks := owner.get().toast_tasks.snapshot()
		defer { tasks.drop() }
		tasks.values << ToastTask{ id: value.id.clone(), task: task.clone() }
		owner.get().toast_tasks.replace(tasks.clone())
	}
}

pub fn (workspace &Workspace) dismiss_toast(id &NotificationId) ! {
	workspace.dismiss_notification(id)!
}

pub fn (workspace &Workspace) poll_toasts() ! {
	mut tasks := workspace.toast_tasks.snapshot()
	defer { tasks.drop() }
	mut retained := []ToastTask{}
	for i in 0 .. tasks.values.len {
		mut reply := workspace.host.get().poll(workspace.host.get().resource.resource(), &tasks.values[i].task)!
		defer { reply.drop() }
		if reply.status == .pending {
			retained << tasks.values[i].clone()
		} else if reply.status == .ready {
			workspace.dismiss_toast(&tasks.values[i].id)!
		} else {
			workspace.host.get().perform(Effect{ kind: .log_error, text: reply.error_info.debug.clone() })!
		}
	}
	workspace.toast_tasks.replace(ToastTasks{ values: retained })
}

pub fn show_initial_notifications(owner &arc.Arc[Workspace], app &AppController) ! {
	mut state := app.registry.snapshot()
	defer { state.drop() }
	for i in 0 .. state.app_notifications.len {
		mut entry := state.app_notifications[i].clone()
		defer { entry.drop() }
		show_notification_without_handling_dismiss_events(owner, &entry.id, &entry.builder, .application)!
	}
}

pub fn show_language_server_prompt(owner &arc.Arc[Workspace], request &PromptRequest) ! {
	if request.actions.len == 0 {
		mut data := owner.get().state.snapshot()
		defer { data.drop() }
		for i in 0 .. data.notifications.values.len {
			mut view := data.notifications.values[i].view.clone()
			defer { view.drop() }
			for j in 0 .. view.entities.len {
				mut model := view.entities[j].get().model.snapshot()
				defer { model.drop() }
				if model.kind != .language_server || model.prompt[0].request.len == 0 { continue }
				mut previous := model.prompt[0].request[0].clone()
				defer { previous.drop() }
				if previous.actions.len == 0 && previous.level == request.level && previous.lsp_name == request.lsp_name && previous.message == request.message {
					return
				}
			}
		}
	}
	show_notification(owner, composite_type('LanguageServerPrompt', 'u64:${request.id}'), arc.new(NotificationBuilder{ kind: .language_server, prompt: [request.clone()] }))!
}
