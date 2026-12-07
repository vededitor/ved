// vtest vflags: -ownership
module godap
import json2
import sync.arc
struct MockDelegate {
    UnavailableDelegate
    release_failed bool
    install_failed bool
    cached bool
    use_path bool
    installs arc.Atomic[int]
    downloads arc.Atomic[int]
}
fn (host &MockDelegate) debug_adapters_dir() string { return '/adapters' }
fn (host &MockDelegate) worktree_root() string { return '/work' }
fn (host &MockDelegate) latest_release(repository &string, prerelease bool, assets bool) !Release {
    assert *repository == 'zed-industries/delve-shim-dap'
    assert prerelease && !assets
    if host.release_failed { return error('offline') }
    return Release{tag_name: 'v2', assets: [ReleaseAsset{name: 'delve-shim-dap-x86_64-unknown-linux-gnu.tar.gz', browser_download_url: 'https://example.invalid/shim'}, ReleaseAsset{name: 'delve-shim-dap-x86_64-pc-windows-msvc.zip', browser_download_url: 'https://example.invalid/shim.zip'}]}
}
fn (host &MockDelegate) download(name &string, version &AdapterVersion, kind DownloadedFileType) ! { host.downloads.add(1) }
fn (host &MockDelegate) read_dir(path &string) ![]DirectoryEntry { return [DirectoryEntry{path: '/cache/old'}] }
fn (host &MockDelegate) metadata_exists(path &string) bool { return host.cached }
fn (host &MockDelegate) is_file(path &string) bool { return host.cached }
fn (host &MockDelegate) which(name &string) ?string {
    if *name == 'dlv' && host.use_path { return '/usr/bin/dlv' }
    if *name == 'go' { return '/usr/bin/go' }
    return none
}
fn (host &MockDelegate) install_go(go_path &string, args &[]string, env &map[string]string) !InstallOutput {
    host.installs.add(1)
    assert env['GO111MODULE'] == 'on'
    assert env['GOBIN'] == '/adapters/Delve'
    return InstallOutput{success: !host.install_failed, stderr: 'failure'}
}
fn (host &MockDelegate) configure_tcp(options TcpArgumentsTemplate) !TcpArguments {
    return TcpArguments{host: options.host or { '127.0.0.1' }, port: options.port or { u16(2345) }, timeout: options.timeout}
}
fn (host &MockDelegate) read_env_file(path &string) !map[string]string {
    if *path == '/work/a.env' { return {'A': 'one', 'SHARED': 'first'} }
    if *path == '/work/b.env' { return {'B': 'two', 'SHARED': 'last'} }
    return error('missing file')
}
fn mock() MockDelegate { return MockDelegate{installs: arc.new_atomic(0), downloads: arc.new_atomic(0)} }
fn configuration(text string) json2.Any { return json2.decode[json2.Any](text) or { panic(err) } }
fn test_schema_and_launch_conversion() {
    adapter := GoDebugAdapter{}
    schema := adapter.dap_schema()
    schema_text := schema.json_str()
    assert schema_text.contains('substitutePath')
    assert schema_text.contains('traceDirPath')
    assert schema_text.contains('pickGoProcess')
    scenario := adapter.config_from_zed_format(ZedDebugConfig{adapter: 'Delve', label: 'go', request: LaunchRequest{program: '.', args: ['x'], env: {'A': 'B'}}, stop_on_entry: false}) or { panic(err) }
    text := scenario.config.json_str()
    assert text.contains('"mode":"debug"')
    assert text.contains('"stopOnEntry":false')
    assert scenario.build == none && scenario.tcp_connection == none
}
fn test_environment_file_precedence_and_removal() {
    host := mock()
    mut config := {'envFile': configuration('["a.env",3,"b.env"]'), 'env': configuration('{"SHARED":"explicit","KEEP":1}')}
    mut envs := {'SHARED': 'user', 'USER': 'retained'}
    cwd := '/work'
    assert handle_envs(mut config, mut envs, &cwd, &host)
    assert 'envFile' !in config
    assert envs['SHARED'] == 'last' && envs['USER'] == 'retained'
    env := config['env'] or { panic('missing env') }
    env_text := env.json_str()
    assert env_text.contains('"SHARED":"explicit"')
    assert env_text.contains('"A":"one"')
    assert env_text.contains('"B":"two"')
}
fn test_shim_cache_and_offline_fallback() {
    host := mock()
    platform := Platform{os_name: 'linux', architecture: 'x86_64'}
    mut adapter := GoDebugAdapter{}
    first := adapter.install_shim(&host, &platform) or { panic(err) }
    second := adapter.install_shim(&host, &platform) or { panic(err) }
    assert first == second && host.downloads.load() == 1
    cached := MockDelegate{release_failed: true, cached: true, installs: arc.new_atomic(0), downloads: arc.new_atomic(0)}
    mut offline := GoDebugAdapter{}
    assert offline.install_shim(&cached, &platform) or { panic(err) } == '/cache/old/delve-shim-dap'
}
fn test_managed_delve_refresh_and_user_arguments() {
    host := mock()
    platform := Platform{os_name: 'linux', architecture: 'x86_64'}
    task := DebugTaskDefinition{config: configuration('{"request":"launch"}')}
    mut adapter := GoDebugAdapter{}
    first := adapter.get_binary(&host, &platform, &task, none, ['custom'.to_owned()], none) or { panic(err) }
    second := adapter.get_binary(&host, &platform, &task, none, none, none) or { panic(err) }
    assert first.arguments == ['/adapters/Delve/dlv', 'custom']
    assert second.arguments == ['/adapters/Delve/dlv', 'dap', '--listen', '127.0.0.1:2345']
    assert host.installs.load() == 2 && host.downloads.load() == 1
    assert second.request_args.request == .launch
}
fn test_remote_connection_and_install_failure_fallback() {
    host := MockDelegate{install_failed: true, cached: true, installs: arc.new_atomic(0), downloads: arc.new_atomic(0)}
    platform := Platform{os_name: 'windows', architecture: 'x86_64'}
    task := DebugTaskDefinition{config: configuration('{"request":"attach"}'), tcp_connection: TcpArgumentsTemplate{host: 'remote', port: u16(9000)}}
    mut adapter := GoDebugAdapter{}
    binary := adapter.get_binary(&host, &platform, &task, none, none, none) or { panic(err) }
    assert binary.command == none && binary.arguments.len == 0
    assert (binary.connection or { panic('missing connection') }).host == 'remote'
    assert host.downloads.load() == 0
    unavailable := UnavailableDelegate{}
    if _ := adapter.get_binary(&unavailable, &platform, &task, none, none, none) { assert false } else { assert err.msg().contains('Go not found') }
}
