// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module clienttelemetry

import sync.arc
import json2

struct TestRelease implements Drop {}

fn (mut _ TestRelease) release(_ u64) {}

fn (mut _ TestRelease) drop() {}

fn handle(id u64) arc.Arc[NativeHandle] { return native_handle(id, TestRelease{}) }

struct TestHost {
mut:
	now               i64
	monotonic         i64
	settings_value    TelemetrySettings = TelemetrySettings{ metrics: true, diagnostics: true }
	test_support      bool              = true
	debug_assertions  bool              = true
	platform          Platform          = .linux
	checksum          ?[]u8
	throttle          arc.Arc[EditThrottle] = new_edit_throttle()
	next_id           u64                   = 100
	initialization    []BackgroundInit
	observers         []SettingsObserver
	loops             []EventLoopJob
	quits             []QuitAction
	timers            []FlushTimer
	flushes           []FlushJob
	incoming          []FlexibleEvent
	emitted           []FlexibleEvent
	delivered         []EventWrapper
	rejected_senders  []u64
	operations        []string
	errors            []string
	requests          []HttpRequest
	log_bytes         []u8
	history_bytes     []u8
	log_failure       bool
	load_failure      bool
	send_failure      bool
	url_failure       bool
	status            int = 200
	fail_log_creation bool
	os_files          map[string]string
	macos_version     string = 'Version 15.6.1 (Build 24G90)'
	windows           ?WindowsVersion
}

fn (mut h TestHost) config() RuntimeConfig {
	mut seed := ?[]u8(none)
	if h.checksum != none { seed = h.checksum.clone() }
	return RuntimeConfig{ platform: h.platform, architecture: 'x86_64', release_channel: .stable, desktop_environment: 'GNOME', app_version: '1.2.3', compositor: 'Wayland', guessed_compositor: 'X11', test_support: h.test_support, debug_assertions: h.debug_assertions, checksum_seed: seed }
}

fn (mut h TestHost) settings() TelemetrySettings { return h.settings_value }

fn (mut h TestHost) clock() arc.Arc[NativeHandle] { return handle(1) }

fn (mut h TestHost) http_client() arc.Arc[NativeHandle] { return handle(2) }

fn (mut h TestHost) executor() arc.Arc[NativeHandle] { return handle(3) }

fn (mut h TestHost) edit_throttle() arc.Arc[EditThrottle] { return h.throttle.clone() }

fn (mut h TestHost) now_nanos(_ u64) i64 { return h.now * 1000000 }

fn (mut h TestHost) monotonic_nanos() i64 { return h.monotonic * 1000000 }

fn (mut h TestHost) logs_directory() string { return '/logs' }

fn (mut h TestHost) spawn_init(job BackgroundInit) { h.initialization << job }

fn (mut h TestHost) observe_settings(observer SettingsObserver) { h.observers << observer }

fn (mut h TestHost) channel() Channel {
	h.next_id += 2
	return Channel{ sender: handle(h.next_id), receiver: handle(h.next_id + 1) }
}

fn (mut h TestHost) telemetry_init(sender arc.Arc[NativeHandle]) {
	drop_owned(sender)
	h.operations << 'telemetry_init'
}

fn (mut h TestHost) spawn_event_loop(job EventLoopJob) { h.loops << job }

fn (mut h TestHost) register_quit_forever(action QuitAction) { h.quits << action }

fn (mut h TestHost) receive_event(_ u64) ?FlexibleEvent {
	if h.incoming.len == 0 { return none }
	return h.incoming.pop_left()
}

fn (mut h TestHost) emit_event(event FlexibleEvent) { h.emitted << event }

fn (mut h TestHost) trace_event(_ &FlexibleEvent) { h.operations << 'trace' }

fn (mut h TestHost) spawn_timer(job FlushTimer) arc.Arc[NativeHandle] {
	h.timers << job
	return handle(4)
}

fn (mut h TestHost) wait_millis(_ u64, interval u64) { h.operations << 'wait:${interval}' }

fn (mut h TestHost) spawn_flush(job FlushJob) arc.Arc[NativeHandle] {
	h.flushes << job
	return handle(5)
}

fn (mut h TestHost) detach_task(task arc.Arc[NativeHandle]) {
	drop_owned(task)
	h.operations << 'detach'
}

fn (mut h TestHost) unbounded_send(id u64, event EventWrapper) bool {
	if id in h.rejected_senders { return false }
	h.delivered << event
	return true
}

fn (mut h TestHost) load_bytes(_ u64, path &string) ![]u8 {
	h.operations << 'load'
	assert *path == '/logs/telemetry.log'
	if h.load_failure { return error('missing') }
	return h.history_bytes.clone()
}

fn (mut h TestHost) create_log_file(path &string) !arc.Arc[NativeHandle] {
	assert *path == '/logs/telemetry.log'
	if h.fail_log_creation { return error('no log') }
	return handle(6)
}

fn (mut h TestHost) write_log(_ u64, bytes &[]u8) ! {
	h.operations << 'write'
	if h.log_failure { return error('write failed') }
	h.log_bytes << *bytes
}

fn (mut h TestHost) build_api_url(_ u64, path &string) !string {
	if h.url_failure { return error('url failed') }
	return 'https://example.invalid' + *path
}

fn (mut h TestHost) send(_ u64, request HttpRequest) !int {
	h.operations << 'send'
	h.requests << request
	if h.send_failure { return error('network failed') }
	return h.status
}

fn (mut h TestHost) read_text_file(path &string) !string {
	h.operations << path.clone()
	if *path !in h.os_files { return error('missing') }
	return h.os_files[*path].clone()
}

fn (mut h TestHost) parse_os_release(content &string) ?string {
	if content.len == 0 { return none }
	return content.clone()
}

fn (mut h TestHost) macos_version_string() string { return h.macos_version.clone() }

fn (mut h TestHost) windows_version() ?WindowsVersion { return h.windows }

fn (mut h TestHost) log_error(message &string) { h.errors << message.clone() }

fn emit(name string) FlexibleEvent {
	return FlexibleEvent{
		event_type:       name
		event_properties: {
			'original': json2.Any(true)
		}
	}
}

fn queue(telemetry &arc.Arc[Telemetry]) []EventWrapper {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	mut result := []EventWrapper{}
	for index in 0 .. cell.state.events_queue.len {
		result << cell.state.events_queue[index].clone()
	}
	return result
}

fn test_wire_format_and_remote_property_overrides() {
	mut h := TestHost{}
	telemetry := new_telemetry(mut h)
	raw := '{"event_type":"Remote","event_properties":{"remote":false,"nested":{"a":[1,true,null]},"event_source":"wrong"}}'
	connection := 'ssh'
	report_remote_event(&telemetry, &raw, &connection, 'Linux', none, 'arm64', mut h) or { panic(err) }
	events := queue(&telemetry)
	assert events.len == 1
	encoded := json2.encode(&events[0])
	assert encoded.contains('"type":"Flexible"')
	assert !encoded.contains('"event":')
	assert events[0].event_properties['event_source'] or { panic('missing') } == json2.Any('zed')
	assert events[0].event_properties['remote'] or { panic('missing') } == json2.Any(true)
	assert 'remote_os_version' !in events[0].event_properties
	round := parse_event_wrapper(&encoded) or { panic(err) }
	assert round.event_type == 'Remote'
	bad := '{"type":"Flexible","event_type":"bad"}'
	report_remote_event(&telemetry, &bad, &connection, 'Linux', none, 'arm64', mut h) or {
		assert err.msg().starts_with('invalid remote telemetry event')
		return
	}
	assert false
}

fn test_disabled_metrics_settings_and_identifiers() {
	mut h := TestHost{ settings_value: TelemetrySettings{ metrics: false, diagnostics: true } }
	telemetry := new_telemetry(mut h)
	assert !metrics_enabled(&telemetry) && diagnostics_enabled(&telemetry)
	set_authenticated_user_info(&telemetry, 'user', true)
	assert metrics_id(&telemetry) == none && is_staff(&telemetry) == none
	report_event(&telemetry, emit('disabled'), mut h)
	assert queue(&telemetry).len == 0 && h.timers.len == 0
	observer := h.observers.pop()
	observer.update(TelemetrySettings{ metrics: true })
	start(&telemetry, 'system', 'install', 'session', mut h)
	set_authenticated_user_info(&telemetry, 'user', true)
	user := metrics_id(&telemetry) or { panic('missing') }
	system := system_id(&telemetry) or { panic('missing') }
	install := installation_id(&telemetry) or { panic('missing') }
	assert *user.get() == 'user' && *system.get() == 'system' && *install.get() == 'install'
	assert is_staff(&telemetry) or { false }
}

fn test_queue_time_clamping_and_flush_threshold() {
	assert clamped_duration(900000, 1100000) == 0
	mut h := TestHost{}
	telemetry := new_telemetry(mut h)
	start(&telemetry, none, 'install', 'session', mut h)
	report_event(&telemetry, emit('first'), mut h)
	h.now = 100
	report_event(&telemetry, emit('second'), mut h)
	h.now = -1
	report_event(&telemetry, emit('before'), mut h)
	h.now = 999999999
	report_event(&telemetry, emit('late'), mut h)
	report_event(&telemetry, emit('fifth'), mut h)
	events := queue(&telemetry)
	assert events[0].milliseconds_since_first_event == 0
	assert events[1].milliseconds_since_first_event == 100
	assert events[2].milliseconds_since_first_event == 0
	assert events[3].milliseconds_since_first_event == 86400000
	assert h.timers.len == 1 && h.timers[0].interval_millis == 1000
	assert h.flushes.len == 1
}

fn test_without_installation_no_immediate_flush_and_timer_resets_batch() {
	mut h := TestHost{ debug_assertions: false }
	telemetry := new_telemetry(mut h)
	for _ in 0 .. 51 { report_event(&telemetry, emit('x'), mut h) }
	assert h.flushes.len == 0 && h.timers.len == 1
	timer := h.timers.pop()
	timer.run(mut h)
	assert h.operations.contains('wait:300000')
	job := h.flushes.pop()
	job.run(mut h)
	assert queue(&telemetry).len == 0
	h.now = 1000
	report_event(&telemetry, emit('new batch'), mut h)
	assert queue(&telemetry)[0].milliseconds_since_first_event == 0
	assert h.timers.len == 1
}

fn test_log_before_send_request_fields_and_checksum() {
	mut h := TestHost{ checksum: 'seed'.bytes() }
	telemetry := new_telemetry(mut h)
	init_job := h.initialization.pop()
	init_job.run(mut h)
	start(&telemetry, 'system', 'install', 'session', mut h)
	set_authenticated_user_info(&telemetry, 'user', true)
	report_event(&telemetry, emit('sent'), mut h)
	flush_events_inner(&telemetry, mut h) or { panic(err) }
	assert h.operations[h.operations.len - 1] == 'send'
	assert h.operations[h.operations.len - 2] == 'write'
	assert h.requests.len == 1
	request := &h.requests[0]
	assert request.method == 'POST' && request.url.ends_with('/telemetry/events')
	assert request.headers['Content-Type'] == 'application/json'
	expected := calculate_json_checksum(&request.body, 'seed'.bytes()) or { panic('checksum') }
	assert request.headers['x-zed-checksum'] == expected
	body := request.body.clone().bytestr()
	assert body.contains('"is_staff":true')
	assert body.contains('"desktop_environment":"GNOME"')
	assert body.contains('"system_id":"system"')
	assert body.contains('"release_channel":"Zed"')
	history := parse_history(&h.log_bytes) or { panic(err) }
	assert history.events.len == 1 && history.events[0].event_type == 'sent'
}

fn test_flush_failure_discards_queue_and_status_is_only_logged() {
	mut h := TestHost{}
	telemetry := new_telemetry(mut h)
	init_job := h.initialization.pop()
	init_job.run(mut h)
	report_event(&telemetry, emit('lost on error'), mut h)
	h.log_failure = true
	flush_events_inner(&telemetry, mut h) or { assert err.msg() == 'write failed' }
	assert queue(&telemetry).len == 0 && h.requests.len == 0
	h.log_failure = false
	h.status = 503
	report_event(&telemetry, emit('http error'), mut h)
	flush_events_inner(&telemetry, mut h) or { panic(err) }
	assert h.errors[h.errors.len - 1] == 'Failed to send events: HTTP 503'
	h.send_failure = true
	report_event(&telemetry, emit('network'), mut h)
	job := FlushJob{ telemetry: telemetry.clone() }
	job.run(mut h)
	assert h.errors[h.errors.len - 1] == 'network failed'
}

fn test_subscriptions_include_history_queue_and_prune_closed_senders() {
	mut h := TestHost{}
	telemetry := new_telemetry(mut h)
	report_event(&telemetry, emit('queued'), mut h)
	historical := EventWrapper{ event_type: 'historical' }
	h.history_bytes = (json2.encode(&historical) + '\ninvalid\n\n').bytes()
	subscription := subscribe_with_history(&telemetry, handle(77), mut h)
	assert subscription.queued_events.len == 1
	if subscription.historical_events.value != none {
		assert subscription.historical_events.value.parse_error_count == 1
		assert subscription.historical_events.value.events.len == 1
	} else {
		assert false
	}
	report_event(&telemetry, emit('live'), mut h)
	assert h.delivered.len == 1
	h.rejected_senders << subscription.live_events.get().id - 1
	report_event(&telemetry, emit('closed'), mut h)
	assert h.delivered.len == 1
	h.load_failure = true
	failed := subscribe_with_history(&telemetry, handle(77), mut h)
	assert failed.historical_events.error_message != none
}

fn test_history_cap_utf8_and_strict_lines() {
	wrapper := EventWrapper{ event_type: 'kept' }
	encoded := json2.encode(&wrapper)
	mut bytes := []u8{len: 5 * 1024 * 1024 + 10, init: `x`}
	bytes << `\n`
	bytes << (encoded + '\n\nnope\n').bytes()
	history := parse_history(&bytes) or { panic(err) }
	assert history.events.len == 1 && history.parse_error_count == 1
	invalid := [u8(255)]
	parse_history(&invalid) or {
		assert err.msg() == 'telemetry log file contains invalid UTF-8'
		return
	}
	assert false
}

fn test_project_detection_deduplication_and_sorted_types() {
	mut h := TestHost{}
	telemetry := new_telemetry(mut h)
	empty := ['README.md']
	assert detect_project_types(&telemetry, 1, &empty) or { panic('missing') } == []string{}
	paths := ['x/package.json', 'y/yarn.lock', 'pnpm-lock.yaml', 'src/a.csproj', 'global.json',
		'Directory.Build.props']
	assert detect_project_types(&telemetry, 1, &paths) or { panic('missing') } == [
		'dotnet',
		'node',
		'pnpm',
		'yarn',
	]
	assert detect_project_types(&telemetry, 1, &paths) == none
	report_discovered_project_type_events(&telemetry, 2, &paths, mut h)
	assert h.emitted.len == 4
	lf_file := 'line\nending.csproj'
	assert !is_dotnet_project(&lf_file)
}

fn test_edit_coalescing_and_process_throttle_boundary() {
	mut h := TestHost{}
	telemetry := new_telemetry(mut h)
	local := 'local'
	remote := 'remote'
	log_edit_event(&telemetry, &local, false, mut h)
	h.now = 600000
	h.monotonic = 600000
	log_edit_event(&telemetry, &remote, true, mut h)
	assert h.emitted.len == 0
	h.now = 600001
	h.monotonic = 600001
	log_edit_event(&telemetry, &local, false, mut h)
	assert h.emitted.len == 1
	assert h.emitted[0].event_type == 'Editor Edited'
	assert h.emitted[0].event_properties['duration'] or { panic('missing') } == json2.Any(i64(1))
	assert h.emitted[0].event_properties['environment'] or { panic('missing') } == json2.Any('remote')
}

fn test_platform_names_versions_and_environment_precedence() {
	mut h := TestHost{
		test_support: false
		os_files:     {
			'/usr/lib/os-release': 'Linux release'
		}
	}
	config := h.config()
	assert os_name(config.platform, &config.compositor) == 'Linux Wayland'
	assert guessed_os_name(&config) == 'Linux X11'
	assert os_version(&config, mut h) == 'Linux release'
	assert h.operations[0] == '/etc/os-release' && h.operations[1] == '/usr/lib/os-release'
	stable := '15.6.1 (Build 24G90)'
	beta := '26.0.0 (Build 25A5349a)'
	assert strip_stable_macos_build(&stable) == '15.6.1'
	assert strip_stable_macos_build(&beta) == beta
	h.platform = .macos
	mac_config := h.config()
	assert os_version(&mac_config, mut h) == '15.6.1'
	h.platform = .windows
	win_config := h.config()
	assert os_version(&win_config, mut h) == 'unknown'
	h.windows = WindowsVersion{ major: 10, minor: 0, build: 22631 }
	assert os_version(&win_config, mut h) == '10.0.22631'
	assert choose_environment_value('', 'runtime') or { 'missing' } == ''
	assert should_install_crash_handler(.dev, '1', none)
	assert !should_install_crash_handler(.dev, none, 'endpoint')
	assert should_install_crash_handler(.stable, none, 'endpoint')
}

fn test_weak_event_loop_and_forever_quit_subscription_owners() {
	mut h := TestHost{}
	mut telemetry := new_telemetry(mut h)
	weak := telemetry.downgrade()
	telemetry.drop()
	mut retained := weak.upgrade() or { panic('quit subscription did not retain telemetry') }
	assert retained.strong_count() == 2
	retained.drop()
	h.quits.clear()
	assert weak.upgrade() == none
	loop_job := h.loops.pop()
	loop_job.run(mut h)
}

fn test_json_integer_precision_and_strict_wrapper_timestamp() {
	raw := '{"event_type":"Numbers","event_properties":{"large":18446744073709551615,"negative":-9223372036854775808,"nested":[9007199254740993,0.25]}}'
	mut event := parse_flexible_event(&raw) or { panic(err) }
	cloned := event.clone()
	event.event_properties.delete('large')
	encoded := json2.encode(&cloned)
	assert encoded.contains('18446744073709551615')
	assert encoded.contains('-9223372036854775808')
	assert encoded.contains('9007199254740993')
	assert 'large' in cloned.event_properties
	invalid := '{"signed_in":false,"milliseconds_since_first_event":1.0,"type":"Flexible","event_type":"bad","event_properties":{}}'
	parse_event_wrapper(&invalid) or {
		assert err.msg() == 'event milliseconds must be an i64 integer'
		return
	}
	assert false
}

fn test_production_event_loop_releases_each_upgraded_owner() {
	mut h := TestHost{ test_support: false, settings_value: TelemetrySettings{ metrics: false } }
	telemetry := new_telemetry(mut h)
	baseline := telemetry.strong_count()
	h.incoming << emit('one production event')
	job := h.loops.pop()
	job.run(mut h)
	assert h.incoming.len == 0
	assert telemetry.strong_count() == baseline
}

fn test_duplicate_struct_fields_are_rejected_but_properties_are_last_wins() {
	duplicate := '{"event_type":"first","event_ty\\u0070e":"second","event_properties":{}}'
	mut rejected := false
	parse_flexible_event(&duplicate) or {
		rejected = true
		FlexibleEvent{}
	}
	assert rejected
	property_duplicates := '{"event_type":"allowed","event_properties":{"value":1,"value":2}}'
	event := parse_flexible_event(&property_duplicates) or { panic(err) }
	assert event.event_properties['value'] or { panic('missing') } == json2.Any(u64(2))
	wrapper_duplicate := '{"signed_in":false,"signed_in":true,"milliseconds_since_first_event":0,"type":"Flexible","event_type":"bad","event_properties":{}}'
	bytes := wrapper_duplicate.bytes()
	history := parse_history(&bytes) or { panic(err) }
	assert history.events.len == 0 && history.parse_error_count == 1
}
