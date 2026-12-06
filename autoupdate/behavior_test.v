module autoupdate

fn C.malloc(usize) voidptr
fn C.free(voidptr)

__global (
	native_next       u64
	native_allocated  []u64
	native_released   map[u64]int
	native_labels     map[u64]string
	native_events     []string
	reported_progress []f32
	reported_status   []string
	detached_unmounts []UnmountTask
	native_payloads   map[u64]voidptr
)

fn resource_id(label string) u64 {
	native_next++
	native_allocated << native_next
	native_labels[native_next] = label
	// Each native handle owns an actual allocation. Destruction checks its
	// payload before releasing the allocation, including callback captures.
	unsafe {
		mut payload := &u64(C.malloc(usize(2 * sizeof(u64))))
		assert payload != nil
		payload[0] = native_next
		payload[1] = ~native_next
		native_payloads[native_next] = voidptr(payload)
	}
	return native_next
}

fn assert_native_alive(id u64) {
	raw := native_payloads[id] or { panic('native payload already released: ${id}') }
	unsafe {
		payload := &u64(raw)
		assert payload[0] == id && payload[1] == ~id
	}
}

fn release_native(id u64) {
	native_released[id] = (native_released[id] or { 0 }) + 1
	assert native_released[id] == 1, 'double release: ${native_labels[id]} (${id})'
	assert_native_alive(id)
	raw := native_payloads[id] or { panic('missing native payload') }
	native_payloads.delete(id)
	unsafe { C.free(raw) }
	native_events << 'release:${native_labels[id]}'
}

fn native_lease(label string) NativeLease { return NativeLease{resource_id(label), release_native} }

fn client_handle() Handle { return new_handle(resource_id('client'), .client, release_native) }

fn executor_enqueue(id u64, task UnmountTask) {
	assert_native_alive(id)
	detached_unmounts << task
}

fn collect_progress(id u64, value ?f32) {
	assert_native_alive(id)
	if fraction := value { reported_progress << fraction }
}

fn collect_status(id u64, value string) {
	assert_native_alive(id)
	reported_status << value.clone()
}

fn clear_records() {
	native_events = []string{}
	reported_progress = []f32{}
	reported_status = []string{}
	assert detached_unmounts.len == 0
}

fn assert_released_since(start int) {
	for id in native_allocated[start..] {
		assert (native_released[id] or { 0 }) == 1, 'unreleased ${native_labels[id]} (${id})'
		assert id !in native_payloads
	}
}

struct NativeFailure implements IError, Owned, Drop {
mut:
	message string
	capture NativeLease
}

fn (failure &NativeFailure) msg() string {
	assert_native_alive(failure.capture.id)
	return failure.message.clone()
}

fn (failure &NativeFailure) code() int { return 73 }

@[markused]
fn (mut failure NativeFailure) drop() {
	failure.capture.drop()
	failure.message = ''
}

fn native_failure(message string) IError {
	return shared_error(NativeFailure{ message: message.clone(), capture: native_lease('error:${message}') })
}

fn last_resource(label string) u64 {
	mut found := u64(0)
	for id in native_allocated {
		if native_labels[id] == label { found = id }
	}
	assert found > 0
	return found
}

struct ResponseSpec implements IClone {
	status       int = 200
	length       string
	data         string
	chunk_size   int = 8192
	error        string
	read_error   string
	native_error bool
	url_fragment string
}

struct Body {
	id   u64
	spec ResponseSpec
mut:
	offset int
}

struct QueryRecord implements IClone {
	path    string
	asset   string
	os      string
	arch    string
	metrics ?string
	system  ?string
	staff   ?bool
}

struct CommandSpec implements IClone {
	program string
	success bool = true
	stderr  string
	error   string
	native_error bool
}

struct TestHost {
mut:
	cfg               Config
	telemetry_value   Telemetry
	has_rsync         bool = true
	os_release        string
	os_release_error  bool
	clock             i64 = 200000
	responses         []ResponseSpec
	bodies            []Body
	queries           []QueryRecord
	urls              []string
	files             map[u64]string
	written           map[string][]u8
	metadata_values   map[string]Metadata
	directories       map[string][]DirEntry
	remove_errors     map[string]string
	removed           []string
	created           []string
	renamed           []string
	command_specs     []CommandSpec
	commands          []Command
	registrations     []Registration
	workspace_actions []Action
	completed         []u64
	logs              []string
	prompts           []string
	opened            []string
	notifications     int
	up_to_date        int
	cleanup_jobs      int
	restart_path      string
	kvp               map[string]string
	write_error       string
	flush_error       string
	temporary_error   string
}

fn base_host() TestHost {
	return TestHost{ cfg: Config{ os: 'linux', arch: 'x86_64', channel: .stable, poll_for_updates: true, auto_update: true, version: Version{ major: 1 }, current_exe: '/opt/zed/zed', running_app_path: '/opt/zed.app/libexec/zed-editor', home: '/home/user', temp_dir: '/tmp', remote_servers_dir: '/remote' }, directories: {
		'/tmp': []DirEntry{}
	} }
}

fn (host &TestHost) config() Config { return host.cfg.clone() }

fn (host &TestHost) telemetry(client &Handle) Telemetry {
	assert client.native().kind == .client
	return host.telemetry_value.clone()
}

fn (host &TestHost) build_url(client &Handle, path string) string {
	assert client.id() > 0
	return 'https://zed.test' + path
}

fn (host &TestHost) build_cloud_url(client &Handle, path string, query &AssetQuery) !string {
	assert client.id() > 0
	// Records are inspected through a separate native-call hook below; this
	// readonly URL builder encodes all query fields for deterministic assertions.
	metrics := clone_string_option(query.metrics_id) or { 'none' }
	system := clone_string_option(query.system_id) or { 'none' }
	staff := if value := query.is_staff { value.str() } else { 'none' }
	return 'https://cloud.test${path}?asset=${query.asset}&os=${query.os}&arch=${query.arch}&metrics=${metrics}&system=${system}&staff=${staff}'
}

fn (host &TestHost) now_seconds() i64 { return host.clock }

fn (host &TestHost) now() Timestamp { return Timestamp{ seconds: host.clock } }

fn (host &TestHost) which(program string) bool {
	assert program == 'rsync'
	return host.has_rsync
}

fn (host &TestHost) background_executor() Executor {
	return new_executor(new_handle(resource_id('executor'), .executor, release_native), executor_enqueue)
}

fn (mut host TestHost) new_entity() Handle {
	return new_handle(resource_id('entity'), .entity, release_native)
}

fn (mut host TestHost) register(kind Registration, id u64, interval i64) NativeLease {
	if kind != .workspace_created {
		assert id > 0
	}
	if kind == .poll_loop {
		assert interval in [i64(900), i64(3600)]
	}
	host.registrations << kind
	return native_lease(kind.str())
}

fn (mut host TestHost) register_workspace_actions(id u64, actions []Action) {
	assert id > 0
	host.workspace_actions = actions
}

fn (mut host TestHost) get(client &Handle, url string) !HttpResponse {
	assert client.id() > 0
	host.urls << url.clone()
	if host.responses.len == 0 { return error('unexpected HTTP request: ' + url) }
	spec := host.responses[0].clone()
	host.responses.delete(0)
	if spec.error.len > 0 {
		if spec.native_error { return native_failure(spec.error.clone()) }
		return error(spec.error)
	}
	if spec.url_fragment.len > 0 {
		assert url.contains(spec.url_fragment)
	}
	lease := native_lease('response')
	id := lease.id
	status := spec.status
	length := spec.length.clone()
	host.bodies << Body{ id: id, spec: spec }
	return new_response(status, length, lease)
}

fn (mut host TestHost) read(response &HttpResponse, max_bytes int) ![]u8 {
	assert max_bytes == 8192
	for mut body in host.bodies {
		if body.id != response.lease.id { continue }
		if body.spec.read_error.len > 0 {
			if body.spec.native_error { return native_failure(body.spec.read_error.clone()) }
			return error(body.spec.read_error)
		}
		remaining := body.spec.data.len - body.offset
		amount := if remaining < body.spec.chunk_size { remaining } else { body.spec.chunk_size }
		end := body.offset + if amount < max_bytes { amount } else { max_bytes }
		bytes := body.spec.data[body.offset..end].bytes()
		body.offset = end
		return bytes
	}
	return error('unknown response')
}

fn (mut host TestHost) create_file(path string) !NativeFile {
	lease := native_lease('file')
	host.files[lease.id] = path.clone()
	host.written[path.clone()] = []u8{}
	return new_file(path, lease)
}

fn (mut host TestHost) write(file &NativeFile, data &[]u8) ! {
	if host.write_error.len > 0 { return error(host.write_error) }
	path := file.path().clone()
	mut bytes := host.written[path].clone()
	bytes << data
	host.written[path] = bytes
}

fn (mut host TestHost) flush(file &NativeFile) ! {
	assert file.lease.id > 0
	if host.flush_error.len > 0 { return error(host.flush_error) }
}

fn (mut host TestHost) temporary_dir(prefix string) !TempDirectory {
	assert prefix == installer_dir_prefix
	if host.temporary_error.len > 0 { return error(host.temporary_error) }
	return new_temp_directory('/tmp/zed-auto-update-test', native_lease('temporary_dir'))
}

fn (mut host TestHost) temporary_file(directory string) !TemporaryFile {
	assert directory == host.cfg.remote_servers_dir
	return new_temporary_file(directory + '/temporary', native_lease('temporary_file'))
}

fn (mut host TestHost) metadata(path string) !Metadata {
	if path !in host.metadata_values { return error('missing path ' + path) }
	return host.metadata_values[path].clone()
}

fn (mut host TestHost) read_dir(path string) ![]DirEntry {
	if path !in host.directories { return error('missing directory ' + path) }
	return host.directories[path].clone()
}

fn (mut host TestHost) read_text(path string) !string {
	assert path == '/etc/os-release'
	if host.os_release_error { return error('unreadable') }
	return host.os_release.clone()
}

fn (mut host TestHost) create_dir(path string, recursive bool) ! {
	host.created << '${recursive}:${path}'
}

fn (mut host TestHost) remove(path string, kind RemoveKind) ! {
	host.removed << '${kind}:${path}'
	if message := host.remove_errors[path] { return error(message) }
}

fn (mut host TestHost) rename(from string, to string) ! { host.renamed << '${from}->${to}' }

fn (mut host TestHost) command(command &Command) !CommandOutput {
	native_events << 'command:${command.program}:${command.arguments.join(',')}'
	host.commands << command.clone()
	if host.command_specs.len == 0 { return CommandOutput{ success: true } }
	spec := host.command_specs[0].clone()
	host.command_specs.delete(0)
	if spec.program.len > 0 {
		assert command.program == spec.program
	}
	if spec.error.len > 0 {
		if spec.native_error { return native_failure(spec.error.clone()) }
		return error(spec.error)
	}
	return CommandOutput{ success: spec.success, stderr: spec.stderr.clone() }
}

fn (mut host TestHost) notify(id u64) {
	assert id > 0
	host.notifications++
}

fn (mut host TestHost) emit_up_to_date(id u64) {
	assert id > 0
	host.up_to_date++
}

fn (mut host TestHost) prompt(title string, detail string) { host.prompts << title + ':' + detail }

fn (mut host TestHost) open_url(url string) { host.opened << url }

fn (mut host TestHost) log(level LogLevel, message string) { host.logs << '${level}:${message}' }

fn (mut host TestHost) set_restart_path(path string) { host.restart_path = path }

fn (mut host TestHost) kvp_store() Handle {
	return new_handle(resource_id('kvp'), .key_value_store, release_native)
}

fn (mut host TestHost) kvp_get(store &Handle, key string) !OptionalString {
	assert store.id() > 0
	if value := host.kvp[key] { return OptionalString{ value: value.clone() } }
	return OptionalString{}
}

fn (mut host TestHost) kvp_write(store &Handle, key string, value string) ! {
	assert store.id() > 0
	host.kvp[key] = value
}

fn (mut host TestHost) kvp_delete(store &Handle, key string) ! {
	assert store.id() > 0
	host.kvp.delete(key)
}

fn (mut host TestHost) spawn_notification(task NotificationTask) {
	task.run(mut host) or { host.logs << err.msg() }
}

fn (mut host TestHost) spawn_cleanup(task CleanupTask) {
	host.cleanup_jobs++
	task.run(mut host)
}

fn (mut host TestHost) task_completed(id u64) { host.completed << id }

fn queued_release(version string) ResponseSpec {
	return ResponseSpec{ data: '{"version":"${version}","url":"https://download.test/zed"}', url_fragment: '/asset?' }
}

fn finish(mut updater AutoUpdater, mut host TestHost) {
	for _ in 0 .. 200 {
		if !updater.has_pending_poll() { return }
		updater.step(mut host)
	}
	assert false, 'update did not finish'
}

fn until(mut updater AutoUpdater, kind StatusKind, mut host TestHost) {
	for _ in 0 .. 200 {
		if updater.status_value.kind == kind { return }
		assert updater.has_pending_poll()
		updater.step(mut host)
	}
	assert false, 'status was not reached'
}

fn test_version_order_and_nightly_commit_decisions() {
	clear_records()
	for invalid in ['1.0', '01.0.0', '1.0.0-', '1.0.0+', '1.0.0-a..b', '1.0.0-01', '1.0.0+a_b',
		'18446744073709551616.0.0'] {
		if _ := parse_version(invalid) {
			assert false
		}
	}
	max := parse_version('18446744073709551615.0.0') or { panic(err) }
	assert max.major == u64(18446744073709551615)
	a := parse_version('1.0.0+build.90') or { panic(err) }
	b := parse_version('1.0.0+build.090') or { panic(err) }
	assert a.compare(&b) < 0 && !a.equal(&b)
	installed := parse_version('1.0.0-dev+old') or { panic(err) }
	previous := status(.idle, Version{}, none)
	newer := check_if_fetched_version_is_newer(.stable, none, false, &installed, '1.0.1', &previous) or { panic(err) }
	assert newer.value != none
	same := check_if_fetched_version_is_newer(.stable, none, false, &installed, '1.0.0', &previous) or { panic(err) }
	assert same.value == none
	no_nightly := check_if_fetched_version_is_newer(.nightly, 'abc', false, &installed, '1.1.0+nightly.abc', &previous) or { panic(err) }
	assert no_nightly.value == none
	unknown := check_if_fetched_version_is_newer(.nightly, 'abc', true, &installed, '1.1.0+nightly.abc', &previous) or { panic(err) }
	assert unknown.value != none
	updated := status(.updated, parse_version('1.1.0+nightly.abc') or { panic(err) }, none)
	changed := check_if_fetched_version_is_newer(.nightly, 'abc', false, &installed, '1.1.0+nightly.def', &updated) or { panic(err) }
	assert changed.value != none
}

fn test_status_equality_dismissal_and_shared_error() {
	clear_records()
	start := native_allocated.len
	{
		a := status(.downloading, Version{ major: 2 }, f32(0.1))
		b := status(.downloading, Version{ major: 2 }, f32(0.9))
		assert a.eq(&b)
		e := error_status('same')
		f := e.clone()
		g := error_status('same')
		assert e.eq(&f) && e.eq(&g)
		mut host := base_host()
		mut updater := new_auto_updater(Version{ major: 1 }, client_handle(), mut host)
		assert !updater.dismiss(mut host)
		updater.status_value = status(.updated, Version{ major: 2 }, none)
		updater.dismiss_status(updater.status(), mut host)
		dismissed := updater.dismissed_status() or { panic('missing') }
		assert dismissed.is_updated()
		assert updater.dismiss(mut host)
		updater.poll(.manual, mut host)
		assert updater.dismissed_status() == none
	}
	assert_released_since(start)
}

fn test_dependency_hints_and_error_classification() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.has_rsync = false
		for text, expected in {
			'ID=Arch':                 'pacman'
			'ID_LIKE="Ubuntu Debian"': 'apt install'
			'ID=rocky':                'dnf install'
			'ID=nixos':                'nixpkgs'
			'ID=unknown':              'package manager'
		} {
			host.os_release = text.clone()
			assert linux_rsync_install_hint(mut host).contains(expected)
		}
		mut updater := new_auto_updater(Version{ major: 1 }, client_handle(), mut host)
		updater.poll(.automatic, mut host)
		finish(mut updater, mut host)
		assert updater.status_value.kind == .errored
		assert updater.status_value.error_message().contains('rsync is required')
		assert host.logs.last().starts_with('warning:')
		host.cfg = Config{ ...host.cfg, os: 'macos' }
		updater.poll(.automatic, mut host)
		finish(mut updater, mut host)
		assert updater.status_value.kind == .idle
		updater.poll(.manual, mut host)
		finish(mut updater, mut host)
		assert updater.status_value.kind == .errored
		drop_owned(updater)
	}
	assert_released_since(start)
}

fn test_init_settings_release_notes_and_package_manager_prompt() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.cfg = Config{ ...host.cfg, version: Version{ major: 1, minor: 2, patch: 3, pre: 'rc', build: 'hash' } }
		mut app := init(client_handle(), mut host)
		assert app.polling.len == 1
		assert Registration.workspace_created in host.registrations && Registration.settings_changed in host.registrations
		app.workspace_created(1, mut host)
		assert host.workspace_actions == [Action.check, Action.view_release_notes]
		assert (release_notes_url(&app, mut host) or { '' }) == 'https://zed.test/releases/stable/1.2.3'
		view_release_notes(&app, mut host)
		assert host.opened.len == 1
		app.settings_changed(false, mut host)
		assert app.polling.len == 0
		app.settings_changed(true, mut host)
		app.settings_changed(true, mut host)
		assert app.polling.len == 1
		host.cfg = Config{ ...host.cfg, compile_explanation: 'compiled', environment_explanation: 'environment' }
		check(mut app, mut host)
		assert host.prompts.last().ends_with(':compiled')
		assert !app.updaters[0].has_pending_poll()
		host.cfg = Config{ ...host.cfg, channel: .nightly }
		assert (release_notes_url(&app, mut host) or { '' }).ends_with('/nightly/')
		assert from_settings(true).enabled
		drop_owned(app)
	}
	assert_released_since(start)
}

fn test_asset_query_telemetry_and_response_failures() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.telemetry_value = Telemetry{ enabled: true, metrics_id: 'm', system_id: 's', is_staff: false }
		updater := new_auto_updater(Version{ major: 1 }, client_handle(), mut host)
		host.responses << queued_release('2.0.0')
		version := parse_version('1.2.3-rc+hash') or { panic(err) }
		release := get_release_asset(&updater, .preview, version, 'zed', 'macos', 'aarch64', mut host) or { panic(err) }
		assert release.version == '2.0.0'
		assert host.urls.last().contains('/preview/1.2.3/asset?') && host.urls.last().contains('metrics=m&system=s&staff=false')
		host.telemetry_value = Telemetry{ enabled: false, metrics_id: 'secret', system_id: 'private', is_staff: true }
		host.responses << ResponseSpec{ status: 500, data: 'unavailable' }
		get_release_asset(&updater, .stable, none, 'zed', 'linux', 'x86_64', mut host) or { assert err.msg().contains('unavailable') }
		assert host.urls.last().contains('metrics=none&system=none&staff=none')
		host.responses << ResponseSpec{ data: '{bad json' }
		get_release_asset(&updater, .stable, none, 'zed', 'linux', 'x86_64', mut host) or { assert err.msg().contains('deserializing') }
		drop_owned(updater)
	}
	assert_released_since(start)
}

fn test_complete_update_and_native_release() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.responses << queued_release('1.0.1')
		host.responses << ResponseSpec{ data: 'downloaded', length: '10', chunk_size: 4 }
		mut updater := new_auto_updater(Version{ major: 1 }, client_handle(), mut host)
		updater.poll(.manual, mut host)
		finish(mut updater, mut host)
		assert updater.status_value.kind == .updated && updater.status_value.version.patch == 1
		assert updater.current_version().patch == 0
		assert host.restart_path == '/opt/zed.app/libexec/zed-editor'
		assert host.written['/tmp/zed-auto-update-test/zed.tar.gz'].bytestr() == 'downloaded'
		assert should_show_update_notification_key in host.kvp
		assert host.commands[0].program == 'tar' && host.commands[1].program == 'rsync'
		assert host.completed.len == 1
	}
	assert_released_since(start)
}

fn test_manual_escalation_and_original_error_policy() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.responses << queued_release('1.0.0')
		mut updater := new_auto_updater(Version{ major: 1 }, client_handle(), mut host)
		updater.poll(.automatic, mut host)
		updater.step(mut host)
		updater.poll(.manual, mut host)
		assert updater.update_check_type() == .manual
		finish(mut updater, mut host)
		assert host.up_to_date == 1 && updater.status_value.kind == .idle
		host.responses << ResponseSpec{ error: 'offline' }
		updater.poll(.automatic, mut host)
		updater.poll(.manual, mut host)
		finish(mut updater, mut host)
		assert updater.status_value.kind == .idle
		host.responses << ResponseSpec{ error: 'offline' }
		updater.poll(.manual, mut host)
		finish(mut updater, mut host)
		assert updater.status_value.kind == .errored
		updater.status_value = status(.updated, Version{ major: 2 }, none)
		host.responses << queued_release('1.9.0')
		updater.poll(.manual, mut host)
		finish(mut updater, mut host)
		assert updater.status_value.version.major == 2 && host.up_to_date == 1
	}
	assert_released_since(start)
}

fn test_wake_cancels_network_resources_but_preserves_install() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.responses << queued_release('1.0.1')
		host.responses << ResponseSpec{ data: 'body', length: '4', chunk_size: 1 }
		mut updater := new_auto_updater(Version{ major: 1 }, client_handle(), mut host)
		weak := updater.wake_handle()
		updater.poll(.manual, mut host)
		until(mut updater, .downloading, mut host)
		updater.step(mut host)
		assert updater.pending_poll[0].downloads[0].responses.len == 1
		first_task := updater.pending_poll[0].lease.id
		response := updater.pending_poll[0].downloads[0].responses[0].lease.id
		updater.on_system_wake(mut host)
		assert native_released[first_task] == 1 && native_released[response] == 1
		assert updater.status_value.kind == .idle && updater.update_check_type() == .manual
		host.responses << queued_release('1.0.1')
		host.responses << ResponseSpec{ data: 'body', length: '4' }
		until(mut updater, .installing, mut host)
		preserved := updater.pending_poll[0].lease.id
		updater.on_system_wake(mut host)
		assert updater.pending_poll[0].lease.id == preserved
		finish(mut updater, mut host)
		assert updater.status_value.kind == .updated
		owner := weak.upgrade() or { panic('weak handle expired') }
		assert owner.id() == updater.entity.id()
		drop_owned(owner)
	}
	assert_released_since(start)
}

fn test_download_progress_throttling_unknown_size_and_errors() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		client := client_handle()
		release := ReleaseAsset{'1.0.1', 'https://download'}
		host.responses << ResponseSpec{ data: 'x'.repeat(1200), length: '1000', chunk_size: 1 }
		callback := progress_callback(native_lease('progress'), collect_progress)
		download_release('/target', &release, &client, callback, mut host) or { panic(err) }
		assert reported_progress.len == 101
		assert reported_progress.first() == 0.001 && reported_progress.last() == 1.0
		assert host.written['/target'].len == 1200
		reported_progress = []f32{}
		host.responses << ResponseSpec{ data: 'abc', length: '0' }
		download_release('/unknown', &release, &client, progress_callback(native_lease('progress'), collect_progress), mut host) or { panic(err) }
		assert reported_progress.len == 0
		host.responses << ResponseSpec{ data: 'abc', length: '10' }
		download_release('/short', &release, &client, progress_callback(native_lease('progress'), collect_progress), mut host) or { panic(err) }
		assert reported_progress.last() == 1.0
		host.responses << ResponseSpec{ status: 403, data: 'forbidden' }
		download_release('/error', &release, &client, progress_callback(native_lease('progress'), collect_progress), mut host) or { assert err.msg().contains('403') }
	}
	assert_released_since(start)
}

fn test_remote_download_cache_callback_and_cleanup_order() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.cfg = Config{ ...host.cfg, auto_update: false }
		app := init(client_handle(), mut host)
		host.responses << queued_release('2.0.0')
		host.responses << ResponseSpec{ data: 'server' }
		host.directories['/remote/stable/linux-x86_64'] = []DirEntry{}
		callback := status_callback(native_lease('status'), collect_status)
		task := download_remote_server_release(&app, .stable, none, 'linux', 'x86_64', callback) or { panic(err) }
		path := task.run(mut host) or { panic(err) }
		assert path == '/remote/stable/linux-x86_64/2.0.0.gz'
		assert reported_status == ['Fetching remote server release', 'Downloading remote server']
		assert host.renamed == ['/remote/temporary->/remote/stable/linux-x86_64/2.0.0.gz']
		host.metadata_values[path.clone()] = Metadata{}
		host.responses << queued_release('2.0.0')
		task2 := download_remote_server_release(&app, .stable, none, 'linux', 'x86_64', status_callback(native_lease('status'), collect_status)) or { panic(err) }
		assert (task2.run(mut host) or { panic(err) }) == path
		assert host.renamed.len == 1
	}
	assert_released_since(start)
}

fn test_cache_sort_keep_future_timestamp_and_failure_policy() {
	clear_records()
	mut host := base_host()
	host.clock = 100
	host.directories['/cache'] = [DirEntry{ path: '/cache/keep.gz' }, DirEntry{ path: '/cache/a.gz' },
		DirEntry{ path: '/cache/b.gz' }, DirEntry{ path: '/cache/c.gz' },
		DirEntry{ path: '/cache/d.txt' }]
	host.metadata_values['/cache/a.gz'] = Metadata{ modified: Timestamp{ seconds: 200 } }
	host.metadata_values['/cache/b.gz'] = Metadata{ modified: Timestamp{ seconds: 200 } }
	host.remove_errors['/cache/c.gz'] = 'permission denied'
	cleanup_remote_server_cache('/cache', '/cache/keep.gz', 1, mut host) or { panic(err) }
	assert host.removed == ['file:/cache/b.gz', 'file:/cache/c.gz']
	assert host.logs.len == 1
	cleanup_remote_server_cache('/missing', '/cache/keep.gz', 0, mut host) or { panic(err) }
}

fn test_macos_unmount_before_temp_cleanup_and_cancellation() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.cfg = Config{ ...host.cfg, os: 'macos' }
		directory := new_installer_dir(mut host) or { panic(err) }
		executor := host.background_executor()
		host.command_specs = [CommandSpec{ program: 'hdiutil' },
			CommandSpec{ program: 'rsync', error: 'copy failed' }, CommandSpec{ program: 'hdiutil' }]
		install_release(directory, '/tmp/Zed.dmg', '/Applications/Zed.app', 'stable', executor, mut host) or { assert err.msg().contains('copy failed') }
		assert host.commands.len == 3
		assert host.commands[1].arguments == ['-av', '--delete', '--exclude', 'Icon?',
			'/tmp/zed-auto-update-test/Zed/Zed.app/', '/Applications/Zed.app']
		detach_index := native_events.index('command:hdiutil:detach,-force,/tmp/zed-auto-update-test/Zed')
		directory_index := native_events.index('release:temporary_dir')
		assert detach_index >= 0 && directory_index > detach_index
		cancellation_executor := host.background_executor()
		{
			guard := new_unmounter('/tmp/cancelled', &cancellation_executor)
			drop_owned(guard)
		}
		assert detached_unmounts.len == 1
		task := detached_unmounts.pop()
		task.run(mut host)
		assert host.commands.last().arguments == ['detach', '-force', '/tmp/cancelled']
	}
	assert_released_since(start)
}

fn test_linux_install_paths_and_windows_lifecycle() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		directory := new_installer_dir(mut host) or { panic(err) }
		fallback := install_release_linux(&directory, '/download.tar.gz', 'preview', '/unrelated', mut host) or { panic(err) }
		assert (fallback.value or { '' }) == '/home/user/.local/zed-preview.app/libexec/zed-editor'
		host.cfg = Config{ ...host.cfg, os: 'windows', current_exe: 'C:\\Zed\\Zed.exe' }
		host.metadata_values['C:\\Zed\\updates'] = Metadata{ is_dir: true }
		windows_dir := new_installer_dir_windows(mut host) or { panic(err) }
		assert *windows_dir.path_windows() == 'C:\\Zed\\updates'
		assert host.removed.last() == 'directory_tree:C:\\Zed\\updates'
		installed := install_release_windows('C:\\Zed\\updates\\Zed.exe', mut host) or { panic(err) }
		assert (installed.value or { '' }) == 'C:\\Zed\\tools\\auto_update_helper.exe'
		host.metadata_values['C:\\Zed\\updates\\versions.txt'] = Metadata{}
		finalize_auto_update_on_quit(mut host)
		assert host.commands.last().arguments == ['--launch', 'false']
		cleanup_windows(mut host) or { panic(err) }
		assert host.removed[host.removed.len - 3..] == ['directory:C:\\Zed\\updates',
			'directory:C:\\Zed\\install', 'directory:C:\\Zed\\old']
		mut updater := new_auto_updater(Version{}, client_handle(), mut host)
		assert updater.quit_subscription.len == 1
		quit := updater.quit_subscription[0].id
		updater.on_app_restart()
		assert updater.quit_subscription.len == 0 && native_released[quit] == 1
		drop_owned(updater)
		drop_owned(windows_dir)
		drop_owned(directory)
	}
	assert_released_since(start)
}

fn test_stale_directory_age_and_polling_intervals() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.clock = 200000
		host.directories['/tmp'] = [DirEntry{ path: '/tmp/zed-auto-update-old' },
			DirEntry{ path: '/tmp/zed-auto-update-boundary' },
			DirEntry{ path: '/tmp/zed-auto-update-future' },
			DirEntry{ path: '/tmp/zed-auto-update-file' }, DirEntry{ path: '/tmp/other' }]
		host.metadata_values['/tmp/zed-auto-update-old'] = Metadata{ is_dir: true, modified: Timestamp{ seconds: 100000 } }
		host.metadata_values['/tmp/zed-auto-update-boundary'] = Metadata{ is_dir: true, modified: Timestamp{ seconds: 113600 } }
		host.metadata_values['/tmp/zed-auto-update-future'] = Metadata{ is_dir: true, modified: Timestamp{ seconds: 300000 } }
		host.metadata_values['/tmp/zed-auto-update-file'] = Metadata{ is_dir: false, modified: Timestamp{ seconds: 0 } }
		cleanup_stale_installer_dirs(mut host)
		assert host.removed == ['directory_tree:/tmp/zed-auto-update-old']
		host.cfg = Config{ ...host.cfg, channel: .nightly }
		mut updater := new_auto_updater(Version{}, client_handle(), mut host)
		mut polling := updater.start_polling(mut host)
		assert polling.interval_seconds == 900
		polling.step(mut updater, mut host) or { panic(err) }
		count := host.registrations.len
		polling.step(mut updater, mut host) or { panic(err) }
		assert host.registrations.len == count && host.cleanup_jobs == 1
	}
	assert_released_since(start)
}

fn test_notification_jobs_and_abandoned_owner_cleanup() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		updater := new_auto_updater(Version{}, client_handle(), mut host)
		show := updater.set_should_show_update_notification(true, mut host)
		assert show.run(mut host) or { panic(err) }
		read := updater.should_show_update_notification(mut host)
		assert read.run(mut host) or { panic(err) }
		hide := updater.set_should_show_update_notification(false, mut host)
		assert !(hide.run(mut host) or { panic(err) })
		read2 := updater.should_show_update_notification(mut host)
		assert !(read2.run(mut host) or { panic(err) })
		abandoned := update(&updater, .manual, mut host)
		assert abandoned.entity.strong_count() >= 2
		drop_owned(abandoned)
		assert updater.entity.strong_count() == 1
	}
	assert_released_since(start)
}

fn test_download_failure_and_cancelled_remote_ownership() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		client := client_handle()
		release := ReleaseAsset{'1.0.0', 'https://download'}
		host.responses << ResponseSpec{ data: 'x', read_error: 'read failed' }
		download_release('/failed', &release, &client, progress_callback(native_lease('progress'), collect_progress), mut host) or { assert err.msg().contains('read failed') }
		host.responses << ResponseSpec{ status: 403, data: 'denied' }
		download_remote_server_binary('/server', &release, &client, mut host) or { assert err.msg().contains('403') }
		mut app := init(client.clone(), mut host)
		weak := app.updaters[0].entity.downgrade()
		deferred := download_remote_server_release(&app, .stable, none, 'linux', 'x86_64', status_callback(native_lease('status'), collect_status)) or { panic(err) }
		drop_owned(app)
		retained := weak.upgrade() or { panic('deferred task lost its entity owner') }
		drop_owned(retained)
		drop_owned(deferred)
		assert weak.upgrade() == none
		drop_owned(weak)
		drop_owned(client)
	}
	assert_released_since(start)
}

fn test_release_asset_schema_rejects_missing_or_coerced_fields() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		updater := new_auto_updater(Version{}, client_handle(), mut host)
		for malformed in ['{}', '{"version":"1.0.0"}', '{"version":1,"url":"u"}',
			'{"version":"1.0.0","url":false}', '{"version":"1.0.0","version":"2.0.0","url":"u"}'] {
			host.responses << ResponseSpec{ data: malformed.clone() }
			get_release_asset(&updater, .stable, none, 'zed', 'linux', 'x86_64', mut host) or {
				assert err.msg().contains('deserializing')
				continue
			}
			assert false, 'accepted invalid release: ' + malformed
		}
		drop_owned(updater)
	}
	assert_released_since(start)
}

fn test_native_error_payload_survives_status_clones_and_quiet_failures() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		mut updater := new_auto_updater(Version{ major: 1 }, client_handle(), mut host)
		host.responses << ResponseSpec{ error: 'native fetch failure', native_error: true }
		updater.poll(.manual, mut host)
		finish(mut updater, mut host)
		assert updater.status_value.kind == .errored
		retained := updater.status()
		id := last_resource('error:native fetch failure')
		assert retained.error_message() == 'native fetch failure'
		assert retained.errors[0].code() == 73
		assert_native_alive(id)
		assert updater.dismiss(mut host)
		drop_owned(updater)
		assert_native_alive(id)
		assert retained.error_message() == 'native fetch failure'
		drop_owned(retained)
		assert native_released[id] == 1 && id !in native_payloads

		mut quiet_host := base_host()
		mut quiet := new_auto_updater(Version{ major: 1 }, client_handle(), mut quiet_host)
		quiet_host.responses << ResponseSpec{ error: 'quiet native failure', native_error: true }
		quiet.poll(.automatic, mut quiet_host)
		finish(mut quiet, mut quiet_host)
		quiet_id := last_resource('error:quiet native failure')
		assert quiet.status_value.kind == .idle
		assert native_released[quiet_id] == 1 && quiet_id !in native_payloads
		drop_owned(quiet)
	}
	assert_released_since(start)
}

fn test_contextual_download_error_retains_native_cause_until_last_status() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		mut updater := new_auto_updater(Version{ major: 1 }, client_handle(), mut host)
		host.responses << queued_release('2.0.0')
		host.responses << ResponseSpec{ data: 'payload', read_error: 'native body failure', native_error: true }
		updater.poll(.manual, mut host)
		finish(mut updater, mut host)
		retained := updater.status()
		assert retained.kind == .errored
		assert retained.error_message().contains('Failed to download update to')
		assert retained.error_message().contains('native body failure')
		assert retained.errors[0].code() == 73
		id := last_resource('error:native body failure')
		drop_owned(updater)
		assert_native_alive(id)
		assert retained.error_message().contains('native body failure')
		drop_owned(retained)
		assert native_released[id] == 1 && id !in native_payloads
	}
	assert_released_since(start)
}

fn test_macos_rsync_error_owner_survives_until_unmount_finishes() {
	clear_records()
	start := native_allocated.len
	{
		mut host := base_host()
		host.cfg = Config{ ...host.cfg, os: 'macos', running_app_path: '/Applications/Zed.app' }
		directory := new_installer_dir(mut host) or { panic(err) }
		executor := host.background_executor()
		host.command_specs << CommandSpec{ program: 'hdiutil' }
		host.command_specs << CommandSpec{ program: 'rsync', error: 'native rsync failure', native_error: true }
		host.command_specs << CommandSpec{ program: 'hdiutil' }
		if _ := install_release(directory, '/download/Zed.dmg', '/Applications/Zed.app', 'stable', executor, mut host) {
			assert false, 'expected rsync failure'
		} else {
			id := last_resource('error:native rsync failure')
			assert_native_alive(id)
			assert err.code() == 73 && err.msg().contains('native rsync failure')
			assert native_events.any(it.starts_with('command:hdiutil:detach,-force,'))
			drop_owned(err)
			assert native_released[id] == 1 && id !in native_payloads
			assert native_events.index('release:error:native rsync failure') > native_events.index('command:hdiutil:detach,-force,/tmp/zed-auto-update-test/Zed')
		}
	}
	assert_released_since(start)
}
