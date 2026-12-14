// SPDX-License-Identifier: GPL-3.0-or-later
module clienttelemetry

import modules.collaboration.eventcoalescer
import sync
import sync.arc
import json2

pub interface Release {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releases []Release @[required]
	dropped  bool
}

pub fn native_handle(id u64, release Release) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, releases: [release] })
}

fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releases.len > 0 {
		mut release := handle.releases.pop()
		release.release(handle.id)
		drop_owned(release)
	}
	unsafe { handle.releases.free() }
}

struct MutexOwner implements Drop {
mut:
	mutex &sync.Mutex = sync.new_mutex()
}

fn (mut guard MutexOwner) drop() {
	guard.mutex.destroy()
	unsafe { free(guard.mutex) }
}

pub struct TelemetrySettings implements Copy {
pub:
	metrics     bool
	diagnostics bool
}

pub enum Platform {
	macos
	linux
	freebsd
	windows
}

pub enum ReleaseChannel {
	dev
	nightly
	preview
	stable
}

pub fn (channel ReleaseChannel) display_name() string {
	return match channel {
		.dev { 'Zed Dev' }
		.nightly { 'Zed Nightly' }
		.preview { 'Zed Preview' }
		.stable { 'Zed' }
	}
}

pub struct RuntimeConfig {
pub:
	platform            Platform
	architecture        string
	release_channel     ?ReleaseChannel
	desktop_environment ?string
	app_version         string
	compositor          string
	guessed_compositor  string
	test_support        bool
	debug_assertions    bool
	checksum_seed       ?[]u8
	minidump_endpoint   ?string
}

pub struct FlexibleEvent {
pub mut:
	event_type       string
	event_properties map[string]json2.Any
}

pub struct EventWrapper {
pub:
	signed_in                      bool
	milliseconds_since_first_event i64
	kind                           string = 'Flexible' @[json: 'type']
	event_type                     string
	event_properties               map[string]json2.Any
}

pub struct EventRequestBody {
pub:
	system_id           ?string
	installation_id     ?string
	session_id          ?string
	metrics_id          ?string
	is_staff            ?bool
	app_version         string
	os_name             string
	os_version          ?string
	desktop_environment ?string
	architecture        string
	release_channel     ?string
	events              []EventWrapper
}

pub struct HistoricalEvents {
pub:
	events            []EventWrapper
	parse_error_count int
}

pub struct HistoryResult {
pub:
	value         ?HistoricalEvents
	error_message ?string
}

pub struct TelemetrySubscription {
pub:
	historical_events HistoryResult
	queued_events     []EventWrapper
	live_events       arc.Arc[NativeHandle]
}

pub struct Channel {
pub:
	sender   arc.Arc[NativeHandle]
	receiver arc.Arc[NativeHandle]
}

pub struct HttpRequest {
pub:
	method  string = 'POST'
	url     string
	headers map[string]string
	body    []u8
}

pub struct WindowsVersion implements Copy {
pub:
	major u32
	minor u32
	build u32
}

struct TelemetryState {
mut:
	settings                                TelemetrySettings
	system_id                               []arc.Arc[string] // Per system
	installation_id                         []arc.Arc[string] // Per app installation (different for dev, nightly, preview, and stable)
	session_id                              []string          // Per app launch
	metrics_id                              []arc.Arc[string] // Per logged-in user
	release_channel                         ?ReleaseChannel
	architecture                            string
	events_queue                            []EventWrapper
	flush_events_task                       []arc.Arc[NativeHandle]
	log_file                                []arc.Arc[NativeHandle]
	is_staff                                ?bool
	first_event_date_time                   ?i64
	event_coalescer                         eventcoalescer.EventCoalescer
	max_queue_size                          int
	worktrees_with_project_type_events_sent map[u64]bool
	os_name                                 string
	desktop_environment                     ?string
	app_version                             string
	os_version                              ?string
	subscribers                             []arc.Arc[NativeHandle]
}

struct StateCell {
mut:
	lock  MutexOwner
	state TelemetryState
}

pub struct EditThrottle {
mut:
	lock            MutexOwner
	last_event_time ?i64
}

pub fn new_edit_throttle() arc.Arc[EditThrottle] { return arc.new(EditThrottle{}) }

pub struct Telemetry {
	clock       arc.Arc[NativeHandle]
	http_client arc.Arc[NativeHandle]
	executor    arc.Arc[NativeHandle]
	state       arc.Arc[StateCell]
	throttle    arc.Arc[EditThrottle]
	config      RuntimeConfig
}

pub struct BackgroundInit {
	state arc.Arc[StateCell]
	path  string
}

pub struct SettingsObserver {
	state arc.Arc[StateCell]
}

pub struct EventLoopJob {
	telemetry    arc.Weak[Telemetry]
	receiver     arc.Arc[NativeHandle]
	test_support bool
}

pub struct QuitAction {
	telemetry arc.Arc[Telemetry]
}

pub struct FlushTimer {
	telemetry       arc.Arc[Telemetry]
	interval_millis u64
}

pub struct FlushJob {
	telemetry arc.Arc[Telemetry]
}

// Every native operation is required; unavailable services cannot succeed by
// default. Scheduling retains an owning job and never invokes it inline.
pub interface Host {
mut:
	config() RuntimeConfig
	settings() TelemetrySettings
	clock() arc.Arc[NativeHandle]
	http_client() arc.Arc[NativeHandle]
	executor() arc.Arc[NativeHandle]
	edit_throttle() arc.Arc[EditThrottle]
	now_nanos(clock_id u64) i64
	monotonic_nanos() i64
	logs_directory() string
	spawn_init(job BackgroundInit)
	observe_settings(observer SettingsObserver)
	channel() Channel
	telemetry_init(sender arc.Arc[NativeHandle])
	spawn_event_loop(job EventLoopJob)
	register_quit_forever(action QuitAction)
	receive_event(receiver_id u64) ?FlexibleEvent
	emit_event(event FlexibleEvent)
	trace_event(event &FlexibleEvent)
	spawn_timer(job FlushTimer) arc.Arc[NativeHandle]
	wait_millis(executor_id u64, interval u64)
	spawn_flush(job FlushJob) arc.Arc[NativeHandle]
	detach_task(task arc.Arc[NativeHandle])
	unbounded_send(sender_id u64, event EventWrapper) bool
	load_bytes(filesystem_id u64, path &string) ![]u8
	create_log_file(path &string) !arc.Arc[NativeHandle]
	write_log(file_id u64, bytes &[]u8) !
	build_api_url(client_id u64, path &string) !string
	send(client_id u64, request HttpRequest) !int
	read_text_file(path &string) !string
	parse_os_release(content &string) ?string
	macos_version_string() string
	windows_version() ?WindowsVersion
	log_error(message &string)
}
