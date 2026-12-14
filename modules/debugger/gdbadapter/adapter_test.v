module gdbadapter

import json2

struct TestDelegate {
mut:
	installed bool
	found ?string
	searches int
}
fn (mut delegate TestDelegate) path_exists(path &string) bool { return delegate.installed && *path == '/custom/gdb' }
fn (mut delegate TestDelegate) which(program &string) ?string { delegate.searches++; assert *program == 'gdb'; return delegate.found }
fn (mut delegate TestDelegate) worktree_root_path() string { return '/work'.to_owned() }
fn (mut delegate TestDelegate) shell_env() map[string]string { return {'BASE': 'shell', 'SAME': 'shell'} }
fn (mut delegate TestDelegate) request_kind(config &json2.Any) !string { return string_member(config, 'request') or { return error('missing request') } }
fn parse(value string) json2.Any { return json2.decode[json2.Any](value) or { panic(err) } }

fn test_binary_precedence_filtering_environment_and_cwd() {
	adapter := GdbDebugAdapter{}
	mut host := TestDelegate{}
	config := DebugTaskDefinition{config: parse('{"request":"launch","gdb_path":"/config/gdb","gdb_args":["--quiet",9," -i=dap "],"env":{"SAME":"config","IGNORED":42},"cwd":"/chosen"}')}
	result := adapter.get_binary(mut host, &config, '/custom/gdb', ['--user'], {'SAME': 'user', 'USER': 'yes'}) or { panic(err) }
	assert result.command? == '/config/gdb'
	assert host.searches == 0
	assert result.arguments == ['--quiet', ' -i=dap ']
	assert result.envs['BASE'] == 'shell'
	assert result.envs['USER'] == 'yes'
	assert result.envs['SAME'] == 'config'
	assert 'IGNORED' !in result.envs
	assert string_member(&result.request_args.configuration, 'cwd')? == '/chosen'
	assert result.cwd? == '/work'
}

fn test_binary_fallback_and_error() {
	adapter := GdbDebugAdapter{}
	config := DebugTaskDefinition{config: parse('{"request":"launch"}')}
	mut host := TestDelegate{installed: true}
	result := adapter.get_binary(mut host, &config, '/custom/gdb', []string{}, none) or { panic(err) }
	assert result.command? == '/custom/gdb'
	assert host.searches == 1
	assert result.arguments == ['-i=dap']
	assert string_member(&result.request_args.configuration, 'cwd')? == '/work'
	mut missing := TestDelegate{}
	if _ := adapter.get_binary(mut missing, &config, none, none, none) { assert false }
	else { assert err.msg() == "Could not find gdb path or it's not installed" }
}

fn test_scenario_fields_and_exact_schema() {
	adapter := GdbDebugAdapter{}
	result := adapter.config_from_zed_format(ZedDebugConfig{adapter: 'GDB', label: 'run', kind: .launch,
		stop_on_entry: false, launch: LaunchConfig{program: 'app', args: ['a'], env: {'X': '1'}, cwd: '/cwd'}}) or { panic(err) }
	assert string_member(&result.config, 'program')? == 'app'
	assert member(&result.config, 'stopAtBeginningOfMainSubprogram')?.bool() == false
	assert result.build == none && result.tcp_connection == none
	attached := adapter.config_from_zed_format(ZedDebugConfig{kind: .attach, process_id: 22}) or { panic(err) }
	assert member(&attached.config, 'pid')?.int() == 22
	schema := adapter.dap_schema()
	assert member(&schema, 'oneOf')?.as_array().len == 2
	assert ensure_dap_interface(['--quiet']) == ['-i=dap', '--quiet']
}
