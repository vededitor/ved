// vtest vflags: -ownership
module bashlanguage
import sync.arc

struct FakeHost {
mut:
	exists bool = true
	install bool
	fail_binary bool
	fail_install bool
	user_path ?string = '/usr/bin/bash-language-server'
	settings ?SettingsValue
	installed int
	logs []string
}
fn (_ &FakeHost) shell_env() map[string]string { return {'PATH':'/bin'} }
fn (h &FakeHost) which(_ &string) ?string { if path := h.user_path { return path.clone() }; return none }
fn (h &FakeHost) path_exists(_ &string) bool { return h.exists }
fn (h &FakeHost) binary_path(_ &NodeRuntime) !string { if h.fail_binary { return error('node unavailable') }; return '/usr/bin/node' }
fn (h &FakeHost) should_install_npm_package(_ &NodeRuntime, package &string, path &string, _ &string, version &Version) bool { assert *package == package_name; assert path.ends_with('/out/cli.js'); assert version.major == 5; return h.install }
fn (_ &FakeHost) npm_package_latest_version(_ &NodeRuntime, _ &string) !Version { return Version{major:5,minor:6,patch:0} }
fn (mut h FakeHost) npm_install_latest_packages(_ &NodeRuntime, _ &string, packages &[]string) ! { assert packages.len == 1; assert (*packages)[0] == package_name; if h.fail_install { return error('install failed') }; h.installed++ }
fn (h &FakeHost) language_server_settings(_ &string) ?SettingsValue { if s := h.settings { return s.clone() }; return none }
fn (mut h FakeHost) log_error(message &string) { h.logs << message.clone() }

fn test_task_templates_and_cached_detection() {
	tasks := bash_task_context()
	assert tasks.len == 2
	assert tasks[0].command == '\$ZED_SELECTED_TEXT'
	assert tasks[1].label == "run '\$ZED_FILE'"
	assert tasks[1].tags == ['bash-script']
	adapter := new(arc.new(NodeRuntime{id:1}))
	mut host := FakeHost{}
	binary := adapter.cached_server_binary('/cache', mut host) or { panic('cache') }
	assert binary.path == '/usr/bin/node'
	assert binary.arguments == ['/cache/node_modules/bash-language-server/out/cli.js','start']
	assert binary.env['PATH'] == '/bin'
	host.exists = false
	assert adapter.cached_server_binary('/cache', mut host) == none
	assert host.logs.len == 1
	host.exists = true
	host.fail_binary = true
	assert adapter.cached_server_binary('/cache', mut host) == none
	assert host.logs.len == 2
}

fn test_version_install_and_settings() {
	adapter := new(arc.new(NodeRuntime{id:2}))
	mut host := FakeHost{}
	installed := adapter.check_if_user_installed(mut host) or { panic('user') }
	assert installed.arguments == ['start']
	version := adapter.fetch_latest_server_version(mut host) or { panic(err) }
	container := '/cache'.to_owned()
	check := adapter.check_if_version_installed(&version, &container)
	assert check.run(mut host) != none
	host.install = true
	pending := adapter.check_if_version_installed(&version, &container)
	assert pending.run(mut host) == none
	job := adapter.fetch_server_binary(version.clone(), container.clone())
	binary := job.run(mut host) or { panic(err) }
	assert host.installed == 1
	assert binary.path == '/usr/bin/node'
	default_settings := adapter.workspace_configuration(mut host) or { panic(err) }
	assert default_settings.json == 'null'
	host.settings = SettingsValue{json:'{"bashIde":{"globPattern":"**/*.sh"}}'}
	configured := adapter.workspace_configuration(mut host) or { panic(err) }
	assert configured.json.contains('globPattern')
	host.fail_install = true
	failed := adapter.fetch_server_binary(version.clone(), container.clone())
	if _ := failed.run(mut host) { assert false } else { assert err.msg() == 'install failed' }
}
