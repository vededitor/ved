// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module dockertransport
import sync.arc
import json2
struct TestHost {
 responses []ProcessOutput
 index arc.Atomic[int] = arc.new_atomic(0)
 released arc.Atomic[int] = arc.new_atomic(0)
 copied arc.Atomic[int] = arc.new_atomic(0)
 selection UploadSelection
 timed TimedOutput
 copy_failure ?string
}
fn (host &TestHost) globals() Globals { panic('unused test host method: globals') }
fn (host &TestHost) current_version() string { panic('unused test host method: current_version') }
fn (host &TestHost) process_id() u32 { panic('unused test host method: process_id') }
fn (host &TestHost) now_millis() i64 { panic('unused test host method: now_millis') }
fn (host &TestHost) log(level string, message string) {  }
fn (host &TestHost) set_status(message string) {  }
fn (host &TestHost) environment(name &string) ?string { panic('unused test host method: environment') }
fn (host &TestHost) valid_environment_name(name &string) bool { return name.len > 0 && !name.contains('=') && !name.contains('\n') && !name.contains('\x00') }
fn (host &TestHost) redact_command(command &string) string { return command.clone() }
fn (host &TestHost) debug_string(value &string) string { return json2.encode(value.clone()) }
fn (host &TestHost) parse_platform(uname &string) !RemotePlatform { return error('unused test host method: parse_platform') }
fn (host &TestHost) os_version_command(os RemoteOs) OsVersionCommand { panic('unused test host method: os_version_command') }
fn (host &TestHost) parse_os_version(os RemoteOs, output &string) ?string { panic('unused test host method: parse_os_version') }
fn (host &TestHost) normalize_remote_path(path &string, style PathStyle) string { return if style == .windows { path.replace('\\', '/') } else { path.clone() } }
fn (host &TestHost) display_relative_path(path &string, style PathStyle) string { return path.clone() }
fn (host &TestHost) server_directory() string { panic('unused test host method: server_directory') }
fn (host &TestHost) release_dev_name(channel ReleaseChannel) string { panic('unused test host method: release_dev_name') }
fn (host &TestHost) quote_posix(value &string) !string { return error('unused test host method: quote_posix') }
fn (host &TestHost) build_from_source(platform RemotePlatform, binary_exists bool) !OptionalPath { return error('unused test host method: build_from_source') }
fn (host &TestHost) native_file_name(path &NativePath) string { panic('unused test host method: native_file_name') }
fn (host &TestHost) debug_path(path &NativePath) string { return path.bytes.bytestr() }
fn (host &TestHost) get_download_url(platform RemotePlatform, channel ReleaseChannel, version &OptionalText) !OptionalText { return error('unused test host method: get_download_url') }
fn (host &TestHost) download_server_locally(platform RemotePlatform, channel ReleaseChannel, version &OptionalText) !NativePath { return error('unused test host method: download_server_locally') }
fn (host &TestHost) metadata_size(path &NativePath) !u64 { return error('unused test host method: metadata_size') }
fn (host &TestHost) read_directory(path &NativePath) ![]DirectoryEntry { return error('unused test host method: read_directory') }
fn (host &TestHost) open_file(path &NativePath) !arc.Arc[Resource] { return resource(1, TestResource{ released: host.released.clone() }) }
fn (host &TestHost) file_size(file &arc.Arc[Resource]) !u64 { return 1 }
fn (host &TestHost) run_output(spec ProcessSpec) !ProcessOutput { index := host.index.load(); host.index.add(1); if index >= host.responses.len { return error('unexpected command') }; return host.responses[index].clone() }
fn (host &TestHost) spawn_process(spec ProcessSpec) !arc.Arc[Resource] { assert spec.kill_on_drop; assert spec.stdin == .piped; return resource(2, TestResource{ released: host.released.clone() }) }
fn (host &TestHost) start_copy(file arc.Arc[Resource], child &arc.Arc[Resource]) !arc.Arc[Resource] { return resource(3, TestResource{ released: host.released.clone(), held: [file, child.clone()] }) }
fn (host &TestHost) start_output(child arc.Arc[Resource]) arc.Arc[Resource] { return resource(4, TestResource{ released: host.released.clone(), held: [child] }) }
fn (host &TestHost) select_copy_output(copy &arc.Arc[Resource], output &arc.Arc[Resource]) !UploadSelection { return host.selection.clone() }
fn (host &TestHost) await_output_timeout(output &arc.Arc[Resource], seconds u64) !TimedOutput { return host.timed.clone() }
fn (host &TestHost) await_copy(copy &arc.Arc[Resource]) ! { host.copied.add(1); if failure := host.copy_failure { return error(failure) } }
fn (host &TestHost) spawn_upload(work UploadWork) arc.Arc[Resource] { panic('unused test host method: spawn_upload') }
fn (host &TestHost) await_upload(task &arc.Arc[Resource]) ! { return error('unused test host method: await_upload') }
fn (host &TestHost) await_any_upload(tasks &[]arc.Arc[Resource]) !int { return error('unused test host method: await_any_upload') }
fn (host &TestHost) spawn_directory(work DirectoryWork) arc.Arc[Resource] { panic('unused test host method: spawn_directory') }
fn (host &TestHost) spawn_proxy(work ProxyWork) arc.Arc[Resource] { panic('unused test host method: spawn_proxy') }
fn (host &TestHost) rpc_over_stdio(child arc.Arc[Resource], channels RpcChannels) !int { return error('unused test host method: rpc_over_stdio') }
fn (host &TestHost) encode_remote_command(command &RemoteCommand) ![]u8 { return json2.encode(command).bytes() }

fn test_options_and_metadata_defaults() {
 connection := DockerExecConnection{ options: DockerConnectionOptions{ name: 'container', remote_user: 'user', container_id: 'id' } }
 assert connection.docker_cli() == 'docker'
 assert connection.path_style() == .unix
 assert connection.remote_platform().os == .linux
 assert connection.remote_platform().arch == .x86_64
 assert connection.default_system_shell() == '/bin/sh'
 assert !connection.has_wsl_interop()
 assert !connection.has_been_killed()
 connection.kill() or { panic(err) }
}
fn test_environment_filtering_and_override_order() {
 host := Host(TestHost{})
 connection := DockerExecConnection{ options: DockerConnectionOptions{ remote_user: 'u', container_id: 'id', remote_env: {'A': 'first', 'NAME=BAD': 'no'} } }
 args := connection.docker_exec_arguments(&shell_sh, '/work', &{'A': 'second', 'B': 'three'}, &['-c', 'echo hi'], &host)
 assert args == ['-w', '/work', '-u', 'u', '-e', 'A=first', '-e', 'A=second', '-e', 'B=three', 'id', 'sh', '-c', 'echo hi']
}
fn test_redaction_preserves_boundaries() {
 host := Host(TestHost{})
 cli := 'docker'
 args := ['-e', 'TOKEN=private', 'sh', 'first\nsecond']
 result := redact_arguments(&cli, &exec_command_name, &args, &host)
 assert result.contains('TOKEN=<redacted>')
 assert !result.contains('private')
 assert result.contains('first\\nsecond')
 assignment := 'A=B=C'
 assert redact_environment(&assignment) == 'A=<redacted>'
 plain := 'argument'
 assert redact_environment(&plain) == 'argument'
}
fn test_build_command_tilde_shell_and_podman() {
 host := Host(TestHost{})
 connection := DockerExecConnection{ remote_dir_for_server: '/home/user', options: DockerConnectionOptions{ use_podman: true, remote_user: 'u', container_id: 'id' }, login_shell: '/bin/zsh' }
 command := connection.build_command(none, &[]string{}, &map[string]string{}, '~/work', none, .yes, &host) or { panic(err) }
 assert command.program == 'podman'
 assert command.args == ['exec', '-u', 'u', '-w', '/home/user/work', '-it', 'id', '/bin/zsh', '-l']
 assert command.env.len == 0
 if _ := connection.build_command(none, &[]string{}, &map[string]string{}, none, PortForward{}, .no, &host) { assert false }
}
fn test_tcp_proxy_keeps_remote_paths_and_argument_boundaries() {
 connection := DockerExecConnection{ remote_dir_for_server: '/tmp/zed/', remote_binary_relpath: relative_path('remote server') }
 address := '[::1]:123'
 pair := connection.tcp_proxy_commands(&address, 42, '/python with spaces', &['arg with spaces']) or { panic(err) }
 assert pair.proxy.program == '/tmp/zed/remote server'
 assert pair.attach.program == pair.proxy.program
 assert pair.attach.args == ['tcp', '[::1]:123', '42']
 assert pair.proxy.args == ['tcp', '[::1]:123', '42', '--', '/python with spaces', 'arg with spaces']
}
fn test_stdio_merges_filters_and_encodes_command() {
 host := Host(TestHost{})
 connection := DockerExecConnection{ remote_dir_for_server: '/home/u/', remote_binary_relpath: relative_path('.zed/server'), options: DockerConnectionOptions{ remote_user: 'u', container_id: 'id', remote_env: {'TOKEN': 'old'} } }
 result := connection.build_stdio_command(RemoteCommand{ program: 'agent', env: {'TOKEN': 'new', 'BAD=NAME': 'dropped'}, working_dir: '~/work' }, &host) or { panic(err) }
 assert result.command.args == ['exec', '-u', 'u', '-w', '/home/u/work', '-i', 'id', '/home/u/.zed/server', 'exec']
 text := result.payload.bytestr()
 assert text.contains('new')
 assert !text.contains('dropped')
}
fn test_delimiters_remove_shell_noise() {
 host := Host(TestHost{ responses: [ProcessOutput{ success: true, stdout: 'noise=====ZED_DELIM_7f3a9c=====wanted=====ZED_DELIM_7f3a9c=====tail' }] })
 connection := DockerExecConnection{}
 script := 'echo wanted'
 assert connection.run_docker_exec_delimited(&script, &host) or { panic(err) } == 'wanted'
}
fn test_discover_shell_falls_back_to_passwd() {
 host := Host(TestHost{ responses: [ProcessOutput{ success: true, stdout: ' \n' }, ProcessOutput{ success: true, stdout: '/bin/bash\n' }] })
 connection := DockerExecConnection{}
 assert connection.discover_shell(&host) == '/bin/bash'
}
fn test_command_failure_keeps_stderr_and_redacts_environment() {
 host := Host(TestHost{ responses: [ProcessOutput{ success: false, stderr: 'missing program' }] })
 connection := DockerExecConnection{ options: DockerConnectionOptions{ remote_env: {'TOKEN': 'secret'} } }
 if _ := connection.run_docker_exec(&shell_sh, none, &map[string]string{}, &[]string{}, &host) { assert false }
 else { assert err.msg().contains('TOKEN=<redacted>'); assert !err.msg().contains('secret'); assert err.msg().contains('missing program') }
}

struct TestResource implements Drop { released arc.Atomic[int]; mut: held []arc.Arc[Resource] }
fn (mut value TestResource) drop() { value.released.add(1); for value.held.len > 0 { mut owner := value.held.pop(); owner.drop() }; unsafe { value.held.free() } }
fn test_upload_timeout_prefers_copy_failure_and_cleans_every_owner() {
 releases := arc.new_atomic(0)
 host := Host(TestHost{ released: releases.clone(), selection: UploadSelection{ first: .copied, copy_error: 'broken pipe' }, timed: TimedOutput{ timed_out: true } })
 cli := 'docker'
 dest := '/server.gz'
 if _ := upload_file_as_remote_user(&cli, &DockerConnectionOptions{}, &NativePath{ bytes: '/source'.bytes() }, &dest, 600, &host) { assert false }
 else { assert err.msg() == 'failed to upload /source -> /server.gz: broken pipe' }
 assert releases.load() == 4
}
fn test_upload_exit_failure_wins_over_copy_error_and_waits_for_copy() {
 releases := arc.new_atomic(0)
 copied := arc.new_atomic(0)
 host := Host(TestHost{ released: releases.clone(), copied: copied.clone(), selection: UploadSelection{ first: .exited, output: ProcessOutput{ success: false, status: 'exit status: 1', stderr: ' failure\n' } }, copy_failure: 'broken pipe' })
 cli := 'docker'
 dest := '/server.gz'
 if _ := upload_file_as_remote_user(&cli, &DockerConnectionOptions{}, &NativePath{ bytes: '/source'.bytes() }, &dest, 600, &host) { assert false }
 else { assert err.msg().ends_with('docker exec (exit status: 1): failure') }
 assert copied.load() == 1
 assert releases.load() == 4
}
fn test_relative_path_clone_shares_immutable_owner() {
 path := relative_path('server'.to_owned())
 connection := DockerExecConnection{ remote_binary_relpath: path.clone() }
 other := connection.clone()
 assert path.strong_count() == 3
 assert other.remote_binary_path() or { panic(err) } == '/server'
}
