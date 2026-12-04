module noderuntime

import sync.arc
import time

struct TestHost {
mut:
	platform_value Platform = Platform{os: 'linux', arch: 'x86_64'}
	env map[string]string
	options ?NodeBinaryOptions
	wait_options bool
	options_error string
	which_paths map[string]string
	files map[string]string
	present map[string]bool
	commands []NpmCommand
	events []string
	created []string
	removed []string
	written []string
	download_urls []string
	extracted []ArchiveType
	spawn_failures int
	exit_success bool = true
	node_version string = 'v24.22.1\n'
	stdout_text string
	download_error string
	create_error string
}
fn (mut host TestHost) platform() !Platform { return host.platform_value.clone() }
fn (mut host TestHost) log_event(level LogLevel, message string) { host.events << 'log:${level}:${message}' }
fn (mut _ TestHost) data_directory() !string { return '/data' }
fn (mut host TestHost) environment(name &string) !OptionalString { return OptionalString{value: if value := host.env[*name] { value.clone() } else { none }} }
fn (mut host TestHost) options_current(_ &OptionsReceiver) !OptionsValue { if host.wait_options { return OptionsValue{} }; return host.current_options() }
fn (mut host TestHost) options_changed(_ &OptionsReceiver) ! { host.events << 'options_changed'; if host.options_error != '' { return error(host.options_error) }; host.wait_options = false }
fn (mut host TestHost) wait_shell_environment(_ &ShellEnvSignal) ! { host.events << 'shell_loaded' }
fn (mut host TestHost) which_in(path &string, search ?&string, directory &string) !string {
	host.events << 'which:${*path}:${*directory}:${if value := search { value.clone() } else { "none" }}'
	if value := host.which_paths[*path] { return value.clone() }
	if *path in host.present { return path.clone() }
	return error('not found: ${*path}')
}
fn (mut host TestHost) which(path &string) !string { host.events << 'path_lookup:${*path}'; return host.which_paths[*path] or { error('not found: ${*path}') } }
fn (mut _ TestHost) absolute(path &string) !string { return if path.starts_with('/') { path.clone() } else { '/cwd/' + path.trim_string_left('./') } }
fn (mut host TestHost) metadata(path &string) ! { if *path !in host.present && *path !in host.files { return FileError{kind: .not_found, detail: 'missing ${*path}'} } }
fn (mut host TestHost) create_directory(path &string, _ bool) ! { host.created << path.clone(); if host.create_error != '' { return error(host.create_error) } }
fn (mut host TestHost) remove_directory_all(path &string) ! { host.removed << path.clone() }
fn (mut host TestHost) write_file(path &string, contents []u8) ! { host.written << path.clone(); host.files[*path] = contents.bytestr() }
fn (mut host TestHost) read_file(path &string) !string { return host.files[*path] or { return FileError{kind: .not_found, detail: 'missing ${*path}'} } }
fn (mut host TestHost) execute(command NpmCommand) !CommandOutput {
	host.commands << command.clone()
	if host.spawn_failures > 0 { host.spawn_failures--; return error('spawn failed') }
	return CommandOutput{success: host.exit_success, status: if host.exit_success { '0' } else { '1' }, stdout: if command.args == ['--version'] { host.node_version.bytes() } else { host.stdout_text.bytes() }, stderr: 'diagnostic'.bytes()}
}
fn (mut _ TestHost) proxy(_ &HttpClient) !OptionalProxy { return OptionalProxy{} }
fn (mut _ TestHost) proxy_with_ipv4(proxy &ProxyUrl, address &string) !string { return proxy.serialized.replace(proxy.host, *address) }
fn (mut host TestHost) get_download(_ &HttpClient, url &string, follow bool) !Download {
	assert follow
	host.download_urls << url.clone()
	if host.download_error != '' { return error(host.download_error) }
	return Download{body: arc.new(NativeResource{})}
}
fn (mut host TestHost) unpack_archive(_ Download, archive ArchiveType, _ &string) ! { host.extracted << archive }
fn (mut _ TestHost) parse_rfc3339(text &string) !Timestamp { parsed := time.parse_rfc3339(*text)!; return Timestamp{seconds: parsed.unix(), nanos: u32(parsed.nanosecond)} }

fn v(text string) Version { return parse_version(&text) or { panic(err) } }
fn test_versions_and_node_discovery_failures() {
	alpha_ten := v('1.0.0-alpha.10')
	build_padded := v('1.0.0+demo.090')
	stable := v('1.0.0')
	assert v('1.0.0-alpha.9').compare(&alpha_ten) < 0
	assert v('1.0.0+demo.90').compare(&build_padded) < 0
	assert v('1.0.0-alpha').compare(&stable) < 0
	bad := '1.01.0'
	_ := parse_version(&bad) or { assert err.msg().contains('numeric'); Version{} }
	installed := v('2.0.0')
	latest := v('1.0.0')
	assert !should_install_npm_package_version(&installed, VersionStrategy{kind: .latest, version: &latest})
	assert should_install_npm_package_version(&installed, VersionStrategy{kind: .pin, version: &latest})
	mut host := TestHost{which_paths: {'node': 'bin/node'}}
	selected := discover_system_node(none, '/search', mut host) or { panic(err) }
	assert *selected.path() == '/cwd/bin/node'
	assert selected.version().major == 24
	assert host.commands[0].kill_on_drop
	assert host.commands[0].env['PATH'] == '/search'
	host.node_version = 'v21.9.0'
	_ := discover_system_node(none, none, mut host) or { assert err is NodeDiscoveryError; assert err.msg().contains('too old'); return }
	assert false
}

fn major_two(_ &NativeResource, version &Version) bool { return version.major == 2 }
fn test_npm_json_versions_cutoff_and_requirement() {
	mut host := TestHost{}
	data := '[{"dist-tags":{"latest":"3.0.0"},"versions":["1.0.0","2.0.0","2.1.0-beta.1","2.1.0","3.0.0"],"time":{"unpublished":null,"other":{},"1.0.0":"2025-01-01T00:00:00Z","2.0.0":"2025-02-01T00:00:00Z","2.1.0-beta.1":"2025-02-02T00:00:00Z","2.1.0":"2025-03-01T00:00:00Z","3.0.0":"2025-04-01T00:00:00Z"}}]'.bytes()
	info := deserialize_npm_info_from_response(&data) or { panic(err) }
	assert info.time.len == 5
	name := 'package'
	cutoff := '2025-02-15T00:00:00Z'
	assert select_npm_package_version(&name, info.clone(), &cutoff, none, mut host) or { panic(err) } == v('2.0.0')
	requirement := VersionRequirement{native: arc.new(NativeResource{}), matches: major_two}
	assert select_npm_package_version(&name, info.clone(), &cutoff, &requirement, mut host) or { panic(err) } == v('2.1.0-beta.1')
	assert select_npm_package_version(&name, info.clone(), none, &requirement, mut host) or { panic(err) } == v('2.1.0')
	assert select_npm_package_version(&name, info.clone(), none, none, mut host) or { panic(err) } == v('3.0.0')
}

fn test_command_prefix_proxy_environment_and_isolated_directory() {
	mut host := TestHost{env: {'PATH': '/usr/bin', 'NODE_EXTRA_CA_CERTS': '/cert.pem'}, which_paths: {'npm': 'tools/npm'}}
	instance := RuntimeInstance{kind: .system, node: '/node/bin/node', npm: 'npm', scratch_dir: '/data/node', platform: Platform{os: 'linux'}}
	command_name := 'info'; args := ['typescript', '--json']
	proxy := ProxyUrl{serialized: 'http://localhost:10809/', host: 'localhost', host_is_domain: true}
	command := instance.npm_command(none, &proxy, &command_name, &args, mut host) or { panic(err) }
	assert command.path == '/cwd/tools/npm'
	assert command.current_dir == '/data/node/npm-work'
	assert command.args == ['--prefix', '/data/node/npm-work', 'info', '--cache=/data/node/cache', '--proxy', 'http://127.0.0.1:10809/', 'typescript', '--json']
	assert command.env['PATH'] == '/node/bin:/usr/bin'
	assert command.env['NODE_EXTRA_CA_CERTS'] == '/cert.pem'
	assert host.created == ['/data/node/npm-work']
	assert host.events[0].starts_with('which:npm:.:/node/bin:/usr/bin')
}

fn test_package_json_version_and_executable_resolution() {
	mut host := TestHost{files: {'/modules/@scope/pkg/package.json': '{"version":"1.2.3","bin":{"another":"other.js","pkg":"bin/cli.js"}}'}}
	root := '/modules'; name := '@scope/pkg'
	version := read_package_installed_version(root.clone(), &name, mut host) or { panic(err) }
	assert version.value or { panic('missing version') } == v('1.2.3')
	assert read_package_executable(root.clone(), &name, mut host) or { panic(err) } == '/modules/@scope/pkg/bin/cli.js'
	host.files['/modules/@scope/pkg/package.json'] = '{"bin":{"different":"only.js"}}'
	assert read_package_executable(root.clone(), &name, mut host) or { panic(err) } == '/modules/@scope/pkg/only.js'
	missing := 'missing'
	assert (read_package_installed_version(root, &missing, mut host) or { panic(err) }).value == none
}

fn test_managed_install_revalidates_and_initializes_existing_installations() {
	mut host := TestHost{}
	client := arc.new(HttpClient{})
	instance := install_managed_runtime(&client, mut host) or { panic(err) }
	assert instance.installation_path == '/data/node/node-v24.22.1-linux-x64'
	assert host.download_urls == ['https://nodejs.org/dist/v24.22.1/node-v24.22.1-linux-x64.tar.gz']
	assert host.extracted == [ArchiveType.tar_gz]
	assert host.written.len == 2
	host.present['/data/node/node-v24.22.1-linux-x64/bin/node'] = true
	_ := install_managed_runtime(&client, mut host) or { panic(err) }
	assert host.download_urls.len == 1
	assert host.written.len == 4
	assert host.commands[0].args.contains('--userconfig')
	assert host.commands[0].env[node_ca_certs_env_var] == ''
}

fn test_managed_retries_launch_failure_but_not_unsuccessful_exit() {
	mut host := TestHost{present: {'/managed/bin/node': true, '/managed/bin/npm': true}, spawn_failures: 1}
	instance := RuntimeInstance{kind: .managed, installation_path: '/managed', platform: Platform{os: 'linux'}}
	name := 'install'; args := []string{}
	_ := instance.run_npm_subcommand(none, none, &name, &args, mut host) or { panic(err) }
	assert host.commands.len == 2
	host.exit_success = false
	_ := instance.run_npm_subcommand(none, none, &name, &args, mut host) or {
		assert host.commands.len == 3
		assert err.msg().contains('failed to execute npm install')
		return
	}
	assert false
}

fn test_runtime_option_waiting_cache_and_retry_policy() {
	mut host := TestHost{options: NodeBinaryOptions{allow_binary_download: true}, wait_options: true, download_error: 'network offline'}
	runtime := new_node_runtime(arc.new(HttpClient{}), none, OptionsReceiver{})
	first := runtime.instance(mut host)
	assert first.kind == .unavailable && first.unavailable_error().contains('restart Zed to retry')
	assert host.events.filter(!it.starts_with('log:')) == ['options_changed']
	_ := runtime.instance(mut host)
	assert host.download_urls.len == 1
	host.options = NodeBinaryOptions{use_paths: NodePaths{node: '/missing', npm: 'npm'}}
	_ := runtime.instance(mut host)
	_ := runtime.instance(mut host)
	assert host.events.filter(it.starts_with('which:/missing')).len == 2
	host.options = NodeBinaryOptions{allow_binary_download: true}
	_ := runtime.instance(mut host)
	assert host.download_urls.len == 2
}

fn test_runtime_clones_release_the_owned_state_and_http_lease() {
	mut client := arc.new(HttpClient{})
	assert client.strong_count() == 1
	runtime := new_node_runtime(client.clone(), none, OptionsReceiver{fixed: true, initial: NodeBinaryOptions{}})
	assert client.strong_count() == 2
	second := runtime.clone()
	drop_owned(runtime)
	assert client.strong_count() == 2
	mut host := MissingHost{}
	assert second.instance(mut host).kind == .unavailable
	drop_owned(second)
	assert client.strong_count() == 1
	client.drop()
}

fn (host &TestHost) current_options() OptionsValue { return OptionsValue{value: if value := host.options { value.clone() } else { none }} }

fn test_lossy_utf8_uses_rust_maximal_invalid_prefixes() {
	truncated := [u8(0xe2), 0x82]
	overlong := [u8(0xf0), 0x80, 0x80, 0x80]
	interrupted := [u8(0xe2), 0x82, `a`]
	valid := 'β🙂'.bytes()
	assert lossy_utf8(&truncated) == '�'
	assert lossy_utf8(&overlong) == '����'
	assert lossy_utf8(&interrupted) == '�a'
	assert lossy_utf8(&valid) == 'β🙂'
}
