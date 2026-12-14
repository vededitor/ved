// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/client/src/telemetry.rs.
module clienttelemetry

import modules.collaboration.eventcoalescer
import sync.arc
import json2

pub fn new_telemetry(mut host Host) arc.Arc[Telemetry] {
	config := host.config()
	settings := host.settings()
	clock := host.clock()
	client := host.http_client()
	executor := host.executor()
	throttle := host.edit_throttle()
	mut desktop := ?string(none)
	if config.desktop_environment != none { desktop = config.desktop_environment.clone() }
	state := arc.new(StateCell{
		state: TelemetryState{
			event_coalescer:     eventcoalescer.new()
			settings:            settings
			architecture:        config.architecture.clone()
			release_channel:     config.release_channel
			max_queue_size:      if config.debug_assertions { 5 } else { 50 }
			os_name:             os_name(config.platform, &config.compositor)
			desktop_environment: desktop
			app_version:         config.app_version.clone()
		}
	})
	version := os_version(&config, mut host)
	{
		mut cell := unsafe { state.get() }
		cell.lock.mutex.lock()
		cell.state.os_version = version
		cell.lock.mutex.unlock()
	}
	host.spawn_init(BackgroundInit{ state: state.clone(), path: log_file_path(mut host) })
	host.observe_settings(SettingsObserver{ state: state.clone() })
	telemetry := arc.new(Telemetry{ clock: clock, http_client: client, executor: executor, state: state, throttle: throttle, config: config })
	channel := host.channel()
	host.telemetry_init(channel.sender.clone())
	host.spawn_event_loop(EventLoopJob{ telemetry: telemetry.downgrade(), receiver: channel.receiver.clone(), test_support: telemetry.get().config.test_support })
	// We should only ever have one instance of Telemetry, leak the subscription to keep it alive
	// rather than store in TelemetryState, complicating spawn as subscriptions are not Send
	host.register_quit_forever(QuitAction{ telemetry: telemetry.clone() })
	return telemetry
}

pub fn (job BackgroundInit) run(mut host Host) {
	defer { drop_owned(job) }
	file := host.create_log_file(&job.path) or { return }
	mut cell := unsafe { job.state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	cell.state.log_file = [file]
}

pub fn (observer &SettingsObserver) update(settings TelemetrySettings) {
	mut cell := unsafe { observer.state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	cell.state.settings = settings
}

pub fn (job EventLoopJob) run(mut host Host) {
	defer { drop_owned(job) }
	if job.test_support { return }
	for {
		event := host.receive_event(job.receiver.get().id) or { break }
		mut telemetry := job.telemetry.upgrade() or { break }
		report_event(&telemetry, event, mut host)
		telemetry.drop()
	}
}

pub fn (action &QuitAction) invoke(mut host Host) {
	shutdown_telemetry(&action.telemetry, mut host)
}

// Skip calling this function in tests.
// TestAppContext ends up calling this function on shutdown and it panics when trying to find the TelemetrySettings
pub fn shutdown_telemetry(telemetry &arc.Arc[Telemetry], mut host Host) {
	if telemetry.get().config.test_support { return }
	host.emit_event(FlexibleEvent{ event_type: 'App Closed' })
	// TODO: close final edit period and make sure it's sent
}

pub fn log_file_path(mut host Host) string {
	return host.logs_directory().trim_right('/\\') + '/telemetry.log'
}

pub fn subscribe_with_history(telemetry &arc.Arc[Telemetry], filesystem arc.Arc[NativeHandle], mut host Host) TelemetrySubscription {
	mut history := HistoryResult{}
	result := read_log_file(telemetry, &filesystem, mut host) or {
		history = HistoryResult{ error_message: err.msg() }
		HistoricalEvents{}
	}
	if history.error_message == none { history = HistoryResult{ value: result } }
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	mut queued := []EventWrapper{}
	for index in 0 .. cell.state.events_queue.len {
		queued << cell.state.events_queue[index].clone()
	}
	channel := host.channel()
	cell.state.subscribers << channel.sender.clone()
	return TelemetrySubscription{ historical_events: history, queued_events: queued, live_events: channel.receiver.clone() }
}

pub fn read_log_file(_ &arc.Arc[Telemetry], filesystem &arc.Arc[NativeHandle], mut host Host) !HistoricalEvents {
	path := log_file_path(mut host)
	content := host.load_bytes(filesystem.get().id, &path) or { return error('failed to load telemetry log from "${path}": ${err.msg()}') }
	return parse_history(&content)!
}

pub fn start(telemetry &arc.Arc[Telemetry], system_id ?string, installation_id ?string, session_id string, mut host Host) {
	config := host.config()
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	cell.state.system_id.clear()
	if id := system_id { cell.state.system_id << arc.new(id) }
	cell.state.installation_id.clear()
	if id := installation_id { cell.state.installation_id << arc.new(id) }
	cell.state.session_id = [session_id]
	cell.state.app_version = config.app_version.clone()
	cell.state.os_name = os_name(config.platform, &config.compositor)
}

pub fn metrics_enabled(telemetry &arc.Arc[Telemetry]) bool {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	return cell.state.settings.metrics
}

pub fn diagnostics_enabled(telemetry &arc.Arc[Telemetry]) bool {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	return cell.state.settings.diagnostics
}

pub fn set_authenticated_user_info(telemetry &arc.Arc[Telemetry], metrics_id ?string, staff bool) {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	if !cell.state.settings.metrics { return }
	cell.state.metrics_id.clear()
	if id := metrics_id { cell.state.metrics_id << arc.new(id) }
	cell.state.is_staff = staff
}

pub fn log_edit_event(telemetry &arc.Arc[Telemetry], environment &string, is_via_ssh bool, mut host Host) {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	period := cell.state.event_coalescer.log_event(environment, host.now_nanos(telemetry.get().clock.get().id))
	cell.lock.mutex.unlock()
	mut throttle := unsafe { telemetry.get().throttle.get() }
	if !throttle.lock.mutex.try_lock() { return }
	defer { throttle.lock.mutex.unlock() }
	current := host.monotonic_nanos()
	if throttle.last_event_time == none { throttle.last_event_time = current }
	last := throttle.last_event_time or { current }
	if current > last && u64(current) - u64(last) > 600000000000 {
		throttle.last_event_time = current
	} else {
		return
	}
	if period != none {
		duration := clamped_duration(period.start, period.end)
		host.emit_event(FlexibleEvent{
			event_type:       'Editor Edited'
			event_properties: {
				'duration':    json2.Any(duration)
				'environment': json2.Any(period.environment.clone())
				'is_via_ssh':  json2.Any(is_via_ssh)
			}
		})
	}
}

pub fn report_discovered_project_type_events(telemetry &arc.Arc[Telemetry], worktree_id u64, paths &[]string, mut host Host) {
	types := detect_project_types(telemetry, worktree_id, paths) or { return }
	for kind in types {
		host.emit_event(FlexibleEvent{
			event_type:       'Project Opened'
			event_properties: {
				'project_type': json2.Any(kind.clone())
			}
		})
	}
}

pub fn detect_project_types(telemetry &arc.Arc[Telemetry], worktree_id u64, paths &[]string) ?[]string {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	if worktree_id in cell.state.worktrees_with_project_type_events_sent { return none }
	mut found := map[string]bool{}
	for path in *paths {
		if path.len == 0 || path.ends_with('/') { continue }
		file := path.all_after_last('/')
		kind := match file {
			'pnpm-lock.yaml' { 'pnpm' }
			'yarn.lock' { 'yarn' }
			'package.json' { 'node' }
			else {
				if is_dotnet_project(&file) { 'dotnet' } else { '' }
			}
		}
		if kind.len > 0 { found[kind] = true }
	}
	if found.len > 0 { cell.state.worktrees_with_project_type_events_sent[worktree_id] = true }
	mut result := found.keys()
	result.sort()
	return result
}

fn is_dotnet_project(file &string) bool {
	if file.contains('\n') { return false }
	return *file in ['global.json', 'Directory.Build.props'] || file.ends_with('.csproj') || file.ends_with('.fsproj') || file.ends_with('.vbproj') || file.ends_with('.sln')
}

/// Report a telemetry event that originated on a remote server.
///
/// The remote server cannot upload telemetry itself, so it forwards events
/// (as a JSON-serialized [`Event`]) to the client. Since the OS metadata in
/// [`EventRequestBody`] is batch-level (describing the uploading client),
/// the remote server's OS is attached as event properties instead, so the
/// origin can still be distinguished downstream.
pub fn report_remote_event(telemetry &arc.Arc[Telemetry], event_json &string, connection_type &string, remote_os_name string, remote_os_version ?string, architecture string, mut host Host) ! {
	// The remote server forwards a bare `telemetry_events::FlexibleEvent`
	// (the type behind `telemetry::event!`), not the tagged `Event` enum.
	mut event := parse_flexible_event(event_json) or { return error('invalid remote telemetry event: ${err.msg()}') }
	event.event_properties['remote'] = json2.Any(true)
	event.event_properties['remote_connection_type'] = json2.Any(connection_type.clone())
	event.event_properties['remote_os_name'] = json2.Any(remote_os_name)
	event.event_properties['remote_architecture'] = json2.Any(architecture)
	if version := remote_os_version {
		event.event_properties['remote_os_version'] = json2.Any(version)
	}
	report_event(telemetry, event, mut host)
}

pub fn report_event(telemetry &arc.Arc[Telemetry], event FlexibleEvent, mut host Host) {
	mut owned_event := move_event(event)
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	// RUST_LOG=telemetry=trace to debug telemetry events
	host.trace_event(&owned_event)
	if !cell.state.settings.metrics {
		cell.lock.mutex.unlock()
		return
	}
	owned_event.event_properties['event_source'] = json2.Any('zed')
	if cell.state.flush_events_task.len == 0 {
		task := host.spawn_timer(FlushTimer{
			telemetry:       telemetry.clone()
			interval_millis: if telemetry.get().config.debug_assertions {
				1000
			} else {
				300000
			}
		})
		cell.state.flush_events_task << task
	}
	now := host.now_nanos(telemetry.get().clock.get().id)
	mut elapsed := i64(0)
	if first := cell.state.first_event_date_time {
		elapsed = clamped_duration(first, now)
	} else {
		cell.state.first_event_date_time = now
	}
	wrapper := EventWrapper{ signed_in: cell.state.metrics_id.len > 0, milliseconds_since_first_event: elapsed, event_type: owned_event.event_type, event_properties: owned_event.event_properties }
	mut index := 0
	for index < cell.state.subscribers.len {
		if host.unbounded_send(cell.state.subscribers[index].get().id, wrapper.clone()) {
			index++
		} else {
			cell.state.subscribers.delete(index)
		}
	}
	cell.state.events_queue << wrapper
	flush := cell.state.installation_id.len > 0 && cell.state.events_queue.len >= cell.state.max_queue_size
	cell.lock.mutex.unlock()
	if flush { host.detach_task(flush_events(telemetry, mut host)) }
}

pub fn (job FlushTimer) run(mut host Host) {
	defer { drop_owned(job) }
	host.wait_millis(job.telemetry.get().executor.get().id, job.interval_millis)
	host.detach_task(flush_events(&job.telemetry, mut host))
}

fn clamped_duration(start i64, end i64) i64 {
	if end <= start { return 0 }
	elapsed := (u64(end) - u64(start)) / 1000000
	return if elapsed > 86400000 { i64(86400000) } else { i64(elapsed) }
}

fn shared_id(values &[]arc.Arc[string]) ?arc.Arc[string] {
	if values.len == 0 { return none }
	return (*values)[0].clone()
}

pub fn metrics_id(telemetry &arc.Arc[Telemetry]) ?arc.Arc[string] {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	return shared_id(&cell.state.metrics_id)
}

pub fn system_id(telemetry &arc.Arc[Telemetry]) ?arc.Arc[string] {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	return shared_id(&cell.state.system_id)
}

pub fn installation_id(telemetry &arc.Arc[Telemetry]) ?arc.Arc[string] {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	return shared_id(&cell.state.installation_id)
}

pub fn is_staff(telemetry &arc.Arc[Telemetry]) ?bool {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	defer { cell.lock.mutex.unlock() }
	return cell.state.is_staff
}

pub fn build_request(telemetry &arc.Arc[Telemetry],
	// We take in the JSON bytes buffer so we can reuse the existing allocation.
	json_bytes []u8, body &EventRequestBody, mut host Host) !HttpRequest {
	mut bytes := move_bytes(json_bytes)
	bytes.clear()
	text := body.to_json()
	bytes << text.bytes()
	mut seed := ?[]u8(none)
	config := &telemetry.get().config
	if config.checksum_seed != none { seed = config.checksum_seed.clone() }
	checksum := calculate_json_checksum(&bytes, seed) or { '' }
	path := '/telemetry/events'
	url := host.build_api_url(telemetry.get().http_client.get().id, &path)!
	return HttpRequest{
		url:     url
		headers: {
			'Content-Type':   'application/json'
			'x-zed-checksum': checksum
		}
		body:    bytes
	}
}

fn id_text(values &[]arc.Arc[string]) ?string {
	if values.len == 0 { return none }
	return (*values)[0].get().clone()
}

pub fn flush_events_inner(telemetry &arc.Arc[Telemetry], mut host Host) ! {
	mut cell := unsafe { telemetry.get().state.get() }
	cell.lock.mutex.lock()
	cell.state.first_event_date_time = none
	mut events := []EventWrapper{}
	for cell.state.events_queue.len > 0 { events << cell.state.events_queue.pop_left() }
	cell.state.flush_events_task.clear()
	if events.len == 0 {
		cell.lock.mutex.unlock()
		return
	}
	mut bytes := []u8{}
	if cell.state.log_file.len > 0 {
		for index in 0 .. events.len {
			bytes.clear()
			bytes << json2.encode(unsafe { &events[index] }).bytes()
			host.write_log(cell.state.log_file[0].get().id, &bytes) or {
				cell.lock.mutex.unlock()
				return err
			}
			newline := [u8(`\n`)]
			host.write_log(cell.state.log_file[0].get().id, &newline) or {
				cell.lock.mutex.unlock()
				return err
			}
		}
	}
	mut session := ?string(none)
	if cell.state.session_id.len > 0 { session = cell.state.session_id[0].clone() }
	mut desktop := ?string(none)
	if cell.state.desktop_environment != none { desktop = cell.state.desktop_environment.clone() }
	mut version := ?string(none)
	if cell.state.os_version != none { version = cell.state.os_version.clone() }
	mut channel := ?string(none)
	if cell.state.release_channel != none { channel = cell.state.release_channel.display_name() }
	body := EventRequestBody{ system_id: id_text(&cell.state.system_id), installation_id: id_text(&cell.state.installation_id), session_id: session, metrics_id: id_text(&cell.state.metrics_id), is_staff: cell.state.is_staff, app_version: cell.state.app_version.clone(), os_name: cell.state.os_name.clone(), desktop_environment: desktop, os_version: version, architecture: cell.state.architecture.clone(), release_channel: channel, events: events }
	cell.lock.mutex.unlock()
	request := build_request(telemetry, bytes, &body, mut host)!
	status := host.send(telemetry.get().http_client.get().id, request)!
	if status != 200 {
		message := 'Failed to send events: HTTP ${status}'
		host.log_error(&message)
	}
}

pub fn flush_events(telemetry &arc.Arc[Telemetry], mut host Host) arc.Arc[NativeHandle] {
	return host.spawn_flush(FlushJob{ telemetry: telemetry.clone() })
}

pub fn (job FlushJob) run(mut host Host) {
	defer { drop_owned(job) }
	flush_events_inner(&job.telemetry, mut host) or {
		message := err.msg()
		host.log_error(&message)
	}
}

fn move_event(event FlexibleEvent) FlexibleEvent { return event }

fn move_bytes(bytes []u8) []u8 { return bytes }
