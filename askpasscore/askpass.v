// SPDX-License-Identifier: Apache-2.0
module askpasscore

import sync
import sync.arc
import time

pub enum AskPassResult { cancelled_by_user timedout }
pub enum ReplyStatus { pending password cancelled }

struct MutexOwner implements Owned, Drop { ptr &sync.Mutex = sync.new_mutex() }
fn (mut owner MutexOwner) drop() { owner.ptr.destroy(); unsafe { free(owner.ptr) } }

// encrypted_password is a sibling integration. Its implementation must keep
// encryption keys/ciphertext protected; a plaintext string is never a stand-in.
pub interface Credential { decrypt() !DecryptedPassword }
pub struct DecryptedPassword implements Owned, Drop {
pub mut:
	bytes []u8
}
pub fn (mut password DecryptedPassword) drop() { for i in 0 .. password.bytes.len { password.bytes[i] = 0 }; unsafe { password.bytes.free() } }
pub struct Password implements Owned { pub: credential arc.Arc[Credential] }
pub fn new_password(credential Credential) Password { return Password{arc.new(credential)} }
pub fn (password &Password) clone() Password { return Password{password.credential.clone()} }

@[heap]
struct RequestState {
	lock MutexOwner
	cancelled arc.Atomic[bool]
mut:
	finished bool
	response []Password
}
pub struct Cancellation implements Owned { state arc.Atomic[bool] }
pub fn (signal &Cancellation) is_cancelled() bool { return signal.state.load() }
pub struct PasswordSender implements Owned, Drop { mut: states []arc.Arc[RequestState] }
pub struct PasswordRequest implements Owned, Drop { state arc.Arc[RequestState]; mut: disposed bool }
pub struct PasswordReply implements Owned { pub: status ReplyStatus; pub mut: passwords []Password }

fn request_pair() (PasswordRequest, PasswordSender, Cancellation) {
	cancelled := arc.new_atomic(false)
	state := arc.new(RequestState{lock: MutexOwner{}, cancelled: cancelled.clone()})
	return PasswordRequest{state: state.clone()}, PasswordSender{[state]}, Cancellation{cancelled}
}
pub fn (mut sender PasswordSender) send(password Password) {
	assert sender.states.len == 1, 'one-shot response already sent'
	owner := sender.states.pop()
	state := owner.get()
	state.lock.ptr.lock()
	mut writable := unsafe { state }
	if !state.cancelled.load() { writable.response << password }
	writable.finished = true
	state.lock.ptr.unlock()
}
pub fn (mut sender PasswordSender) drop() {
	for sender.states.len > 0 {
		owner := sender.states.pop()
		state := owner.get()
		state.lock.ptr.lock()
		mut writable := unsafe { state }
		writable.finished = true
		state.lock.ptr.unlock()
	}
	unsafe { sender.states.free() }
}
pub fn (request &PasswordRequest) poll() PasswordReply {
	state := request.state.get()
	state.lock.ptr.lock()
	defer { state.lock.ptr.unlock() }
	if !state.finished { return PasswordReply{status: .pending} }
	if state.response.len == 0 { return PasswordReply{status: .cancelled} }
	mut writable := unsafe { state }
	return PasswordReply{status: .password, passwords: [writable.response.pop()]}
}
pub fn (mut request PasswordRequest) drop() {
	if request.disposed { return }; request.disposed = true
	// Dropping the future drops its cancellation sender, so the UI is notified.
	request.state.get().cancelled.store(true)
	request.state.drop()
}

pub struct PasswordPrompt implements Owned {
pub:
	prompt string
	cancellation Cancellation
pub mut:
	response PasswordSender
}
pub interface PasswordUi { show(prompt PasswordPrompt) }
pub interface PromptScheduler { schedule(delegate AskPassDelegate) ! }
@[heap]
struct DelegateState {
	lock MutexOwner
	ui PasswordUi
	scheduler PromptScheduler
mut:
	queue []PasswordPrompt
	closed bool
}
pub struct AskPassDelegate implements Owned { state arc.Arc[DelegateState] }
pub fn new_delegate(ui PasswordUi, scheduler PromptScheduler) AskPassDelegate { return new_with_cancellation(ui, scheduler) }
pub fn new_with_cancellation(ui PasswordUi, scheduler PromptScheduler) AskPassDelegate {
	return AskPassDelegate{arc.new(DelegateState{lock: MutexOwner{}, ui: ui, scheduler: scheduler})}
}
pub fn (delegate &AskPassDelegate) clone() AskPassDelegate { return AskPassDelegate{delegate.state.clone()} }
pub fn (delegate &AskPassDelegate) ask_password(prompt string) PasswordRequest {
	request, response, cancellation := request_pair()
	state := delegate.state.get()
	state.lock.ptr.lock()
	mut writable := unsafe { state }
	if !state.closed { writable.queue << PasswordPrompt{prompt, cancellation, response} }
	state.lock.ptr.unlock()
	state.scheduler.schedule(delegate.clone()) or { delegate.close() }
	return request
}
// The host schedules this queue pump on AsyncApp's foreground executor.
pub fn (delegate &AskPassDelegate) drain() {
	state := delegate.state.get()
	for {
		state.lock.ptr.lock()
		if state.queue.len == 0 { state.lock.ptr.unlock(); return }
		mut writable := unsafe { state }
		prompt := writable.queue.pop_left()
		state.lock.ptr.unlock()
		state.ui.show(prompt)
	}
}
pub fn (delegate &AskPassDelegate) close() {
	state := delegate.state.get()
	state.lock.ptr.lock()
	mut writable := unsafe { state }
	writable.closed = true
	writable.queue.clear()
	state.lock.ptr.unlock()
}

pub interface TaskLease { cancel_and_join() }
pub interface TempDirectory { path() string; remove() }
pub struct ReadResult implements Owned { pub: bytes ?[]u8 }
pub struct AcceptResult implements Owned { pub: connection ?Connection }
pub struct ScriptResult implements Owned { pub: script ?string }
pub interface Connection { read_until_nul() !ReadResult; write_all(bytes &[]u8) !; close() }
pub interface Listener { accept() !AcceptResult; close() }
pub interface ProxyHost {
	temp_dir(prefix &string) !TempDirectory
	current_exe() !string
	bind(path &string) !Listener
	write_file(path &string, contents &string) !
	make_executable(path &string) !
	gpg_program() ?string
	spawn(worker ProxyWorker) TaskLease
	is_windows() bool
}
pub struct ProgramConfig {
	lock MutexOwner = MutexOwner{}
mut:
	paths []string
}
pub fn set_askpass_program(mut config ProgramConfig, path string) ! {
	config.lock.ptr.lock()
	defer { config.lock.ptr.unlock() }
	if config.paths.len > 0 { return error('askpass program has already been set') }
	config.paths << path
}
fn (mut config ProgramConfig) get_or_init(host &ProxyHost) !string {
	config.lock.ptr.lock()
	defer { config.lock.ptr.unlock() }
	if config.paths.len == 0 { config.paths << host.current_exe()! }
	return config.paths[0].clone()
}

@[heap]
struct SessionState {
	opened arc.Atomic[bool]
	kill_master arc.Atomic[bool]
	lock MutexOwner
	delegate AskPassDelegate
	windows bool
mut:
	secret []Password
}
pub struct AskPassSession implements Owned, Drop {
	state arc.Arc[SessionState]
mut:
	proxies []PasswordProxy
	started bool
	disposed bool
}
pub fn new_session(host ProxyHost, mut config ProgramConfig, delegate AskPassDelegate) !AskPassSession {
	state := arc.new(SessionState{opened: arc.new_atomic(false), kill_master: arc.new_atomic(false), lock: MutexOwner{}, delegate: delegate, windows: host.is_windows()})
	proxy := new_proxy(host, mut config, state.clone())!
	return AskPassSession{state: state, proxies: [proxy]}
}
pub struct SessionRun implements Owned {
	state arc.Arc[SessionState]
	deadline ?u64
mut:
	opened bool
}
// This async state machine runs once. A timeout only covers "no prompt yet";
// after any prompt opens, keep waiting for cancellation and ignore the timer.
pub fn (mut session AskPassSession) run(timeout ?time.Duration) SessionRun {
	assert !session.started, 'Only call run once'
	session.started = true
	deadline := if duration := timeout { ?u64(time.sys_mono_now() + u64(duration)) } else { ?u64(none) }
	return SessionRun{state: session.state.clone(), deadline: deadline}
}
pub fn (mut running SessionRun) poll() ?AskPassResult {
	if running.state.get().opened.load() { running.opened = true }
	// select_biased! gives an opened prompt priority over simultaneous timeout.
	if running.opened {
		if running.state.get().kill_master.load() { return .cancelled_by_user }
		return none
	}
	if deadline := running.deadline { if time.sys_mono_now() >= deadline { return .timedout } }
	return none
}
pub fn (session &AskPassSession) get_password() PasswordReply {
	state := session.state.get()
	state.lock.ptr.lock()
	defer { state.lock.ptr.unlock() }
	if state.secret.len == 0 { return PasswordReply{status: .cancelled} }
	return PasswordReply{status: .password, passwords: [state.secret[0].clone()]}
}
pub fn (session &'a AskPassSession) script_path['a]() &'a string { return &session.proxies[0].script }
pub fn (session &'a AskPassSession) socket_path['a]() &'a string { return &session.proxies[0].socket }
pub fn (session &'a AskPassSession) gpg_wrapper_path['a]() ?&'a string { return session.proxies[0].gpg_wrapper_path() }
pub fn (mut session AskPassSession) drop() {
	if session.disposed { return }; session.disposed = true
	for session.proxies.len > 0 { mut proxy := session.proxies.pop(); proxy.drop() }
	unsafe { session.proxies.free() }
	session.state.get().kill_master.store(true)
	session.state.drop()
}

@[heap]
struct ProxyState implements Owned, Drop {
	host arc.Arc[ProxyHost]
	session arc.Arc[SessionState]
	socket string
mut:
	temps []TempDirectory
	listeners []Listener
	streams []Connection
	requests []PasswordRequest
	stopped bool
	holding_stream bool
	disposed bool
}
pub struct ProxyWorker implements Owned { state arc.Arc[ProxyState] }
pub struct PasswordProxy implements Owned, Drop {
	state arc.Arc[ProxyState]
	script string
	socket string
mut:
	gpg_paths []string
	tasks []TaskLease
	disposed bool
}
pub fn new_proxy(host ProxyHost, mut config ProgramConfig, session arc.Arc[SessionState]) !PasswordProxy {
	prefix := 'zed-askpass'
	temp := host.temp_dir(&prefix)!
	base := temp.path()
	socket := base + '/askpass.sock'
	program := config.get_or_init(&host)!
	windows := host.is_windows()
	script_path := if windows { program.clone() } else { base + '/askpass.sh' }
	gpg_script := if windows { ?string(none) } else { generate_gpg_wrapper_script(&program, &socket, host.gpg_program()) or { eprintln('could not create gpg askpass wrapper: ${err}'); ScriptResult{} }.script }
	state := arc.new(ProxyState{host: arc.new(host), session: session, socket: socket.clone(), temps: [temp]})
	task := state.get().host.get().spawn(ProxyWorker{state.clone()})
	mut proxy := PasswordProxy{state: state, script: script_path, socket: socket, tasks: [task]}
	// Compute paths before the task owns the tempdir, write scripts afterwards.
	if !windows {
		text := generate_askpass_script(&program, &proxy.socket)!
		proxy.state.get().host.get().write_file(&proxy.script, &text)!
		proxy.state.get().host.get().make_executable(&proxy.script)!
	}
	if script := gpg_script {
		path := base + '/gpg-wrapper.sh'
		write_gpg_wrapper(proxy.state.get().host.get(), &path, &script) or { eprintln('could not write gpg askpass wrapper: ${err}'); return proxy }
		proxy.gpg_paths << path
	}
	return proxy
}
fn write_gpg_wrapper(host &ProxyHost, path &string, script &string) ! { host.write_file(path, script)!; host.make_executable(path)! }
// A host async executor calls poll after socket/task readiness. Sequential
// request processing matches the source's listener.accept/password await loop.
pub fn (worker &ProxyWorker) poll() !bool {
	state := worker.state.get()
	mut writable := unsafe { state }
	if state.stopped || state.holding_stream { return false }
	if state.listeners.len == 0 { writable.listeners << state.host.get().bind(&state.socket)! }
	if state.streams.len == 0 {
		connection := state.listeners[0].accept()!.connection or { return false }
		writable.streams << connection
	}
	if state.requests.len == 0 {
		bytes := state.streams[0].read_until_nul() or { ReadResult{bytes: []u8{}} }.bytes or { return false }
		prompt := lossy_utf8(&bytes)
		state.session.get().opened.store(true)
		writable.requests << state.session.get().delegate.ask_password(prompt)
	}
	mut reply := state.requests[0].poll()
	match reply.status {
		.pending { return false }
		.cancelled {
			state.session.get().kill_master.store(true)
			// Keep the stream open until caller drops the task: closing here
			// produces spurious SSH errors while the master is still alive.
			writable.holding_stream = true
			return false
		}
		.password {
			if reply.passwords.len != 1 { return error('password response omitted its payload') }
			password := reply.passwords.pop()
			if state.session.get().windows {
				shared := state.session.get()
				shared.lock.ptr.lock()
				mut session_state := unsafe { shared }
				session_state.secret.clear()
				session_state.secret << password.clone()
				shared.lock.ptr.unlock()
			}
			if decrypted := password.credential.get().decrypt() { state.streams[0].write_all(&decrypted.bytes) or { eprintln(err) } }
			connection := writable.streams.pop()
			connection.close()
			mut request := writable.requests.pop()
			request.drop()
			return true
		}
	}
}
pub fn (mut state ProxyState) drop() {
	if state.disposed { return }; state.disposed = true
	state.stopped = true
	for state.requests.len > 0 { mut request := state.requests.pop(); request.drop() }
	for state.streams.len > 0 { connection := state.streams.pop(); connection.close() }
	for state.listeners.len > 0 { listener := state.listeners.pop(); listener.close() }
	for state.temps.len > 0 { temp := state.temps.pop(); temp.remove() }
	state.session.drop()
	state.host.drop()
	drop_owned(state.socket)
	unsafe { state.requests.free(); state.streams.free(); state.listeners.free(); state.temps.free() }
}
pub fn (mut proxy PasswordProxy) drop() {
	if proxy.disposed { return }; proxy.disposed = true
	for proxy.tasks.len > 0 { lease := proxy.tasks.pop(); lease.cancel_and_join() }
	proxy.state.drop()
	drop_owned(proxy.script)
	drop_owned(proxy.socket)
	drop_owned(proxy.gpg_paths)
	unsafe { proxy.tasks.free() }
}
pub fn (proxy &'a PasswordProxy) script_path['a]() &'a string { return &proxy.script }
pub fn (proxy &'a PasswordProxy) socket_path['a]() &'a string { return &proxy.socket }
pub fn (proxy &'a PasswordProxy) gpg_wrapper_path['a]() ?&'a string { if proxy.gpg_paths.len == 0 { return none }; return &proxy.gpg_paths[0] }

pub interface ClientIo { read_stdin() ![]u8; connect(socket &string) !Connection; read_response(connection &Connection) ![]u8; write_stdout(bytes &[]u8) ! }
pub fn main_client(socket &string, io &ClientIo, windows bool) ! { connect_and_write_prompt(socket, io.read_stdin()!, io, windows)! }
pub fn main_from_args(socket &string, args []string, io &ClientIo, windows bool) ! { connect_and_write_prompt(socket, args.join('\x00').bytes(), io, windows)! }
pub fn connect_and_write_prompt(socket &string, input []u8, io &ClientIo, windows bool) ! {
	connection := io.connect(socket)!
	defer { connection.close() }
	mut buffer := input.clone()
	if windows { for buffer.len > 0 && buffer.last() in [u8(`\n`), u8(`\r`)] { buffer.pop() } }
	if buffer.len == 0 || buffer.last() != 0 { buffer << u8(0) }
	connection.write_all(&buffer)!
	response := io.read_response(&connection)!
	io.write_stdout(&response)!
}

// Rust's String::from_utf8_lossy preserves NUL and replaces invalid sequences.
fn lossy_utf8(bytes &[]u8) string {
	mut result := []u8{}
	mut i := 0
	for i < bytes.len {
		b := bytes[i]
		if b < 128 { result << b; i++; continue }
		width := if b >= 0xc2 && b <= 0xdf { 2 } else if b >= 0xe0 && b <= 0xef { 3 } else if b >= 0xf0 && b <= 0xf4 { 4 } else { 0 }
        mut prefix := 1
        if width > 0 {
            for prefix < width && i + prefix < bytes.len {
                next := bytes[i + prefix]
                if next < 0x80 || next > 0xbf { break }
                if prefix == 1 && ((b == 0xe0 && next < 0xa0) || (b == 0xed && next >= 0xa0) || (b == 0xf0 && next < 0x90) || (b == 0xf4 && next >= 0x90)) { break }
                prefix++
            }
        }
        if width > 0 && prefix == width { result << bytes[i..i+width]; i += width }
        else { result << [u8(0xef), 0xbf, 0xbd]; i += prefix }

	}
	return result.bytestr()
}
