module javascriptdap

import json2

fn release_fixture(_ &string, prerelease bool, archive bool) !Release {
	assert prerelease && !archive
	return Release{ tag_name: 'v1', assets: [ReleaseAsset{ name: 'other', browser_download_url: 'ignore' }, ReleaseAsset{ name: 'js-debug-dap-v1.tar.gz', browser_download_url: 'https://example.test/adapter' }] }
}
fn release_missing(_ &string, _ bool, _ bool) !Release { return Release{tag_name: 'v1'} }
fn directory_fixture() !string { return '/adapters' }
fn entries_fixture(directory &string) ![]string { assert *directory == '/adapters/JavaScript'; return ['unrelated', 'JavaScript_v1'] }
fn node_fixture() !string { return '/usr/bin/node' }
fn tcp_fixture(config &TcpConnection) !TcpConnection { return TcpConnection{ host: config.host.clone(), port: 1234, timeout: 8000 } }
fn installed_fixture(directory &string, package &string) !InstalledVersion { assert directory.ends_with('/JavaScript_v1/js-debug'); assert *package == dwarf_package_name; return InstalledVersion{version: dwarf_package_version} }
fn missing_installed(_ &string, _ &string) !InstalledVersion { return InstalledVersion{} }
fn install_fixture(directory &string, packages &[]Package) ! { assert directory.ends_with('/js-debug'); assert packages.len == 1; assert packages[0].name == dwarf_package_name; assert packages[0].version == '0.0.2' }
fn download_failure(_ &string, _ &AdapterVersion) ! { return error('download failed') }

fn test_version_selection_installation_and_once_check() {
	adapter := new_adapter()
	delegate := shared_delegate(Delegate{ worktree_root: '/root', latest_release: release_fixture, debug_adapters_dir: directory_fixture, read_dir: entries_fixture, npm_installed_version: installed_fixture })
	version := adapter.fetch_latest_adapter_version(&delegate) or { panic(err) }
	assert version.tag_name == 'v1' && version.url == 'https://example.test/adapter'
	assert adapter.installed_version_directory(&delegate) or { panic(err) } == '/adapters/JavaScript/JavaScript_v1'
	adapter.install_dwarf_debugging(&delegate) or { panic(err) }
	missing := shared_delegate(Delegate{ latest_release: release_missing })
	adapter.fetch_latest_adapter_version(&missing) or { assert err.msg().contains('no asset found'); return }
	assert false
}

fn test_install_and_download_failure_sets_once_before_io() {
	adapter := new_adapter()
	delegate := shared_delegate(Delegate{ worktree_root: '/root', latest_release: release_fixture, download_adapter: download_failure, debug_adapters_dir: directory_fixture, read_dir: entries_fixture, npm_installed_version: missing_installed, npm_install_packages: install_fixture, configure_tcp: tcp_fixture, node_binary: node_fixture })
	adapter.install_dwarf_debugging(&delegate) or { panic(err) }
	task := DebugTaskDefinition{ config: JsonValue{encoded: '{"request":"launch"}'} }
	adapter.get_binary(&delegate, &task, Overrides{path: '/custom.js'}) or { assert err.msg() == 'download failed' }
	assert adapter.checked.load()
	binary := adapter.get_binary(&delegate, &task, Overrides{path: '/custom.js'}) or { panic(err) }
	assert binary.arguments == ['/custom.js', '1234', '127.0.0.1']
}

fn test_configuration_normalization_preserves_user_overrides_and_merges_environment() {
	adapter := new_adapter()
	delegate := shared_delegate(Delegate{worktree_root: '/workspace', headless: true, configure_tcp: tcp_fixture, node_binary: node_fixture})
	task := DebugTaskDefinition{ config: JsonValue{ encoded: '{"request":"launch","type":"node-terminal","command":"node --title \'hello world\'","env":{"A":"config","B":"b"},"sourceMaps":false,"unknown":{"x":[1,null]}}' } }
	binary := adapter.get_installed_binary(&delegate, &task, Overrides{ path: '/debug.js', args: ['custom'], env: {'A':'user', 'C':'c'} }) or { panic(err) }
	assert binary.arguments == ['/debug.js', 'custom']
	assert binary.envs['A'] == 'config' && binary.envs['C'] == 'c' && binary.envs['B'] == 'b'
	fields := object(&binary.request_args.configuration) or { panic('object') }
	assert string_field(&fields, 'type') or { '' } == 'pwa-node'
	assert string_field(&fields, 'runtimeExecutable') or { '' } == 'node'
	assert fields['runtimeArgs'] == '["--title","hello world"]'
	assert fields['sourceMaps'] == 'false' && fields['pauseForSourceMap'] == 'true'
	assert fields['browserLaunchLocation'] == '"ui"'
	assert fields['unknown'] == '{"x":[1,null]}'
	assert fields['cwd'] == '"/workspace"'
	assert binary.request_args.request == .launch
}

fn test_package_manager_promotion_invalid_env_and_existing_values() {
	adapter := new_adapter()
	delegate := shared_delegate(Delegate{worktree_root: '/workspace', configure_tcp: tcp_fixture, node_binary: node_fixture})
	for program in ['npm', 'pnpm', 'yarn', 'bun'] {
		task := DebugTaskDefinition{config: JsonValue{encoded: '{"request":"attach","program":"${program}","args":["run","dev"],"env":{"BAD":123},"cwd":null,"console":"internalConsole"}'}}
		binary := adapter.get_installed_binary(&delegate, &task, Overrides{path:'/debug.js', env:{'KEEP':'yes'}}) or { panic(err) }
		fields := object(&binary.request_args.configuration) or { panic('object') }
		assert 'program' !in fields && 'args' !in fields
		assert string_field(&fields, 'runtimeExecutable') or { '' } == program
		assert fields['runtimeArgs'] == '["run","dev"]'
		assert fields['cwd'] == 'null' && fields['console'] == '"internalConsole"'
		assert binary.envs.len == 1 && binary.envs['KEEP'] == 'yes'
	}
	for source, expected in {'node':'pwa-node','pwa-node':'pwa-node','node-terminal':'pwa-node','chrome':'pwa-chrome','pwa-chrome':'pwa-chrome','edge':'pwa-msedge','msedge':'pwa-msedge','pwa-edge':'pwa-msedge','pwa-msedge':'pwa-msedge','custom':'custom'} {
		mut value := JsonValue{encoded: quote(&source)}
		normalize_task_type(mut value)
		assert value.encoded == quote(&expected)
	}
	mut number := JsonValue{encoded:'42'}
	normalize_task_type(mut number)
	assert number.encoded == '42'
}

fn test_zed_launch_attach_child_labels_and_schema() {
	adapter := new_adapter()
	scenario := adapter.config_from_zed_format(ZedDebugConfig{adapter:'JavaScript',label:'web',request:Launch{program:'http://localhost',args:['--one'],env:{'A':'1'},cwd:'/tmp'},stop_on_entry:true}) or { panic(err) }
	fields := object(&scenario.config) or { panic('object') }
	assert 'program' !in fields && fields['url'] == '"http://localhost"'
	assert fields['stopOnEntry'] == 'true' && fields['cwd'] == '"/tmp"'
	secure := adapter.config_from_zed_format(ZedDebugConfig{request:Launch{program:'https://example.test'}}) or { panic(err) }
	secure_fields := object(&secure.config) or { panic('object') }
	assert 'program' in secure_fields && 'url' !in secure_fields
	attached := adapter.config_from_zed_format(ZedDebugConfig{request:Attach{process_id:42}}) or { panic(err) }
	attached_fields := object(&attached.config) or { panic('object') }
	assert attached_fields['processId'] == '42' && attached_fields['request'] == '"attach"'
	args := StartDebuggingRequestArguments{configuration:JsonValue{encoded:'{"name":"child"}'}}
	assert adapter.label_for_child_session(&args) or { '' } == 'child'
	empty := StartDebuggingRequestArguments{configuration:JsonValue{encoded:'{"name":""}'}}
	assert adapter.label_for_child_session(&empty) == none
	assert adapter.compact_child_session() && adapter.prefer_thread_name()
	schema := adapter.dap_schema()
	_ := json2.decode[json2.Any](schema.encoded.clone()) or { panic(err) }
	assert schema.encoded.contains('sourceMapRenames') && schema.encoded.contains('resolveSourceMapLocations')
}

fn test_shell_quoting_and_bad_input() {
	command := 'node "two words" \'three four\' empty="" escaped\\ space'
	assert split_posix(&command) or { []string{} } == ['node','two words','three four','empty=','escaped space']
	bad := 'node "unterminated'
	assert split_posix(&bad) == none
}
