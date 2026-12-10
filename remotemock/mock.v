// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/remote/src/transport/mock.rs at 1ee5d079.
module remotemock

import sync.arc

pub struct MockConnectionOptions implements Owned, IClone { pub: id u64 }
pub enum OptionsKind { mock external }
pub struct ConnectionOptions implements IClone { pub: kind OptionsKind id u64 external_payload string }
pub enum PathStyle { unix windows }
pub enum Interactive { yes no }
pub struct RemotePlatform { pub: os string = 'linux' arch string = 'x86_64' }
pub struct CommandTemplate implements IClone { pub: program string args []string env map[string]string }
pub struct PortForward implements IClone { pub: local_port u16 host string remote_port u16 }
pub struct RemoteCommand implements IClone {
pub:
 program string
 args []string
 env map[string]string
 working_dir ?string
 encode fn (&RemoteCommand) ![]u8 @[required]
}
pub struct Bootstrap { pub: command CommandTemplate payload []u8 }
pub struct ProxyCommands { pub: launch CommandTemplate attach CommandTemplate }

pub struct ContextApi implements Drop {
pub:
 id u64
 thread_id u64
 release fn (u64) @[required]
mut:
 dropped bool
}
pub fn (mut api ContextApi) drop() { if api.dropped { return }; api.dropped = true; api.release(api.id) }
pub struct Ui2Context implements IClone, Drop { owner arc.Arc[ContextApi] mut: dropped bool }
pub fn ui2_context(api ContextApi) Ui2Context { return Ui2Context{owner: arc.new(api)} }
pub fn (cx &Ui2Context) clone() Ui2Context { return Ui2Context{owner: cx.owner.clone()} }
pub fn (mut cx Ui2Context) drop() { if cx.dropped { return }; cx.dropped = true; cx.owner.drop() }
pub struct SendableCx { context Ui2Context }
pub fn sendable_context(cx &Ui2Context) SendableCx { return SendableCx{context: cx.clone()} }
pub fn (cx &SendableCx) get(caller &Ui2Context) Ui2Context {
 assert cx.context.owner.get().thread_id == caller.owner.get().thread_id, 'mock contexts must be used on the ui2 test thread'
 return cx.context.clone()
}

pub struct InterceptorApi implements Drop {
pub:
 context u64
 client_to_server fn (u64, mut Envelope) @[required]
 server_to_client fn (u64, mut Envelope) @[required]
 release fn (u64) @[required]
mut:
 dropped bool
}
pub fn (mut api InterceptorApi) drop() { if api.dropped { return }; api.dropped = true; api.release(api.context) }
pub struct MessageInterceptors implements IClone, Drop { owner arc.Arc[InterceptorApi] mut: dropped bool }
pub fn message_interceptors(api InterceptorApi) MessageInterceptors { return MessageInterceptors{owner: arc.new(api)} }
pub fn (interceptors &MessageInterceptors) clone() MessageInterceptors { return MessageInterceptors{owner: interceptors.owner.clone()} }
pub fn (mut interceptors MessageInterceptors) drop() { if interceptors.dropped { return }; interceptors.dropped = true; interceptors.owner.drop() }
pub struct ProxyApi implements Drop {
pub:
 context u64
 forward fn (u64, Sender, Receiver) ! @[required]
 release fn (u64) @[required]
mut:
 dropped bool
}
pub fn (mut api ProxyApi) drop() { if api.dropped { return }; api.dropped = true; api.release(api.context) }
pub struct ProxyForwarder implements IClone, Drop { owner arc.Arc[ProxyApi] mut: dropped bool }
pub fn proxy_forwarder(api ProxyApi) ProxyForwarder { return ProxyForwarder{owner: arc.new(api)} }
pub fn (forwarder &ProxyForwarder) clone() ProxyForwarder { return ProxyForwarder{owner: forwarder.owner.clone()} }
pub fn (mut forwarder ProxyForwarder) drop() { if forwarder.dropped { return }; forwarder.dropped = true; forwarder.owner.drop() }

struct ConnectionData {
 options MockConnectionOptions
 server ServerClient
 server_cx SendableCx
mut:
 tcp_proxy bool
 interceptors MessageInterceptors
 path_style PathStyle
 reported ConnectionOptions
 has_reported bool
 proxy_forwarder ProxyForwarder
 has_forwarder bool
 proxy_exit_code ?int
}
pub struct MockRemoteConnection implements IClone, Drop {
 owner arc.Arc[ConnectionData]
mut:
 dropped bool
}
pub fn (connection &MockRemoteConnection) clone() MockRemoteConnection { return MockRemoteConnection{owner: connection.owner.clone()} }
pub fn (mut connection MockRemoteConnection) drop() { if connection.dropped { return }; connection.dropped = true; connection.owner.drop() }
pub struct ConnectGuard implements Owned, Drop { flag arc.Atomic[bool] mut: dropped bool }
pub fn (mut guard ConnectGuard) drop() { if guard.dropped { return }; guard.dropped = true; guard.flag.store(true); guard.flag.drop() }
pub fn (mut guard ConnectGuard) connect() { guard.drop() }
pub struct PendingConnection implements Drop {
mut:
 flag arc.Atomic[bool]
 connection MockRemoteConnection
 completed bool
}
pub fn (mut pending PendingConnection) poll() ?MockRemoteConnection {
 if pending.completed || !pending.flag.load() { return none }
 result := pending.connection.clone()
 pending.drop()
 return result
}
pub fn (mut pending PendingConnection) drop() {
 if pending.completed { return }; pending.completed = true
 pending.flag.drop(); pending.connection.drop()
}
struct PendingEntry {
 id u64
 flag arc.Atomic[bool]
 connection MockRemoteConnection
}
pub struct MockConnectionRegistry {
mut:
 entries []PendingEntry
}
fn (registry &MockConnectionRegistry) pending(options &ConnectionOptions) int {
 assert options.kind == .mock, 'this requires a mock connection'
 for index in 0 .. registry.entries.len { if registry.entries[index].id == options.id { return index } }
 panic('the mock connection must be configured before connecting')
}
pub fn (mut registry MockConnectionRegistry) enable_tcp_proxy(options &MockConnectionOptions) ! {
 for index in 0 .. registry.entries.len {
  if registry.entries[index].id == options.id {
   if registry.entries[index].connection.owner.strong_count() != 1 { return error('Mock connection already shared') }
   mut data := unsafe { registry.entries[index].connection.owner.get() }
   data.tcp_proxy = true
   return
  }
 }
 return error('Missing mock connection')
}
pub fn (mut registry MockConnectionRegistry) take(options &MockConnectionOptions) ?PendingConnection {
 for index in 0 .. registry.entries.len {
  if registry.entries[index].id == options.id {
   result := PendingConnection{flag: registry.entries[index].flag.clone(), connection: registry.entries[index].connection.clone()}
   registry.entries.delete(index)
   return result
  }
 }
 return none
}
pub fn (registry &MockConnectionRegistry) intercept_messages(options &ConnectionOptions, interceptors MessageInterceptors) {
 index := registry.pending(options)
 C.zrm_lock(); defer { C.zrm_unlock() }
 mut data := unsafe { registry.entries[index].connection.owner.get() }
 data.interceptors = interceptors
}
pub fn (registry &MockConnectionRegistry) set_path_style(options &ConnectionOptions, style PathStyle) {
 index := registry.pending(options)
 C.zrm_lock(); defer { C.zrm_unlock() }
 mut data := unsafe { registry.entries[index].connection.owner.get() }
 data.path_style = style
}
pub fn (registry &MockConnectionRegistry) report_connection_options(options &ConnectionOptions, reported ConnectionOptions) {
 index := registry.pending(options)
 C.zrm_lock(); defer { C.zrm_unlock() }
 mut data := unsafe { registry.entries[index].connection.owner.get() }
 data.reported = reported
 data.has_reported = true
}
pub fn new_connection(mut registry MockConnectionRegistry, client_cx &Ui2Context, server_cx &Ui2Context) (MockConnectionOptions, ServerClient, ConnectGuard) {
 options := MockConnectionOptions{id: C.zrm_next_id()}
 server, guard := new_with_opts(options.clone(), mut registry, client_cx, server_cx)
 return options, server, guard
}
pub fn new_with_opts(options MockConnectionOptions, mut registry MockConnectionRegistry, client_cx &Ui2Context, server_cx &Ui2Context) (ServerClient, ConnectGuard) {
 assert client_cx.owner.get().thread_id == server_cx.owner.get().thread_id
 server := new_server_client()
 connection := MockRemoteConnection{owner: arc.new(ConnectionData{options: options.clone(), server: server.clone(), server_cx: sendable_context(server_cx), interceptors: passthrough_interceptors(), proxy_forwarder: disabled_forwarder(), path_style: $if windows { PathStyle.windows } $else { PathStyle.unix }})}
 flag := arc.new_atomic(false)
 // HashMap::insert replaces an earlier pending server for this identifier.
 for index in 0 .. registry.entries.len { if registry.entries[index].id == options.id { registry.entries.delete(index); break } }
 registry.entries << PendingEntry{id: options.id, flag: flag.clone(), connection: connection}
 return server, ConnectGuard{flag: flag}
}

pub fn (connection &MockRemoteConnection) kill() ! {}
pub fn (connection &MockRemoteConnection) has_been_killed() bool { return false }
pub fn (connection &MockRemoteConnection) tcp_proxy_commands(address &string, timeout u64, program ?&string, args &[]string) ?ProxyCommands {
 if !connection.tcp_proxy_enabled() { return none }
 mut argv := ['tcp', address.clone(), timeout.str()]
 attach := argv.clone()
 if value := program { argv << '--'; argv << value.clone(); for arg in args { argv << arg.clone() } }
 return ProxyCommands{launch: CommandTemplate{program: 'mock-remote-server', args: argv}, attach: CommandTemplate{program: 'mock-remote-server', args: attach}}
}
pub fn (connection &MockRemoteConnection) build_command(program ?string, args &[]string, env &map[string]string, working_dir ?string, _ ?PortForward, interactive Interactive) CommandTemplate {
 shell := program or { 'sh' }
 mut result := [if interactive == .yes { '-t' } else { '-T' }]
 if connection.tcp_proxy_enabled() { if dir := working_dir { result << '-w'; result << dir.clone() } }
 result << shell.clone()
 for arg in args { result << arg.clone() }
 return CommandTemplate{program: 'mock', args: result, env: env.clone()}
}
pub fn (connection &MockRemoteConnection) build_stdio_command(command RemoteCommand) !Bootstrap { return stdio_bootstrap_command(command) }
pub fn (connection &MockRemoteConnection) build_forward_ports_command(forwards []PortForward) CommandTemplate {
 mut args := ['-N']
 for forward in forwards { args << '${forward.local_port}:${forward.host}:${forward.remote_port}' }
 return CommandTemplate{program: 'mock', args: args}
}
pub struct RemotePathBuf implements IClone { pub: path string style PathStyle }
pub fn (connection &MockRemoteConnection) upload_directory(_ string, _ RemotePathBuf, _ &Ui2Context) ! {}
pub fn (connection &MockRemoteConnection) connection_options() ConnectionOptions {
 C.zrm_lock(); defer { C.zrm_unlock() }
 if connection.owner.get().has_reported { return connection.owner.get().reported.clone() }
 return ConnectionOptions{kind: .mock, id: connection.owner.get().options.id}
}
pub fn (connection &MockRemoteConnection) simulate_disconnect(cx &Ui2Context) {
 mut async_context := connection.owner.get().server_cx.get(cx)
 defer { async_context.drop() }
 mut outgoing, mut discarded_incoming := channel(0)
 mut discarded_outgoing, mut incoming := channel(0)
 discarded_incoming.drop(); discarded_outgoing.drop()
 connection.owner.get().server.reconnect(incoming, outgoing)
}
pub fn (connection &MockRemoteConnection) path_style() PathStyle { C.zrm_lock(); defer { C.zrm_unlock() }; return connection.owner.get().path_style }
pub fn (connection &MockRemoteConnection) remote_platform() RemotePlatform { return RemotePlatform{} }
pub fn (connection &MockRemoteConnection) remote_os_version() ?string { return none }
pub fn (connection &MockRemoteConnection) shell() string { return 'sh'.to_owned() }
pub fn (connection &MockRemoteConnection) default_system_shell() string { return 'sh'.to_owned() }
pub fn (connection &MockRemoteConnection) has_wsl_interop() bool { return false }
pub fn (connection &MockRemoteConnection) set_proxy_exit_code(code ?int) { C.zrm_lock(); defer { C.zrm_unlock() }; mut data := unsafe { connection.owner.get() }; data.proxy_exit_code = code }
pub fn (connection &MockRemoteConnection) set_proxy_forwarder(forwarder ProxyForwarder) { C.zrm_lock(); defer { C.zrm_unlock() }; mut data := unsafe { connection.owner.get() }; data.proxy_forwarder = forwarder; data.has_forwarder = true }

pub const mock_stdio_frame_hex = 'MOCK_STDIO_FRAME_HEX'
pub fn stdio_bootstrap_command(command RemoteCommand) !Bootstrap {
 payload := command.encode(&command)!
 script := '${mock_stdio_frame_hex}="\$(command -p dd bs=1 count=${payload.len} 2>/dev/null | command -p od -An -v -tx1 | command -p tr -d \' \\n\')" || exit 1; [ "\${#${mock_stdio_frame_hex}}" -eq ${payload.len * 2} ] || { printf \'mock stdio bootstrap read %s hex digits, expected ${payload.len * 2}\\n\' "\${#${mock_stdio_frame_hex}}" >&2; exit 1; }; export ${mock_stdio_frame_hex}; exec "\$@"'
 mut args := ['-c', script, 'sh', command.program.clone()]
 for arg in command.args { args << arg.clone() }
 return Bootstrap{command: CommandTemplate{program: '/bin/sh', args: args, env: command.env.clone()}, payload: payload}
}
pub struct MockDelegate {}
pub fn (delegate &MockDelegate) ask_password() { panic('MockDelegate::ask_password should not be called in tests') }
pub fn (delegate &MockDelegate) download_server_binary_locally() !string { panic('MockDelegate::download_server_binary_locally should not be called in tests') }
pub fn (delegate &MockDelegate) get_download_url() !string { panic('MockDelegate::get_download_url should not be called in tests') }
pub fn (delegate &MockDelegate) set_status(_ ?string) {}

fn (connection &MockRemoteConnection) tcp_proxy_enabled() bool {
 C.zrm_lock(); defer { C.zrm_unlock() }
 return connection.owner.get().tcp_proxy
}
fn proxy_exit_code(connection &MockRemoteConnection) ?int {
 C.zrm_lock(); defer { C.zrm_unlock() }
 return connection.owner.get().proxy_exit_code
}
fn proxy_forwarder_snapshot(connection &MockRemoteConnection) ?ProxyForwarder {
 C.zrm_lock(); defer { C.zrm_unlock() }
 if connection.owner.get().has_forwarder { return connection.owner.get().proxy_forwarder.clone() }
 return none
}
fn interceptor_snapshot(connection &MockRemoteConnection) MessageInterceptors {
 C.zrm_lock(); defer { C.zrm_unlock() }
 return connection.owner.get().interceptors.clone()
}

fn ignore_interception(_ u64, mut _ Envelope) {}
fn ignore_context_release(_ u64) {}
fn passthrough_interceptors() MessageInterceptors {
 return message_interceptors(InterceptorApi{client_to_server: ignore_interception, server_to_client: ignore_interception, release: ignore_context_release})
}
fn unconfigured_forwarder(_ u64, _ Sender, _ Receiver) ! { return error('no proxy override configured') }
fn disabled_forwarder() ProxyForwarder { return proxy_forwarder(ProxyApi{forward: unconfigured_forwarder, release: ignore_context_release}) }
