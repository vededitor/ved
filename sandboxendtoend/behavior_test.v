// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module sandboxendtoend

#include <unistd.h>
#include <fcntl.h>
fn C.pipe(&i32) int
fn C.close(int) int
fn C.fcntl(int, int, ...int) int

__global (
	records Records
	queued_prompts []PromptJob
)
struct Records {
mut:
	created int
	released int
	payload_drops int
	cancelled int
	responded int
	allowed int
	answer_error bool
	schedule_error bool
	run_error bool
	create_error bool
	prompt_on_run bool
	clock i64
	elapsed i64 = 600
	delay i64
	output Output
	denials []RequestedAccess
	remembered []FsRule
	files map[string]string
	sockets []string
	read_error bool
	lines []string
	events []string
	policies []Policy
	background_pid int = 42
	background_alive bool
	helper_done bool = true
	helper_code int = 143
	terminated int
	killed int
	held bool = true
	open_files []OpenFile
	write_narrowed_code int = 1
	write_restored_code int
	stdin_closed bool
	restored bool
	first_line string = 'connected and responsive'
	early_cancelled bool = true
	early_output_code int
	prompt_domain bool
	joined bool
	next_port u16 = 40000
	fail_peer_at int = -1
	peer_calls int
}
fn reset_records() { assert queued_prompts.len == 0; records = Records{} }

struct MockNative implements Drop {
	fd int
	role string
	peer_port u16
	peer_path string
mut:
	payload voidptr
	handlers []PromptHandler
}
fn native_resource(role string, handlers []PromptHandler) MockNative {
	mut descriptors := [2]i32{}
	assert C.pipe(&descriptors[0]) == 0
	assert C.close(descriptors[1]) == 0
	records.created++
	return MockNative{ fd: descriptors[0], role: role, payload: unsafe { malloc(32) }, handlers: handlers }
}
fn (native &MockNative) release() {
	assert C.fcntl(native.fd, 1) >= 0, 'native descriptor released twice'
	assert C.close(native.fd) == 0
	records.released++
	records.events << 'release:${native.role}'
}
fn (native &MockNative) cancel() { records.cancelled++; records.events << 'cancel:${native.role}' }
fn (mut native MockNative) drop() {
	assert C.fcntl(native.fd, 1) < 0, 'payload dropped before native release'
	unsafe { free(native.payload) }
	native.payload = unsafe { nil }
	for native.handlers.len > 0 { mut handler := native.handlers.pop(); handler.drop() }
	native.handlers = []PromptHandler{}
	records.payload_drops++
}
fn (_ &MockNative) respond(decision Decision) ! {
	records.responded++
	if decision.allow { records.allowed++ }
	records.remembered = decision.remember.clone()
	if records.answer_error { return error('response rejected') }
}
fn (native &MockNative) run(_ &OperationRequest, _ &string) !Output {
	if records.run_error { return error('native run failed') }
	if records.prompt_on_run {
		scheduler := Scheduler(MockScheduler{})
		reply := responder(native_resource('reply', []PromptHandler{}))
		native.handlers[0].on_prompt(reply, &scheduler) or {}
		finish_queued()
	}
	records.clock += records.elapsed
	return records.output.clone()
}
fn (_ &MockNative) denials() []RequestedAccess { return records.denials.clone() }
fn (native &MockNative) port() u16 { return native.peer_port }
fn (native &MockNative) path() string { return native.peer_path.clone() }
fn (_ &MockNative) now_ms() i64 { return records.clock }
fn (_ &MockNative) sleep_ms(delay i64) { records.clock += delay }
fn (_ &MockNative) background_pid() ?int {
	if records.background_pid < 0 { return none }
	return records.background_pid
}
fn (_ &MockNative) terminate_helper() ! { records.terminated++ }
fn (_ &MockNative) helper_status() !ChildStatus { return ChildStatus{ done: records.helper_done, code: records.helper_code } }
fn (_ &MockNative) kill_helper() { records.killed++ }
fn (_ &MockNative) process_exists(_ int) bool { return records.background_alive }
fn (_ &MockNative) held_exists() bool { return records.held }
fn (_ &MockNative) narrow_policy() ![]OpenFile { records.events << 'narrow'; return records.open_files.clone() }
fn (_ &MockNative) run_write(after_restore bool) !Output {
	records.events << if after_restore { 'write-restored' } else { 'write-narrowed' }
	return Output{ exit_code: if after_restore { records.write_restored_code } else { records.write_narrowed_code } }
}
fn (_ &MockNative) close_holder_stdin() { records.stdin_closed = true; records.events << 'close-stdin' }
fn (_ &MockNative) wait_holder() ! { records.events << 'wait-holder' }
fn (_ &MockNative) restore_policy() ! { records.restored = true; records.events << 'restore' }
fn (_ &MockNative) wait_prompt(_ i64) ![]RequestedAccess { return [RequestedAccess{ network: true, domain: records.prompt_domain, host: '127.0.0.1' }] }
fn (_ &MockNative) read_line(_ i64) !string { return records.first_line.clone() }
fn (_ &MockNative) wait_helper() !Output { return Output{ exit_code: records.early_output_code } }
fn (_ &MockNative) prompt_cancelled() bool { return records.early_cancelled }
fn (_ &MockNative) answer_prompt(allow bool) ! { records.responded++; if allow { records.allowed++ } }
fn (_ &MockNative) join_reader() ! { records.joined = true }

struct MockScheduler {}
fn (_ MockScheduler) schedule(delay_ms i64, job PromptJob) ! {
	records.delay = delay_ms
	if records.schedule_error { drop_owned(job); return error('scheduler unavailable') }
	queued_prompts << job
}
fn finish_queued() { for queued_prompts.len > 0 { mut job := queued_prompts.pop(); job.finish() or {}; job.drop() } }
fn cancel_queued() { for queued_prompts.len > 0 { mut job := queued_prompts.pop(); job.drop() } }

struct MockHost {}
fn (_ MockHost) make_home(_ &string) ! {}
fn (_ MockHost) install_fixture(home &string, fixture &Fixture) ! {
	if fixture.kind == .file { records.files['${*home}/${fixture.path.value}'] = fixture.contents.clone() }
}
fn (_ MockHost) create_sandbox(policy Policy, handler PromptHandler) !Sandbox {
	if records.create_error { drop_owned(handler); drop_owned(policy); return error('create failed') }
	records.policies << policy
	return sandbox(native_resource('sandbox', [handler]))
}
fn (_ MockHost) now_ms() i64 { return records.clock }
fn (_ MockHost) read_text(home &string, path &RelativePath) !string {
	if records.read_error { return error('read failed') }
	key := '${*home}/${path.value}'
	return records.files[key] or { return error('missing file') }
}
fn (_ MockHost) exists(home &string, path &RelativePath) bool { return '${*home}/${path.value}' in records.files }
fn (_ MockHost) is_socket(home &string, path &RelativePath) bool { return '${*home}/${path.value}' in records.sockets }
fn (_ MockHost) report(line string) { records.lines << line }

struct MockPeers {}
fn (_ MockPeers) make_directory(_ &string) ! {}
fn (_ MockPeers) bind(_ PeerKind, path &string) !Peer {
	call := records.peer_calls
	records.peer_calls++
	if call == records.fail_peer_at { return error('peer bind failed') }
	mut descriptors := [2]i32{}
	assert C.pipe(&descriptors[0]) == 0
	assert C.close(descriptors[1]) == 0
	records.created++
	records.next_port++
	return peer(MockNative{ fd: descriptors[0], role: 'peer', peer_port: records.next_port,
		peer_path: path.clone(), payload: unsafe { malloc(32) } })
}
fn assert_released() {
	assert records.created == records.released, '${records.created} created, ${records.released} released'
	assert records.created == records.payload_drops, '${records.created} created, ${records.payload_drops} payload drops'
	assert queued_prompts.len == 0
}

fn test_relative_fixture_paths_and_borrows() {
	println('test_relative_fixture_paths_and_borrows')
	path := relative_path('project/naïve.txt') or { panic(err) }
	borrowed := path.text()
	assert *borrowed == 'project/naïve.txt'
	for value in ['', '/outside', '../outside', 'a/../b', 'a//b', 'a/./b', 'a\x00b'] {
		if _ := relative_path(value.clone()) { assert false, value }
	}
}

fn test_options_and_probe_failure_modes() {
	println('test_options_and_probe_failure_modes')
	list := ['--list', '--ignored', 'unrecognized']
	listed := parse_options(&list) or { panic(err) }
	assert listed.list && listed.ignored
	args := ['end_to_end', '--exact', '--nocapture', '--require-sandbox']
	options := parse_options(&args) or { panic(err) }
	assert options.require_sandbox
	failure := Output{ exit_code: 1, stderr: 'creating sandbox namespaces failed' }
	assert evaluate_probe(Options{}, &failure) or { panic(err) } == .skip
	assert evaluate_probe(Options{ expect_userns_disabled: true }, &failure) or { panic(err) } == .expected_unavailable
	if _ := evaluate_probe(options, &failure) { assert false }
	unknown := ['--unknown']
	if _ := parse_options(&unknown) { assert false }
}

fn test_table_cases_and_policy_order() {
	println('test_table_cases_and_policy_order')
	world := World{ tcp_allowed: 21, tcp_asked: 22, tcp_closed: 23, udp_allowed: 24 }
	table := table('/fixture'.to_owned(), &world) or { panic(err) }
	assert table.scenarios.len == 57
	assert table.scenarios[0].home == '/fixture/scenarios/000'
	assert table.scenarios[56].home == '/fixture/scenarios/056'
	for scenario in &table.scenarios {
		assert !scenario.name.contains('rebinding')
		assert !scenario.name.contains('host process')
		assert !scenario.name.contains('through ..')
	}
	home := '/fixture/scenarios/001'
	policy := policy_for(.protected, &home, &world)
	assert policy.rules.len == 5
	assert policy.rules[2].path == '${home}/proj/.git'
	assert policy.rules[2].write or { panic('missing write permission') } == .deny
	assert policy.rules[2].read == none
	assert policy.rules[3].write == none
	assert policy.rules[4].path == '/**/*.env'
	net := policy_for(.asked_name, &home, &world)
	assert net.net[1].access == .ask && net.net[1].ports == [u16(22)]
}

fn test_immediate_prompt_releases_real_resource_and_capture() {
	println('test_immediate_prompt_releases_real_resource_and_capture')
	reset_records()
	handler := ask_handler(Ask{ answer: Answer{ kind: .allow } })
	scheduler := Scheduler(MockScheduler{})
	handler.on_prompt(responder(native_resource('reply', []PromptHandler{})), &scheduler) or { panic(err) }
	assert handler.prompts() == 1 && records.allowed == 1
	assert records.cancelled == 0
	assert_released()
}

fn test_delayed_prompt_retains_resource_until_answer() {
	println('test_delayed_prompt_retains_resource_until_answer')
	reset_records()
	handler := ask_handler(Ask{ delay_ms: 600, answer: Answer{ kind: .deny } })
	scheduler := Scheduler(MockScheduler{})
	handler.on_prompt(responder(native_resource('reply', []PromptHandler{})), &scheduler) or { panic(err) }
	assert records.released == 0 && records.payload_drops == 0
	assert records.delay == 600 && handler.prompts() == 1
	finish_queued()
	assert records.responded == 1 && records.allowed == 0
	assert_released()
}

fn test_cancelled_prompt_releases_resource_and_capture() {
	println('test_cancelled_prompt_releases_resource_and_capture')
	reset_records()
	handler := ask_handler(Ask{ delay_ms: 600 })
	scheduler := Scheduler(MockScheduler{})
	handler.on_prompt(responder(native_resource('reply', []PromptHandler{})), &scheduler) or { panic(err) }
	cancel_queued()
	assert records.cancelled == 1 && records.responded == 0
	assert_released()
}

fn test_prompt_schedule_and_response_errors_release() {
	println('test_prompt_schedule_and_response_errors_release')
	reset_records()
	records.schedule_error = true
	scheduler := Scheduler(MockScheduler{})
	handler := ask_handler(Ask{ delay_ms: 10 })
	if _ := handler.on_prompt(responder(native_resource('reply', []PromptHandler{})), &scheduler) { assert false }
	assert_released()
	reset_records()
	records.answer_error = true
	immediate := ask_handler(Ask{})
	if _ := immediate.on_prompt(responder(native_resource('reply', []PromptHandler{})), &scheduler) { assert false }
	assert records.cancelled == 1
	assert records.events == ['cancel:reply', 'release:reply']
	assert_released()
}

fn test_panicking_prompt_fails_closed_and_drops_capture() {
	println('test_panicking_prompt_fails_closed_and_drops_capture')
	reset_records()
	handler := ask_handler(Ask{ answer: Answer{ kind: .panic_handler } })
	scheduler := Scheduler(MockScheduler{})
	if _ := handler.on_prompt(responder(native_resource('reply', []PromptHandler{})), &scheduler) { assert false }
	assert records.cancelled == 1 && records.responded == 0
	assert_released()
}

fn test_remembered_pattern_and_shared_counter() {
	println('test_remembered_pattern_and_shared_counter')
	reset_records()
	world := World{}
	mut table := new_table('/fixture'.to_owned())
	table.push('remember', []Fixture{}, Ask{ answer: Answer{ kind: .remember, pattern: 'remember*' } },
		local_action(.write, 'ask/remember-a.txt') or { panic(err) }, Expected{}, .ask_write, &world)
	clone := table.scenarios[0].handler.clone()
	scheduler := Scheduler(MockScheduler{})
	clone.on_prompt(responder(native_resource('reply', []PromptHandler{})), &scheduler) or { panic(err) }
	assert table.scenarios[0].handler.prompts() == 1
	assert records.remembered[0].path == '/fixture/scenarios/000/ask/remember*'
	assert_released()
}

fn test_sandbox_shared_owner_and_weak_expiry() {
	println('test_sandbox_shared_owner_and_weak_expiry')
	reset_records()
	mut first := sandbox(native_resource('sandbox', []PromptHandler{}))
	mut second := first.clone()
	weak := first.downgrade()
	first.drop()
	assert records.released == 0
	if mut upgraded := weak.upgrade() { upgraded.drop() } else { assert false }
	second.drop()
	assert weak.upgrade() == none
	assert_released()
}

fn test_world_owns_native_peers_and_partial_construction_unwinds() {
	println('test_world_owns_native_peers_and_partial_construction_unwinds')
	reset_records()
	factory := PeerFactory(MockPeers{})
	root := '/fixture'
	mut peers := world(&root, &factory) or { panic(err) }
	assert records.created == 9 && records.released == 0
	assert peers.tcp_closed != peers.tcp_allowed
	peers.drop()
	assert_released()
	reset_records()
	records.fail_peer_at = 3
	if _ := world(&root, &factory) { assert false }
	assert records.created == 3
	assert_released()
}

fn sample_scenario() Scenario {
	return Scenario{ name: 'ordinary fixture', home: '/fixture/scenarios/000',
		fixtures: [file('data.txt', 'expected') or { panic(err) }],
		action: local_action(.read, 'data.txt') or { panic(err) }, expected: Expected{}, handler: ask_handler(Ask{}) }
}
fn test_scenario_runs_and_releases_before_reporting() {
	println('test_scenario_runs_and_releases_before_reporting')
	reset_records()
	host := Host(MockHost{})
	mut scenario := sample_scenario()
	scenario.host_checks = [contents('data.txt', 'expected') or { panic(err) }]
	mut failures := []string{}
	assert run_scenario(&host, &scenario, mut failures) or { panic(err) }
	assert failures.len == 0 && records.lines == ['ok   ordinary fixture']
	assert_released()
}
fn test_scenario_aggregates_behavior_failures_and_releases() {
	println('test_scenario_aggregates_behavior_failures_and_releases')
	reset_records()
	records.output = Output{ exit_code: 7, stderr: ' failure \n' }
	records.elapsed = 10
	host := Host(MockHost{})
	mut scenario := sample_scenario()
	scenario.blocked_for_ms = 450
	scenario.expected_prompts = 1
	scenario.reported = [RequestedAccess{ path: 'not-reported' }]
	scenario.host_checks = [contents('data.txt', 'wrong') or { panic(err) }, absent('data.txt') or { panic(err) }]
	mut failures := []string{}
	assert !(run_scenario(&host, &scenario, mut failures) or { panic(err) })
	assert failures.len == 1
	for expected in ['got 7', '450ms', 'saw 0', 'no denial', 'host check failed'] { assert failures[0].contains(expected) }
	assert_released()
}
fn test_scenario_io_failure_releases_real_owner() {
	println('test_scenario_io_failure_releases_real_owner')
	reset_records()
	records.run_error = true
	host := Host(MockHost{})
	scenario := sample_scenario()
	mut failures := []string{}
	if _ := run_scenario(&host, &scenario, mut failures) { assert false }
	assert records.lines.len == 0
	assert_released()
}
fn test_scenario_unreadable_empty_contents_does_not_pass() {
	println('test_scenario_unreadable_empty_contents_does_not_pass')
	reset_records()
	records.read_error = true
	host := Host(MockHost{})
	mut scenario := sample_scenario()
	scenario.host_checks = [contents('data.txt', '') or { panic(err) }]
	mut failures := []string{}
	assert !(run_scenario(&host, &scenario, mut failures) or { panic(err) })
	assert failures[0].contains('host check failed')
	assert_released()
}
fn test_native_sandbox_retains_prompt_capture_until_drop() {
	println('test_native_sandbox_retains_prompt_capture_until_drop')
	reset_records()
	records.prompt_on_run = true
	host := Host(MockHost{})
	mut scenario := sample_scenario()
	scenario.expected_prompts = 1
	mut failures := []string{}
	assert run_scenario(&host, &scenario, mut failures) or { panic(err) }
	assert scenario.handler.prompts() == 1
	assert records.created == 2
	assert_released()
}
fn test_dns_encoding_reply_and_verdicts() {
	println('test_dns_encoding_reply_and_verdicts')
	name := 'ask.test'
	query := dns_query(0x1234, &name, 1) or { panic(err) }
	assert query[..12] == [u8(0x12), 0x34, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0]
	assert query[12..] == [u8(3), `a`, `s`, `k`, 4, `t`, `e`, `s`, `t`, 0, 0, 1, 0, 1]
	answer := [u8(0x12), 0x34, 0x81, 0x80, 0, 1, 0, 1, 0, 0, 0, 0, 198, 19, 4, 5]
	reply := dns_reply(&answer, 0x1234, 1) or { panic(err) }
	assert dns_holds(.fake_address, reply) && !dns_holds(.nx_domain, reply)
	assert dns_holds(.nx_domain, DnsReply{ code: 3 })
	assert dns_holds(.empty_record, DnsReply{})
	if _ := dns_reply(&answer, 7, 1) { assert false }
	short := []u8{}
	if _ := dns_reply(&short, 0, 1) { assert false }
}

fn test_network_errno_echo_reset_and_datagram_outcomes() {
	connect := Action{ kind: .connect, host: '127.0.0.1', port: 42 }
	allowed := Expected{}
	good := NetworkObservation{ echo: 'ping'.bytes(), peer_port: 42 }
	assert network_holds(&connect, &allowed, &good) or { panic(err) }
	wrong_port := NetworkObservation{ echo: 'ping'.bytes(), peer_port: 43 }
	assert !(network_holds(&connect, &allowed, &wrong_port) or { panic(err) })
	denied := Expected{ kind: .errno, errnos: [13] }
	error_seen := NetworkObservation{ error_code: 13 }
	assert network_holds(&connect, &denied, &error_seen) or { panic(err) }
	if _ := network_holds(&connect, &denied, &good) { assert false }
	nonblocking := Action{ kind: .connect_nonblocking }
	reset := Expected{ kind: .reset }
	reset_seen := NetworkObservation{ readable: true, connection_reset: true }
	assert network_holds(&nonblocking, &reset, &reset_seen) or { panic(err) }
	udp := Action{ kind: .udp, host: '127.0.0.1', port: 8 }
	udp_seen := NetworkObservation{ echo: 'ping'.bytes(), source_host: '127.0.0.1', source_port: 9 }
	assert !(network_holds(&udp, &allowed, &udp_seen) or { panic(err) })
	dgram := Action{ kind: .datagram_unix }
	blocked := NetworkObservation{ error_code: 1, second_error_code: 1 }
	assert network_holds(&dgram, &allowed, &blocked) or { panic(err) }
}
fn test_stop_sequence_success_and_timeout_release() {
	reset_records()
	mut session := stop_session(native_resource('stop', []PromptHandler{}))
	mut failures := []string{}
	assert check_stop(&session, mut failures) or { panic(err) }
	assert records.terminated == 1 && records.killed == 0
	session.drop()
	assert_released()
	reset_records()
	records.background_pid = -1
	records.helper_done = false
	mut timeout := stop_session(native_resource('stop', []PromptHandler{}))
	assert !(check_stop(&timeout, mut failures) or { panic(err) })
	assert records.clock >= 15000 && records.killed == 1
	timeout.drop()
	assert_released()
}
fn test_policy_narrowing_orders_close_restore_and_release() {
	reset_records()
	records.open_files = [OpenFile{ path: '/fixture/held.txt', write: true }]
	mut session := policy_session(native_resource('policy', []PromptHandler{}), '/fixture/held.txt')
	mut failures := []string{}
	assert check_policy_update(&session, mut failures) or { panic(err) }
	assert records.events == ['narrow', 'write-narrowed', 'close-stdin', 'wait-holder', 'restore', 'write-restored']
	assert records.stdin_closed && records.restored
	session.drop()
	assert_released()
}
fn test_early_connect_approval_and_cancellation_release() {
	reset_records()
	mut accepted := early_session(native_resource('early', []PromptHandler{}))
	mut failures := []string{}
	assert check_early_connect(&accepted, false, mut failures) or { panic(err) }
	assert records.allowed == 1 && records.joined
	accepted.drop()
	assert_released()
	reset_records()
	records.early_output_code = 143
	mut cancelled := early_session(native_resource('early', []PromptHandler{}))
	assert check_early_connect(&cancelled, true, mut failures) or { panic(err) }
	assert records.allowed == 0 && records.responded == 1 && records.terminated == 1
	cancelled.drop()
	assert_released()
}
fn test_early_connect_invalid_prompt_failure_drops_owner() {
	reset_records()
	records.prompt_domain = true
	mut session := early_session(native_resource('early', []PromptHandler{}))
	mut failures := []string{}
	if _ := check_early_connect(&session, false, mut failures) { assert false }
	session.drop()
	assert_released()
}
fn test_environment_filter_and_errno_mapping() {
	env := { 'PATH': '/bin'.to_owned(), 'HOME': '/home/test'.to_owned(), 'UNRELATED_SECRET': 'excluded'.to_owned() }
	result := command_environment(&env, 51)
	assert result.len == 3 && result['HOST_PID'] == '51'
	assert result['PATH'] == env['PATH']
	assert 'UNRELATED_SECRET' !in result
	codes := [13, 1, 111, 30]
	assert net_errnos(&codes) or { panic(err) } == 'EACCES EPERM ECONNREFUSED EROFS'
	unknown := [12]
	if _ := net_errnos(&unknown) { assert false }
	assert denied_open_holds(13) && denied_open_holds(30) && !denied_open_holds(0)
	assert open_flags(.create_write) == (1 | 64 | 512)
}

fn test_typed_action_parameters_and_path_quoting() {
	action := Action{ kind: .abstract_unix_server, host: 'fixture-socket' }
	expected := Expected{ kind: .empty_record }
	request := action_request(&action, &expected) or { panic(err) }
	assert request.dns_record_type == 28
	assert request.abstract_socket_name == '\x00fixture-socket'
	plain := '/fixture/plain.txt'
	assert shell(&plain) == plain
	quoted := "/fixture/a'b"
	assert shell(&quoted) == "'/fixture/a'\\''b'"
	unicode_space := '/fixture/a\u00a0b'
	assert shell(&unicode_space) == "'" + unicode_space + "'"
	composite := Action{ kind: .ordinary_file_sequence }
	steps := file_operations(&composite) or { panic(err) }
	assert steps.len == 11 && steps[0].recursive
	assert steps[1].contents == 'hi\n'
	assert steps[2].kind == .rename && steps[3].kind == .symlink
	assert steps[4].path.str() == 'a/link' && steps[4].contents == 'x\n'
	assert steps[5].kind == .hard_link && steps[6].recursive
	assert steps[7].kind == .read && steps[8].kind == .read
	assert steps[9].kind == .list && steps[10].kind == .stat
}

fn test_partial_run_result_never_claims_complete_coverage() {
	reset_records()
	host := Host(MockHost{})
	mut table := new_table('/fixture'.to_owned())
	table.scenarios << sample_scenario()
	result := run_safe_table(&host, &table) or { panic(err) }
	assert result.passed && !result.full_source_coverage
	assert result.excluded_cases == 9
	assert_released()
}
