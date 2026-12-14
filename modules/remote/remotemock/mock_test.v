module remotemock

import os
import encoding.hex
import sync.arc

__global interception_events []string
__global context_releases int
__global forwarded bool
fn release_context(_ u64) { context_releases++ }
fn no_release(_ u64) {}
fn context(id u64) Ui2Context { return ui2_context(ContextApi{id: id, thread_id: 1, release: release_context}) }
fn client_intercept(_ u64, mut message Envelope) { interception_events << 'client'; message.id++; message.payload << u8(1) }
fn server_intercept(_ u64, mut message Envelope) { interception_events << 'server'; message.id += 10; message.payload << u8(2) }
fn release_guard(guard ConnectGuard) { assert !guard.flag.load() }
fn test_registry_guard_configuration_and_reconnection() {
 mut registry := MockConnectionRegistry{}
 client := context(1)
 server_cx := context(2)
 options, server, mut guard := new_connection(mut registry, &client, &server_cx)
 configured := ConnectionOptions{kind: .mock, id: options.id}
 registry.enable_tcp_proxy(&options) or { panic(err) }
 registry.set_path_style(&configured, .windows)
 registry.report_connection_options(&configured, ConnectionOptions{kind: .external, external_payload: 'saved ssh settings'})
 mut pending := registry.take(&options) or { panic('pending connection missing') }
 assert pending.poll() == none
 assert registry.take(&options) == none
 guard.connect()
 connection := pending.poll() or { panic('guard did not release') }
 assert pending.poll() == none
 assert connection.path_style() == .windows
 assert connection.connection_options().external_payload == 'saved ssh settings'
 assert !connection.has_been_killed()
 connection.kill() or { panic(err) }
 assert !connection.has_been_killed()
 assert connection.remote_platform().os == 'linux'
 assert connection.remote_platform().arch == 'x86_64'
 assert connection.remote_os_version() == none
 assert connection.shell() == 'sh' && connection.default_system_shell() == 'sh'
 assert !connection.has_wsl_interop()
 path := '/tmp'
 connection.upload_directory(path.clone(), RemotePathBuf{path: path.clone()}, &client) or { panic(err) }
 before := server.generation()
 connection.simulate_disconnect(&client)
 assert server.generation() == before + 1
 replacement, guard2 := new_with_opts(options.clone(), mut registry, &client, &server_cx)
 release_guard(guard2)
 mut reconnect := registry.take(&options) or { panic('reconnect missing') }
 assert reconnect.poll() != none
 assert replacement.generation() == 0
}
fn test_commands_preserve_tcp_attach_bootstrap_and_port_arguments() {
 mut registry := MockConnectionRegistry{}
 cx := context(3)
 opts, _, mut guard := new_connection(mut registry, &cx, &cx)
 registry.enable_tcp_proxy(&opts) or { panic(err) }
 mut pending := registry.take(&opts) or { panic('missing') }
 guard.connect()
 connection := pending.poll() or { panic('missing') }
 address := '[::1]:1234'
 arguments_list := ['a b', '--flag']
 program := 'tool'
 commands := connection.tcp_proxy_commands(&address, 25, &program, &arguments_list) or { panic('not enabled') }
 assert commands.launch.program == 'mock-remote-server'
 assert commands.launch.args == ['tcp', address, '25', '--', 'tool', 'a b', '--flag']
 assert commands.attach.args == ['tcp', address, '25']
 env := {'A': 'value'}
 command := connection.build_command(none, &arguments_list, &env, '/work dir', none, .no)
 assert command.program == 'mock'
 assert command.args == ['-T', '-w', '/work dir', 'sh', 'a b', '--flag']
 assert command.env['A'] == 'value' && env['A'] == 'value'
 forwards := connection.build_forward_ports_command([PortForward{local_port: 1, host: 'localhost', remote_port: 2}, PortForward{local_port: 3, host: '::1', remote_port: 4}])
 assert forwards.args == ['-N', '1:localhost:2', '3:::1:4']
}
fn test_proxy_bias_interceptors_activity_and_disconnection() {
 interception_events = []string{}
 mut registry := MockConnectionRegistry{}
 cx := context(4)
 opts, server, mut guard := new_connection(mut registry, &cx, &cx)
 options := ConnectionOptions{kind: .mock, id: opts.id}
 registry.intercept_messages(&options, message_interceptors(InterceptorApi{context: 0, client_to_server: client_intercept, server_to_client: server_intercept, release: no_release}))
 mut pending := registry.take(&opts) or { panic('missing') }
 guard.connect()
 connection := pending.poll() or { panic('missing') }
 incoming, client_receiver := channel(0)
 mut client_sender, outgoing := channel(0)
 activity, activity_receiver := channel(1)
 delegate := arc.new(MockDelegate{})
 mut task := connection.start_proxy('ignored', false, incoming, outgoing, activity, delegate.clone(), &cx)
 server.send(Envelope{id: 1, payload: [u8(8)]}) or { panic(err) }
 server.send(Envelope{id: 2, payload: [u8(9)]}) or { panic(err) }
 client_sender.send(Envelope{id: 3, payload: [u8(7)]}) or { panic(err) }
 assert delegate.strong_count() == 1
 assert task.poll() == none
 assert interception_events == ['server', 'server', 'client']
 first := client_receiver.poll()
 assert first.ready && first.message.id == 11 && first.message.payload == [u8(8), 2]
 second := client_receiver.poll()
 assert second.ready && second.message.id == 12
 received := server.poll()
 assert received.ready && received.message.id == 4 && received.message.payload == [u8(7), 1]
 assert activity_receiver.poll().ready
 assert !activity_receiver.poll().ready
 connection.simulate_disconnect(&cx)
 assert task.poll() or { -1 } == 1
 client_sender.drop()
}
fn external_proxy(_ u64, incoming Sender, outgoing Receiver) ! {
 forwarded = true
 incoming.send(Envelope{id: 99})!
 assert !outgoing.poll().ready
}
fn test_proxy_exit_override_and_forwarded_future_retains_activity() {
 mut registry := MockConnectionRegistry{}
 cx := context(5)
 opts, _, mut guard := new_connection(mut registry, &cx, &cx)
 mut pending := registry.take(&opts) or { panic('missing') }
 guard.connect()
 connection := pending.poll() or { panic('missing') }
 connection.set_proxy_exit_code(27)
 incoming1, _ := channel(0)
 _, outgoing1 := channel(0)
 activity1, _ := channel(1)
 delegate := arc.new(MockDelegate{})
 mut ready := connection.start_proxy('', true, incoming1, outgoing1, activity1, delegate.clone(), &cx)
 assert ready.poll() or { -1 } == 27
 connection.set_proxy_exit_code(none)
 connection.set_proxy_forwarder(proxy_forwarder(ProxyApi{context: 0, forward: external_proxy, release: no_release}))
 incoming, receiver := channel(0)
 sender, outgoing := channel(0)
 activity, activity_receiver := channel(1)
 forwarded = false
 mut task := connection.start_proxy('', false, incoming, outgoing, activity, delegate.clone(), &cx)
 assert forwarded
 assert receiver.poll().message.id == 99
 assert task.poll() == none
 assert !activity_receiver.poll().closed
 mut failed := false
 sender.send(Envelope{}) or { failed = true; assert err.msg() == 'channel receiver is closed' }
 assert failed
}
fn weak_connection() arc.Weak[ConnectionData] {
 mut registry := MockConnectionRegistry{}
 cx := context(6)
 opts, _, mut guard := new_connection(mut registry, &cx, &cx)
 mut pending := registry.take(&opts) or { panic('missing') }
 guard.connect()
 connection := pending.poll() or { panic('missing') }
 return connection.owner.downgrade()
}
fn test_shared_connection_and_context_release_on_scope_exit() {
 context_releases = 0
 weak := weak_connection()
 assert weak.upgrade() == none
 assert context_releases == 1
}
fn command_payload(_ &RemoteCommand) ![]u8 { return [u8(0), 1, 2, 255, 10, 9] }
fn test_stdio_bootstrap_reads_exact_binary_frame_without_target_path() {
 $if windows { return }
 command := RemoteCommand{program: '/bin/sh', args: ['-c', 'printf \'%s\\n\' "$MOCK_STDIO_FRAME_HEX"; exec /bin/cat'], env: {'PATH': '/nonexistent'}, encode: command_payload}
 bootstrap := stdio_bootstrap_command(command) or { panic(err) }
 message := [u8(65), 0, 255, 10]
 input_path := os.join_path(@VMODROOT, 'build', 'tmp', 'remotemock-stdio-${os.getpid()}')
 defer { os.rm(input_path) or {} }
 mut input := bootstrap.payload.clone()
 input << message
 os.write_file_array(input_path, input) or { panic(err) }
 mut process := os.new_process(bootstrap.command.program.clone())
 process.set_args(bootstrap.command.args.clone())
 process.set_environment(bootstrap.command.env.clone())
 process.set_redirect_stdio()
 process.set_stdin_path(input_path.clone())
 process.run()
 stdout := process.stdout_slurp()
 stderr := process.stderr_slurp()
 process.wait()
 assert process.code == 0 && stderr == ''
 mut expected := (hex.encode(bootstrap.payload) + '\n').bytes()
 expected << message
 assert stdout.bytes() == expected
 process.close()
 os.write_file_array(input_path, bootstrap.payload[..3]) or { panic(err) }
 mut truncated := os.new_process(bootstrap.command.program.clone())
 truncated.set_args(bootstrap.command.args.clone())
 truncated.set_environment(bootstrap.command.env.clone())
 truncated.set_redirect_stdio()
 truncated.set_stdin_path(input_path.clone())
 truncated.run()
 short_stdout := truncated.stdout_slurp()
 short_stderr := truncated.stderr_slurp()
 truncated.wait()
 assert truncated.code == 1 && short_stdout == ''
 assert short_stderr == 'mock stdio bootstrap read 6 hex digits, expected 12\n'
 truncated.close()
}
