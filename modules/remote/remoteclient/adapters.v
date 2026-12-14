// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

import sync.arc
import time

pub enum NativeKind {
	connect_ssh
	connect_wsl
	connect_docker
	start_proxy
	kill
	upload_directory
	build_command
	build_stdio_command
	tcp_proxy_commands
	build_forward_ports_command
	ask_password
	get_download_url
	download_server_binary_locally
	set_status
	identity
	lookup_message_handler
	handle_message
}

pub struct NativeRequest implements Owned, Drop {
pub mut:
	kind              NativeKind
	options           RemoteConnectionOptions
	known_os          ?RemoteOs
	unique_identifier string
	reconnect         bool
	connections       []Connection
	delegates         []Delegate
	resources         []NativeHandle
	senders           []Sender
	receivers         []Receiver
	message           Envelope
	platform          RemotePlatform
	release_channel   ReleaseChannel
	version           ?string
	text              ?string
	program           ?string
	args              []string
	env               map[string]string
	working_directory ?string
	interactive       Interactive
	address           SocketAddress
	timeout           u64
	forwards          []PortForward
	command           RemoteCommand
}

@[markused]
pub fn (mut value NativeRequest) drop() {
	value.options.drop()
	value.unique_identifier = ''
	value.message.drop()
	for i in 0 .. value.connections.len { value.connections[i].drop() }
	value.connections = []Connection{}
	for i in 0 .. value.delegates.len { value.delegates[i].drop() }
	value.delegates = []Delegate{}
	for i in 0 .. value.resources.len { value.resources[i].drop() }
	value.resources = []NativeHandle{}
	for i in 0 .. value.senders.len { value.senders[i].drop() }
	value.senders = []Sender{}
	for i in 0 .. value.receivers.len { value.receivers[i].drop() }
	value.receivers = []Receiver{}
	value.version = none
	value.text = none
	value.program = none
	value.args = []string{}
	value.env = map[string]string{}
	value.working_directory = none
	value.forwards = []PortForward{}
	drop_owned(value.address)
	drop_owned(value.command)
}

pub struct NativeReply implements Owned, IClone, Drop {
pub mut:
	failure            string
	connections        []Connection
	resources          []NativeHandle
	commands           []CommandTemplate
	bytes              []u8
	texts              []string
	code               i32
	server_not_running bool
	found              bool
}

@[markused]
pub fn (mut value NativeReply) drop() {
	value.failure = ''
	for i in 0 .. value.connections.len { value.connections[i].drop() }
	value.connections = []Connection{}
	for i in 0 .. value.resources.len { value.resources[i].drop() }
	value.resources = []NativeHandle{}
	value.commands = []CommandTemplate{}
	value.texts = []string{}
	value.bytes = []u8{}
}

pub struct NativePoll implements Owned, Drop {
pub mut:
	status PollStatus
	reply  NativeReply
}

@[markused]
pub fn (mut value NativePoll) drop() { value.reply.drop() }

struct OperationCell implements Owned, Drop {
	resource NativeHandle
	poll     fn (&NativeResource) !NativePoll = unavailable_poll
mut:
	completed bool
	result    NativeReply
	keepalive []NativeHandle
}

@[markused]
fn (mut value OperationCell) drop() {
	value.resource.drop()
	value.result.drop()
	for i in 0 .. value.keepalive.len { value.keepalive[i].drop() }
	value.keepalive = []NativeHandle{}
}

pub struct NativeOperation implements Owned, IClone, Drop {
	owner arc.Arc[OperationCell]
}

pub fn native_operation(resource NativeHandle, poll fn (&NativeResource) !NativePoll) NativeOperation {
	return NativeOperation{ owner: arc.new(OperationCell{ resource: resource, poll: poll }) }
}

pub fn (value &NativeOperation) clone() NativeOperation {
	return NativeOperation{ owner: value.owner.clone() }
}

@[markused]
pub fn (mut value NativeOperation) drop() { value.owner.drop() }

pub fn (value &NativeOperation) poll() NativePoll {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.completed { return NativePoll{ status: .ready, reply: data.result.clone() } }
	mut result := data.poll(data.resource.resource()) or { NativePoll{ status: .ready, reply: NativeReply{ failure: err.msg() } } }
	defer { result.drop() }
	if result.status != .pending {
		data.completed = true
		data.result = result.reply.clone()
	}
	return NativePoll{ status: result.status, reply: result.reply.clone() }
}

pub struct Backend implements Owned, IClone, Drop {
pub mut:
	resource NativeHandle = native_handle(NativeResource{ name: 'uninstalled remote backend' })
	begin    fn (&NativeResource, NativeRequest) !NativeOperation = unavailable_begin
	call     fn (&NativeResource, NativeRequest) !NativeReply     = unavailable_call
}

pub fn (value &Backend) clone() Backend {
	return Backend{ resource: value.resource.clone(), begin: value.begin, call: value.call }
}

@[markused]
pub fn (mut value Backend) drop() { value.resource.drop() }

fn (value &Backend) start(request NativeRequest) !NativeOperation {
	operation := value.begin(value.resource.resource(), request)!
	C.zrc_lock()
	mut cell := unsafe { operation.owner.get() }
	cell.keepalive << value.resource.clone()
	C.zrc_unlock()
	return operation
}

fn unavailable_begin(_ &NativeResource, request NativeRequest) !NativeOperation {
	mut value := request
	defer { value.drop() }
	return error('remote backend unavailable: ${value.kind}')
}

fn unavailable_call(_ &NativeResource, request NativeRequest) !NativeReply {
	mut value := request
	defer { value.drop() }
	return error('remote backend unavailable: ${value.kind}')
}

pub struct Host implements Owned, IClone, Drop {
mut:
	detached arc.Arc[DetachedTasks] = arc.new(DetachedTasks{})
	executor []arc.Weak[DetachedTasks]
pub mut:
	backend          Backend
	debug_assertions bool
	release_channel  ReleaseChannel
	now_ms           fn (&NativeResource) u64           = monotonic_ms
	log              fn (&NativeResource, &string)      = default_log
	notify           fn (&NativeResource)               = default_notify
	emit             fn (&NativeResource, &RemoteEvent) = default_emit
	telemetry        fn (&NativeResource, &Telemetry)   = default_telemetry
}

pub fn (value &Host) clone() Host {
	return Host{ detached: value.detached.clone(), executor: value.executor.clone(), backend: value.backend.clone(), debug_assertions: value.debug_assertions, release_channel: value.release_channel, now_ms: value.now_ms, log: value.log, notify: value.notify, emit: value.emit, telemetry: value.telemetry }
}

fn (value &Host) for_channel() Host {
	return Host{ executor: if value.executor.len > 0 {
		value.executor.clone()
	} else {
		[value.detached.downgrade()]
	}, backend: value.backend.clone(), debug_assertions: value.debug_assertions, release_channel: value.release_channel, now_ms: value.now_ms, log: value.log, notify: value.notify, emit: value.emit, telemetry: value.telemetry }
}

@[markused]
pub fn (mut value Host) drop() {
	value.backend.drop()
	value.detached.drop()
	for i in 0 .. value.executor.len { value.executor[i].drop() }
	value.executor = []arc.Weak[DetachedTasks]{}
}

fn monotonic_ms(_ &NativeResource) u64 { return u64(time.sys_mono_now()) / 1000000 }

fn default_log(_ &NativeResource, text &string) { eprintln(*text) }

fn default_notify(_ &NativeResource) {}

fn default_emit(_ &NativeResource, _ &RemoteEvent) {}

fn default_telemetry(_ &NativeResource, _ &Telemetry) {}

fn (value &Host) clock() u64 { return value.now_ms(value.backend.resource.resource()) }

fn (value &Host) info(text string) { value.log(value.backend.resource.resource(), &text) }

fn (value &Host) changed() { value.notify(value.backend.resource.resource()) }

fn (value &Host) event(kind EventKind) {
	value.emit(value.backend.resource.resource(), &RemoteEvent{ kind: kind })
}

fn (value &Host) initial_timeout() u64 { return if value.debug_assertions { 5000 } else { 60000 } }

fn (value &Host) reconnect_timeout() u64 {
	return if value.debug_assertions { 5000 } else { 15000 }
}

pub struct Delegate implements Owned, IClone, Drop {
	backend Backend
}

pub fn delegate(value Backend) Delegate { return Delegate{ backend: value } }

pub fn (value &Delegate) clone() Delegate { return Delegate{ backend: value.backend.clone() } }

@[markused]
pub fn (mut value Delegate) drop() { value.backend.drop() }

pub fn (value &Delegate) ask_password(prompt string, sender Sender, cancellation Receiver) !NativeOperation {
	return value.backend.start(NativeRequest{ kind: .ask_password, text: prompt, senders: [sender], receivers: [cancellation] })
}

pub fn (value &Delegate) get_download_url(platform RemotePlatform, release_channel ReleaseChannel, version ?string) !NativeOperation {
	return value.backend.start(NativeRequest{ kind: .get_download_url, platform: platform, release_channel: release_channel, version: version })
}

pub fn (value &Delegate) download_server_binary_locally(platform RemotePlatform, release_channel ReleaseChannel, version ?string) !NativeOperation {
	return value.backend.start(NativeRequest{ kind: .download_server_binary_locally, platform: platform, release_channel: release_channel, version: version })
}

pub fn (value &Delegate) set_status(status ?string) ! {
	mut reply := value.backend.call(value.backend.resource.resource(), NativeRequest{ kind: .set_status, text: status })!
	defer { reply.drop() }
	if reply.failure.len > 0 { return error(reply.failure.clone()) }
}

pub struct ConnectionData implements Owned, Drop {
pub mut:
	backend                  Backend
	options                  RemoteConnectionOptions
	path_style               PathStyle
	platform                 RemotePlatform
	os_version               ?string
	shell                    string
	default_system_shell     string
	has_wsl_interop          bool
	shares_network_interface bool
	// Native transports update this state through the typed callback.
	has_been_killed     fn (&NativeResource) bool = connection_not_killed
	stdio_supported     bool
	tcp_proxy_supported bool
}

fn connection_not_killed(_ &NativeResource) bool { return false }

@[markused]
pub fn (mut value ConnectionData) drop() {
	value.backend.drop()
	value.options.drop()
	value.os_version = none
	value.shell = ''
	value.default_system_shell = ''
}

pub struct Connection implements Owned, IClone, Drop {
	owner arc.Arc[ConnectionData]
}

pub fn connection(value ConnectionData) Connection { return Connection{ owner: arc.new(value) } }

pub fn (value &Connection) clone() Connection { return Connection{ owner: value.owner.clone() } }

@[markused]
pub fn (mut value Connection) drop() { value.owner.drop() }

pub fn (value &'a Connection) data['a]() &'a ConnectionData { return value.owner.get() }

pub fn (value &Connection) start_proxy(identifier string, reconnect bool, incoming Sender, outgoing Receiver, activity Sender, delegate Delegate) !NativeOperation {
	data := value.owner.get()
	return data.backend.start(NativeRequest{ kind: .start_proxy, unique_identifier: identifier, reconnect: reconnect, senders: [
		incoming,
		activity,
	], receivers: [outgoing], delegates: [delegate] })
}

pub fn (value &Connection) upload_directory(source string, destination string) !NativeOperation {
	data := value.owner.get()
	return data.backend.start(NativeRequest{ kind: .upload_directory, text: source, working_directory: destination })
}

pub fn (value &Connection) kill() !NativeOperation {
	data := value.owner.get()
	return data.backend.start(NativeRequest{ kind: .kill })
}

pub fn (value &Connection) has_been_killed() bool {
	data := value.owner.get()
	return data.has_been_killed(data.backend.resource.resource())
}

pub fn (value &Connection) shares_network_interface() bool {
	return value.owner.get().shares_network_interface
}

pub fn (value &Connection) tcp_proxy_commands(address SocketAddress, timeout u64, program ?string, args &[]string) ![]CommandTemplate {
	data := value.owner.get()
	if !data.tcp_proxy_supported { return []CommandTemplate{} }
	mut reply := data.backend.call(data.backend.resource.resource(), NativeRequest{ kind: .tcp_proxy_commands, address: address, timeout: timeout, program: program, args: args.clone() })!
	defer { reply.drop() }
	if reply.failure.len > 0 { return error(reply.failure.clone()) }
	if reply.commands.len != 0 && reply.commands.len != 2 {
		return error('tcp_proxy_commands adapter must return zero or two commands')
	}
	return reply.commands.clone()
}

pub fn (value &Connection) build_command(program ?string, args &[]string, env &map[string]string, cwd ?string, forward ?PortForward, interactive Interactive) !CommandTemplate {
	data := value.owner.get()
	mut reply := data.backend.call(data.backend.resource.resource(), NativeRequest{ kind: .build_command, program: program, args: args.clone(), env: env.clone(), working_directory: cwd, forwards: if item := forward {
		[item.clone()]
	} else {
		[]PortForward{}
	}, interactive: interactive })!
	defer { reply.drop() }
	if reply.failure.len > 0 { return error(reply.failure.clone()) }
	if reply.commands.len != 1 { return error('build_command adapter returned no command') }
	return reply.commands[0].clone()
}

pub fn (value &Connection) build_stdio_command(command RemoteCommand) !StdioCommand {
	data := value.owner.get()
	if !data.stdio_supported {
		return error('stdio commands are not supported by this remote connection')
	}
	mut reply := data.backend.call(data.backend.resource.resource(), NativeRequest{ kind: .build_stdio_command, command: command })!
	defer { reply.drop() }
	if reply.failure.len > 0 { return error(reply.failure.clone()) }
	if reply.commands.len != 1 { return error('build_stdio_command adapter returned no command') }
	return StdioCommand{ command: reply.commands[0].clone(), input: reply.bytes.clone() }
}

pub fn (value &Connection) build_forward_ports_command(forwards []PortForward) !CommandTemplate {
	data := value.owner.get()
	mut reply := data.backend.call(data.backend.resource.resource(), NativeRequest{ kind: .build_forward_ports_command, forwards: forwards })!
	defer { reply.drop() }
	if reply.failure.len > 0 { return error(reply.failure.clone()) }
	if reply.commands.len != 1 {
		return error('build_forward_ports_command adapter returned no command')
	}
	return reply.commands[0].clone()
}

pub fn (value &Connection) connection_options() RemoteConnectionOptions {
	return value.owner.get().options.clone()
}

pub fn (value &Connection) path_style() PathStyle { return value.owner.get().path_style }

pub fn (value &Connection) remote_platform() RemotePlatform { return value.owner.get().platform }

pub fn (value &Connection) remote_os_version() ?string {
	return if text := value.owner.get().os_version { text.clone() } else { none }
}

pub fn (value &Connection) shell() string { return value.owner.get().shell.clone() }

pub fn (value &Connection) default_system_shell() string {
	return value.owner.get().default_system_shell.clone()
}

pub fn (value &Connection) has_wsl_interop() bool { return value.owner.get().has_wsl_interop }

pub fn (value &RemoteConnectionOptions) identity(backend &Backend) !string {
	mut reply := backend.call(backend.resource.resource(), NativeRequest{ kind: .identity, options: value.clone() })!
	defer { reply.drop() }
	if reply.failure.len > 0 { return error(reply.failure.clone()) }
	if reply.texts.len != 1 {
		return error('RemoteConnectionIdentity adapter returned no identity')
	}
	return reply.texts[0].clone()
}

fn unavailable_poll(_ &NativeResource) !NativePoll {
	return error('native operation poll unavailable')
}
