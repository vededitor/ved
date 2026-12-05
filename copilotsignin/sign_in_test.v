// vtest vflags: -ownership
module copilotsignin

fn no_release(_ u64) {}

fn ent(id u64) Entity { return entity(NativeLease{ id: id, release: no_release }) }

fn unauthenticated(_ &NativeLease, mut _ Host) bool { return false }

fn authenticated(_ &NativeLease, mut _ Host) bool { return true }

fn auth(value bool) Authentication {
	return Authentication{ environment: ent(90), call: if value {
		authenticated
	} else {
		unauthenticated
	} }
}

struct ReleaseLog {
mut:
	releases int
}

fn count_release(raw u64) {
	if raw == 0 { return }
	unsafe {
		mut log := &ReleaseLog(voidptr(raw))
		log.releases++
	}
}

struct TestHost {
mut:
	serial                 u64 = 100
	created                []WeakEntity
	status                 Status
	chat                   ChatStatus
	has_state              bool = true
	has_copilot            bool = true
	has_chat               bool = true
	has_workspace          bool = true
	has_server             bool = true
	alive                  bool = true
	open_error             bool
	ready                  bool
	result_state           TaskState
	result_error           string
	result_debug           string
	execute_state          TaskState
	execute_has_value      bool
	decode_error           bool
	start_flags            []bool
	sign_ins               int
	sign_outs              int
	reinstalls             int
	chat_sign_ins          int
	chat_sign_outs         int
	detached               []Entity
	detached_logs          []bool
	startups               []StartupContinuation
	signouts               []SignOutContinuation
	executes               []ExecuteContinuation
	toasts                 []ToastCallback
	toast_messages         []string
	toast_dismissals       int
	options                []WindowOptions
	factories              []WindowFactory
	workspace_errors       []string
	errors                 []string
	close_hooks            []Product
	dismiss_hooks          []DismissHook
	detached_subscriptions []NativeLease
	observations           []Observation
	observers              []WeakEntity
	notifies               int
	dismissals             int
	removed                []u64
	focused                u64
	clipboard              ?string
	refreshes              int
	urls                   []string
	timeout                u64 = 2500
	last_timeout           u64
	last_command           string
	last_args              int
	begin_requests         int
	updated                []SignInStatus
	global_state_reads     int
	try_global_reads       int
	release_context        u64
}

fn (mut h TestHost) fresh() Entity {
	h.serial++
	value := ent(h.serial)
	h.created << value.downgrade()
	return value
}

fn (mut h TestHost) copilot_status(_ &Entity) Status { return h.status.clone() }

fn (mut h TestHost) chat_status(_ &Entity) ChatStatus { return h.chat.clone() }

fn (mut h TestHost) start_copilot(_ &Entity, sign_in bool, force bool) {
	h.start_flags = [sign_in, force]
	h.status = Status{ kind: .starting, starting_tasks: [h.fresh()] }
}

fn (mut h TestHost) sign_in(_ &Entity) Entity {
	h.sign_ins++
	return h.fresh()
}

fn (mut h TestHost) sign_out(_ &Entity) Entity {
	h.sign_outs++
	return h.fresh()
}

fn (mut h TestHost) reinstall(_ &Entity) Entity {
	h.reinstalls++
	h.status = Status{ kind: .starting, starting_tasks: [h.fresh()] }
	return h.status.starting_tasks[0].clone()
}

fn (mut h TestHost) chat_sign_in(_ &Entity) { h.chat_sign_ins++ }

fn (mut h TestHost) chat_sign_out(_ &Entity) Entity {
	h.chat_sign_outs++
	return h.fresh()
}

fn (mut h TestHost) detach_task(task Entity, log_errors bool) {
	h.detached << task
	h.detached_logs << log_errors
}

fn (mut h TestHost) poll_unit(_ &Entity) bool { return h.ready }

fn (mut h TestHost) poll_result(_ &Entity) TaskResult {
	return TaskResult{ state: h.result_state, error: h.result_error.clone(), debug_error: h.result_debug.clone() }
}

fn (mut h TestHost) spawn_startup(task StartupContinuation) { h.startups << task }

fn (mut h TestHost) spawn_sign_out(task SignOutContinuation) { h.signouts << task }

fn (mut h TestHost) spawn_execute(task ExecuteContinuation) { h.executes << task }

fn (mut h TestHost) window_alive(_ WindowHandle) bool { return h.alive }

fn (mut h TestHost) window_bounds(_ WindowHandle) Bounds {
	return Bounds{ x: 100, y: 200, width: 1000, height: 800 }
}

fn (mut h TestHost) app_id() string { return 'dev.zed.fixture' }

fn (mut h TestHost) open_window(options WindowOptions, factory WindowFactory) ! {
	h.options << options
	h.factories << factory
	if h.open_error { return error('native open failed') }
}

fn (mut h TestHost) workspace_for_window(_ WindowHandle) ?Entity {
	return if h.has_workspace { ?Entity(h.fresh()) } else { none }
}

fn (mut h TestHost) defer_toast(callback ToastCallback) { h.toasts << callback }

fn (mut h TestHost) show_toast(_ &Entity, id ToastId, message string) {
	assert id == .copilot_status
	h.toast_messages << message
}

fn (mut h TestHost) dismiss_toast(_ &Entity, id ToastId) {
	assert id == .copilot_status
	h.toast_dismissals++
}

fn (mut h TestHost) show_error(_ &Entity, message string) { h.workspace_errors << message }

fn (mut h TestHost) log_error(message string) { h.errors << message }

fn (mut h TestHost) register_window_should_close(_ WindowHandle, product Product) {
	h.close_hooks << product
}

fn (mut h TestHost) subscribe_dismiss(hook DismissHook) NativeLease {
	h.dismiss_hooks << hook
	return NativeLease{ id: h.release_context, release: count_release }
}

fn (mut h TestHost) detach_subscription(subscription NativeLease) {
	h.detached_subscriptions << subscription
}

fn (mut h TestHost) observe_model(_ &Entity, target WeakEntity, observation Observation) NativeLease {
	h.observers << target
	h.observations << observation
	return NativeLease{ id: h.release_context, release: count_release }
}

fn (mut h TestHost) new_focus() Entity { return h.fresh() }

fn (mut h TestHost) notify(_ &Entity) { h.notifies++ }

fn (mut h TestHost) emit_dismiss(_ &Entity) { h.dismissals++ }

fn (mut h TestHost) remove_window(window WindowHandle) { h.removed << window.id }

fn (mut h TestHost) focus(_ WindowHandle, focus &Entity) { h.focused = focus.id() }

fn (mut h TestHost) read_clipboard() ?string {
	if value := h.clipboard { return value.clone() }
	return none
}

fn (mut h TestHost) write_clipboard(text string) { h.clipboard = text }

fn (mut h TestHost) refresh(_ WindowHandle) { h.refreshes++ }

fn (mut h TestHost) open_url(url string) { h.urls << url }

fn (mut h TestHost) request_timeout_ms() u64 { return h.timeout }

fn (mut h TestHost) language_server(_ &Entity) ?Entity {
	return if h.has_server { ?Entity(h.fresh()) } else { none }
}

fn (mut h TestHost) begin_execute_command(_ &Entity, params ExecuteCommandParams, timeout u64) Entity {
	mut owned := params
	defer { owned.release() }
	assert owned.work_done_token == none
	h.last_timeout = timeout
	h.last_command = owned.command.clone()
	h.last_args = owned.arguments.len
	h.begin_requests++
	return h.fresh()
}

fn (mut h TestHost) poll_execute_command(_ &Entity) ExecuteResponse {
	return ExecuteResponse{ state: h.execute_state, values: if h.execute_has_value {
		[JsonValue{ native: h.fresh() }]
	} else {
		[]JsonValue{}
	} }
}

fn (mut h TestHost) decode_sign_in_status(_ &JsonValue) !SignInStatus {
	if h.decode_error { return error('invalid status') }
	return SignInStatus{ kind: .ok, user: 'octocat' }
}

fn (mut h TestHost) update_sign_in_status(_ &Entity, status SignInStatus) { h.updated << status }

fn (mut h TestHost) try_app_state() ?Entity {
	return if h.has_state { ?Entity(h.fresh()) } else { none }
}

fn (mut h TestHost) global_app_state() Entity {
	h.global_state_reads++
	return h.fresh()
}

fn (mut h TestHost) try_get_or_init_copilot(_ &Entity) ?Entity {
	return if h.has_copilot { ?Entity(h.fresh()) } else { none }
}

fn (mut h TestHost) try_global_copilot() ?Entity {
	h.try_global_reads++
	return if h.has_copilot { ?Entity(h.fresh()) } else { none }
}

fn (mut h TestHost) global_chat() ?Entity {
	return if h.has_chat { ?Entity(h.fresh()) } else { none }
}

fn fixture_prompt() PromptUserDeviceFlow {
	return PromptUserDeviceFlow{ user_code: 'ABCD-1234', command: Command{ title: 'Title', command: 'github.connect' } }
}

fn test_startup_disabled_authorized_and_deferred_toasts() {
	mut host := TestHost{}
	initiate_sign_in(ent(1), WindowHandle{ id: 1 }, mut host)
	assert host.start_flags == [false, true]
	assert host.startups.len == 1 && host.toast_messages.len == 0
	first := host.toasts.pop()
	first.run(mut host)
	assert host.toast_messages == ['Copilot Edit Predictions is starting…']
	mut task := host.startups.pop()
	assert !task.poll(mut host)
	host.status = Status{ kind: .authorized }
	host.ready = true
	assert task.poll(mut host)
	assert host.sign_ins == 0 && host.factories.len == 0
	second := host.toasts.pop()
	second.run(mut host)
	assert host.toast_messages[1] == 'Copilot Edit Predictions has started.'
	assert task.models.len == 0 && task.tasks.len == 0
}

fn test_startup_non_authorized_and_direct_sign_in_log_behavior() {
	mut host := TestHost{ status: Status{ kind: .signed_out } }
	initiate_sign_in(ent(1), WindowHandle{ id: 1 }, mut host)
	assert host.sign_ins == 1 && host.detached_logs == [false] && host.factories.len == 1
	reinstall_and_sign_in(ent(2), WindowHandle{ id: 1 }, mut host)
	assert host.reinstalls == 1
	toast := host.toasts.pop()
	toast.run(mut host)
	assert host.toast_messages.last() == 'Copilot Edit Predictions is reinstalling…'
	mut task := host.startups.pop()
	host.status = Status{ kind: .unauthorized }
	host.ready = true
	assert task.poll(mut host)
	assert host.detached_logs == [false, true] && host.factories.len == 2
	dismiss := host.toasts.pop()
	dismiss.run(mut host)
	assert host.toast_dismissals == 1
}

fn test_startup_closed_window_drops_captures() {
	mut host := TestHost{ alive: false, ready: true }
	initiate_sign_in(ent(1), WindowHandle{ id: 1 }, mut host)
	mut task := host.startups.pop()
	host.status = Status{ kind: .signed_out }
	assert task.poll(mut host)
	assert host.errors == ['window has been dropped'] && host.sign_ins == 0
	assert task.models.len == 0 && task.tasks.len == 0
}

fn test_sign_out_success_workspace_failure_and_log_fallback() {
	mut host := TestHost{}
	initiate_sign_out(ent(1), WindowHandle{ id: 4 }, mut host)
	assert host.sign_outs == 1 && host.toasts.len == 1
	mut task := host.signouts.pop()
	assert !task.poll(mut host)
	host.result_state = .ready
	assert task.poll(mut host)
	toast := host.toasts.pop()
	toast.run(mut host)
	assert host.toast_messages == ['Signed out of Copilot Edit Predictions']
	for has_workspace in [true, false] {
		mut h := TestHost{ has_workspace: has_workspace, result_state: .failed, result_error: 'denied', result_debug: 'denied: diagnostic chain' }
		initiate_sign_out(ent(2), WindowHandle{ id: 5 }, mut h)
		mut failure := h.signouts.pop()
		assert failure.poll(mut h)
		if has_workspace {
			assert h.workspace_errors == ['Error: denied']
		} else {
			assert h.errors == ['denied: diagnostic chain']
		}
	}
}

fn test_window_options_factory_and_open_error_context() {
	mut host := TestHost{}
	model := ent(1)
	open_copilot_code_verification_window(&model, WindowHandle{ id: 1 }, mut host)
	open_copilot_chat_code_verification_window(&model, WindowHandle{ id: 1 }, mut host)
	assert host.options[0].bounds == Bounds{ x: 375, y: 425, width: 450, height: 350 }
	assert host.options[1].bounds == host.options[0].bounds
	assert host.options[0].floating && !host.options[0].resizable && host.options[0].movable
	assert host.options[0].title == ?string('Use GitHub Copilot in Zed') && host.options[0].app_id == ?string('dev.zed.fixture')
	assert host.options[1].title == none && host.options[1].app_id == none
	factory := host.factories.pop()
	view := factory.build(ent(2), WindowHandle{ id: 3 }, mut host)
	assert view is CopilotChatCodeVerification
	host.open_error = true
	open_copilot_code_verification_window(&model, WindowHandle{}, mut host)
	assert host.errors.last() == 'Failed to open Copilot code verification window: native open failed'
}

fn test_observers_dismissal_decisions_and_focus() {
	mut host := TestHost{ status: Status{ kind: .signing_in }, chat: ChatStatus{ kind: .starting } }
	model := ent(1)
	mut code := new_code_verification(&model, ent(2), WindowHandle{ id: 3 }, mut host)
	mut chat := new_chat_verification(&model, ent(4), WindowHandle{ id: 5 }, mut host)
	assert host.close_hooks == [.prediction, .chat] && host.observers.len == 2
	host.status = Status{ kind: .authorized }
	code.observed(mut host)
	assert code.status.kind == .authorized && host.notifies == 1 && host.dismissals == 0
	host.status = Status{ kind: .error }
	code.observed(mut host)
	assert code.status.kind == .authorized && host.dismissals == 1
	host.chat = ChatStatus{ kind: .error, message: 'failure' }
	chat.observed(mut host)
	assert chat.status.kind == .error && host.notifies == 2 && host.dismissals == 2
	host.status = Status{ kind: .signing_in }
	assert code.window_should_close(mut host)
	assert host.sign_outs == 1 && host.detached_logs.last()
	host.chat = ChatStatus{ kind: .starting }
	chat.dismissed(mut host)
	assert host.removed == [u64(5)] && host.chat_sign_outs == 1
	code_tree := code.render(mut host)
	code_tree.handlers[1].action.get().fire_code(mut code, mut host)
	assert host.focused == code.focus.id()
	code_tree.handlers[0].action.get().fire_code(mut code, mut host)
	assert host.dismissals == 3
}

fn test_device_copy_and_prediction_connect_request_continuation() {
	mut host := TestHost{ status: Status{ kind: .signing_in, prompts: [fixture_prompt()] } }
	model := ent(1)
	mut view := new_code_verification(&model, ent(2), WindowHandle{ id: 3 }, mut host)
	tree := view.render(mut host)
	modal := &tree.children[1]
	copy := &modal.children[2]
	assert copy.children[0].children[1].text == 'Copy'
	assert copy.handlers[0].action.get().fire_global(view.window, mut host)
	assert host.clipboard == ?string('ABCD-1234') && host.refreshes == 1
	data := fixture_prompt()
	copied := render_code_device_code(&data, mut host)
	assert copied.children[0].children[1].text == 'Copied!'
	connect := &modal.children[4].children[0]
	connect.handlers[0].action.get().fire_code(mut view, mut host)
	assert view.connect_clicked && host.executes.len == 1
	mut task := host.executes.pop()
	assert !task.poll(mut host)
	assert host.last_command == 'github.connect' && host.last_args == 0 && host.last_timeout == 2500 && host.begin_requests == 1
	host.execute_state = .ready
	host.execute_has_value = true
	assert task.poll(mut host)
	assert host.updated.len == 1 && host.updated[0].user == ?string('octocat')
	assert task.models.len == 0 && task.servers.len == 0 && task.requests.len == 0
	assert task.poll(mut host) && host.begin_requests == 1
}

fn test_connect_without_server_and_ignored_request_results() {
	mut host := TestHost{ has_server: false, status: Status{ kind: .signing_in, prompts: [fixture_prompt()] } }
	model := ent(1)
	mut view := new_code_verification(&model, ent(2), WindowHandle{}, mut host)
	tree := view.render(mut host)
	tree.children[1].children[4].children[0].handlers[0].action.get().fire_code(mut view, mut host)
	assert view.connect_clicked && host.executes.len == 0
	for mode in 0 .. 3 {
		mut h := TestHost{ execute_state: if mode == 0 { .failed } else { .ready }, execute_has_value: mode != 1, decode_error: mode == 2 }
		mut task := ExecuteContinuation{ models: [ent(1)], servers: [ent(2)], command: Command{ command: 'c' } }
		assert task.poll(mut h)
		assert h.updated.len == 0 && h.errors.len == 0
		for ix in 0 .. h.created.len {
			assert h.created[ix].upgrade() == none
		}
	}
}

fn test_prediction_render_branches_url_and_connect_reset() {
	mut host := TestHost{ status: Status{ kind: .signing_in } }
	model := ent(1)
	mut view := new_code_verification(&model, ent(2), WindowHandle{}, mut host)
	spinner_tree := view.render(mut host)
	assert spinner_tree.children[1].style.rotate_seconds == 2
	view.connect_clicked = true
	view.status = Status{ kind: .unauthorized }
	view.sign_up_url = 'https://enterprise.example/copilot'
	unauthorized := view.render(mut host)
	assert !view.connect_clicked && unauthorized.children[1].children[1].style.color == .warning
	assert unauthorized.children[1].children[2].handlers[0].action.get().fire_global(view.window, mut host)
	assert host.urls == ['https://enterprise.example/copilot']
	view.status = Status{ kind: .authorized }
	authorized := view.render(mut host)
	assert authorized.children[1].children[0].text == 'Copilot Edit Predictions Enabled!'
	view.status = Status{ kind: .error }
	view.connect_clicked = true
	failure := view.render(mut host)
	assert view.connect_clicked && failure.children[1].children[1].text == error_label
	view.status = Status{ kind: .disabled }
	empty := view.render(mut host)
	assert empty.children[1].kind == .div
}

fn test_chat_connect_render_error_and_cancellation() {
	mut host := TestHost{ chat: ChatStatus{ kind: .signing_in, device_flow: DeviceFlow{ user_code: 'CHAT', verification_uri: 'https://example.test/device' } } }
	model := ent(1)
	mut view := new_chat_verification(&model, ent(2), WindowHandle{ id: 3 }, mut host)
	tree := view.render(mut host)
	tree.children[1].children[4].children[0].handlers[0].action.get().fire_chat(mut view, mut host)
	assert view.connect_clicked && host.urls == ['https://example.test/device']
	tree.children[1].children[4].children[1].handlers[0].action.get().fire_chat(mut view, mut host)
	assert host.dismissals == 1
	view.status = ChatStatus{ kind: .error, message: 'failure' }
	failure := view.render(mut host)
	assert !view.connect_clicked && failure.children[1].children[1].text == 'failure'
	for state in [ChatStatusKind.starting, .signed_out] {
		view.status = ChatStatus{ kind: state }
		loading := view.render(mut host)
		assert loading.children[1].style.rotate_seconds == 2
	}
}

fn test_configuration_predicates_loading_missing_and_compact() {
	mut host := TestHost{ has_state: false, has_chat: false }
	mut prediction := new_configuration(auth(false), .edit_prediction, ent(1), mut host).compact()
	mut chat := new_configuration(auth(false), .chat, ent(2), mut host).compact()
	assert prediction.has_no_status() && chat.has_no_status()
	missing := prediction.render(mut host)
	assert missing.children[0].children[1].text.contains('configured and try again') && missing.children[1].style.tab_index == ?int(0)
	chat_missing := chat.render(mut host)
	assert chat_missing.children.len == 1 && chat_missing.children[0].style.medium && !chat_missing.children[0].style.full_width
	prediction.copilot_status = [Status{ kind: .signed_out, awaiting_signing_in: true }]
	assert prediction.is_signing_in() && prediction.loading_message() == ?string('Signing into Copilot Edit Predictions…')
	prediction.copilot_status = [Status{ kind: .starting }]
	assert prediction.loading_message() == ?string('Starting Copilot Edit Predictions…')
	chat.chat_status = [ChatStatus{ kind: .starting }]
	assert chat.is_starting() && chat.is_signing_in() && chat.loading_message() == ?string('Starting Copilot Chat…')
	prediction.copilot_status = [Status{ kind: .error }]
	error_tree := prediction.render(mut host)
	assert error_tree.children[1].id == 'reinstall_and_sign_in'
	chat.chat_status = [ChatStatus{ kind: .error }]
	assert chat.render(mut host).children[0].id == 'sign_in'
}

fn test_configuration_authenticated_signout_and_global_signin_callbacks() {
	mut host := TestHost{ status: Status{ kind: .signed_out }, chat: ChatStatus{ kind: .signed_out } }
	prediction := new_configuration(auth(true), .edit_prediction, ent(1), mut host)
	chat := new_configuration(auth(true), .chat, ent(2), mut host)
	configured := prediction.render(mut host)
	assert configured.id == 'copilot-authorized' && configured.button_label == 'Sign Out'
	assert configured.handlers[0].action.get().fire_global(WindowHandle{ id: 1 }, mut host)
	assert host.try_global_reads == 1 && host.sign_outs == 1
	chat_configured := chat.render(mut host)
	assert chat_configured.handlers[0].action.get().fire_global(WindowHandle{ id: 1 }, mut host)
	assert host.chat_sign_outs == 1 && host.detached_logs.last()
	button := prediction.render_sign_in_button(true)
	assert button.handlers[0].action.get().fire_global(WindowHandle{}, mut host)
	assert host.global_state_reads == 1 && host.sign_ins == 1
	chat_button := chat.render_sign_in_button(false)
	assert chat_button.handlers[0].action.get().fire_global(WindowHandle{}, mut host)
	assert host.chat_sign_ins == 1
}

fn exercise_views(mut host TestHost) {
	model := host.fresh()
	{
		mut code := new_code_verification(&model, host.fresh(), WindowHandle{ id: 1 }, mut host)
		mut chat := new_chat_verification(&model, host.fresh(), WindowHandle{ id: 2 }, mut host)
		configuration := new_configuration(Authentication{ environment: host.fresh(), call: unauthenticated }, .edit_prediction, host.fresh(), mut host)
		code_tree := code.render(mut host)
		chat_tree := chat.render(mut host)
		config_tree := configuration.render(mut host)
		assert code_tree.children.len == 2 && chat_tree.children.len == 2 && config_tree.children.len == 2
	}
	for ix in 0 .. host.observers.len {
		assert host.observers[ix].upgrade() == none
	}
}

fn test_native_view_focus_auth_observer_and_render_capture_lifetimes() {
	mut log := ReleaseLog{}
	mut host := TestHost{ status: Status{ kind: .signing_in, prompts: [fixture_prompt()] }, release_context: unsafe { u64(voidptr(&log)) } }
	exercise_views(mut host)
	for ix in 0 .. host.created.len {
		assert host.created[ix].upgrade() == none, 'retained native ${ix}'
	}
	assert log.releases == 3
	host.detached_subscriptions = []NativeLease{}
	assert log.releases == 5
}

fn make_detached_request(mut host TestHost) (WeakEntity, WeakEntity) {
	model := host.fresh()
	identity := host.fresh()
	model_weak := model.downgrade()
	view_weak := identity.downgrade()
	mut view := new_code_verification(&model, identity, WindowHandle{ id: 1 }, mut host)
	tree := view.render(mut host)
	tree.children[1].children[4].children[0].handlers[0].action.get().fire_code(mut view, mut host)
	return model_weak, view_weak
}

fn test_execute_outlives_verification_window_and_releases_native_arguments() {
	mut host := TestHost{}
	arg := host.fresh()
	host.status = Status{ kind: .signing_in, prompts: [PromptUserDeviceFlow{ user_code: 'C', command: Command{ command: 'connect', has_arguments: true, arguments: [JsonValue{ native: arg }] } }] }
	model, view := make_detached_request(mut host)
	assert view.upgrade() == none
	{
		mut task := host.executes.pop()
		assert !task.poll(mut host)
		assert host.last_args == 1
		host.status = Status{ kind: .authorized }
		mut alive := model.upgrade() or { panic('request must retain Copilot') }
		assert alive.strong_count() == 2
		alive.drop()
		host.execute_state = .ready
		host.execute_has_value = true
		assert task.poll(mut host)
		assert host.updated.len == 1
	}
	assert model.upgrade() == none
	for ix in 0 .. host.created.len {
		assert host.created[ix].upgrade() == none, 'request retained native ${ix}'
	}
}

fn test_sign_out_releases_model_and_cancellation_releases_native_task() {
	mut host := TestHost{ has_workspace: false }
	model := host.fresh()
	weak := model.downgrade()
	initiate_sign_out(model, WindowHandle{ id: 1 }, mut host)
	assert weak.upgrade() == none
	{
		mut task := host.signouts.pop()
		assert !task.poll(mut host)
	}
	for ix in 0 .. host.created.len {
		assert host.created[ix].upgrade() == none, 'cancelled sign-out retained native ${ix}'
	}
}
