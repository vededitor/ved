// vtest vflags: -ownership
module systemnotifications

struct Host {
mut:
	bundle              bool = true
	bundle_checks       int
	center_calls        int
	authorization_calls int
	installed           int
	fail_worker         bool
	fail_install        bool
	fail_authorization  bool
	worker_tasks        []WorkerTask
	response_work       []ResponseTask
	delegates           []ResponseDelegate
	requests            []DeliveryRequest
	category_specs      []CategorySpec
	category_sets       []int
	operations          []string
	logs                []string
	responses           []Response
	callback_drops      int
	resource_drops      int
}

fn release(_ u64) {}

fn release_resource(id u64) {
	mut host := unsafe { &Host(voidptr(id)) }
	host.resource_drops++
}

fn release_delegate(id u64) {
	mut host := unsafe { &Host(voidptr(id)) }
	host.delegates.clear()
}

fn cancel_response_task(id u64) {
	mut host := unsafe { &Host(voidptr(id)) }
	host.response_work.clear()
}

fn release_callback(id u64) {
	mut host := unsafe { &Host(voidptr(id)) }
	host.callback_drops++
}

fn bundle(id u64) !bool {
	mut host := unsafe { &Host(voidptr(id)) }
	host.bundle_checks++
	return host.bundle
}

fn install(id u64, delegate ResponseDelegate) !Resource {
	mut host := unsafe { &Host(voidptr(id)) }
	host.installed++
	if host.fail_install {
		mut owner := delegate
		owner.drop()
		return error('install failed')
	}
	host.delegates << delegate
	return resource(id, release_delegate)
}

fn start_worker(id u64, worker WorkerTask) ! {
	mut host := unsafe { &Host(voidptr(id)) }
	if host.fail_worker {
		mut owner := worker
		owner.drop()
		return error('spawn failed')
	}
	host.worker_tasks << worker
}

fn start_responses(id u64, task ResponseTask) !Resource {
	mut host := unsafe { &Host(voidptr(id)) }
	host.response_work << task
	return resource(id, cancel_response_task)
}

fn center(id u64) !Resource {
	mut host := unsafe { &Host(voidptr(id)) }
	host.center_calls++
	return resource(id, release_resource)
}

fn authorize(id u64, _ u64, options AuthorizationOptions, callback AuthorizationCompletion) ! {
	mut host := unsafe { &Host(voidptr(id)) }
	host.authorization_calls++
	assert options.alert && options.sound
	if host.fail_authorization {
		callback.complete(false, 'not allowed')
	} else {
		callback.complete(false, none)
	}
}

fn make_category(id u64, spec &CategorySpec) !Resource {
	mut host := unsafe { &Host(voidptr(id)) }
	assert spec.action_options_empty && spec.category_options_empty && spec.intent_identifiers.len == 0
	host.category_specs << spec.clone()
	return resource(id, release_resource)
}

fn set_categories(id u64, _ u64, resources &[]Resource) ! {
	mut host := unsafe { &Host(voidptr(id)) }
	host.category_sets << resources.len
}

fn add_request(id u64, _ u64, request DeliveryRequest, callback DeliveryCompletion) ! {
	mut host := unsafe { &Host(voidptr(id)) }
	assert request.immediate
	host.operations << 'show:${request.tag}'
	host.requests << request
	callback.complete(none)
}

fn remove_pending(id u64, _ u64, tags &[]string) ! {
	mut host := unsafe { &Host(voidptr(id)) }
	host.operations << 'pending:${unsafe { tags[0] }}'
}

fn remove_delivered(id u64, _ u64, tags &[]string) ! {
	mut host := unsafe { &Host(voidptr(id)) }
	host.operations << 'delivered:${unsafe { tags[0] }}'
}

fn log(id u64, level LogLevel, message &string) {
	mut host := unsafe { &Host(voidptr(id)) }
	host.logs << '${level}:${*message}'
}

fn functions() NativeFunctions {
	return NativeFunctions{ is_app_bundle: bundle, install_delegate: install, start_worker: start_worker, start_responses: start_responses, current_center: center, request_authorization: authorize, make_category: make_category, set_categories: set_categories, add_request: add_request, remove_pending: remove_pending, remove_delivered: remove_delivered, log: log }
}

fn callback(id u64, _ &CallbackHandle, response Response) {
	mut host := unsafe { &Host(voidptr(id)) }
	host.responses << response
}

fn replacement(id u64, _ &CallbackHandle, response Response) {
	mut host := unsafe { &Host(voidptr(id)) }
	host.responses << Response{ tag: 'replaced:${response.tag}', action_id: response.action_id }
}

fn replace_self(id u64, handle &CallbackHandle, response Response) {
	mut host := unsafe { &Host(voidptr(id)) }
	host.responses << response
	handle.replace(response_callback(id, release_callback, replacement))
}

fn complete() {}

fn present(options PresentationOptions) {
	assert options.banner && options.list
}

fn show(tag string, actions []Action) Command {
	return Command{ kind: .show, notification: Notification{ tag: tag, title: 'Title', body: 'Body', actions: actions } }
}

fn test_lazy_bundle_check_and_absent_bundle_never_starts_native_center() {
	mut host := Host{ bundle: false }
	runtime := runtime(u64(voidptr(&host)), release, functions())
	mut state := new()
	assert host.bundle_checks == 0 && host.center_calls == 0
	result := state.send(&runtime, show('first', []))
	assert result.is_ready() && !result.worker_stopped()
	state.send(&runtime, show('second', []))
	state.on_response(&runtime, response_callback(u64(voidptr(&host)), release_callback, callback))
	assert host.bundle_checks == 1 && host.installed == 0 && host.center_calls == 0
	assert host.logs[0].contains('not running from an app bundle')
	state.drop()
	assert host.callback_drops == 1
}

fn test_send_is_nonblocking_ordered_and_dropping_waiter_does_not_cancel() {
	mut host := Host{}
	runtime := runtime(u64(voidptr(&host)), release, functions())
	mut state := new()
	first := state.send(&runtime, show('thread', []))
	second := state.send(&runtime, Command{ kind: .dismiss, tag: 'thread' })
	third := state.send(&runtime, show('thread', []))
	state.send(&runtime, show('abandoned', []))
	assert !first.is_ready() && !second.is_ready() && !third.is_ready()
	assert host.center_calls == 0 && host.requests.len == 0 && host.installed == 1
	for _ in 0 .. 4 {
		assert host.worker_tasks[0].run_next()!
	}
	assert first.is_ready() && second.is_ready() && third.is_ready()
	assert !host.worker_tasks[0].run_next()!
	assert host.operations == ['show:thread', 'pending:thread', 'delivered:thread', 'show:thread',
		'show:abandoned']
	assert host.authorization_calls == 1 && host.center_calls == 1
	state.drop()
	assert host.worker_tasks[0].finished()
	host.worker_tasks.clear()
	assert host.response_work.len == 0 && host.delegates.len == 0
}

fn test_category_reuse_and_full_union_preserve_action_order() {
	mut host := Host{}
	runtime := runtime(u64(voidptr(&host)), release, functions())
	mut state := new()
	actions := [Action{'open', 'Open'}, Action{'dismiss', 'Dismiss'}]
	state.send(&runtime, show('a', actions.clone()))
	state.send(&runtime, show('b', actions.clone()))
	state.send(&runtime, show('c', [Action{'dismiss', 'Dismiss'}, Action{'open', 'Open'}]))
	state.send(&runtime, show('empty', []))
	for _ in 0 .. 4 {
		assert host.worker_tasks[0].run_next()!
	}
	assert host.category_specs.len == 2 && host.category_sets == [1, 2]
	assert host.category_specs[0].identifier == 'gpui-system-notification-0'
	assert host.category_specs[1].identifier == 'gpui-system-notification-1'
	assert host.requests[0].category_identifier? == host.requests[1].category_identifier?
	assert host.requests[2].category_identifier? == 'gpui-system-notification-1'
	assert host.requests[3].category_identifier == none
	state.drop()
	host.worker_tasks.clear()
	assert host.resource_drops == 3
}

fn test_response_dispatch_is_foreground_queued_and_callback_can_replace_itself() {
	mut host := Host{}
	runtime := runtime(u64(voidptr(&host)), release, functions())
	mut state := new()
	first := response_callback(u64(voidptr(&host)), release_callback, replace_self)
	weak_first := first.native.downgrade()
	state.on_response(&runtime, first)
	default_action := 'default'
	host.delegates[0].did_receive_notification_response('one', 'default', &default_action, complete)
	host.delegates[0].did_receive_notification_response('two', 'open', &default_action, complete)
	assert host.responses.len == 0
	assert host.response_work[0].poll_one()
	assert weak_first.upgrade() == none && host.callback_drops == 1
	assert host.response_work[0].poll_one()
	assert !host.response_work[0].poll_one()
	assert host.responses[0].tag == 'one' && host.responses[0].action_id == none
	assert host.responses[1].tag == 'replaced:two' && host.responses[1].action_id? == 'open'
	will_present_notification(present)
	state.drop()
	host.worker_tasks.clear()
	assert host.callback_drops == 2
}

fn test_callback_reinsertion_and_no_callback_response() {
	mut host := Host{}
	runtime := runtime(u64(voidptr(&host)), release, functions())
	mut state := new()
	state.initialize(&runtime)
	default_action := 'default'
	host.delegates[0].did_receive_notification_response('ignored', 'default', &default_action, complete)
	assert host.response_work[0].poll_one()
	assert host.responses.len == 0
	state.on_response(&runtime, response_callback(u64(voidptr(&host)), release_callback, callback))
	for tag in ['one', 'two'] {
		host.delegates[0].did_receive_notification_response(tag, 'default', &default_action, complete)
		assert host.response_work[0].poll_one()
	}
	assert host.responses.len == 2 && host.callback_drops == 0
	state.drop()
	host.worker_tasks.clear()
	assert host.callback_drops == 1
}

fn test_worker_start_failure_remains_initialized_and_retains_delegate_until_drop() {
	mut host := Host{ fail_worker: true }
	runtime := runtime(u64(voidptr(&host)), release, functions())
	mut state := new()
	assert state.send(&runtime, show('a', [])).is_ready()
	assert state.send(&runtime, show('b', [])).is_ready()
	assert host.bundle_checks == 1 && host.installed == 1 && host.response_work.len == 0
	assert host.logs[0].contains('failed to start system notification worker')
	assert host.delegates.len == 1
	state.drop()
	assert host.delegates.len == 0
}

fn test_worker_drop_completes_pending_receiver_as_stopped_and_disconnects_sender() {
	mut host := Host{}
	runtime := runtime(u64(voidptr(&host)), release, functions())
	mut state := new()
	pending := state.send(&runtime, show('a', []))
	assert !pending.is_ready()
	host.worker_tasks.clear()
	assert pending.is_ready() && pending.worker_stopped()
	pending.log_if_stopped(&runtime)
	assert state.send(&runtime, show('b', [])).is_ready()
	assert host.logs.len == 2 && host.logs[0].contains('before completing') && host.logs[1].contains('disconnected')
	state.drop()
}

fn test_authorization_error_logs_once_and_still_posts() {
	mut host := Host{ fail_authorization: true }
	runtime := runtime(u64(voidptr(&host)), release, functions())
	mut state := new()
	state.send(&runtime, show('a', []))
	state.send(&runtime, show('b', []))
	assert host.worker_tasks[0].run_next()! && host.worker_tasks[0].run_next()!
	assert host.authorization_calls == 1 && host.requests.len == 2
	assert host.logs[0].contains('authorization failed: not allowed')
	state.drop()
	host.worker_tasks.clear()
}
