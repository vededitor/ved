// vtest vflags: -ownership
module cargolocator

struct FixtureHost {
mut:
	requests []BuildProcess
	killed []u64
	warnings []string
	listing_paths []string
	output string
}

fn (mut host FixtureHost) spawn_build(request BuildProcess) !u64 { host.requests << request; return 1 }
fn (mut host FixtureHost) spawn_test_listing(path &string) !u64 {
	host.listing_paths << path.clone()
	return u64(host.listing_paths.len + 1)
}
fn (mut host FixtureHost) read_stdout(child u64, timeout_ms ?u64) !string {
	if child == 1 { assert timeout_ms == none; return host.output.clone() }
	assert timeout_ms? == 3000
	if child == 2 { return error('timed out') }
	return 'my::test: test\n'.to_owned()
}
fn (mut host FixtureHost) wait_success(child u64) !bool { assert child == 1; return true }
fn (mut host FixtureHost) kill(child u64) ! { host.killed << child }
fn (mut host FixtureHost) warn(message string) { host.warnings << message }

fn test_scenario_and_test_argument_rules() {
	locator := CargoLocator{}
	base := TaskTemplate{command: 'cargo', args: ['test', '--', 'name', '--no-run'], metadata: {'keep': 'yes'}}
	label := 'test task'
	adapter := 'CodeLLDB'
	scenario := locator.create_scenario(&base, &label, &adapter)?
	assert scenario.build.args == ['test', '--no-run', '--', 'name', '--no-run']
	assert base.args == ['test', '--', 'name', '--no-run']
	assert scenario.build.metadata['keep'] == 'yes'
	assert scenario.config == '{"sourceLanguages":["rust"]}'
	bare := 'name'
	qualified := 'module::name'
	assert build_test_binary_args(&bare, true, true) == ['name', '--nocapture', '--include-ignored']
	assert build_test_binary_args(&qualified, true, true) == ['module::name', '--nocapture', '--include-ignored', '--exact']
	assert build_test_binary_args(&qualified, true, false) == ['module::name', '--nocapture']
}

fn test_run_filters_artifacts_and_substitutes_only_for_lookup() {
	mut host := FixtureHost{output: 'not json\n{"profile":{"test":false},"executable":"app"}\n{"profile":{"test":true},"executable":"one"}\n{"profile":{"test":true},"executable":"two"}\n{"profile":{"test":true},"executable":42}'}
	locator := CargoLocator{}
	request := locator.run(SpawnInTerminal{args: ['test', '--', '$TEST', '--include-ignored'], cwd: '/work', shell: 'bash', env: {'TEST': 'my::test'}}, false, mut host)!
	assert request.program == 'two'
	assert request.args == ['$TEST', '--nocapture', '--include-ignored']
	assert host.requests[0].args == ['test', '--message-format=json']
	assert host.requests[0].env['TEST'] == 'my::test'
	assert host.killed == [u64(2)]
	assert host.warnings.len == 1
	assert host.warnings[0] == 'Failed to list tests for one: timed out'
	assert host.listing_paths == ['one', 'two']
}
