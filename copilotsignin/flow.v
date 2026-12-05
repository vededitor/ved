// SPDX-License-Identifier: GPL-3.0-or-later
module copilotsignin

pub fn initiate_sign_in(copilot Entity, window WindowHandle, mut host Host) {
	initiate_sign_in_impl(copilot, false, window, mut host)
}

pub fn initiate_sign_out(copilot Entity, window WindowHandle, mut host Host) {
	copilot_toast('Signing out of Copilot Edit Predictions…', window, mut host)
	host.spawn_sign_out(SignOutContinuation{ window: window, tasks: [host.sign_out(&copilot)] })
}

pub fn reinstall_and_sign_in(copilot Entity, window WindowHandle, mut host Host) {
	mut reinstall_task := host.reinstall(&copilot)
	reinstall_task.drop()
	initiate_sign_in_impl(copilot, true, window, mut host)
}

pub fn open_copilot_code_verification_window(copilot &Entity, window WindowHandle, mut host Host) {
	bounds := host.window_bounds(window)
	width := f32(450)
	height := f32(350)
	host.open_window(WindowOptions{
		bounds:               Bounds{ x: bounds.x + bounds.width / 2 - width / 2, y: bounds.y + bounds.height / 2 - height / 2, width: width, height: height }
		floating:             true
		resizable:            false
		movable:              true
		transparent_titlebar: true
		title:                'Use GitHub Copilot in Zed'
		app_id:               host.app_id()
	}, WindowFactory{ product: .prediction, model: copilot.clone() }) or {
		host.log_error('Failed to open Copilot code verification window: ${err.msg()}')
	}
}

pub fn open_copilot_chat_code_verification_window(chat &Entity, window WindowHandle, mut host Host) {
	bounds := host.window_bounds(window)
	height := f32(450)
	width := f32(350)
	host.open_window(WindowOptions{
		bounds:               Bounds{ x: bounds.x + bounds.width / 2 - height / 2, y: bounds.y + bounds.height / 2 - width / 2, width: height, height: width }
		floating:             true
		resizable:            false
		movable:              true
		transparent_titlebar: true
	}, WindowFactory{ product: .chat, model: chat.clone() }) or {
		host.log_error('Failed to open Copilot Chat code verification window: ${err.msg()}')
	}
}

pub fn (factory &WindowFactory) build(identity Entity, window WindowHandle, mut host Host) Verification {
	return if factory.product == .prediction {
		Verification(new_code_verification(&factory.model, identity, window, mut host))
	} else {
		Verification(new_chat_verification(&factory.model, identity, window, mut host))
	}
}

pub fn copilot_toast(message ?string, window WindowHandle, mut host Host) {
	workspace := host.workspace_for_window(window) or { return }
	host.defer_toast(ToastCallback{ workspace: workspace, message: message })
}

pub fn (callback &ToastCallback) run(mut host Host) {
	if message := callback.message {
		host.show_toast(&callback.workspace, .copilot_status, message.clone())
	} else {
		host.dismiss_toast(&callback.workspace, .copilot_status)
	}
}

pub fn initiate_sign_in_impl(copilot Entity, is_reinstall bool, window WindowHandle, mut host Host) {
	initial := host.copilot_status(&copilot)
	if initial.kind == .disabled { host.start_copilot(&copilot, false, true) }
	status := host.copilot_status(&copilot)
	if status.kind == .starting {
		copilot_toast(if is_reinstall {
			'Copilot Edit Predictions is reinstalling…'
		} else {
			'Copilot Edit Predictions is starting…'
		}, window, mut host)
		host.spawn_startup(StartupContinuation{ window: window, models: [copilot], tasks: [status.starting_tasks[0].clone()] })
	} else {
		host.detach_task(host.sign_in(&copilot), false)
		open_copilot_code_verification_window(&copilot, window, mut host)
	}
}

pub struct StartupContinuation implements Owned {
pub:
	window WindowHandle
pub mut:
	models   []Entity
	tasks    []Entity
	complete bool
}

pub fn (mut task StartupContinuation) poll(mut host Host) bool {
	if task.complete { return true }
	if !host.poll_unit(&task.tasks[0]) { return false }
	complete_startup(&task, mut host)
	task.tasks = []Entity{}
	task.models = []Entity{}
	task.complete = true
	return true
}

fn complete_startup(task &StartupContinuation, mut host Host) {
	if !host.window_alive(task.window) {
		host.log_error('window has been dropped')
		return
	}
	model := &task.models[0]
	status := host.copilot_status(model)
	if status.kind == .authorized {
		copilot_toast('Copilot Edit Predictions has started.', task.window, mut host)
	} else {
		copilot_toast(none, task.window, mut host)
		host.detach_task(host.sign_in(model), true)
		open_copilot_code_verification_window(model, task.window, mut host)
	}
}

pub struct SignOutContinuation implements Owned {
pub:
	window WindowHandle
pub mut:
	tasks    []Entity
	complete bool
}

pub fn (mut task SignOutContinuation) poll(mut host Host) bool {
	if task.complete { return true }
	result := host.poll_result(&task.tasks[0])
	if result.state == .pending { return false }
	task.tasks = []Entity{}
	task.complete = true
	if !host.window_alive(task.window) { return true }
	if result.state == .ready {
		copilot_toast('Signed out of Copilot Edit Predictions', task.window, mut host)
	} else {
		if mut workspace := host.workspace_for_window(task.window) {
			host.show_error(&workspace, 'Error: ${result.error}')
			workspace.drop()
		} else {
			host.log_error(result.debug_error.clone())
		}
	}
	return true
}

pub struct ExecuteContinuation implements Owned {
pub:
	timeout_ms u64
pub mut:
	command  Command
	models   []Entity
	servers  []Entity
	requests []Entity
	complete bool
}

pub fn (mut task ExecuteContinuation) poll(mut host Host) bool {
	if task.complete { return true }
	if task.requests.len == 0 {
		command_arguments := if task.command.has_arguments {
			task.command.arguments.clone()
		} else {
			[]JsonValue{}
		}
		task.requests = [host.begin_execute_command(&task.servers[0], ExecuteCommandParams{ command: task.command.command.clone(), arguments: command_arguments }, task.timeout_ms)]
	}
	mut response := host.poll_execute_command(&task.requests[0])
	defer { response.release() }
	if response.state == .pending { return false }
	apply_execute_response(&task, &response, mut host)
	task.requests = []Entity{}
	task.servers = []Entity{}
	task.models = []Entity{}
	task.command = Command{}
	task.complete = true
	return true
}

fn apply_execute_response(task &ExecuteContinuation, response &ExecuteResponse, mut host Host) {
	if response.state != .ready || response.values.len == 0 { return }
	status := host.decode_sign_in_status(&response.values[0]) or { return }
	host.update_sign_in_status(&task.models[0], status)
}

pub fn new_code_verification(copilot &Entity, identity Entity, window WindowHandle, mut host Host) CopilotCodeVerification {
	host.register_window_should_close(window, .prediction)
	host.detach_subscription(host.subscribe_dismiss(DismissHook{ product: .prediction, window: window, owner: identity.downgrade() }))
	return CopilotCodeVerification{
		status:       host.copilot_status(copilot)
		identity:     identity
		window:       window
		focus:        host.new_focus()
		copilot:      copilot.clone()
		subscription: host.observe_model(copilot, identity.downgrade(), .code_verification)
	}
}

pub fn (view &CopilotCodeVerification) focus_handle() Entity { return view.focus.clone() }

pub fn (mut view CopilotCodeVerification) set_status(status Status, mut host Host) {
	view.status = status
	host.notify(&view.identity)
}

pub fn (mut view CopilotCodeVerification) observed(mut host Host) {
	status := host.copilot_status(&view.copilot)
	if status.kind in [.authorized, .unauthorized, .signing_in] {
		view.set_status(status, mut host)
	} else {
		host.emit_dismiss(&view.identity)
	}
}

pub fn (mut view CopilotCodeVerification) before_dismiss(mut host Host) bool {
	status := host.copilot_status(&view.copilot)
	if status.kind == .signing_in { host.detach_task(host.sign_out(&view.copilot), true) }
	return true
}

pub fn (mut view CopilotCodeVerification) window_should_close(mut host Host) bool {
	view.before_dismiss(mut host)
	return true
}

pub fn (mut view CopilotCodeVerification) dismissed(mut host Host) {
	host.remove_window(view.window)
	view.before_dismiss(mut host)
}

pub fn new_chat_verification(chat &Entity, identity Entity, window WindowHandle, mut host Host) CopilotChatCodeVerification {
	host.register_window_should_close(window, .chat)
	host.detach_subscription(host.subscribe_dismiss(DismissHook{ product: .chat, window: window, owner: identity.downgrade() }))
	return CopilotChatCodeVerification{
		status:       host.chat_status(chat)
		identity:     identity
		window:       window
		focus:        host.new_focus()
		copilot_chat: chat.clone()
		subscription: host.observe_model(chat, identity.downgrade(), .chat_verification)
	}
}

pub fn (view &CopilotChatCodeVerification) focus_handle() Entity { return view.focus.clone() }

pub fn (mut view CopilotChatCodeVerification) observed(mut host Host) {
	status := host.chat_status(&view.copilot_chat)
	should_dismiss := status.kind in [.authorized, .error]
	view.status = status
	host.notify(&view.identity)
	if should_dismiss { host.emit_dismiss(&view.identity) }
}

pub fn (mut view CopilotChatCodeVerification) before_dismiss(mut host Host) bool {
	status := host.chat_status(&view.copilot_chat)
	if status.kind in [.signing_in, .starting] {
		host.detach_task(host.chat_sign_out(&view.copilot_chat), true)
	}
	return true
}

pub fn (mut view CopilotChatCodeVerification) window_should_close(mut host Host) bool {
	view.before_dismiss(mut host)
	return true
}

pub fn (mut view CopilotChatCodeVerification) dismissed(mut host Host) {
	host.remove_window(view.window)
	view.before_dismiss(mut host)
}

pub fn new_configuration(is_authenticated Authentication, mode ConfigurationMode, identity Entity, mut host Host) ConfigurationView {
	mut statuses := []Status{}
	mut chat_statuses := []ChatStatus{}
	mut subscriptions := []NativeLease{}
	if mode == .edit_prediction {
		if mut state := host.try_app_state() {
			if mut copilot := host.try_get_or_init_copilot(&state) {
				statuses << host.copilot_status(&copilot)
				subscriptions << host.observe_model(&copilot, identity.downgrade(), .prediction_configuration)
				copilot.drop()
			}
			state.drop()
		}
	} else {
		if mut chat := host.global_chat() {
			chat_statuses << host.chat_status(&chat)
			subscriptions << host.observe_model(&chat, identity.downgrade(), .chat_configuration)
			chat.drop()
		}
	}
	return ConfigurationView{ identity: identity, is_authenticated: is_authenticated, edit_prediction: mode == .edit_prediction, copilot_status: statuses, chat_status: chat_statuses, subscriptions: subscriptions }
}

pub fn (mut view ConfigurationView) observed(model &Entity, mut host Host) {
	if view.edit_prediction {
		view.copilot_status = [host.copilot_status(model)]
	} else {
		view.chat_status = [host.chat_status(model)]
	}
	host.notify(&view.identity)
}

/// Renders the view compactly for an inline settings row (no labels,
/// content-sized buttons). The explanatory copy is expected to be shown
/// elsewhere (e.g. the row's left column).
pub fn (view ConfigurationView) compact() ConfigurationView {
	mut result := view
	result.is_compact = true
	return result
}

pub fn (view &ConfigurationView) is_starting() bool {
	return if view.edit_prediction {
		view.copilot_status.len > 0 && view.copilot_status[0].kind == .starting
	} else {
		view.chat_status.len > 0 && view.chat_status[0].kind == .starting
	}
}

pub fn (view &ConfigurationView) is_signing_in() bool {
	if view.edit_prediction {
		if view.copilot_status.len == 0 { return false }
		status := &view.copilot_status[0]
		return status.kind == .signing_in || (status.kind == .signed_out && status.awaiting_signing_in)
	}
	return view.chat_status.len > 0 && view.chat_status[0].kind in [.signing_in, .starting]
}

pub fn (view &ConfigurationView) is_error() bool {
	return if view.edit_prediction {
		view.copilot_status.len > 0 && view.copilot_status[0].kind == .error
	} else {
		view.chat_status.len > 0 && view.chat_status[0].kind == .error
	}
}

pub fn (view &ConfigurationView) has_no_status() bool {
	return if view.edit_prediction {
		view.copilot_status.len == 0
	} else {
		view.chat_status.len == 0
	}
}

pub fn (view &ConfigurationView) loading_message() ?string {
	product := if view.edit_prediction { 'Copilot Edit Predictions' } else { 'Copilot Chat' }
	if view.is_starting() { return 'Starting ${product}…' }
	if view.is_signing_in() { return 'Signing into ${product}…' }
	return none
}
