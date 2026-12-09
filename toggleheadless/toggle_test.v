// vtest vflags: -ownership
module toggleheadless

__global (
	native_release_count int
)

fn count_native_release(_ u64) { native_release_count++ }
fn cloned_native_handle_scope(handle &NativeHandle) {
	clone := handle.clone()
	assert clone.id() == handle.id()
}
fn nested_native_owners_scope() {
	identity := native_handle(1, count_native_release)
	cloned_native_handle_scope(&identity)
	assert native_release_count == 0
	runner := Runner{platform: .linux, todos: new_todos(identity),
		window_closed_subscription: native_handle(2, count_native_release),
		receiver: native_handle(3, count_native_release)}
	assert runner.todos.len() == 0
	assert native_release_count == 0
}
fn test_native_handles_release_original_nested_owners_once() {
	native_release_count = 0
	nested_native_owners_scope()
	assert native_release_count == 3
}

struct TestHost {
	MissingHost
mut:
	environment ?GraphicalEnvironment
	detected GraphicalEnvironment
	detections int
	outputs []string
	errors []string
	actions []string
	queue []string
	views []TodoWindow
	pumps []StdinPump
	runners []Runner
	sender_alive bool = true
	fail_remove bool
	next_id u64
	last_options ApplicationOptions
	notifications int
	quit_called bool
}
fn release_test(_ u64) {}
fn (mut host TestHost) detect_environment(_ Platform) GraphicalEnvironment { host.detections++; return host.detected.clone() }
fn (mut host TestHost) print_line(text &string) { host.outputs << text.clone() }
fn (mut host TestHost) print_error(text &string) { host.errors << text.clone() }
fn (mut host TestHost) next_todo_id() u64 { host.next_id++; return host.next_id }
fn (mut host TestHost) open_window(options WindowOptions, factory TodoWindowFactory) !u64 {
	assert options.title == 'Switchable display todos'
	host.views << factory.build(mut host)
	host.actions << 'open'
	return 10
}
fn (_ &TestHost) observe_todos(identity &NativeHandle) NativeHandle { return native_handle(identity.id() + 100, release_test) }
fn (mut host TestHost) activate(ignore bool) { assert ignore; host.actions << 'activate-app' }
fn (mut host TestHost) activate_window(id u64) ! { assert id == 10; host.actions << 'activate-window' }
fn (mut host TestHost) remove_window(id u64) ! {
	assert id == 10
	if host.fail_remove { return error('remove failed') }
	host.views.clear()
	host.actions << 'remove'
}
fn (mut host TestHost) notify_todos(_ u64) { host.notifications++ }
fn (mut host TestHost) quit() { host.quit_called = true }
fn (host &TestHost) graphical_environment() ?GraphicalEnvironment {
	if environment := host.environment { return environment.clone() }
	return none
}
fn (mut host TestHost) request_windowing(request WindowingRequest) ! {
	if request.mode == .headless { host.environment = none; host.actions << 'headless' }
	else { host.environment = request.environment.clone(); host.actions << 'windowed' }
}
fn (_ &TestHost) compositor_name() string { return 'test-compositor' }
fn (mut host TestHost) setup_application(options ApplicationOptions) { host.last_options = options; host.actions << 'setup' }
fn (_ &TestHost) create_todos_identity() NativeHandle { return native_handle(1, release_test) }
fn (_ &TestHost) on_window_closed(identity NativeHandle) NativeHandle { return native_handle(identity.id() + 200, release_test) }
fn (_ &TestHost) create_channel() Channel { return Channel{sender: native_handle(2, release_test), receiver: native_handle(3, release_test)} }
fn (mut host TestHost) spawn_stdin_reader(pump StdinPump) { host.pumps << pump; host.actions << 'stdin' }
fn (mut host TestHost) send_command(_ &NativeHandle, command string) bool {
	if !host.sender_alive { return false }
	host.queue << command
	return true
}
fn (mut host TestHost) try_recv(_ &NativeHandle) ?string {
	if host.queue.len == 0 { return none }
	return host.queue.pop_left()
}
fn (mut host TestHost) wait_millis(milliseconds u64) ! { assert milliseconds == 25; host.actions << 'timer:25' }
fn (mut host TestHost) spawn_background(runner Runner) { host.runners << runner; host.actions << 'background' }

fn test_all_platform_environments_validation_and_exact_whitespace() {
	mut host := TestHost{detected: GraphicalEnvironment{x11_display: ':detected', session_id: u32(12)}}
	blank := '\u2003\t'
	linux_default := display_environment_linux(&blank, mut host) or { panic(err) }
	assert linux_default.x11_display or { panic('display') } == ':detected'
	linux_text := 'DISPLAY=:1\u2003WAYLAND_DISPLAY=wayland-2 XDG_RUNTIME_DIR=/run/user/5 XDG_ACTIVATION_TOKEN=a=b'
	linux := display_environment_linux(&linux_text, mut host) or { panic(err) }
	assert linux.x11_display or { panic('display') } == ':1'
	assert linux.activation_token or { panic('token') } == 'a=b'
	assert host.detections == 1
	for invalid in ['DISPLAY', 'UNKNOWN=a'] {
		display_environment_linux(&invalid, mut host) or { continue }
		assert false
	}
	windows_text := 'SESSION=+1 SESSION=4294967295'
	windows := display_environment_windows(&windows_text, mut host) or { panic(err) }
	assert windows.session_id == ?u32(0xffffffff)
	for invalid in ['SESSION=-1', 'SESSION=4294967296', 'SESSION=1_2', 'SESSION=', 'DISPLAY=:1'] {
		display_environment_windows(&invalid, mut host) or { continue }
		assert false
	}
	other_text := 'ignored arguments'
	other := display_environment_other(&other_text, mut host) or { panic(err) }
	assert other.session_id == ?u32(12)
}

fn test_create_list_and_window_render_retain_entity_identity() {
	mut host := TestHost{}
	mut todos := new_todos(native_handle(1, release_test))
	run_command('ls', .linux, mut todos, mut host) or { panic(err) }
	assert host.outputs[0] == 'no todos'
	run_command('create', .linux, mut todos, mut host) or { panic(err) }
	run_command('create custom', .linux, mut todos, mut host) or { panic(err) }
	assert todos.len() == 2 && host.notifications == 2
	first := todos.item(0) or { panic('todo') }
	assert *first.message() == sample_todos[0]
	assert describe_todo(0, &first).starts_with('0 - milk / 牛奶 / 牛乳 / 우유 🥛 - EntityId(1) @0x')
	second := todos.item(1) or { panic('todo') }
	assert *second.message() == 'custom · ${sample_todos[1]}'
	run_command('open DISPLAY=:2', .linux, mut todos, mut host) or { panic(err) }
	assert todos.window_id() == ?u64(10)
	assert host.actions == ['windowed', 'open', 'activate-app', 'activate-window']
	view := &host.views[0]
	rendered := view.render(&todos)
	assert rendered.rows.len == 2 && rendered.empty_message == none
	assert rendered.heading == 'Switchable display todos'
	assert rendered.rows[0] == describe_todo(0, &first)
}

fn test_repeated_open_close_and_failure_transition_order() {
	mut host := TestHost{}
	mut todos := new_todos(native_handle(1, release_test))
	run_command('open', .linux, mut todos, mut host) or { panic(err) }
	run_command('open DISPLAY=:3', .linux, mut todos, mut host) or { panic(err) }
	assert host.views.len == 1
	assert host.actions == ['windowed', 'open', 'activate-app', 'activate-window']
	assert host.outputs.last() == 'mode: test-compositor'
	run_command('close', .linux, mut todos, mut host) or { panic(err) }
	assert todos.window_id() == none && host.environment == none
	assert host.actions[4..] == ['remove', 'headless']
	assert host.outputs.last() == 'mode: headless'
	run_command('close', .linux, mut todos, mut host) or { panic(err) }
	assert host.actions.len == 6
	run_command('open', .linux, mut todos, mut host) or { panic(err) }
	host.fail_remove = true
	run_command('close', .linux, mut todos, mut host) or {
		assert err.msg() == 'remove failed'
		assert todos.window_id() == none
		assert host.environment != none
		return
	}
	assert false
}

fn test_startup_stdin_error_shutdown_and_background_polling() {
	mut host := TestHost{}
	mut runner := initialize(.linux, mut host)
	assert host.last_options.all_linux_windowing_modes && host.last_options.explicit_quit
	assert host.last_options.initial_mode == .headless
	assert host.actions == ['setup', 'stdin']
	mut pump := host.pumps.pop()
	assert pump.line('create', mut host)
	assert pump.line('open UNKNOWN=bad', mut host)
	assert pump.line('create Milk', mut host)
	runner.tick(mut host) or { panic(err) }
	assert runner.todos.len() == 2
	assert host.queue.len == 0
	assert 'error: unknown display variable UNKNOWN' in host.outputs
	assert host.actions.last() == 'timer:25'
	run_command('open', .linux, mut runner.todos, mut host) or { panic(err) }
	runner.window_closed(999)
	assert runner.todos.window_id() == ?u64(10)
	runner.window_closed(10)
	assert runner.todos.window_id() == none
	message := 'broken input'
	pump.read_error(&message, mut host)
	assert host.errors == ['stdin error: broken input']
	assert !pump.line('create ignored', mut host)
	mut failed_sender := StdinPump{sender: native_handle(2, release_test)}
	host.sender_alive = false
	assert !failed_sender.line('create dropped', mut host)
	assert !failed_sender.line('create still dropped', mut host)
	run_command('quit', .linux, mut runner.todos, mut host) or { panic(err) }
	assert host.quit_called
	mut detached := TestHost{}
	main_example(.windows, mut detached)
	assert detached.actions == ['setup', 'stdin', 'background']
	assert detached.runners.len == 1 && !detached.last_options.all_linux_windowing_modes
}

fn test_empty_renderer_sample_cycle_and_unknown_commands() {
	mut host := TestHost{}
	mut todos := new_todos(native_handle(1, release_test))
	factory := TodoWindowFactory{identity: todos.identity.clone()}
	view := factory.build(mut host)
	initial := view.render(&todos)
	assert initial.empty_message or { panic('empty') } == 'No todos yet. Type `create` in the terminal.'
	for _ in 0 .. 6 { run_command('create \u2003', .linux, mut todos, mut host) or { panic(err) } }
	last := todos.item(5) or { panic('todo') }
	assert *last.message() == sample_todos[0]
	run_command('unknown', .linux, mut todos, mut host) or { panic(err) }
	assert host.outputs.last() == usage(.linux)
	length := host.outputs.len
	run_command('', .linux, mut todos, mut host) or { panic(err) }
	assert host.outputs.len == length
	assert usage(.windows).contains('SESSION=')
	assert usage(.other) == 'commands: ls | create [message] | open | close | quit'
}
