// SPDX-License-Identifier: Apache-2.0
// Source: crates/gpui/examples/toggle_headless.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module toggleheadless

import sync.arc

pub enum Platform { linux windows other }

// English, Chinese, Japanese and Korean for a word, then an emoji for it.
pub const sample_todos = [
	'milk / 牛奶 / 牛乳 / 우유 🥛',
	'apple / 苹果 / りんご / 사과 🍎',
	'cat / 猫 / ねこ / 고양이 🐱',
	'book / 书 / 本 / 책 📚',
	'rain / 雨 / あめ / 비 🌧️'
]

pub struct NativeResource implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut resource NativeResource) drop() { resource.release(resource.id) }
pub struct NativeHandle {
	owner arc.Arc[NativeResource]
}
pub fn native_handle(id u64, release fn (u64)) NativeHandle { return NativeHandle{owner: arc.new(NativeResource{id: id, release: release})} }
pub fn (handle &NativeHandle) clone() NativeHandle { return NativeHandle{owner: handle.owner.clone()} }
pub fn (handle &NativeHandle) id() u64 { return handle.owner.get().id }

struct Todo { id u64 message string }
pub struct TodoEntity {
	owner arc.Arc[Todo]
}
pub fn new_todo(id u64, message string) TodoEntity { return TodoEntity{owner: arc.new(Todo{id: id, message: message})} }
pub fn (todo &TodoEntity) clone() TodoEntity { return TodoEntity{owner: todo.owner.clone()} }
pub fn (todo &TodoEntity) message() &string { return &todo.owner.get().message }
pub fn (todo &TodoEntity) id() u64 { return todo.owner.get().id }

// The runtime owns this state and lends it to commands/render callbacks on its
// UI thread. Views retain an Arc entity identity and subscription, not a raw
// pointer to a stack-owned Todos value.
pub struct Todos {
	identity NativeHandle
mut:
	items []TodoEntity
	window ?u64
}
pub fn new_todos(identity NativeHandle) Todos { return Todos{identity: identity} }
pub fn (todos &Todos) len() int { return todos.items.len }
pub fn (todos &Todos) window_id() ?u64 { return todos.window }
pub fn (todos &Todos) item(index int) ?TodoEntity {
	if index < 0 || index >= todos.items.len { return none }
	return todos.items[index].clone()
}

pub struct TodoWindow {
	identity NativeHandle
	subscription NativeHandle
}
pub struct TodoWindowFactory {
	identity NativeHandle
}
pub fn (factory TodoWindowFactory) build(mut host Host) TodoWindow {
	subscription := host.observe_todos(&factory.identity)
	return TodoWindow{identity: factory.identity.clone(), subscription: subscription}
}
pub struct WindowRender {
pub:
	styles []string
	heading string
	instructions string
	empty_message ?string
	rows []string
}
pub fn (view &TodoWindow) render(todos &Todos) WindowRender {
	assert view.identity.id() == todos.identity.id()
	mut rows := []string{cap: todos.items.len}
	for index in 0 .. todos.items.len { rows << describe_todo(index, &todos.items[index]) }
	return WindowRender{
		styles: ['size_full', 'bg:ffffff', 'text:202020', 'flex', 'flex_col', 'gap_2', 'p_4'],
		heading: 'Switchable display todos',
		instructions: 'Use the terminal: create [message], ls, close, open, quit',
		empty_message: if rows.len == 0 { ?string('No todos yet. Type `create` in the terminal.') } else { none },
		rows: rows
	}
}

pub fn describe_todo(index int, todo &TodoEntity) string {
	reference := todo.owner.get()
	return '${index} - ${reference.message} - EntityId(${reference.id}) @0x${ptr_str(reference)}'
}
pub fn print_todos(todos &Todos, mut host Host) {
	if todos.items.len == 0 { empty := 'no todos'; host.print_line(&empty) }
	for index in 0 .. todos.items.len {
		line := describe_todo(index, &todos.items[index])
		host.print_line(&line)
	}
}
pub struct WindowOptions { pub: title string = 'Switchable display todos' }
pub fn open_window(mut todos Todos, mut host Host) ! {
	if todos.window != none { return }
	handle := host.open_window(WindowOptions{}, TodoWindowFactory{identity: todos.identity.clone()})!
	// On macOS, making the window key does not activate the app over the terminal.
	host.activate(true)
	host.activate_window(handle)!
	todos.window = handle
}

pub struct GraphicalEnvironment implements IClone {
pub mut:
	wayland_display ?string
	x11_display ?string
	xdg_runtime_dir ?string
	activation_token ?string
	session_id ?u32
}
pub enum WindowingMode { headless windowed }
pub struct WindowingRequest {
pub:
	mode WindowingMode
	environment GraphicalEnvironment
}

fn whitespace(ch rune) bool {
	return ch in [`\t`, `\n`, rune(0x0b), rune(0x0c), `\r`, ` `, rune(0x85), rune(0xa0),
		rune(0x1680), rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)
}
fn fields(text &string) []string {
	characters := text.runes()
	mut output := []string{}
	mut start := 0
	for index in 0 .. characters.len {
		if whitespace(characters[index]) {
			if index > start { output << characters[start..index].string() }
			start = index + 1
		}
	}
	if start < characters.len { output << characters[start..].string() }
	return output
}
fn blank(text &string) bool {
	for ch in text.runes() { if !whitespace(ch) { return false } }
	return true
}

// Builds the environment for `open`: the given `NAME=value` pairs, or this process's
// environment when none are given.
pub fn display_environment_linux(arguments &string, mut host Host) !GraphicalEnvironment {
	if blank(arguments) { return host.detect_environment(.linux) }
	mut environment := GraphicalEnvironment{}
	for assignment in fields(arguments) {
		index := assignment.index('=') or { return error('expected NAME=value, got "${assignment}"') }
		name := assignment[..index]
		value := assignment[index + 1..]
		match name {
			'WAYLAND_DISPLAY' { environment.wayland_display = value.clone() }
			'DISPLAY' { environment.x11_display = value.clone() }
			'XDG_RUNTIME_DIR' { environment.xdg_runtime_dir = value.clone() }
			'XDG_ACTIVATION_TOKEN' { environment.activation_token = value.clone() }
			else { return error('unknown display variable ${name}') }
		}
	}
	return environment
}

fn parse_session(text &string) !u32 {
	if text.len == 0 { return error('cannot parse integer from empty string') }
	start := if (*text)[0] == `+` { 1 } else { 0 }
	if start == text.len { return error('invalid digit found in string') }
	mut value := u64(0)
	for index in start .. text.len {
		byte := (*text)[index]
		if byte < `0` || byte > `9` { return error('invalid digit found in string') }
		value = value * 10 + u64(byte - `0`)
		if value > 0xffffffff { return error('number too large to fit in target type') }
	}
	return u32(value)
}
// Builds the environment for `open`: `SESSION=id`, or this process's session when not given.
pub fn display_environment_windows(arguments &string, mut host Host) !GraphicalEnvironment {
	mut environment := host.detect_environment(.windows)
	for assignment in fields(arguments) {
		if !assignment.starts_with('SESSION=') { return error('expected SESSION=id, got "${assignment}"') }
		session := assignment['SESSION='.len..]
		environment.session_id = parse_session(&session)!
	}
	return environment
}
// Builds the environment for `open`, which carries nothing on this platform.
pub fn display_environment_other(_ &string, mut host Host) !GraphicalEnvironment { return host.detect_environment(.other) }
pub fn display_environment(platform Platform, arguments &string, mut host Host) !GraphicalEnvironment {
	return match platform {
		.linux { display_environment_linux(arguments, mut host)! }
		.windows { display_environment_windows(arguments, mut host)! }
		.other { display_environment_other(arguments, mut host)! }
	}
}
pub fn usage(platform Platform) string {
	return match platform {
		.linux { 'commands: ls | create [message] | open [DISPLAY=… WAYLAND_DISPLAY=… XDG_RUNTIME_DIR=… XDG_ACTIVATION_TOKEN=…] | close | quit' }
		.windows { 'commands: ls | create [message] | open [SESSION=…] | close | quit' }
		.other { 'commands: ls | create [message] | open | close | quit' }
	}
}

pub struct NoWindowing {}
pub type CommandOutcome = NoWindowing | WindowingRequest
pub fn handle_command(command &string, platform Platform, mut todos Todos, mut host Host) !CommandOutcome {
	separator := command.index(' ') or { command.len }
	name := command[..separator]
	command_arguments := if separator == command.len { '' } else { command[separator + 1..] }
	match name {
		'ls' { print_todos(&todos, mut host) }
		'create' {
			// A sample with CJK text and an emoji, so that drawing todos exercises color glyph
			// rasterization, which uses the GPU devices a switch to windowed mode creates.
			count := todos.items.len
			sample := sample_todos[count % sample_todos.len]
			message := if blank(&command_arguments) { sample.clone() } else { '${command_arguments} · ${sample}' }
			todo := new_todo(host.next_todo_id(), message)
			todos.items << todo
			line := 'todo added, total ${todos.items.len}'
			host.print_line(&line)
			host.notify_todos(todos.identity.id())
		}
		'open' { return WindowingRequest{mode: .windowed, environment: display_environment(platform, &command_arguments, mut host)!} }
		'close' {
			window := todos.window
			todos.window = none
			if id := window { host.remove_window(id)! }
			return WindowingRequest{mode: .headless}
		}
		'quit' { host.quit() }
		'' {}
		else { text := usage(platform); host.print_line(&text) }
	}
	return NoWindowing{}
}

// request_windowing is an awaited native operation. It must complete before
// this function continues to opening the window or printing the resulting mode.
pub fn run_command(command string, platform Platform, mut todos Todos, mut host Host) ! {
	possible := handle_command(&command, platform, mut todos, mut host)!
	if possible is NoWindowing { return }
	request := possible as WindowingRequest
	match request.mode {
		.headless {
			if host.graphical_environment() != none { host.request_windowing(request)! }
		}
		.windowed {
			// Switching fails while windowed, so `open` then just opens the window.
			if host.graphical_environment() == none { host.request_windowing(request)! }
			open_window(mut todos, mut host)!
		}
	}
	mut mode := 'headless'.to_owned()
	if host.graphical_environment() != none {
		compositor := host.compositor_name()
		mode = if compositor.len == 0 { 'windowed'.to_owned() } else { compositor.clone() }
	}
	line := 'mode: ${mode}'
	host.print_line(&line)
}

pub struct ApplicationOptions {
pub:
	platform Platform
	all_linux_windowing_modes bool
	initial_mode WindowingMode = .headless
	explicit_quit bool = true
}
pub struct Channel {
pub:
	sender NativeHandle
	receiver NativeHandle
}
pub struct StdinPump {
	sender NativeHandle
mut:
	stopped bool
}
pub fn (mut pump StdinPump) line(command string, mut host Host) bool {
	if pump.stopped { return false }
	if !host.send_command(&pump.sender, command) { pump.stopped = true }
	return !pump.stopped
}
pub fn (mut pump StdinPump) read_error(message &string, mut host Host) {
	if pump.stopped { return }
	line := 'stdin error: ${*message}'
	host.print_error(&line)
	pump.stopped = true
}
pub struct Runner {
	platform Platform
	window_closed_subscription NativeHandle
	receiver NativeHandle
pub mut:
	todos Todos
}
pub fn (mut runner Runner) window_closed(window_id u64) {
	if id := runner.todos.window { if id == window_id { runner.todos.window = none } }
}
pub fn (mut runner Runner) tick(mut host Host) ! {
	host.wait_millis(25)!
	for {
		command := host.try_recv(&runner.receiver) or { break }
		run_command(command, runner.platform, mut runner.todos, mut host) or {
			line := 'error: ${err.msg()}'
			host.print_line(&line)
		}
	}
}

// This function implements startup without spawning an unobservable loop in a
// test. main_example transfers the returned owner into the detached executor.
pub fn initialize(platform Platform, mut host Host) Runner {
	host.setup_application(ApplicationOptions{platform: platform, all_linux_windowing_modes: platform == .linux})
	identity := host.create_todos_identity()
	subscription := host.on_window_closed(identity.clone())
	channel := host.create_channel()
	host.spawn_stdin_reader(StdinPump{sender: channel.sender.clone()})
	text := usage(platform)
	host.print_line(&text)
	return Runner{platform: platform, todos: new_todos(identity),
		window_closed_subscription: subscription, receiver: channel.receiver.clone()}
}
pub fn main_example(platform Platform, mut host Host) {
	runner := initialize(platform, mut host)
	host.spawn_background(runner)
}

pub interface Host {
mut:
	detect_environment(platform Platform) GraphicalEnvironment
	print_line(text &string)
	print_error(text &string)
	next_todo_id() u64
	open_window(options WindowOptions, factory TodoWindowFactory) !u64
	observe_todos(identity &NativeHandle) NativeHandle
	activate(ignore_other_apps bool)
	activate_window(id u64) !
	remove_window(id u64) !
	notify_todos(id u64)
	quit()
	graphical_environment() ?GraphicalEnvironment
	request_windowing(request WindowingRequest) !
	compositor_name() string
	setup_application(options ApplicationOptions)
	create_todos_identity() NativeHandle
	on_window_closed(identity NativeHandle) NativeHandle
	create_channel() Channel
	spawn_stdin_reader(pump StdinPump)
	send_command(sender &NativeHandle, command string) bool
	try_recv(receiver &NativeHandle) ?string
	wait_millis(milliseconds u64) !
	spawn_background(runner Runner)
}
pub struct MissingHost {}
fn unavailable() { panic('headless-toggle GPUI/platform/executor host is not connected') }
pub fn (_ MissingHost) detect_environment(_ Platform) GraphicalEnvironment { unavailable(); return GraphicalEnvironment{} }
pub fn (_ MissingHost) print_line(_ &string) { unavailable() }
pub fn (_ MissingHost) print_error(_ &string) { unavailable() }
pub fn (_ MissingHost) next_todo_id() u64 { unavailable(); return 0 }
pub fn (_ MissingHost) open_window(_ WindowOptions, _ TodoWindowFactory) !u64 { return error('GPUI window host is not connected') }
pub fn (_ MissingHost) observe_todos(_ &NativeHandle) NativeHandle { unavailable(); return native_handle(0, missing_release) }
pub fn (_ MissingHost) activate(_ bool) { unavailable() }
pub fn (_ MissingHost) activate_window(_ u64) ! { return error('GPUI window activation is not connected') }
pub fn (_ MissingHost) remove_window(_ u64) ! { return error('GPUI window removal is not connected') }
pub fn (_ MissingHost) notify_todos(_ u64) { unavailable() }
pub fn (_ MissingHost) quit() { unavailable() }
pub fn (_ MissingHost) graphical_environment() ?GraphicalEnvironment { unavailable(); return none }
pub fn (_ MissingHost) request_windowing(_ WindowingRequest) ! { return error('platform windowing adapter is not connected') }
pub fn (_ MissingHost) compositor_name() string { unavailable(); return '' }
pub fn (_ MissingHost) setup_application(_ ApplicationOptions) { unavailable() }
pub fn (_ MissingHost) create_todos_identity() NativeHandle { unavailable(); return native_handle(0, missing_release) }
pub fn (_ MissingHost) on_window_closed(_ NativeHandle) NativeHandle { unavailable(); return native_handle(0, missing_release) }
pub fn (_ MissingHost) create_channel() Channel { unavailable(); return Channel{sender: native_handle(0, missing_release), receiver: native_handle(0, missing_release)} }
pub fn (_ MissingHost) spawn_stdin_reader(_ StdinPump) { unavailable() }
pub fn (_ MissingHost) send_command(_ &NativeHandle, _ string) bool { unavailable(); return false }
pub fn (_ MissingHost) try_recv(_ &NativeHandle) ?string { unavailable(); return none }
pub fn (_ MissingHost) wait_millis(_ u64) ! { return error('executor timer adapter is not connected') }
pub fn (_ MissingHost) spawn_background(_ Runner) { unavailable() }
fn missing_release(_ u64) { unavailable() }
