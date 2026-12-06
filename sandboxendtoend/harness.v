// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxendtoend

pub fn non_linux_entrypoint() {}

/// One scenario: fixtures, policy, action, expectation.
pub struct Scenario {
pub:
	name string
	/// This scenario's own directory: its cwd, and the root its fixtures
	/// and policy are expressed from.
	home string
	fixtures []Fixture
	policy Policy
	action Action
	expected Expected
	handler PromptHandler
pub mut:
	/// The action must take at least this long: it was held on a prompt
	/// rather than failing straight away.
	blocked_for_ms ?i64
	/// How many prompts the scenario's handler must have answered.
	expected_prompts ?u64
	/// A denial the harness must see reported through `Sandbox::on_denial`.
	reported []RequestedAccess
	/// What must hold on the host afterwards.
	host_checks []HostCheck
}

/// Builds the scenario table: each scenario gets its own numbered
/// directory under `root`, so scenarios are independent.
pub struct Table {
	root string
pub mut:
	scenarios []Scenario
}

pub fn new_table(root string) Table { return Table{ root: root } }

/// Add a scenario: fixtures, policy, action, expectation. The policy
/// is built from the handler its `Ask` rules must use, and the
/// scenario's home (its fixtures and relative paths live there).
pub fn (mut table Table) push(name string, fixtures []Fixture, ask Ask, action Action,
	expected Expected, kind PolicyKind, world &World) {
	home := '${table.root}/scenarios/${table.scenarios.len:03}'
	actual_ask := if ask.answer.kind == .remember {
		Ask{ delay_ms: ask.delay_ms, answer: Answer{
			kind: .remember
			pattern: '${home}/ask/${ask.answer.pattern}'
		} }
	} else { ask.clone() }
	handler := ask_handler(actual_ask)
	policy := policy_for(kind, &home, world)
	table.scenarios << Scenario{
		name: name
		home: home
		fixtures: fixtures
		policy: policy
		action: action
		expected: expected
		handler: handler
	}
}

/// The action must be held on its prompt for at least `at_least`.
pub fn (mut table Table) blocked_for(at_least i64) {
	assert table.scenarios.len > 0
	table.scenarios[table.scenarios.len - 1].blocked_for_ms = at_least
}
pub fn (mut table Table) prompts(count u64) {
	assert table.scenarios.len > 0
	table.scenarios[table.scenarios.len - 1].expected_prompts = count
}
pub fn (mut table Table) reported(request RequestedAccess) {
	assert table.scenarios.len > 0
	index := table.scenarios.len - 1
	// Denials carry absolute paths; the table writes relative ones.
	actual := if !request.network && !request.path.starts_with('/') {
		RequestedAccess{ permission: request.permission, path: '${table.scenarios[index].home}/${request.path}' }
	} else { request }
	table.scenarios[index].reported = [actual]
}
pub fn (mut table Table) after(checks []HostCheck) {
	assert table.scenarios.len > 0
	table.scenarios[table.scenarios.len - 1].host_checks = checks
}

// Typed sibling/native boundary: adapters create fresh isolated fixture homes,
// and may not silently succeed when the real backend is unavailable.
pub interface Host {
	make_home(home &string) !
	install_fixture(home &string, fixture &Fixture) !
	create_sandbox(policy Policy, handler PromptHandler) !Sandbox
	now_ms() i64
	read_text(home &string, path &RelativePath) !string
	exists(home &string, path &RelativePath) bool
	is_socket(home &string, path &RelativePath) bool
	report(line string)
}

pub fn expected_description(expected &Expected) string {
	return match expected.kind {
		.allowed, .fake_address, .empty_record { 'success' }
		.denied { 'Denied' }
		.errno { 'Errno(${expected.errnos})' }
		.reset { 'Reset' }
		.nx_domain { 'NxDomain' }
	}
}

/// Run one scenario and report whether it held.
pub fn run_scenario(host &Host, scenario &Scenario, mut failures []string) !bool {
	// Fixtures, in their scenario's fresh directory.
	host.make_home(&scenario.home)!
	for fixture in &scenario.fixtures { host.install_fixture(&scenario.home, fixture)! }
	mut execution := host.create_sandbox(scenario.policy.clone(), scenario.handler.clone())!
	started := host.now_ms()
	request := action_request(&scenario.action, &scenario.expected)!
	output := execution.borrow().run(&request, &scenario.home)!
	elapsed := host.now_ms() - started
	mut notes := []string{}
	if !scenario.expected.holds(&output) {
		description := expected_description(&scenario.expected)
		notes << 'expected ${description}, got ${output.exit_code} (stderr: ${output.stderr.trim_space()})'
	}
	if at_least := scenario.blocked_for_ms {
		if elapsed < at_least { notes << 'expected the action to block for at least ${at_least}ms, it took ${elapsed}ms' }
	}
	prompts := scenario.handler.prompts()
	if expected := scenario.expected_prompts {
		if prompts != expected { notes << 'expected ${expected} prompt(s), saw ${prompts}' }
	}
	if scenario.reported.len > 0 {
		denials := execution.borrow().denials()
		for expected in &scenario.reported {
			mut found := false
			for actual in &denials { if expected.equals(actual) { found = true; break } }
			if !found { notes << 'no denial reported for ${expected.path}${expected.host}' }
		}
	}
	for check in &scenario.host_checks {
		held := match check.kind {
			.contents { host_contents_match(host, &scenario.home, check) }
			.absent { !host.exists(&scenario.home, &check.path) }
			.socket { host.is_socket(&scenario.home, &check.path) }
		}
		if !held { notes << 'host check failed: ${check.path.value}' }
	}
	execution.drop()
	passed := notes.len == 0
	host.report('${if passed { 'ok  ' } else { 'FAIL' }} ${scenario.name}')
	if !passed { failures << '${scenario.name}: ${notes.join('; ')}' }
	return passed
}

fn host_contents_match(host &Host, home &string, check &HostCheck) bool {
	text := host.read_text(home, &check.path) or { return false }
	return text == check.equals
}

// Original command environment filter, as data. Native adapters lower only
// typed Action values to a process invocation, never arbitrary script text.
pub fn command_environment(environment &map[string]string, process_id int) map[string]string {
	mut result := map[string]string{}
	for name, value in environment {
		if name in ['PATH', 'HOME', 'LD_LIBRARY_PATH', 'LD_PRELOAD', 'NIX_LD', 'NIX_LD_LIBRARY_PATH'] {
			result[name.clone()] = value.clone()
		}
	}
	result['HOST_PID'] = process_id.str()
	return result
}

pub struct HarnessResult {
pub:
	passed bool
	excluded_cases int = 9
	full_source_coverage bool
	failures []string
}

// This entry point runs only the explicitly translated table. A caller owns
// its native context and World throughout the run, and handles CLI/probe
// selection through parse_options/evaluate_probe. Omitted cases are always
// visible in the result; a successful subset never means full coverage.
pub fn run_safe_table(host &Host, scenarios &Table) !HarnessResult {
	mut failures := []string{}
	for scenario in &scenarios.scenarios { run_scenario(host, scenario, mut failures)! }
	passed := failures.len == 0
	return HarnessResult{ passed: passed, failures: failures }
}
